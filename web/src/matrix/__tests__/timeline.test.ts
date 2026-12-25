import { EventStatus, MatrixEvent } from 'matrix-js-sdk';
import { describe, expect, it } from 'vitest';
import {
  collectTimeline,
  isShown,
  normaliseEvent,
  previewOf,
  reduceInteractive,
  toTimelineItem,
  type TimelineEvent,
  type TimelineItem,
} from '../timeline';

const ALICE = '@alice:halo.test';
const BOB = '@bob:halo.test';

function event(eventId: string, patch: Partial<TimelineEvent> = {}): TimelineEvent {
  return {
    eventId,
    type: 'm.room.message',
    sender: BOB,
    senderName: 'Bob',
    originServerTs: 1000,
    content: { msgtype: 'm.text', body: `text of ${eventId}` },
    isRedacted: false,
    isEncrypted: true,
    isDecryptionFailure: false,
    sendStatus: 'confirmed',
    origin: 'proven',
    ...patch,
  };
}

function edit(eventId: string, target: string, body: string, patch: Partial<TimelineEvent> = {}): TimelineEvent {
  return event(eventId, {
    content: {
      msgtype: 'm.text',
      body: `* ${body}`,
      'm.new_content': { msgtype: 'm.text', body },
      'm.relates_to': { rel_type: 'm.replace', event_id: target },
    },
    ...patch,
  });
}

function reaction(eventId: string, target: string, key: string, sender: string): TimelineEvent {
  return event(eventId, {
    type: 'm.reaction',
    sender,
    content: { 'm.relates_to': { rel_type: 'm.annotation', event_id: target, key } },
  });
}

async function rows(events: TimelineEvent[]): Promise<TimelineItem[]> {
  const collected = collectTimeline(events, ALICE);
  const interactive = await reduceInteractive(collected.interactive);
  const member = (userId: string) => (userId === BOB ? { name: 'Bobby', avatarMxc: 'mxc://halo.test/bob' } : null);
  return events.filter(isShown).map((shown) => toTimelineItem(shown, { collected, interactive, myUserId: ALICE, member }));
}

describe('normaliseEvent', () => {
  /** An event as the SDK gives it after decryption: the relation is only on the encrypted event. */
  function decrypted(clear: Record<string, unknown>, relation: Record<string, unknown>): MatrixEvent {
    const sdkEvent = new MatrixEvent({
      event_id: '$e',
      room_id: '!r:halo.test',
      sender: BOB,
      type: 'm.room.encrypted',
      origin_server_ts: 5,
      content: { algorithm: 'm.megolm.v1.aes-sha2', ciphertext: 'x', 'm.relates_to': relation },
    });
    Object.assign(sdkEvent, { clearEvent: { type: 'm.room.message', content: clear } });
    return sdkEvent;
  }

  it('reads the relation from the encrypted event when the decrypted content has none', () => {
    const relation = { rel_type: 'm.replace', event_id: '$1' };
    const read = normaliseEvent(decrypted({ body: '* new' }, relation))!;
    expect(read).toMatchObject({ eventId: '$e', type: 'm.room.message', sender: BOB, originServerTs: 5, isEncrypted: true });
    expect(read.content).toEqual({ body: '* new', 'm.relates_to': relation });
    expect(isShown(read)).toBe(false);
  });

  it('prefers the relation that was encrypted', () => {
    const inner = { rel_type: 'm.replace', event_id: '$inner' };
    expect(normaliseEvent(decrypted({ body: 'x', 'm.relates_to': inner }, { event_id: '$outer' }))!.content['m.relates_to']).toEqual(inner);
  });

  it('tells whether a message was sent, and leaves out one without an ID', () => {
    const sent = new MatrixEvent({ event_id: '$1', type: 'm.room.message', sender: ALICE, content: {} });
    expect(normaliseEvent(sent)!.sendStatus).toBe('confirmed');
    for (const [status, expected] of [
      [EventStatus.SENDING, 'sending'],
      [EventStatus.QUEUED, 'sending'],
      [EventStatus.NOT_SENT, 'failed'],
    ] as const) {
      sent.status = status;
      expect(normaliseEvent(sent)!.sendStatus).toBe(expected);
    }
    expect(normaliseEvent(new MatrixEvent({ type: 'm.room.message', content: {} }))).toBeNull();
  });
});

