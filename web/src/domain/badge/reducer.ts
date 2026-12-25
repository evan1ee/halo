import { compareUtf8 } from '../canonicalJson';
import { counts, type EventOrigin } from '../origin';
import { BADGE_EVENT_TYPES, computeBadgeAnchorHash, type BadgeTemplateArtwork } from './protocol';
import {
  decodeBadgeAnchor,
  decodeBadgeAward,
  decodeBadgeDefinition,
  decodeBadgeResponse,
  decodeBadgeRevoke,
  parseBadgeAnchorKey,
  type BadgeAwardContent,
  type BadgeRevokeContent,
} from './wire';

export interface RawBadgeEvent {
  eventId: string;
  roomId: string;
  type: string;
  sender: string;
  originServerTs: number;
  content: Record<string, unknown>;
  stateKey?: string;
  isRedacted?: boolean;
  isUndecryptable?: boolean;
  /** Absent: proven, as in the shared vectors. */
  origin?: EventOrigin;
}

export interface BadgeDefinition {
  eventId: string;
  badgeId: string;
  rev: number;
  status: 'active' | 'archived';
  name: string;
  description: string;
  artwork: BadgeTemplateArtwork;
  sender: string;
  timestamp: number;
}

export type BadgeGrantStatus = 'pending' | 'accepted' | 'declined' | 'revoked' | 'duplicate';

export interface BadgeGrant {
  awardEventId: string;
  awardId: string;
  badgeId: string;
  definition: BadgeDefinition;
  issuer: string;
  recipient: string;
  message?: string;
  issuedAt: number;
  status: BadgeGrantStatus;
  wasAcceptedBeforeRevoke?: boolean;
  revokeReason?: string;
}

export interface RoomBadgeState {
  roomId: string;
  definitions: Map<string, BadgeDefinition>; // latest rev per badgeId
  grants: BadgeGrant[];
  problems: Array<{ stateKey: string; reason: string }>;
}

type Moment = { originServerTs: number; eventId: string };

function compareMoment(a: Moment, b: Moment): number {
  return a.originServerTs - b.originServerTs || compareUtf8(a.eventId, b.eventId);
}

/** An anchor counts only when the event it names is unchanged and was sent by the same person. */
async function isVouchedFor(target: RawBadgeEvent, anchor: RawBadgeEvent, hash: string): Promise<boolean> {
  if (target.sender !== anchor.sender) return false;
  try {
    const { roomId, sender, type, content } = target;
    return (await computeBadgeAnchorHash({ roomId, sender, eventType: type, content })) === hash;
  } catch {
    return false; // Not canonical JSON, so no client could have written a hash of it.
  }
}

/** The status a grant had at `moment`. `transitions` are in order, the first from when it was awarded. */
function statusAt(transitions: Array<{ at: Moment; status: BadgeGrantStatus }>, moment: Moment): BadgeGrantStatus {
  return transitions.filter((transition) => compareMoment(transition.at, moment) <= 0).at(-1)?.status ?? 'pending';
}

