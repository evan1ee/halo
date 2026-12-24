import { MatrixEvent, type MatrixClient } from 'matrix-js-sdk';
import { TypedEventEmitter } from 'matrix-js-sdk/lib/models/typed-event-emitter';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import type { CoinHistory, CoinRoomView } from '@/matrix/coinHistory';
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

  it('leaves no listener on a client it was unbound from', () => {
    const client = Object.assign(new TypedEventEmitter(), { getUserId: () => null, getRooms: () => [], getAccountData: () => undefined });
    const unbind = useMatrixStore.getState().bindClient(client as unknown as MatrixClient);
    expect(client.eventNames().length).toBeGreaterThan(5);
    unbind();
    expect(client.eventNames()).toEqual([]);
  });
});
