import { Direction, MatrixError, type MatrixClient, type MatrixEvent } from 'matrix-js-sdk';
import { EventShieldColour, EventShieldReason } from 'matrix-js-sdk/lib/crypto-api';
import {
  buildCoinSettlementContent,
  COIN_EVENT_TYPES,
  isCoinTimelineEventType,
} from '@/domain/coin/protocol';
import {
  preferredCoinEvent,
  reduceCoinLedger,
  roomCoinGenesis,
  type CoinLedgerState,
  type CoinPosition,
  type RawCoinEvent,
} from '@/domain/coin/reducer';
import { coinRelation } from '@/domain/coin/wire';
import { IdentityChanges } from './identityChanges';

/** What this device can say about a room's points ledger. */
export interface CoinRoomView {
  /** Null when no readable ledger is known. */
  ledger: CoinLedgerState | null;
  /** A ledger whose first event this device can't decrypt, or can't tell who sent: it may exist, and nothing else is known. */
  unreadable: { ledgerId: string; issuer: string } | null;
  read: 'reading' | 'done' | 'failed';
  /** Senders here whose identity changed: nothing of theirs counts until this person accepts it. */
  changedIdentities: string[];
  /** This device isn't verified, so nobody can tell who sends what it sends. */
  needsVerification: boolean;
}

export type CoinWriteProblem =
  | 'notReady'
  | 'headMoved'
  | 'entryInvalid'
  | 'roomHasLedger'
  | 'notVerified'
  | 'busy';

export class CoinWriteError extends Error {
  constructor(readonly problem: CoinWriteProblem) {
    super(problem);
    this.name = 'CoinWriteError';
  }
}

export type CoinSettlementOp = Parameters<typeof buildCoinSettlementContent>[0]['op'];

type CoinClient = Pick<
  MatrixClient,
  | 'decryptEventIfNeeded'
  | 'fetchRelations'
  | 'fetchRoomEvent'
  | 'getCrypto'
  | 'getDeviceId'
  | 'getEventMapper'
  | 'getRoom'
  | 'getUserId'
  | 'off'
  | 'on'
>;

/**
 * What the SDK can say about who encrypted a readable event. `notTheirs`: the key belongs to somebody else than the sender the server
 * names, so it is as good as cleartext.
 */
type Origin = 'proven' | 'unproven' | 'notTheirs';

interface RoomHistory {
  events: Map<string, RawCoinEvent>;
  /**
   * SDK events that weren't readable yet, or whose sender wasn't proven: looked at again on every view, because their keys may
   * arrive later and their device may be verified later.
   */
  waiting: Map<string, MatrixEvent>;
  unreadable: CoinRoomView['unreadable'];
  read: CoinRoomView['read'];
  /** The ledger the last read was for. */
  readFor: string | null;
  /** The next view starts a new read. */
  isStale: boolean;
  /** Entries whose sending device was looked up since the last read began; asking at every view would flood the server. */
  lookedUp: Set<string>;
  truncated: boolean;
  running: Promise<void> | null;
}

const PAGE_SIZE = 100;
const MAX_PAGES = 100;

/**
 * Collects each room's Coin events: from the loaded messages, and from the server, because a ledger starts long before the
 * messages that happen to be loaded. Keeps what an event was for as long as the page is open, because a deleted event no
 * longer says that it belonged to a ledger.
 */
export class CoinHistory {
  private readonly rooms = new Map<string, RoomHistory>();
  private readonly appending = new Set<string>();
  /** Events that were named as a ledger's start and turned out not to be one. */
  private readonly dismissed = new Set<string>();
  private readonly identities: IdentityChanges;
  private disposed = false;

  constructor(
    private readonly client: CoinClient,
    /** Called when a room's view may have changed without a Matrix event. */
    private readonly onChange: (roomId: string) => void,
  ) {
    this.identities = new IdentityChanges(client, () => {
      for (const roomId of this.rooms.keys()) this.onChange(roomId);
    });
  }

  dispose(): void {
    this.disposed = true;
    this.identities.dispose();
    this.rooms.clear();
  }

