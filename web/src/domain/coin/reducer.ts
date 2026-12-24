import { compareUtf8, MAX_SAFE_CANONICAL_INT } from '../canonicalJson';
import {
  COIN_EVENT_TYPES,
  computeCoinEntryHash,
  isCoinTimelineEventType,
  type CoinAccount,
  type CoinCoordinator,
  type CoinCurrency,
} from './protocol';
import {
  decodeCoinEntry,
  decodeCoinGenesis,
  decodeCoinIntent,
  isCoinEdit,
  type CoinEntry,
  type CoinGenesis,
  type CoinIntent,
  type CoinOperation,
} from './wire';

/**
 * Computes a Coin ledger from its events (ADR-0032), with the rules of iOS `CoinReducer`. Both are checked against
 * docs/coin/conformance/coin_reducer_v1.json. The same events give the same state in any arrival order.
 */

/** One event of a ledger as this device could read it. Immutable: a change (decrypted, redacted) is a new value. */
export interface RawCoinEvent {
  eventId: string;
  roomId: string;
  /** Undefined when the event can't be decrypted: the server only shows `m.room.encrypted`. */
  type?: string;
  sender: string;
  /** Undefined when this device can't tell which device sent the event. */
  senderDevice?: string;
  originServerTs: number;
  /** The `m.reference` target; undefined for a genesis. */
  relatesTo?: string;
  state: 'content' | 'redacted' | 'undecryptable';
  /** Empty unless `state` is `content`. */
  content: Record<string, unknown>;
  /**
   * The sending device isn't known to be `sender`'s: not signed by their identity, or that identity changed and this person hasn't
   * accepted it. Being encrypted isn't enough: anyone with the account's password can add a device, and the server can swap an identity.
   */
  unproven?: boolean;
}

/** How far a ledger can be trusted. The reducer gives only complete, incomplete, degraded and frozen. */
export type CoinLedgerStatus =
  | 'complete'
  /** Events are still being read from the server. */
  | 'rebuilding'
  /** Entries this device can't read or doesn't hold. */
  | 'incomplete'
  /** Entries were deleted, or built on an invalid one. */
  | 'degraded'
  /** Two valid entries follow the same one. */
  | 'frozen';

export type CoinIssueReason =
  | 'malformed'
  | 'edited'
  | 'wrongRoom'
  | 'unauthorized'
  | 'wrongEpoch'
  | 'wrongSequence'
  | 'unknownPredecessor'
  | 'invalidPredecessor'
  | 'insufficientBalance'
  | 'overflow'
  | 'capExceeded'
  | 'intentMissing'
  | 'intentMismatch'
  | 'intentConsumed'
  | 'intentExpired'
  | 'intentRedacted'
  | 'redacted'
  | 'undecryptable'
  | 'checkpointMismatch'
  | 'fork'
  | 'abandoned'
  | 'duplicate'
  | 'unknownDevice'
  /** May be real, so an entry isn't skipped; may be forged, so it changes nothing. A proven entry in the same place beats it. */
  | 'unprovenSender';

export interface CoinIssue {
  eventId: string;
  reason: CoinIssueReason;
}

export interface CoinPosition {
  seq: number;
  hash: string;
  eventId: string;
}

export type CoinPendingIntent = CoinIntent & { eventId: string; sender: string; timestamp: number };

export interface CoinChainEntry {
  eventId: string;
  hash: string;
  seq: number;
  sender: string;
  timestamp: number;
  operation: CoinOperation;
}

export interface CoinLedgerState {
  roomId: string;
  genesisEventId: string;
  issuer: string;
  currency: CoinCurrency;
  supplyCap?: number;
  coordinator: CoinCoordinator;
  epoch: number;
  /** The last verified entry (the genesis when nothing else is). */
  head: CoinPosition;
  supply: number;
  /** Non-zero balances only. */
  balances: Map<CoinAccount, number>;
  /** The verified chain after the genesis, in order. */
  entries: CoinChainEntry[];
  /** Valid requests the chain hasn't settled, oldest first. */
  pendingIntents: CoinPendingIntent[];
  status: CoinLedgerStatus;
  /** Why events didn't count; for diagnostics and tests. */
  issues: CoinIssue[];
  /** Where the ledger forked, when frozen. */
  forkPoint?: CoinPosition;
  /**
   * Nothing but unproven entries keeps this ledger from being complete. The coordinator may then write the next entry, which beats
   * them; otherwise one forged event would stop the ledger for good.
   */
  isHeldByUnprovenOnly: boolean;
}

