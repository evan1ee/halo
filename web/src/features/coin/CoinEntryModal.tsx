import { Copy, ShieldCheck } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import { formatCoinAmount, type CoinCurrency } from '@/domain/coin/protocol';
import type { CoinChainEntry } from '@/domain/coin/reducer';

interface CoinEntryModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  entry: CoinChainEntry | null;
  prevHash?: string;
  currency: CoinCurrency;
}

export function CoinEntryModal({ open, onOpenChange, entry, prevHash, currency }: CoinEntryModalProps) {
  if (!entry) return null;

  const op = entry.operation;
  const amount = 'amount' in op ? op.amount : undefined;
  const from = 'from' in op ? op.from : undefined;
  const to = 'to' in op ? op.to : undefined;
  const reason = 'reason' in op ? op.reason : undefined;
  const intent = 'intent' in op ? op.intent : undefined;

  const copy = (value: string) => {
    void navigator.clipboard?.writeText(value);
  };

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <ShieldCheck className="h-5 w-5 text-[var(--halo-success)]" /> Ledger Entry #{entry.seq}
          </DialogTitle>
          <DialogDescription>
            Verified hash-chain record ({op.op}) in {currency.name}.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-2.5 text-xs">
          <div className="flex items-center justify-between">
            <span className="text-[var(--halo-text-secondary)]">Operation</span>
            <HaloPill tone="accent" className="capitalize">{op.op.replace('_', ' ')}</HaloPill>
          </div>
          {amount !== undefined && (
            <div className="flex items-center justify-between">
              <span className="text-[var(--halo-text-secondary)]">Amount</span>
              <span className="font-semibold tabular-nums">{formatCoinAmount(amount, currency)}</span>
            </div>
          )}
          {from && (
            <div className="flex items-center justify-between gap-2">
              <span className="text-[var(--halo-text-secondary)]">From</span>
              <span className="font-mono truncate">{from}</span>
            </div>
          )}
          {to && (
            <div className="flex items-center justify-between gap-2">
              <span className="text-[var(--halo-text-secondary)]">To</span>
              <span className="font-mono truncate">{to}</span>
            </div>
          )}
          {reason && (
            <div className="flex items-center justify-between gap-2">
              <span className="text-[var(--halo-text-secondary)]">Reason</span>
              <span>{reason.replace('_', ' ')}</span>
            </div>
          )}
          <div className="flex items-center justify-between gap-2">
            <span className="text-[var(--halo-text-secondary)]">Coordinator</span>
            <span className="font-mono truncate">{entry.sender}</span>
          </div>
          <div className="flex items-center justify-between gap-2">
            <span className="text-[var(--halo-text-secondary)]">Timestamp</span>
            <span>{new Date(entry.timestamp).toLocaleString()}</span>
          </div>
          <div className="space-y-1 pt-2 border-t border-[var(--halo-border)]">
            <div className="flex items-center justify-between gap-2">
              <span className="text-[var(--halo-text-secondary)]">Entry hash</span>
              <Button size="small" variant="ghost" onClick={() => copy(entry.hash)} className="h-6 px-1.5 text-[10px]">
                <Copy className="h-3 w-3" /> Copy
              </Button>
            </div>
            <code className="block break-all rounded bg-[var(--halo-bg-secondary)] p-2 font-mono text-[10px]">
              {entry.hash}
            </code>
          </div>
          {prevHash && (
            <div className="space-y-1">
              <span className="text-[var(--halo-text-secondary)]">Previous hash</span>
              <code className="block break-all rounded bg-[var(--halo-bg-secondary)] p-2 font-mono text-[10px]">
                {prevHash}
              </code>
            </div>
          )}
          <div className="space-y-1">
            <span className="text-[var(--halo-text-secondary)]">Event ID</span>
            <code className="block break-all rounded bg-[var(--halo-bg-secondary)] p-2 font-mono text-[10px]">
              {entry.eventId}
            </code>
          </div>
          {intent && (
            <div className="space-y-1">
              <span className="text-[var(--halo-text-secondary)]">Intent Event ID</span>
              <code className="block break-all rounded bg-[var(--halo-bg-secondary)] p-2 font-mono text-[10px]">
                {intent}
              </code>
            </div>
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}