  /** Asks for a new read at the next view: the loaded messages may no longer follow on from what was read. */
  invalidate(roomId: string): void {
    const history = this.rooms.get(roomId);
    if (history) history.isStale = true;
  }

  /** The room's ledger as known now. Starts reading from the server when needed, without waiting for it. */
  async view(roomId: string): Promise<CoinRoomView> {
    const history = this.history(roomId);
    await this.captureLoaded(roomId, history);
    if (await this.needsRead(roomId, history)) void this.read(roomId);
    return this.reduce(history);
  }

  /** Reads again from the server, then gives the view. */
  async refresh(roomId: string): Promise<CoinRoomView> {
    const history = this.history(roomId);
    await this.captureLoaded(roomId, history);
    // A read that is under way may have passed the newest entry already.
    await history.running;
    await this.read(roomId);
    await this.captureLoaded(roomId, history);
    return this.reduce(history);
  }

  /**
   * Adds an entry after `shown`, the head the person was looking at. Reads the ledger again first: an entry on an old head would
   * split the ledger in two and freeze it.
   */
  async append(
    roomId: string,
    shown: CoinPosition,
    op: CoinSettlementOp,
    fields: Record<string, unknown>,
    send: (type: string, content: Record<string, unknown>) => Promise<string>,
  ): Promise<CoinLedgerState> {
    if (this.appending.has(roomId)) throw new CoinWriteError('busy');
    this.appending.add(roomId);
    try {
      await this.requireVerified();
      const { ledger } = await this.refresh(roomId);
      if (!ledger || !(ledger.status === 'complete' || this.canWritePast(ledger))) throw new CoinWriteError('notReady');
      if (ledger.head.hash !== shown.hash) {
        this.onChange(roomId);
        throw new CoinWriteError('headMoved');
      }
      const content = buildCoinSettlementContent({
        genesisEventId: ledger.genesisEventId,
        seq: ledger.head.seq + 1,
        prev: ledger.head.hash,
        epoch: ledger.epoch,
        op,
        fields,
      });
      const type = COIN_EVENT_TYPES.settlement;
      const after = await this.reduceWith(roomId, type, content, ledger.genesisEventId);
      // Forged entries further on may still hold the ledger; the coordinator writes past them one by one.
      const isAccepted = after && (after.status === 'complete' || after.isHeldByUnprovenOnly);
      if (!isAccepted || after.head.seq !== ledger.head.seq + 1) {
        throw new CoinWriteError('entryInvalid');
      }
      await send(type, content);
      this.invalidate(roomId);
      return after;
    } finally {
      this.appending.delete(roomId);
    }
  }

  /** Whether this device may add an entry although unproven ones claim the next place: its own is proven, so it takes the place. */
  canWritePast(ledger: CoinLedgerState): boolean {
    const { user, device } = ledger.coordinator;
    return ledger.isHeldByUnprovenOnly && user === this.client.getUserId() && device === this.client.getDeviceId();
  }

  /** Throws unless the others can tell that what this device sends comes from this account. */
  async requireVerified(): Promise<void> {
    if (!(await this.identities.isThisDeviceVerified())) throw new CoinWriteError('notVerified');
  }

  /** This person accepts the identity `user` has now, so what `user` sends counts again. */
  acceptIdentity(user: string): Promise<void> {
    return this.identities.accept(user);
  }

  /** Throws unless this device is sure that the room has no ledger yet, and may start one. */
  async requireNoLedger(roomId: string): Promise<void> {
    await this.requireVerified();
    const view = await this.refresh(roomId);
    if (view.ledger || view.unreadable) throw new CoinWriteError('roomHasLedger');
    if (view.read !== 'done') throw new CoinWriteError('notReady');
  }

  // Collecting

  private history(roomId: string): RoomHistory {
    let history = this.rooms.get(roomId);
    if (!history) {
      history = {
        events: new Map(),
        waiting: new Map(),
        unreadable: null,
        read: 'done',
        readFor: null,
        isStale: true,
        lookedUp: new Set(),
        truncated: false,
        running: null,
      };
      this.rooms.set(roomId, history);
    }
    return history;
  }

