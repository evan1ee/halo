import { EventStatus, type MatrixEvent } from 'matrix-js-sdk';
import { isBadgeTimelineEventType } from '@/domain/badge/protocol';
import { counts, type EventOrigin } from '@/domain/origin';
import { CARD_KIND, reduceCard, type CardState } from '@/domain/interactive/card';
import { COIN_NOTICE_KIND, decodeCoinNotice, type CoinNotice } from '@/domain/interactive/coinNotice';
import { DICE_KIND, decodeDice, type DiceState } from '@/domain/interactive/dice';
import { EFFECT_KIND, decodeEffect, type EffectState } from '@/domain/interactive/effect';
import { decodeInteractiveEvent, INTERACTIVE_CONTENT_KEY, type DecodedInteractiveEvent } from '@/domain/interactive/envelope';
import { LEDGER_KIND, reduceLedger, type LedgerState } from '@/domain/interactive/ledger';
import { LIST_KIND, reduceList, type ListState } from '@/domain/interactive/list';
import { isPollEndEvent, isPollResponseEvent, isPollStartEvent, reducePoll, type PollState } from '@/domain/interactive/poll';
import { WHEEL_KIND, reduceWheel, type WheelState } from '@/domain/interactive/wheel';
import { parseLocation, type SharedLocation } from '@/domain/location';
import { MATRIX_HTML_FORMAT } from '@/domain/richText';
import { decodeLifeShareResult, LIFESHARE_CONTENT_KEY, type LifeShareSnapshot } from '@/domain/lifeshare/codec';
import { mediaSource, type MediaSource } from './attachments';

/**
 * From a room's loaded events to what the timeline shows, in steps: `normaliseEvent` reads the SDK's events, and everything after
 * it works on plain values. The store decides when to run them.
 */

export interface TimelineReactionGroup {
  key: string;
  count: number;
  senders: string[];
  myEventId?: string;
}

export type InteractiveState =
  | { kind: 'dice'; state: DiceState }
  | { kind: 'effect'; state: EffectState }
  | { kind: 'list'; state: ListState }
  | { kind: 'ledger'; state: LedgerState }
  | { kind: 'wheel'; state: WheelState }
  | { kind: 'card'; state: CardState }
  | { kind: 'coinNotice'; state: CoinNotice };

export interface TimelineItem {
  eventId: string;
  /** Stays the same when a sent message trades its temporary id for the server's, so its row keeps an open menu. */
  rowKey: string;
  sender: string;
  senderName: string;
  senderAvatarMxc: string | null;
  timestamp: number;
  type: string;
  msgtype?: string;
  body: string;
  /** The sender's HTML, untouched. Only `parseRichText` may read it. */
  formattedBody?: string;
  isOwn: boolean;
  isRedacted: boolean;
  isEdited: boolean;
  isEncrypted: boolean;
  isDecryptionFailure: boolean;
  replyToEventId?: string;
  replyPreview?: { sender: string; body: string };
  media?: MediaSource;
  mediaFilename?: string;
  mediaMimetype?: string;
  mediaSize?: number;
  isSticker: boolean;
  location?: SharedLocation;
  /** The first message of the thread this one is a reply in. */
  threadRoot?: string;
  /** How many replies the thread this message started has. */
  threadReplies: number;
  reactions: TimelineReactionGroup[];
  sendStatus: 'confirmed' | 'sending' | 'failed';
  interactive?: InteractiveState;
  poll?: PollState;
  lifeShare?: LifeShareSnapshot;
  lifeShareSuperseded?: boolean;
  lifeShareNewerVersion?: boolean;
  /** A card, list, ledger, wheel or LifeShare message whose sender can't be told: only its text shows, with a line that says so. */
  isUnproven: boolean;
}

