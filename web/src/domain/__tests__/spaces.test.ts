import { describe, expect, it } from 'vitest';
import { collectDescendantRoomIds, type SpaceSummary } from '../spaces';

describe('collectDescendantRoomIds', () => {
  it('expands nested spaces safely despite cycles and excludes space IDs', () => {
    const spaces: SpaceSummary[] = [
      { roomId: '!root:ex', name: 'Root', avatarMxc: null, childRoomIds: ['!subA:ex', '!room1:ex'] },
      { roomId: '!subA:ex', name: 'Sub A', avatarMxc: null, childRoomIds: ['!subB:ex', '!room1:ex', '!room2:ex'] },
      { roomId: '!subB:ex', name: 'Sub B', avatarMxc: null, childRoomIds: ['!root:ex', '!room3:ex'] },
    ];

    const ids = collectDescendantRoomIds('!root:ex', spaces);
    expect([...ids].sort()).toEqual(['!room1:ex', '!room2:ex', '!room3:ex']);
  });

  it('returns empty set for unknown space', () => {
    const ids = collectDescendantRoomIds('!missing:ex', []);
    expect(ids.size).toBe(0);
  });
});