interface ChainItem {
  event: RawCoinEvent;
  entry: CoinEntry;
  hash: string;
}

interface IntentItem {
  event: RawCoinEvent;
  intent: CoinIntent;
}

/** The ledger at one position of the chain. */
interface Walk {
  currency: CoinCurrency;
  supplyCap?: number;
  coordinator: CoinCoordinator;
  epoch: number;
  head: CoinPosition;
  supply: number;
  balances: Map<CoinAccount, number>;
  entries: CoinChainEntry[];
  consumedIntents: Set<string>;
  consumedKeys: Set<string>;
  abandoned: Set<string>;
  /** The issuer and every coordinator the chain names: only their events can make a ledger incomplete or degraded. */
  authors: Set<string>;
  /** Entries that can't be decided yet: what follows them isn't a gap of its own. */
  blocked: Set<string>;
  incomplete: boolean;
  /** Stopped at an entry whose sender isn't proven; counts as incomplete. */
  unproven: boolean;
  degraded: boolean;
  forkPoint?: CoinPosition;
}

type Commit = (walk: Walk) => void;
type Outcome =
  | { kind: 'valid'; commit: Commit }
  | { kind: 'invalid'; reason: CoinIssueReason }
  /** Can't be decided with the events this device holds. */
  | { kind: 'blocked'; reason: CoinIssueReason };

const invalid = (reason: CoinIssueReason): Outcome => ({ kind: 'invalid', reason });

class Issues {
  private readonly byKey = new Map<string, CoinIssue>();

  add(eventId: string, reason: CoinIssueReason): void {
    this.byKey.set(`${eventId}\0${reason}`, { eventId, reason });
  }

  addAll(other: Issues): void {
    for (const [key, issue] of other.byKey) this.byKey.set(key, issue);
  }

  sorted(): CoinIssue[] {
    return [...this.byKey.values()].sort(
      (a, b) => compareUtf8(a.eventId, b.eventId) || compareUtf8(a.reason, b.reason),
    );
  }
}

function cloneWalk(walk: Walk): Walk {
  return {
    ...walk,
    balances: new Map(walk.balances),
    entries: [...walk.entries],
    consumedIntents: new Set(walk.consumedIntents),
    consumedKeys: new Set(walk.consumedKeys),
    abandoned: new Set(walk.abandoned),
    authors: new Set(walk.authors),
    blocked: new Set(walk.blocked),
  };
}

function intentKey(sender: string, intent: CoinIntent): string {
  return `${sender}\0${intent.opId}`;
}

function byTimeThenId(a: RawCoinEvent, b: RawCoinEvent): number {
  return a.originServerTs - b.originServerTs || compareUtf8(a.eventId, b.eventId);
}

/** One copy per event: a redacted copy wins (the event is redacted now), then a readable one, a proven one first. */
export function preferredCoinEvent(a: RawCoinEvent, b: RawCoinEvent): RawCoinEvent {
  const rank = (event: RawCoinEvent) =>
    event.state === 'redacted' ? 3 : event.state === 'undecryptable' ? 0 : event.unproven ? 1 : 2;
  return rank(b) > rank(a) ? b : a;
}

function readGenesis(event: RawCoinEvent): CoinGenesis | null {
  if (event.unproven || event.type !== COIN_EVENT_TYPES.config || event.relatesTo !== undefined || event.state !== 'content') return null;
  return decodeCoinGenesis(event.content);
}

// Hashing is the slow part and events are immutable, so each is hashed once per page load.
const hashes = new WeakMap<RawCoinEvent, string>();

async function hashOf(event: RawCoinEvent): Promise<string> {
  const known = hashes.get(event);
  if (known) return known;
  const hash = await computeCoinEntryHash({
    roomId: event.roomId,
    sender: event.sender,
    eventType: event.type ?? '',
    content: event.content,
    ledgerGenesisId: event.relatesTo,
  });
  hashes.set(event, hash);
  return hash;
}

/** The room's ledger is its earliest valid genesis by `(origin_server_ts, event ID)`; every client picks the same one. */
export function roomCoinGenesis(events: Iterable<RawCoinEvent>): RawCoinEvent | null {
  const geneses = [...events].filter((event) => readGenesis(event) !== null).sort(byTimeThenId);
  return geneses[0] ?? null;
}

