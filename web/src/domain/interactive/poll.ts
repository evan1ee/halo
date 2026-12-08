import { compareUtf8 } from '../canonicalJson';

/**
 * Standard Matrix MSC3381 Polls (`m.poll.start`, `m.poll.response`, `m.poll.end`)
 * with `org.matrix.msc3381.poll.*` fallback support for full interoperability with Halo iOS & Element.
 */

export const POLL_START_TYPES = ['m.poll.start', 'org.matrix.msc3381.poll.start'] as const;
export const POLL_RESPONSE_TYPES = ['m.poll.response', 'org.matrix.msc3381.poll.response'] as const;
export const POLL_END_TYPES = ['m.poll.end', 'org.matrix.msc3381.poll.end'] as const;

export interface PollAnswer {
  id: string;
  text: string;
}

export interface PollState {
  eventId: string;
  creator: string;
  question: string;
  kind: 'disclosed' | 'undisclosed';
  maxSelections: number;
  answers: PollAnswer[];
  votesByUser: Map<string, string[]>;
  voteCounts: Map<string, number>;
  totalVoters: number;
  ended: boolean;
  endedAt?: number;
}

export interface RawPollEvent {
  eventId: string;
  type: string;
  sender: string;
  originServerTs: number;
  content: Record<string, unknown>;
  isRedacted?: boolean;
}

function extractText(obj: unknown): string {
  if (typeof obj === 'string') return obj;
  if (!obj || typeof obj !== 'object') return '';
  const rec = obj as Record<string, unknown>;
  if (typeof rec['m.text'] === 'string') return rec['m.text'];
  if (typeof rec['org.matrix.msc1767.text'] === 'string') return rec['org.matrix.msc1767.text'];
  if (typeof rec.body === 'string') return rec.body;
  return '';
}

export function isPollStartEvent(type: string): boolean {
  return (POLL_START_TYPES as readonly string[]).includes(type);
}

export function isPollResponseEvent(type: string): boolean {
  return (POLL_RESPONSE_TYPES as readonly string[]).includes(type);
}

export function isPollEndEvent(type: string): boolean {
  return (POLL_END_TYPES as readonly string[]).includes(type);
}

export function reducePoll(startEvent: RawPollEvent, relatedEvents: RawPollEvent[]): PollState | null {
  if (startEvent.isRedacted || !isPollStartEvent(startEvent.type)) return null;
  const pollBlock =
    (startEvent.content['m.poll'] as Record<string, unknown> | undefined) ??
    (startEvent.content['org.matrix.msc3381.poll.start'] as Record<string, unknown> | undefined);
  if (!pollBlock || typeof pollBlock !== 'object') return null;

  const question = extractText(pollBlock.question).trim();
  if (!question) return null;

  const rawKind = typeof pollBlock.kind === 'string' ? pollBlock.kind : 'm.poll.disclosed';
  const kind: 'disclosed' | 'undisclosed' =
    rawKind.includes('undisclosed') ? 'undisclosed' : 'disclosed';

  const maxSelections =
    typeof pollBlock.max_selections === 'number' && pollBlock.max_selections >= 1
      ? Math.floor(pollBlock.max_selections)
      : 1;

  const rawAnswers = Array.isArray(pollBlock.answers) ? pollBlock.answers : [];
  const answers: PollAnswer[] = [];
  const validIds = new Set<string>();
  for (const a of rawAnswers) {
    if (!a || typeof a !== 'object') continue;
    const rec = a as Record<string, unknown>;
    const id = typeof rec.id === 'string' ? rec.id : '';
    const text = extractText(rec).trim();
    if (!id || !text || validIds.has(id)) continue;
    validIds.add(id);
    answers.push({ id, text });
  }
  if (answers.length < 2) return null;

  const relevant = relatedEvents
    .filter((ev) => {
      if (ev.isRedacted) return false;
      const rel = ev.content['m.relates_to'] as Record<string, unknown> | undefined;
      return rel?.rel_type === 'm.reference' && rel?.event_id === startEvent.eventId;
    })
    .sort((a, b) => a.originServerTs - b.originServerTs || compareUtf8(a.eventId, b.eventId));

  let ended = false;
  let endedAt: number | undefined;
  for (const ev of relevant) {
    if (isPollEndEvent(ev.type) && ev.sender === startEvent.sender) {
      ended = true;
      endedAt = ev.originServerTs;
      break;
    }
  }

  const votesByUser = new Map<string, string[]>();
  for (const ev of relevant) {
    if (!isPollResponseEvent(ev.type)) continue;
    if (ended && endedAt !== undefined && ev.originServerTs > endedAt) continue;
    const resp =
      (ev.content['m.poll'] as Record<string, unknown> | undefined) ??
      (ev.content['org.matrix.msc3381.poll.response'] as Record<string, unknown> | undefined);
    const rawIds = Array.isArray(resp?.answers) ? resp.answers : [];
    const chosen: string[] = [];
    for (const id of rawIds) {
      if (typeof id === 'string' && validIds.has(id) && !chosen.includes(id)) {
        chosen.push(id);
        if (chosen.length >= maxSelections) break;
      }
    }
    if (chosen.length === 0) {
      votesByUser.delete(ev.sender);
    } else {
      votesByUser.set(ev.sender, chosen);
    }
  }

  const voteCounts = new Map<string, number>();
  for (const a of answers) voteCounts.set(a.id, 0);
  for (const chosen of votesByUser.values()) {
    for (const id of chosen) {
      voteCounts.set(id, (voteCounts.get(id) ?? 0) + 1);
    }
  }

  return {
    eventId: startEvent.eventId,
    creator: startEvent.sender,
    question,
    kind,
    maxSelections,
    answers,
    votesByUser,
    voteCounts,
    totalVoters: votesByUser.size,
    ended,
    endedAt,
  };
}

