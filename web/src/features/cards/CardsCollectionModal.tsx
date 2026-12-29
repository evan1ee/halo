import { useEffect, useState } from 'react';
import { CreditCard } from 'lucide-react';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import type { CardPhase } from '@/domain/interactive/card';
import {
  CARD_GROUP_LABELS,
  cardCollectionGroup,
  type CardCollectionGroup,
} from '@/domain/interactive/cardCatalog';
import { haloMatrix } from '@/matrix/client';
import { countsAsEncrypted } from '@/matrix/senderOrigin';
import { HaloStorage, type IndexedCardEntry } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

type CollectionFilter = 'current' | 'used' | 'expired' | 'closed';

const FILTER_GROUPS: Record<CollectionFilter, CardCollectionGroup[]> = {
  current: ['waitingForMe', 'ready', 'waitingForOther'],
  used: ['used'],
  expired: ['expired'],
  closed: ['closed'],
};

async function countedCards(cards: IndexedCardEntry[]): Promise<IndexedCardEntry[]> {
  const client = haloMatrix.getClient();
  const { identities } = useMatrixStore.getState();
  if (!client || !identities) return [];
  const rooms = [...new Set(cards.map((card) => card.roomId))];
  const encrypted = new Set(
    (await Promise.all(rooms.map(async (roomId) => ((await countsAsEncrypted(client, roomId)) ? [roomId] : [])))).flat(),
  );
  const inEncrypted = cards.filter((card) => encrypted.has(card.roomId));
  const changed = await identities.unaccepted(inEncrypted.flatMap((card) => [card.issuer, card.recipient]));
  return cards.filter(
    (card) => !encrypted.has(card.roomId) || (card.origin === 'proven' && !changed.has(card.issuer) && !changed.has(card.recipient)),
  );
}

interface CardsCollectionModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function CardsCollectionModal({ open, onOpenChange }: CardsCollectionModalProps) {
  const { session } = useAuthStore();
  const { selectRoom } = useMatrixStore();
  const [cards, setCards] = useState<IndexedCardEntry[]>([]);
  const [side, setSide] = useState<'received' | 'issued'>('received');
  const [filter, setFilter] = useState<CollectionFilter>('current');
  const [nowMs, setNowMs] = useState(() => Date.now());

  useEffect(() => {
    if (!open || !session?.userId) return;
    let active = true;
    void HaloStorage.listCards(session.userId)
      .then(countedCards)
      .then((next) => {
        if (active) {
          setNowMs(Date.now());
          setCards(next);
        }
      });
    const timer = window.setInterval(() => setNowMs(Date.now()), 60_000);
    return () => {
      active = false;
      window.clearInterval(timer);
    };
  }, [open, session?.userId]);

  const myUserId = session?.userId ?? '';
  const sideCards = cards.filter((c) => (side === 'received' ? c.recipient === myUserId : c.issuer === myUserId));

  const sections = FILTER_GROUPS[filter]
    .map((group) => ({
      group,
      items: sideCards.filter(
        (c) =>
          cardCollectionGroup(
            { phase: c.phase as CardPhase, expiresAt: c.expiresAt, issuer: c.issuer, recipient: c.recipient },
            myUserId,
            nowMs,
          ) === group,
      ),
    }))
    .filter((s) => s.items.length > 0);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,560px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <CreditCard className="h-5 w-5 text-[var(--halo-accent)]" /> Halo Cards Collection
          </DialogTitle>
          <DialogDescription>
            Cards you have received and given across your chats, grouped by next action.
          </DialogDescription>
        </DialogHeader>

        <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
          <div className="flex gap-1.5">
            {(['received', 'issued'] as const).map((s) => (
              <Button key={s} size="small" variant={side === s ? 'accent' : 'secondary'} onClick={() => setSide(s)} className="capitalize">
                {s === 'received' ? 'Received' : 'Sent'}
              </Button>
            ))}
          </div>
          <div className="flex gap-1">
            {(['current', 'used', 'expired', 'closed'] as const).map((f) => (
              <Button key={f} size="small" variant={filter === f ? 'accent' : 'ghost'} onClick={() => setFilter(f)} className="capitalize text-xs">
                {f}
              </Button>
            ))}
          </div>
        </div>

        {sections.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">
            No Halo Cards in this section yet. Open rooms containing cards or issue one from any chat.
          </p>
        ) : (
          <div className="space-y-4">
            {sections.map((section) => (
              <section key={section.group} className="space-y-1.5">
                <h4 className="text-[11px] font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
                  {CARD_GROUP_LABELS[section.group]} ({section.items.length})
                </h4>
                <div className="space-y-1.5">
                  {section.items.map((card) => (
                    <button
                      key={card.key}
                      type="button"
                      onClick={() => {
                        void selectRoom(card.roomId);
                        onOpenChange(false);
                      }}
                      className="w-full flex items-center justify-between gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3.5 py-2.5 text-left hover:border-[var(--halo-accent)] transition-colors cursor-pointer"
                    >
                      <div className="min-w-0">
                        <div className="font-semibold text-sm truncate">{card.title}</div>
                        <div className="text-[11px] text-[var(--halo-text-secondary)]">
                          {card.issuer.split(':')[0]} → {card.recipient.split(':')[0]} · {card.category}
                          {card.expiresAt ? ` · exp ${new Date(card.expiresAt).toLocaleDateString()}` : ''}
                        </div>
                      </div>
                      <HaloPill
                        tone={
                          section.group === 'waitingForMe'
                            ? 'warning'
                            : section.group === 'used'
                              ? 'success'
                              : section.group === 'expired' || section.group === 'closed'
                                ? 'danger'
                                : 'accent'
                        }
                        className="capitalize"
                      >
                        {section.group === 'expired' ? 'expired' : card.phase}
                      </HaloPill>
                    </button>
                  ))}
                </div>
              </section>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
