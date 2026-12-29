import type { MatrixClient } from 'matrix-js-sdk';

export const PERSONAL_PINS_ACCOUNT_DATA = 'one.mbm.halo.pinned_events';

function readPersonalPinsMap(client: MatrixClient): Record<string, string[]> {
  const ev = client.getAccountData(PERSONAL_PINS_ACCOUNT_DATA as never);
  const content = ev?.getContent() as { version?: unknown; rooms?: unknown } | undefined;
  if (!content || typeof content !== 'object') return {};
  if (typeof content.version === 'number' && content.version > 1) return {};
  if (!content.rooms || typeof content.rooms !== 'object' || Array.isArray(content.rooms)) return {};
  const result: Record<string, string[]> = {};
  for (const [roomId, list] of Object.entries(content.rooms as Record<string, unknown>)) {
    if (Array.isArray(list)) {
      result[roomId] = list.filter((id): id is string => typeof id === 'string' && id.length > 0);
    }
  }
  return result;
}

export function getRoomPinnedEventIds(client: MatrixClient, roomId: string): {
  roomPins: string[];
  personalPins: string[];
  merged: string[];
} {
  const room = client.getRoom(roomId);
  const stateEv = room?.currentState.getStateEvents('m.room.pinned_events', '');
  const rawPinned = stateEv?.getContent()?.pinned;
  const roomPins = Array.isArray(rawPinned)
    ? rawPinned.filter((id): id is string => typeof id === 'string' && id.length > 0)
    : [];
  const personalPins = readPersonalPinsMap(client)[roomId] ?? [];
  const merged = [...new Set([...roomPins, ...personalPins])];
  return { roomPins, personalPins, merged };
}

export async function pinEvent(
  client: MatrixClient,
  roomId: string,
  eventId: string,
): Promise<'room' | 'personal'> {
  const { roomPins, personalPins } = getRoomPinnedEventIds(client, roomId);
  if (roomPins.includes(eventId)) return 'room';

  try {
    await client.sendStateEvent(
      roomId,
      'm.room.pinned_events' as never,
      { pinned: [...roomPins, eventId] } as never,
      '',
    );
    return 'room';
  } catch {
    // Fallback to personal account-data pin when user lacks room power level (matching iOS `PersonalPinnedEvents`).
    const all = readPersonalPinsMap(client);
    all[roomId] = [...new Set([...personalPins, eventId])];
    await client.setAccountData(
      PERSONAL_PINS_ACCOUNT_DATA as never,
      { version: 1, rooms: all } as never,
    );
    return 'personal';
  }
}

export async function unpinEvent(
  client: MatrixClient,
  roomId: string,
  eventId: string,
): Promise<void> {
  const { roomPins, personalPins } = getRoomPinnedEventIds(client, roomId);
  if (roomPins.includes(eventId)) {
    await client
      .sendStateEvent(
        roomId,
        'm.room.pinned_events' as never,
        { pinned: roomPins.filter((id) => id !== eventId) } as never,
        '',
      )
      .catch(() => {});
  }
  if (personalPins.includes(eventId)) {
    const all = readPersonalPinsMap(client);
    const next = personalPins.filter((id) => id !== eventId);
    if (next.length > 0) all[roomId] = next;
    else delete all[roomId];
    await client.setAccountData(
      PERSONAL_PINS_ACCOUNT_DATA as never,
      { version: 1, rooms: all } as never,
    );
  }
}