describe('timeline rows', () => {
  it('shows the newest edit in place of the message, and never as a message', async () => {
    const [row, ...rest] = await rows([event('$1'), edit('$2', '$1', 'second'), edit('$3', '$1', 'third')]);
    expect(rest).toEqual([]);
    expect(row).toMatchObject({ eventId: '$1', body: 'third', isEdited: true });
  });

  it("ignores another person's edit", async () => {
    const shown = await rows([event('$1'), edit('$2', '$1', 'forged', { sender: ALICE })]);
    expect(shown).toHaveLength(1);
    expect(shown[0]).toMatchObject({ body: 'text of $1', isEdited: false });
  });

  it('keeps a deleted message deleted, with nothing of its edit', async () => {
    const withPicture = edit('$2', '$1', 'picture');
    withPicture.content['m.new_content'] = { msgtype: 'm.image', body: 'picture', url: 'mxc://halo.test/picture' };
    const [row] = await rows([event('$1', { isRedacted: true, content: {} }), withPicture]);
    expect(row).toMatchObject({ body: 'Message deleted', isEdited: false, isRedacted: true });
    expect(row!.media).toBeUndefined();
  });

  it('survives an edit without new content', async () => {
    const broken = edit('$2', '$1', 'x');
    broken.content['m.new_content'] = null;
    expect((await rows([event('$1'), broken]))[0]!.body).toBe('text of $1');
  });

  it('shows what a message replies to, when that is loaded', async () => {
    const reply = (id: string, target: string) =>
      event(id, { sender: ALICE, content: { msgtype: 'm.text', body: 'reply', 'm.relates_to': { 'm.in_reply_to': { event_id: target } } } });
    const [, loaded, missing] = await rows([event('$1'), reply('$2', '$1'), reply('$3', '$gone')]);
    expect(loaded).toMatchObject({ replyToEventId: '$1', replyPreview: { sender: 'Bob', body: 'text of $1' }, isOwn: true });
    expect(missing).toMatchObject({ replyToEventId: '$gone', replyPreview: undefined });
  });

  it('counts each person once per reaction and remembers mine', async () => {
    const [row] = await rows([
      event('$1'),
      reaction('$2', '$1', '👍', BOB),
      reaction('$3', '$1', '👍', BOB),
      reaction('$4', '$1', '👍', ALICE),
      reaction('$5', '$1', '🎉', BOB),
      { ...reaction('$6', '$1', '😡', BOB), isRedacted: true },
    ]);
    expect(row!.reactions).toEqual([
      { key: '👍', count: 2, senders: [BOB, ALICE], myEventId: '$4' },
      { key: '🎉', count: 1, senders: [BOB] },
    ]);
  });

  describe('what counts only from a sender that can be told', () => {
    const interactive = (kind: string, data: Record<string, unknown>, extra: Record<string, unknown> = {}) => ({
      msgtype: 'm.text', body: 'fallback', 'one.mbm.halo.interactive': { kind, v: 1, data, ...extra.envelope as object }, ...(extra.relation ? { 'm.relates_to': extra.relation } : {}),
    });
    const list = interactive('organize.list', { title: 'Shopping', mode: 'checklist', items: [{ id: 'milk', text: 'Milk' }] });
    const life = (steps: number) => ({
      msgtype: 'one.mbm.halo.life.activity', body: `${steps} steps`,
      'one.mbm.halo.life': {
        v: 1, signal: 'activity', snapshot_id: 'snapshot-00001', revision: 1, created_at: '2026-07-18T20:00:00Z', timezone: 'Europe/Berlin', day: '2026-07-18',
        activity: { start: '2026-07-17T22:00:00Z', end: '2026-07-18T20:00:00Z', steps },
      },
    });

    it('is only text without one', async () => {
      const items = await rows([event('$list', { content: list, origin: 'unproven' }), event('$life', { content: life(9000), origin: 'unproven' })]);
      expect(items).toMatchObject([
        { body: 'fallback', interactive: undefined, isUnproven: true },
        { body: '9000 steps', lifeShare: undefined, isUnproven: true },
      ]);
      const proven = await rows([event('$list', { content: list }), event('$life', { content: life(9000) })]);
      expect(proven).toMatchObject([{ interactive: { kind: 'list' }, isUnproven: false }, { lifeShare: { activity: { steps: 9000 } }, isUnproven: false }]);
    });

    it('says so of a step that shows as a message too', async () => {
      const step = interactive('organize.list', { item: 'milk' }, { envelope: { op: 'item.assign', op_id: 'op-1' }, relation: { rel_type: 'm.reference', event_id: '$list' } });
      const [, doubtful] = await rows([event('$list', { content: list }), event('$step', { content: step, origin: 'unproven' })]);
      expect(doubtful!.isUnproven).toBe(true);
    });

    it('has nothing to say about dice and messages', async () => {
      const dice = interactive('play.dice', { sides: 6, values: [3] });
      const items = await rows([event('$dice', { content: dice, origin: 'unproven' }), event('$text', { origin: 'unproven' })]);
      expect(items).toMatchObject([{ interactive: { kind: 'dice' }, isUnproven: false }, { isUnproven: false }]);
    });

    it("never takes a snapshot's numbers from an edit", async () => {
      const changed = event('$edit', { content: { ...life(1), 'm.new_content': life(1), 'm.relates_to': { rel_type: 'm.replace', event_id: '$life' } } });
      const [item] = await rows([event('$life', { content: life(9000) }), changed]);
      expect(item!.lifeShare?.activity?.steps).toBe(9000);
    });
  });

  it('says what it cannot show', async () => {
    const [undecryptable, noText] = await rows([event('$1', { isDecryptionFailure: true }), event('$2', { content: {} })]);
    expect(undecryptable!.body).toBe('Unable to decrypt message — waiting for keys');
    expect(noText!.body).toBe('');
  });

  it("uses the sender's name in the room now, or the ID of someone unknown", async () => {
    const [known, unknown] = await rows([event('$1'), event('$2', { sender: '@gone:halo.test' })]);
    expect(known).toMatchObject({ senderName: 'Bobby', senderAvatarMxc: 'mxc://halo.test/bob' });
    expect(unknown).toMatchObject({ senderName: '@gone:halo.test', senderAvatarMxc: null });
  });

  it('keeps badge events for the badge screen and shows only messages and polls', async () => {
    const events = [
      event('$badge', { type: 'one.mbm.halo.badge.award', isDecryptionFailure: true }),
      event('$coin', { type: 'one.mbm.halo.coin.settlement' }),
      event('$state', { type: 'm.room.member' }),
      event('$poll', { type: 'org.matrix.msc3381.poll.start', content: { 'org.matrix.msc3381.poll.start': { question: { 'org.matrix.msc1767.text': 'Lunch?' }, answers: [] } } }),
    ];
    expect(collectTimeline(events, ALICE).badges.map(({ eventId }) => eventId)).toEqual(['$badge']);
    expect((await rows(events)).map(({ eventId }) => eventId)).toEqual(['$poll']);
  });
});

describe('previewOf', () => {
  const message = (id: string, content: Record<string, unknown>, type = 'm.room.message') =>
    new MatrixEvent({ event_id: id, room_id: '!r:halo.test', sender: BOB, type, origin_server_ts: 7, content });

  it('is the newest message or poll, not an edit or a reaction', () => {
    const events = [
      message('$1', { body: 'hello' }),
      message('$2', { body: '* hi', 'm.relates_to': { rel_type: 'm.replace', event_id: '$1' } }),
      message('$3', { 'm.relates_to': { rel_type: 'm.annotation', event_id: '$1', key: '👍' } }, 'm.reaction'),
    ];
    expect(previewOf(events)).toEqual({ ts: 7, body: 'hello', sender: BOB });
    events.push(message('$4', { 'm.poll': { question: { 'm.text': 'Lunch?' } } }, 'm.poll.start'));
    expect(previewOf(events)?.body).toBe('📊 Lunch?');
    expect(previewOf([])).toBeNull();
  });
});
