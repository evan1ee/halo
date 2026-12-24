import { MatrixError, MatrixEvent, type IEvent } from 'matrix-js-sdk';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import {
  buildCoinGenesisContent,
  buildCoinIntentContent,
  buildCoinLedgerMarkerContent,
  buildCoinSettlementContent,
  COIN_EVENT_TYPES,
  computeCoinEntryHash,
} from '@/domain/coin/protocol';
import { CoinHistory, type CoinRoomView } from '../coinHistory';

const ROOM = '!coin:halo.test';
const ALICE = '@alice:halo.test';
const BOB = '@bob:halo.test';
const EVE = '@eve:halo.test';
const PHONE = 'ALICEPHONE';
const GENESIS = '$genesis';

type Json = Record<string, unknown>;

/** A homeserver with one encrypted room, and this device's keys: enough of the SDK's client for `CoinHistory`. */
class FakeRoom {
  /** What the server stores: ciphertext, and the relation beside it. */
  readonly stored: IEvent[] = [];
  private readonly plaintext = new Map<string, { type: string; content: Json; key: string }>();
  /** Events whose keys this device doesn't have. */
  readonly locked = new Set<string>();
  readonly loaded: MatrixEvent[] = [];
  readonly markers: MatrixEvent[] = [];
  readonly devices = new Map([
    [ALICE, new Map([device(PHONE), device('ALICELAPTOP')])],
    [BOB, new Map([device('BOBPHONE')])],
    [EVE, new Map([device('EVEPHONE')])],
  ]);
  offline = false;
  pageSize = 2;
  head = '';
  seq = 0;
  private time = 1_000;

  store(id: string, sender: string, type: string, content: Json, fromDevice: string, claimed = fromDevice): IEvent {
    this.time += 10;
    const relation = content['m.relates_to'];
    const event: IEvent = {
      event_id: id,
      room_id: ROOM,
      sender,
      type: 'm.room.encrypted',
      origin_server_ts: this.time,
      content: { ciphertext: id, device_id: claimed, ...(relation ? { 'm.relates_to': relation } : {}) },
      unsigned: {},
    };
    this.stored.push(event);
    this.plaintext.set(id, { type, content, key: `curve-${fromDevice}` });
    return event;
  }

  async genesis(): Promise<void> {
    const content = buildCoinGenesisContent({
      currency: { code: 'STAR', name: 'Stars', decimals: 0 },
      coordinator: { user: ALICE, device: PHONE },
    });
    this.store(GENESIS, ALICE, COIN_EVENT_TYPES.config, content, PHONE);
    this.head = await computeCoinEntryHash({ roomId: ROOM, sender: ALICE, eventType: COIN_EVENT_TYPES.config, content });
  }

  mark(sender = ALICE): void {
    const content = buildCoinLedgerMarkerContent(GENESIS);
    this.markers.push(
      new MatrixEvent({ type: COIN_EVENT_TYPES.ledgerMarker, state_key: GENESIS, sender, room_id: ROOM, event_id: '$marker', content }),
    );
  }

  async mint(id: string, amount: number, fromDevice = PHONE, claimed = fromDevice): Promise<void> {
    this.seq += 1;
    const content = buildCoinSettlementContent({
      genesisEventId: GENESIS,
      seq: this.seq,
      prev: this.head,
      epoch: 0,
      op: 'mint',
      fields: { to: BOB, amount },
    });
    this.store(id, ALICE, COIN_EVENT_TYPES.settlement, content, fromDevice, claimed);
    this.head = await computeCoinEntryHash({
      roomId: ROOM,
      sender: ALICE,
      eventType: COIN_EVENT_TYPES.settlement,
      content,
      ledgerGenesisId: GENESIS,
    });
  }

  /** What the server does to a deleted event: the content goes, and the relation with it. */
  redact(id: string): void {
    const event = this.stored.find((stored) => stored.event_id === id)!;
    event.content = {};
    event.unsigned = { redacted_because: { type: 'm.room.redaction', sender: ALICE } as IEvent };
  }

  sync(...ids: string[]): Promise<void[]> {
    const events = ids.map((id) => new MatrixEvent(structuredClone(this.stored.find((stored) => stored.event_id === id)!)));
    this.loaded.push(...events);
    return Promise.all(events.map((event) => this.decrypt(event)));
  }

