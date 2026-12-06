import { compareUtf8 } from '../canonicalJson';
import { isValidMatrixUserId } from '../interactive/envelope';
import {
  BADGE_EVENT_TYPES,
  BADGE_PROTOCOL_VERSION,
  computeBadgeAnchorHash,
  isValidBadgeIdentifier,
  isValidBadgeSymbol,
  normalizeBadgeMaterial,
  normalizeBadgeShape,
  type BadgeTemplateArtwork,
} from './protocol';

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

function compareMoment(
  a: { originServerTs: number; eventId: string },
  b: { originServerTs: number; eventId: string },
): number {
  return a.originServerTs - b.originServerTs || compareUtf8(a.eventId, b.eventId);
}

function parseArtwork(raw: unknown): BadgeTemplateArtwork {
  const fallback: BadgeTemplateArtwork = { shape: 'medal', material: 'gold', symbol: 'star.fill' };
  if (!raw || typeof raw !== 'object') return fallback;
  const rec = raw as Record<string, unknown>;
  const tpl = (rec.template ?? (rec.image as Record<string, unknown> | undefined)?.frame) as
    | Record<string, unknown>
    | undefined;
  if (!tpl || typeof tpl !== 'object') return fallback;
  const symbol = typeof tpl.symbol === 'string' && isValidBadgeSymbol(tpl.symbol) ? tpl.symbol : 'star.fill';
  return {
    shape: normalizeBadgeShape(tpl.shape),
    material: normalizeBadgeMaterial(tpl.material),
    symbol,
  };
}