/** One loaded event, read from the SDK once. */
export interface TimelineEvent {
  eventId: string;
  rowKey: string;
  type: string;
  sender: string;
  /** As the sender was called when they sent it. */
  senderName: string;
  originServerTs: number;
  /** Decrypted, with its relation. */
  content: Record<string, unknown>;
  isRedacted: boolean;
  isEncrypted: boolean;
  isDecryptionFailure: boolean;
  sendStatus: TimelineItem['sendStatus'];
  /** Only asked for what `needsProof`; unproven until then. */
  origin: EventOrigin;
}

/** What others act on under its sender's name. Dice, effects, polls and Coin notices show no more than a message could say. */
const PROVEN_KINDS: ReadonlySet<string> = new Set([CARD_KIND, LIST_KIND, LEDGER_KIND, WHEEL_KIND]);

export function isProvenKind(kind: unknown): boolean {
  return typeof kind === 'string' && PROVEN_KINDS.has(kind);
}

/** Whether an event of this type and content counts only from a sender this device, or another person's, can tell. */
export function needsProof(type: string, content: Record<string, unknown>): boolean {
  return (
    isBadgeTimelineEventType(type) ||
    isProvenKind(asRecord(content[INTERACTIVE_CONTENT_KEY])?.kind) ||
    content[LIFESHARE_CONTENT_KEY] !== undefined
  );
}

export function normaliseEvent(event: MatrixEvent): TimelineEvent | null {
  const eventId = event.getId();
  if (!eventId) return null;
  const content = event.getContent() as Record<string, unknown>;
  // In an encrypted room the relation stays outside the ciphertext, where the homeserver can use it. The decrypted content of
  // some clients leaves it out, and so does the content the SDK gives for an edited message.
  const wireRelation = event.getWireContent()?.['m.relates_to'];
  const sender = event.getSender() ?? '';
  return {
    eventId,
    rowKey: event.getTxnId() ?? eventId,
    type: event.getType(),
    sender,
    senderName: event.sender?.name ?? sender,
    originServerTs: event.getTs() || 0,
    content: !content['m.relates_to'] && wireRelation ? { ...content, 'm.relates_to': wireRelation } : content,
    isRedacted: event.isRedacted(),
    isEncrypted: event.isEncrypted(),
    isDecryptionFailure: event.isDecryptionFailure(),
    sendStatus:
      event.status === EventStatus.SENDING || event.status === EventStatus.QUEUED
        ? 'sending'
        : event.status === EventStatus.NOT_SENT
          ? 'failed'
          : 'confirmed',
    origin: 'unproven',
  };
}

function asRecord(value: unknown): Record<string, unknown> | undefined {
  return value !== null && typeof value === 'object' && !Array.isArray(value) ? (value as Record<string, unknown>) : undefined;
}

function relationOf(event: TimelineEvent): Record<string, unknown> | undefined {
  return asRecord(event.content['m.relates_to']);
}

const STICKER_TYPE = 'm.sticker';

/** An edit belongs to the message it changes and is never a message of its own. */
export function isEdit(event: TimelineEvent): boolean {
  return event.type === 'm.room.message' && relationOf(event)?.rel_type === 'm.replace';
}

/** Whether the event is a row of its own; the others change a row, or belong to another screen. */
export function isShown(event: TimelineEvent): boolean {
  return (event.type === 'm.room.message' && !isEdit(event)) || event.type === STICKER_TYPE || isPollStartEvent(event.type);
}

function threadRootOf(event: TimelineEvent): string | undefined {
  const relation = relationOf(event);
  return relation?.rel_type === 'm.thread' && typeof relation.event_id === 'string' ? relation.event_id : undefined;
}

/** The message a person chose to reply to. A thread reply also names the message before it, for clients without threads. */
function repliedToBy(event: TimelineEvent): string | undefined {
  const relation = relationOf(event);
  if (relation?.rel_type === 'm.thread' && relation.is_falling_back === true) return undefined;
  const target = asRecord(relation?.['m.in_reply_to'])?.event_id;
  return typeof target === 'string' ? target : undefined;
}

