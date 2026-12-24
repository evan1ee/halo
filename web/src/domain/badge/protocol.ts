import { encodeCanonicalJsonBytes, sha256Hex } from '../canonicalJson';

/**
 * Halo Badge (Honors / Awards) — Wire constants, anchor keys, and salted canonical hashing.
 * Wire-compatible with HaloDomain/HaloBadge (ADR-0033).
 */

export const BADGE_PROTOCOL_VERSION = 1;
export const BADGE_MAX_CONTENT_BYTES = 32_768;

export const BADGE_EVENT_TYPES = {
  definition: 'one.mbm.halo.badge.definition',
  award: 'one.mbm.halo.badge.award',
  revoke: 'one.mbm.halo.badge.revoke',
  response: 'one.mbm.halo.badge.response',
  anchor: 'one.mbm.halo.badge.anchor',
  notifyKey: 'one.mbm.halo.badge.notify',
} as const;

const TIMELINE_EVENT_TYPES: ReadonlySet<string> = new Set([
  BADGE_EVENT_TYPES.definition,
  BADGE_EVENT_TYPES.award,
  BADGE_EVENT_TYPES.revoke,
  BADGE_EVENT_TYPES.response,
]);

/** A badge event in the timeline, not the anchor in the room state. */
export function isBadgeTimelineEventType(type: string): boolean {
  return TIMELINE_EVENT_TYPES.has(type);
}

export const BADGE_SHAPES = ['medal', 'shield', 'hexagon', 'rosette'] as const;
export type BadgeShape = (typeof BADGE_SHAPES)[number];

export const BADGE_MATERIALS = [
  'gold',
  'silver',
  'bronze',
  'rose_gold',
  'graphite',
  'enamel_ruby',
  'enamel_sapphire',
  'enamel_emerald',
  'enamel_amethyst',
] as const;
export type BadgeMaterial = (typeof BADGE_MATERIALS)[number];

export interface BadgeTemplateArtwork {
  shape: BadgeShape;
  material: BadgeMaterial;
  symbol: string;
}

const BADGE_ID_REGEX = /^[A-Za-z0-9_-]{8,64}$/;
const SYMBOL_REGEX = /^[a-z0-9.]{1,64}$/;

export function isValidBadgeIdentifier(id: string): boolean {
  return BADGE_ID_REGEX.test(id);
}

export function isValidBadgeSymbol(sym: string): boolean {
  return SYMBOL_REGEX.test(sym);
}

export function normalizeBadgeShape(raw: unknown): BadgeShape {
  return typeof raw === 'string' && (BADGE_SHAPES as readonly string[]).includes(raw)
    ? (raw as BadgeShape)
    : 'medal';
}

export function normalizeBadgeMaterial(raw: unknown): BadgeMaterial {
  return typeof raw === 'string' && (BADGE_MATERIALS as readonly string[]).includes(raw)
    ? (raw as BadgeMaterial)
    : 'gold';
}

export const BadgeAnchorKey = {
  definition: (badgeId: string, rev: number) => `def:${badgeId}:${rev}`,
  award: (awardId: string) => `award:${awardId}`,
  revoke: (awardId: string, recipient: string) => `revoke:${awardId}:${recipient}`,
};

export async function computeBadgeAnchorHash(params: {
  roomId: string;
  sender: string;
  eventType: string;
  content: Record<string, unknown>;
}): Promise<string> {
  const stripped: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(params.content)) {
    if (k !== 'm.relates_to' && v !== undefined) {
      stripped[k] = v;
    }
  }
  const obj = {
    content: stripped,
    room: params.roomId,
    sender: params.sender,
    type: params.eventType,
  };
  return sha256Hex(encodeCanonicalJsonBytes(obj));
}

export function buildBadgeAnchorContent(eventId: string, hash: string): Record<string, unknown> {
  return {
    v: BADGE_PROTOCOL_VERSION,
    event_id: eventId,
    hash,
  };
}

export function buildBadgeDefinitionContent(params: {
  badgeId: string;
  rev: number;
  status: 'active' | 'archived';
  name: string;
  description: string;
  artwork: BadgeTemplateArtwork;
  salt: string;
}): Record<string, unknown> {
  return {
    v: BADGE_PROTOCOL_VERSION,
    badge_id: params.badgeId,
    rev: params.rev,
    status: params.status,
    name: params.name.trim(),
    description: params.description.trim(),
    artwork: {
      template: {
        shape: params.artwork.shape,
        material: params.artwork.material,
        symbol: params.artwork.symbol,
      },
    },
    salt: params.salt,
  };
}

export function buildBadgeAwardContent(params: {
  awardId: string;
  badgeId: string;
  definitionEventId: string;
  recipients: string[];
  message?: string;
  salt: string;
}): Record<string, unknown> {
  const content: Record<string, unknown> = {
    v: BADGE_PROTOCOL_VERSION,
    award_id: params.awardId,
    badge_id: params.badgeId,
    definition: params.definitionEventId,
    recipients: params.recipients,
    salt: params.salt,
  };
  if (params.message?.trim()) {
    content.message = params.message.trim().slice(0, 1000);
  }
  return content;
}

export function buildBadgeResponseContent(params: {
  awardEventId: string;
  answer: 'accept' | 'decline';
  opId: string;
}): Record<string, unknown> {
  return {
    v: BADGE_PROTOCOL_VERSION,
    award: params.awardEventId,
    answer: params.answer,
    op_id: params.opId,
    'm.relates_to': {
      rel_type: 'm.reference',
      event_id: params.awardEventId,
    },
  };
}

export function buildBadgeRevokeContent(params: {
  awardEventId: string;
  awardId: string;
  recipient: string;
  reason?: string;
  salt: string;
}): Record<string, unknown> {
  const content: Record<string, unknown> = {
    v: BADGE_PROTOCOL_VERSION,
    award: params.awardEventId,
    award_id: params.awardId,
    recipient: params.recipient,
    salt: params.salt,
    'm.relates_to': {
      rel_type: 'm.reference',
      event_id: params.awardEventId,
    },
  };
  if (params.reason?.trim()) {
    content.reason = params.reason.trim().slice(0, 500);
  }
  return content;
}
