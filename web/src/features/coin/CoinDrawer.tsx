import { useState } from 'react';
import { Coins, Lock, Send, ShieldAlert, ShieldCheck, Sparkles } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import {
  buildCoinGenesisContent,
  buildCoinIntentContent,
  COIN_EVENT_TYPES,
  formatCoinAmount,
  parseCoinAmount,
} from '@/domain/coin/protocol';
import { buildCoinNoticeRootContent } from '@/domain/interactive/coinNotice';
import { generateUuid } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import type { CoinRoomView, CoinSettlementOp } from '@/matrix/coinHistory';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';
import { COIN_NOT_VERIFIED_TEXT, COIN_STATUS_TEXT, coinErrorText, coinExplanation } from './coinText';

interface CoinDrawerProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
  isEncrypted: boolean;
  coin: CoinRoomView | null;
  roomMembers: string[];
  onUpdated: () => Promise<void>;
}

export function CoinDrawer({
  open,
  onOpenChange,
  roomId,
  isEncrypted,
  coin,
  roomMembers,
  onUpdated,
}: CoinDrawerProps) {
  const { session } = useAuthStore();
  const coinHistory = useMatrixStore((state) => state.coinHistory);
  const ledger = coin?.ledger ?? null;
  const myUserId = session?.userId ?? '';
  const myDeviceId = session?.deviceId ?? '';

  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [code, setCode] = useState('HALO');
  const [name, setName] = useState('Halo Coin');
  const [decimals, setDecimals] = useState(2);
  const [capStr, setCapStr] = useState('');

  const [targetUserDraft, setTargetUserDraft] = useState<{ roomId: string; value: string } | null>(null);
  const targetUser =
    targetUserDraft?.roomId === roomId
      ? targetUserDraft.value
      : (roomMembers.find((m) => m !== myUserId) ?? '');
  const setTargetUser = (value: string) => setTargetUserDraft({ roomId, value });
  const [amountStr, setAmountStr] = useState('');
  const [memo, setMemo] = useState('');

  const isCoordinatorDevice =
    Boolean(ledger) &&
    ledger!.coordinator.user === myUserId &&
    ledger!.coordinator.device === myDeviceId;

  // A balance is only known on a ledger read to its end, so nothing is asked for or added on any other.
  const canWrite = ledger?.status === 'complete';
  // The coordinator's next entry takes the place that unproven ones claim.
  const canMint = canWrite || (ledger !== null && isCoordinatorDevice && ledger.isHeldByUnprovenOnly);
  // While entries are missing, what was verified so far isn't anybody's balance.
  const showsBalances = ledger !== null && ledger.status !== 'incomplete' && ledger.status !== 'rebuilding';

  async function handleRetry() {
    await coinHistory?.refresh(roomId);
    await onUpdated();
  }

  async function handleAcceptIdentity(userId: string) {
    setError(null);
    setBusy(true);
    try {
      await coinHistory?.acceptIdentity(userId);
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The new identity couldn't be accepted."));
    } finally {
      setBusy(false);
    }
  }

  /** Adds an entry to the ledger as this screen shows it. */
  async function append(op: CoinSettlementOp, fields: Record<string, unknown>) {
    if (!ledger || !coinHistory) throw new Error('No ledger is open');
    return coinHistory.append(roomId, ledger.head, op, fields, (type, content) =>
      haloMatrix.sendCustomEvent(roomId, type, content),
    );
  }

  async function handleCreateLedger() {
    if (!coinHistory) return;
    if (!isEncrypted) {
      setError('Halo Coin requires an encrypted room to keep balances private.');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      const supplyCap = capStr.trim() ? parseCoinAmount(capStr, decimals) : undefined;
      if (supplyCap === null) {
        setError('Enter a positive supply cap, or leave it empty.');
        return;
      }
      const genesis = buildCoinGenesisContent({
        currency: { code: code.trim().toUpperCase(), name: name.trim(), decimals },
        coordinator: { user: myUserId, device: myDeviceId },
        supplyCap,
      });
      // Two ledgers would compete: everyone uses the earliest one, whatever this device can see of it.
      await coinHistory.requireNoLedger(roomId);
      await haloMatrix.createCoinLedger(roomId, genesis);
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The ledger couldn't be created."));
    } finally {
      setBusy(false);
    }
  }

  async function handleMint() {
    if (!ledger || !isCoordinatorDevice) return;
    const recipient = targetUser.trim() || myUserId;
    const amt = parseCoinAmount(amountStr, ledger.currency.decimals);
    if (amt === null) {
      setError('Enter a positive amount.');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      await append('mint', { to: recipient, amount: amt });
      setAmountStr('');
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The points couldn't be added."));
    } finally {
      setBusy(false);
    }
  }

  async function handleSendTransferIntent() {
    if (!ledger || !canWrite || !coinHistory) return;
    const recipient = targetUser.trim();
    const amt = parseCoinAmount(amountStr, ledger.currency.decimals);
    if (!recipient.startsWith('@') || recipient === myUserId || amt === null) {
      setError('Enter a valid recipient Matrix ID and positive amount.');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      await coinHistory.requireVerified();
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
      setError(coinErrorText(err, "The request couldn't be sent."));
    } finally {
      setBusy(false);
    }
  }

  async function handleSettleIntent(intentId: string, from: string, to: string, amount: number) {
    if (!ledger || !isCoordinatorDevice) return;
    setError(null);
    setBusy(true);
    try {
      const after = await append('transfer', { intent: intentId, from, to, amount });
      // Also emit visible `manage.coin` transfer notice
      const notice = buildCoinNoticeRootContent({
        ledger: ledger.genesisEventId,
        seq: after.head.seq,
        hash: after.head.hash,
        from,
        to,
        amount,
        code: ledger.currency.code,
        decimals: ledger.currency.decimals,
      });
      await haloMatrix.sendCustomEvent(roomId, 'm.room.message', notice).catch(() => {
        // The points have moved: only the message about it is missing.
        setError("The transfer is settled, but the message about it couldn't be posted.");
      });
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The request couldn't be settled."));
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

        {isEncrypted && coin?.needsVerification && (
          <p role="note" className="text-xs text-[var(--halo-text-secondary)]">{COIN_NOT_VERIFIED_TEXT}</p>
        )}
        {isEncrypted &&
          coin?.changedIdentities.map((userId) => (
            <div key={userId} role="alert" className="flex items-center justify-between gap-3 text-xs text-[var(--halo-text-secondary)]">
              <span>
                The identity of {userId} changed. Nothing they send counts here until you accept it. Check with them another way
                first.
              </span>
              <Button size="small" variant="secondary" disabled={busy} onClick={() => void handleAcceptIdentity(userId)}>
                Accept
              </Button>
            </div>
          ))}

        {!isEncrypted ? (
          <div className="rounded-[var(--halo-radius-medium)] border border-[var(--halo-warning)]/40 bg-[var(--halo-warning)]/10 p-4 text-xs flex items-start gap-2.5">
            <Lock className="h-4 w-4 shrink-0 text-[var(--halo-warning)] mt-0.5" />
            <div>
              <div className="font-semibold">Encrypted Room Required</div>
              <p className="text-[var(--halo-text-secondary)] mt-0.5">
                Halo Coin ledgers only operate in End-to-End Encrypted rooms to protect balances and config from homeservers.
              </p>
            </div>
          </div>
        ) : !ledger && coin?.unreadable ? (
          <p role="status" className="text-xs text-[var(--halo-text-secondary)]">
            This room has a points ledger, but this device can&apos;t read how it started, or can&apos;t tell who started it. So no
            balance is shown and nothing can be sent.
          </p>
        ) : !ledger && coin?.read === 'failed' ? (
          <CoinReadFailed onRetry={handleRetry} />
        ) : !ledger && coin?.read !== 'done' ? (
          <p role="status" className="text-xs text-[var(--halo-text-secondary)]">{COIN_STATUS_TEXT.rebuilding.label}</p>
        ) : !ledger ? (
          <div className="space-y-3">
            <p className="text-xs text-[var(--halo-text-secondary)]">
              No Halo Coin ledger was found in this room. Initialize one pinned to this device ({myDeviceId}).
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
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-[var(--halo-radius-medium)] bg-[var(--halo-bg-secondary)] p-3.5">
              <div>
                <div className="font-semibold text-base">
                  {ledger.currency.name} ({ledger.currency.code})
                </div>
                <div className="text-xs text-[var(--halo-text-secondary)]">
                  {showsBalances && <>Supply: {formatCoinAmount(ledger.supply, ledger.currency)} · </>}Head #{ledger.head.seq} · Epoch {ledger.epoch}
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
                {COIN_STATUS_TEXT[ledger.status].label}
              </HaloPill>
            </div>
            {coin?.read === 'failed' ? (
              <CoinReadFailed onRetry={handleRetry} />
            ) : (
              coinExplanation(ledger) && (
                <p role="status" className="text-xs text-[var(--halo-text-secondary)]">
                  {coinExplanation(ledger)}
                </p>
              )
            )}

            {showsBalances && (
              <div className="space-y-1.5">
                <div className="text-xs font-semibold text-[var(--halo-text-secondary)]">{ledger.status === 'complete' ? 'Verified Balances' : 'Last Verified Balances'}</div>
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
            )}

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
                          {intent.sender.split(':')[0]} → {intent.action === 'transfer' ? intent.to.split(':')[0] : 'burn'}:{' '}
                          {formatCoinAmount(intent.amount, ledger.currency)}
                        </div>
                        {intent.memo && <div className="text-[11px] text-[var(--halo-text-secondary)]">{intent.memo}</div>}
                      </div>
                      {isCoordinatorDevice && intent.action === 'transfer' && (
                        <Button
                          size="small"
                          variant="accent"
                          disabled={busy || !canWrite}
                          onClick={() => void handleSettleIntent(intent.eventId, intent.sender, intent.to, intent.amount)}
                        >
                          Settle
                        </Button>
                      )}
                    </div>
                  ))}
                </div>
              </div>
            )}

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
                <Button size="compact" variant="accent" disabled={busy || !canWrite} onClick={() => void handleSendTransferIntent()}>
                  <Send className="h-3.5 w-3.5" /> Request Transfer
                </Button>
                {isCoordinatorDevice && (
                  <Button size="compact" variant="secondary" disabled={busy || !canMint} onClick={() => void handleMint()}>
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

function CoinReadFailed({ onRetry }: { onRetry: () => Promise<void> }) {
  return (
    <div role="alert" className="flex items-center justify-between gap-3 text-xs text-[var(--halo-text-secondary)]">
      <span>The ledger couldn&apos;t be read from the server.</span>
      <Button size="small" variant="secondary" onClick={() => void onRetry()}>
        Retry
      </Button>
    </div>
  );
}
