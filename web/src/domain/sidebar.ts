/**
 * Which chats the sidebar shows, and how: the first favourites as large faces, the rest as rows
 * (same rules as the Mac app's `SidebarFaces`).
 */
import type { RoomFilterTab, RoomSummary } from '@/stores/matrixStore';

/** Two rows of three; more would push the chats with something new off a small window. */
export const FACE_LIMIT = 6;

export interface SidebarSections {
  faces: RoomSummary[];
  rows: RoomSummary[];
  lowPriority: RoomSummary[];
}

function passesFilter(room: RoomSummary, filter: RoomFilterTab): boolean {
  switch (filter) {
    case 'all':
      return true;
    case 'unread':
      return room.readState.attention || room.readState.hasUnread;
    case 'favourites':
      return room.isFavourite;
    case 'dm':
      return room.isDirect;
    case 'groups':
      return !room.isDirect && room.membership !== 'invited';
    case 'invites':
      return room.membership === 'invited';
  }
}

/** A chat is in exactly one section, so none shows twice. */
export function sidebarSections(
  rooms: RoomSummary[],
  filter: RoomFilterTab,
  spaceRoomIds: ReadonlySet<string> | null,
): SidebarSections {
  const listed = rooms.filter((r) => (!spaceRoomIds || spaceRoomIds.has(r.roomId)) && passesFilter(r, filter));
  if (filter !== 'all') return { faces: [], rows: listed, lowPriority: [] };
  const faces = listed.filter((r) => r.isFavourite && r.membership !== 'invited').slice(0, FACE_LIMIT);
  const shown = new Set(faces.map((r) => r.roomId));
  const rest = listed.filter((r) => !shown.has(r.roomId));
  return { faces, rows: rest.filter((r) => !r.isLowPriority), lowPriority: rest.filter((r) => r.isLowPriority) };
}

/** Every chat whose name or address has the words; the filter and the open space don't narrow a search. */
export function searchRooms(rooms: RoomSummary[], query: string): RoomSummary[] {
  const q = query.trim().toLowerCase();
  if (!q) return [];
  return rooms.filter((r) => r.name.toLowerCase().includes(q) || r.roomId.toLowerCase().includes(q));
}