  async decrypt(event: MatrixEvent): Promise<void> {
    if (!event.isEncrypted() || event.isRedacted()) return;
    if (event.getClearContent() && !event.isDecryptionFailure()) return;
    await event.attemptDecryption({
      decryptEvent: async (source: MatrixEvent) => {
        const plain = this.plaintext.get(source.getId()!);
        if (!plain || this.locked.has(source.getId()!)) throw new Error('no key');
        // The relation only travels beside the ciphertext.
        const { 'm.relates_to': _relation, ...content } = plain.content;
        return { clearEvent: { type: plain.type, content }, senderCurve25519Key: plain.key };
      },
    } as unknown as Parameters<MatrixEvent['attemptDecryption']>[0]);
  }

  readonly fetchRelations = vi.fn(async (_room: string, target: string, _rel: string, _type: null, options: { from?: string }) => {
    if (this.offline) throw new TypeError('offline');
    const related = this.stored.filter((event) => (event.content['m.relates_to'] as Json | undefined)?.event_id === target);
    const start = Number(options.from ?? 0);
    const end = start + this.pageSize;
    return {
      chunk: structuredClone(related.slice(start, end)),
      ...(end < related.length ? { next_batch: String(end) } : {}),
    };
  });

  readonly fetchRoomEvent = vi.fn(async (_room: string, id: string) => {
    if (this.offline) throw new TypeError('offline');
    const event = this.stored.find((stored) => stored.event_id === id);
    if (!event) throw new MatrixError({ errcode: 'M_NOT_FOUND' }, 404);
    return structuredClone(event);
  });

  readonly getUserDeviceInfo = vi.fn(async (users: string[]) => new Map(users.map((user) => [user, this.devices.get(user)!])));

  client(): ConstructorParameters<typeof CoinHistory>[0] {
    return {
      fetchRelations: this.fetchRelations,
      fetchRoomEvent: this.fetchRoomEvent,
      decryptEventIfNeeded: (event: MatrixEvent) => this.decrypt(event),
      getEventMapper: () => (raw: Partial<IEvent>) => new MatrixEvent(raw),
      getCrypto: () => ({ getUserDeviceInfo: this.getUserDeviceInfo }),
      getUserId: () => ALICE,
      getDeviceId: () => PHONE,
      getRoom: () => ({
        getLiveTimeline: () => ({ getEvents: () => this.loaded }),
        currentState: { getStateEvents: () => this.markers },
      }),
    } as unknown as ConstructorParameters<typeof CoinHistory>[0];
  }
}

function device(id: string) {
  return [id, { deviceId: id, getIdentityKey: () => `curve-${id}` }] as const;
}

