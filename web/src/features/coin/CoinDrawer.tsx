import { useState } from 'react';
import { Coins, Lock, Send, ShieldAlert, ShieldCheck, Sparkles } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import {
  buildCoinGenesisContent,
  buildCoinIntentContent,
  buildCoinSettlementContent,
  COIN_EVENT_TYPES,
  computeCoinEntryHash,
  formatCoinAmount,
} from '@/domain/coin/protocol';
import { buildCoinNoticeRootContent } from '@/domain/interactive/coinNotice';
import type { CoinLedgerState } from '@/domain/coin/reducer';
import { generateUuid } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';

interface CoinDrawerProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
  isEncrypted: boolean;
  ledger: CoinLedgerState | null;
  roomMembers: string[];
  onUpdated: () => Promise<void>;
}

export function CoinDrawer({
  open,
  onOpenChange,
  roomId,
  isEncrypted,
  ledger,
  roomMembers,
  onUpdated,
}: CoinDrawerProps) {
  const { session } = useAuthStore();
  const myUserId = session?.userId ?? '';
  const myDeviceId = session?.deviceId ?? '';

  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  // Create ledger form
  const [code, setCode] = useState('HALO');
  const [name, setName] = useState('Halo Coin');
  const [decimals, setDecimals] = useState(2);
  const [capStr, setCapStr] = useState('');

  // Transfer / Mint form
  const [targetUser, setTargetUser] = useState(roomMembers.find((m) => m !== myUserId) ?? '');
  const [amountStr, setAmountStr] = useState('');
  const [memo, setMemo] = useState('');

  const isCoordinatorDevice =
    Boolean(ledger) &&
    ledger!.coordinator.user === myUserId &&
    ledger!.coordinator.device === myDeviceId;

  async function handleCreateLedger() {
    if (!isEncrypted) {
      setError('Halo Coin requires an encrypted room (ADR-0032).');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      const supplyCap = capStr.trim()
        ? Math.round(Number.parseFloat(capStr) * 10 ** decimals)
        : undefined;
      const genesis = buildCoinGenesisContent({
        currency: { code: code.trim().toUpperCase(), name: name.trim(), decimals },
        coordinator: { user: myUserId, device: myDeviceId },
        supplyCap,
      });
      await haloMatrix.createCoinLedger(roomId, genesis);
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to create Halo Coin ledger');
    } finally {
      setBusy(false);
    }
  }

  async function handleMint() {
    if (!ledger || !isCoordinatorDevice) return;
    const recipient = targetUser.trim() || myUserId;
    const amt = Math.round(Number.parseFloat(amountStr) * 10 ** ledger.currency.decimals);
    if (!Number.isFinite(amt) || amt < 1) return;
    setError(null);
    setBusy(true);
    try {
      const content = buildCoinSettlementContent({
        genesisEventId: ledger.genesisEventId,
        seq: ledger.head.seq + 1,
        prev: ledger.head.hash,
        epoch: ledger.epoch,
        op: 'mint',
        fields: { to: recipient, amount: amt },
      });
      await haloMatrix.sendCustomEvent(roomId, COIN_EVENT_TYPES.settlement, content);
      setAmountStr('');
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Mint failed');
    } finally {
      setBusy(false);
    }
  }

  async function handleSendTransferIntent() {
    if (!ledger) return;
    const recipient = targetUser.trim();
    const amt = Math.round(Number.parseFloat(amountStr) * 10 ** ledger.currency.decimals);
    if (!recipient.startsWith('@') || recipient === myUserId || !Number.isFinite(amt) || amt < 1) {
      setError('Enter a valid recipient Matrix ID and positive amount.');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      const content = buildCoinIntentContent({
        genesisEventId: ledger.genesisEventId,
        opId: generateUuid(),
        action: 'transfer',
        to: recipient,
        amount: amt,
        memo: memo.trim() || undefined,
      });
      await haloMatrix.sendCustomEvent(roomId, COIN_EVENT_TYPES.intent, content);
      setAmountStr('');
      setMemo('');
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Transfer intent failed');
    } finally {
      setBusy(false);
    }
  }

  async function handleSettleIntent(intentId: string, from: string, to: string, amount: number) {
    if (!ledger || !isCoordinatorDevice) return;
    setError(null);
    setBusy(true);
    try {
      const seq = ledger.head.seq + 1;
      const content = buildCoinSettlementContent({
        genesisEventId: ledger.genesisEventId,
        seq,
        prev: ledger.head.hash,
        epoch: ledger.epoch,
        op: 'transfer',
        fields: { intent: intentId, from, to, amount },
      });
      await haloMatrix.sendCustomEvent(roomId, COIN_EVENT_TYPES.settlement, content);
      const entryHash = await computeCoinEntryHash({
        roomId,
        sender: myUserId,
        eventType: COIN_EVENT_TYPES.settlement,
        content,
        ledgerGenesisId: ledger.genesisEventId,
      });
      // Also emit visible `manage.coin` transfer notice
      const notice = buildCoinNoticeRootContent({
        ledger: ledger.genesisEventId,
        seq,
        hash: entryHash,
        from,
        to,
        amount,
        code: ledger.currency.code,
        decimals: ledger.currency.decimals,
      });
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', notice);
      await onUpdated();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Settlement failed');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,600px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Coins className="h-5 w-5 text-[var(--halo-warning)]" /> Halo Coin Ledger
          </DialogTitle>
          <DialogDescription>
            Encrypted timeline hash-chain ledger (HCP v1) — zero backend, device-pinned coordinator.
          </DialogDescription>
        </DialogHeader>

        {!isEncrypted ? (
          <div className="rounded-[var(--halo-radius-medium)] border border-[var(--halo-warning)]/40 bg-[var(--halo-warning)]/10 p-4 text-xs flex items-start gap-2.5">
            <Lock className="h-4 w-4 shrink-0 text-[var(--halo-warning)] mt-0.5" />
            <div>
              <div className="font-semibold">Encrypted Room Required</div>
              <p className="text-[var(--halo-text-secondary)] mt-0.5">
                Per ADR-0032, Halo Coin ledgers only operate in End-to-End Encrypted rooms to protect balances and config from homeservers.
              </p>
            </div>
          </div>
        ) : !ledger ? (
          <div className="space-y-3">
            <p className="text-xs text-[var(--halo-text-secondary)]">
              No Halo Coin ledger exists in this room yet. Initialize one pinned to this device ({myDeviceId}).
            </p>
            <div className="grid grid-cols-2 gap-2.5">
              <Input value={code} onChange={(e) => setCode(e.target.value.toUpperCase().slice(0, 12))} placeholder="Code (HALO)" />
              <Input value={name} onChange={(e) => setName(e.target.value)} placeholder="Currency Name" />
            </div>
            <div className="grid grid-cols-2 gap-2.5">
              <Input
                type="number"
                min={0}
                max={6}
                value={decimals}
                onChange={(e) => setDecimals(Math.max(0, Math.min(6, Number(e.target.value))))}
                placeholder="Decimals (0-6)"
              />
              <Input value={capStr} onChange={(e) => setCapStr(e.target.value)} placeholder="Supply cap (optional)" />
            </div>
            {error && <p className="text-xs text-[var(--halo-danger)]">{error}</p>}
            <Button variant="accent" className="w-full" disabled={busy} onClick={() => void handleCreateLedger()}>
              <Sparkles className="h-4 w-4" /> Initialize Halo Coin Ledger
            </Button>
          </div>
        ) : (
          <div className="space-y-4">
            {/* Status header */}
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-[var(--halo-radius-medium)] bg-[var(--halo-bg-secondary)] p-3.5">
              <div>
                <div className="font-semibold text-base">
                  {ledger.currency.name} ({ledger.currency.code})
                </div>
                <div className="text-xs text-[var(--halo-text-secondary)]">
                  Supply: {formatCoinAmount(ledger.supply, ledger.currency)} · Head #{ledger.head.seq} · Epoch {ledger.epoch}
                </div>
              </div>
              <HaloPill
                tone={
                  ledger.status === 'complete'
                    ? 'success'
                    : ledger.status === 'frozen'
                      ? 'danger'
                      : 'warning'
                }
              >
                {ledger.status === 'complete' ? <ShieldCheck className="h-3 w-3" /> : <ShieldAlert className="h-3 w-3" />}
                {ledger.status}
              </HaloPill>
            </div>

            {/* Balances */}
            <div className="space-y-1.5">
              <div className="text-xs font-semibold text-[var(--halo-text-secondary)]">Verified Balances</div>
              {ledger.balances.size === 0 ? (
                <p className="text-xs text-[var(--halo-text-secondary)]">No non-zero balances yet.</p>
              ) : (
                <div className="rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
                  {Array.from(ledger.balances.entries()).map(([acct, bal]) => (
                    <div key={acct} className="flex items-center justify-between px-3 py-2 text-xs">
                      <span className="font-medium truncate">{acct}</span>
                      <span className="font-semibold tabular-nums">
                        {formatCoinAmount(bal, ledger.currency)}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>

            {/* Pending Intents (Coordinator Settlement Queue) */}
            {ledger.pendingIntents.length > 0 && (
              <div className="space-y-1.5">
                <div className="text-xs font-semibold text-[var(--halo-text-secondary)]">
                  Pending Transfer Intents ({ledger.pendingIntents.length})
                </div>
                <div className="space-y-1.5">
                  {ledger.pendingIntents.map((intent) => (
                    <div
                      key={intent.eventId}
                      className="flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-border)] px-3 py-2 text-xs"
                    >
                      <div className="min-w-0">
                        <div className="font-medium truncate">
                          {intent.sender.split(':')[0]} → {intent.to?.split(':')[0] ?? 'burn'}:{' '}
                          {formatCoinAmount(intent.amount, ledger.currency)}
                        </div>
                        {intent.memo && <div className="text-[11px] text-[var(--halo-text-secondary)]">{intent.memo}</div>}
                      </div>
                      {isCoordinatorDevice && intent.action === 'transfer' && intent.to && (
                        <Button
                          size="small"
                          variant="accent"
                          disabled={busy || ledger.status === 'frozen'}
                          onClick={() => void handleSettleIntent(intent.eventId, intent.sender, intent.to!, intent.amount)}
                        >
                          Settle
                        </Button>
                      )}
                    </div>
                  ))}
                </div>
              </div>
            )}

            {/* Transfer / Mint controls */}
            <div className="space-y-2 pt-2 border-t border-[var(--halo-border)]">
              <div className="text-xs font-semibold text-[var(--halo-text-secondary)]">
                Transfer or Mint ({isCoordinatorDevice ? 'Coordinator Device Active' : `Coordinator: ${ledger.coordinator.device}`})
              </div>
              <div className="grid grid-cols-2 gap-2">
                <Input value={targetUser} onChange={(e) => setTargetUser(e.target.value)} placeholder="@recipient:server" className="h-9 text-xs" />
                <Input type="number" step="0.01" value={amountStr} onChange={(e) => setAmountStr(e.target.value)} placeholder={`Amount (${ledger.currency.code})`} className="h-9 text-xs" />
              </div>
              <Input value={memo} onChange={(e) => setMemo(e.target.value)} placeholder="Optional memo…" className="h-9 text-xs" />
              {error && <p className="text-xs text-[var(--halo-danger)]">{error}</p>}
              <div className="flex flex-wrap gap-2">
                <Button size="compact" variant="accent" disabled={busy || ledger.status === 'frozen'} onClick={() => void handleSendTransferIntent()}>
                  <Send className="h-3.5 w-3.5" /> Request Transfer
                </Button>
                {isCoordinatorDevice && (
                  <Button size="compact" variant="secondary" disabled={busy || ledger.status === 'frozen'} onClick={() => void handleMint()}>
                    Mint to User
                  </Button>
                )}
              </div>
            </div>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
