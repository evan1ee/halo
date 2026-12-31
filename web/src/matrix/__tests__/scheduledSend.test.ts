import type { MatrixClient } from 'matrix-js-sdk';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { listScheduledEvents, scheduleTextMessage, updateDelayedEvent } from '../scheduledSend';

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

const client = {
  getHomeserverUrl: () => 'https://h.example/',
  getAccessToken: () => 'token',
} as unknown as MatrixClient;

const respond = (status: number, body: unknown) =>
  vi.spyOn(globalThis, 'fetch').mockResolvedValue(new Response(JSON.stringify(body), { status }));

/** Fields as Synapse 1.165.0 sends them, `delay` and `running_since` being its older names. */
const entry = (overrides: Record<string, unknown> = {}) => ({
  delay_id: 'syd_DIwCmgymQCJBUqqmffqr',
  room_id: '!r:h',
  type: 'm.room.message',
  delay_ms: 600_000,
  delayed_since_ts: 1_798_703_237_589,
  content: { msgtype: 'm.text', body: 'later' },
  delay: 600_000,
  running_since: 1_798_703_237_589,
  ...overrides,
});

describe('listScheduledEvents', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('reads the list and works out the send time', async () => {
    const fetchSpy = respond(200, { delayed_events: [entry()] });
    await expect(listScheduledEvents(client)).resolves.toEqual([
      { delayId: 'syd_DIwCmgymQCJBUqqmffqr', roomId: '!r:h', sendAtMs: 1_798_703_837_589, body: 'later', eventType: 'm.room.message' },
    ]);
    expect(fetchSpy).toHaveBeenCalledWith(
      'https://h.example/_matrix/client/unstable/org.matrix.msc4140/delayed_events',
      { headers: { Authorization: 'Bearer token' } },
    );
  });

  it('lists an encrypted message without a text', async () => {
    const content = { algorithm: 'm.megolm.v1.aes-sha2', ciphertext: 'x', session_id: 's' };
    respond(200, { delayed_events: [entry({ type: 'm.room.encrypted', content })] });
    await expect(listScheduledEvents(client)).resolves.toMatchObject([
      { body: null, eventType: 'm.room.encrypted', sendAtMs: 1_798_703_837_589 },
    ]);
  });

  it('keeps an entry without times, so it can still be cancelled', async () => {
    respond(200, { delayed_events: [entry({ delay_ms: undefined })] });
    await expect(listScheduledEvents(client)).resolves.toMatchObject([{ sendAtMs: null }]);
  });

  it("leaves out other clients' delayed events that are not messages", async () => {
    respond(200, {
      delayed_events: [entry({ type: 'org.matrix.msc3401.call.member', state_key: '_@a:h_DEVICE', content: {} })],
    });
    await expect(listScheduledEvents(client)).resolves.toEqual([]);
  });

  it('fails instead of looking empty when the list cannot be read', async () => {
    respond(500, {});
    await expect(listScheduledEvents(client)).rejects.toThrow(/500/);
    vi.restoreAllMocks();
    respond(200, { renamed: [entry()] });
    await expect(listScheduledEvents(client)).rejects.toThrow(/Could not read/);
  });
});

describe('updateDelayedEvent', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it.each(['cancel', 'send'] as const)('posts the %s action', async (action) => {
    const fetchSpy = respond(200, {});
    await updateDelayedEvent(client, 'syd_a/b', action);
    expect(fetchSpy).toHaveBeenCalledWith(
      'https://h.example/_matrix/client/unstable/org.matrix.msc4140/delayed_events/syd_a%2Fb',
      expect.objectContaining({ method: 'POST', body: JSON.stringify({ action }) }),
    );
  });

  it('does not claim to know what happened to an event the server no longer has', async () => {
    respond(404, { errcode: 'M_NOT_FOUND', error: 'Delayed event not found' });
    await expect(updateDelayedEvent(client, 'gone', 'cancel')).rejects.toThrow(/no longer waiting/);
  });
});
