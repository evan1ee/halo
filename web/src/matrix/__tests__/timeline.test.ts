import { EventStatus, MatrixEvent } from 'matrix-js-sdk';
import { describe, expect, it } from 'vitest';
import { buildListOp, buildListRootContent } from '@/domain/interactive/list';
import { buildPollEndContent, buildPollResponseContent, buildPollStartContent } from '@/domain/interactive/poll';
import {
  collectThreadItems,
  collectTimeline,
  isShown,
  latestThreadEventId,
  normaliseEvent,
  previewOf,
  reduceInteractive,
  stickerName,
  toTimelineItem,
  type TimelineEvent,
  type TimelineItem,
} from '../timeline';

const ALICE = '@alice:halo.test';
const BOB = '@bob:halo.test';

function event(eventId: string, patch: Partial<TimelineEvent> = {}): TimelineEvent {
  return {
    eventId,
    rowKey: eventId,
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

  it('keeps one row key for a sent message while its event id changes', () => {
    const wire = { room_id: '!r:halo.test', sender: ALICE, type: 'm.room.message', origin_server_ts: 5, content: { body: 'hi' } };
    const sent = new MatrixEvent({ ...wire, event_id: '~local' });
    sent.setTxnId('txn1');
    const before = normaliseEvent(sent)!;
    sent.handleRemoteEcho({ ...wire, event_id: '$server' });
    const after = normaliseEvent(sent)!;
    expect([before.eventId, after.eventId]).toEqual(['~local', '$server']);
    expect(after.rowKey).toBe(before.rowKey);
    expect(normaliseEvent(new MatrixEvent({ ...wire, event_id: '$other' }))!.rowKey).toBe('$other');
  });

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

  describe('stickers', () => {
    const sticker = (id: string, content: Record<string, unknown> = {}, patch: Partial<TimelineEvent> = {}) =>
      event(id, { type: 'm.sticker', content: { body: 'Happy cat', url: 'mxc://halo.test/cat', info: { mimetype: 'image/webp', size: 9 }, ...content }, ...patch });

    it('are rows with their picture, plain or encrypted', async () => {
      const file = {
        url: 'mxc://halo.test/cipher', v: 'v2', key: { alg: 'A256CTR', k: 'A'.repeat(43) }, iv: 'A'.repeat(22), hashes: { sha256: 'A'.repeat(43) },
      };
      const items = await rows([sticker('$1'), sticker('$2', { url: undefined, file }), sticker('$3', { file: { url: 'mxc://halo.test/x' } })]);
      expect(items).toMatchObject([
        { isSticker: true, body: 'Happy cat', media: { kind: 'plain', url: 'mxc://halo.test/cat' }, mediaMimetype: 'image/webp', mediaSize: 9 },
        { isSticker: true, media: { kind: 'encrypted' } },
        { isSticker: true, media: { kind: 'invalid' } },
      ]);
    });

    it('never have a picture from another address than the homeserver', async () => {
      const items = await rows([sticker('$1', { url: 'https://evil.example/track.png' }), sticker('$2', { url: 7, info: 'x', body: null })]);
      expect(items.map(({ media }) => media)).toEqual([undefined, undefined]);
      expect(items[1]!.body).toBe('');
    });

    it('show when deleted, and are not changed by an edit', async () => {
      const items = await rows([sticker('$1', {}, { isRedacted: true, content: {} }), sticker('$2'), edit('$3', '$2', 'text')]);
      expect(items).toMatchObject([{ body: 'Message deleted', isRedacted: true }, { body: 'Happy cat', isEdited: false }]);
    });

    it('have a name in a reply unless it is a generated one', async () => {
      const reply = (id: string, target: string) => event(id, { content: { msgtype: 'm.text', body: 'x', 'm.relates_to': { 'm.in_reply_to': { event_id: target } } } });
      const items = await rows([sticker('$1'), reply('$2', '$1'), sticker('$3', { body: '0b1c2d3e-4f50-6172-8394-a5b6c7d8e9f0.png' }), reply('$4', '$3')]);
      expect(items[1]!.replyPreview!.body).toBe('Sticker: Happy cat');
      expect(items[3]!.replyPreview!.body).toBe('Sticker');
      expect(stickerName('defaced.webp')).toBe('defaced');
    });
  });

  describe('formatted text', () => {
    const html = (formatted: unknown, extra: Record<string, unknown> = {}) => ({ msgtype: 'm.text', body: 'plain', format: 'org.matrix.custom.html', formatted_body: formatted, ...extra });

    it('comes from text messages in the standard format', async () => {
      const items = await rows([
        event('$1', { content: html('<b>x</b>') }),
        event('$2', { content: html('<b>x</b>', { msgtype: 'm.notice' }) }),
        event('$3', { content: html('<b>x</b>', { format: 'text/html' }) }),
        event('$4', { content: html({ evil: true }) }),
        event('$5', { content: html('<b>x</b>', { msgtype: 'm.image' }) }),
        event('$6', { content: html('<b>x</b>'), isDecryptionFailure: true }),
      ]);
      expect(items.map(({ formattedBody }) => formattedBody)).toEqual(['<b>x</b>', '<b>x</b>', undefined, undefined, undefined, undefined]);
    });

    it('is the one of the newest edit, never that of the text before it', async () => {
      const changed = edit('$2', '$1', 'new');
      const [plain] = await rows([event('$1', { content: html('<b>old</b>') }), changed]);
      expect(plain).toMatchObject({ body: 'new', formattedBody: undefined });
      changed.content['m.new_content'] = html('<i>new</i>');
      expect((await rows([event('$1'), changed]))[0]!.formattedBody).toBe('<i>new</i>');
    });
  });

  it('reads a shared place, and shows one it cannot read as text', async () => {
    const place = (id: string, geo_uri: unknown, body: string) => event(id, { content: { msgtype: 'm.location', body, geo_uri } });
    const items = await rows([place('$1', 'geo:48.137154,11.576124;u=12', 'Location: 48.137154, 11.576124'), place('$2', 'geo:999,0', 'Moon'), place('$3', undefined, '')]);
    expect(items[0]!.location).toEqual({ latitude: 48.137154, longitude: 11.576124, title: 'Current Location' });
    expect(items[1]).toMatchObject({ location: undefined, body: 'Moon' });
    expect(items[2]).toMatchObject({ location: undefined, body: 'Shared location' });
  });

  describe('threads', () => {
    const inThread = (id: string, root: unknown, patch: Partial<TimelineEvent> = {}, relation: Record<string, unknown> = {}) =>
      event(id, { ...patch, content: { msgtype: 'm.text', body: id, ...patch.content, 'm.relates_to': { rel_type: 'm.thread', event_id: root, ...relation } } });
    const repliesTo = async (events: TimelineEvent[]) => Object.fromEntries((await rows(events)).map(({ eventId, threadReplies }) => [eventId, threadReplies]));

    it('mark their replies and count them under the first message', async () => {
      const items = await rows([event('$a'), event('$b'), inThread('$a1', '$a'), inThread('$b1', '$b'), inThread('$a2', '$a'), event('$c')]);
      expect(items.map(({ threadRoot }) => threadRoot)).toEqual([undefined, undefined, '$a', '$b', '$a', undefined]);
      expect(items.map(({ threadReplies }) => threadReplies)).toEqual([2, 1, 0, 0, 0, 0]);
    });

    it('count stickers and polls, but nothing unsent, deleted or without a row', async () => {
      expect(await repliesTo([
        event('$a'),
        inThread('$sticker', '$a', { type: 'm.sticker' }),
        inThread('$sending', '$a', { sendStatus: 'sending' }),
        inThread('$failed', '$a', { sendStatus: 'failed' }),
        inThread('$deleted', '$a', { isRedacted: true }),
        inThread('$update', '$a', { type: 'one.mbm.halo.interactive.update' }),
        inThread('$coin', '$a', { type: 'one.mbm.halo.coin.transfer' }),
        inThread('$reaction', '$a', { type: 'm.reaction' }),
      ])).toMatchObject({ $a: 1 });
    });

    it('ignore a malformed relation', async () => {
      const [root, reply] = await rows([event('$a'), inThread('$1', { id: '$a' })]);
      expect(root!.threadReplies).toBe(0);
      expect(reply!.threadRoot).toBeUndefined();
    });

    it('quote only a message someone chose to reply to', async () => {
      const target = { 'm.in_reply_to': { event_id: '$a' } };
      const [, fallback, chosen] = await rows([event('$a'), inThread('$1', '$a', {}, { ...target, is_falling_back: true }), inThread('$2', '$a', {}, target)]);
      expect(fallback).toMatchObject({ replyToEventId: undefined, replyPreview: undefined, threadRoot: '$a' });
      expect(chosen!.replyPreview!.body).toBe('text of $a');
    });
  });

  describe('votes and card steps that failed to send', () => {
    const step = (eventId: string, { eventType: type, content }: { eventType: string; content: Record<string, unknown> }, sendStatus: TimelineItem['sendStatus']) =>
      event(eventId, { type, content, sendStatus });

    it("don't count in a poll or end it", async () => {
      const start = buildPollStartContent({ question: 'Lunch?', answers: [{ id: 'a', text: 'Ramen' }, { id: 'b', text: 'Curry' }], kind: 'disclosed', maxSelections: 1 });
      const poll = async (sendStatus: TimelineItem['sendStatus']) => {
        const [row] = await rows([
          step('$poll', start, 'confirmed'),
          step('$vote', buildPollResponseContent('$poll', ['a']), sendStatus),
          step('$end', buildPollEndContent('$poll', 'Poll ended'), sendStatus),
        ]);
        return { votes: row!.poll!.totalVoters, ended: row!.poll!.ended };
      };
      expect(await poll('failed')).toEqual({ votes: 0, ended: false });
      expect(await poll('confirmed')).toMatchObject({ ended: true });
    });

    it("don't change a list, and an unsent list still shows", async () => {
      const root = buildListRootContent({ title: 'Shopping', mode: 'checklist', items: [{ id: 'i1', text: 'Milk' }] });
      const check = buildListOp({ rootEventId: '$list', op: 'item.check', opId: '11111111-1111-4111-8111-111111111111', data: { item: 'i1', checked: true } });
      const isChecked = async (sendStatus: TimelineItem['sendStatus']) => {
        const [row] = await rows([event('$list', { content: root }), step('$check', check, sendStatus)]);
        return row!.interactive?.kind === 'list' && row!.interactive.state.items[0]!.checked;
      };
      expect(await isChecked('failed')).toBe(false);
      expect(await isChecked('confirmed')).toBe(true);
      const [unsent] = await rows([event('~list', { content: root, sendStatus: 'failed' })]);
      expect(unsent!.interactive?.kind).toBe('list');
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
    events.push(message('$5', { body: 'cat.png', url: 'mxc://halo.test/cat' }, 'm.sticker'));
    expect(previewOf(events)?.body).toBe('Sticker: cat');
    events.push(message('$6', { msgtype: 'm.location', body: 'Location: 1, 2', geo_uri: 'geo:1,2' }));
    expect(previewOf(events)?.body).toBe('📍 Location');
    expect(previewOf([])).toBeNull();
  });
});

describe('thread helpers', () => {
  it('collects root and chronological replies and picks latest confirmed event for fallback', async () => {
    const timeline = await rows([
      event('$root'),
      event('$unrelated'),
      event('$r1', { content: { msgtype: 'm.text', body: 'first', 'm.relates_to': { rel_type: 'm.thread', event_id: '$root' } } }),
      event('$r2', {
        sendStatus: 'sending',
        content: { msgtype: 'm.text', body: 'sending', 'm.relates_to': { rel_type: 'm.thread', event_id: '$root' } },
      }),
    ]);

    const { root, replies } = collectThreadItems(timeline, '$root');
    expect(root?.eventId).toBe('$root');
    expect(replies.map((r) => r.eventId)).toEqual(['$r1', '$r2']);
    expect(latestThreadEventId(replies, '$root')).toBe('$r1');
    expect(latestThreadEventId([], '$root')).toBe('$root');
  });
});
