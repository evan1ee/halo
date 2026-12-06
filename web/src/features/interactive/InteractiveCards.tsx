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
  Sparkles,
  Trash2,
} from 'lucide-react';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import { Input } from '@/components/ui/input';
import type { DiceState } from '@/domain/interactive/dice';
import type { EffectState } from '@/domain/interactive/effect';
import { buildListOp, type ListState } from '@/domain/interactive/list';
import { buildLedgerOp, formatMinorAmount, type LedgerState } from '@/domain/interactive/ledger';
import { buildWheelSpinOp, type WheelState } from '@/domain/interactive/wheel';
import { buildCardOp, computeCardStatus, type CardOpName, type CardState } from '@/domain/interactive/card';
import { verifyCoinNotice, type CoinNotice } from '@/domain/interactive/coinNotice';
import { buildPollEndContent, buildPollResponseContent, type PollState } from '@/domain/interactive/poll';
import { formatCoinAmount } from '@/domain/coin/protocol';
import type { CoinLedgerState } from '@/domain/coin/reducer';
import type { LifeShareSnapshot } from '@/domain/lifeshare/codec';
import { cn, generateRandomId, generateUuid } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';

// ───────────────────────────────────────────────────────────────
// 1. MSC3381 Poll Card
// ───────────────────────────────────────────────────────────────
export function PollCard({
  roomId,
  poll,
  myUserId,
}: {
  roomId: string;
  poll: PollState;
  myUserId: string;
}) {
  const [busy, setBusy] = useState(false);
  const myVotes = poll.votesByUser.get(myUserId) ?? [];
  const showResults = poll.ended || poll.kind === 'disclosed' || myVotes.length > 0;

  async function vote(answerId: string) {
    if (poll.ended || busy) return;
    setBusy(true);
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
    } finally {
      setBusy(false);
    }
  }

  async function endPoll() {
    if (busy || poll.ended) return;
    setBusy(true);
    try {
      const { eventType, content } = buildPollEndContent(poll.eventId, `Poll ended: ${poll.question}`);
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="w-[min(340px,78vw)] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-2.5">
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
                'relative w-full overflow-hidden rounded-lg border px-3 py-2 text-left text-xs transition-colors cursor-pointer',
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
            onClick={() => void endPoll()}
            className="text-[var(--halo-danger)] hover:underline cursor-pointer"
          >
            End poll
          </button>
        )}
      </div>
    </div>
  );
}

// ───────────────────────────────────────────────────────────────
// 2. Shared Checklist / Todo Card (`organize.list`)
// ───────────────────────────────────────────────────────────────
export function ListCard({
  roomId,
  list,
  myUserId,
}: {
  roomId: string;
  list: ListState;
  myUserId: string;
}) {
  const [newText, setNewText] = useState('');
  const [busyId, setBusyId] = useState<string | null>(null);

  const doneCount = list.items.filter((i) => i.checked).length;

  async function toggleCheck(itemId: string, checked: boolean) {
    if (list.closed || busyId) return;
    setBusyId(itemId);
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: 'item.check',
        opId: generateUuid(),
        data: { item: itemId, checked },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } finally {
      setBusyId(null);
    }
  }

  async function addItem() {
    const trimmed = newText.trim();
    if (!trimmed || list.closed || busyId) return;
    setBusyId('add');
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: 'item.add',
        opId: generateUuid(),
        data: { item: { id: generateRandomId(6), text: trimmed } },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
      setNewText('');
    } finally {
      setBusyId(null);
    }
  }

  async function removeItem(itemId: string) {
    if (list.closed || busyId) return;
    setBusyId(itemId);
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: 'item.remove',
        opId: generateUuid(),
        data: { item: itemId },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } finally {
      setBusyId(null);
    }
  }

  async function toggleClosed() {
    setBusyId('close');
    try {
      const { eventType, content } = buildListOp({
        rootEventId: list.eventId,
        op: list.closed ? 'list.reopen' : 'list.close',
        opId: generateUuid(),
        data: {},
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div className="w-[min(350px,80vw)] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-2.5">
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
          const canDelete = myUserId === list.creator || myUserId === item.creator;
          return (
            <div
              key={item.id}
              className="group flex items-center gap-2 rounded-lg px-2 py-1.5 hover:bg-[var(--halo-secondary-bg)]"
            >
              <button
                type="button"
                disabled={list.closed || busyId === item.id}
                onClick={() => void toggleCheck(item.id, !item.checked)}
                className={cn(
                  'h-4 w-4 shrink-0 rounded border flex items-center justify-center transition-colors cursor-pointer',
                  item.checked
                    ? 'bg-[var(--halo-success)] border-[var(--halo-success)] text-white'
                    : 'border-[var(--halo-border-strong)]',
                )}
              >
                {item.checked && <Check className="h-3 w-3" />}
              </button>
              <span
                className={cn(
                  'flex-1 text-xs leading-snug',
                  item.checked && 'line-through text-[var(--halo-text-secondary)]',
                )}
              >
                {item.text}
                {item.due && (
                  <span className="ml-1.5 text-[10px] text-[var(--halo-text-secondary)]">({item.due})</span>
                )}
              </span>
              {canDelete && !list.closed && (
                <button
                  type="button"
                  onClick={() => void removeItem(item.id)}
                  aria-label="Remove item"
                  className="opacity-0 group-hover:opacity-100 text-[var(--halo-text-secondary)] hover:text-[var(--halo-danger)] cursor-pointer"
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              )}
            </div>
          );
        })}
      </div>

      {!list.closed && (
        <div className="flex items-center gap-1.5 pt-1">
          <Input
            value={newText}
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
          <Button size="iconSm" variant="accent" onClick={() => void addItem()} disabled={!newText.trim() || busyId === 'add'}>
            <Plus className="h-3.5 w-3.5" />
          </Button>
        </div>
      )}

      {list.creator === myUserId && (
        <div className="flex justify-end">
          <button
            type="button"
            onClick={() => void toggleClosed()}
            className="text-[11px] text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
          >
            {list.closed ? 'Reopen list' : 'Close list'}
          </button>
        </div>
      )}
    </div>
  );
}