  private async captureLoaded(roomId: string, history: RoomHistory): Promise<void> {
    const loaded = this.client.getRoom(roomId)?.getLiveTimeline().getEvents() ?? [];
    await this.capture(roomId, history, [...history.waiting.values(), ...loaded]);
  }

  private async capture(roomId: string, history: RoomHistory, events: MatrixEvent[]): Promise<void> {
    const origins = await this.origins(history, events);
    const unidentified: Array<{ source: MatrixEvent; event: RawCoinEvent }> = [];
    for (const source of events) {
      // The SDK deletes an event only if it is loaded; a ledger's entries mostly aren't.
      const deleted = redactedId(source);
      if (deleted !== undefined) this.markRedacted(history, deleted);
      const origin = origins.get(source) ?? 'unproven';
      const held = history.events.get(source.getId() ?? '');
      const event = coinEvent(source, roomId, held, origin);
      if (!event) {
        // Unreadable until now, it looked like a missing entry. It never was one.
        if (held && origin === 'notTheirs') this.forget(history, held.eventId);
        continue;
      }
      const best = held ? preferredCoinEvent(held, event) : event;
      // The device was looked up while its sender wasn't proven; the answer can be another one now.
      if (held?.unproven && !best.unproven) history.lookedUp.delete(event.eventId);
      if (best.state === 'undecryptable' || best.unproven) history.waiting.set(event.eventId, source);
      else history.waiting.delete(event.eventId);
      history.events.set(event.eventId, best);
      // Only chain entries are bound to a device; a request counts from any of its sender's devices.
      const needsDevice =
        best.state === 'content' && best.senderDevice === undefined && best.type !== COIN_EVENT_TYPES.intent;
      if (needsDevice && !history.lookedUp.has(event.eventId)) unidentified.push({ source, event: best });
    }
    if (unidentified.length === 0) return;
    const devices = await this.devices(unidentified.map(({ event }) => event.sender));
    for (const { source, event } of unidentified) {
      history.lookedUp.add(event.eventId);
      const senderDevice = sendingDevice(source, devices.get(event.sender), !event.unproven);
      // Unless it was deleted while the devices were looked up.
      const isCurrent = history.events.get(event.eventId) === event;
      if (senderDevice !== undefined && isCurrent) history.events.set(event.eventId, { ...event, senderDevice });
    }
  }

  /** Asked again for every event that isn't proven yet. An event without an answer isn't proven. */
  private async origins(history: RoomHistory, events: MatrixEvent[]): Promise<Map<MatrixEvent, Origin>> {
    const open = events.filter((source) => {
      const held = history.events.get(source.getId() ?? '');
      const isSettled = held?.state === 'redacted' || (held?.state === 'content' && !held.unproven);
      return !isSettled && isCoinTimelineEventType(source.getType()) && isReadable(source);
    });
    return new Map(await Promise.all(open.map(async (source) => [source, await this.origin(source)] as const)));
  }

  /**
   * Who encrypted a readable event, as the SDK judges it now. A signed device of an identity this person hasn't verified is enough:
   * whether that identity changed is asked separately, at each view.
   */
  private async origin(source: MatrixEvent): Promise<Origin> {
    const info = await this.client
      .getCrypto()
      ?.getEncryptionInfoForEvent(source)
      .catch(() => null);
    if (info?.shieldReason === EventShieldReason.MISMATCHED_SENDER) return 'notTheirs';
    return info?.shieldColour === EventShieldColour.NONE ? 'proven' : 'unproven';
  }

  private forget(history: RoomHistory, id: string): void {
    history.events.delete(id);
    history.waiting.delete(id);
  }

  private async devices(senders: string[]) {
    try {
      const devices = await this.client.getCrypto()?.getUserDeviceInfo([...new Set(senders)], true);
      return devices ?? new Map<string, never>();
    } catch {
      return new Map<string, never>(); // unknown devices leave the ledger incomplete; asked again at the next read
    }
  }

  // Reading from the server