export interface CollectedTimeline {
  events: TimelineEvent[];
  byId: Map<string, TimelineEvent>;
  /** Message to its newest edit. */
  edits: Map<string, TimelineEvent>;
  /** Message to its reactions, by key. */
  reactions: Map<string, Map<string, TimelineReactionGroup>>;
  /**
   * Message to how many replies its thread has: confirmed ones that show as a row, as on iOS. Older messages load from the newest
   * back, so when a message is loaded, all replies to it are.
   */
  threadReplies: Map<string, number>;
  interactive: DecodedInteractiveEvent[];
  polls: TimelineEvent[];
  badges: TimelineEvent[];
}

/** Sorts a room's events, oldest first, by what they do. */
export function collectTimeline(events: TimelineEvent[], myUserId: string): CollectedTimeline {
  const collected: CollectedTimeline = {
    events,
    byId: new Map(events.map((event) => [event.eventId, event])),
    edits: new Map(),
    reactions: new Map(),
    threadReplies: new Map(),
    interactive: [],
    polls: [],
    badges: [],
  };
  for (const event of events) {
    const relation = relationOf(event);
    const target = typeof relation?.event_id === 'string' ? relation.event_id : '';
    if (isEdit(event) && target && !event.isRedacted) {
      const original = collected.byId.get(target);
      // Only the author can change a message, and a deleted one stays deleted. A sticker or poll is no message to change.
      if (original?.sender === event.sender && original.type === event.type && !original.isRedacted) collected.edits.set(target, event);
      continue;
    }
    if (event.type === 'm.reaction' && !event.isRedacted && relation?.rel_type === 'm.annotation') {
      if (target && typeof relation.key === 'string' && relation.key) addReaction(collected.reactions, target, relation.key, event, myUserId);
      continue;
    }
    const threadRoot = threadRootOf(event);
    if (threadRoot && isShown(event) && !event.isRedacted && event.sendStatus === 'confirmed') {
      collected.threadReplies.set(threadRoot, (collected.threadReplies.get(threadRoot) ?? 0) + 1);
    }
    // A vote or a card's step that failed to send reached nobody, so the card doesn't show it as done. An unsent card itself stays.
    const isLost = event.sendStatus === 'failed';
    const interactive = decodeInteractiveEvent(event);
    if (interactive && !(isLost && interactive.role !== 'root')) collected.interactive.push(interactive);
    if (isPollStartEvent(event.type) || (!isLost && (isPollResponseEvent(event.type) || isPollEndEvent(event.type)))) collected.polls.push(event);
    if (isBadgeTimelineEventType(event.type)) collected.badges.push(event);
  }
  return collected;
}

function addReaction(
  reactions: CollectedTimeline['reactions'],
  target: string,
  key: string,
  event: TimelineEvent,
  myUserId: string,
): void {
  const byKey = reactions.get(target) ?? new Map<string, TimelineReactionGroup>();
  reactions.set(target, byKey);
  const group = byKey.get(key) ?? { key, count: 0, senders: [] };
  byKey.set(key, group);
  if (!group.senders.includes(event.sender)) group.senders.push(event.sender);
  group.count = group.senders.length;
  if (event.sender === myUserId) group.myEventId = event.eventId;
}

/** The current state of every interactive message, by its event. */
export async function reduceInteractive(events: DecodedInteractiveEvent[]): Promise<Map<string, InteractiveState>> {
  const states = new Map<string, InteractiveState>();
  for (const event of events) {
    if (event.role !== 'root') continue;
    const state = await reduceRoot(event, events);
    if (state) states.set(event.eventId, state);
  }
  return states;
}

