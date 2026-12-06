import {
  buildInteractiveRootContent,
  buildInteractiveUpdateContent,
  isValidMatrixUserId,
  selectInteractiveOperations,
  type DecodedInteractiveEvent,
} from './envelope';

export const CARD_KIND = 'give.card';

export type CardCategory =
  | 'experience'
  | 'gift'
  | 'service'
  | 'time'
  | 'privilege'
  | 'challenge'
  | 'mystery'
  | 'friendship';

export const CARD_CATEGORIES: readonly CardCategory[] = [
  'experience',
  'gift',
  'service',
  'time',
  'privilege',
  'challenge',
  'mystery',
  'friendship',
];

export type CardPhase =
  | 'issued'
  | 'accepted'
  | 'rejected'
  | 'cancelled'
  | 'redeemed'
  | 'fulfilled'
  | 'completed';

export type CardStatus = CardPhase | 'expired';

export type CardOpName =
  | 'accept'
  | 'reject'
  | 'cancel'
  | 'redeem'
  | 'fulfill'
  | 'confirm'
  | 'dispute';

export interface CardHistoryStep {
  op: CardOpName;
  sender: string;
  timestamp: number;
  note?: string;
}

export interface CardState {
  eventId: string;
  cardId: string;
  template: string;
  category: CardCategory;
  title: string;
  description?: string;
  art: { template: string; emoji?: string };
  issuer: string;
  recipient: string;
  issuedAt: number;
  expiresAt?: number;
  phase: CardPhase;
  history: CardHistoryStep[];
}

const CARD_ID_REGEX = /^[a-z0-9-]{8,64}$/;

export function computeCardStatus(card: Pick<CardState, 'phase' | 'expiresAt'>, nowMs: number): CardStatus {
  if (
    card.expiresAt !== undefined &&
    nowMs > card.expiresAt &&
    (card.phase === 'issued' || card.phase === 'accepted')
  ) {
    return 'expired';
  }
  return card.phase;
}