  private async needsRead(roomId: string, history: RoomHistory): Promise<boolean> {
    const genesis = roomCoinGenesis((await this.judged(history)).events);
    if (history.running) return false;
    if (history.isStale) return true;
    // A failed read waits for Retry, the next visit or a reconnection rather than asking again at every sync.
    if (history.read === 'failed') return false;
    if (genesis) return genesis.eventId !== history.readFor;
    return this.candidates(roomId, history).some((id) => !history.events.has(id) && !history.waiting.has(id));
  }

  private read(roomId: string): Promise<void> {
    const history = this.history(roomId);
    history.running ??= this.readNow(roomId, history).finally(() => {
      history.running = null;
      if (!this.disposed) this.onChange(roomId);
    });
    return history.running;
  }

  private async readNow(roomId: string, history: RoomHistory): Promise<void> {
    history.read = 'reading';
    history.isStale = false;
    history.lookedUp.clear();
    const before = new Set(history.events.keys());
    try {
      await this.readGeneses(roomId, history);
      const genesis = roomCoinGenesis((await this.judged(history)).events);
      history.readFor = genesis?.eventId ?? null;
      history.truncated = false;
      if (genesis) await this.readEntries(roomId, history, genesis.eventId, before);
      history.read = 'done';
    } catch {
      history.read = 'failed';
    }
  }

  /** The events that may start the room's ledger: those its markers name, and those that Coin events here refer to. */
  private candidates(roomId: string, history: RoomHistory): string[] {
    const ids = new Set(this.markers(roomId).map((marker) => marker.ledgerId));
    for (const event of history.events.values()) {
      if (event.type !== undefined && event.relatesTo !== undefined) ids.add(event.relatesTo);
    }
    return [...ids].filter((id) => !this.dismissed.has(id));
  }

  /** The markers with exactly the content Halo writes (iOS `CoinDiscoveryMarker`). They only say where to look. */
  private markers(roomId: string): Array<{ ledgerId: string; sender: string }> {
    const events = this.client.getRoom(roomId)?.currentState.getStateEvents(COIN_EVENT_TYPES.ledgerMarker) ?? [];
    return events.flatMap((event) => {
      const content = event.getContent();
      const ledgerId = event.getStateKey();
      const isValid =
        Object.keys(content).length === 3 &&
        content.protocol === 'one.mbm.halo.coin' &&
        content.v === 1 &&
        content.ledger === ledgerId;
      return isValid && ledgerId?.startsWith('$') ? [{ ledgerId, sender: event.getSender() ?? '' }] : [];
    });
  }

  private async readGeneses(roomId: string, history: RoomHistory): Promise<void> {
    const markers = this.markers(roomId);
    const mapper = this.client.getEventMapper();
    let unreadable: CoinRoomView['unreadable'] = null;
    for (const id of this.candidates(roomId, history)) {
      if (history.events.get(id)?.state === 'content') continue;
      const raw = await this.client.fetchRoomEvent(roomId, id).catch((error: unknown) => {
        // The server has no such event for us: whatever named it, there is nothing to show.
        if (error instanceof MatrixError && (error.httpStatus === 404 || error.httpStatus === 403)) return null;
        throw error;
      });
      if (!raw || raw.event_id !== id) {
        this.dismissed.add(id);
        continue;
      }
      const source = mapper({ ...raw, room_id: roomId });
      await this.decrypt(source);
      await this.capture(roomId, history, [source]);
      if (history.events.get(id)?.state === 'content') continue;
      const marker = markers.find((entry) => entry.ledgerId === id && entry.sender === source.getSender());
      if (marker && isUnreadableGenesis(source)) {
        history.waiting.set(id, source);
        unreadable ??= { ledgerId: id, issuer: marker.sender };
      } else {
        this.dismissed.add(id);
      }
    }
    history.unreadable = unreadable;
  }