/** The ledger `genesis` creates, or null when it isn't a readable, valid genesis. Unrelated events are ignored. */
export async function reduceCoinLedger(
  genesis: RawCoinEvent,
  events: Iterable<RawCoinEvent>,
): Promise<CoinLedgerState | null> {
  const decoded = readGenesis(genesis);
  if (!decoded) return null;
  const reduction = new Reduction(genesis, await hashOf(genesis), decoded);
  await reduction.load(events);
  return reduction.run();
}

class Reduction {
  private readonly children = new Map<string, ChainItem[]>();
  private readonly chainItems: ChainItem[] = [];
  private readonly intents = new Map<string, IntentItem>();
  private readonly redactedIntents = new Map<string, string>();
  /** Events that may be chain entries this device can't read. */
  private readonly unreadable: Array<{ event: RawCoinEvent; reason: 'redacted' | 'undecryptable' | 'malformed' }> = [];
  private readonly issues = new Issues();
  private readonly visited = new Set<string>();
  /** Entries by known authors that were judged invalid. */
  private readonly invalidHashes = new Set<string>();

  constructor(
    private readonly genesis: RawCoinEvent,
    private readonly genesisHash: string,
    private readonly decoded: CoinGenesis,
  ) {}

  private get ledger(): string {
    return this.genesis.eventId;
  }

  async load(events: Iterable<RawCoinEvent>): Promise<void> {
    const unique = new Map<string, RawCoinEvent>();
    for (const event of events) {
      if (event.eventId === this.ledger || event.relatesTo !== this.ledger) continue;
      const held = unique.get(event.eventId);
      unique.set(event.eventId, held ? preferredCoinEvent(held, event) : event);
    }
    await Promise.all([...unique.values()].map((event) => this.classify(event)));
    for (const siblings of this.children.values()) {
      siblings.sort((a, b) => compareUtf8(a.hash, b.hash) || compareUtf8(a.event.eventId, b.event.eventId));
    }
  }

  private async classify(event: RawCoinEvent): Promise<void> {
    if (event.roomId !== this.genesis.roomId) return this.issues.add(event.eventId, 'wrongRoom');
    if (event.state === 'undecryptable') {
      this.unreadable.push({ event, reason: 'undecryptable' });
      return;
    }
    if (event.type === undefined || !isCoinTimelineEventType(event.type)) return;
    if (event.state === 'redacted') {
      if (event.type === COIN_EVENT_TYPES.intent) this.redactedIntents.set(event.eventId, event.sender);
      else this.unreadable.push({ event, reason: 'redacted' });
      return;
    }
    if (isCoinEdit(event.content)) return this.issues.add(event.eventId, 'edited');
    if (event.type === COIN_EVENT_TYPES.intent) {
      const intent = decodeCoinIntent(event.content, event.sender, this.ledger);
      if (!intent) this.issues.add(event.eventId, 'malformed');
      // Never pending, so the coordinator can't settle a request its member didn't make.
      else if (event.unproven) this.issues.add(event.eventId, 'unprovenSender');
      else this.intents.set(event.eventId, { event, intent });
      return;
    }
    const entry = decodeCoinEntry(event.type, event.content, this.ledger);
    if (!entry) {
      this.issues.add(event.eventId, 'malformed');
      this.unreadable.push({ event, reason: 'malformed' });
      return;
    }
    const item: ChainItem = { event, entry, hash: await hashOf(event) };
    this.chainItems.push(item);
    const siblings = this.children.get(entry.prev);
    if (siblings) siblings.push(item);
    else this.children.set(entry.prev, [item]);
  }

  run(): CoinLedgerState {
    const { genesis, decoded, issues } = this;
    const result = this.walk(
      {
        currency: decoded.currency,
        supplyCap: decoded.supplyCap,
        coordinator: decoded.coordinator,
        epoch: 0,
        head: { seq: 0, hash: this.genesisHash, eventId: this.ledger },
        supply: 0,
        balances: new Map(),
        entries: [],
        consumedIntents: new Set(),
        consumedKeys: new Set(),
        abandoned: new Set(),
        authors: new Set([genesis.sender, decoded.coordinator.user]),
        blocked: new Set(),
        incomplete: false,
        unproven: false,
        degraded: false,
      },
      issues,
    );
    this.classifyLeftovers(result);
    const status = result.forkPoint
      ? 'frozen'
      : result.degraded
        ? 'degraded'
        : result.incomplete || result.unproven
          ? 'incomplete'
          : 'complete';
    return {
      roomId: genesis.roomId,
      genesisEventId: this.ledger,
      issuer: genesis.sender,
      currency: result.currency,
      supplyCap: result.supplyCap,
      coordinator: result.coordinator,
      epoch: result.epoch,
      head: result.head,
      supply: result.supply,
      balances: result.balances,
      entries: result.entries,
      pendingIntents: this.pendingAfter(result),
      status,
      issues: issues.sorted(),
      forkPoint: result.forkPoint,
      isHeldByUnprovenOnly: status === 'incomplete' && !result.incomplete,
    };
  }