// ───────────────────────────────────────────────────────────────
// 3. Shared Expense Ledger (`manage.ledger`)
// ───────────────────────────────────────────────────────────────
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
  const [adding, setAdding] = useState(false);
  const [desc, setDesc] = useState('');
  const [amountStr, setAmountStr] = useState('');
  const [busy, setBusy] = useState(false);

  const activeExpenses = ledger.entries.filter((e) => !e.voided);

  async function addExpense() {
    const parsedFloat = Number.parseFloat(amountStr);
    if (!desc.trim() || !Number.isFinite(parsedFloat) || parsedFloat <= 0) return;
    const amountMinor = Math.round(parsedFloat * 100);
    const participants = roomMembers.length > 0 ? roomMembers.slice(0, 50) : [myUserId];
    setBusy(true);
    try {
      const { eventType, content } = buildLedgerOp({
        rootEventId: ledger.eventId,
        op: 'expense.add',
        opId: generateUuid(),
        data: {
          expense: {
            id: generateRandomId(6),
            payer: myUserId,
            amount_minor: amountMinor,
            description: desc.trim(),
            split: { type: 'equal', between: participants },
          },
        },
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
      setDesc('');
      setAmountStr('');
      setAdding(false);
    } finally {
      setBusy(false);
    }
  }

  async function settleTransfer(from: string, to: string, amountMinor: number) {
    setBusy(true);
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
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="w-[min(360px,82vw)] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-3">
      <div className="flex items-center justify-between gap-2">
        <div className="font-semibold text-sm flex items-center gap-1.5">
          <Coins className="h-4 w-4 text-[var(--halo-warning)]" />
          <span>{ledger.title}</span>
        </div>
        <HaloPill tone="neutral">{ledger.currency}</HaloPill>
      </div>

      {activeExpenses.length === 0 ? (
        <p className="text-xs text-[var(--halo-text-secondary)]">No expenses recorded yet.</p>
      ) : (
        <div className="space-y-1.5 max-h-44 overflow-y-auto pr-1">
          {activeExpenses.slice(-5).map((e) => (
            <div key={e.id} className="flex items-center justify-between text-xs py-1 border-b border-[var(--halo-border)]/50 last:border-0">
              <span className="truncate pr-2">
                {e.kind === 'expense' ? e.description : `Settled (${e.from.split(':')[0]} → ${e.to.split(':')[0]})`}
              </span>
              <span className="font-medium tabular-nums shrink-0">
                {formatMinorAmount(e.amountMinor, ledger.currency)}
              </span>
            </div>
          ))}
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
        <div className="space-y-2 pt-1">
          <Input value={desc} onChange={(e) => setDesc(e.target.value)} placeholder="Description (e.g. Dinner)" className="h-8 text-xs" />
          <div className="flex gap-1.5">
            <Input
              type="number"
              step="0.01"
              value={amountStr}
              onChange={(e) => setAmountStr(e.target.value)}
              placeholder={`Amount (${ledger.currency})`}
              className="h-8 text-xs"
            />
            <Button size="small" variant="accent" disabled={busy} onClick={() => void addExpense()}>
              Add
            </Button>
            <Button size="small" variant="ghost" onClick={() => setAdding(false)}>
              Cancel
            </Button>
          </div>
        </div>
      ) : (
        <Button size="small" variant="secondary" className="w-full" onClick={() => setAdding(true)}>
          <Plus className="h-3.5 w-3.5" /> Add Equal-Split Expense
        </Button>
      )}
    </div>
  );
}

// ───────────────────────────────────────────────────────────────
// 4. Provably Deterministic Lucky Wheel & Coin Flip (`play.wheel`)
// ───────────────────────────────────────────────────────────────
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
  const isConfirmed = wheel.eventId.startsWith('$');
  const lastSpin = wheel.spins[wheel.spins.length - 1];
  const myPlays = wheel.playsByUser.get(myUserId) ?? 0;
  const canSpin = isConfirmed && (wheel.maxPlays === undefined || myPlays < wheel.maxPlays);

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
    return 1080 + (360 - targetAngle);
  }, [lastSpin, slices]);

  async function spin() {
    if (!canSpin || spinning) return;
    setSpinning(true);
    try {
      const { eventType, content } = buildWheelSpinOp(wheel.eventId, generateUuid());
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } finally {
      setTimeout(() => setSpinning(false), 600);
    }
  }

  return (
    <div className="w-[min(320px,80vw)] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-4 space-y-3 text-center">
      <div>
        <div className="font-semibold text-sm">{wheel.title}</div>
        {wheel.description && (
          <div className="text-[11px] text-[var(--halo-text-secondary)]">{wheel.description}</div>
        )}
      </div>

      {/* SVG Wheel with pointer */}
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
        <div className="rounded-lg bg-[var(--halo-bg-secondary)] px-3 py-1.5 text-xs">
          Latest: <strong>{lastSpin.winningItem.label}</strong>{' '}
          <span className="text-[var(--halo-text-secondary)]">
            ({lastSpin.sender.split(':')[0]})
          </span>
        </div>
      )}

      <Button size="compact" variant="accent" className="w-full" disabled={!canSpin || spinning} onClick={() => void spin()}>
        <RotateCw className={cn('h-3.5 w-3.5', spinning && 'animate-spin')} />
        {!isConfirmed
          ? 'Confirming…'
          : canSpin
            ? wheel.maxPlays
              ? `Spin (${wheel.maxPlays - myPlays} left)`
              : 'Spin'
            : 'No spins remaining'}
      </Button>
    </div>
  );
}

