import { EventStatus, MatrixEvent, type MatrixClient } from 'matrix-js-sdk';
import { EventShieldColour, EventShieldReason } from 'matrix-js-sdk/lib/crypto-api';
import { describe, expect, it, vi } from 'vitest';
import { BADGE_EVENT_TYPES } from '@/domain/badge/protocol';
import { haloMatrix } from '../client';
import { eventOrigins } from '../senderOrigin';

const ROOM = '!r:halo.test';
const ALICE = '@alice:halo.test';
const BOB = '@bob:halo.test';

function sent(id: string, { sender = BOB, isEncrypted = true, status = null as EventStatus | null } = {}): MatrixEvent {
  const event = new MatrixEvent({ event_id: id, room_id: ROOM, sender, type: isEncrypted ? 'm.room.encrypted' : 'm.room.message', content: {} });
  event.status = status;
  return event;
}

function world({ state = true, remembered = state as boolean | Error, isVerified = true, shields = {} as Record<string, EventShieldReason> } = {}) {
  const sendEvent = vi.fn(async () => ({ event_id: '$sent' }));
  const client = {
    getUserId: () => ALICE,
    getDeviceId: () => 'PHONE',
    isRoomEncrypted: () => state,
    sendEvent,
    getCrypto: () => ({
      isEncryptionEnabledInRoom: async () => {
        if (remembered instanceof Error) throw remembered;
        return remembered;
      },
      getEncryptionInfoForEvent: async (event: MatrixEvent) => {
        const shieldReason = shields[event.getId()!] ?? null;
        return { shieldColour: shieldReason === null ? EventShieldColour.NONE : EventShieldColour.GREY, shieldReason };
      },
      getDeviceVerificationStatus: async () => ({ crossSigningVerified: isVerified }),
    }),
  } as unknown as MatrixClient;
  return { client, sendEvent };
}

const trusting = (...changed: string[]) => ({ unaccepted: async () => new Set(changed) });

describe('eventOrigins', () => {
  it('counts a signed device, and nothing else in an encrypted room', async () => {
    const { client } = world({
      shields: { $unsigned: EventShieldReason.UNSIGNED_DEVICE, $backup: EventShieldReason.AUTHENTICITY_NOT_GUARANTEED, $other: EventShieldReason.MISMATCHED_SENDER },
    });
    const events = [sent('$real'), sent('$unsigned'), sent('$backup'), sent('$other'), sent('$cleartext', { isEncrypted: false })];
    expect(Object.fromEntries(await eventOrigins(client, trusting(), ROOM, events))).toEqual({
      $real: 'proven', $unsigned: 'unproven', $backup: 'unproven', $other: 'unproven', $cleartext: 'unproven',
    });
  });

  it("doubts everyone whose identity changed, or can't be asked about", async () => {
    const { client } = world();
    const events = [sent('$bob'), sent('$alice', { sender: ALICE })];
    expect([...(await eventOrigins(client, trusting(BOB), ROOM, events)).values()]).toEqual(['unproven', 'proven']);
    expect([...(await eventOrigins(client, null, ROOM, events)).values()]).toEqual(['unproven', 'unproven']);
  });

  it('takes the server at its word only in a room that was never encrypted', async () => {
    const cleartext = [sent('$1', { isEncrypted: false })];
    const originIn = async (options: Parameters<typeof world>[0]) => (await eventOrigins(world(options).client, trusting(BOB), ROOM, cleartext)).get('$1');
    expect(await originIn({ state: false })).toBe('clear');
    // The server left the encryption out of the room's state; this device remembers it.
    expect(await originIn({ state: false, remembered: true })).toBe('unproven');
    expect(await originIn({ state: false, remembered: new Error('no store') })).toBe('unproven');
  });

  it("counts what this device is sending, which isn't encrypted yet", async () => {
    const sending = [sent('$1', { sender: ALICE, isEncrypted: false, status: EventStatus.SENDING })];
    expect((await eventOrigins(world().client, trusting(), ROOM, sending)).get('$1')).toBe('proven');
  });
});

describe('sending from a device that is not verified', () => {
  const card = { msgtype: 'm.text', body: 'x', 'one.mbm.halo.interactive': { kind: 'give.card', v: 1, data: {} } };
  const dice = { msgtype: 'm.text', body: 'x', 'one.mbm.halo.interactive': { kind: 'play.dice', v: 1, data: {} } };

  async function send(options: Parameters<typeof world>[0], type: string, content: Record<string, unknown>) {
    const { client, sendEvent } = world(options);
    vi.spyOn(haloMatrix as unknown as { requireClient: () => MatrixClient }, 'requireClient').mockReturnValue(client);
    const refusal = await haloMatrix.sendCustomEvent(ROOM, type, content).then(() => null, (error: Error) => error.name);
    vi.restoreAllMocks();
    return { refusal, wasSent: sendEvent.mock.calls.length === 1 };
  }

  it('is refused for what others act on', async () => {
    const refused = { refusal: 'DeviceNotVerifiedError', wasSent: false };
    expect(await send({ isVerified: false }, 'm.room.message', card)).toEqual(refused);
    expect(await send({ isVerified: false }, BADGE_EVENT_TYPES.response, {})).toEqual(refused);
  });

  it('works for the rest, in a room without encryption, and once verified', async () => {
    const accepted = { refusal: null, wasSent: true };
    expect(await send({ isVerified: false }, 'm.room.message', dice)).toEqual(accepted);
    expect(await send({ isVerified: false, state: false }, 'm.room.message', card)).toEqual(accepted);
    expect(await send({}, 'm.room.message', card)).toEqual(accepted);
  });
});
