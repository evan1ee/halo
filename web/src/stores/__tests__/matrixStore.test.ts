import { MatrixEvent, type MatrixClient } from 'matrix-js-sdk';
import { TypedEventEmitter } from 'matrix-js-sdk/lib/models/typed-event-emitter';
import { EventShieldColour } from 'matrix-js-sdk/lib/crypto-api';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import type { CoinHistory, CoinRoomView } from '@/matrix/coinHistory';
import type { IdentityChanges } from '@/matrix/identityChanges';
import { HaloStorage } from '@/storage/haloDb';
import { useMatrixStore } from '../matrixStore';

function room(roomId: string, body: string) {
  const event = new MatrixEvent({
    event_id: `$${body}`, room_id: roomId, sender: '@bob:halo.test', type: 'm.room.message', origin_server_ts: 1, content: { msgtype: 'm.text', body },
  });
  return {
    roomId,
    getLiveTimeline: () => ({ getEvents: () => [event], getPaginationToken: () => null }),
    currentState: { getStateEvents: () => [] },
    getMember: () => null,
    findEventById: () => event,
  };
}

const shown = () => useMatrixStore.getState().timeline.map((item) => item.body);

describe('matrixStore', () => {
  /** Finishes the reading of a room, in the order the test chooses. */
  const waiting: Array<{ roomId: string; finish: () => void }> = [];

  beforeEach(() => {
    waiting.length = 0;
    const rooms = new Map([room('!a', 'from A'), room('!b', 'from B')].map((entry) => [entry.roomId, entry]));
    const client = { getRoom: (id: string) => rooms.get(id), getUserId: () => '@alice:halo.test', isRoomEncrypted: () => false, getRooms: () => [], getAccountData: () => undefined };
    vi.spyOn(haloMatrix, 'getClient').mockReturnValue(client as unknown as MatrixClient);
    const view = (roomId: string) =>
      new Promise<CoinRoomView>((resolve) => {
        waiting.push({ roomId, finish: () => resolve({ ledger: null, unreadable: { ledgerId: roomId, issuer: '' }, read: 'done', changedIdentities: [], needsVerification: false }) });
      });
    useMatrixStore.setState({
      activeRoomId: '!a',
      timeline: [],
      activeCoin: null,
      coinHistory: { view, invalidate: () => {} } as unknown as CoinHistory,
      readReceipts: null,
    });
  });

  afterEach(() => {
    vi.restoreAllMocks();
    useMatrixStore.setState({ activeRoomId: null, timeline: [], coinHistory: null });
  });

  it("never shows one room's messages in another that was opened meanwhile", async () => {
    const first = useMatrixStore.getState().refreshActiveTimeline();
    const second = useMatrixStore.getState().selectRoom('!b');
    expect(waiting.map((entry) => entry.roomId)).toEqual(['!a', '!b']);
    waiting[1]!.finish();
    await second;
    expect(shown()).toEqual(['from B']);
    waiting[0]!.finish();
    await first;
    expect(shown()).toEqual(['from B']);
    expect(useMatrixStore.getState().activeCoin?.unreadable?.ledgerId).toBe('!b');
  });

  it('keeps the newer of two overlapping refreshes of one room', async () => {
    const older = useMatrixStore.getState().refreshActiveTimeline();
    const newer = useMatrixStore.getState().refreshActiveTimeline();
    waiting[1]!.finish();
    await newer;
    const latest = useMatrixStore.getState().timeline;
    waiting[0]!.finish();
    await older;
    expect(useMatrixStore.getState().timeline).toBe(latest);
  });

  describe('a card whose sender can no longer be told', () => {
    const content = {
      msgtype: 'm.text',
      body: 'Alice gave Bob a card',
      'one.mbm.halo.interactive': {
        kind: 'give.card',
        v: 1,
        data: { card_id: '0b1c2d3e-card', template: 'coffee', category: 'service', title: 'One coffee', art: { template: 'coffee' }, recipient: '@alice:halo.test' },
      },
    };

    it('shows as text and leaves the collection', async () => {
      const source = new MatrixEvent({ event_id: '$card', room_id: '!c', sender: '@bob:halo.test', type: 'm.room.encrypted', origin_server_ts: 1, content: {} });
      Object.assign(source, { clearEvent: { type: 'm.room.message', content } });
      const entry = { ...room('!c', ''), getLiveTimeline: () => ({ getEvents: () => [source], getPaginationToken: () => null }) };
      const crypto = { getEncryptionInfoForEvent: async () => ({ shieldColour: EventShieldColour.NONE, shieldReason: null }) };
      const client = { getRoom: () => entry, getUserId: () => '@alice:halo.test', isRoomEncrypted: () => true, getCrypto: () => crypto };
      vi.spyOn(haloMatrix, 'getClient').mockReturnValue(client as unknown as MatrixClient);
      const changed = new Set<string>();
      const identities = { unaccepted: async () => changed, waiting: () => [...changed], isThisDeviceVerified: async () => true };
      useMatrixStore.setState({ activeRoomId: '!c', coinHistory: null, identities: identities as unknown as IdentityChanges });
      const state = () => useMatrixStore.getState();

      await state().refreshActiveTimeline();
      expect(state().timeline[0]).toMatchObject({ isUnproven: false, interactive: { kind: 'card' } });
      await vi.waitFor(async () => expect(await HaloStorage.listCards('@alice:halo.test')).toMatchObject([{ eventId: '$card', origin: 'proven' }]));

      changed.add('@bob:halo.test');
      await state().refreshActiveTimeline();
      expect(state().timeline[0]).toMatchObject({ isUnproven: true, body: 'Alice gave Bob a card', interactive: undefined });
      expect(state().activeTrust).toEqual({ needsVerification: false, changedIdentities: ['@bob:halo.test'] });
      await vi.waitFor(async () => expect(await HaloStorage.listCards('@alice:halo.test')).toEqual([]));
      useMatrixStore.setState({ identities: null });
    });
  });

  it('leaves no listener on a client it was unbound from', () => {
    const client = Object.assign(new TypedEventEmitter(), { getUserId: () => null, getRooms: () => [], getAccountData: () => undefined });
    const unbind = useMatrixStore.getState().bindClient(client as unknown as MatrixClient);
    expect(client.eventNames().length).toBeGreaterThan(5);
    unbind();
    expect(client.eventNames()).toEqual([]);
  });
});
