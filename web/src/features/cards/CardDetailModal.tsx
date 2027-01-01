import { useState } from 'react';
import { Gift } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { HaloPill } from '@/components/ui/badge';
import { computeCardStatus, type CardOpName, type CardState } from '@/domain/interactive/card';
import { allowedCardOps, resolveCardArtwork } from '@/domain/interactive/cardCatalog';

const OP_LABELS: Record<CardOpName, string> = {
  accept: 'Accept',
  reject: 'Decline',
  cancel: 'Cancel Card',
  redeem: 'Redeem Card',
  fulfill: 'Mark Fulfilled',
  confirm: 'Confirm Complete',
  dispute: 'Not Yet',
};

interface CardDetailModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  card: CardState | null;
  myUserId: string;
  nowMs: number;
  busy?: boolean;
  /** Why the last step wasn't sent. */
  failure?: string | null;
  /** Gives whether it was sent. */
  onSendOp: (op: CardOpName, note?: string) => Promise<boolean>;
}

export function CardDetailModal({
  open,
  onOpenChange,
  card,
  myUserId,
  nowMs,
  busy = false,
  failure = null,
  onSendOp,
}: CardDetailModalProps) {
  const [note, setNote] = useState('');
  if (!card) return null;

  const art = resolveCardArtwork(card.art.template, card.category);
  const status = computeCardStatus(card, nowMs);
  const ops = allowedCardOps(card, myUserId, nowMs);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,480px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Gift className="h-5 w-5 text-[var(--halo-accent)]" /> Halo Card
          </DialogTitle>
          <DialogDescription>Card details, terms, and full audit history.</DialogDescription>
        </DialogHeader>

        <div
          className="relative overflow-hidden rounded-[var(--halo-radius-medium)] p-5 space-y-2"
          style={{
            background: art.gradientCss,
            color: art.usesDarkText ? '#1F1A14' : '#FFFFFF',
            boxShadow: `inset 0 0 0 1px ${art.frameColor}`,
          }}
        >
          <div className="flex items-start justify-between gap-2">
            <span className="text-3xl">{card.art.emoji ?? '🎁'}</span>
            <HaloPill tone="neutral" className="capitalize bg-black/25 text-white border-white/20">
              {status}
            </HaloPill>
          </div>
          <div className="text-lg font-bold leading-tight">{card.title}</div>
          {card.description && <p className="text-xs opacity-90">{card.description}</p>}
          <div className="text-[11px] opacity-80 pt-1">
            From {card.issuer.split(':')[0]} to {card.recipient.split(':')[0]}
            {card.expiresAt ? ` · Expires ${new Date(card.expiresAt).toLocaleDateString()}` : ''}
          </div>
        </div>

        {ops.length > 0 && (
          <div className="space-y-2 pt-1">
            <Input
              value={note}
              onChange={(e) => setNote(e.target.value)}
              maxLength={200}
              placeholder="Optional note (up to 200 chars)…"
              className="h-9 text-xs"
            />
            <div className="flex flex-wrap gap-2">
              {ops.map((op) => (
                <Button
                  key={op}
                  size="compact"
                  variant={op === 'reject' || op === 'cancel' || op === 'dispute' ? 'secondary' : 'accent'}
                  disabled={busy}
                  onClick={() => {
                    void onSendOp(op, note.trim() || undefined).then((isSent) => {
                      if (isSent) setNote('');
                    });
                  }}
                >
                  {OP_LABELS[op]}
                </Button>
              ))}
            </div>
            {failure && <p role="alert" className="text-xs text-[var(--halo-danger)]">{failure}</p>}
          </div>
        )}

        <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
          <h4 className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
            History ({card.history.length + 1})
          </h4>
          <div className="space-y-1.5 text-xs">
            <div className="flex items-center justify-between gap-2 text-[var(--halo-text-secondary)]">
              <span>Issued by {card.issuer.split(':')[0]}</span>
              <span>{new Date(card.issuedAt).toLocaleDateString()}</span>
            </div>
            {card.history.map((step, idx) => (
              <div key={idx} className="rounded-lg bg-[var(--halo-bg-secondary)] px-3 py-1.5 space-y-0.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="font-medium capitalize">
                    {step.op} · {step.sender.split(':')[0]}
                  </span>
                  <span className="text-[11px] text-[var(--halo-text-secondary)]">
                    {new Date(step.timestamp).toLocaleDateString()}
                  </span>
                </div>
                {step.note && <p className="text-[11px] text-[var(--halo-text-secondary)]">“{step.note}”</p>}
              </div>
            ))}
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