  /** Walks from `current`, which it may change, to a head, a fork or a gap. */
  private walk(current: Walk, issues: Issues): Walk {
    for (;;) {
      const valid = new Map<string, { item: ChainItem; commit: Commit }>();
      let isBlocked = false;
      const unproven: string[] = [];
      for (const item of this.children.get(current.head.hash) ?? []) {
        this.visited.add(item.hash);
        if (item.event.unproven && item.entry.seq === current.head.seq + 1 && this.mayFollow(item, current)) {
          unproven.push(item.hash);
          issues.add(item.event.eventId, 'unprovenSender');
          continue;
        }
        const outcome =
          item.entry.seq === current.head.seq + 1 ? this.judge(item, current, issues) : invalid('wrongSequence');
        if (outcome.kind === 'valid') {
          // The same entry delivered twice has the same hash: a duplicate, not a second branch.
          if (valid.has(item.hash)) issues.add(item.event.eventId, 'duplicate');
          else valid.set(item.hash, { item, commit: outcome.commit });
          continue;
        }
        issues.add(item.event.eventId, outcome.reason);
        if (outcome.kind === 'blocked') {
          isBlocked = true;
          current.blocked.add(item.hash);
        } else if (current.authors.has(item.event.sender)) {
          this.invalidHashes.add(item.hash);
        }
      }
      const branches = [...valid.values()];
      if (isBlocked || branches.length === 0) {
        if (isBlocked) current.incomplete = true;
        else current.unproven = unproven.length > 0;
        for (const hash of unproven) current.blocked.add(hash);
        return current;
      }
      if (branches.length > 1) return this.fork(current, branches, issues);
      branches[0]!.commit(current);
    }
  }

  /** The branch whose issuer entries abandon every other one wins; otherwise the ledger is frozen at the fork point. */
  private fork(point: Walk, branches: Array<{ item: ChainItem; commit: Commit }>, issues: Issues): Walk {
    const outcomes = branches.map(({ item, commit }) => {
      const start = cloneWalk(point);
      commit(start);
      const local = new Issues();
      return { item, local, end: this.walk(start, local) };
    });
    const winners = outcomes.filter(({ item, end }) =>
      outcomes.every((other) => other.item === item || end.abandoned.has(other.item.hash)),
    );
    if (winners.length === 1) {
      const winner = winners[0]!;
      issues.addAll(winner.local);
      for (const outcome of outcomes) {
        if (outcome !== winner) issues.add(outcome.item.event.eventId, 'abandoned');
      }
      return winner.end;
    }
    point.forkPoint = point.head;
    for (const { item, local, end } of outcomes) {
      issues.addAll(local);
      issues.add(item.event.eventId, 'fork');
      for (const author of end.authors) point.authors.add(author);
    }
    return point;
  }

  /**
   * Whether `item`, whose sender isn't proven, could be the next entry if it were: the right user, on the coordinator's device where
   * that counts (or on one this device can't tell), in the right epoch. If not, `judge` says what is wrong with it.
   */
  private mayFollow({ event, entry }: ChainItem, walk: Walk): boolean {
    const { op } = entry.operation;
    if (op === 'takeover' || op === 'resolve') {
      if (event.sender !== this.genesis.sender) return false;
    } else {
      if (event.sender !== walk.coordinator.user) return false;
      if (event.senderDevice !== undefined && event.senderDevice !== walk.coordinator.device) return false;
    }
    return entry.epoch === walk.epoch + (startsEpoch(entry.operation) ? 1 : 0);
  }

