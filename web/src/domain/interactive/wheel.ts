import { sha256Bytes } from '../canonicalJson';
import {
  buildInteractiveRootContent,
  buildInteractiveUpdateContent,
  isValidItemId,
  selectInteractiveOperations,
  type DecodedInteractiveEvent,
} from './envelope';

export const WHEEL_KIND = 'play.wheel';
export const WHEEL_MIN_ITEMS = 2;
export const WHEEL_MAX_ITEMS = 50;
export const WHEEL_MAX_WEIGHT = 10_000;

export interface WheelItem {
  id: string;
  label: string;
  weight: number;
  lose: boolean;
}

export interface WheelSpinResult {
  eventId: string;
  opId: string;
  sender: string;
  timestamp: number;
  winningItem: WheelItem;
  winningIndex: number;
  offset: number; // 0.15 .. 0.85 within slice
}

export interface WheelState {
  eventId: string;
  title: string;
  description?: string;
  creator: string;
  items: WheelItem[];
  maxPlays?: number;
  spins: WheelSpinResult[];
  playsByUser: Map<string, number>;
  rejectedOpIds: Set<string>;
}

function readUint64BE(bytes: Uint8Array, offset: number): bigint {
  let result = 0n;
  for (let i = 0; i < 8; i++) {
    result = (result << 8n) | BigInt(bytes[offset + i]!);
  }
  return result;
}

/**
 * Provably deterministic draw formula matching HaloDomain `WheelModule`:
 * digest = SHA256("halo.wheel.v1|" + wheelEventID + "|" + spinEventID)
 * n0 = uint64_be(digest[0..7]), ticket = n0 % totalWeight
 * n1 = uint64_be(digest[8..15]), offset = 0.15 + 0.7 * (Number(n1 >> 11n) / 2^53)
 */
export async function computeWheelDraw(
  wheelEventId: string,
  spinEventId: string,
  items: WheelItem[],
): Promise<{ winningItem: WheelItem; winningIndex: number; offset: number }> {
  const input = new TextEncoder().encode(`halo.wheel.v1|${wheelEventId}|${spinEventId}`);
  const digest = await sha256Bytes(input);

  const n0 = readUint64BE(digest, 0);
  const totalWeight = BigInt(
    Math.max(
      1,
      items.reduce((sum, item) => sum + Math.max(item.weight, 0), 0),
    ),
  );
  let ticket = Number(n0 % totalWeight);

  let winningIndex = items.length - 1;
  for (let i = 0; i < items.length; i++) {
    const w = Math.max(items[i]!.weight, 0);
    if (ticket < w) {
      winningIndex = i;
      break;
    }
    ticket -= w;
  }

  const n1 = readUint64BE(digest, 8);
  const fraction = Number(n1 >> 11n) / 9007199254740992; // 2^53
  const offset = 0.15 + 0.7 * fraction;

  return {
    winningItem: items[winningIndex]!,
    winningIndex,
    offset,
  };
}

export async function reduceWheel(
  root: DecodedInteractiveEvent,
  candidates: DecodedInteractiveEvent[],
): Promise<WheelState | null> {
  if (root.envelope.kind !== WHEEL_KIND || root.envelope.version !== 1) return null;
  const data = root.envelope.data;
  const title = typeof data.title === 'string' ? data.title.trim() : '';
  if (!title || title.length > 200 || !Array.isArray(data.items)) return null;
  if (data.items.length < WHEEL_MIN_ITEMS || data.items.length > WHEEL_MAX_ITEMS) return null;

  let description: string | undefined;
  if (typeof data.description === 'string') {
    const trimmed = data.description.trim();
    if (trimmed.length > 500) return null;
    if (trimmed.length > 0) description = trimmed;
  }

  let maxPlays: number | undefined;
  if (data.max_plays !== undefined && data.max_plays !== null) {
    if (
      typeof data.max_plays !== 'number' ||
      !Number.isInteger(data.max_plays) ||
      data.max_plays < 1 ||
      data.max_plays > 100
    ) {
      return null;
    }
    maxPlays = data.max_plays;
  }

  const items: WheelItem[] = [];
  const seenIds = new Set<string>();
  for (const raw of data.items) {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
    const obj = raw as Record<string, unknown>;
    const id = typeof obj.id === 'string' ? obj.id : '';
    const label = typeof obj.label === 'string' ? obj.label.trim() : '';
    const weight = typeof obj.weight === 'number' ? obj.weight : -1;
    const lose = obj.lose === true;
    if (
      !isValidItemId(id) ||
      seenIds.has(id) ||
      !label ||
      label.length > 80 ||
      !Number.isInteger(weight) ||
      weight < 1 ||
      weight > WHEEL_MAX_WEIGHT
    ) {
      return null;
    }
    seenIds.add(id);
    items.push({ id, label, weight, lose });
  }

  const spins: WheelSpinResult[] = [];
  const playsByUser = new Map<string, number>();
  const rejectedOpIds = new Set<string>();

  const ops = selectInteractiveOperations(root, candidates);
  for (const opEv of ops) {
    if (opEv.envelope.op !== 'wheel.spin') continue;
    const currentPlays = playsByUser.get(opEv.sender) ?? 0;
    if (maxPlays !== undefined && currentPlays >= maxPlays) {
      rejectedOpIds.add(opEv.envelope.opId!);
      continue;
    }
    playsByUser.set(opEv.sender, currentPlays + 1);
    const draw = await computeWheelDraw(root.eventId, opEv.eventId, items);
    spins.push({
      eventId: opEv.eventId,
      opId: opEv.envelope.opId!,
      sender: opEv.sender,
      timestamp: opEv.originServerTs,
      ...draw,
    });
  }

  return {
    eventId: root.eventId,
    title,
    description,
    creator: root.sender,
    items,
    maxPlays,
    spins,
    playsByUser,
    rejectedOpIds,
  };
}

export function buildWheelRootContent(params: {
  title: string;
  description?: string;
  items: Array<{ id: string; label: string; weight: number; lose?: boolean }>;
  maxPlays?: number;
}): Record<string, unknown> {
  const data: Record<string, unknown> = {
    title: params.title.trim(),
    items: params.items.map((i) => ({
      id: i.id,
      label: i.label.trim(),
      weight: i.weight,
      ...(i.lose ? { lose: true } : {}),
    })),
  };
  if (params.description?.trim()) data.description = params.description.trim();
  if (params.maxPlays !== undefined) data.max_plays = params.maxPlays;

  return buildInteractiveRootContent({
    kind: WHEEL_KIND,
    data,
    body: `🎡 ${params.title.trim()} (${params.items.map((i) => i.label).join(' / ')})`,
  });
}

/**
 * Coin Flip preset using standard `play.wheel` (100% wire-compatible with Halo iOS).
 */
export function buildCoinFlipRootContent(title = 'Coin Flip'): Record<string, unknown> {
  return buildWheelRootContent({
    title,
    description: 'Provably fair 50/50 coin flip',
    items: [
      { id: 'heads1', label: 'Heads', weight: 1 },
      { id: 'tails1', label: 'Tails', weight: 1 },
    ],
  });
}

export function buildWheelSpinOp(rootEventId: string, opId: string): {
  eventType: string;
  content: Record<string, unknown>;
} {
  return buildInteractiveUpdateContent({
    kind: WHEEL_KIND,
    rootEventId,
    op: 'wheel.spin',
    opId,
    data: {},
  });
}
