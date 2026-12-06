import { describe, expect, it } from 'vitest';
import {
  BADGE_EVENT_TYPES,
  BadgeAnchorKey,
  buildBadgeAnchorContent,
  buildBadgeAwardContent,
  buildBadgeDefinitionContent,
  buildBadgeResponseContent,
  computeBadgeAnchorHash,
} from '../badge/protocol';
import { filterVisibleGrants, reduceRoomBadges, type RawBadgeEvent } from '../badge/reducer';

describe('Halo Badge (Honors / Awards) Reducer', () => {
  const roomId = '!team:halo.localhost';

  it('verifies salted power-level anchors, processes recipient response, and enforces visibility policy', async () => {
    const defContent = buildBadgeDefinitionContent({
      badgeId: 'badge_12345678',
      rev: 1,
      status: 'active',
      name: 'Bug Squasher',
      description: 'Fixed critical production issues',
      artwork: { shape: 'shield', material: 'enamel_sapphire', symbol: 'star.fill' },
      salt: 'salt_abcdefgh12',
    });
    const defHash = await computeBadgeAnchorHash({
      roomId,
      sender: '@admin:s',
      eventType: BADGE_EVENT_TYPES.definition,
      content: defContent,
    });

    const awardContent = buildBadgeAwardContent({
      awardId: 'award_12345678',
      badgeId: 'badge_12345678',
      definitionEventId: '$def1',
      recipients: ['@bob:s'],
      message: 'Amazing work on the sync engine!',
      salt: 'salt_9876543210',
    });
    const awardHash = await computeBadgeAnchorHash({
      roomId,
      sender: '@admin:s',
      eventType: BADGE_EVENT_TYPES.award,
      content: awardContent,
    });

    const respContent = buildBadgeResponseContent({
      awardEventId: '$aw1',
      answer: 'accept',
      opId: 'op_1234567890',
    });

    const anchors: RawBadgeEvent[] = [
      {
        eventId: '$ancDef',
        roomId,
        type: BADGE_EVENT_TYPES.anchor,
        stateKey: BadgeAnchorKey.definition('badge_12345678', 1),
        sender: '@admin:s',
        originServerTs: 1001,
        content: buildBadgeAnchorContent('$def1', defHash),
      },
      {
        eventId: '$ancAw',
        roomId,
        type: BADGE_EVENT_TYPES.anchor,
        stateKey: BadgeAnchorKey.award('award_12345678'),
        sender: '@admin:s',
        originServerTs: 1003,
        content: buildBadgeAnchorContent('$aw1', awardHash),
      },
    ];

    const timeline: RawBadgeEvent[] = [
      {
        eventId: '$def1',
        roomId,
        type: BADGE_EVENT_TYPES.definition,
        sender: '@admin:s',
        originServerTs: 1000,
        content: defContent,
      },
      {
        eventId: '$aw1',
        roomId,
        type: BADGE_EVENT_TYPES.award,
        sender: '@admin:s',
        originServerTs: 1002,
        content: awardContent,
      },
      {
        eventId: '$resp1',
        roomId,
        type: BADGE_EVENT_TYPES.response,
        sender: '@bob:s',
        originServerTs: 1004,
        content: respContent,
      },
    ];

    const state = await reduceRoomBadges(roomId, anchors, timeline);
    expect(state.problems).toHaveLength(0);
    expect(state.definitions.get('badge_12345678')?.name).toBe('Bug Squasher');
    expect(state.grants).toHaveLength(1);
    expect(state.grants[0]!.status).toBe('accepted');

    // Non-admin third party sees accepted grant with message stripped
    const carolView = filterVisibleGrants(state.grants, '@carol:s', false);
    expect(carolView).toHaveLength(1);
    expect(carolView[0]!.message).toBeUndefined();

    // Recipient sees full message
    const bobView = filterVisibleGrants(state.grants, '@bob:s', false);
    expect(bobView[0]!.message).toBe('Amazing work on the sync engine!');
  });
});
