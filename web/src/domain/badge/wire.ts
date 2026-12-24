import { encodeCanonicalJsonBytes } from '../canonicalJson';
import { isValidMatrixEventId, isValidMatrixUserId } from '../identifiers';
import { hasAtMost } from '../text';
import {
  BADGE_MAX_CONTENT_BYTES,
  BADGE_PROTOCOL_VERSION,
  isValidBadgeIdentifier,
  isValidBadgeSymbol,
  normalizeBadgeMaterial,
  normalizeBadgeShape,
  type BadgeTemplateArtwork,
} from './protocol';

/**
 * Strict decoding of badge events, the same as iOS `HaloBadgeWire` (docs/badge/DESIGN.md §3). Null means malformed: nothing is
 * repaired, because a client that repaired an event would show a badge that the others refuse.
 */

type Json = Record<string, unknown>;

export type BadgeAnchorTarget =
  | { kind: 'definition'; badgeId: string; rev: number }
  | { kind: 'award'; awardId: string }
  | { kind: 'revoke'; awardId: string; recipient: string };

export interface BadgeDefinitionContent {
  badgeId: string;
  rev: number;
  status: 'active' | 'archived';
  name: string;
  description: string;
  artwork: BadgeTemplateArtwork;
}

export interface BadgeAwardContent {
  awardId: string;
  badgeId: string;
  definitionEventId: string;
  recipients: string[];
  message?: string;
}

export interface BadgeRevokeContent {
  awardEventId: string;
  awardId: string;
  recipient: string;
  reason?: string;
}

export interface BadgeResponseContent {
  awardEventId: string;
  answer: 'accept' | 'decline';
}

function asObject(value: unknown): Json | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value) ? (value as Json) : null;
}

function isIdentifier(value: unknown): value is string {
  return typeof value === 'string' && isValidBadgeIdentifier(value);
}

function isPositiveInteger(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= 1;
}

/** Unlike in the interactive messages, null is not the same as left out. */
function isTextOrMissing(value: unknown, characters: number): value is string | undefined {
  return value === undefined || (typeof value === 'string' && hasAtMost(value, characters));
}

function isReadable(content: Json): boolean {
  if (content.v !== BADGE_PROTOCOL_VERSION) return false;
  try {
    return encodeCanonicalJsonBytes(content).length <= BADGE_MAX_CONTENT_BYTES;
  } catch {
    return false;
  }
}

/** What an anchor's state key says it is about; null for a key Halo doesn't write. */
export function parseBadgeAnchorKey(stateKey: string): BadgeAnchorTarget | null {
  const [kind, id, ...others] = stateKey.split(':');
  if (!isIdentifier(id)) return null;
  // A user ID has colons of its own.
  const rest = others.join(':');
  if (kind === 'def') {
    const rev = Number(rest);
    return isPositiveInteger(rev) && String(rev) === rest ? { kind: 'definition', badgeId: id, rev } : null;
  }
  if (kind === 'award') return others.length === 0 ? { kind: 'award', awardId: id } : null;
  if (kind === 'revoke') return isValidMatrixUserId(rest) ? { kind: 'revoke', awardId: id, recipient: rest } : null;
  return null;
}

/** The event an anchor vouches for; null when an overwrite blanked it or a newer version wrote it. */
export function decodeBadgeAnchor(content: Json): { eventId: string; hash: string } | null {
  const { v, event_id: eventId, hash } = content;
  if (v !== BADGE_PROTOCOL_VERSION || !isValidMatrixEventId(eventId)) return null;
  return typeof hash === 'string' && /^[0-9a-f]{64}$/.test(hash) ? { eventId, hash } : null;
}

/** Unknown shapes and materials become a gold medal, so artwork from a newer client still shows as a badge. */
function decodeTemplate(value: unknown): BadgeTemplateArtwork | null {
  const template = asObject(value);
  if (!template || typeof template.symbol !== 'string' || !isValidBadgeSymbol(template.symbol)) return null;
  return {
    shape: normalizeBadgeShape(template.shape),
    material: normalizeBadgeMaterial(template.material),
    symbol: template.symbol,
  };
}

/** The medal the artwork sits in: the template itself, or the picture's frame. */
function decodeArtwork(value: unknown): BadgeTemplateArtwork | null {
  const artwork = asObject(value);
  if (!artwork) return null;
  if (artwork.template !== undefined) return decodeTemplate(artwork.template);
  const image = asObject(artwork.image);
  if (!image || !isPositiveInteger(image.w) || !isPositiveInteger(image.h)) return null;
  const file = asObject(image.file);
  const url = file ? file.url : image.url;
  return typeof url === 'string' && url.startsWith('mxc://') ? decodeTemplate(image.frame) : null;
}

export function decodeBadgeDefinition(content: Json): BadgeDefinitionContent | null {
  const { badge_id: badgeId, rev, status, name, description, salt } = content;
  const artwork = decodeArtwork(content.artwork);
  if (
    !isReadable(content) ||
    !isIdentifier(badgeId) ||
    !isPositiveInteger(rev) ||
    (status !== 'active' && status !== 'archived') ||
    typeof name !== 'string' ||
    name.length === 0 ||
    name.trim() !== name ||
    !hasAtMost(name, 48) ||
    typeof description !== 'string' ||
    !hasAtMost(description, 500) ||
    !artwork ||
    !isIdentifier(salt)
  ) {
    return null;
  }
  return { badgeId, rev, status, name, description, artwork };
}

export function decodeBadgeAward(content: Json): BadgeAwardContent | null {
  const { award_id: awardId, badge_id: badgeId, definition, recipients, message, salt } = content;
  if (
    !isReadable(content) ||
    !isIdentifier(awardId) ||
    !isIdentifier(badgeId) ||
    !isValidMatrixEventId(definition) ||
    !Array.isArray(recipients) ||
    recipients.length < 1 ||
    recipients.length > 50 ||
    !recipients.every(isValidMatrixUserId) ||
    new Set(recipients).size !== recipients.length ||
    !isTextOrMissing(message, 1000) ||
    !isIdentifier(salt)
  ) {
    return null;
  }
  return { awardId, badgeId, definitionEventId: definition, recipients, message };
}

/** The award an event relates to must be the one it names, when there is a relation. */
function agreesWithRelation(content: Json, award: string): boolean {
  const related = asObject(content['m.relates_to'])?.event_id;
  return related === undefined || related === award;
}

export function decodeBadgeRevoke(content: Json): BadgeRevokeContent | null {
  const { award, award_id: awardId, recipient, reason, salt } = content;
  if (
    !isReadable(content) ||
    !isValidMatrixEventId(award) ||
    !agreesWithRelation(content, award) ||
    !isIdentifier(awardId) ||
    !isValidMatrixUserId(recipient) ||
    !isTextOrMissing(reason, 500) ||
    !isIdentifier(salt)
  ) {
    return null;
  }
  return { awardEventId: award, awardId, recipient, reason };
}

export function decodeBadgeResponse(content: Json): BadgeResponseContent | null {
  const { award, answer, op_id: opId } = content;
  if (!isReadable(content) || !isValidMatrixEventId(award) || !agreesWithRelation(content, award)) return null;
  if ((answer !== 'accept' && answer !== 'decline') || !isIdentifier(opId)) return null;
  return { awardEventId: award, answer };
}