  /** Whether `item` may follow `walk`, and what it changes. Nothing is changed until the commit runs. */
  private judge(item: ChainItem, walk: Walk, issues: Issues): Outcome {
    const { event, entry } = item;
    const { operation } = entry;
    const isIssuerOperation = operation.op === 'takeover' || operation.op === 'resolve';
    if (isIssuerOperation) {
      if (event.sender !== this.genesis.sender) return invalid('unauthorized');
    } else {
      if (event.sender !== walk.coordinator.user) return invalid('unauthorized');
      // It may be the real entry and can't be checked, so it isn't skipped as forged either.
      if (event.senderDevice === undefined) return { kind: 'blocked', reason: 'unknownDevice' };
      if (event.senderDevice !== walk.coordinator.device) return invalid('unauthorized');
    }
    if (entry.epoch !== walk.epoch + (startsEpoch(operation) ? 1 : 0)) return invalid('wrongEpoch');

    const outcome = this.judgeOperation(operation, event, walk, issues);
    if (outcome.kind !== 'valid') return outcome;
    return {
      kind: 'valid',
      commit: (next) => {
        outcome.commit(next);
        next.head = { seq: entry.seq, hash: item.hash, eventId: event.eventId };
        next.entries.push({ ...next.head, sender: event.sender, timestamp: event.originServerTs, operation });
      },
    };
  }

  private judgeOperation(operation: CoinOperation, event: RawCoinEvent, walk: Walk, issues: Issues): Outcome {
    switch (operation.op) {
      case 'takeover':
      case 'authority':
        return {
          kind: 'valid',
          commit: (next) => {
            next.coordinator = operation.coordinator;
            next.epoch += 1;
            next.authors.add(operation.coordinator.user);
            if (operation.op === 'takeover') for (const hash of operation.abandon) next.abandoned.add(hash);
          },
        };
      case 'resolve':
        return {
          kind: 'valid',
          commit: (next) => {
            for (const hash of operation.abandon) next.abandoned.add(hash);
          },
        };
      case 'mint':
      case 'reward': {
        const supply = walk.supply + operation.amount;
        if (supply > MAX_SAFE_CANONICAL_INT) return invalid('overflow');
        if (walk.supplyCap !== undefined && supply > walk.supplyCap) return invalid('capExceeded');
        return moved(walk, null, operation.to, operation.amount, (next) => {
          next.supply = supply;
        });
      }
      case 'system_transfer':
        return moved(walk, 'treasury', operation.to, operation.amount);
      case 'transfer':
      case 'burn': {
        const consumed = this.judgeIntent(operation, event, walk, issues);
        if (consumed.kind !== 'valid') return consumed;
        const to = operation.op === 'transfer' ? operation.to : null;
        return moved(walk, operation.from, to, operation.amount, (next) => {
          consumed.commit(next);
          if (operation.op === 'burn') next.supply -= operation.amount;
        });
      }
      case 'reject': {
        if (walk.consumedIntents.has(operation.intent)) return invalid('intentConsumed');
        // A refusal moves nothing, so it counts even when this device doesn't hold the request.
        const held = this.intents.get(operation.intent);
        const key = held && intentKey(held.event.sender, held.intent);
        if (key !== undefined && walk.consumedKeys.has(key)) return invalid('intentConsumed');
        return { kind: 'valid', commit: consume(operation.intent, key) };
      }
      case 'update':
        if (operation.supplyCap !== undefined && operation.supplyCap < walk.supply) return invalid('capExceeded');
        return {
          kind: 'valid',
          commit: (next) => {
            next.supplyCap = operation.supplyCap ?? next.supplyCap;
            next.currency = { ...next.currency, name: operation.name ?? next.currency.name };
          },
        };
      case 'checkpoint': {
        const agrees =
          operation.supply === walk.supply &&
          operation.balances.size === walk.balances.size &&
          [...operation.balances].every(([account, amount]) => walk.balances.get(account) === amount);
        return agrees ? { kind: 'valid', commit: () => {} } : invalid('checkpointMismatch');
      }
    }
  }

  /** Checks a settlement against the request it settles, which is consumed once by ID and once by `op_id`. */
  private judgeIntent(
    operation: Extract<CoinOperation, { op: 'transfer' | 'burn' }>,
    event: RawCoinEvent,
    walk: Walk,
    issues: Issues,
  ): Outcome {
    if (walk.consumedIntents.has(operation.intent)) return invalid('intentConsumed');
    const held = this.intents.get(operation.intent);
    if (held) {
      const { intent } = held;
      const matches =
        held.event.sender === operation.from &&
        intent.amount === operation.amount &&
        (intent.action === 'transfer'
          ? operation.op === 'transfer' && operation.to === intent.to
          : operation.op === 'burn');
      if (!matches) return invalid('intentMismatch');
      const key = intentKey(held.event.sender, intent);
      if (walk.consumedKeys.has(key)) return invalid('intentConsumed');
      if (intent.expiresAt !== undefined && event.originServerTs > intent.expiresAt) return invalid('intentExpired');
      return { kind: 'valid', commit: consume(operation.intent, key) };
    }
    const sender = this.redactedIntents.get(operation.intent);
    if (sender === undefined) return { kind: 'blocked', reason: 'intentMissing' };
    // The terms can't be checked any more; the sender still can.
    if (sender !== operation.from) return invalid('intentMismatch');
    issues.add(operation.intent, 'intentRedacted');
    return {
      kind: 'valid',
      commit: (next) => {
        consume(operation.intent)(next);
        next.degraded = true;
      },
    };
  }