// ───────────────────────────────────────────────────────────────
// 5. Dice Card (`play.dice`)
// ───────────────────────────────────────────────────────────────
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

// ───────────────────────────────────────────────────────────────
// 6. Express Effect Card & Overlay (`express.effect`)
// ───────────────────────────────────────────────────────────────
export function EffectCard({
  effect,
  onReplay,
}: {
  effect: EffectState;
  onReplay: () => void;
}) {
  return (
    <button
      type="button"
      onClick={onReplay}
      className="flex items-center gap-2.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] px-3.5 py-2.5 text-left hover:border-[var(--halo-accent)] transition-colors cursor-pointer"
    >
      <span className="text-2xl leading-none">{effect.effect.emoji}</span>
      <div>
        <div className="text-sm font-semibold">{effect.text || effect.effect.label}</div>
        <div className="text-[11px] text-[var(--halo-text-secondary)] flex items-center gap-1">
          <Sparkles className="h-3 w-3 text-[var(--halo-accent)]" /> Tap to replay effect
        </div>
      </div>
    </button>
  );
}

export function EffectOverlay({
  effect,
  onDone,
}: {
  effect: EffectState;
  onDone: () => void;
}) {
  useEffect(() => {
    const timer = setTimeout(onDone, 2400);
    return () => clearTimeout(timer);
  }, [onDone]);

  const count = effect.intensity === 3 ? 28 : effect.intensity === 1 ? 10 : 18;
  const particles = useMemo(() => {
    let s = Number(effect.seed & 0xffffffffn) || 42;
    const list: Array<{ id: number; left: string; delay: string; duration: string; size: string }> = [];
    for (let idx = 0; idx < count; idx++) {
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
      const r1 = s / 0xffffffff;
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
      const r2 = s / 0xffffffff;
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
      const r3 = s / 0xffffffff;
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
      const r4 = s / 0xffffffff;
      list.push({
        id: idx,
        left: `${Math.round(r1 * 92 + 4)}%`,
        delay: `${(r2 * 0.7).toFixed(2)}s`,
        duration: `${(1.4 + r3 * 0.9).toFixed(2)}s`,
        size: `${Math.round(24 + r4 * 24)}px`,
      });
    }
    return list;
  }, [count, effect.seed]);

  const animName =
    effect.effect.motion === 'fallDown'
      ? 'halo-fall-down'
      : effect.effect.motion === 'burst'
        ? 'halo-burst'
        : 'halo-float-up';

  return (
    <div
      aria-live="polite"
      onClick={onDone}
      className="fixed inset-0 z-50 pointer-events-none overflow-hidden flex items-center justify-center"
    >
      {particles.map((p) => (
        <span
          key={p.id}
          style={{
            position: 'absolute',
            left: p.left,
            top: effect.effect.motion === 'burst' ? '45%' : 0,
            fontSize: p.size,
            animation: `${animName} ${p.duration} ease-out ${p.delay} forwards`,
          }}
        >
          {effect.effect.emoji}
        </span>
      ))}
      {effect.text && (
        <div className="halo-glass rounded-full px-5 py-2.5 text-base font-semibold shadow-xl">
          {effect.effect.emoji} {effect.text}
        </div>
      )}
    </div>
  );
}

