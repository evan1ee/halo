import { compareUtf8 } from '../canonicalJson';
import {
  buildInteractiveRootContent,
  buildInteractiveUpdateContent,
  isValidItemId,
  isValidMatrixUserId,
  selectInteractiveOperations,
  type DecodedInteractiveEvent,
} from './envelope';

export const LEDGER_KIND = 'manage.ledger';
export const LEDGER_MAX_ENTRIES = 500;
export const LEDGER_MAX_TEXT_LENGTH = 200;
export const LEDGER_MAX_PARTICIPANTS = 50;
export const LEDGER_MAX_AMOUNT_MINOR = 1_000_000_000_000;

export type LedgerSplit =
  | { type: 'equal'; between: string[] }
  | { type: 'amounts'; shares: Record<string, number> };

export interface LedgerExpenseEntry {
  kind: 'expense';
  id: string;
  payer: string;
  amountMinor: number;
  description: string;
  split: LedgerSplit;
  addedBy: string;
  timestamp: number;
  voided: boolean;
}

export interface LedgerSettlementEntry {
  kind: 'settlement';
  id: string;
  from: string;
  to: string;
  amountMinor: number;
  addedBy: string;
  timestamp: number;
  voided: boolean;
}

export type LedgerEntry = LedgerExpenseEntry | LedgerSettlementEntry;

export interface SettleTransfer {
  from: string;
  to: string;
  amountMinor: number;
}

export interface LedgerState {
  eventId: string;
  title: string;
  currency: string;
  creator: string;
  entries: LedgerEntry[];
  balances: Map<string, number>;
  transfers: SettleTransfer[];
}

const CURRENCY_REGEX = /^[A-Z]{3}$/;

export function isValidCurrency(code: string): boolean {
  return CURRENCY_REGEX.test(code);
}

export function computeSplitShares(amountMinor: number, split: LedgerSplit): Map<string, number> | null {
  if (!Number.isInteger(amountMinor) || amountMinor <= 0 || amountMinor > LEDGER_MAX_AMOUNT_MINOR) {
    return null;
  }

  if (split.type === 'equal') {
    const unique = new Set<string>();
    for (const u of split.between) {
      if (!isValidMatrixUserId(u) || unique.has(u)) return null;
      unique.add(u);
    }
    if (unique.size < 1 || unique.size > LEDGER_MAX_PARTICIPANTS) return null;
    const sorted = Array.from(unique).sort(compareUtf8);
    const base = Math.floor(amountMinor / sorted.length);
    const rem = amountMinor % sorted.length;
    const shares = new Map<string, number>();
    sorted.forEach((user, idx) => {
      shares.set(user, base + (idx < rem ? 1 : 0));
    });
    return shares;
  }

  if (split.type === 'amounts') {
    const keys = Object.keys(split.shares);
    if (keys.length < 1 || keys.length > LEDGER_MAX_PARTICIPANTS) return null;
    let sum = 0;
    const shares = new Map<string, number>();
    for (const user of keys) {
      const val = split.shares[user];
      if (
        !isValidMatrixUserId(user) ||
        typeof val !== 'number' ||
        !Number.isInteger(val) ||
        val < 0 ||
        val > LEDGER_MAX_AMOUNT_MINOR
      ) {
        return null;
      }
      sum += val;
      shares.set(user, val);
    }
    if (sum !== amountMinor) return null;
    return shares;
  }

  return null;
}

function addBalance(balances: Map<string, number>, user: string, delta: number): void {
  const next = (balances.get(user) ?? 0) + delta;
  if (next === 0) {
    balances.delete(user);
  } else {
    balances.set(user, next);
  }
}

/**
 * Greedy settle-up matching largest creditor with largest debtor,
 * tie-breaking by UTF-8 bytewise UserID ascending (matches HaloDomain LedgerModule.settleUp).
 */
export function computeSettleUp(balances: Map<string, number>): SettleTransfer[] {
  const creditors: Array<{ user: string; amount: number }> = [];
  const debtors: Array<{ user: string; amount: number }> = [];

  for (const [user, bal] of balances) {
    if (bal > 0) creditors.push({ user, amount: bal });
    else if (bal < 0) debtors.push({ user, amount: -bal });
  }

  const transfers: SettleTransfer[] = [];
  while (creditors.length > 0 && debtors.length > 0) {
    creditors.sort((a, b) => b.amount - a.amount || compareUtf8(a.user, b.user));
    debtors.sort((a, b) => b.amount - a.amount || compareUtf8(a.user, b.user));

    const cred = creditors[0]!;
    const debt = debtors[0]!;
    const amt = Math.min(cred.amount, debt.amount);
    transfers.push({ from: debt.user, to: cred.user, amountMinor: amt });

    cred.amount -= amt;
    debt.amount -= amt;
    if (cred.amount === 0) creditors.shift();
    if (debt.amount === 0) debtors.shift();
  }

  return transfers;
}

