import { compareUtf8, MAX_SAFE_CANONICAL_INT } from '../canonicalJson';
import { isValidMatrixUserId } from '../interactive/envelope';
import {
  COIN_EVENT_TYPES,
  COIN_MAX_CHECKPOINT_ACCOUNTS,
  COIN_MAX_NAME_LENGTH,
  COIN_MAX_TEXT_LENGTH,
  COIN_PROTOCOL_VERSION,
  computeCoinEntryHash,
  isValidCoinAccount,
  isValidCoinAmount,
  isValidCoinCode,
  isValidHex64,
  type CoinAccount,
  type CoinCoordinator,
  type CoinCurrency,
} from './protocol';

export interface RawCoinEvent {
  eventId: string;
  roomId: string;
  type: string;
  sender: string;
  senderDevice?: string;
  originServerTs: number;
  content: Record<string, unknown>;
  isEncrypted: boolean;
  isRedacted?: boolean;
  isUndecryptable?: boolean;
}

export type CoinLedgerStatus =
  | 'complete'
  | 'rebuilding'
  | 'incomplete'
  | 'declaredUnreadable'
  | 'degraded'
  | 'frozen';

export interface CoinDecodedIntent {
  eventId: string;
  sender: string;
  timestamp: number;
  opId: string;
  action: 'transfer' | 'burn';
  to?: string;
  amount: number;
  memo?: string;
  expiresAt?: number;
  isRedacted: boolean;
}

export interface CoinChainEntry {
  eventId: string;
  hash: string;
  seq: number;
  epoch: number;
  prev: string;
  sender: string;
  senderDevice?: string;
  timestamp: number;
  type: string;
  op: string;
  content: Record<string, unknown>;
}

export interface CoinLedgerState {
  roomId: string;
  genesisEventId: string;
  genesisHash: string;
  issuer: string;
  currency: CoinCurrency;
  supplyCap?: number;
  coordinator: CoinCoordinator;
  epoch: number;
  head: { seq: number; hash: string; eventId: string };
  supply: number;
  balances: Map<CoinAccount, number>;
  entries: CoinChainEntry[];
  pendingIntents: CoinDecodedIntent[];
  consumedIntentIds: Set<string>;
  status: CoinLedgerStatus;
  statusReason?: string;
  forkPoint?: { seq: number; hash: string; eventId: string };
}

function getRelatesTo(content: Record<string, unknown>): { relType?: string; eventId?: string } {
  const rel = content['m.relates_to'] as Record<string, unknown> | undefined;
  if (!rel || typeof rel !== 'object') return {};
  return {
    relType: typeof rel.rel_type === 'string' ? rel.rel_type : undefined,
    eventId: typeof rel.event_id === 'string' ? rel.event_id : undefined,
  };
}

function parseGenesis(ev: RawCoinEvent): {
  currency: CoinCurrency;
  coordinator: CoinCoordinator;
  supplyCap?: number;
} | null {
  if (ev.type !== COIN_EVENT_TYPES.config || ev.isRedacted || ev.isUndecryptable) return null;
  const rel = getRelatesTo(ev.content);
  if (rel.relType || rel.eventId) return null;
  const c = ev.content;
  if (c.v !== COIN_PROTOCOL_VERSION || c.seq !== 0 || c.epoch !== 0 || c.op !== 'genesis') {
    return null;
  }

  const cur = c.currency as Record<string, unknown> | undefined;
  const coord = c.coordinator as Record<string, unknown> | undefined;
  if (!cur || !coord) return null;

  const code = typeof cur.code === 'string' ? cur.code : '';
  const name = typeof cur.name === 'string' ? cur.name.trim() : '';
  const decimals = typeof cur.decimals === 'number' ? cur.decimals : -1;
  if (
    !isValidCoinCode(code) ||
    !name ||
    name.length > COIN_MAX_NAME_LENGTH ||
    !Number.isInteger(decimals) ||
    decimals < 0 ||
    decimals > 6
  ) {
    return null;
  }

  const coordUser = typeof coord.user === 'string' ? coord.user : '';
  const coordDevice = typeof coord.device === 'string' ? coord.device : '';
  if (!isValidMatrixUserId(coordUser) || !coordDevice) return null;

  let supplyCap: number | undefined;
  if (c.supply_cap !== undefined && c.supply_cap !== null) {
    if (!isValidCoinAmount(c.supply_cap)) return null;
    supplyCap = c.supply_cap;
  }

  return {
    currency: { code, name, decimals },
    coordinator: { user: coordUser, device: coordDevice },
    supplyCap,
  };
}

