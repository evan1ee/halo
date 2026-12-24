import { encodeCanonicalJsonBytes, MAX_SAFE_CANONICAL_INT } from '../canonicalJson';
import { isValidMatrixUserId } from '../interactive/envelope';
import {
  COIN_EVENT_TYPES,
  COIN_MAX_CHECKPOINT_ACCOUNTS,
  COIN_MAX_CONTENT_BYTES,
  COIN_MAX_NAME_LENGTH,
  COIN_MAX_TEXT_LENGTH,
  COIN_PROTOCOL_VERSION,
  isValidCoinAccount,
  isValidCoinAmount,
  isValidCoinCode,
  isValidHex64,
  type CoinAccount,
  type CoinCoordinator,
  type CoinCurrency,
  type CoinRejectReason,
} from './protocol';

/**
 * Strict decoding of Coin event content, with the rules of iOS `CoinWire`: unknown fields are ignored (they still count in the
 * hash), and a known field of the wrong shape makes the whole event malformed.
 */

type Json = Record<string, unknown>;

export interface CoinGenesis {
  currency: CoinCurrency;
  coordinator: CoinCoordinator;
  supplyCap?: number;
}

export type CoinIntentTerms = { action: 'transfer'; to: string } | { action: 'burn' };

export type CoinIntent = CoinIntentTerms & { opId: string; amount: number; memo?: string; expiresAt?: number };

export type CoinOperation =
  | { op: 'mint'; to: CoinAccount; amount: number }
  | { op: 'reward' | 'system_transfer'; to: string; amount: number }
  | { op: 'transfer'; intent: string; from: string; to: string; amount: number }
  | { op: 'burn'; intent: string; from: string; amount: number }
  | { op: 'reject'; intent: string; reason: CoinRejectReason }
  | { op: 'update'; name?: string; supplyCap?: number }
  | { op: 'authority'; coordinator: CoinCoordinator }
  | { op: 'takeover'; coordinator: CoinCoordinator; abandon: string[] }
  | { op: 'resolve'; abandon: string[] }
  | { op: 'checkpoint'; supply: number; balances: Map<CoinAccount, number> };

export interface CoinEntry {
  seq: number;
  prev: string;
  epoch: number;
  operation: CoinOperation;
}

const REJECT_REASONS: ReadonlySet<unknown> = new Set<CoinRejectReason>([
  'insufficient_balance',
  'expired',
  'invalid',
  'declined',
  'cap_exceeded',
  'not_member',
]);

const TYPE_OF_OP: Record<CoinOperation['op'], string> = {
  mint: COIN_EVENT_TYPES.settlement,
  reward: COIN_EVENT_TYPES.settlement,
  system_transfer: COIN_EVENT_TYPES.settlement,
  transfer: COIN_EVENT_TYPES.settlement,
  burn: COIN_EVENT_TYPES.settlement,
  reject: COIN_EVENT_TYPES.settlement,
  update: COIN_EVENT_TYPES.config,
  authority: COIN_EVENT_TYPES.config,
  takeover: COIN_EVENT_TYPES.config,
  resolve: COIN_EVENT_TYPES.config,
  checkpoint: COIN_EVENT_TYPES.checkpoint,
};

const graphemes = new Intl.Segmenter('en', { granularity: 'grapheme' });

/** Length as iOS counts it: what a person sees as one character is one, however many code units it takes. */
function characterCount(text: string): number {
  let count = 0;
  for (const _segment of graphemes.segment(text)) count += 1;
  return count;
}

function asObject(value: unknown): Json | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value) ? (value as Json) : null;
}

export function coinRelation(content: Json): { relType?: string; eventId?: string } {
  const relation = asObject(content['m.relates_to']);
  return {
    relType: typeof relation?.rel_type === 'string' ? relation.rel_type : undefined,
    eventId: typeof relation?.event_id === 'string' ? relation.event_id : undefined,
  };
}

/** Edits never count. */
export function isCoinEdit(content: Json): boolean {
  return coinRelation(content).relType === 'm.replace';
}

/** Version 1, canonical JSON (so no fractions anywhere), and within the size limit. */
function isReadable(content: Json): boolean {
  if (content.v !== COIN_PROTOCOL_VERSION) return false;
  try {
    return encodeCanonicalJsonBytes(content).length <= COIN_MAX_CONTENT_BYTES;
  } catch {
    return false;
  }
}

function belongsTo(content: Json, ledger: string): boolean {
  const relation = coinRelation(content);
  return relation.relType === 'm.reference' && relation.eventId === ledger;
}

function isInteger(value: unknown, minimum: number, maximum = MAX_SAFE_CANONICAL_INT): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= minimum && value <= maximum;
}

function isUser(value: unknown): value is string {
  return typeof value === 'string' && isValidMatrixUserId(value);
}

function isEventId(value: unknown): value is string {
  return typeof value === 'string' && value.length > 1 && value.startsWith('$');
}

function isName(value: unknown): value is string {
  return typeof value === 'string' && value.trim().length > 0 && characterCount(value) <= COIN_MAX_NAME_LENGTH;
}