async function reduceRoot(root: DecodedInteractiveEvent, events: DecodedInteractiveEvent[]): Promise<InteractiveState | null> {
  if (isProvenKind(root.envelope.kind) && !counts(root.origin)) return null;
  switch (root.envelope.kind) {
    case DICE_KIND: {
      const state = decodeDice(root);
      return state && { kind: 'dice', state };
    }
    case EFFECT_KIND: {
      const state = decodeEffect(root);
      return state && { kind: 'effect', state };
    }
    case LIST_KIND: {
      const state = reduceList(root, events);
      return state && { kind: 'list', state };
    }
    case LEDGER_KIND: {
      const state = reduceLedger(root, events);
      return state && { kind: 'ledger', state };
    }
    case WHEEL_KIND: {
      const state = await reduceWheel(root, events);
      return state && { kind: 'wheel', state };
    }
    case CARD_KIND: {
      const state = reduceCard(root, events);
      return state && { kind: 'card', state };
    }
    case COIN_NOTICE_KIND: {
      const state = decodeCoinNotice(root);
      return state && { kind: 'coinNotice', state };
    }
    default:
      return null;
  }
}

export interface TimelineContext {
  collected: CollectedTimeline;
  interactive: Map<string, InteractiveState>;
  myUserId: string;
  /** The sender's current name and picture in the room. */
  member: (userId: string) => { name: string; avatarMxc: string | null } | null;
}

export function toTimelineItem(event: TimelineEvent, { collected, interactive, myUserId, member }: TimelineContext): TimelineItem {
  const edit = collected.edits.get(event.eventId);
  const content = asRecord(edit?.content['m.new_content']) ?? event.content;
  const replyToEventId = repliedToBy(event);
  const repliedTo = replyToEventId ? collected.byId.get(replyToEventId) : undefined;
  const sender = member(event.sender);
  const info = asRecord(content.info);
  // Never from an edit: a snapshot doesn't change after it was shared (ADR-0029).
  const lifeResult = event.type === 'm.room.message' ? decodeLifeShareResult(event.content) : null;
  const lifeShare = lifeResult?.kind === 'snapshot' ? lifeResult.snapshot : null;
  const lifeShareNewerVersion = lifeResult?.kind === 'newerVersion';
  const isUnproven = !counts(event.origin) && (lifeShare !== null || collected.interactive.some(({ eventId, envelope }) => eventId === event.eventId && isProvenKind(envelope.kind)));
  const isReadable = !event.isRedacted && !event.isDecryptionFailure;
  const msgtype = typeof content.msgtype === 'string' ? content.msgtype : undefined;
  const body = bodyOf(event, content);
  return {
    eventId: event.eventId,
    rowKey: event.rowKey,
    sender: event.sender,
    senderName: sender?.name ?? event.sender,
    senderAvatarMxc: sender?.avatarMxc ?? null,
    timestamp: event.originServerTs,
    type: event.type,
    msgtype,
    body,
    formattedBody: isReadable ? formattedBodyOf(content) : undefined,
    isOwn: event.sender === myUserId,
    isRedacted: event.isRedacted,
    isEdited: edit !== undefined,
    isEncrypted: event.isEncrypted,
    isDecryptionFailure: event.isDecryptionFailure,
    replyToEventId,
    replyPreview: repliedTo && {
      sender: repliedTo.senderName,
      body: repliedTo.type === STICKER_TYPE ? stickerLabel(repliedTo) : typeof repliedTo.content.body === 'string' ? repliedTo.content.body : 'Message',
    },
    media: mediaSource(content),
    mediaFilename: typeof content.filename === 'string' ? content.filename : undefined,
    mediaMimetype: typeof info?.mimetype === 'string' ? info.mimetype : undefined,
    mediaSize: typeof info?.size === 'number' ? info.size : undefined,
    isSticker: event.type === STICKER_TYPE,
    location: isReadable && event.type === 'm.room.message' && msgtype === 'm.location' ? (parseLocation(content.geo_uri, typeof content.body === 'string' ? content.body : '') ?? undefined) : undefined,
    threadRoot: threadRootOf(event),
    threadReplies: collected.threadReplies.get(event.eventId) ?? 0,
    reactions: [...(collected.reactions.get(event.eventId)?.values() ?? [])],
    sendStatus: event.sendStatus,
    interactive: interactive.get(event.eventId),
    poll: isPollStartEvent(event.type) ? (reducePoll(event, collected.polls) ?? undefined) : undefined,
    lifeShare: isUnproven ? undefined : (lifeShare ?? undefined),
    lifeShareNewerVersion,
    isUnproven,
  };
}