  /** Gaps, redactions, unreadable events and entries built on invalid ones, from the ledger's authors only. */
  private classifyLeftovers(result: Walk): void {
    const byHash = new Map(this.chainItems.map((item) => [item.hash, item]));
    for (const item of this.chainItems) {
      if (this.visited.has(item.hash) || !result.authors.has(item.event.sender)) continue;
      const cause = this.causeOfGap(item, byHash, result.blocked);
      if (!cause) continue;
      if (item.event.unproven) {
        // An unproven entry can't damage a ledger. It still says something is missing, until the chain has passed its place.
        this.issues.add(item.event.eventId, 'unprovenSender');
        if (cause === 'unknownPredecessor' && item.entry.seq > result.head.seq) result.unproven = true;
        continue;
      }
      this.issues.add(item.event.eventId, cause);
      if (cause === 'invalidPredecessor') result.degraded = true;
      else result.incomplete = true;
    }
    for (const { event, reason } of this.unreadable) {
      if (!result.authors.has(event.sender)) continue;
      this.issues.add(event.eventId, reason);
      if (reason === 'redacted') result.degraded = true;
      else result.incomplete = true;
    }
  }

  /** Follows the predecessors back to the first one that explains why `item` was never reached. */
  private causeOfGap(
    item: ChainItem,
    byHash: Map<string, ChainItem>,
    blocked: Set<string>,
  ): 'unknownPredecessor' | 'invalidPredecessor' | null {
    let prev = item.entry.prev;
    // A hash chain has no cycles, so this ends; the bound says so.
    for (let step = 0; step <= this.chainItems.length; step += 1) {
      if (blocked.has(prev)) return null; // behind an undecided entry: already incomplete
      if (this.invalidHashes.has(prev)) return 'invalidPredecessor';
      const parent = byHash.get(prev);
      if (!parent) return 'unknownPredecessor';
      if (this.visited.has(parent.hash)) return 'invalidPredecessor';
      prev = parent.entry.prev;
    }
    return 'unknownPredecessor';
  }

  private pendingAfter(walk: Walk): CoinPendingIntent[] {
    const seen = new Set(walk.consumedKeys);
    return [...this.intents.values()]
      .filter(({ event }) => !walk.consumedIntents.has(event.eventId))
      .sort((a, b) => byTimeThenId(a.event, b.event))
      .filter(({ event, intent }) => {
        const key = intentKey(event.sender, intent);
        if (seen.has(key)) return false;
        seen.add(key);
        return true;
      })
      .map(({ event, intent }) => ({
        ...intent,
        eventId: event.eventId,
        sender: event.sender,
        timestamp: event.originServerTs,
      }));
  }
}

/** Whether the ledger has another coordinator after this entry. */
function startsEpoch(operation: CoinOperation): boolean {
  return operation.op === 'takeover' || operation.op === 'authority';
}

function consume(intentId: string, key?: string): Commit {
  return (next) => {
    next.consumedIntents.add(intentId);
    if (key !== undefined) next.consumedKeys.add(key);
  };
}

/** Takes `amount` from one account and gives it to another; null is outside the ledger (minted or burnt). */
function moved(
  walk: Walk,
  from: CoinAccount | null,
  to: CoinAccount | null,
  amount: number,
  also: Commit = () => {},
): Outcome {
  if (from !== null && (walk.balances.get(from) ?? 0) < amount) return invalid('insufficientBalance');
  if (to !== null && (walk.balances.get(to) ?? 0) + amount > MAX_SAFE_CANONICAL_INT) return invalid('overflow');
  return {
    kind: 'valid',
    commit: (next) => {
      if (from !== null) {
        const left = (next.balances.get(from) ?? 0) - amount;
        if (left === 0) next.balances.delete(from);
        else next.balances.set(from, left);
      }
      if (to !== null) next.balances.set(to, (next.balances.get(to) ?? 0) + amount);
      also(next);
    },
  };
}