/** An optional text field is valid when absent or non-empty and at most 200 characters. */
function isOptionalText(value: unknown): value is string | undefined {
  return (
    value === undefined ||
    (typeof value === 'string' && value.length > 0 && characterCount(value) <= COIN_MAX_TEXT_LENGTH)
  );
}

function decodeCoordinator(value: unknown): CoinCoordinator | null {
  const coordinator = asObject(value);
  if (!coordinator || !isUser(coordinator.user) || typeof coordinator.device !== 'string' || !coordinator.device) {
    return null;
  }
  return { user: coordinator.user, device: coordinator.device };
}

function decodeHashes(value: unknown): string[] | null {
  if (!Array.isArray(value)) return null;
  return value.every((hash): hash is string => typeof hash === 'string' && isValidHex64(hash)) ? value : null;
}

export function decodeCoinGenesis(content: Json): CoinGenesis | null {
  if (!isReadable(content) || content['m.relates_to'] !== undefined) return null;
  if (content.op !== 'genesis' || content.seq !== 0 || content.epoch !== 0) return null;
  const currency = asObject(content.currency);
  const coordinator = decodeCoordinator(content.coordinator);
  if (!currency || !coordinator) return null;
  const { code, name, decimals } = currency;
  if (typeof code !== 'string' || !isValidCoinCode(code) || !isName(name) || !isInteger(decimals, 0, 6)) return null;
  const cap = content.supply_cap;
  if (cap !== undefined && !isValidCoinAmount(cap)) return null;
  return { currency: { code, name, decimals }, coordinator, supplyCap: cap };
}

export function decodeCoinIntent(content: Json, sender: string, ledger: string): CoinIntent | null {
  if (!isReadable(content) || !belongsTo(content, ledger)) return null;
  const { op_id: opId, amount, memo, expires_at: expiresAt, action, to } = content;
  if (typeof opId !== 'string' || opId.length === 0 || characterCount(opId) > 64) return null;
  if (!isValidCoinAmount(amount) || !isOptionalText(memo)) return null;
  if (expiresAt !== undefined && !isInteger(expiresAt, 1)) return null;
  const terms = { opId, amount, memo, expiresAt };
  if (action === 'transfer') return isUser(to) && to !== sender ? { ...terms, action, to } : null;
  if (action === 'burn') return to === undefined ? { ...terms, action } : null;
  return null;
}

export function decodeCoinEntry(type: string, content: Json, ledger: string): CoinEntry | null {
  if (!isReadable(content) || !belongsTo(content, ledger)) return null;
  const { seq, prev, epoch } = content;
  if (!isInteger(seq, 1) || !isInteger(epoch, 0) || typeof prev !== 'string' || !isValidHex64(prev)) return null;
  const operation = decodeOperation(content);
  if (!operation || TYPE_OF_OP[operation.op] !== type) return null;
  return { seq, prev, epoch, operation };
}

function decodeOperation(content: Json): CoinOperation | null {
  const { op, to, from, amount, intent } = content;
  switch (op) {
    case 'mint':
      return isValidCoinAccount(to) && isValidCoinAmount(amount) ? { op, to, amount } : null;
    case 'reward':
    case 'system_transfer':
      return isUser(to) && isValidCoinAmount(amount) && isOptionalText(content.reason) ? { op, to, amount } : null;
    case 'transfer':
      return isEventId(intent) && isUser(from) && isUser(to) && from !== to && isValidCoinAmount(amount)
        ? { op, intent, from, to, amount }
        : null;
    case 'burn':
      return isEventId(intent) && isUser(from) && isValidCoinAmount(amount) ? { op, intent, from, amount } : null;
    case 'reject':
      return isEventId(intent) && REJECT_REASONS.has(content.reason)
        ? { op, intent, reason: content.reason as CoinRejectReason }
        : null;
    case 'update': {
      const { name, supply_cap: supplyCap } = content;
      if (name === undefined && supplyCap === undefined) return null;
      if (name !== undefined && !isName(name)) return null;
      if (supplyCap !== undefined && !isValidCoinAmount(supplyCap)) return null;
      return { op, name, supplyCap };
    }
    case 'authority': {
      const coordinator = decodeCoordinator(content.coordinator);
      return coordinator ? { op, coordinator } : null;
    }
    case 'takeover': {
      const coordinator = decodeCoordinator(content.coordinator);
      const abandon = content.abandon === undefined ? [] : decodeHashes(content.abandon);
      return coordinator && abandon ? { op, coordinator, abandon } : null;
    }
    case 'resolve': {
      const abandon = decodeHashes(content.abandon);
      return abandon && abandon.length > 0 ? { op, abandon } : null;
    }
    case 'checkpoint':
      return decodeCheckpoint(content);
    default:
      return null;
  }
}

function decodeCheckpoint(content: Json): CoinOperation | null {
  const members = asObject(content.balances);
  if (!isInteger(content.supply, 0) || !members) return null;
  const listed = Object.entries(members);
  if (listed.length > COIN_MAX_CHECKPOINT_ACCOUNTS) return null;
  const balances = new Map<CoinAccount, number>();
  for (const [account, amount] of listed) {
    if (!isValidCoinAccount(account) || !isValidCoinAmount(amount)) return null;
    balances.set(account, amount);
  }
  return { op: 'checkpoint', supply: content.supply, balances };
}
