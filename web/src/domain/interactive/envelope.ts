import { compareUtf8 } from '../canonicalJson';
import { isValidMatrixEventId } from '../identifiers';
import { counts, type EventOrigin } from '../origin';
import { hasAtMost } from '../text';

export const INTERACTIVE_CONTENT_KEY = 'one.mbm.halo.interactive';
export const INTERACTIVE_UPDATE_EVENT_TYPE = 'one.mbm.halo.interactive.update';
export const INTERACTIVE_MAX_CONTENT_BYTES = 16 * 1024;
export const INTERACTIVE_MAX_EVENT_BYTES = 32 * 1024;

export type InteractiveRole = 'root' | 'update' | 'notifyUpdate';
export type FallbackReason = 'unknownKind' | 'newerVersion' | 'invalid';

export interface RawInteractiveMatrixEvent {
  eventId: string;
  type: string;
  sender: string;
  originServerTs: number;
  content: Record<string, unknown>;
  isRedacted?: boolean;
  /** Absent: proven, as in the shared vectors. What reads events from the SDK always says it. */
  origin?: EventOrigin;
}

export interface InteractiveEnvelope {
  kind: string;
  version: number;
  op?: string;
  opId?: string;
  data: Record<string, unknown>;
}

export interface DecodedInteractiveEvent {
  eventId: string;
  sender: string;
  originServerTs: number;
  role: InteractiveRole;
  relatesTo?: string;
  envelope: InteractiveEnvelope;
  fallbackBody: string;
  isRedacted: boolean;
  origin: EventOrigin;
}

const KIND_REGEX = /^[a-z0-9_]+\.[a-z0-9_]+$/;
const ITEM_ID_REGEX = /^[a-z0-9]{1,16}$/;
const DATE_YYYY_MM_DD_REGEX = /^(\d{4})-(\d{2})-(\d{2})$/;

export function isValidKind(kind: string): boolean {
  return kind.length <= 64 && KIND_REGEX.test(kind);
}

export function isValidItemId(id: string): boolean {
  return ITEM_ID_REGEX.test(id);
}

export function isValidIsoDate(dateStr: string): boolean {
  const m = DATE_YYYY_MM_DD_REGEX.exec(dateStr);
  if (!m) return false;
  const month = Number(m[2]);
  const day = Number(m[3]);
  return month >= 1 && month <= 12 && day >= 1 && day <= 31;
}

export function decodeInteractiveEvent(
  event: RawInteractiveMatrixEvent,
): DecodedInteractiveEvent | null {
  if (event.isRedacted) return null;
  const content = event.content;
  if (!content || typeof content !== 'object') return null;

  // Check content size limit (16 KiB)
  const serializedLen = new TextEncoder().encode(JSON.stringify(content)).byteLength;
  if (serializedLen > INTERACTIVE_MAX_CONTENT_BYTES) return null;

  const relates = content['m.relates_to'] as Record<string, unknown> | undefined;
  // Edits are never decoded as interactive events
  if (relates && relates.rel_type === 'm.replace') return null;

  const rawEnv = content[INTERACTIVE_CONTENT_KEY];
  if (!rawEnv || typeof rawEnv !== 'object' || Array.isArray(rawEnv)) return null;
  const envObj = rawEnv as Record<string, unknown>;

  const kind = typeof envObj.kind === 'string' ? envObj.kind : '';
  const version = typeof envObj.v === 'number' && Number.isInteger(envObj.v) ? envObj.v : 0;
  const data = envObj.data;
  if (!isValidKind(kind) || version < 1 || !data || typeof data !== 'object' || Array.isArray(data)) {
    return null;
  }

  const refEventId =
    relates && relates.rel_type === 'm.reference' && isValidMatrixEventId(relates.event_id)
      ? relates.event_id
      : undefined;

  // Of the wrong type is malformed, not missing: read as missing, an operation could pass for a root.
  const op = envObj.op ?? undefined;
  const opId = envObj.op_id ?? undefined;
  if ((op !== undefined && typeof op !== 'string') || (opId !== undefined && typeof opId !== 'string')) return null;

  let role: InteractiveRole;
  if (event.type === INTERACTIVE_UPDATE_EVENT_TYPE) {
    role = 'update';
  } else if (event.type === 'm.room.message') {
    const msgtype = typeof content.msgtype === 'string' ? content.msgtype : '';
    if (!refEventId && op === undefined) {
      if (msgtype !== 'm.text' && msgtype !== 'm.notice') return null;
      role = 'root';
    } else if (refEventId) {
      role = msgtype === 'm.notice' ? 'update' : 'notifyUpdate';
    } else {
      return null;
    }
  } else {
    return null;
  }

  if (role !== 'root') {
    if (!refEventId) return null;
    if (!op || op.length === 0) return null;
    if (!opId || !hasAtMost(opId, 64)) return null;
  }

  const fallbackBody = typeof content.body === 'string' ? content.body : '';

  return {
    eventId: event.eventId,
    sender: event.sender,
    originServerTs: event.originServerTs,
    role,
    relatesTo: refEventId,
    envelope: {
      kind,
      version,
      op,
      opId,
      data: data as Record<string, unknown>,
    },
    fallbackBody,
    isRedacted: Boolean(event.isRedacted),
    origin: event.origin ?? 'proven',
  };
}

