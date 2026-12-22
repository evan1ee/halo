import { describe, expect, it } from 'vitest';
import { decodeInteractiveEvent, type RawInteractiveMatrixEvent } from '../interactive/envelope';
import { buildDiceRootContent, decodeDice } from '../interactive/dice';
import { buildEffectRootContent, decodeEffect } from '../interactive/effect';
import { buildListOp, buildListRootContent, reduceList } from '../interactive/list';
import { buildLedgerOp, buildLedgerRootContent, reduceLedger } from '../interactive/ledger';
import { buildCoinFlipRootContent, buildWheelRootContent, buildWheelSpinOp, computeWheelDraw, reduceWheel } from '../interactive/wheel';
import { buildCardOp, buildCardRootContent, computeCardStatus, reduceCard } from '../interactive/card';
import { buildPollEndContent, buildPollResponseContent, buildPollStartContent, reducePoll } from '../interactive/poll';

function mkEv(
  eventId: string,
  sender: string,
  originServerTs: number,
  type: string,
  content: Record<string, unknown>,
): RawInteractiveMatrixEvent {
  return { eventId, sender, originServerTs, type, content };
}

describe('IMP v1 Interactive Modules', () => {
  it('play.dice decodes and validates bounds', () => {
    const raw = mkEv('$d1', '@alice:s', 1000, 'm.room.message', buildDiceRootContent(20, [17, 4]));
    const decoded = decodeInteractiveEvent(raw)!;
    const state = decodeDice(decoded)!;
    expect(state.sides).toBe(20);
    expect(state.values).toEqual([17, 4]);
    expect(state.total).toBe(21);
  });

  it('express.effect derives deterministic FNV-1a seed when omitted', () => {
    const raw = mkEv('$eff1', '@alice:s', 1000, 'm.room.message', buildEffectRootContent({ effectId: 'firework_burst', text: 'Congrats!' }));
    const decoded = decodeInteractiveEvent(raw)!;
    const state = decodeEffect(decoded)!;
    expect(state.effect.id).toBe('firework_burst');
    expect(state.presentation).toBe('fullScreen');
    expect(state.intensity).toBe(2);
    expect(state.seed).toBeGreaterThan(0n);
  });

  it('organize.list enforces tombstones, permissions, and close/reopen', () => {
    const rootRaw = mkEv(
      '$list1',
      '@alice:s',
      1000,
      'm.room.message',
      buildListRootContent({
        title: 'Trip Packing',
        mode: 'todo',
        items: [{ id: 'item01', text: 'Passport' }],
      }),
    );
    const root = decodeInteractiveEvent(rootRaw)!;

    const addOp = buildListOp({
      rootEventId: '$list1',
      op: 'item.add',
      opId: 'op-add-1',
      data: { item: { id: 'item02', text: 'Charger' } },
    });
    const checkOp = buildListOp({
      rootEventId: '$list1',
      op: 'item.check',
      opId: 'op-chk-1',
      data: { item: 'item01', checked: true },
    });
    const removeByNonCreator = buildListOp({
      rootEventId: '$list1',
      op: 'item.remove',
      opId: 'op-rem-bad',
      data: { item: 'item01' },
    });
    const removeByCreator = buildListOp({
      rootEventId: '$list1',
      op: 'item.remove',
      opId: 'op-rem-ok',
      data: { item: 'item02' },
    });
    const reuseTombstone = buildListOp({
      rootEventId: '$list1',
      op: 'item.add',
      opId: 'op-reuse',
      data: { item: { id: 'item02', text: 'Reused ID' } },
    });

    const ops = [
      mkEv('$op1', '@bob:s', 1001, addOp.eventType, addOp.content),
      mkEv('$op2', '@bob:s', 1002, checkOp.eventType, checkOp.content),
      mkEv('$op3', '@bob:s', 1003, removeByNonCreator.eventType, removeByNonCreator.content),
      mkEv('$op4', '@bob:s', 1004, removeByCreator.eventType, removeByCreator.content),
      mkEv('$op5', '@alice:s', 1005, reuseTombstone.eventType, reuseTombstone.content),
    ].map((e) => decodeInteractiveEvent(e)!);

    const state = reduceList(root, ops)!;
    expect(state.items).toHaveLength(1);
    expect(state.items[0]!.id).toBe('item01');
    expect(state.items[0]!.checked).toBe(true);
    expect(state.items[0]!.checkedBy).toBe('@bob:s');
    expect(state.usedIds.has('item02')).toBe(true);
  });

  it('manage.ledger splits remainders deterministically and computes minimal settleUp', () => {
    const root = decodeInteractiveEvent(
      mkEv('$led1', '@alice:s', 1000, 'm.room.message', buildLedgerRootContent('Dinner', 'USD')),
    )!;
    const exp = buildLedgerOp({
      rootEventId: '$led1',
      op: 'expense.add',
      opId: 'exp-1',
      data: {
        expense: {
          id: 'e00001',
          payer: '@alice:s',
          amount_minor: 1000,
          description: 'Pizza',
          split: { type: 'equal', between: ['@alice:s', '@bob:s', '@carol:s'] },
        },
      },
    });
    const ops = [decodeInteractiveEvent(mkEv('$e1', '@alice:s', 1001, exp.eventType, exp.content))!];
    const state = reduceLedger(root, ops)!;
    // 1000 / 3 = 333 rem 1 -> @alice:s gets 334, @bob:s 333, @carol:s 333
    // @alice:s paid 1000 -> +666; @bob:s -333; @carol:s -333
    expect(state.balances.get('@alice:s')).toBe(666);
    expect(state.balances.get('@bob:s')).toBe(-333);
    expect(state.balances.get('@carol:s')).toBe(-333);
    expect(state.transfers).toEqual([
      { from: '@bob:s', to: '@alice:s', amountMinor: 333 },
      { from: '@carol:s', to: '@alice:s', amountMinor: 333 },
    ]);
  });

  it('play.wheel computes deterministic SHA-256 draw and enforces max_plays', async () => {
    const root = decodeInteractiveEvent(
      mkEv(
        '$wheel1',
        '@alice:s',
        1000,
        'm.room.message',
        buildWheelRootContent({
          title: 'Lunch',
          items: [
            { id: 'opt001', label: 'Ramen', weight: 1 },
            { id: 'opt002', label: 'Sushi', weight: 2 },
          ],
          maxPlays: 1,
        }),
      ),
    )!;
    const s1 = buildWheelSpinOp('$wheel1', 'spin-1');
    const s2 = buildWheelSpinOp('$wheel1', 'spin-2');
    const ops = [
      decodeInteractiveEvent(mkEv('$sp1', '@bob:s', 1001, s1.eventType, s1.content))!,
      decodeInteractiveEvent(mkEv('$sp2', '@bob:s', 1002, s2.eventType, s2.content))!,
    ];

    const state = (await reduceWheel(root, ops))!;
    expect(state.spins).toHaveLength(1);
    expect(state.rejectedOpIds.has('spin-2')).toBe(true);

    // Verify draw reproducibility
    const again = await computeWheelDraw('$wheel1', '$sp1', state.items);
    expect(again.winningItem.id).toBe(state.spins[0]!.winningItem.id);
    expect(again.offset).toBeCloseTo(state.spins[0]!.offset, 12);

    // Coin flip preset produces valid 2-slice wheel
    const coinFlipRoot = decodeInteractiveEvent(
      mkEv('$cf1', '@alice:s', 1000, 'm.room.message', buildCoinFlipRootContent()),
    )!;
    const coinFlip = (await reduceWheel(coinFlipRoot, []))!;
    expect(coinFlip.items.map((i) => i.label)).toEqual(['Heads', 'Tails']);
  });

  it('give.card blocks third-party op_id spoofing and enforces lifecycle + expiry', () => {
    const root = decodeInteractiveEvent(
      mkEv(
        '$card1',
        '@alice:s',
        1000,
        'm.room.message',
        buildCardRootContent({
          cardId: '12345678-1234-1234-1234-123456789abc',
          template: 'coffee',
          category: 'treat' as never, // unknown degrades to 'gift'
          title: 'Free Coffee',
          recipient: '@bob:s',
          expiresAt: 5000,
        }),
      ),
    )!;

    const spoof = buildCardOp({
      rootEventId: '$card1',
      op: 'accept',
      opId: 'same-op-id',
      cardTitle: 'Free Coffee',
      counterparty: '@alice:s',
    });
    const realAccept = buildCardOp({
      rootEventId: '$card1',
      op: 'accept',
      opId: 'same-op-id',
      cardTitle: 'Free Coffee',
      counterparty: '@alice:s',
    });
    const redeem = buildCardOp({
      rootEventId: '$card1',
      op: 'redeem',
      opId: 'op-redeem',
      cardTitle: 'Free Coffee',
      counterparty: '@alice:s',
    });
    const fulfill = buildCardOp({
      rootEventId: '$card1',
      op: 'fulfill',
      opId: 'op-fulfill',
      cardTitle: 'Free Coffee',
      counterparty: '@bob:s',
    });
    const confirm = buildCardOp({
      rootEventId: '$card1',
      op: 'confirm',
      opId: 'op-confirm',
      cardTitle: 'Free Coffee',
      counterparty: '@alice:s',
    });

    const ops = [
      // Eve tries to spoof earlier timestamp with same op_id
      decodeInteractiveEvent(mkEv('$spoof', '@eve:s', 1001, spoof.eventType, spoof.content))!,
      decodeInteractiveEvent(mkEv('$acc', '@bob:s', 1002, realAccept.eventType, realAccept.content))!,
      decodeInteractiveEvent(mkEv('$red', '@bob:s', 2000, redeem.eventType, redeem.content))!,
      decodeInteractiveEvent(mkEv('$ful', '@alice:s', 6000, fulfill.eventType, fulfill.content))!,
      decodeInteractiveEvent(mkEv('$con', '@bob:s', 7000, confirm.eventType, confirm.content))!,
    ];

    const state = reduceCard(root, ops)!;
    expect(state.category).toBe('gift');
    expect(state.phase).toBe('completed');
    // Redemption started before expiry (2000 <= 5000), so completion after expiry is valid
    expect(computeCardStatus(state, 9000)).toBe('completed');
  });

  it('MSC3381 poll reduces votes, respects maxSelections, and stops at poll.end', () => {
    const start = buildPollStartContent({
      question: 'Best lunch?',
      answers: [
        { id: 'a1', text: 'Tacos' },
        { id: 'a2', text: 'Burgers' },
      ],
    });
    const v1 = buildPollResponseContent('$poll1', ['a1']);
    const v2 = buildPollResponseContent('$poll1', ['a2']);
    const end = buildPollEndContent('$poll1', 'Poll ended');
    const lateVote = buildPollResponseContent('$poll1', ['a1']);

    const state = reducePoll(
      { eventId: '$poll1', type: start.eventType, sender: '@alice:s', originServerTs: 1000, content: start.content },
      [
        { eventId: '$v1', type: v1.eventType, sender: '@bob:s', originServerTs: 1001, content: v1.content },
        { eventId: '$v2', type: v2.eventType, sender: '@bob:s', originServerTs: 1002, content: v2.content },
        { eventId: '$end', type: end.eventType, sender: '@alice:s', originServerTs: 1005, content: end.content },
        { eventId: '$v3', type: lateVote.eventType, sender: '@carol:s', originServerTs: 1006, content: lateVote.content },
      ],
    )!;

    expect(state.ended).toBe(true);
    expect(state.totalVoters).toBe(1);
    expect(state.voteCounts.get('a1')).toBe(0);
    expect(state.voteCounts.get('a2')).toBe(1);
  });
});
