import { describe, expect, it } from 'vitest';
import { BadgeCalculator, ReadStatePolicy, type RoomReadInputs } from '../readState';

function baseInputs(overrides: Partial<RoomReadInputs> = {}): RoomReadInputs {
  return {
    roomID: '!room:halo.localhost',
    membership: 'joined',
    isEncrypted: false,
    counts: {
      mode: 'allMessages',
      server: { notification: 0, highlight: 0 },
      sdk: { unreadMessages: 0, unreadNotifications: 0, unreadMentions: 0 },
      isMarkedUnread: false,
    },
    ...overrides,
  };
}

describe('ReadStatePolicy', () => {
  it('E0: invited room gets attention dot and badgeCount 1', () => {
    const state = ReadStatePolicy.evaluate(baseInputs({ membership: 'invited' }));
    expect(state.attention).toBe(true);
    expect(state.display).toEqual({ kind: 'dot' });
    expect(state.badgeCount).toBe(1);
    expect(state.reasons.has('INVITE')).toBe(true);
  });

  it('invariant: serverZero advances notifiedThroughTs but NEVER readPosTs', () => {
    const state = ReadStatePolicy.evaluate(
      baseInputs({
        isEncrypted: false,
        latestEvent: { timestamp: 2_000, senderIsSelf: false, eventID: '$ev2' },
        localIntent: 1_000,
        localIntentEventID: '$ev1',
        counts: {
          mode: 'allMessages',
          server: { notification: 0, highlight: 0 },
          sdk: { unreadMessages: 1, unreadNotifications: 1, unreadMentions: 0 },
          isMarkedUnread: false,
        },
      }),
    );
    expect(state.reasons.has('SERVER_ZERO')).toBe(true);
    expect(state.reasons.has('SDK_STALE')).toBe(true);
    expect(state.readPosTs).toBe(1_000);
    expect(state.notifiedThroughTs).toBe(2_000);
    expect(state.attention).toBe(false);
  });

  it('E1: local intent covers latest event by eventID even with clock skew', () => {
    const state = ReadStatePolicy.evaluate(
      baseInputs({
        latestEvent: { timestamp: 5_000, senderIsSelf: false, eventID: '$evA' },
        localIntent: 4_000, // skew: intent ts < event ts, but eventID matches
        localIntentEventID: '$evA',
        counts: {
          mode: 'allMessages',
          server: { notification: 2, highlight: 0 },
          sdk: { unreadMessages: 2, unreadNotifications: 2, unreadMentions: 0 },
          isMarkedUnread: false,
        },
      }),
    );
    expect(state.reasons.has('INTENT_COVERS')).toBe(true);
    expect(state.attention).toBe(false);
    expect(state.display).toEqual({ kind: 'none' });
  });

  it('E1 overridden by INTENT_STALE when confirmed intent contradicts server counts', () => {
    const state = ReadStatePolicy.evaluate(
      baseInputs({
        latestEvent: { timestamp: 5_000, senderIsSelf: false, eventID: '$evA' },
        localIntent: 5_000,
        localIntentEventID: '$evA',
        localIntentConfirmed: true,
        counts: {
          mode: 'allMessages',
          server: { notification: 3, highlight: 0 },
          sdk: { unreadMessages: 0, unreadNotifications: 0, unreadMentions: 0 },
          isMarkedUnread: false,
        },
      }),
    );
    expect(state.reasons.has('INTENT_STALE')).toBe(true);
    expect(state.attention).toBe(true);
    expect(state.display).toEqual({ kind: 'count', value: 3 });
  });

  it('E3b & E3c: encrypted room trusts SDK counts; server overcount marks approximate; server-only yields no unread', () => {
    const overcount = ReadStatePolicy.evaluate(
      baseInputs({
        isEncrypted: true,
        counts: {
          mode: 'allMessages',
          server: { notification: 5, highlight: 0 },
          sdk: { unreadMessages: 2, unreadNotifications: 2, unreadMentions: 0 },
          isMarkedUnread: false,
        },
      }),
    );
    expect(overcount.confidence).toBe('approximate');
    expect(overcount.reasons.has('ENC_SERVER_OVERCOUNT')).toBe(true);
    expect(overcount.display).toEqual({ kind: 'dot' });
    expect(overcount.badgeCount).toBe(2);

    const serverOnly = ReadStatePolicy.evaluate(
      baseInputs({
        isEncrypted: true,
        counts: {
          mode: 'allMessages',
          server: { notification: 4, highlight: 0 },
          sdk: { unreadMessages: 0, unreadNotifications: 0, unreadMentions: 0 },
          isMarkedUnread: false,
        },
      }),
    );
    expect(serverOnly.reasons.has('ENC_SERVER_ONLY')).toBe(true);
    expect(serverOnly.attention).toBe(false);
    expect(serverOnly.badgeCount).toBe(0);
  });

  it('E2x: encrypted room in mentionsAndKeywords mode is SERVER_BLIND and surfaces SDK mentions', () => {
    const state = ReadStatePolicy.evaluate(
      baseInputs({
        isEncrypted: true,
        counts: {
          mode: 'mentionsAndKeywords',
          server: { notification: 0, highlight: 0 },
          sdk: { unreadMessages: 3, unreadNotifications: 3, unreadMentions: 2 },
          isMarkedUnread: false,
        },
      }),
    );
    expect(state.reasons.has('SERVER_BLIND')).toBe(true);
    expect(state.attention).toBe(true);
    expect(state.confidence).toBe('approximate');
    expect(state.display).toEqual({ kind: 'mentions', value: 2 });
    expect(state.badgeCount).toBe(2);
  });

  it('BadgeCalculator excludes low-priority rooms from app badge total', () => {
    const r1 = ReadStatePolicy.evaluate(
      baseInputs({
        roomID: '!r1:s',
        counts: {
          mode: 'allMessages',
          server: { notification: 3, highlight: 0 },
          sdk: { unreadMessages: 3, unreadNotifications: 3, unreadMentions: 0 },
          isMarkedUnread: false,
        },
      }),
    );
    const r2 = ReadStatePolicy.evaluate(
      baseInputs({
        roomID: '!r2:s',
        counts: {
          mode: 'allMessages',
          server: { notification: 5, highlight: 0 },
          sdk: { unreadMessages: 5, unreadNotifications: 5, unreadMentions: 0 },
          isMarkedUnread: false,
        },
      }),
    );
    const map = BadgeCalculator.attentionCounts({
      evaluated: new Map([
        ['!r1:s', r1],
        ['!r2:s', r2],
      ]),
      lowPriority: new Set(['!r2:s']),
    });
    expect(BadgeCalculator.totalFromMap(map)).toBe(3);
  });
});
