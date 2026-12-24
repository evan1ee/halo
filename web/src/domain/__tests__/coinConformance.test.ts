import { describe, expect, it } from 'vitest';
import vectors from '../../../../docs/coin/conformance/coin_reducer_v1.json';
import { reduceCoinLedger, type CoinLedgerState, type RawCoinEvent } from '../coin/reducer';

type VectorEvent = (typeof vectors)[number]['genesis'] & { type?: string; relatesTo?: string; senderDevice?: string; content?: string; unproven?: boolean };

function rawEvent(event: VectorEvent): RawCoinEvent {
  return {
    eventId: event.eventID,
    roomId: event.room,
    type: event.type,
    sender: event.sender,
    senderDevice: event.senderDevice,
    originServerTs: event.timestamp,
    relatesTo: event.relatesTo,
    state: event.state as RawCoinEvent['state'],
    unproven: event.unproven,
    content: event.content ? (JSON.parse(event.content) as Record<string, unknown>) : {},
  };
}

function position(at: CoinLedgerState['head'] | undefined) {
  return at && { seq: at.seq, hash: at.hash, eventID: at.eventId };
}

/** The state in the words of the vectors, which iOS writes. */
function summary(state: CoinLedgerState) {
  return {
    status: state.status,
    currencyName: state.currency.name,
    supplyCap: state.supplyCap,
    coordinatorUser: state.coordinator.user,
    coordinatorDevice: state.coordinator.device,
    epoch: state.epoch,
    supply: state.supply,
    balances: Object.fromEntries(state.balances),
    head: position(state.head),
    history: state.entries.map((entry) => entry.operation.op),
    pendingIntents: state.pendingIntents.map((intent) => intent.eventId),
    issues: state.issues.map((issue) => `${issue.eventId} ${issue.reason}`),
    forkPoint: position(state.forkPoint),
  };
}

// The same committed vectors iOS writes and checks in CoinConformanceTests: one protocol, two reducers.
describe('Coin conformance (shared with iOS)', () => {
  it.each(vectors.map((vector) => [vector.name, vector] as const))('%s', async (_name, vector) => {
    const events = (vector.events as VectorEvent[]).map(rawEvent);
    const state = await reduceCoinLedger(rawEvent(vector.genesis), events);
    expect(state ? summary(state) : undefined).toEqual(vector.expected);
  });
});