export async function reduceRoomBadges(
  roomId: string,
  anchorEvents: RawBadgeEvent[],
  timelineEvents: RawBadgeEvent[],
): Promise<RoomBadgeState> {
  const byId = new Map<string, RawBadgeEvent>();
  for (const ev of timelineEvents) byId.set(ev.eventId, ev);

  const sortedAnchors = [...anchorEvents]
    .filter((a) => a.type === BADGE_EVENT_TYPES.anchor && typeof a.stateKey === 'string')
    .sort((a, b) => compareUtf8(a.stateKey!, b.stateKey!));

  const problems: Array<{ stateKey: string; reason: string }> = [];
  const definitionsByBadge = new Map<string, BadgeDefinition[]>();
  const definitionByEventId = new Map<string, BadgeDefinition>();
  const verifiedAwards: Array<{
    ev: RawBadgeEvent;
    awardId: string;
    badgeId: string;
    definitionEventId: string;
    recipients: string[];
    message?: string;
  }> = [];
  const verifiedRevokes: Array<{
    ev: RawBadgeEvent;
    awardId: string;
    recipient: string;
    reason?: string;
  }> = [];

  for (const anchor of sortedAnchors) {
    const sk = anchor.stateKey!;
    const ac = anchor.content;
    if (
      ac.v !== BADGE_PROTOCOL_VERSION ||
      typeof ac.event_id !== 'string' ||
      typeof ac.hash !== 'string'
    ) {
      problems.push({ stateKey: sk, reason: 'malformed' });
      continue;
    }

    const target = byId.get(ac.event_id);
    if (!target) {
      problems.push({ stateKey: sk, reason: 'missing' });
      continue;
    }
    if (target.isRedacted) {
      problems.push({ stateKey: sk, reason: 'removed' });
      continue;
    }
    if (target.isUndecryptable) {
      problems.push({ stateKey: sk, reason: 'waitingForKeys' });
      continue;
    }
    if (target.sender !== anchor.sender) {
      problems.push({ stateKey: sk, reason: 'changed' });
      continue;
    }

    const computedHash = await computeBadgeAnchorHash({
      roomId,
      sender: target.sender,
      eventType: target.type,
      content: target.content,
    });
    if (computedHash !== ac.hash) {
      problems.push({ stateKey: sk, reason: 'changed' });
      continue;
    }

    const tc = target.content;
    if (sk.startsWith('def:') && target.type === BADGE_EVENT_TYPES.definition) {
      const parts = sk.split(':');
      const badgeId = parts[1] ?? '';
      const rev = Number(parts[2]);
      if (
        parts.length !== 3 ||
        !isValidBadgeIdentifier(badgeId) ||
        !Number.isInteger(rev) ||
        rev < 1 ||
        tc.badge_id !== badgeId ||
        tc.rev !== rev ||
        typeof tc.name !== 'string' ||
        tc.name.trim().length < 1 ||
        tc.name.trim().length > 48
      ) {
        problems.push({ stateKey: sk, reason: 'malformed' });
        continue;
      }
      const def: BadgeDefinition = {
        eventId: target.eventId,
        badgeId,
        rev,
        status: tc.status === 'archived' ? 'archived' : 'active',
        name: tc.name.trim(),
        description: typeof tc.description === 'string' ? tc.description.slice(0, 500) : '',
        artwork: parseArtwork(tc.artwork),
        sender: target.sender,
        timestamp: target.originServerTs,
      };
      const list = definitionsByBadge.get(badgeId) ?? [];
      list.push(def);
      definitionsByBadge.set(badgeId, list);
      definitionByEventId.set(def.eventId, def);
    } else if (sk.startsWith('award:') && target.type === BADGE_EVENT_TYPES.award) {
      const awardId = sk.slice('award:'.length);
      const badgeId = typeof tc.badge_id === 'string' ? tc.badge_id : '';
      const defId = typeof tc.definition === 'string' ? tc.definition : '';
      const rawRecipients = Array.isArray(tc.recipients) ? tc.recipients : [];
      const recipients = rawRecipients.filter(
        (r): r is string => typeof r === 'string' && isValidMatrixUserId(r),
      );
      if (
        !isValidBadgeIdentifier(awardId) ||
        tc.award_id !== awardId ||
        !isValidBadgeIdentifier(badgeId) ||
        !defId ||
        recipients.length < 1 ||
        recipients.length > 50
      ) {
        problems.push({ stateKey: sk, reason: 'malformed' });
        continue;
      }
      verifiedAwards.push({
        ev: target,
        awardId,
        badgeId,
        definitionEventId: defId,
        recipients: Array.from(new Set(recipients)),
        message: typeof tc.message === 'string' ? tc.message.slice(0, 1000) : undefined,
      });
    } else if (sk.startsWith('revoke:') && target.type === BADGE_EVENT_TYPES.revoke) {
      const rest = sk.slice('revoke:'.length);
      const idx = rest.indexOf(':');
      const awardId = idx > 0 ? rest.slice(0, idx) : '';
      const recipient = idx > 0 ? rest.slice(idx + 1) : '';
      if (tc.award_id !== awardId || tc.recipient !== recipient) {
        problems.push({ stateKey: sk, reason: 'malformed' });
        continue;
      }
      verifiedRevokes.push({
        ev: target,
        awardId,
        recipient,
        reason: typeof tc.reason === 'string' ? tc.reason.slice(0, 500) : undefined,
      });
    } else {
      problems.push({ stateKey: sk, reason: 'malformed' });
    }
  }

  // Sort revisions per badge
  const latestDefinitions = new Map<string, BadgeDefinition>();
  for (const [badgeId, revs] of definitionsByBadge) {
    revs.sort((a, b) => a.rev - b.rev);
    latestDefinitions.set(badgeId, revs[revs.length - 1]!);
  }

  // Collect responses (no anchor needed)
  const responses = timelineEvents.filter(
    (ev) => !ev.isRedacted && !ev.isUndecryptable && ev.type === BADGE_EVENT_TYPES.response,
  );

  // Process awards in Moment order
  verifiedAwards.sort((a, b) => compareMoment(a.ev, b.ev));

  const grants: BadgeGrant[] = [];

  for (const aw of verifiedAwards) {
    const pinnedDef = definitionByEventId.get(aw.definitionEventId);
    if (!pinnedDef || pinnedDef.badgeId !== aw.badgeId) {
      problems.push({ stateKey: `award:${aw.awardId}`, reason: 'unknownBadge' });
      continue;
    }

    const revs = definitionsByBadge.get(aw.badgeId) ?? [];
    const revsAsOfAward = revs.filter(
      (d) =>
        compareMoment(
          { originServerTs: d.timestamp, eventId: d.eventId },
          aw.ev,
        ) <= 0,
    );
    const latestAsOf = revsAsOfAward[revsAsOfAward.length - 1];
    if (!latestAsOf || latestAsOf.status !== 'active') {
      problems.push({ stateKey: `award:${aw.awardId}`, reason: 'archivedBadge' });
      continue;
    }

    for (const recipient of aw.recipients) {
      // Check if recipient already holds an active (pending or accepted) grant of this badge
      const alreadyActive = grants.some(
        (g) =>
          g.badgeId === aw.badgeId &&
          g.recipient === recipient &&
          (g.status === 'pending' || g.status === 'accepted'),
      );

      if (alreadyActive) {
        grants.push({
          awardEventId: aw.ev.eventId,
          awardId: aw.awardId,
          badgeId: aw.badgeId,
          definition: pinnedDef,
          issuer: aw.ev.sender,
          recipient,
          message: aw.message,
          issuedAt: aw.ev.originServerTs,
          status: 'duplicate',
        });
        continue;
      }

      type Step =
        | { kind: 'answer'; answer: 'accept' | 'decline'; ev: RawBadgeEvent }
        | { kind: 'revoke'; reason?: string; ev: RawBadgeEvent };

      const steps: Step[] = [];

      for (const r of responses) {
        if (r.sender !== recipient) continue;
        if (r.content.award !== aw.ev.eventId) continue;
        const rel = r.content['m.relates_to'] as Record<string, unknown> | undefined;
        if (rel?.event_id && rel.event_id !== aw.ev.eventId) continue;
        if (compareMoment(r, aw.ev) < 0) continue;
        if (r.content.answer === 'accept' || r.content.answer === 'decline') {
          steps.push({ kind: 'answer', answer: r.content.answer, ev: r });
        }
      }

      for (const rv of verifiedRevokes) {
        if (rv.awardId !== aw.awardId || rv.recipient !== recipient) continue;
        if (compareMoment(rv.ev, aw.ev) < 0) continue;
        steps.push({ kind: 'revoke', reason: rv.reason, ev: rv.ev });
      }

      steps.sort((a, b) => compareMoment(a.ev, b.ev));

      let status: BadgeGrantStatus = 'pending';
      let wasAcceptedBeforeRevoke: boolean | undefined;
      let revokeReason: string | undefined;

      for (const step of steps) {
        if (step.kind === 'answer' && status === 'pending') {
          status = step.answer === 'accept' ? 'accepted' : 'declined';
        } else if (step.kind === 'revoke' && (status === 'pending' || status === 'accepted')) {
          wasAcceptedBeforeRevoke = status === 'accepted';
          revokeReason = step.reason;
          status = 'revoked';
        }
      }

      grants.push({
        awardEventId: aw.ev.eventId,
        awardId: aw.awardId,
        badgeId: aw.badgeId,
        definition: pinnedDef,
        issuer: aw.ev.sender,
        recipient,
        message: aw.message,
        issuedAt: aw.ev.originServerTs,
        status,
        wasAcceptedBeforeRevoke,
        revokeReason,
      });
    }
  }

  return {
    roomId,
    definitions: latestDefinitions,
    grants,
    problems,
  };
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
