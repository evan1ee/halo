import { MatrixError, MatrixEvent } from 'matrix-js-sdk';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { HaloStorage } from '@/storage/haloDb';
import { ReadReceipts } from '../readReceipts';

const ME = '@alice:halo.test';
const ROOM = '!room:halo.test';

describe('ReadReceipts', () => {
  const events: MatrixEvent[] = [];
  const send = vi.fn<(event: MatrixEvent, type: string, unthreaded: boolean) => Promise<object>>();
  const onChange = vi.fn();
  let receipts: ReadReceipts;

  function add(id: string, ts: number): MatrixEvent {
    const event = new MatrixEvent({ event_id: id, room_id: ROOM, sender: '@bob:halo.test', type: 'm.room.message', origin_server_ts: ts, content: {} });
    events.push(event);
    return event;
  }

  function create(): ReadReceipts {
    const client = {
      getUserId: () => ME,
      getRoom: () => ({
        getLiveTimeline: () => ({ getEvents: () => events }),
        findEventById: (id: string) => events.find((event) => event.getId() === id),
      }),
      sendReadReceipt: send,
    };
    return new ReadReceipts(client as unknown as ConstructorParameters<typeof ReadReceipts>[0], onChange);
  }

  async function stored() {
    const intent = (await HaloStorage.getReadIntents(ME)).get(ROOM);
    return intent && { eventId: intent.eventId, confirmed: intent.confirmed };
  }

  const sentIds = () => send.mock.calls.map(([event]) => event.getId());

  beforeEach(async () => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
    await HaloStorage.clearAccountDerivedData(ME);
    events.length = 0;
    send.mockReset().mockResolvedValue({});
    onChange.mockClear();
    receipts = create();
  });

  afterEach(() => {
    receipts.dispose();
    vi.useRealTimers();
  });

  it('sends an unthreaded receipt and confirms it only after the next sync', async () => {
    add('$1', 1000);
    await receipts.readToEnd(ROOM);
    expect(send).toHaveBeenCalledExactlyOnceWith(events[0], 'm.read', true);
    expect(await stored()).toEqual({ eventId: '$1', confirmed: false });
    await receipts.synced();
    expect(await stored()).toEqual({ eventId: '$1', confirmed: true });
  });

  it('never calls a receipt that failed confirmed, and sends it again', async () => {
    add('$1', 1000);
    send.mockRejectedValueOnce(new TypeError('offline'));
    await receipts.readToEnd(ROOM);
    await receipts.synced();
    expect(await stored()).toEqual({ eventId: '$1', confirmed: false });

    await vi.advanceTimersByTimeAsync(1_000);
    expect(send).toHaveBeenCalledTimes(2);
    await receipts.synced();
    expect(await stored()).toEqual({ eventId: '$1', confirmed: true });
  });

  it('waits longer after each failure, and not at all when the connection is back', async () => {
    add('$1', 1000);
    send.mockRejectedValue(new TypeError('offline'));
    await receipts.readToEnd(ROOM);
    await vi.advanceTimersByTimeAsync(1_000);
    expect(send).toHaveBeenCalledTimes(2);
    await vi.advanceTimersByTimeAsync(1_000);
    expect(send).toHaveBeenCalledTimes(2);
    await receipts.flush();
    expect(send).toHaveBeenCalledTimes(3);
  });

  it('sends after a reload what an earlier page could not, even if the message is no longer loaded', async () => {
    add('$1', 1000);
    send.mockRejectedValueOnce(new TypeError('offline'));
    await receipts.readToEnd(ROOM);
    receipts.dispose();
    events.length = 0;

    receipts = create();
    await receipts.start();
    expect(sentIds()).toEqual(['$1', '$1']);
    expect(send.mock.lastCall?.[0].getRoomId()).toBe(ROOM);
  });

  it('sends the newer position when more is read while a receipt is on its way', async () => {
    add('$1', 1000);
    let answer = (_value: object) => {};
    send.mockReturnValueOnce(new Promise((resolve) => (answer = resolve)));
    const first = receipts.readToEnd(ROOM);
    await vi.waitFor(() => expect(send).toHaveBeenCalledTimes(1));
    add('$2', 2000);
    const second = receipts.readToEnd(ROOM);
    await vi.waitFor(async () => expect((await stored())?.eventId).toBe('$2'));
    answer({});
    await Promise.all([first, second]);
    expect(sentIds()).toEqual(['$1', '$2']);
    await receipts.synced();
    expect(await stored()).toEqual({ eventId: '$2', confirmed: true });
  });

  it('does not repeat a receipt the server refuses', async () => {
    add('$1', 1000);
    send.mockRejectedValue(new MatrixError({ errcode: 'M_FORBIDDEN' }, 403));
    await receipts.readToEnd(ROOM);
    await vi.advanceTimersByTimeAsync(600_000);
    expect(send).toHaveBeenCalledTimes(1);
    expect(await stored()).toEqual({ eventId: '$1', confirmed: false });
  });

  it("goes by the order of the messages when another server's clock is behind", async () => {
    add('$1', 5000);
    await receipts.readToEnd(ROOM);
    add('$2', 1000);
    await receipts.readToEnd(ROOM);
    expect(sentIds()).toEqual(['$1', '$2']);
    expect((await stored())?.eventId).toBe('$2');
  });

  it('never moves back to an older message, and passes over one that is still being sent', async () => {
    add('$new', 5000);
    await receipts.readToEnd(ROOM);
    events.length = 0;
    add('$old', 1000);
    await receipts.readToEnd(ROOM);
    expect(sentIds()).toEqual(['$new']);

    events.length = 0;
    add('$newer', 6000);
    add('~room:echo', 7000);
    await receipts.readToEnd(ROOM);
    expect(sentIds()).toEqual(['$new', '$newer']);
  });

  it('keeps a room confirmed while its receipt is sent again', async () => {
    add('$1', 1000);
    await receipts.readToEnd(ROOM);
    await receipts.synced();
    await receipts.readToEnd(ROOM);
    expect(send).toHaveBeenCalledTimes(2);
    expect((await stored())?.confirmed).toBe(true);
  });
});