  private async readEntries(roomId: string, history: RoomHistory, ledger: string, before: Set<string>): Promise<void> {
    const mapper = this.client.getEventMapper();
    const listed = new Set<string>();
    let from: string | undefined;
    for (let page = 0; page < MAX_PAGES; page += 1) {
      const response = await this.client.fetchRelations(roomId, ledger, 'm.reference', null, {
        dir: Direction.Forward,
        limit: PAGE_SIZE,
        ...(from === undefined ? {} : { from }),
      });
      const sources = response.chunk.map((raw) => mapper({ ...raw, room_id: roomId }));
      await Promise.all(sources.map((source) => this.decrypt(source)));
      await this.capture(roomId, history, sources);
      for (const source of sources) listed.add(source.getId() ?? '');
      from = response.next_batch;
      if (from === undefined) break;
    }
    history.truncated = from !== undefined;
    if (history.truncated) return;
    // A deleted event loses its relation, so the server stops listing it. That is how a deletion made while the
    // room wasn't loaded shows.
    for (const id of before) {
      if (history.events.get(id)?.relatesTo === ledger && !listed.has(id)) this.markRedacted(history, id);
    }
  }

  private markRedacted(history: RoomHistory, id: string): void {
    const event = history.events.get(id);
    if (!event || event.state === 'redacted') return;
    history.events.set(id, asRedacted(event));
    history.waiting.delete(id);
  }

  private async decrypt(source: MatrixEvent): Promise<void> {
    // The mapper may have started already; a failure is recorded on the event and read there.
    await (source.getDecryptionPromise() ?? this.client.decryptEventIfNeeded(source));
  }

  // Judging

  /** The room's events, with everything of a sender whose identity isn't accepted marked as unproven. */
  private async judged(history: RoomHistory): Promise<{ events: RawCoinEvent[]; senders: string[] }> {
    const events = [...history.events.values()];
    const senders = [...new Set(events.map((event) => event.sender))];
    const unaccepted = await this.identities.unaccepted(senders);
    return {
      events: events.map((event) =>
        event.state === 'content' && !event.unproven && unaccepted.has(event.sender) ? { ...event, unproven: true } : event,
      ),
      senders,
    };
  }

  private async reduce(history: RoomHistory): Promise<CoinRoomView> {
    // Taken together, before waiting: a read that ends meanwhile says nothing about these events.
    const { read, truncated } = history;
    const declared = history.unreadable;
    const { events, senders } = await this.judged(history);
    const needsVerification = !(await this.identities.isThisDeviceVerified());
    const genesis = roomCoinGenesis(events);
    const ledger = genesis && (await reduceCoinLedger(genesis, events));
    if (ledger) {
      const { status } = ledger;
      // Gaps are expected until everything was asked for, and a ledger that couldn't be read to its end isn't complete.
      if (read === 'reading' && (status === 'complete' || status === 'incomplete')) ledger.status = 'rebuilding';
      else if ((read === 'failed' || truncated) && status === 'complete') ledger.status = 'incomplete';
      if (read !== 'done' || truncated) ledger.isHeldByUnprovenOnly = false;
    }
    const unproven = events.find(isUnprovenGenesis);
    const unreadable = declared ?? (unproven ? { ledgerId: unproven.eventId, issuer: unproven.sender } : null);
    return {
      ledger,
      unreadable: ledger ? null : unreadable,
      read,
      changedIdentities: this.identities.waiting(senders),
      needsVerification,
    };
  }

  /** The ledger as it would be with one more entry from this device. */
  private async reduceWith(
    roomId: string,
    type: string,
    content: Record<string, unknown>,
    ledger: string,
  ): Promise<CoinLedgerState | null> {
    const { events } = await this.judged(this.history(roomId));
    const genesis = events.find((event) => event.eventId === ledger);
    if (!genesis) return null;
    const next: RawCoinEvent = {
      eventId: '$unsent',
      roomId,
      type,
      sender: this.client.getUserId() ?? '',
      senderDevice: this.client.getDeviceId() ?? undefined,
      originServerTs: Date.now(),
      relatesTo: ledger,
      state: 'content',
      content,
    };
    return reduceCoinLedger(genesis, [...events, next]);
  }
}

/**
 * The Coin event `source` is, or undefined when it isn't one. Only encrypted events count: anything in cleartext could have been
 * written by the server, and so could one whose key isn't its sender's. `held` is what the event was when it was last looked at.
 */