export function reduceCard(
  root: DecodedInteractiveEvent,
  candidates: DecodedInteractiveEvent[],
): CardState | null {
  if (root.envelope.kind !== CARD_KIND || root.envelope.version !== 1) return null;
  const data = root.envelope.data;

  const cardId = typeof data.card_id === 'string' ? data.card_id : '';
  const template = typeof data.template === 'string' ? data.template : '';
  const rawCategory = typeof data.category === 'string' ? data.category : '';
  const title = typeof data.title === 'string' ? data.title.trim() : '';
  const recipient = typeof data.recipient === 'string' ? data.recipient : '';

  if (
    !CARD_ID_REGEX.test(cardId) ||
    template.length < 1 ||
    template.length > 64 ||
    rawCategory.length < 1 ||
    rawCategory.length > 32 ||
    !title ||
    title.length > 80 ||
    !isValidMatrixUserId(recipient) ||
    recipient === root.sender
  ) {
    return null;
  }

  let description: string | undefined;
  if (typeof data.description === 'string') {
    const t = data.description.trim();
    if (t.length > 500) return null;
    if (t.length > 0) description = t;
  }

  let expiresAt: number | undefined;
  if (data.expires_at !== undefined && data.expires_at !== null) {
    if (typeof data.expires_at !== 'number' || !Number.isInteger(data.expires_at) || data.expires_at <= 0) {
      return null;
    }
    expiresAt = data.expires_at;
  }

  if (data.uses !== undefined && data.uses !== 1) {
    return null;
  }

  const rawArt = data.art as Record<string, unknown> | undefined;
  if (!rawArt || typeof rawArt !== 'object' || typeof rawArt.template !== 'string') return null;
  if (rawArt.template.length < 1 || rawArt.template.length > 64) return null;
  let artEmoji: string | undefined;
  if (typeof rawArt.emoji === 'string') {
    if (rawArt.emoji.length > 8) return null;
    artEmoji = rawArt.emoji;
  }

  const category: CardCategory = (CARD_CATEGORIES as readonly string[]).includes(rawCategory)
    ? (rawCategory as CardCategory)
    : 'gift';

  const issuer = root.sender;

  // Critical anti-spoofing rule: filter to issuer/recipient BEFORE op_id deduplication.
  const partyEvents = candidates.filter((ev) => ev.sender === issuer || ev.sender === recipient);
  const ops = selectInteractiveOperations(root, partyEvents);

  let phase: CardPhase = 'issued';
  const history: CardHistoryStep[] = [];

  for (const opEv of ops) {
    const op = opEv.envelope.op as CardOpName;
    const sender = opEv.sender;
    const ts = opEv.originServerTs;
    const rawNote = opEv.envelope.data.note;
    const note =
      typeof rawNote === 'string' && rawNote.trim().length > 0
        ? rawNote.trim().slice(0, 200)
        : undefined;

    const notExpired = expiresAt === undefined || ts <= expiresAt;
    let nextPhase: CardPhase | null = null;

    if (op === 'accept' && phase === 'issued' && sender === recipient && notExpired) {
      nextPhase = 'accepted';
    } else if (op === 'reject' && phase === 'issued' && sender === recipient) {
      nextPhase = 'rejected';
    } else if (op === 'cancel' && phase === 'issued' && sender === issuer) {
      nextPhase = 'cancelled';
    } else if (op === 'redeem' && phase === 'accepted' && sender === recipient && notExpired) {
      nextPhase = 'redeemed';
    } else if (op === 'fulfill' && phase === 'redeemed' && sender === issuer) {
      nextPhase = 'fulfilled';
    } else if (op === 'confirm' && phase === 'fulfilled' && sender === recipient) {
      nextPhase = 'completed';
    } else if (op === 'dispute' && phase === 'fulfilled' && sender === recipient) {
      nextPhase = 'redeemed';
    }

    if (nextPhase) {
      phase = nextPhase;
      history.push({ op, sender, timestamp: ts, note });
    }
  }

  return {
    eventId: root.eventId,
    cardId,
    template,
    category,
    title,
    description,
    art: { template: rawArt.template, emoji: artEmoji },
    issuer,
    recipient,
    issuedAt: root.originServerTs,
    expiresAt,
    phase,
    history,
  };
}

export function buildCardRootContent(params: {
  cardId: string;
  template: string;
  category: CardCategory;
  title: string;
  description?: string;
  emoji?: string;
  recipient: string;
  expiresAt?: number;
}): Record<string, unknown> {
  const data: Record<string, unknown> = {
    card_id: params.cardId,
    template: params.template,
    category: params.category,
    title: params.title.trim(),
    art: {
      template: params.template,
      ...(params.emoji ? { emoji: params.emoji } : {}),
    },
    recipient: params.recipient,
  };
  if (params.description?.trim()) data.description = params.description.trim();
  if (params.expiresAt) data.expires_at = params.expiresAt;

  return buildInteractiveRootContent({
    kind: CARD_KIND,
    data,
    body: `${params.emoji ?? '🎁'} Sent a Halo Card "${params.title.trim()}" to ${params.recipient}`,
    mentions: [params.recipient],
  });
}

export function buildCardOp(params: {
  rootEventId: string;
  op: CardOpName;
  opId: string;
  cardTitle: string;
  counterparty: string;
  note?: string;
}): { eventType: string; content: Record<string, unknown> } {
  const verbMap: Record<CardOpName, string> = {
    accept: 'accepted',
    reject: 'declined',
    cancel: 'cancelled',
    redeem: 'redeemed',
    fulfill: 'marked as fulfilled',
    confirm: 'confirmed completion of',
    dispute: 'requested follow-up on',
  };
  const body = `🎁 ${verbMap[params.op]} Halo Card "${params.cardTitle}"${params.note ? ` — ${params.note}` : ''}`;
  return buildInteractiveUpdateContent({
    kind: CARD_KIND,
    rootEventId: params.rootEventId,
    op: params.op,
    opId: params.opId,
    data: params.note?.trim() ? { note: params.note.trim().slice(0, 200) } : {},
    notify: {
      body,
      mentions: [params.counterparty],
    },
  });
}