interface WalkState {
  currency: CoinCurrency;
  supplyCap?: number;
  coordinator: CoinCoordinator;
  epoch: number;
  head: { seq: number; hash: string; eventId: string };
  supply: number;
  balances: Map<CoinAccount, number>;
  entries: CoinChainEntry[];
  consumedIntentIds: Set<string>;
  consumedIntentKeys: Set<string>;
  abandoned: Set<string>;
  authors: Set<string>;
  status: CoinLedgerStatus;
  statusReason?: string;
  forkPoint?: { seq: number; hash: string; eventId: string };
}

function cloneWalk(w: WalkState): WalkState {
  return {
    currency: { ...w.currency },
    supplyCap: w.supplyCap,
    coordinator: { ...w.coordinator },
    epoch: w.epoch,
    head: { ...w.head },
    supply: w.supply,
    balances: new Map(w.balances),
    entries: [...w.entries],
    consumedIntentIds: new Set(w.consumedIntentIds),
    consumedIntentKeys: new Set(w.consumedIntentKeys),
    abandoned: new Set(w.abandoned),
    authors: new Set(w.authors),
    status: w.status,
    statusReason: w.statusReason,
    forkPoint: w.forkPoint ? { ...w.forkPoint } : undefined,
  };
}

function adjustBalance(balances: Map<CoinAccount, number>, account: CoinAccount, delta: number): boolean {
  const next = (balances.get(account) ?? 0) + delta;
  if (next < 0 || next > MAX_SAFE_CANONICAL_INT) return false;
  if (next === 0) balances.delete(account);
  else balances.set(account, next);
  return true;
}

type ApplyResult =
  | { kind: 'ok'; next: WalkState }
  | { kind: 'blocked'; reason: 'unknownDevice' | 'intentMissing' }
  | { kind: 'invalid' };

