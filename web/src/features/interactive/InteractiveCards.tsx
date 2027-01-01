import { useEffect, useMemo, useState } from 'react';
import {
  Check,
  CheckCircle2,
  Coins,
  Dices,
  Gift,
  Plus,
  RotateCw,
  ShieldAlert,
  ShieldCheck,
  Trash2,
} from 'lucide-react';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import { Input } from '@/components/ui/input';
import type { DiceState } from '@/domain/interactive/dice';
import { buildListOp, type ListState } from '@/domain/interactive/list';
import { buildLedgerOp, formatMinorAmount, minorUnitsDigits, parseMinorAmount, type LedgerState } from '@/domain/interactive/ledger';
import { buildWheelSpinOp, type WheelState } from '@/domain/interactive/wheel';
import { buildCardOp, computeCardStatus, type CardOpName, type CardState } from '@/domain/interactive/card';
import { verifyCoinNotice, type CoinNotice } from '@/domain/interactive/coinNotice';
import { buildPollEndContent, buildPollResponseContent, type PollState } from '@/domain/interactive/poll';
import { formatCoinAmount } from '@/domain/coin/protocol';
import type { CoinLedgerState } from '@/domain/coin/reducer';
import type { LifeShareSnapshot } from '@/domain/lifeshare/codec';
import { formatDueDayLabel, isDueDayOverdue } from '@/domain/interactive/dueDay';
import { allowedCardOps, resolveCardArtwork } from '@/domain/interactive/cardCatalog';
import { CardDetailModal } from '@/features/cards/CardDetailModal';
import { CoinEntryModal } from '@/features/coin/CoinEntryModal';
import type { CoinChainEntry } from '@/domain/coin/reducer';
import { cn, generateRandomId, generateUuid } from '@/lib/utils';
import { DeviceNotVerifiedError, haloMatrix } from '@/matrix/client';
import { useMatrixStore } from '@/stores/matrixStore';

/** Until the server has a card's message, its id is temporary, and the SDK refuses anything that points at it: a vote would be lost. */
const isOnServer = (cardEventId: string) => cardEventId.startsWith('$');

/**
 * What this device sends for the card would be lost or count for nobody, so the card's buttons are off. So is what starts a draft:
 * the row is a new one once the real id arrives, and the draft would go with the old one.
 */
function useIsHeldBack(cardEventId: string): boolean {
  const needsVerification = useMatrixStore((state) => state.activeTrust.needsVerification);
  return needsVerification || !isOnServer(cardEventId);
}

const failureText = (cause: unknown) => (cause instanceof DeviceNotVerifiedError ? cause.message : 'Not sent. Try again.');

function ActionFailure({ text, className = 'text-[var(--halo-danger)]' }: { text: string | null; className?: string }) {
  return text && <p role="alert" className={cn('text-[11px]', className)}>{text}</p>;
}

