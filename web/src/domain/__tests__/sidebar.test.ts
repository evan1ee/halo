import { describe, expect, it } from 'vitest';
import type { RoomSummary } from '@/stores/matrixStore';
import { clockTime, dayAbove } from '../messageDay';
import { FACE_LIMIT, searchRooms, sidebarSections } from '../sidebar';

function room(roomId: string, patch: Partial<RoomSummary> = {}): RoomSummary {
  return {
    roomId,
    name: roomId,
    topic: '',
    avatarMxc: null,
    membership: 'joined',
    isEncrypted: true,
    isDirect: false,
    isFavourite: false,
    isLowPriority: false,
    memberCount: 2,
    lastEventTs: 0,
    lastMessagePreview: '',
    lastMessageSender: '',
    readState: { attention: false, hasUnread: false, display: { kind: 'none' }, confidence: 'exact' } as RoomSummary['readState'],
    typingUsers: [],
    ...patch,
  };
}
const ids = (rooms: RoomSummary[]) => rooms.map((r) => r.roomId);

describe('sidebarSections', () => {
  it('makes the first favourites faces and shows every chat exactly once', () => {
    const favourites = Array.from({ length: FACE_LIMIT + 2 }, (_, i) => room(`f${i}`, { isFavourite: true }));
    const rooms = [...favourites, room('plain'), room('quiet', { isLowPriority: true })];
    const { faces, rows, lowPriority } = sidebarSections(rooms, 'all', null);
    expect(ids(faces)).toEqual(['f0', 'f1', 'f2', 'f3', 'f4', 'f5']);
    expect(ids(rows)).toEqual(['f6', 'f7', 'plain']);
    expect(ids(lowPriority)).toEqual(['quiet']);
  });

  it('lists rows only under a filter, favourites included', () => {
    const rooms = [room('fav', { isFavourite: true, isDirect: true }), room('group')];
    expect(sidebarSections(rooms, 'dm', null)).toMatchObject({ faces: [], rows: [{ roomId: 'fav' }], lowPriority: [] });
    expect(ids(sidebarSections(rooms, 'groups', null).rows)).toEqual(['group']);
  });

  it('keeps an invitation in the list, where it can be answered', () => {
    const { faces, rows } = sidebarSections([room('invite', { isFavourite: true, membership: 'invited' })], 'all', null);
    expect(faces).toEqual([]);
    expect(ids(rows)).toEqual(['invite']);
  });

  it('shows only the chats of the open space', () => {
    const rooms = [room('in', { isFavourite: true }), room('out', { isFavourite: true }), room('row')];
    const { faces, rows } = sidebarSections(rooms, 'all', new Set(['in', 'row']));
    expect(ids(faces)).toEqual(['in']);
    expect(ids(rows)).toEqual(['row']);
  });
});

describe('searchRooms', () => {
  it('finds by name or address, and nothing without words', () => {
    const rooms = [room('!a:halo.test', { name: 'Weekend' }), room('!b:halo.test', { name: 'Work' })];
    expect(ids(searchRooms(rooms, ' WEEK '))).toEqual(['!a:halo.test']);
    expect(ids(searchRooms(rooms, '!b'))).toEqual(['!b:halo.test']);
    expect(searchRooms(rooms, '  ')).toEqual([]);
  });
});

describe('dayAbove', () => {
  const at = (day: number, hour: number) => new Date(2026, 5, day, hour).getTime();
  const now = at(20, 12);

  it('names the day once, where it starts', () => {
    expect(dayAbove(at(20, 9), null, now)).toBe('Today');
    expect(dayAbove(at(20, 10), at(20, 9), now)).toBeNull();
    expect(dayAbove(at(20, 0), at(19, 23), now)).toBe('Today');
    expect(dayAbove(at(19, 23), at(18, 23), now)).toBe('Yesterday');
  });

  it('gives an older day its date, and the year only when it is another one', () => {
    expect(dayAbove(at(2, 9), null, now)).toContain('2');
    expect(dayAbove(at(2, 9), null, now)).not.toContain('2026');
    expect(dayAbove(new Date(2025, 11, 31).getTime(), null, now)).toContain('2025');
  });

  it('says nothing about a message without a time', () => {
    expect(dayAbove(0, null, now)).toBeNull();
    expect(clockTime(0)).toBe('');
  });
});