function applyEntry(
  walk: WalkState,
  entry: CoinChainEntry,
  issuer: string,
  intentsById: Map<string, CoinDecodedIntent>,
): ApplyResult {
  const c = entry.content;
  const op = entry.op;

  if (entry.seq !== walk.head.seq + 1 || entry.prev !== walk.head.hash) {
    return { kind: 'invalid' };
  }

  const isIssuerOp = entry.type === COIN_EVENT_TYPES.config && (op === 'takeover' || op === 'resolve');
  if (isIssuerOp) {
    if (entry.sender !== issuer) return { kind: 'invalid' };
  } else {
    if (entry.sender !== walk.coordinator.user) return { kind: 'invalid' };
    if (!entry.senderDevice) return { kind: 'blocked', reason: 'unknownDevice' };
    if (entry.senderDevice !== walk.coordinator.device) return { kind: 'invalid' };
  }

  const next = cloneWalk(walk);

  if (entry.type === COIN_EVENT_TYPES.settlement) {
    if (entry.epoch !== walk.epoch) return { kind: 'invalid' };

    if (op === 'mint' || op === 'reward') {
      const to = c.to;
      const amount = c.amount;
      if (!isValidCoinAmount(amount)) return { kind: 'invalid' };
      if (op === 'mint' && !isValidCoinAccount(to)) return { kind: 'invalid' };
      if (op === 'reward' && (typeof to !== 'string' || !isValidMatrixUserId(to))) return { kind: 'invalid' };
      if (next.supply + amount > MAX_SAFE_CANONICAL_INT) return { kind: 'invalid' };
      if (next.supplyCap !== undefined && next.supply + amount > next.supplyCap) return { kind: 'invalid' };
      if (!adjustBalance(next.balances, to as CoinAccount, amount)) return { kind: 'invalid' };
      next.supply += amount;
    } else if (op === 'system_transfer') {
      const to = c.to;
      const amount = c.amount;
      if (typeof to !== 'string' || !isValidMatrixUserId(to) || !isValidCoinAmount(amount)) {
        return { kind: 'invalid' };
      }
      if (!adjustBalance(next.balances, 'treasury', -amount)) return { kind: 'invalid' };
      if (!adjustBalance(next.balances, to, amount)) return { kind: 'invalid' };
    } else if (op === 'transfer' || op === 'burn' || op === 'reject') {
      const intentId = typeof c.intent === 'string' ? c.intent : '';
      if (!intentId || next.consumedIntentIds.has(intentId)) return { kind: 'invalid' };
      const intent = intentsById.get(intentId);
      if (!intent) return { kind: 'blocked', reason: 'intentMissing' };
      const intentKey = `${intent.sender}\0${intent.opId}`;
      if (!intent.isRedacted && next.consumedIntentKeys.has(intentKey)) return { kind: 'invalid' };

      if (op === 'transfer') {
        const from = typeof c.from === 'string' ? c.from : '';
        const to = typeof c.to === 'string' ? c.to : '';
        const amount = c.amount;
        if (!isValidMatrixUserId(from) || !isValidMatrixUserId(to) || from === to || !isValidCoinAmount(amount)) {
          return { kind: 'invalid' };
        }
        if (intent.sender !== from) return { kind: 'invalid' };
        if (!intent.isRedacted) {
          if (intent.action !== 'transfer' || intent.to !== to || intent.amount !== amount) {
            return { kind: 'invalid' };
          }
          if (intent.expiresAt !== undefined && entry.timestamp > intent.expiresAt) {
            return { kind: 'invalid' };
          }
        } else if (next.status === 'complete') {
          next.status = 'degraded';
          next.statusReason = 'intentRedacted';
        }
        if (!adjustBalance(next.balances, from, -amount)) return { kind: 'invalid' };
        if (!adjustBalance(next.balances, to, amount)) return { kind: 'invalid' };
      } else if (op === 'burn') {
        const from = typeof c.from === 'string' ? c.from : '';
        const amount = c.amount;
        if (!isValidMatrixUserId(from) || !isValidCoinAmount(amount)) return { kind: 'invalid' };
        if (intent.sender !== from) return { kind: 'invalid' };
        if (!intent.isRedacted) {
          if (intent.action !== 'burn' || intent.amount !== amount) return { kind: 'invalid' };
          if (intent.expiresAt !== undefined && entry.timestamp > intent.expiresAt) {
            return { kind: 'invalid' };
          }
        } else if (next.status === 'complete') {
          next.status = 'degraded';
          next.statusReason = 'intentRedacted';
        }
        if (next.supply - amount < 0) return { kind: 'invalid' };
        if (!adjustBalance(next.balances, from, -amount)) return { kind: 'invalid' };
        next.supply -= amount;
      }

      next.consumedIntentIds.add(intentId);
      if (!intent.isRedacted) next.consumedIntentKeys.add(intentKey);
    } else {
      return { kind: 'invalid' };
    }
  } else if (entry.type === COIN_EVENT_TYPES.config) {
    if (op === 'update') {
      if (entry.epoch !== walk.epoch) return { kind: 'invalid' };
      const hasName = typeof c.name === 'string';
      const hasCap = c.supply_cap !== undefined && c.supply_cap !== null;
      if (!hasName && !hasCap) return { kind: 'invalid' };
      if (hasName) {
        const name = (c.name as string).trim();
        if (!name || name.length > COIN_MAX_NAME_LENGTH) return { kind: 'invalid' };
        next.currency.name = name;
      }
      if (hasCap) {
        if (!isValidCoinAmount(c.supply_cap) || c.supply_cap < next.supply) return { kind: 'invalid' };
        next.supplyCap = c.supply_cap;
      }
    } else if (op === 'authority' || op === 'takeover') {
      if (entry.epoch !== walk.epoch + 1) return { kind: 'invalid' };
      const coord = c.coordinator as Record<string, unknown> | undefined;
      if (!coord || typeof coord.user !== 'string' || !isValidMatrixUserId(coord.user) || typeof coord.device !== 'string' || !coord.device) {
        return { kind: 'invalid' };
      }
      next.coordinator = { user: coord.user, device: coord.device };
      next.authors.add(coord.user);
      next.epoch += 1;
      if (op === 'takeover' && Array.isArray(c.abandon)) {
        for (const h of c.abandon) {
          if (typeof h !== 'string' || !isValidHex64(h)) return { kind: 'invalid' };
          next.abandoned.add(h);
        }
      }
    } else if (op === 'resolve') {
      if (entry.epoch !== walk.epoch) return { kind: 'invalid' };
      if (!Array.isArray(c.abandon) || c.abandon.length === 0) return { kind: 'invalid' };
      for (const h of c.abandon) {
        if (typeof h !== 'string' || !isValidHex64(h)) return { kind: 'invalid' };
        next.abandoned.add(h);
      }
    } else {
      return { kind: 'invalid' };
    }
  } else if (entry.type === COIN_EVENT_TYPES.checkpoint) {
    if (entry.epoch !== walk.epoch || op !== 'checkpoint') return { kind: 'invalid' };
    const supply = typeof c.supply === 'number' ? c.supply : -1;
    const rawBalances = c.balances as Record<string, unknown> | undefined;
    if (supply !== next.supply || !rawBalances || typeof rawBalances !== 'object') {
      return { kind: 'invalid' };
    }
    const keys = Object.keys(rawBalances);
    if (keys.length > COIN_MAX_CHECKPOINT_ACCOUNTS || keys.length !== next.balances.size) {
      return { kind: 'invalid' };
    }
    for (const k of keys) {
      if (rawBalances[k] !== next.balances.get(k)) return { kind: 'invalid' };
    }
  } else {
    return { kind: 'invalid' };
  }

  next.head = { seq: entry.seq, hash: entry.hash, eventId: entry.eventId };
  next.entries.push(entry);
  return { kind: 'ok', next };
}