// ───────────────────────────────────────────────────────────────
// 7. Halo Card (`give.card`)
// ───────────────────────────────────────────────────────────────
export function GiveCardWidget({
  roomId,
  card,
  myUserId,
}: {
  roomId: string;
  card: CardState;
  myUserId: string;
}) {
  const [busy, setBusy] = useState(false);
  const [nowMs] = useState(() => Date.now());
  const status = computeCardStatus(card, nowMs);
  const isIssuer = myUserId === card.issuer;
  const isRecipient = myUserId === card.recipient;

  async function sendOp(op: CardOpName) {
    if (busy) return;
    setBusy(true);
    try {
      const counterparty = isIssuer ? card.recipient : card.issuer;
      const { eventType, content } = buildCardOp({
        rootEventId: card.eventId,
        op,
        opId: generateUuid(),
        cardTitle: card.title,
        counterparty,
      });
      await haloMatrix.sendCustomEvent(roomId, eventType, content);
    } finally {
      setBusy(false);
    }
  }

  const toneMap: Record<string, 'neutral' | 'accent' | 'success' | 'warning' | 'danger'> = {
    issued: 'accent',
    accepted: 'success',
    redeemed: 'warning',
    fulfilled: 'accent',
    completed: 'success',
    rejected: 'danger',
    cancelled: 'neutral',
    expired: 'neutral',
  };

  return (
    <div className="w-[min(340px,80vw)] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-gradient-to-br from-[var(--halo-bg-elevated)] to-[var(--halo-bg-secondary)] p-4 space-y-2.5 shadow-xs">
      <div className="flex items-start justify-between gap-2">
        <div className="flex items-center gap-2">
          <span className="text-2xl">{card.art.emoji ?? '🎁'}</span>
          <div>
            <div className="font-semibold text-sm leading-tight">{card.title}</div>
            <div className="text-[11px] text-[var(--halo-text-secondary)] capitalize">
              {card.category} · For {card.recipient.split(':')[0]}
            </div>
          </div>
        </div>
        <HaloPill tone={toneMap[status] ?? 'neutral'} className="capitalize">
          {status}
        </HaloPill>
      </div>

      {card.description && (
        <p className="text-xs text-[var(--halo-text-secondary)] leading-relaxed">{card.description}</p>
      )}

      <div className="flex flex-wrap gap-1.5 pt-1">
        {status === 'issued' && isRecipient && (
          <>
            <Button size="small" variant="accent" disabled={busy} onClick={() => void sendOp('accept')}>
              Accept
            </Button>
            <Button size="small" variant="secondary" disabled={busy} onClick={() => void sendOp('reject')}>
              Decline
            </Button>
          </>
        )}
        {status === 'issued' && isIssuer && (
          <Button size="small" variant="secondary" disabled={busy} onClick={() => void sendOp('cancel')}>
            Cancel
          </Button>
        )}
        {status === 'accepted' && isRecipient && (
          <Button size="small" variant="accent" disabled={busy} onClick={() => void sendOp('redeem')}>
            <Gift className="h-3.5 w-3.5" /> Redeem Card
          </Button>
        )}
        {status === 'redeemed' && isIssuer && (
          <Button size="small" variant="accent" disabled={busy} onClick={() => void sendOp('fulfill')}>
            Mark Fulfilled
          </Button>
        )}
        {status === 'fulfilled' && isRecipient && (
          <>
            <Button size="small" variant="accent" disabled={busy} onClick={() => void sendOp('confirm')}>
              Confirm Complete
            </Button>
            <Button size="small" variant="secondary" disabled={busy} onClick={() => void sendOp('dispute')}>
              Not Yet
            </Button>
          </>
        )}
      </div>
    </div>
  );
}

