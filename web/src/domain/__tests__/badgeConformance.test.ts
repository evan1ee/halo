import { describe, expect, it } from 'vitest';
import vectors from '../../../../docs/conformance/badge_v1.json';
import { BADGE_EVENT_TYPES } from '../badge/protocol';
import type { EventOrigin } from '../origin';
import { reduceRoomBadges, type RawBadgeEvent, type RoomBadgeState } from '../badge/reducer';

interface BadgeVector {
  name: string;
  room: string;
  events: Array<{
    eventID: string;
    room: string;
    sender: string;
    timestamp: number;
    type?: string;
    state: 'content' | 'redacted' | 'undecryptable';
    content?: Record<string, unknown>;
    origin?: EventOrigin;
  }>;
  anchors: Array<{ room: string; stateKey: string; sender: string; content: Record<string, unknown> }>;
  expected: unknown;
}

function timelineEvent(event: BadgeVector['events'][number]): RawBadgeEvent {
  return {
    eventId: event.eventID,
    roomId: event.room,
    type: event.type ?? 'm.room.encrypted',
    sender: event.sender,
    originServerTs: event.timestamp,
    content: event.content ?? {},
    isRedacted: event.state === 'redacted',
    isUndecryptable: event.state === 'undecryptable',
    origin: event.origin,
  };
}

function anchorEvent(anchor: BadgeVector['anchors'][number], index: number): RawBadgeEvent {
  return {
    eventId: `$anchor${index}`,
    roomId: anchor.room,
    type: BADGE_EVENT_TYPES.anchor,
    stateKey: anchor.stateKey,
    sender: anchor.sender,
    originServerTs: 0,
    content: anchor.content,
  };
}

/** The state in the words of the vectors, which iOS writes. */
function summary(state: RoomBadgeState) {
  return {
    badges: Object.fromEntries(
      [...state.definitions].map(([badgeId, { eventId, rev, status, name, description, artwork }]) => [
        badgeId,
        { eventID: eventId, revision: rev, status, name, description, ...artwork },
      ]),
    ),
    grants: state.grants.map((grant) => ({
      award: grant.awardEventId,
      awardID: grant.awardId,
      badgeID: grant.badgeId,
      definition: grant.definition.eventId,
      issuer: grant.issuer,
      issuedAt: grant.issuedAt,
      recipient: grant.recipient,
      message: grant.message,
      status: grant.status,
      revokeReason: grant.revokeReason,
      revokedAfterAccept: grant.wasAcceptedBeforeRevoke,
    })),
    problems: state.problems.map((problem) => `${problem.stateKey} ${problem.reason}`),
  };
}

// iOS writes and checks the same file in BadgeConformanceTests.
describe('Badge conformance (shared with iOS)', () => {
  it.each((vectors as unknown as BadgeVector[]).map((vector) => [vector.name, vector] as const))('%s', async (_name, vector) => {
    const state = await reduceRoomBadges(vector.room, vector.anchors.map(anchorEvent), vector.events.map(timelineEvent));
    expect(summary(state)).toEqual(vector.expected);
  });
});