function walkFrom(
  current: WalkState,
  issuer: string,
  childrenByPrev: Map<string, CoinChainEntry[]>,
  intentsById: Map<string, CoinDecodedIntent>,
): WalkState {
  const candidates = childrenByPrev.get(current.head.hash) ?? [];
  if (candidates.length === 0) return current;

  const sorted = [...candidates].sort((a, b) => compareUtf8(a.hash, b.hash) || compareUtf8(a.eventId, b.eventId));

  // Deduplicate identical hashes (first by eventId wins)
  const uniqueByHash: CoinChainEntry[] = [];
  const seenHashes = new Set<string>();
  for (const c of sorted) {
    if (seenHashes.has(c.hash)) continue;
    seenHashes.add(c.hash);
    uniqueByHash.push(c);
  }

  const validBranches: Array<{ rootHash: string; walk: WalkState }> = [];
  let blockedReason: string | undefined;

  for (const cand of uniqueByHash) {
    const res = applyEntry(current, cand, issuer, intentsById);
    if (res.kind === 'blocked') {
      blockedReason = res.reason;
      continue;
    }
    if (res.kind === 'ok') {
      validBranches.push({
        rootHash: cand.hash,
        walk: walkFrom(res.next, issuer, childrenByPrev, intentsById),
      });
    }
  }

  if (blockedReason) {
    const out = cloneWalk(current);
    out.status = 'incomplete';
    out.statusReason = blockedReason;
    return out;
  }

  if (validBranches.length === 0) return current;
  if (validBranches.length === 1) return validBranches[0]!.walk;

  // Fork resolution: a branch wins iff it is the SOLE branch whose abandoned set contains all sibling root hashes
  const winners = validBranches.filter((branch) =>
    validBranches.every(
      (sibling) => sibling.rootHash === branch.rootHash || branch.walk.abandoned.has(sibling.rootHash),
    ),
  );
  if (winners.length === 1) {
    return winners[0]!.walk;
  }

  const frozen = cloneWalk(current);
  frozen.status = 'frozen';
  frozen.statusReason = 'unresolvedFork';
  frozen.forkPoint = { ...current.head };
  return frozen;
}

