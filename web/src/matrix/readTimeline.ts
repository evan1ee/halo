import type { MatrixClient, MatrixEvent } from 'matrix-js-sdk';
import type { IdentityChanges } from './identityChanges';
import { countsAsEncrypted, eventOrigins } from './senderOrigin';
import { needsProof, normaliseEvent, type TimelineEvent } from './timeline';

/** Why something in the open room may not count. */
export interface RoomTrust {
  /** The room is encrypted and this device isn't verified: nobody can tell who sends what it sends. */
  needsVerification: boolean;
  /** Senders of what needs proof whose identity changed, until this person accepts it. */
  changedIdentities: string[];
}

/** The room's loaded events. Those that count only from a sender this device can tell say whether it can. */
export async function readTimeline(
  client: MatrixClient,
  identities: IdentityChanges | null,
  roomId: string,
  sources: MatrixEvent[],
): Promise<{ events: TimelineEvent[]; trust: RoomTrust }> {
  const read = sources.flatMap((source) => {
    const event = normaliseEvent(source);
    return event ? [{ source, event }] : [];
  });
  const doubtable = read.filter(({ event }) => !event.isRedacted && !event.isDecryptionFailure && needsProof(event.type, event.content));
  const [origins, needsVerification] = await Promise.all([
    eventOrigins(client, identities, roomId, doubtable.map(({ source }) => source)),
    countsAsEncrypted(client, roomId).then(async (isEncrypted) => isEncrypted && !((await identities?.isThisDeviceVerified()) ?? false)),
  ]);
  return {
    events: read.map(({ event }) => ({ ...event, origin: origins.get(event.eventId) ?? event.origin })),
    trust: {
      needsVerification,
      changedIdentities: identities?.waiting(doubtable.flatMap(({ event }) => (origins.get(event.eventId) === 'unproven' ? [event.sender] : []))) ?? [],
    },
  };
}