/** The room's badges and awards, the same as iOS `HaloBadgeReducer`: shared cases in docs/conformance/badge_v1.json. */
export async function reduceRoomBadges(
  roomId: string,
  anchorEvents: RawBadgeEvent[],
  timelineEvents: RawBadgeEvent[],
): Promise<RoomBadgeState> {
  const byId = new Map<string, RawBadgeEvent>();
  for (const event of timelineEvents) {
    if (event.roomId === roomId && !byId.has(event.eventId)) byId.set(event.eventId, event);
  }

  const problems: RoomBadgeState['problems'] = [];
  const revisions = new Map<string, BadgeDefinition[]>();
  const awards: Array<{ ev: RawBadgeEvent; stateKey: string; award: BadgeAwardContent }> = [];
  const revokes: Array<{ ev: RawBadgeEvent; revoke: BadgeRevokeContent }> = [];

  const anchors = anchorEvents
    .filter((anchor) => anchor.type === BADGE_EVENT_TYPES.anchor && anchor.roomId === roomId)
    .sort((a, b) => compareUtf8(a.stateKey ?? '', b.stateKey ?? ''));

  for (const anchor of anchors) {
    const stateKey = anchor.stateKey ?? '';
    const key = parseBadgeAnchorKey(stateKey);
    const named = decodeBadgeAnchor(anchor.content);
    if (!key || !named) continue; // Not a key or content Halo writes.

    const target = byId.get(named.eventId);
    if (!target || target.isRedacted || target.isUndecryptable) {
      problems.push({ stateKey, reason: !target ? 'missing' : target.isRedacted ? 'removed' : 'waitingForKeys' });
      continue;
    }
    if (!counts(target.origin ?? 'proven')) {
      problems.push({ stateKey, reason: 'unproven' });
      continue;
    }
    if (target.type !== BADGE_EVENT_TYPES[key.kind] || !(await isVouchedFor(target, anchor, named.hash))) {
      problems.push({ stateKey, reason: 'changed' });
      continue;
    }

    let matches: boolean | null;
    if (key.kind === 'definition') {
      const definition = decodeBadgeDefinition(target.content);
      matches = definition && definition.badgeId === key.badgeId && definition.rev === key.rev;
      if (definition && matches) {
        const list = revisions.get(key.badgeId) ?? [];
        list.push({ ...definition, eventId: target.eventId, sender: target.sender, timestamp: target.originServerTs });
        revisions.set(key.badgeId, list);
      }
    } else if (key.kind === 'award') {
      const award = decodeBadgeAward(target.content);
      matches = award && award.awardId === key.awardId;
      if (award && matches) awards.push({ ev: target, stateKey, award });
    } else {
      const revoke = decodeBadgeRevoke(target.content);
      matches = revoke && revoke.awardId === key.awardId && revoke.recipient === key.recipient;
      if (revoke && matches) revokes.push({ ev: target, revoke });
    }
    if (!matches) problems.push({ stateKey, reason: matches === null ? 'malformed' : 'changed' });
  }

  const definitions = new Map<string, BadgeDefinition>();
  for (const [badgeId, list] of revisions) {
    list.sort((a, b) => a.rev - b.rev);
    definitions.set(badgeId, list[list.length - 1]!);
  }

  // A response needs no anchor: its sender is the recipient.
  const responses = [...byId.values()].flatMap((ev) => {
    if (ev.type !== BADGE_EVENT_TYPES.response || ev.isRedacted || ev.isUndecryptable || !counts(ev.origin ?? 'proven')) return [];
    const response = decodeBadgeResponse(ev.content);
    return response ? [{ ev, response }] : [];
  });

  const grants: BadgeGrant[] = [];
  /** By badge and recipient, how the grant that holds the badge went: a later award is checked against it. */
  const holders = new Map<string, Array<{ at: Moment; status: BadgeGrantStatus }>>();

  awards.sort((a, b) => compareMoment(a.ev, b.ev));
  for (const { ev, stateKey, award } of awards) {
    const known = (revisions.get(award.badgeId) ?? []).filter(
      (revision) => compareMoment({ originServerTs: revision.timestamp, eventId: revision.eventId }, ev) <= 0,
    );
    const definition = known.find((revision) => revision.eventId === award.definitionEventId);
    if (!definition) {
      problems.push({ stateKey, reason: 'unknownBadge' });
      continue;
    }
    if (known[known.length - 1]!.status !== 'active') {
      problems.push({ stateKey, reason: 'archivedBadge' });
      continue;
    }

    for (const recipient of award.recipients) {
      const grant: BadgeGrant = {
        awardEventId: ev.eventId,
        awardId: award.awardId,
        badgeId: award.badgeId,
        definition,
        issuer: ev.sender,
        recipient,
        message: award.message,
        issuedAt: ev.originServerTs,
        status: 'pending',
      };
      grants.push(grant);

      // Whether they held it when this was awarded. What happened to the earlier award afterwards doesn't change that.
      const holderKey = `${award.badgeId}|${recipient}`;
      const held = holders.get(holderKey);
      const heldStatus = held && statusAt(held, ev);
      if (heldStatus === 'pending' || heldStatus === 'accepted') {
        grant.status = 'duplicate';
        continue;
      }

      const steps = [
        ...responses
          .filter(({ ev: answer, response }) => answer.sender === recipient && response.awardEventId === ev.eventId)
          .map(({ ev: at, response }) => ({ at, answer: response.answer, reason: undefined })),
        ...revokes
          .filter(({ revoke }) => revoke.awardEventId === ev.eventId && revoke.awardId === award.awardId && revoke.recipient === recipient)
          .map(({ ev: at, revoke }) => ({ at, answer: null, reason: revoke.reason })),
      ]
        .filter(({ at }) => compareMoment(at, ev) >= 0)
        .sort((a, b) => compareMoment(a.at, b.at));

      const transitions: Array<{ at: Moment; status: BadgeGrantStatus }> = [{ at: ev, status: 'pending' }];
      for (const { at, answer, reason } of steps) {
        if (answer && grant.status === 'pending') {
          // The first answer wins, whichever device it came from.
          grant.status = answer === 'accept' ? 'accepted' : 'declined';
        } else if (!answer && (grant.status === 'pending' || grant.status === 'accepted')) {
          grant.wasAcceptedBeforeRevoke = grant.status === 'accepted';
          grant.revokeReason = reason;
          grant.status = 'revoked';
        } else {
          continue;
        }
        transitions.push({ at, status: grant.status });
      }
      holders.set(holderKey, transitions);
    }
  }

  return { roomId, definitions, grants, problems };
}

/**
 * Visibility policy matching HaloBadgeCollection.visible:
 * Admins see all grants; non-admins see all of their own grants + others' accepted grants with message stripped.
 */
export function filterVisibleGrants(
  grants: BadgeGrant[],
  currentUserId: string,
  isAdmin: boolean,
): BadgeGrant[] {
  if (isAdmin) return grants;
  const visible: BadgeGrant[] = [];
  for (const g of grants) {
    if (g.recipient === currentUserId) {
      visible.push(g);
    } else if (g.status === 'accepted') {
      visible.push({ ...g, message: undefined });
    }
  }
  return visible;
}