function coinEvent(
  source: MatrixEvent,
  roomId: string,
  held: RawCoinEvent | undefined,
  origin: Origin,
): RawCoinEvent | undefined {
  const eventId = source.getId();
  // A message still being sent has a status and no real ID. It isn't on the ledger until the server has it.
  if (!eventId || source.status !== null || source.isState() || !source.isEncrypted()) return undefined;
  if (source.isRedacted()) {
    // Without what it was before, a deleted event can't be told from any other deleted message.
    if (!held || held.state === 'redacted') return held;
    return asRedacted(held);
  }
  if (held?.state === 'content' && (!held.unproven || origin === 'unproven')) return held;
  const base = { eventId, roomId, sender: source.getSender() ?? '', originServerTs: source.getTs() };
  const wireRelation: unknown = source.getWireContent()['m.relates_to'];
  const clear = source.isDecryptionFailure() ? null : source.getClearContent();
  if (!clear) {
    const { relType, eventId: relatesTo } = coinRelation({ 'm.relates_to': wireRelation });
    return relType === 'm.reference' && relatesTo !== undefined
      ? { ...base, relatesTo, state: 'undecryptable', content: {} }
      : undefined;
  }
  const type = source.getType();
  if (!isCoinTimelineEventType(type) || origin === 'notTheirs') return undefined;
  // The relation travels outside the ciphertext, so that the server can list an event's relations.
  const content: Record<string, unknown> =
    clear['m.relates_to'] === undefined && wireRelation !== undefined
      ? { ...clear, 'm.relates_to': wireRelation }
      : clear;
  const unproven = origin === 'unproven' ? { unproven: true } : {};
  return { ...base, type, relatesTo: coinRelation(content).eventId, state: 'content', content, ...unproven };
}

function isReadable(source: MatrixEvent): boolean {
  return source.isEncrypted() && !source.isRedacted() && !source.isDecryptionFailure() && source.getClearContent() !== null;
}

/** A ledger may start here; whether it does can't be told until its sender is proven. */
function isUnprovenGenesis(event: RawCoinEvent): boolean {
  return event.unproven === true && event.type === COIN_EVENT_TYPES.config && event.relatesTo === undefined;
}

/** Keeps who sent it, its type and its ledger: what the server no longer tells. */
function asRedacted(event: RawCoinEvent): RawCoinEvent {
  return { ...event, state: 'redacted', content: {} };
}

/** The event that `source` deletes, if it is a deletion the server has accepted. */
function redactedId(source: MatrixEvent): string | undefined {
  if (source.getType() !== 'm.room.redaction' || source.status !== null) return undefined;
  // Newer room versions moved the ID into the content.
  const target: unknown = source.event.redacts ?? source.getContent().redacts;
  return typeof target === 'string' ? target : undefined;
}

/** Whether the event has the shape of a genesis this device can't decrypt: encrypted, not deleted, related to nothing. */
function isUnreadableGenesis(source: MatrixEvent): boolean {
  return (
    source.isEncrypted() &&
    !source.isState() &&
    !source.isRedacted() &&
    (source.isDecryptionFailure() || !source.getClearContent()) &&
    source.getWireContent()['m.relates_to'] === undefined
  );
}

/**
 * The device that sent the event, found by the key that encrypted it. The `device_id` beside the ciphertext is only the
 * server's word, so it counts only for a proven event whose device is gone from the sender's list and can't be looked up any more.
 */
function sendingDevice(
  source: MatrixEvent,
  devices: ReadonlyMap<string, { deviceId: string; getIdentityKey(): string | undefined }> | undefined,
  isProven: boolean,
): string | undefined {
  const key = source.getSenderKey();
  if (!devices || !key) return undefined;
  for (const device of devices.values()) {
    if (device.getIdentityKey() === key) return device.deviceId;
  }
  if (!isProven) return undefined;
  const claimed: unknown = source.getWireContent().device_id;
  return typeof claimed === 'string' && !devices.has(claimed) ? claimed : undefined;
}