// ───────────────────────────────────────────────────────────────
// 8. Halo Coin Transfer Notice (`manage.coin`)
// ───────────────────────────────────────────────────────────────
export function CoinNoticeCard({
  notice,
  ledger,
}: {
  notice: CoinNotice;
  ledger: CoinLedgerState | null;
}) {
  const status = verifyCoinNotice(notice, ledger);
  const formatted = formatCoinAmount(notice.amount, { code: notice.code, decimals: notice.decimals });

  return (
    <div className="w-[min(320px,78vw)] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-1.5">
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
      <div className="text-xs text-[var(--halo-text-secondary)]">
        {notice.from.split(':')[0]} → {notice.to.split(':')[0]} · Seq #{notice.seq}
      </div>
    </div>
  );
}

// ───────────────────────────────────────────────────────────────
// 9. LifeShare Snapshot Card (`one.mbm.halo.life.*`)
// ───────────────────────────────────────────────────────────────
export function LifeShareCard({ snapshot }: { snapshot: LifeShareSnapshot }) {
  return (
    <div className="w-[min(320px,78vw)] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3.5 space-y-2">
      <div className="flex items-center justify-between">
        <span className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-accent)]">
          LifeShare · {snapshot.signal}
        </span>
        <span className="text-[11px] text-[var(--halo-text-secondary)]">{snapshot.day}</span>
      </div>

      {snapshot.sleep && (
        <div className="text-sm">
          <strong>
            {Math.floor(snapshot.sleep.asleepMin / 60)}h {snapshot.sleep.asleepMin % 60}m
          </strong>{' '}
          asleep
          {snapshot.sleep.score && (
            <span className="ml-2 text-xs text-[var(--halo-text-secondary)]">
              Score {snapshot.sleep.score.value}/100
            </span>
          )}
        </div>
      )}

      {snapshot.activity && (
        <div className="grid grid-cols-2 gap-2 text-xs">
          {snapshot.activity.steps !== undefined && (
            <div>
              <div className="text-[var(--halo-text-secondary)]">Steps</div>
              <div className="font-semibold">{snapshot.activity.steps.toLocaleString()}</div>
            </div>
          )}
          {snapshot.activity.activeKcal !== undefined && (
            <div>
              <div className="text-[var(--halo-text-secondary)]">Active</div>
              <div className="font-semibold">{snapshot.activity.activeKcal} kcal</div>
            </div>
          )}
        </div>
      )}

      {snapshot.workout && (
        <div className="text-sm">
          <span className="capitalize font-semibold">{snapshot.workout.type}</span> ·{' '}
          {Math.round(snapshot.workout.durationS / 60)} min
          {snapshot.workout.activeKcal !== undefined && ` · ${snapshot.workout.activeKcal} kcal`}
        </div>
      )}

      {snapshot.recap && (
        <div className="text-xs text-[var(--halo-text-secondary)] space-y-1">
          {snapshot.recap.place && <div className="font-medium text-[var(--halo-text-primary)]">📍 {snapshot.recap.place}</div>}
          {snapshot.recap.sleep && (
            <div>
              Sleep: {Math.floor(snapshot.recap.sleep.asleepMin / 60)}h {snapshot.recap.sleep.asleepMin % 60}m
            </div>
          )}
          {snapshot.recap.activity?.steps !== undefined && (
            <div>Steps: {snapshot.recap.activity.steps.toLocaleString()}</div>
          )}
          {snapshot.recap.workouts && snapshot.recap.workouts.length > 0 && (
            <div>Workouts: {snapshot.recap.workouts.map((w) => w.type).join(', ')}</div>
          )}
        </div>
      )}
    </div>
  );
}
