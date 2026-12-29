import { useState } from 'react';
import { Coins, Flame, Lock, Send, ShieldAlert, ShieldCheck, Sparkles, X } from 'lucide-react';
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
import type { CoinChainEntry } from '@/domain/coin/reducer';
import { buildCoinNoticeRootContent } from '@/domain/interactive/coinNotice';
import { generateUuid } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import type { CoinRoomView, CoinSettlementOp } from '@/matrix/coinHistory';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';
import { IdentityNotices } from '@/features/identity/IdentityNotices';
import { CoinEntryModal } from './CoinEntryModal';
import { COIN_STATUS_TEXT, coinErrorText, coinExplanation } from './coinText';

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
  const [selectedEntry, setSelectedEntry] = useState<CoinChainEntry | null>(null);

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

  const isMember = roomMembers.length === 0 || roomMembers.includes(myUserId);
  const isCoordinatorDevice =
    Boolean(ledger) &&
    ledger!.coordinator.user === myUserId &&
    ledger!.coordinator.device === myDeviceId;

  const canWrite = isMember && ledger?.status === 'complete';
  const canMint = isMember && (canWrite || (ledger !== null && isCoordinatorDevice && ledger.isHeldByUnprovenOnly));
  const showsBalances = ledger !== null && ledger.status !== 'incomplete' && ledger.status !== 'rebuilding';

  async function handleRetry() {
    await coinHistory?.refresh(roomId);
    await onUpdated();
  }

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
    if (!isMember) {
      setError('You must be a member of this room to create a ledger.');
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
      await coinHistory.requireNoLedger(roomId);
      await haloMatrix.createCoinLedger(roomId, genesis);
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The ledger couldn't be created."));
    } finally {
      setBusy(false);
    }
  }

  async function handleMint(toTreasury = false) {
    if (!ledger || !isCoordinatorDevice) return;
    const recipient = toTreasury ? 'treasury' : targetUser.trim() || myUserId;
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

  async function handleSendBurnIntent() {
    if (!ledger || !canWrite || !coinHistory) return;
    const amt = parseCoinAmount(amountStr, ledger.currency.decimals);
    if (amt === null) {
      setError('Enter a positive amount to give back.');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      await coinHistory.requireVerified();
      const content = buildCoinIntentContent({
        genesisEventId: ledger.genesisEventId,
        opId: generateUuid(),
        action: 'burn',
        amount: amt,
        memo: memo.trim() || undefined,
      });
      await haloMatrix.sendCustomEvent(roomId, COIN_EVENT_TYPES.intent, content);
      setAmountStr('');
      setMemo('');
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The give-back request couldn't be sent."));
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
        setError("The transfer is settled, but the message about it couldn't be posted.");
      });
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The request couldn't be settled."));
    } finally {
      setBusy(false);
    }
  }

  async function handleSettleBurn(intentId: string, from: string, amount: number) {
    if (!ledger || !isCoordinatorDevice) return;
    setError(null);
    setBusy(true);
    try {
      await append('burn', { intent: intentId, from, amount });
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The burn request couldn't be settled."));
    } finally {
      setBusy(false);
    }
  }

  async function handleRejectIntent(intentId: string) {
    if (!ledger || !isCoordinatorDevice) return;
    setError(null);
    setBusy(true);
    try {
      await append('reject', { intent: intentId, reason: 'declined' });
      await onUpdated();
    } catch (err) {
      setError(coinErrorText(err, "The request couldn't be rejected."));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,620px)] max-h-[88vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Coins className="h-5 w-5 text-[var(--halo-warning)]" /> Halo Coin Ledger
          </DialogTitle>
          <DialogDescription>
            Encrypted timeline hash-chain ledger (HCP v1) — zero backend, device-pinned coordinator.
          </DialogDescription>
        </DialogHeader>

        {isEncrypted && coin && <IdentityNotices needsVerification={coin.needsVerification} changed={coin.changedIdentities} />}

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
            <Button variant="accent" className="w-full" disabled={busy || !isMember} onClick={() => void handleCreateLedger()}>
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
                <div className="text-xs font-semibold text-[var(--halo-text-secondary)]">
                  {ledger.status === 'complete' ? 'Verified Balances' : 'Last Verified Balances'}
                </div>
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
                  Pending Requests ({ledger.pendingIntents.length})
                </div>
                <div className="space-y-1.5">
                  {ledger.pendingIntents.map((intent) => (
                    <div
                      key={intent.eventId}
                      className="flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-border)] px-3 py-2 text-xs"
                    >
                      <div className="min-w-0">
                        <div className="font-medium truncate">
                          {intent.sender.split(':')[0]} → {intent.action === 'transfer' ? intent.to.split(':')[0] : 'give back'}:{' '}
                          {formatCoinAmount(intent.amount, ledger.currency)}
                        </div>
                        {intent.memo && <div className="text-[11px] text-[var(--halo-text-secondary)]">{intent.memo}</div>}
                      </div>
                      {isCoordinatorDevice && (
                        <div className="flex items-center gap-1 shrink-0">
                          {intent.action === 'transfer' ? (
                            <Button
                              size="small"
                              variant="accent"
                              disabled={busy || !canWrite}
                              onClick={() => void handleSettleIntent(intent.eventId, intent.sender, intent.to, intent.amount)}
                            >
                              Settle
                            </Button>
                          ) : (
                            <Button
                              size="small"
                              variant="accent"
                              disabled={busy || !canWrite}
                              onClick={() => void handleSettleBurn(intent.eventId, intent.sender, intent.amount)}
                            >
                              Settle Burn
                            </Button>
                          )}
                          <Button
                            size="iconSm"
                            variant="ghost"
                            title="Reject request"
                            disabled={busy || !canWrite}
                            onClick={() => void handleRejectIntent(intent.eventId)}
                          >
                            <X className="h-3.5 w-3.5 text-[var(--halo-danger)]" />
                          </Button>
                        </div>
                      )}
                    </div>
                  ))}
                </div>
              </div>
            )}

            <div className="space-y-2 pt-2 border-t border-[var(--halo-border)]">
              <div className="text-xs font-semibold text-[var(--halo-text-secondary)]">
                Transfer, Give Back, or Mint ({isCoordinatorDevice ? 'Coordinator Device Active' : `Coordinator: ${ledger.coordinator.device}`})
              </div>
              <div className="grid grid-cols-2 gap-2">
                <Input value={targetUser} onChange={(e) => setTargetUser(e.target.value)} placeholder="@recipient:server" className="h-9 text-xs" />
                <Input type="number" step="any" value={amountStr} onChange={(e) => setAmountStr(e.target.value)} placeholder={`Amount (${ledger.currency.code})`} className="h-9 text-xs" />
              </div>
              <Input value={memo} onChange={(e) => setMemo(e.target.value)} placeholder="Optional memo…" className="h-9 text-xs" />
              {error && <p role="alert" className="text-xs text-[var(--halo-danger)]">{error}</p>}
              <div className="flex flex-wrap gap-2">
                <Button size="compact" variant="accent" disabled={busy || !canWrite} onClick={() => void handleSendTransferIntent()}>
                  <Send className="h-3.5 w-3.5" /> Request Transfer
                </Button>
                <Button size="compact" variant="secondary" disabled={busy || !canWrite} onClick={() => void handleSendBurnIntent()}>
                  <Flame className="h-3.5 w-3.5" /> Give Back
                </Button>
                {isCoordinatorDevice && (
                  <>
                    <Button size="compact" variant="secondary" disabled={busy || !canMint} onClick={() => void handleMint(false)}>
                      Mint to User
                    </Button>
                    <Button size="compact" variant="secondary" disabled={busy || !canMint} onClick={() => void handleMint(true)}>
                      Mint to Treasury
                    </Button>
                  </>
                )}
              </div>
            </div>

            {ledger.entries.length > 0 && (
              <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
                <div className="text-xs font-semibold text-[var(--halo-text-secondary)]">
                  Ledger History ({ledger.entries.length})
                </div>
                <div className="max-h-48 overflow-y-auto rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
                  {[...ledger.entries].reverse().map((entry) => {
                    const op = entry.operation;
                    const to = 'to' in op ? op.to : undefined;
                    const amount = 'amount' in op ? op.amount : undefined;
                    return (
                      <button
                        key={entry.eventId}
                        type="button"
                        onClick={() => setSelectedEntry(entry)}
                        className="w-full flex items-center justify-between gap-2 px-3 py-2 text-xs text-left hover:bg-[var(--halo-bg-secondary)] cursor-pointer"
                      >
                        <span className="truncate">
                          <span className="font-mono text-[10px] text-[var(--halo-text-secondary)] mr-1.5">#{entry.seq}</span>
                          <span className="capitalize font-medium">{op.op.replace('_', ' ')}</span>
                          {to && <span className="text-[var(--halo-text-secondary)]"> → {to.split(':')[0]}</span>}
                        </span>
                        <span className="font-semibold tabular-nums shrink-0">
                          {amount !== undefined ? formatCoinAmount(amount, ledger.currency) : ''}
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>
            )}
          </div>
        )}
      </DialogContent>

      {ledger && (
        <CoinEntryModal
          open={selectedEntry !== null}
          onOpenChange={(openNow) => {
            if (!openNow) setSelectedEntry(null);
          }}
          entry={selectedEntry}
          prevHash={
            selectedEntry
              ? ledger.entries[ledger.entries.findIndex((e) => e.eventId === selectedEntry.eventId) - 1]?.hash
              : undefined
          }
          currency={ledger.currency}
        />
      )}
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
