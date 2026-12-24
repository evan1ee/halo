import { useEffect, useState } from 'react';
import { CreditCard } from 'lucide-react';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloStorage, type IndexedCardEntry } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

interface CardsCollectionModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function CardsCollectionModal({ open, onOpenChange }: CardsCollectionModalProps) {
  const { session } = useAuthStore();
  const { selectRoom } = useMatrixStore();
  const [cards, setCards] = useState<IndexedCardEntry[]>([]);
  const [filter, setFilter] = useState<'all' | 'received' | 'issued'>('all');

  useEffect(() => {
    if (!open || !session?.userId) return;
    void HaloStorage.listCards(session.userId).then(setCards);
  }, [open, session?.userId]);

  const filtered = cards.filter((c) => {
    if (filter === 'received') return c.recipient === session?.userId;
    if (filter === 'issued') return c.issuer === session?.userId;
    return true;
  });

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,560px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <CreditCard className="h-5 w-5 text-[var(--halo-accent)]" /> Halo Cards Collection
          </DialogTitle>
          <DialogDescription>
            Cards you have given and received across your chats.
          </DialogDescription>
        </DialogHeader>

        <div className="flex gap-1.5 mb-3">
          {(['all', 'received', 'issued'] as const).map((f) => (
            <Button
              key={f}
              size="small"
              variant={filter === f ? 'accent' : 'secondary'}
              onClick={() => setFilter(f)}
              className="capitalize"
            >
              {f}
            </Button>
          ))}
        </div>

        {filtered.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">
            No Halo Cards indexed yet. Open rooms containing cards or issue one from any chat.
          </p>
        ) : (
          <div className="space-y-2 max-h-80 overflow-y-auto pr-1">
            {filtered.map((card) => (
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
                  </div>
                </div>
                <HaloPill
                  tone={
                    card.phase === 'completed'
                      ? 'success'
                      : card.phase === 'rejected' || card.phase === 'cancelled' || card.phase === 'expired'
                        ? 'danger'
                        : 'accent'
                  }
                  className="capitalize"
                >
                  {card.phase}
                </HaloPill>
              </button>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