describe('CoinHistory', () => {
  let room: FakeRoom;
  let history: CoinHistory;

  beforeEach(async () => {
    room = new FakeRoom();
    history = new CoinHistory(room.client(), () => {});
    await room.genesis();
  });

  function bob(view: CoinRoomView): number | undefined {
    return view.ledger?.balances.get(BOB);
  }

  it('reads a ledger that started long before the loaded messages', async () => {
    room.mark();
    for (const [index, amount] of [10, 20, 30, 40, 50].entries()) await room.mint(`$m${index}`, amount);

    const first = await history.view(ROOM);
    expect(first).toMatchObject({ ledger: null, read: 'reading' });

    const view = await history.refresh(ROOM);
    expect(view.ledger?.status).toBe('complete');
    expect(bob(view)).toBe(150);
    expect(view.ledger?.head.seq).toBe(5);
  });

  it('finds the ledger from a loaded entry when the room has no marker', async () => {
    await room.mint('$m1', 10);
    await room.mint('$m2', 20);
    await room.sync('$m2');
    expect(bob(await history.refresh(ROOM))).toBe(30);
  });

  it('shows a ledger as being read until the server has answered', async () => {
    await room.mint('$m1', 10);
    await room.sync(GENESIS, '$m1');
    const view = await history.view(ROOM);
    expect(view.read).toBe('reading');
    expect(view.ledger?.status).toBe('rebuilding');
  });

  it('never calls a ledger complete when an entry has no key, and corrects itself when the key arrives', async () => {
    await room.mint('$m1', 10);
    await room.mint('$m2', 20);
    room.locked.add('$m2');
    await room.sync(GENESIS, '$m1', '$m2');
    const view = await history.refresh(ROOM);
    expect(view.ledger?.status).toBe('incomplete');
    expect(view.ledger?.issues).toEqual([{ eventId: '$m2', reason: 'undecryptable' }]);

    room.locked.clear();
    await room.decrypt(room.loaded[2]!);
    const later = await history.view(ROOM);
    expect(later.ledger?.status).toBe('complete');
    expect(bob(later)).toBe(30);
  });

  it('reports a deleted entry, both while the room is open and on the next visit', async () => {
    await room.mint('$m1', 10);
    await room.mint('$m2', 20);
    await room.sync(GENESIS, '$m1', '$m2');
    expect((await history.refresh(ROOM)).ledger?.status).toBe('complete');

    room.redact('$m2');
    // The room wasn't loaded when it happened: the server just stops listing the entry.
    room.loaded.length = 0;
    const view = await history.refresh(ROOM);
    expect(view.ledger?.status).toBe('degraded');
    expect(bob(view)).toBe(10);
  });

  it('recognises a loaded entry that is deleted while the room is open', async () => {
    await room.mint('$m1', 10);
    await room.sync(GENESIS, '$m1');
    await history.refresh(ROOM);
    room.redact('$m1');
    room.loaded.pop();
    await room.sync('$m1');
    expect((await history.view(ROOM)).ledger?.status).toBe('degraded');
  });

  it('applies a deletion that arrives for an entry outside the loaded messages', async () => {
    room.mark();
    await room.mint('$m1', 10);
    await history.refresh(ROOM);
    room.loaded.push(
      new MatrixEvent({ type: 'm.room.redaction', event_id: '$r', room_id: ROOM, sender: ALICE, content: {}, redacts: '$m1' }),
    );
    expect((await history.view(ROOM)).ledger?.status).toBe('degraded');
  });

  it("ignores cleartext events, which anyone with the server could write in the coordinator's name", async () => {
    await room.mint('$m1', 10);
    await room.mint('$forged', 1_000);
    const forged = room.stored.pop()!;
    const content = buildCoinSettlementContent({
      genesisEventId: GENESIS, seq: 2, prev: 'a'.repeat(64), epoch: 0, op: 'mint', fields: { to: EVE, amount: 1_000 },
    });
    room.stored.push({ ...forged, type: COIN_EVENT_TYPES.settlement, content: { ...content, device_id: PHONE } });
    await room.sync(GENESIS, '$m1', '$forged');
    const view = await history.refresh(ROOM);
    expect(view.ledger?.status).toBe('complete');
    expect(view.ledger?.head.eventId).toBe('$m1');
    expect(view.ledger?.issues).toEqual([]);
  });

  it('goes by the key that encrypted an entry, not by the device ID written beside it', async () => {
    await room.mint('$m1', 10);
    await room.mint('$m2', 20, 'ALICELAPTOP', PHONE);
    await room.sync(GENESIS, '$m1', '$m2');
    const view = await history.refresh(ROOM);
    expect(bob(view)).toBe(10);
    expect(view.ledger?.issues).toEqual([{ eventId: '$m2', reason: 'unauthorized' }]);
  });

  it('is incomplete while the sending devices are unknown, and still reads entries of a device that was signed out', async () => {
    await room.mint('$m1', 10);
    await room.sync(GENESIS, '$m1');
    const lookUp = room.getUserDeviceInfo.getMockImplementation()!;
    room.getUserDeviceInfo.mockRejectedValue(new TypeError('offline'));
    expect((await history.refresh(ROOM)).ledger?.status).toBe('incomplete');

    room.getUserDeviceInfo.mockImplementation(lookUp);
    room.devices.get(ALICE)!.delete(PHONE);
    expect((await history.refresh(ROOM)).ledger?.status).toBe('complete');
  });

  it('says that a declared ledger exists when its first event has no key, if the marker is its sender\'s', async () => {
    room.locked.add(GENESIS);
    room.mark();
    expect(await history.refresh(ROOM)).toEqual({
      ledger: null,
      unreadable: { ledgerId: GENESIS, issuer: ALICE },
      read: 'done',
    });
    await expect(history.requireNoLedger(ROOM)).rejects.toMatchObject({ problem: 'roomHasLedger' });

    const other = new FakeRoom();
    await other.genesis();
    other.locked.add(GENESIS);
    other.mark(EVE);
    expect((await new CoinHistory(other.client(), () => {}).refresh(ROOM)).unreadable).toBeNull();
  });

  it("isn't complete when the server can't be asked, and doesn't ask again until told to", async () => {
    await room.mint('$m1', 10);
    await room.sync(GENESIS, '$m1');
    room.offline = true;
    const failed = await history.refresh(ROOM);
    expect(failed.read).toBe('failed');
    expect(failed.ledger?.status).toBe('incomplete');
    await expect(history.requireNoLedger(ROOM)).rejects.toMatchObject({ problem: 'roomHasLedger' });
    const calls = room.fetchRelations.mock.calls.length;
    await history.view(ROOM);
    expect(room.fetchRelations).toHaveBeenCalledTimes(calls);

    room.offline = false;
    history.invalidate(ROOM);
    await history.view(ROOM);
    await vi.waitFor(async () => expect((await history.view(ROOM)).ledger?.status).toBe('complete'));
  });

  it('asks the server for nothing in a room without a ledger', async () => {
    const empty = new FakeRoom();
    const other = new CoinHistory(empty.client(), () => {});
    expect(await other.refresh(ROOM)).toEqual({ ledger: null, unreadable: null, read: 'done' });
    await other.requireNoLedger(ROOM);
    expect(empty.fetchRoomEvent).not.toHaveBeenCalled();
    expect(empty.fetchRelations).not.toHaveBeenCalled();
  });

  describe('append', () => {
    const send = vi.fn(async () => '$sent');

    beforeEach(async () => {
      send.mockClear();
      await room.mint('$m1', 10);
      await room.sync(GENESIS, '$m1');
    });

    it('adds the next entry on the head the server has', async () => {
      const shown = (await history.refresh(ROOM)).ledger!.head;
      const after = await history.append(ROOM, shown, 'mint', { to: BOB, amount: 5 }, send);
      expect(after.head.seq).toBe(2);
      expect(after.balances.get(BOB)).toBe(15);
      expect(send).toHaveBeenCalledWith(COIN_EVENT_TYPES.settlement, expect.objectContaining({ seq: 2, prev: shown.hash }));
    });

    it('sends nothing when another entry arrived in the meantime: a second one there would freeze the ledger', async () => {
      const shown = (await history.refresh(ROOM)).ledger!.head;
      await room.mint('$m2', 20);
      await expect(history.append(ROOM, shown, 'mint', { to: BOB, amount: 5 }, send)).rejects.toMatchObject({ problem: 'headMoved' });
      expect(send).not.toHaveBeenCalled();
    });

    it('sends nothing on a ledger that is not complete', async () => {
      const shown = (await history.refresh(ROOM)).ledger!.head;
      await room.mint('$m2', 20);
      room.locked.add('$m2');
      await expect(history.append(ROOM, shown, 'mint', { to: BOB, amount: 5 }, send)).rejects.toMatchObject({ problem: 'notReady' });
      expect(send).not.toHaveBeenCalled();
    });

    it("sends nothing the ledger's rules refuse", async () => {
      const intent = buildCoinIntentContent({ genesisEventId: GENESIS, opId: 'op', action: 'transfer', to: EVE, amount: 11 });
      room.store('$intent', BOB, COIN_EVENT_TYPES.intent, intent, 'BOBPHONE');
      const shown = (await history.refresh(ROOM)).ledger!.head;
      const fields = { intent: '$intent', from: BOB, to: EVE, amount: 11 };
      await expect(history.append(ROOM, shown, 'transfer', fields, send)).rejects.toMatchObject({ problem: 'entryInvalid' });
      expect(send).not.toHaveBeenCalled();
    });

    it('adds one entry at a time', async () => {
      const shown = (await history.refresh(ROOM)).ledger!.head;
      const results = await Promise.allSettled([
        history.append(ROOM, shown, 'mint', { to: BOB, amount: 5 }, send),
        history.append(ROOM, shown, 'mint', { to: BOB, amount: 5 }, send),
      ]);
      expect(results.map((result) => result.status)).toEqual(['fulfilled', 'rejected']);
      expect(send).toHaveBeenCalledTimes(1);
    });
  });
});