export function buildPollStartContent(params: {
  question: string;
  answers: Array<{ id: string; text: string }>;
  kind?: 'disclosed' | 'undisclosed';
  maxSelections?: number;
}): { eventType: string; content: Record<string, unknown> } {
  const kindStr =
    params.kind === 'undisclosed' ? 'org.matrix.msc3381.poll.undisclosed' : 'org.matrix.msc3381.poll.disclosed';
  const maxSel = Math.max(1, Math.min(params.answers.length, params.maxSelections ?? 1));
  const fallback = [
    `📊 ${params.question.trim()}`,
    ...params.answers.map((a, idx) => `${idx + 1}. ${a.text.trim()}`),
  ].join('\n');

  const pollPayload = {
    question: {
      'm.text': params.question.trim(),
      'org.matrix.msc1767.text': params.question.trim(),
    },
    kind: kindStr,
    max_selections: maxSel,
    answers: params.answers.map((a) => ({
      id: a.id,
      'm.text': a.text.trim(),
      'org.matrix.msc1767.text': a.text.trim(),
    })),
  };

  return {
    eventType: 'org.matrix.msc3381.poll.start',
    content: {
      'org.matrix.msc3381.poll.start': pollPayload,
      'm.poll': pollPayload,
      'org.matrix.msc1767.text': fallback,
      'm.text': fallback,
    },
  };
}

export function buildPollResponseContent(
  pollEventId: string,
  answerIds: string[],
): { eventType: string; content: Record<string, unknown> } {
  return {
    eventType: 'org.matrix.msc3381.poll.response',
    content: {
      'm.relates_to': {
        rel_type: 'm.reference',
        event_id: pollEventId,
      },
      'org.matrix.msc3381.poll.response': {
        answers: answerIds,
      },
      'm.poll': {
        answers: answerIds,
      },
    },
  };
}

export function buildPollEndContent(
  pollEventId: string,
  summaryText: string,
): { eventType: string; content: Record<string, unknown> } {
  return {
    eventType: 'org.matrix.msc3381.poll.end',
    content: {
      'm.relates_to': {
        rel_type: 'm.reference',
        event_id: pollEventId,
      },
      'org.matrix.msc3381.poll.end': {},
      'm.poll': {},
      'org.matrix.msc1767.text': summaryText,
      'm.text': summaryText,
    },
  };
}