function bodyOf(event: TimelineEvent, content: Record<string, unknown>): string {
  if (event.isRedacted) return 'Message deleted';
  if (event.isDecryptionFailure) return 'Unable to decrypt message — waiting for keys';
  const body = typeof content.body === 'string' ? content.body : '';
  // A place that can't be read still says what was sent.
  return !body && content.msgtype === 'm.location' ? 'Shared location' : body;
}

/** Only from messages that are text: a caption has no formatting on iOS either. */
function formattedBodyOf(content: Record<string, unknown>): string | undefined {
  if (!['m.text', 'm.notice', 'm.emote'].includes(content.msgtype as string)) return undefined;
  return content.format === MATRIX_HTML_FORMAT && typeof content.formatted_body === 'string' ? content.formatted_body : undefined;
}

function stickerLabel(event: TimelineEvent): string {
  const name = event.isRedacted ? null : stickerName(event.content.body);
  return name ? `Sticker: ${name}` : 'Sticker';
}

/** What someone called a sticker, or null for a file name nobody wrote. The same rule as iOS (`StickerName`). */
export function stickerName(body: unknown): string | null {
  const name = typeof body === 'string' ? body.trim().replace(/\.(png|webp|gif|jpe?g)$/i, '') : '';
  const isGenerated = /^[0-9a-f]{16,}$/i.test(name.replace(/[-_]/g, '')) && /\d/.test(name);
  return name && !isGenerated ? name : null;
}

/** The newest row's text for the room list, or null when none is loaded. */
export function previewOf(events: MatrixEvent[]): { ts: number; body: string; sender: string } | null {
  for (let index = events.length - 1; index >= 0; index -= 1) {
    const event = normaliseEvent(events[index]!);
    if (!event || !isShown(event)) continue;
    return { ts: event.originServerTs, body: previewBody(event), sender: event.senderName };
  }
  return null;
}

function previewBody(event: TimelineEvent): string {
  if (isPollStartEvent(event.type)) {
    const poll = asRecord(event.content['m.poll']) ?? asRecord(event.content['org.matrix.msc3381.poll.start']);
    const question = asRecord(poll?.question);
    const text = question?.['m.text'] ?? question?.['org.matrix.msc1767.text'];
    return `📊 ${typeof text === 'string' ? text : 'Poll'}`;
  }
  if (event.isRedacted) return 'Message deleted';
  if (event.type === STICKER_TYPE) return stickerLabel(event);
  if (event.content.msgtype === 'm.location') return '📍 Location';
  return typeof event.content.body === 'string' ? event.content.body : '';
}

/** Returns the root message and chronological replies belonging to one thread. */
export function collectThreadItems(
  timeline: TimelineItem[],
  rootEventId: string,
): { root: TimelineItem | null; replies: TimelineItem[] } {
  const root = timeline.find((item) => item.eventId === rootEventId) ?? null;
  const replies = timeline.filter((item) => item.threadRoot === rootEventId);
  return { root, replies };
}

/** The event ID to place in `m.in_reply_to` for a thread fallback: newest confirmed reply, else newest reply, else root. */
export function latestThreadEventId(replies: TimelineItem[], rootEventId: string): string {
  for (let i = replies.length - 1; i >= 0; i -= 1) {
    if (replies[i]!.sendStatus === 'confirmed') return replies[i]!.eventId;
  }
  return replies.at(-1)?.eventId ?? rootEventId;
}
