export interface SpaceSummary {
  roomId: string;
  name: string;
  avatarMxc: string | null;
  childRoomIds: string[];
}

/**
 * Cycle-safe traversal returning all descendant non-space room IDs under `spaceId`.
 */
export function collectDescendantRoomIds(spaceId: string, spaces: SpaceSummary[]): Set<string> {
  const spacesById = new Map<string, SpaceSummary>(spaces.map((space) => [space.roomId, space]));
  const visitedSpaces = new Set<string>();
  const stack: string[] = [spaceId];
  const rooms = new Set<string>();

  while (stack.length > 0) {
    const currentId = stack.pop()!;
    if (visitedSpaces.has(currentId)) continue;
    visitedSpaces.add(currentId);

    const space = spacesById.get(currentId);
    if (!space) continue;

    for (const childId of space.childRoomIds) {
      if (spacesById.has(childId)) {
        if (!visitedSpaces.has(childId)) stack.push(childId);
      } else {
        rooms.add(childId);
      }
    }
  }

  return rooms;
}