export async function reduceCoinLedger(
  roomId: string,
  rawEvents: RawCoinEvent[],
): Promise<CoinLedgerState | null> {
  // Deduplicate by eventId: redacted (2) > content (1) > undecryptable (0)
  const byId = new Map<string, RawCoinEvent>();
  const rank = (e: RawCoinEvent) => (e.isRedacted ? 2 : e.isUndecryptable ? 0 : 1);
  for (const ev of rawEvents) {
    if (!ev.isEncrypted) continue; // HCP v1 requires encrypted timeline events
    const prev = byId.get(ev.eventId);
    if (!prev || rank(ev) > rank(prev)) {
      byId.set(ev.eventId, ev);
    }
  }
  const events = Array.from(byId.values());

  // Find earliest valid genesis by (originServerTs, eventId)
  const geneses: Array<{ ev: RawCoinEvent; parsed: NonNullable<ReturnType<typeof parseGenesis>> }> = [];
  for (const ev of events) {
    const parsed = parseGenesis(ev);
    if (parsed) geneses.push({ ev, parsed });
  }
  if (geneses.length === 0) return null;

  geneses.sort(
    (a, b) => a.ev.originServerTs - b.ev.originServerTs || compareUtf8(a.ev.eventId, b.ev.eventId),
  );
  const { ev: genesisEv, parsed: genesis } = geneses[0]!;
  const genesisHash = await computeCoinEntryHash({
    roomId,
    sender: genesisEv.sender,
    eventType: genesisEv.type,
    content: genesisEv.content,
  });

  // Collect intents & chain entries referencing genesis
  const intentsById = new Map<string, CoinDecodedIntent>();
  const childrenByPrev = new Map<string, CoinChainEntry[]>();

  for (const ev of events) {
    if (ev.eventId === genesisEv.eventId) continue;
    const rel = getRelatesTo(ev.content);
    if (rel.relType === 'm.replace') continue; // edits always rejected

    if (ev.type === COIN_EVENT_TYPES.intent) {
      if (ev.isRedacted) {
        intentsById.set(ev.eventId, {
          eventId: ev.eventId,
          sender: ev.sender,
          timestamp: ev.originServerTs,
          opId: '',
          action: 'transfer',
          amount: 0,
          isRedacted: true,
        });
        continue;
      }
      if (ev.isUndecryptable || rel.relType !== 'm.reference' || rel.eventId !== genesisEv.eventId) continue;
      const c = ev.content;
      const opId = typeof c.op_id === 'string' ? c.op_id : '';
      const action = c.action === 'transfer' || c.action === 'burn' ? c.action : null;
      const amount = c.amount;
      if (c.v !== COIN_PROTOCOL_VERSION || opId.length < 1 || opId.length > 64 || !action || !isValidCoinAmount(amount)) {
        continue;
      }
      let to: string | undefined;
      if (action === 'transfer') {
        if (typeof c.to !== 'string' || !isValidMatrixUserId(c.to) || c.to === ev.sender) continue;
        to = c.to;
      } else if (c.to !== undefined) {
        continue;
      }
      const memo =
        typeof c.memo === 'string' && c.memo.trim().length > 0 && c.memo.trim().length <= COIN_MAX_TEXT_LENGTH
          ? c.memo.trim()
          : undefined;
      const expiresAt =
        typeof c.expires_at === 'number' && Number.isInteger(c.expires_at) && c.expires_at > 0
          ? c.expires_at
          : undefined;
      intentsById.set(ev.eventId, {
        eventId: ev.eventId,
        sender: ev.sender,
        timestamp: ev.originServerTs,
        opId,
        action,
        to,
        amount,
        memo,
        expiresAt,
        isRedacted: false,
      });
      continue;
    }

    if (
      ev.type === COIN_EVENT_TYPES.config ||
      ev.type === COIN_EVENT_TYPES.settlement ||
      ev.type === COIN_EVENT_TYPES.checkpoint
    ) {
      if (ev.isRedacted || ev.isUndecryptable) continue;
      if (rel.relType !== 'm.reference' || rel.eventId !== genesisEv.eventId) continue;
      const c = ev.content;
      if (
        c.v !== COIN_PROTOCOL_VERSION ||
        typeof c.seq !== 'number' ||
        !Number.isInteger(c.seq) ||
        c.seq < 1 ||
        typeof c.epoch !== 'number' ||
        !Number.isInteger(c.epoch) ||
        c.epoch < 0 ||
        typeof c.prev !== 'string' ||
        !isValidHex64(c.prev) ||
        typeof c.op !== 'string'
      ) {
        continue;
      }
      const hash = await computeCoinEntryHash({
        roomId,
        sender: ev.sender,
        eventType: ev.type,
        content: ev.content,
        ledgerGenesisId: genesisEv.eventId,
      });
      const entry: CoinChainEntry = {
        eventId: ev.eventId,
        hash,
        seq: c.seq,
        epoch: c.epoch,
        prev: c.prev,
        sender: ev.sender,
        senderDevice: ev.senderDevice,
        timestamp: ev.originServerTs,
        type: ev.type,
        op: c.op,
        content: ev.content,
      };
      const list = childrenByPrev.get(entry.prev) ?? [];
      list.push(entry);
      childrenByPrev.set(entry.prev, list);
    }
  }

  const initial: WalkState = {
    currency: genesis.currency,
    supplyCap: genesis.supplyCap,
    coordinator: genesis.coordinator,
    epoch: 0,
    head: { seq: 0, hash: genesisHash, eventId: genesisEv.eventId },
    supply: 0,
    balances: new Map(),
    entries: [],
    consumedIntentIds: new Set(),
    consumedIntentKeys: new Set(),
    abandoned: new Set(),
    authors: new Set([genesisEv.sender, genesis.coordinator.user]),
    status: 'complete',
  };

  const finalWalk = walkFrom(initial, genesisEv.sender, childrenByPrev, intentsById);

  const pendingIntents = Array.from(intentsById.values())
    .filter((i) => !i.isRedacted && !finalWalk.consumedIntentIds.has(i.eventId))
    .sort((a, b) => a.timestamp - b.timestamp || compareUtf8(a.eventId, b.eventId));

  return {
    roomId,
    genesisEventId: genesisEv.eventId,
    genesisHash,
    issuer: genesisEv.sender,
    currency: finalWalk.currency,
    supplyCap: finalWalk.supplyCap,
    coordinator: finalWalk.coordinator,
    epoch: finalWalk.epoch,
    head: finalWalk.head,
    supply: finalWalk.supply,
    balances: finalWalk.balances,
    entries: finalWalk.entries,
    pendingIntents,
    consumedIntentIds: finalWalk.consumedIntentIds,
    status: finalWalk.status,
    statusReason: finalWalk.statusReason,
    forkPoint: finalWalk.forkPoint,
  };
}
