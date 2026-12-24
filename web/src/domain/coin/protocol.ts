import {
  encodeCanonicalJsonBytes,
  MAX_SAFE_CANONICAL_INT,
  sha256Hex,
} from '../canonicalJson';
import { isValidMatrixUserId } from '../interactive/envelope';

/**
 * Halo Coin Protocol (HCP v1) — Wire constants, validation, and canonical hashing.
 * Wire-compatible with HaloDomain/Coin (ADR-0032).
 */

export const COIN_PROTOCOL_VERSION = 1;
export const COIN_MAX_CONTENT_BYTES = 32_768;
export const COIN_MAX_CHECKPOINT_ACCOUNTS = 500;
export const COIN_MAX_TEXT_LENGTH = 200;
export const COIN_MAX_NAME_LENGTH = 64;
export const COIN_EXPIRY_MARGIN_MS = 60_000;

export const COIN_EVENT_TYPES = {
  config: 'one.mbm.halo.coin.config',
  intent: 'one.mbm.halo.coin.intent',
  settlement: 'one.mbm.halo.coin.settlement',
  checkpoint: 'one.mbm.halo.coin.checkpoint',
  ledgerMarker: 'one.mbm.halo.coin.ledger',
} as const;

export type CoinTimelineEventType =
  | typeof COIN_EVENT_TYPES.config
  | typeof COIN_EVENT_TYPES.intent
  | typeof COIN_EVENT_TYPES.settlement
  | typeof COIN_EVENT_TYPES.checkpoint;

export type CoinAccount = 'treasury' | string; // 'treasury' or Matrix UserID

export interface CoinCurrency {
  code: string; // 1..12 [A-Z0-9]
  name: string; // 1..64
  decimals: number; // 0..6
}

export interface CoinCoordinator {
  user: string;
  device: string;
}

export type CoinRejectReason =
  | 'insufficient_balance'
  | 'expired'
  | 'invalid'
  | 'declined'
  | 'cap_exceeded'
  | 'not_member';

const CODE_REGEX = /^[A-Z0-9]{1,12}$/;
const HEX64_REGEX = /^[0-9a-f]{64}$/;

export function isValidCoinCode(code: string): boolean {
  return CODE_REGEX.test(code);
}

export function isValidHex64(hash: string): boolean {
  return HEX64_REGEX.test(hash);
}

export function isValidCoinAmount(amount: unknown): amount is number {
  return (
    typeof amount === 'number' &&
    Number.isInteger(amount) &&
    amount >= 1 &&
    amount <= MAX_SAFE_CANONICAL_INT
  );
}

export function isValidCoinAccount(account: unknown): account is CoinAccount {
  return typeof account === 'string' && (account === 'treasury' || isValidMatrixUserId(account));
}

export function isCoinTimelineEventType(type: string): type is CoinTimelineEventType {
  return (
    type === COIN_EVENT_TYPES.config ||
    type === COIN_EVENT_TYPES.intent ||
    type === COIN_EVENT_TYPES.settlement ||
    type === COIN_EVENT_TYPES.checkpoint
  );
}

/**
 * Exact entry hash matching HaloDomain `CoinHash.entryHash`:
 * Strips `m.relates_to` from content, hashes canonical JSON of
 * { content, (ledger?), room, sender, type } with SHA-256.
 */
export async function computeCoinEntryHash(params: {
  roomId: string;
  sender: string;
  eventType: string;
  content: Record<string, unknown>;
  ledgerGenesisId?: string;
}): Promise<string> {
  const stripped: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(params.content)) {
    if (k !== 'm.relates_to' && v !== undefined) {
      stripped[k] = v;
    }
  }
  const obj: Record<string, unknown> = {
    content: stripped,
    room: params.roomId,
    sender: params.sender,
    type: params.eventType,
  };
  if (params.ledgerGenesisId) {
    obj.ledger = params.ledgerGenesisId;
  }
  const bytes = encodeCanonicalJsonBytes(obj);
  return sha256Hex(bytes);
}

export function formatCoinAmount(amount: number, currency: Pick<CoinCurrency, 'code' | 'decimals'>): string {
  const neg = amount < 0;
  const abs = Math.abs(amount);
  const divisor = 10 ** currency.decimals;
  const whole = Math.floor(abs / divisor);
  const frac = abs % divisor;
  const numStr =
    currency.decimals > 0
      ? `${whole.toLocaleString()}.${String(frac).padStart(currency.decimals, '0')}`
      : whole.toLocaleString();
  return `${neg ? '-' : ''}${numStr} ${currency.code}`;
}

export function buildCoinGenesisContent(params: {
  currency: CoinCurrency;
  coordinator: CoinCoordinator;
  supplyCap?: number;
}): Record<string, unknown> {
  const content: Record<string, unknown> = {
    v: COIN_PROTOCOL_VERSION,
    seq: 0,
    epoch: 0,
    op: 'genesis',
    currency: {
      code: params.currency.code.toUpperCase(),
      name: params.currency.name.trim(),
      decimals: params.currency.decimals,
    },
    coordinator: {
      user: params.coordinator.user,
      device: params.coordinator.device,
    },
  };
  if (params.supplyCap !== undefined) {
    content.supply_cap = params.supplyCap;
  }
  return content;
}

export function buildCoinLedgerMarkerContent(genesisEventId: string): Record<string, unknown> {
  // EXACTLY these 3 keys, no extras (HaloDomain CoinDiscoveryMarker)
  return {
    protocol: 'one.mbm.halo.coin',
    v: COIN_PROTOCOL_VERSION,
    ledger: genesisEventId,
  };
}

export function buildCoinIntentContent(params: {
  genesisEventId: string;
  opId: string;
  action: 'transfer' | 'burn';
  to?: string;
  amount: number;
  memo?: string;
  expiresAt?: number;
}): Record<string, unknown> {
  const content: Record<string, unknown> = {
    v: COIN_PROTOCOL_VERSION,
    op_id: params.opId,
    action: params.action,
    amount: params.amount,
    'm.relates_to': {
      rel_type: 'm.reference',
      event_id: params.genesisEventId,
    },
  };
  if (params.action === 'transfer' && params.to) {
    content.to = params.to;
  }
  if (params.memo?.trim()) {
    content.memo = params.memo.trim().slice(0, COIN_MAX_TEXT_LENGTH);
  }
  if (params.expiresAt !== undefined) {
    content.expires_at = params.expiresAt;
  }
  return content;
}

export function buildCoinSettlementContent(params: {
  genesisEventId: string;
  seq: number;
  prev: string;
  epoch: number;
  op: 'mint' | 'reward' | 'system_transfer' | 'transfer' | 'burn' | 'reject';
  fields: Record<string, unknown>;
}): Record<string, unknown> {
  return {
    v: COIN_PROTOCOL_VERSION,
    seq: params.seq,
    prev: params.prev,
    epoch: params.epoch,
    op: params.op,
    ...params.fields,
    'm.relates_to': {
      rel_type: 'm.reference',
      event_id: params.genesisEventId,
    },
  };
}

/** `12.5` with 2 decimals → 1250. Null for zero, a negative, too many decimals, or more than the protocol allows. */
export function parseCoinAmount(text: string, decimals: number): number | null {
  const match = /^(\d*)(?:[.,](\d+))?$/.exec(text.trim());
  const [, whole = '', fraction = ''] = match ?? [];
  if (!match || (!whole && !fraction) || fraction.length > decimals) return null;
  const amount = Number(whole + fraction.padEnd(decimals, '0'));
  return isValidCoinAmount(amount) ? amount : null;
}