/**
 * Deterministic operation ordering & deduplication matching HaloDomain `InteractiveReducer`.
 * 1. Filter operations matching root (eventID, kind, version, non-redacted, role != root) whose sender can be told: a forged copy
 *    must not take the place of the real one with the same op_id.
 * 2. Sort by (originServerTs ASC, eventId UTF-8 bytewise ASC).
 * 3. Deduplicate by op_id (first seen in total order wins).
 */
export function selectInteractiveOperations(
  root: DecodedInteractiveEvent,
  candidates: DecodedInteractiveEvent[],
): DecodedInteractiveEvent[] {
  const filtered = candidates.filter(
    (ev) =>
      ev.role !== 'root' &&
      !ev.isRedacted &&
      counts(ev.origin) &&
      ev.relatesTo === root.eventId &&
      ev.envelope.kind === root.envelope.kind &&
      ev.envelope.version === root.envelope.version &&
      typeof ev.envelope.op === 'string' &&
      typeof ev.envelope.opId === 'string',
  );

  filtered.sort((a, b) => {
    if (a.originServerTs !== b.originServerTs) {
      return a.originServerTs - b.originServerTs;
    }
    return compareUtf8(a.eventId, b.eventId);
  });

  const seenOpIds = new Set<string>();
  const deduped: DecodedInteractiveEvent[] = [];
  for (const op of filtered) {
    const id = op.envelope.opId!;
    if (seenOpIds.has(id)) continue;
    seenOpIds.add(id);
    deduped.push(op);
  }
  return deduped;
}

export function buildInteractiveRootContent(params: {
  kind: string;
  data: Record<string, unknown>;
  body: string;
  mentions?: string[];
}): Record<string, unknown> {
  const content: Record<string, unknown> = {
    msgtype: 'm.text',
    body: params.body,
    [INTERACTIVE_CONTENT_KEY]: {
      kind: params.kind,
      v: 1,
      data: params.data,
    },
  };
  if (params.mentions && params.mentions.length > 0) {
    content['m.mentions'] = { user_ids: params.mentions };
  }
  return content;
}

export function buildInteractiveUpdateContent(params: {
  kind: string;
  rootEventId: string;
  op: string;
  opId: string;
  data: Record<string, unknown>;
  notify?: { body: string; mentions?: string[] };
}): { eventType: string; content: Record<string, unknown> } {
  const base: Record<string, unknown> = {
    'm.relates_to': {
      rel_type: 'm.reference',
      event_id: params.rootEventId,
    },
    [INTERACTIVE_CONTENT_KEY]: {
      kind: params.kind,
      v: 1,
      op: params.op,
      op_id: params.opId,
      data: params.data,
    },
  };

  if (params.notify) {
    base.msgtype = 'm.text';
    base.body = params.notify.body;
    if (params.notify.mentions && params.notify.mentions.length > 0) {
      base['m.mentions'] = { user_ids: params.notify.mentions };
    }
    return { eventType: 'm.room.message', content: base };
  }

  return { eventType: INTERACTIVE_UPDATE_EVENT_TYPE, content: base };
}
