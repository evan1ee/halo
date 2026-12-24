import { describe, expect, it } from 'vitest';
import appBadges from '../../../../docs/conformance/app_badge_v1.json';
import readStates from '../../../../docs/conformance/read_state_v1.json';
import { BadgeCalculator, ReadStatePolicy, type RoomReadInputs, type RoomReadState } from '../readState';

interface ReadStateVector {
  name: string;
  input: RoomReadInputs;
  expected: Record<string, unknown>;
}

interface AppBadgeVector {
  name: string;
  evaluated: Record<string, { attention: boolean; badgeCount: number }>;
  unlistedRecords: string[];
  carried: Record<string, number>;
  excluded: string[];
  lowPriority: string[];
  expected: { counts: Record<string, number>; total: number; carriedTotal: number };
}

// iOS writes and checks the same files in ReadStateConformanceTests.
describe('Read state conformance (shared with iOS)', () => {
  it.each((readStates as unknown as ReadStateVector[]).map((vector) => [vector.name, vector] as const))('%s', (_name, vector) => {
    const { attention, hasUnread, display, confidence, badgeCount, notifiedThroughTs, reasons } = ReadStatePolicy.evaluate(vector.input);
    const state = { attention, hasUnread, display, confidence, badgeCount, notifiedThroughTs, reasons: [...reasons].sort() };
    expect(state).toEqual(vector.expected);
  });
});

describe('App badge conformance (shared with iOS)', () => {
  it.each((appBadges as unknown as AppBadgeVector[]).map((vector) => [vector.name, vector] as const))('%s', (_name, vector) => {
    const evaluated = new Map(
      Object.entries(vector.evaluated).map(([roomID, state]) => [
        roomID,
        { roomID, hasUnread: true, display: { kind: 'dot' }, confidence: 'exact', reasons: new Set(), ...state } satisfies RoomReadState,
      ]),
    );
    const carried = new Map(Object.entries(vector.carried));
    const counts = BadgeCalculator.attentionCounts({
      evaluated,
      unlistedRecords: vector.unlistedRecords,
      carried,
      excluded: new Set(vector.excluded),
      lowPriority: new Set(vector.lowPriority),
    });
    expect({
      counts: Object.fromEntries(counts),
      total: BadgeCalculator.totalFromMap(counts),
      carriedTotal: BadgeCalculator.totalFromMap(carried),
    }).toEqual(vector.expected);
  });
});
