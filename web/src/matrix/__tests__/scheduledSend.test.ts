import type { MatrixClient } from 'matrix-js-sdk';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { scheduleTextMessage } from '../scheduledSend';

describe('scheduleTextMessage (MSC4140 E2EE safety)', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('sends via matrix-js-sdk _unstable_sendDelayedEvent instead of raw fetch', async () => {
    const fetchSpy = vi.spyOn(globalThis, 'fetch');
    const sendDelayed = vi.fn().mockResolvedValue({ delay_id: 'delay-123' });
    const client = {
      isRoomEncrypted: vi.fn().mockReturnValue(true),
      getCrypto: vi.fn().mockReturnValue({}),
      _unstable_sendDelayedEvent: sendDelayed,
    } as unknown as MatrixClient;

    const delayId = await scheduleTextMessage(client, '!r:h', 'secret later', 60_000.4, {
      replyToEventId: '$reply',
    });

    expect(delayId).toBe('delay-123');
    expect(fetchSpy).not.toHaveBeenCalled();
    expect(sendDelayed).toHaveBeenCalledWith(
      '!r:h',
      60_000,
      null,
      'm.room.message',
      expect.objectContaining({
        msgtype: 'm.text',
        body: 'secret later',
        'm.relates_to': { 'm.in_reply_to': { event_id: '$reply' } },
      }),
    );
  });

  it('fails closed when room is encrypted and crypto is unavailable', async () => {
    const sendDelayed = vi.fn();
    const fetchSpy = vi.spyOn(globalThis, 'fetch');
    const client = {
      isRoomEncrypted: vi.fn().mockReturnValue(true),
      getCrypto: vi.fn().mockReturnValue(undefined),
      _unstable_sendDelayedEvent: sendDelayed,
    } as unknown as MatrixClient;

    await expect(scheduleTextMessage(client, '!r:h', 'secret', 60_000)).rejects.toThrow(/Encryption is not ready/);
    expect(sendDelayed).not.toHaveBeenCalled();
    expect(fetchSpy).not.toHaveBeenCalled();
  });
});