export function PollCard({
  roomId,
  poll,
  myUserId,
}: {
  roomId: string;
  poll: PollState;
  myUserId: string;
}) {
  const [sending, setBusy] = useState(false);
  const [failure, setFailure] = useState<string | null>(null);
  // Anyone's vote counts, so an unverified device may vote too.
  const busy = sending || !isOnServer(poll.eventId);
  const myVotes = poll.votesByUser.get(myUserId) ?? [];
  const showResults = poll.ended || poll.kind === 'disclosed';

  async function vote(answerId: string) {
    if (poll.ended || busy) return;
    setBusy(true);
    setFailure(null);
    try {
      let next: string[];
      if (poll.maxSelections === 1) {
        next = myVotes.includes(answerId) ? [] : [answerId];
      } else {
        next = myVotes.includes(answerId)
          ? myVotes.filter((id) => id !== answerId)
          : [...myVotes, answerId].slice(0, poll.maxSelections);
      }
      const { eventType, content } = buildPollResponseContent(poll.eventId, next);
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusy(false);
    }
  }

  async function endPoll() {
    if (busy || poll.ended) return;
    if (!window.confirm('End this poll? Nobody will be able to vote after this.')) return;
    setBusy(true);
    setFailure(null);
    try {
      const { eventType, content } = buildPollEndContent(poll.eventId, `Poll ended: ${poll.question}`);
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="w-full max-w-[340px] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-2.5">
      <div className="flex items-start justify-between gap-2">
        <div className="font-semibold text-sm leading-snug">{poll.question}</div>
        <HaloPill tone={poll.ended ? 'neutral' : 'accent'}>
          {poll.ended ? 'Ended' : poll.kind === 'undisclosed' ? 'Secret' : 'Poll'}
        </HaloPill>
      </div>

      <div className="space-y-1.5">
        {poll.answers.map((ans) => {
          const count = poll.voteCounts.get(ans.id) ?? 0;
          const pct = poll.totalVoters > 0 ? Math.round((count / poll.totalVoters) * 100) : 0;
          const selected = myVotes.includes(ans.id);
          return (
            <button
              key={ans.id}
              type="button"
              disabled={poll.ended || busy}
              onClick={() => void vote(ans.id)}
              className={cn(
                'relative w-full overflow-hidden rounded-lg border px-3 py-2 text-left text-xs transition-colors cursor-pointer disabled:cursor-default',
                !isOnServer(poll.eventId) && 'opacity-45',
                selected
                  ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/8'
                  : 'border-[var(--halo-border)] hover:border-[var(--halo-border-strong)]',
              )}
            >
              {showResults && (
                <div
                  className="pointer-events-none absolute inset-y-0 left-0 bg-[var(--halo-accent)]/14 transition-all"
                  style={{ width: `${pct}%` }}
                />
              )}
              <div className="relative flex items-center justify-between gap-2">
                <span className="font-medium flex items-center gap-1.5">
                  {selected && <Check className="h-3.5 w-3.5 text-[var(--halo-accent)]" />}
                  {ans.text}
                </span>
                {showResults && (
                  <span className="text-[11px] text-[var(--halo-text-secondary)] tabular-nums">
                    {count} ({pct}%)
                  </span>
                )}
              </div>
            </button>
          );
        })}
      </div>

      <div className="flex items-center justify-between text-[11px] text-[var(--halo-text-secondary)] pt-0.5">
        <span>
          {poll.totalVoters} {poll.totalVoters === 1 ? 'vote' : 'votes'}
          {poll.maxSelections > 1 ? ` · up to ${poll.maxSelections}` : ''}
        </span>
        {!poll.ended && poll.creator === myUserId && (
          <button
            type="button"
            disabled={busy}
            onClick={() => void endPoll()}
            className="text-[var(--halo-danger)] hover:underline cursor-pointer disabled:pointer-events-none disabled:opacity-45"
          >
            End poll
          </button>
        )}
      </div>
      <ActionFailure text={failure} />
    </div>
  );
}

export function ListCard({
  roomId,
  list,
  myUserId,
  roomMembers = [],
}: {
  roomId: string;
  list: ListState;
  myUserId: string;
  roomMembers?: string[];
}) {
  const [newText, setNewText] = useState('');
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editDraft, setEditDraft] = useState('');
  const [dueDraft, setDueDraft] = useState('');
  const [assignDraft, setAssignDraft] = useState('');
  const isHeldBack = useIsHeldBack(list.eventId);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [failure, setFailure] = useState<string | null>(null);

  const doneCount = list.items.filter((i) => i.checked).length;

  async function saveItemEdit(itemId: string, currentAssignee?: string, currentDue?: string) {
    if (list.closed || busyId || isHeldBack) return;
    const item = list.items.find((i) => i.id === itemId);
    if (!item) return;
    setBusyId(itemId);
    setFailure(null);
    try {
      const trimmed = editDraft.trim();
      if (trimmed && trimmed !== item.text) {
        const { eventType, content } = buildListOp({
          rootEventId: list.eventId,
          op: 'item.edit',
          opId: generateUuid(),
          data: { item: itemId, text: trimmed },
        });
        await haloMatrix.sendCustomEvent(roomId, eventType, content);
      }
      if ((dueDraft || undefined) !== currentDue) {
        const { eventType, content } = buildListOp({
          rootEventId: list.eventId,
          op: 'item.due',
          opId: generateUuid(),
          data: { item: itemId, due: dueDraft || null },
        });
        await haloMatrix.sendCustomEvent(roomId, eventType, content);
      }
      if ((assignDraft || undefined) !== currentAssignee) {
        const notify =
          assignDraft && assignDraft !== myUserId
            ? {
                body: `📋 Assigned "${trimmed || item.text}" to ${assignDraft.split(':')[0]}`,
                mentions: [assignDraft],
              }
            : undefined;
        const { eventType, content } = buildListOp({
          rootEventId: list.eventId,
          op: 'item.assign',
          opId: generateUuid(),
          data: { item: itemId, assignee: assignDraft || null },
          notify,
        });
        await haloMatrix.sendCustomEvent(roomId, eventType, content);
      }
      setEditingId(null);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusyId(null);
    }
  }

  async function toggleCheck(itemId: string, checked: boolean) {
    if (list.closed || busyId || isHeldBack) return;
    setBusyId(itemId);
    setFailure(null);
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: 'item.check',
        opId: generateUuid(),
        data: { item: itemId, checked },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusyId(null);
    }
  }

  async function addItem() {
    const trimmed = newText.trim();
    if (!trimmed || list.closed || busyId || isHeldBack) return;
    setBusyId('add');
    setFailure(null);
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: 'item.add',
        opId: generateUuid(),
        data: { item: { id: generateRandomId(6), text: trimmed } },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
      setNewText('');
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusyId(null);
    }
  }

  async function removeItem(itemId: string) {
    if (list.closed || busyId || isHeldBack) return;
    setBusyId(itemId);
    setFailure(null);
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: 'item.remove',
        opId: generateUuid(),
        data: { item: itemId },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusyId(null);
    }
  }

  async function toggleClosed() {
    if (isHeldBack) return;
    setBusyId('close');
    setFailure(null);
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: list.closed ? 'list.reopen' : 'list.close',
        opId: generateUuid(),
        data: {},
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div className="w-full max-w-[360px] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-2.5">
      <div className="flex items-center justify-between gap-2">
        <div className="font-semibold text-sm flex items-center gap-1.5">
          <CheckCircle2 className="h-4 w-4 text-[var(--halo-accent)]" />
          <span>{list.title}</span>
        </div>
        <HaloPill tone={list.closed ? 'neutral' : 'success'}>
          {doneCount}/{list.items.length}
        </HaloPill>
      </div>

      <div className="space-y-1">
        {list.items.map((item) => {
          const canEdit = myUserId === list.creator || myUserId === item.creator;
          const canDelete = canEdit;
          const dueLabel = formatDueDayLabel(item.due, { isDone: item.checked });
          const overdue = isDueDayOverdue(item.due, item.checked);
          const isEditing = editingId === item.id;
          return (
            <div key={item.id} className="space-y-1">
              <div className="group flex items-start gap-2 rounded-lg px-2 py-1.5 hover:bg-[var(--halo-secondary-bg)]">
                <button
                  type="button"
                  disabled={list.closed || isHeldBack || busyId === item.id}
                  onClick={() => void toggleCheck(item.id, !item.checked)}
                  className={cn(
                    'mt-0.5 h-4 w-4 shrink-0 rounded border flex items-center justify-center transition-colors cursor-pointer disabled:cursor-default',
                    isHeldBack && 'opacity-45',
                    item.checked
                      ? 'bg-[var(--halo-success)] border-[var(--halo-success)] text-[var(--halo-on-success)]'
                      : 'border-[var(--halo-border-strong)]',
                  )}
                >
                  {item.checked && <Check className="h-3 w-3" />}
                </button>
                <div className="flex-1 min-w-0">
                  <div
                    className={cn(
                      'text-xs leading-snug break-words',
                      item.checked && 'line-through text-[var(--halo-text-secondary)]',
                    )}
                  >
                    {item.text}
                  </div>
                  {(dueLabel || item.assignee) && (
                    <div className="flex flex-wrap items-center gap-1.5 mt-0.5 text-[10px]">
                      {dueLabel && (
                        <span
                          className={cn(
                            'rounded px-1.5 py-0.2',
                            overdue
                              ? 'bg-[var(--halo-danger)]/15 text-[var(--halo-danger)] font-medium'
                              : 'bg-[var(--halo-secondary-bg)] text-[var(--halo-text-secondary)]',
                          )}
                        >
                          {dueLabel}
                        </span>
                      )}
                      {item.assignee && (
                        <span className="rounded bg-[var(--halo-accent)]/12 px-1.5 py-0.2 text-[var(--halo-accent)] font-medium">
                          {item.assignee.split(':')[0]}
                        </span>
                      )}
                    </div>
                  )}
                </div>
                {canEdit && !list.closed && (
                  <button
                    type="button"
                    disabled={isHeldBack}
                    onClick={() => {
                      if (isEditing) {
                        setEditingId(null);
                      } else {
                        setEditingId(item.id);
                        setEditDraft(item.text);
                        setDueDraft(item.due ?? '');
                        setAssignDraft(item.assignee ?? '');
                      }
                    }}
                    aria-label="Edit item"
                    className="opacity-0 group-hover:opacity-100 text-[10px] text-[var(--halo-text-secondary)] hover:text-[var(--halo-accent)] cursor-pointer disabled:hidden"
                  >
                    Edit
                  </button>
                )}
                {canDelete && !list.closed && (
                  <button
                    type="button"
                    disabled={isHeldBack}
                    onClick={() => void removeItem(item.id)}
                    aria-label="Remove item"
                    className="opacity-0 group-hover:opacity-100 text-[var(--halo-text-secondary)] hover:text-[var(--halo-danger)] cursor-pointer disabled:hidden"
                  >
                    <Trash2 className="h-3.5 w-3.5" />
                  </button>
                )}
              </div>
              {isEditing && (
                <div className="ml-6 space-y-1.5 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-2 text-xs">
                  <Input
                    value={editDraft}
                    onChange={(e) => setEditDraft(e.target.value)}
                    placeholder="Item text"
                    className="h-7 text-xs"
                  />
                  <div className="grid grid-cols-2 gap-1.5">
                    <input
                      type="date"
                      value={dueDraft}
                      onChange={(e) => setDueDraft(e.target.value)}
                      aria-label="Due date"
                      className="h-7 rounded border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-2 text-[11px]"
                    />
                    <select
                      value={assignDraft}
                      onChange={(e) => setAssignDraft(e.target.value)}
                      aria-label="Assignee"
                      className="h-7 rounded border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-1.5 text-[11px]"
                    >
                      <option value="">Unassigned</option>
                      {[...new Set([myUserId, ...roomMembers])].map((m) => (
                        <option key={m} value={m}>
                          {m.split(':')[0]}
                        </option>
                      ))}
                    </select>
                  </div>
                  <div className="flex justify-end gap-1.5">
                    <Button size="small" variant="ghost" onClick={() => setEditingId(null)} className="h-6 px-2 text-[11px]">
                      Cancel
                    </Button>
                    <Button
                      size="small"
                      variant="accent"
                      disabled={busyId === item.id}
                      onClick={() => void saveItemEdit(item.id, item.assignee, item.due)}
                      className="h-6 px-2 text-[11px]"
                    >
                      Save
                    </Button>
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>

      {!list.closed && (
        <div className="flex items-center gap-1.5 pt-1">
          <Input
            value={newText}
            disabled={isHeldBack}
            onChange={(e) => setNewText(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                void addItem();
              }
            }}
            placeholder="Add item…"
            className="h-8 text-xs"
          />
          <Button size="iconSm" variant="accent" onClick={() => void addItem()} disabled={!newText.trim() || isHeldBack || busyId === 'add'}>
            <Plus className="h-3.5 w-3.5" />
          </Button>
        </div>
      )}

      {list.creator === myUserId && (
        <div className="flex justify-end">
          <button
            type="button"
            disabled={isHeldBack}
            onClick={() => void toggleClosed()}
            className="text-[11px] text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer disabled:pointer-events-none disabled:opacity-45"
          >
            {list.closed ? 'Reopen list' : 'Close list'}
          </button>
        </div>
      )}
      <ActionFailure text={failure} />
    </div>
  );
}

export function LedgerCard({
  roomId,
  ledger,
  myUserId,
  roomMembers,
}: {
  roomId: string;
  ledger: LedgerState;
  myUserId: string;
  roomMembers: string[];
}) {
  const allMembers = useMemo(
    () => [...new Set([myUserId, ...roomMembers].filter(Boolean))].slice(0, 50),
    [myUserId, roomMembers],
  );
  const [adding, setAdding] = useState(false);
  const [desc, setDesc] = useState('');
  const [amountStr, setAmountStr] = useState('');
  const [payer, setPayer] = useState(myUserId);
  const [splitMode, setSplitMode] = useState<'equal' | 'amounts'>('equal');
  const [selectedMembers, setSelectedMembers] = useState<string[]>(allMembers);
  const [customShares, setCustomShares] = useState<Record<string, string>>({});
  const [showVoided, setShowVoided] = useState(false);
  const [showAll, setShowAll] = useState(false);
  const isHeldBack = useIsHeldBack(ledger.eventId);
  const [sending, setBusy] = useState(false);
  const [failure, setFailure] = useState<string | null>(null);
  const busy = sending || isHeldBack;

  const [amountError, setAmountError] = useState<string | null>(null);
  const digits = minorUnitsDigits(ledger.currency);
  const amountStep = digits === 0 ? '1' : `0.${'0'.repeat(digits - 1)}1`;

  const visibleEntries = showVoided ? ledger.entries : ledger.entries.filter((e) => !e.voided);
  const displayedEntries = showAll ? visibleEntries : visibleEntries.slice(-5);
  const totalSpentMinor = ledger.entries.reduce(
    (sum, e) => (!e.voided && e.kind === 'expense' ? sum + e.amountMinor : sum),
    0,
  );
  const myBalance = ledger.balances.get(myUserId) ?? 0;

  async function addExpense() {
    setAmountError(null);
    const amountMinor = parseMinorAmount(amountStr, ledger.currency);
    if (!desc.trim()) return;
    if (amountMinor === null) {
      setAmountError(digits === 0 ? 'Enter a whole positive amount.' : `Enter a positive amount (up to ${digits} decimals).`);
      return;
    }

    let split: { type: 'equal'; between: string[] } | { type: 'amounts'; shares: Record<string, number> };
    if (splitMode === 'equal') {
      const between = selectedMembers.length > 0 ? selectedMembers : allMembers;
      split = { type: 'equal', between };
    } else {
      const shares: Record<string, number> = {};
      let sum = 0;
      for (const m of allMembers) {
        const raw = (customShares[m] ?? '').trim();
        if (!raw || raw === '0') continue;
        const val = parseMinorAmount(raw, ledger.currency);
        if (val === null) {
          setAmountError(`Invalid custom share for ${m.split(':')[0]}.`);
          return;
        }
        shares[m] = val;
        sum += val;
      }
      if (sum !== amountMinor) {
        setAmountError(`Custom shares must total ${formatMinorAmount(amountMinor, ledger.currency)}.`);
        return;
      }
      split = { type: 'amounts', shares };
    }

    setBusy(true);
    setFailure(null);
    try {
      const { eventType, content } = buildLedgerOp({
        rootEventId: ledger.eventId,
        op: 'expense.add',
        opId: generateUuid(),
        data: {
          expense: {
            id: generateRandomId(6),
            payer: payer || myUserId,
            amount_minor: amountMinor,
            description: desc.trim(),
            split,
          },
        },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
      setDesc('');
      setAmountStr('');
      setCustomShares({});
      setAdding(false);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusy(false);
    }
  }

  async function voidEntry(kind: 'expense' | 'settlement', id: string) {
    if (!window.confirm(`Void this ${kind}?`)) return;
    setBusy(true);
    setFailure(null);
    try {
      const { eventType, content } = buildLedgerOp({
        rootEventId: ledger.eventId,
        op: kind === 'expense' ? 'expense.void' : 'settle.void',
        opId: generateUuid(),
        data: kind === 'expense' ? { expense: id } : { settlement: id },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusy(false);
    }
  }

  async function settleTransfer(from: string, to: string, amountMinor: number) {
    setBusy(true);
    setFailure(null);
    try {
      const { eventType, content } = buildLedgerOp({
        rootEventId: ledger.eventId,
        op: 'settle.add',
        opId: generateUuid(),
        data: {
          settlement: {
            id: generateRandomId(6),
            from,
            to,
            amount_minor: amountMinor,
          },
        },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setBusy(false);
    }
  }

  const hasVoided = ledger.entries.some((e) => e.voided);

  return (
    <div className="w-full max-w-[380px] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-3">
      <div className="flex items-center justify-between gap-2">
        <div className="font-semibold text-sm flex items-center gap-1.5">
          <Coins className="h-4 w-4 text-[var(--halo-warning)]" />
          <span>{ledger.title}</span>
        </div>
        <HaloPill tone="neutral">{ledger.currency}</HaloPill>
      </div>

      <div className="flex items-center justify-between text-[11px] rounded-lg bg-[var(--halo-bg-secondary)] px-2.5 py-1.5">
        <span className="text-[var(--halo-text-secondary)]">
          Total: <strong className="text-[var(--halo-text-primary)]">{formatMinorAmount(totalSpentMinor, ledger.currency)}</strong>
        </span>
        <span className={cn('font-semibold tabular-nums', myBalance > 0 ? 'text-[var(--halo-success)]' : myBalance < 0 ? 'text-[var(--halo-danger)]' : 'text-[var(--halo-text-secondary)]')}>
          {myBalance > 0
            ? `Owed ${formatMinorAmount(myBalance, ledger.currency)}`
            : myBalance < 0
              ? `Owe ${formatMinorAmount(-myBalance, ledger.currency)}`
              : 'All square'}
        </span>
      </div>

      {visibleEntries.length === 0 ? (
        <p className="text-xs text-[var(--halo-text-secondary)]">No expenses recorded yet.</p>
      ) : (
        <div className="space-y-1 max-h-56 overflow-y-auto pr-1">
          {displayedEntries.map((e) => {
            const canVoid = !e.voided && (myUserId === e.addedBy || myUserId === ledger.creator);
            return (
              <div
                key={`${e.kind}:${e.id}`}
                className={cn(
                  'group flex items-center justify-between gap-2 text-xs py-1 border-b border-[var(--halo-border)]/50 last:border-0',
                  e.voided && 'line-through opacity-55',
                )}
              >
                <span className="truncate">
                  {e.kind === 'expense' ? `${e.description} (${e.payer.split(':')[0]})` : `Settled (${e.from.split(':')[0]} → ${e.to.split(':')[0]})`}
                </span>
                <span className="flex items-center gap-1.5 shrink-0">
                  <span className="font-medium tabular-nums">
                    {formatMinorAmount(e.amountMinor, ledger.currency)}
                  </span>
                  {canVoid && (
                    <button
                      type="button"
                      disabled={busy}
                      onClick={() => void voidEntry(e.kind, e.id)}
                      title="Void entry"
                      className="opacity-0 group-hover:opacity-100 text-[var(--halo-text-secondary)] hover:text-[var(--halo-danger)] cursor-pointer disabled:hidden"
                    >
                      <Trash2 className="h-3 w-3" />
                    </button>
                  )}
                </span>
              </div>
            );
          })}
          {(visibleEntries.length > 5 || hasVoided) && (
            <div className="flex items-center justify-between text-[10px] pt-1">
              {visibleEntries.length > 5 ? (
                <button type="button" onClick={() => setShowAll((v) => !v)} className="text-[var(--halo-accent)] hover:underline cursor-pointer">
                  {showAll ? 'Show recent' : `Show all (${visibleEntries.length})`}
                </button>
              ) : <span />}
              {hasVoided && (
                <button type="button" onClick={() => setShowVoided((v) => !v)} className="text-[var(--halo-text-secondary)] hover:underline cursor-pointer">
                  {showVoided ? 'Hide voided' : 'Show voided'}
                </button>
              )}
            </div>
          )}
        </div>
      )}

      {ledger.transfers.length > 0 && (
        <div className="rounded-lg bg-[var(--halo-bg-secondary)] p-2.5 space-y-1.5">
          <div className="text-[11px] font-semibold text-[var(--halo-text-secondary)]">Settle-up Plan</div>
          {ledger.transfers.map((t, i) => {
            const canSettle = myUserId === t.from || myUserId === t.to;
            return (
              <div key={i} className="flex items-center justify-between gap-2 text-xs">
                <span className="truncate">
                  {t.from.split(':')[0]} → {t.to.split(':')[0]}:{' '}
                  <strong>{formatMinorAmount(t.amountMinor, ledger.currency)}</strong>
                </span>
                {canSettle && (
                  <Button
                    size="small"
                    variant="secondary"
                    disabled={busy}
                    onClick={() => void settleTransfer(t.from, t.to, t.amountMinor)}
                    className="h-6 px-2 text-[11px]"
                  >
                    Mark paid
                  </Button>
                )}
              </div>
            );
          })}
        </div>
      )}

      {adding ? (
        <div className="space-y-2 pt-1 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-2.5">
          <Input value={desc} onChange={(e) => setDesc(e.target.value)} placeholder="Description (e.g. Dinner)" className="h-8 text-xs" />
          <div className="grid grid-cols-2 gap-1.5">
            <Input
              type="number"
              step={amountStep}
              min="0"
              value={amountStr}
              onChange={(e) => {
                setAmountStr(e.target.value);
                setAmountError(null);
              }}
              placeholder={`Amount (${ledger.currency})`}
              className="h-8 text-xs"
            />
            <select
              value={payer}
              onChange={(e) => setPayer(e.target.value)}
              aria-label="Paid by"
              className="h-8 rounded border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-2 text-xs"
            >
              {allMembers.map((m) => (
                <option key={m} value={m}>Paid by {m.split(':')[0]}</option>
              ))}
            </select>
          </div>
          <div className="flex gap-1.5 text-[11px]">
            <Button size="small" variant={splitMode === 'equal' ? 'accent' : 'secondary'} onClick={() => setSplitMode('equal')} className="h-6 px-2">
              Equal Split
            </Button>
            <Button size="small" variant={splitMode === 'amounts' ? 'accent' : 'secondary'} onClick={() => setSplitMode('amounts')} className="h-6 px-2">
              Custom Amounts
            </Button>
          </div>
          {splitMode === 'equal' ? (
            <div className="flex flex-wrap gap-1.5 text-[11px]">
              {allMembers.map((m) => (
                <label key={m} className="inline-flex items-center gap-1 rounded bg-[var(--halo-bg-primary)] px-2 py-0.5 cursor-pointer border border-[var(--halo-border)]">
                  <input
                    type="checkbox"
                    checked={selectedMembers.includes(m)}
                    onChange={() =>
                      setSelectedMembers((prev) =>
                        prev.includes(m) ? prev.filter((x) => x !== m) : [...prev, m],
                      )
                    }
                  />
                  <span>{m.split(':')[0]}</span>
                </label>
              ))}
            </div>
          ) : (
            <div className="space-y-1">
              {allMembers.map((m) => (
                <div key={m} className="flex items-center justify-between gap-2 text-[11px]">
                  <span className="truncate">{m.split(':')[0]}</span>
                  <Input
                    type="number"
                    step={amountStep}
                    min="0"
                    value={customShares[m] ?? ''}
                    onChange={(e) => setCustomShares((prev) => ({ ...prev, [m]: e.target.value }))}
                    placeholder="0"
                    className="h-7 w-24 text-xs"
                  />
                </div>
              ))}
            </div>
          )}
          {amountError && <p role="alert" className="text-[11px] text-[var(--halo-danger)]">{amountError}</p>}
          <div className="flex justify-end gap-1.5">
            <Button size="small" variant="ghost" onClick={() => setAdding(false)}>Cancel</Button>
            <Button size="small" variant="accent" disabled={busy} onClick={() => void addExpense()}>Add</Button>
          </div>
        </div>
      ) : (
        <Button size="small" variant="secondary" className="w-full" disabled={isHeldBack} onClick={() => setAdding(true)}>
          <Plus className="h-3.5 w-3.5" /> Add Expense
        </Button>
      )}
      <ActionFailure text={failure} />
    </div>
  );
}

const WHEEL_PALETTE = ['#5B4BDB', '#007AFF', '#30B0C7', '#34C759', '#FF9500', '#FF2D55', '#AF52DE', '#FF7A33'];

export function WheelCard({
  roomId,
  wheel,
  myUserId,
}: {
  roomId: string;
  wheel: WheelState;
  myUserId: string;
}) {
  const [spinning, setSpinning] = useState(false);
  const [failure, setFailure] = useState<string | null>(null);
  const isHeldBack = useIsHeldBack(wheel.eventId);
  const lastSpin = wheel.spins[wheel.spins.length - 1];
  const myPlays = wheel.playsByUser.get(myUserId) ?? 0;
  const canSpin = !isHeldBack && (wheel.maxPlays === undefined || myPlays < wheel.maxPlays);

  const slices = useMemo(() => {
    const totalWeight = wheel.items.reduce((s, i) => s + i.weight, 0);
    const out: Array<{ item: WheelState['items'][number]; startAngle: number; endAngle: number; color: string }> = [];
    let acc = 0;
    for (let idx = 0; idx < wheel.items.length; idx++) {
      const item = wheel.items[idx]!;
      const startAngle = (acc / totalWeight) * 360;
      acc += item.weight;
      const endAngle = (acc / totalWeight) * 360;
      out.push({ item, startAngle, endAngle, color: WHEEL_PALETTE[idx % WHEEL_PALETTE.length]! });
    }
    return out;
  }, [wheel.items]);

  const rotationDeg = useMemo(() => {
    if (!lastSpin) return 0;
    const slice = slices[lastSpin.winningIndex];
    if (!slice) return 0;
    const targetAngle = slice.startAngle + (slice.endAngle - slice.startAngle) * lastSpin.offset;
    return Math.max(1, wheel.spins.length) * 1080 + (360 - targetAngle);
  }, [lastSpin, slices, wheel.spins.length]);

  async function spin() {
    if (!canSpin || spinning) return;
    setSpinning(true);
    setFailure(null);
    try {
      const { eventType, content } = buildWheelSpinOp(wheel.eventId, generateUuid());
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } catch (cause) {
      setFailure(failureText(cause));
    } finally {
      setTimeout(() => setSpinning(false), 600);
    }
  }

  return (
    <div className="w-full max-w-[320px] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-4 space-y-3 text-center">
      <div>
        <div className="font-semibold text-sm">{wheel.title}</div>
        {wheel.description && (
          <div className="text-[11px] text-[var(--halo-text-secondary)]">{wheel.description}</div>
        )}
      </div>

      <div className="relative mx-auto h-40 w-40">
        <div
          aria-hidden="true"
          className="absolute -top-1.5 left-1/2 -translate-x-1/2 z-10 h-0 w-0 border-x-[7px] border-x-transparent border-t-[12px] border-t-[var(--halo-text-primary)]"
        />
        <svg
          viewBox="-100 -100 200 200"
          className="h-full w-full transition-transform duration-1000 ease-out"
          style={{ transform: `rotate(${rotationDeg}deg)` }}
        >
          {slices.map(({ item, startAngle, endAngle, color }) => {
            const largeArc = endAngle - startAngle > 180 ? 1 : 0;
            const r = 92;
            const x1 = r * Math.sin((startAngle * Math.PI) / 180);
            const y1 = -r * Math.cos((startAngle * Math.PI) / 180);
            const x2 = r * Math.sin((endAngle * Math.PI) / 180);
            const y2 = -r * Math.cos((endAngle * Math.PI) / 180);
            const mid = ((startAngle + endAngle) / 2) * (Math.PI / 180);
            const tx = 56 * Math.sin(mid);
            const ty = -56 * Math.cos(mid);
            return (
              <g key={item.id}>
                <path
                  d={`M 0 0 L ${x1} ${y1} A ${r} ${r} 0 ${largeArc} 1 ${x2} ${y2} Z`}
                  fill={color}
                  stroke="var(--halo-bg-elevated)"
                  strokeWidth="2"
                />
                <text
                  x={tx}
                  y={ty}
                  fill="#fff"
                  fontSize="10"
                  fontWeight="600"
                  textAnchor="middle"
                  dominantBaseline="central"
                >
                  {item.label.slice(0, 10)}
                </text>
              </g>
            );
          })}
          <circle cx="0" cy="0" r="14" fill="var(--halo-bg-elevated)" />
        </svg>
      </div>

      {lastSpin && (
        <div
          className={cn(
            'rounded-lg px-3 py-1.5 text-xs',
            lastSpin.winningItem.lose
              ? 'bg-[var(--halo-secondary-bg)] text-[var(--halo-text-secondary)]'
              : 'bg-[var(--halo-accent)]/12',
          )}
        >
          {lastSpin.winningItem.lose ? 'No prize: ' : 'Latest: '}
          <strong>{lastSpin.winningItem.label}</strong>{' '}
          <span className="text-[var(--halo-text-secondary)]">
            ({lastSpin.sender.split(':')[0]})
          </span>
        </div>
      )}

      {wheel.items.some((i) => i.weight !== 1 || i.lose) && (
        <div className="flex flex-wrap justify-center gap-1 text-[10px] text-[var(--halo-text-secondary)]">
          {(() => {
            const totalW = Math.max(1, wheel.items.reduce((s, i) => s + i.weight, 0));
            return wheel.items.map((item) => (
              <span key={item.id} className="rounded bg-[var(--halo-bg-secondary)] px-1.5 py-0.5">
                {item.label}: {Math.round((item.weight / totalW) * 100)}%{item.lose ? ' (miss)' : ''}
              </span>
            ));
          })()}
        </div>
      )}

      {wheel.spins.length > 1 && (
        <div className="max-h-20 overflow-y-auto text-left text-[10px] text-[var(--halo-text-secondary)] space-y-0.5 border-t border-[var(--halo-border)] pt-1.5">
          {[...wheel.spins].reverse().slice(0, 8).map((s) => (
            <div key={s.eventId} className="flex justify-between gap-2">
              <span className="truncate">{s.sender.split(':')[0]}</span>
              <span className={cn('truncate font-medium', !s.winningItem.lose && 'text-[var(--halo-text-primary)]')}>
                {s.winningItem.label}
              </span>
            </div>
          ))}
        </div>
      )}

      <Button size="compact" variant="accent" className="w-full" disabled={!canSpin || spinning} onClick={() => void spin()}>
        <RotateCw className={cn('h-3.5 w-3.5', spinning && 'animate-spin')} />
        {!isOnServer(wheel.eventId)
          ? 'Confirming…'
          : canSpin
            ? wheel.maxPlays
              ? `Spin (${wheel.maxPlays - myPlays} left)`
              : 'Spin'
            : 'No spins remaining'}
      </Button>
      <ActionFailure text={failure} />
    </div>
  );
}

export function DiceCard({ dice }: { dice: DiceState }) {
  return (
    <div className="inline-flex items-center gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] px-3.5 py-2.5">
      <Dices className="h-5 w-5 text-[var(--halo-accent)] shrink-0" />
      <div className="flex items-center gap-1.5 flex-wrap">
        {dice.values.map((v, i) => (
          <span
            key={i}
            className="inline-flex h-8 min-w-8 items-center justify-center rounded-lg border border-[var(--halo-border-strong)] bg-[var(--halo-bg-secondary)] px-2 font-mono text-sm font-bold"
          >
            {v}
          </span>
        ))}
      </div>
      <div className="text-xs text-[var(--halo-text-secondary)] pl-1">
        {dice.values.length > 1 && <div className="font-semibold text-[var(--halo-text-primary)]">= {dice.total}</div>}
        <div>d{dice.sides}</div>
      </div>
    </div>
  );
}

export function GiveCardWidget({
  roomId,
  card,
  myUserId,
}: {
  roomId: string;
  card: CardState;
  myUserId: string;
}) {
  const isHeldBack = useIsHeldBack(card.eventId);
  const [sending, setBusy] = useState(false);
  const [failure, setFailure] = useState<string | null>(null);
  const [detailOpen, setDetailOpen] = useState(false);
  const busy = sending || isHeldBack;
  const [nowMs, setNowMs] = useState(() => Date.now());
  useEffect(() => {
    if (!card.expiresAt) return;
    const timer = window.setInterval(() => setNowMs(Date.now()), 60_000);
    return () => window.clearInterval(timer);
  }, [card.expiresAt]);
  const status = computeCardStatus(card, nowMs);
  const ops = allowedCardOps(card, myUserId, nowMs);
  const art = resolveCardArtwork(card.art.template, card.category);
  const isIssuer = myUserId === card.issuer;

  /** Whether it was sent. */
  async function sendOp(op: CardOpName, note?: string): Promise<boolean> {
    if (busy) return false;
    setBusy(true);
    setFailure(null);
    try {
      const counterparty = isIssuer ? card.recipient : card.issuer;
      const { eventType, content } = buildCardOp({
        rootEventId: card.eventId,
        op,
        opId: generateUuid(),
        cardTitle: card.title,
        counterparty,
        note,
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
      return true;
    } catch (cause) {
      setFailure(failureText(cause));
      return false;
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <div
        onClick={() => setDetailOpen(true)}
        className="w-full max-w-[340px] rounded-[var(--halo-radius-medium)] p-4 space-y-2.5 shadow-sm cursor-pointer transition-transform hover:scale-[1.01]"
        style={{
          background: art.gradientCss,
          color: art.usesDarkText ? '#1F1A14' : '#FFFFFF',
          boxShadow: `inset 0 0 0 1px ${art.frameColor}`,
        }}
      >
        <div className="flex items-start justify-between gap-2">
          <div className="flex items-center gap-2 min-w-0">
            <span className="text-2xl shrink-0">{card.art.emoji ?? '🎁'}</span>
            <div className="min-w-0">
              <div className="font-semibold text-sm leading-tight truncate">{card.title}</div>
              <div className="text-[11px] opacity-85 capitalize truncate">
                {card.category} · For {card.recipient.split(':')[0]}
              </div>
            </div>
          </div>
          <HaloPill
            tone="neutral"
            className="capitalize shrink-0"
            style={{
              backgroundColor: art.usesDarkText ? 'rgba(0,0,0,0.08)' : 'rgba(0,0,0,0.28)',
              color: art.usesDarkText ? '#1F1A14' : '#FFFFFF',
              borderColor: art.frameColor,
            }}
          >
            {status}
          </HaloPill>
        </div>

        {card.description && (
          <p className="text-xs opacity-90 leading-relaxed line-clamp-3">{card.description}</p>
        )}

        <div className="flex items-center justify-between text-[10px] opacity-75">
          <span>{card.expiresAt ? `Expires ${new Date(card.expiresAt).toLocaleDateString()}` : 'No expiry'}</span>
          <span>{card.history.length > 0 ? `${card.history.length} update${card.history.length === 1 ? '' : 's'} · Details` : 'Details'}</span>
        </div>

        {ops.length > 0 && (
          <div className="flex flex-wrap gap-1.5 pt-1" onClick={(e) => e.stopPropagation()}>
            {ops.map((op) => (
              <Button
                key={op}
                size="small"
                variant={op === 'reject' || op === 'cancel' || op === 'dispute' ? 'secondary' : 'accent'}
                disabled={busy}
                onClick={() => void sendOp(op)}
              >
                {op === 'redeem' && <Gift className="h-3.5 w-3.5" />}
                {op === 'accept'
                  ? 'Accept'
                  : op === 'reject'
                    ? 'Decline'
                    : op === 'cancel'
                      ? 'Cancel'
                      : op === 'redeem'
                        ? 'Redeem Card'
                        : op === 'fulfill'
                          ? 'Mark Fulfilled'
                          : op === 'confirm'
                            ? 'Confirm Complete'
                            : 'Not Yet'}
              </Button>
            ))}
          </div>
        )}
        {/* In the artwork's own text colour: red can't be read on every one. */}
        <ActionFailure text={failure} className="font-semibold" />
      </div>
      <CardDetailModal
        open={detailOpen}
        onOpenChange={setDetailOpen}
        card={card}
        myUserId={myUserId}
        nowMs={nowMs}
        busy={busy}
        failure={failure}
        onSendOp={sendOp}
      />
    </>
  );
}

export function CoinNoticeCard({
  notice,
  ledger,
}: {
  notice: CoinNotice;
  ledger: CoinLedgerState | null;
}) {
  const [entryOpen, setEntryOpen] = useState(false);
  const status = verifyCoinNotice(notice, ledger);
  const formatted = formatCoinAmount(notice.amount, { code: notice.code, decimals: notice.decimals });
  const matchedEntry: CoinChainEntry | null =
    ledger?.entries.find((e) => e.seq === notice.seq && e.hash === notice.hash) ?? null;

  return (
    <>
      <div
        onClick={() => matchedEntry && setEntryOpen(true)}
        className={cn(
          'w-full max-w-[320px] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-1.5',
          matchedEntry && 'cursor-pointer hover:border-[var(--halo-accent)]',
        )}
      >
        <div className="flex items-center justify-between gap-2">
          <span className="text-sm font-semibold flex items-center gap-1.5">
            <Coins className="h-4 w-4 text-[var(--halo-warning)]" /> {formatted}
          </span>
          <HaloPill
            tone={
              status === 'settled'
                ? 'success'
                : status === 'mismatch'
                  ? 'danger'
                  : 'warning'
            }
          >
            {status === 'settled' ? (
              <ShieldCheck className="h-3 w-3" />
            ) : (
              <ShieldAlert className="h-3 w-3" />
            )}
            {status === 'settled'
              ? 'Verified on chain'
              : status === 'checking'
                ? 'Verifying…'
                : status === 'mismatch'
                  ? 'Mismatch'
                  : 'Unverifiable'}
          </HaloPill>
        </div>
        <div className="flex items-center justify-between text-xs text-[var(--halo-text-secondary)]">
          <span>{notice.from.split(':')[0]} → {notice.to.split(':')[0]} · Seq #{notice.seq}</span>
          {matchedEntry && <span className="text-[11px] text-[var(--halo-accent)]">Details</span>}
        </div>
      </div>
      {ledger && (
        <CoinEntryModal
          open={entryOpen}
          onOpenChange={setEntryOpen}
          entry={matchedEntry}
          currency={ledger.currency}
        />
      )}
    </>
  );
}

const SLEEP_STAGE_COLORS: Record<string, string> = {
  deep: '#3B5BDB',
  core: '#4DABF7',
  rem: '#9775FA',
  awake: '#FF8787',
  in_bed: '#ADB5BD',
  unspecified: '#74C0FC',
};

function formatDurationMin(totalMin: number): string {
  const h = Math.floor(totalMin / 60);
  const m = totalMin % 60;
  return h > 0 ? `${h}h ${m}m` : `${m}m`;
}

function formatIsoTime(iso: string): string {
  const ms = Date.parse(iso);
  if (!Number.isFinite(ms)) return '';
  return new Date(ms).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}

function formatDistanceKm(meters: number): string {
  return meters >= 1000 ? `${(meters / 1000).toFixed(2)} km` : `${meters} m`;
}

function ActivityRingRow({
  label,
  value,
  goal,
  unit,
  color,
}: {
  label: string;
  value: number;
  goal?: number;
  unit: string;
  color: string;
}) {
  const pct = goal && goal > 0 ? Math.min(100, Math.round((value / goal) * 100)) : null;
  return (
    <div className="space-y-0.5">
      <div className="flex items-center justify-between text-[11px]">
        <span className="text-[var(--halo-text-secondary)]">{label}</span>
        <span className="font-semibold tabular-nums">
          {value.toLocaleString()}
          {goal !== undefined ? ` / ${goal.toLocaleString()}` : ''} {unit}
        </span>
      </div>
      {pct !== null && (
        <div className="h-1.5 w-full overflow-hidden rounded-full bg-[var(--halo-secondary-bg)]">
          <div className="h-full rounded-full transition-all" style={{ width: `${pct}%`, backgroundColor: color }} />
        </div>
      )}
    </div>
  );
}

export function LifeShareCard({
  snapshot,
  superseded = false,
}: {
  snapshot: LifeShareSnapshot;
  superseded?: boolean;
}) {
  const sleep = snapshot.sleep;
  const sleepSpanMin =
    sleep && Number.isFinite(Date.parse(sleep.start)) && Number.isFinite(Date.parse(sleep.end))
      ? Math.max(1, Math.round((Date.parse(sleep.end) - Date.parse(sleep.start)) / 60_000))
      : 1;

  return (
    <div className={cn(
      'w-full max-w-[340px] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-2.5',
      superseded && 'opacity-70',
    )}>
      <div className="flex items-center justify-between gap-2">
        <span className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-accent)]">
          LifeShare · {snapshot.signal}
        </span>
        <div className="flex items-center gap-1.5">
          {superseded && <HaloPill tone="neutral" className="text-[10px] py-0 px-1.5">Updated</HaloPill>}
          <span className="text-[11px] text-[var(--halo-text-secondary)]">{snapshot.day}</span>
        </div>
      </div>

      {sleep && (
        <div className="space-y-2">
          <div className="flex items-baseline justify-between gap-2">
            <div className="text-sm">
              <strong>{formatDurationMin(sleep.asleepMin)}</strong> asleep
            </div>
            {sleep.score && (
              <HaloPill tone={sleep.score.value >= 80 ? 'success' : sleep.score.value >= 60 ? 'warning' : 'neutral'}>
                Score {sleep.score.value}/100
              </HaloPill>
            )}
          </div>
          <div className="text-[11px] text-[var(--halo-text-secondary)]">
            {formatIsoTime(sleep.start)} – {formatIsoTime(sleep.end)}
            {sleep.inBedMin !== undefined ? ` · ${formatDurationMin(sleep.inBedMin)} in bed` : ''}
          </div>
          {sleep.stages && sleep.stages.length > 0 && (
            <div className="relative h-4 w-full overflow-hidden rounded bg-[var(--halo-secondary-bg)]" aria-label="Sleep stages hypnogram">
              {sleep.stages.map((seg, i) => (
                <div
                  key={i}
                  title={`${seg.stage}: ${seg.durationMin}m`}
                  style={{
                    position: 'absolute',
                    left: `${(seg.offsetMin / sleepSpanMin) * 100}%`,
                    width: `${Math.max(1, (seg.durationMin / sleepSpanMin) * 100)}%`,
                    top: seg.stage === 'awake' ? '0%' : seg.stage === 'rem' ? '25%' : seg.stage === 'core' ? '50%' : seg.stage === 'deep' ? '72%' : '35%',
                    bottom: seg.stage === 'awake' ? '70%' : seg.stage === 'rem' ? '45%' : seg.stage === 'core' ? '22%' : '0%',
                    backgroundColor: SLEEP_STAGE_COLORS[seg.stage] ?? '#74C0FC',
                  }}
                />
              ))}
            </div>
          )}
          <div className="flex flex-wrap gap-x-3 gap-y-1 text-[11px] text-[var(--halo-text-secondary)]">
            {sleep.deepMin !== undefined && <span>Deep {formatDurationMin(sleep.deepMin)}</span>}
            {sleep.remMin !== undefined && <span>REM {formatDurationMin(sleep.remMin)}</span>}
            {sleep.coreMin !== undefined && <span>Core {formatDurationMin(sleep.coreMin)}</span>}
            {sleep.awakeMin !== undefined && <span>Awake {formatDurationMin(sleep.awakeMin)}</span>}
            {sleep.unspecifiedMin !== undefined && <span>Other {formatDurationMin(sleep.unspecifiedMin)}</span>}
          </div>
          {sleep.score?.source === 'halo' && (
            <div className="flex flex-wrap gap-2 text-[10px] text-[var(--halo-text-secondary)] border-t border-[var(--halo-border)]/60 pt-1.5">
              <span>Duration {sleep.score.durationPts}/50</span>
              <span>Bedtime {sleep.score.bedtimePts}/30</span>
              <span>Interruptions {sleep.score.interruptionsPts}/20</span>
            </div>
          )}
        </div>
      )}

      {snapshot.activity && (
        <div className="space-y-2">
          {snapshot.activity.activeKcal !== undefined && (
            <ActivityRingRow
              label="Move"
              value={snapshot.activity.activeKcal}
              goal={snapshot.activity.goals?.activeKcal}
              unit="kcal"
              color="#FA5252"
            />
          )}
          {snapshot.activity.exerciseMin !== undefined && (
            <ActivityRingRow
              label="Exercise"
              value={snapshot.activity.exerciseMin}
              goal={snapshot.activity.goals?.exerciseMin}
              unit="min"
              color="#40C057"
            />
          )}
          {snapshot.activity.standH !== undefined && (
            <ActivityRingRow
              label="Stand"
              value={snapshot.activity.standH}
              goal={snapshot.activity.goals?.standH}
              unit="h"
              color="#22B8CF"
            />
          )}
          <div className="grid grid-cols-2 gap-2 text-xs pt-0.5">
            {snapshot.activity.steps !== undefined && (
              <div>
                <div className="text-[var(--halo-text-secondary)] text-[11px]">Steps</div>
                <div className="font-semibold tabular-nums">{snapshot.activity.steps.toLocaleString()}</div>
              </div>
            )}
            {snapshot.activity.distanceM !== undefined && (
              <div>
                <div className="text-[var(--halo-text-secondary)] text-[11px]">Distance</div>
                <div className="font-semibold tabular-nums">{formatDistanceKm(snapshot.activity.distanceM)}</div>
              </div>
            )}
          </div>
        </div>
      )}

      {snapshot.workout && (
        <div className="space-y-1">
          <div className="text-sm">
            <span className="capitalize font-semibold">{snapshot.workout.type.replace(/_/g, ' ')}</span> ·{' '}
            {Math.round(snapshot.workout.durationS / 60)} min
          </div>
          <div className="flex flex-wrap gap-x-3 gap-y-0.5 text-[11px] text-[var(--halo-text-secondary)] tabular-nums">
            {snapshot.workout.distanceM !== undefined && <span>{formatDistanceKm(snapshot.workout.distanceM)}</span>}
            {snapshot.workout.activeKcal !== undefined && <span>{snapshot.workout.activeKcal} kcal</span>}
            {snapshot.workout.avgHrBpm !== undefined && <span>Avg HR {snapshot.workout.avgHrBpm} bpm</span>}
          </div>
        </div>
      )}

      {snapshot.recap && (
        <div className="text-xs text-[var(--halo-text-secondary)] space-y-1.5">
          {snapshot.recap.place && <div className="font-medium text-[var(--halo-text-primary)]">📍 {snapshot.recap.place}</div>}
          {snapshot.recap.sleep && (
            <div>
              Sleep: <strong className="text-[var(--halo-text-primary)]">{formatDurationMin(snapshot.recap.sleep.asleepMin)}</strong>
              {snapshot.recap.sleep.score && ` · Score ${snapshot.recap.sleep.score.value}/100`}
            </div>
          )}
          {snapshot.recap.activity && (
            <div className="flex flex-wrap gap-x-2.5 gap-y-0.5">
              {snapshot.recap.activity.steps !== undefined && <span>{snapshot.recap.activity.steps.toLocaleString()} steps</span>}
              {snapshot.recap.activity.distanceM !== undefined && <span>{formatDistanceKm(snapshot.recap.activity.distanceM)}</span>}
              {snapshot.recap.activity.activeKcal !== undefined && <span>{snapshot.recap.activity.activeKcal} kcal</span>}
              {snapshot.recap.activity.exerciseMin !== undefined && <span>{snapshot.recap.activity.exerciseMin}m ex</span>}
              {snapshot.recap.activity.standH !== undefined && <span>{snapshot.recap.activity.standH}h stand</span>}
            </div>
          )}
          {snapshot.recap.workouts && snapshot.recap.workouts.length > 0 && (
            <div className="space-y-0.5 pt-0.5">
              {snapshot.recap.workouts.map((w, idx) => (
                <div key={idx} className="capitalize">
                  {w.type.replace(/_/g, ' ')} · {Math.round(w.durationS / 60)} min
                  {w.distanceM !== undefined ? ` · ${formatDistanceKm(w.distanceM)}` : ''}
                  {w.avgHrBpm !== undefined ? ` · ${w.avgHrBpm} bpm` : ''}
                </div>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  );
}
