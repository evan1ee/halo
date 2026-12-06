import { describe, expect, it } from 'vitest';
import {
  buildCoinGenesisContent,
  buildCoinIntentContent,
  buildCoinSettlementContent,
  COIN_EVENT_TYPES,
  computeCoinEntryHash,
} from '../coin/protocol';
import { reduceCoinLedger, type RawCoinEvent } from '../coin/reducer';

describe('Halo Coin (HCP v1) Reducer', () => {
  const roomId = '!coin:halo.localhost';

  it('walks encrypted chain, pins coordinator device, settles mint and transfer intents', async () => {
    const genesisContent = buildCoinGenesisContent({
      currency: { code: 'HALO', name: 'Halo Coin', decimals: 2 },
      coordinator: { user: '@issuer:s', device: 'DEV_A' },
      supplyCap: 10_000,
    });
    const genesisHash = await computeCoinEntryHash({
      roomId,
      sender: '@issuer:s',
      eventType: COIN_EVENT_TYPES.config,
      content: genesisContent,
    });

    const mintContent = buildCoinSettlementContent({
      genesisEventId: '$gen',
      seq: 1,
      prev: genesisHash,
      epoch: 0,
      op: 'mint',
      fields: { to: '@alice:s', amount: 500 },
    });
    const mintHash = await computeCoinEntryHash({
      roomId,
      sender: '@issuer:s',
      eventType: COIN_EVENT_TYPES.settlement,
      content: mintContent,
      ledgerGenesisId: '$gen',
    });

    const intentContent = buildCoinIntentContent({
      genesisEventId: '$gen',
      opId: 'tx-1',
      action: 'transfer',
      to: '@bob:s',
      amount: 200,
    });

    const settleTransfer = buildCoinSettlementContent({
      genesisEventId: '$gen',
      seq: 2,
      prev: mintHash,
      epoch: 0,
      op: 'transfer',
      fields: { intent: '$int1', from: '@alice:s', to: '@bob:s', amount: 200 },
    });

    const events: RawCoinEvent[] = [
      {
        eventId: '$gen',
        roomId,
        type: COIN_EVENT_TYPES.config,
        sender: '@issuer:s',
        senderDevice: 'DEV_A',
        originServerTs: 1000,
        content: genesisContent,
        isEncrypted: true,
      },
      {
        eventId: '$s1',
        roomId,
        type: COIN_EVENT_TYPES.settlement,
        sender: '@issuer:s',
        senderDevice: 'DEV_A',
        originServerTs: 1001,
        content: mintContent,
        isEncrypted: true,
      },
      {
        eventId: '$int1',
        roomId,
        type: COIN_EVENT_TYPES.intent,
        sender: '@alice:s',
        senderDevice: 'ALICE_DEV',
        originServerTs: 1002,
        content: intentContent,
        isEncrypted: true,
      },
      {
        eventId: '$s2',
        roomId,
        type: COIN_EVENT_TYPES.settlement,
        sender: '@issuer:s',
        senderDevice: 'DEV_A',
        originServerTs: 1003,
        content: settleTransfer,
        isEncrypted: true,
      },
    ];

    const state = (await reduceCoinLedger(roomId, events))!;
    expect(state.status).toBe('complete');
    expect(state.supply).toBe(500);
    expect(state.balances.get('@alice:s')).toBe(300);
    expect(state.balances.get('@bob:s')).toBe(200);
    expect(state.head.seq).toBe(2);
    expect(state.pendingIntents).toHaveLength(0);
  });

  it('freezes ledger on unresolved fork at same prev hash', async () => {
    const genesisContent = buildCoinGenesisContent({
      currency: { code: 'HALO', name: 'Halo Coin', decimals: 2 },
      coordinator: { user: '@issuer:s', device: 'DEV_A' },
    });
    const genesisHash = await computeCoinEntryHash({
      roomId,
      sender: '@issuer:s',
      eventType: COIN_EVENT_TYPES.config,
      content: genesisContent,
    });

    const branch1 = buildCoinSettlementContent({
      genesisEventId: '$gen',
      seq: 1,
      prev: genesisHash,
      epoch: 0,
      op: 'mint',
      fields: { to: '@alice:s', amount: 100 },
    });
    const branch2 = buildCoinSettlementContent({
      genesisEventId: '$gen',
      seq: 1,
      prev: genesisHash,
      epoch: 0,
      op: 'mint',
      fields: { to: '@bob:s', amount: 200 },
    });

    const state = (await reduceCoinLedger(roomId, [
      {
        eventId: '$gen',
        roomId,
        type: COIN_EVENT_TYPES.config,
        sender: '@issuer:s',
        senderDevice: 'DEV_A',
        originServerTs: 1000,
        content: genesisContent,
        isEncrypted: true,
      },
      {
        eventId: '$b1',
        roomId,
        type: COIN_EVENT_TYPES.settlement,
        sender: '@issuer:s',
        senderDevice: 'DEV_A',
        originServerTs: 1001,
        content: branch1,
        isEncrypted: true,
      },
      {
        eventId: '$b2',
        roomId,
        type: COIN_EVENT_TYPES.settlement,
        sender: '@issuer:s',
        senderDevice: 'DEV_A',
        originServerTs: 1002,
        content: branch2,
        isEncrypted: true,
      },
    ]))!;

    expect(state.status).toBe('frozen');
    expect(state.forkPoint?.seq).toBe(0);
  });
});