export function reduceLedger(
  root: DecodedInteractiveEvent,
  candidates: DecodedInteractiveEvent[],
): LedgerState | null {
  if (root.envelope.kind !== LEDGER_KIND || root.envelope.version !== 1) return null;
  const data = root.envelope.data;
  const title = typeof data.title === 'string' ? data.title.trim() : '';
  const currency = typeof data.currency === 'string' ? data.currency : '';
  if (!title || title.length > LEDGER_MAX_TEXT_LENGTH || !isValidCurrency(currency)) {
    return null;
  }

  const entries: LedgerEntry[] = [];
  const usedIds = new Set<string>();
  const balances = new Map<string, number>();

  const ops = selectInteractiveOperations(root, candidates);
  for (const opEv of ops) {
    const op = opEv.envelope.op!;
    const opData = opEv.envelope.data;
    const sender = opEv.sender;

    if (op === 'expense.add') {
      if (entries.length >= LEDGER_MAX_ENTRIES) continue;
      const exp = opData.expense as Record<string, unknown> | undefined;
      if (!exp || typeof exp !== 'object') continue;
      const id = typeof exp.id === 'string' ? exp.id : '';
      const payer = typeof exp.payer === 'string' ? exp.payer : '';
      const amountMinor = typeof exp.amount_minor === 'number' ? exp.amount_minor : -1;
      const description = typeof exp.description === 'string' ? exp.description.trim() : '';
      const rawSplit = exp.split as LedgerSplit | undefined;
      if (
        !isValidItemId(id) ||
        usedIds.has(id) ||
        !isValidMatrixUserId(payer) ||
        !description ||
        description.length > LEDGER_MAX_TEXT_LENGTH ||
        !rawSplit
      ) {
        continue;
      }
      const shares = computeSplitShares(amountMinor, rawSplit);
      if (!shares) continue;

      usedIds.add(id);
      entries.push({
        kind: 'expense',
        id,
        payer,
        amountMinor,
        description,
        split: rawSplit,
        addedBy: sender,
        timestamp: opEv.originServerTs,
        voided: false,
      });
      addBalance(balances, payer, amountMinor);
      for (const [member, share] of shares) {
        addBalance(balances, member, -share);
      }
    } else if (op === 'settle.add') {
      if (entries.length >= LEDGER_MAX_ENTRIES) continue;
      const s = opData.settlement as Record<string, unknown> | undefined;
      if (!s || typeof s !== 'object') continue;
      const id = typeof s.id === 'string' ? s.id : '';
      const from = typeof s.from === 'string' ? s.from : '';
      const to = typeof s.to === 'string' ? s.to : '';
      const amountMinor = typeof s.amount_minor === 'number' ? s.amount_minor : -1;
      if (
        !isValidItemId(id) ||
        usedIds.has(id) ||
        !isValidMatrixUserId(from) ||
        !isValidMatrixUserId(to) ||
        from === to ||
        (sender !== from && sender !== to) ||
        !Number.isInteger(amountMinor) ||
        amountMinor <= 0 ||
        amountMinor > LEDGER_MAX_AMOUNT_MINOR
      ) {
        continue;
      }
      usedIds.add(id);
      entries.push({
        kind: 'settlement',
        id,
        from,
        to,
        amountMinor,
        addedBy: sender,
        timestamp: opEv.originServerTs,
        voided: false,
      });
      addBalance(balances, from, amountMinor);
      addBalance(balances, to, -amountMinor);
    } else if (op === 'expense.void') {
      const id = typeof opData.expense === 'string' ? opData.expense : '';
      const entry = entries.find((e) => e.kind === 'expense' && e.id === id);
      if (!entry || entry.kind !== 'expense' || entry.voided) continue;
      if (sender !== entry.addedBy && sender !== root.sender) continue;
      const shares = computeSplitShares(entry.amountMinor, entry.split);
      if (!shares) continue;
      entry.voided = true;
      addBalance(balances, entry.payer, -entry.amountMinor);
      for (const [member, share] of shares) {
        addBalance(balances, member, share);
      }
    } else if (op === 'settle.void') {
      const id = typeof opData.settlement === 'string' ? opData.settlement : '';
      const entry = entries.find((e) => e.kind === 'settlement' && e.id === id);
      if (!entry || entry.kind !== 'settlement' || entry.voided) continue;
      if (sender !== entry.addedBy && sender !== root.sender) continue;
      entry.voided = true;
      addBalance(balances, entry.from, -entry.amountMinor);
      addBalance(balances, entry.to, entry.amountMinor);
    }
  }

  return {
    eventId: root.eventId,
    title,
    currency,
    creator: root.sender,
    entries,
    balances,
    transfers: computeSettleUp(balances),
  };
}

export function formatMinorAmount(amountMinor: number, currency: string, decimals = 2): string {
  const negative = amountMinor < 0;
  const abs = Math.abs(amountMinor);
  const divisor = 10 ** decimals;
  const whole = Math.floor(abs / divisor);
  const frac = abs % divisor;
  const formatted =
    decimals > 0 ? `${whole.toLocaleString()}.${String(frac).padStart(decimals, '0')}` : whole.toLocaleString();
  return `${negative ? '-' : ''}${formatted} ${currency}`;
}

export function buildLedgerRootContent(title: string, currency: string): Record<string, unknown> {
  const cleanCurrency = currency.toUpperCase();
  return buildInteractiveRootContent({
    kind: LEDGER_KIND,
    data: { title: title.trim(), currency: cleanCurrency },
    body: `💰 Expense Ledger: ${title.trim()} (${cleanCurrency})`,
  });
}

export function buildLedgerOp(params: {
  rootEventId: string;
  op: 'expense.add' | 'settle.add' | 'expense.void' | 'settle.void';
  opId: string;
  data: Record<string, unknown>;
}): { eventType: string; content: Record<string, unknown> } {
  return buildInteractiveUpdateContent({
    kind: LEDGER_KIND,
    rootEventId: params.rootEventId,
    op: params.op,
    opId: params.opId,
    data: params.data,
  });
}
