import type { MatrixClient, MatrixEvent } from 'matrix-js-sdk';
import { EventShieldColour, EventShieldReason } from 'matrix-js-sdk/lib/crypto-api';
import type { EventOrigin } from '@/domain/origin';
import type { IdentityChanges } from './identityChanges';

/**
 * What the SDK can say about who encrypted a readable event. `notTheirs`: the key belongs to somebody else than the sender the server
 * names, so it is as good as cleartext.
 */
export type SenderOrigin = 'proven' | 'unproven' | 'notTheirs';

/**
 * Who encrypted a readable event, as the SDK judges it now. A signed device of an identity this person hasn't verified is enough:
 * whether that identity changed is asked separately, at each view (`IdentityChanges`).
 */
export async function senderOrigin(client: Pick<MatrixClient, 'getCrypto'>, source: MatrixEvent): Promise<SenderOrigin> {
  const info = await client
    .getCrypto()
    ?.getEncryptionInfoForEvent(source)
    .catch(() => null);
  if (info?.shieldReason === EventShieldReason.MISMATCHED_SENDER) return 'notTheirs';
  return info?.shieldColour === EventShieldColour.NONE ? 'proven' : 'unproven';
}

/** Whether what comes without encryption has to be doubted: also when it can't be told. */
export async function countsAsEncrypted(client: Pick<MatrixClient, 'getCrypto' | 'isRoomEncrypted'>, roomId: string): Promise<boolean> {
  if (client.isRoomEncrypted(roomId)) return true;
  try {
    // Remembered by the crypto store, so a server can't take it back by leaving out the room's state.
    return (await client.getCrypto()?.isEncryptionEnabledInRoom(roomId)) ?? false;
  } catch {
    return true;
  }
}

/** The origin of each of a room's events, by ID, as it stands now: a device can be signed, and an identity change accepted, later. */
export async function eventOrigins(
  client: Pick<MatrixClient, 'getCrypto' | 'isRoomEncrypted'>,
  identities: Pick<IdentityChanges, 'unaccepted'> | null,
  roomId: string,
  sources: MatrixEvent[],
): Promise<Map<string, EventOrigin>> {
  if (sources.length === 0) return new Map();
  const senders = sources.map((source) => source.getSender() ?? '');
  const isEncrypted = await countsAsEncrypted(client, roomId);
  const changed = isEncrypted ? ((await identities?.unaccepted(senders)) ?? new Set(senders)) : new Set<string>();
  const origin = async (source: MatrixEvent): Promise<EventOrigin> => {
    if (changed.has(source.getSender() ?? '')) return 'unproven';
    // Still being sent from here: it isn't encrypted yet.
    if (source.status !== null) return isEncrypted ? 'proven' : 'clear';
    if (!source.isEncrypted()) return isEncrypted ? 'unproven' : 'clear';
    return (await senderOrigin(client, source)) === 'proven' ? 'proven' : 'unproven';
  };
  return new Map(await Promise.all(sources.map(async (source) => [source.getId() ?? '', await origin(source)] as const)));
}
