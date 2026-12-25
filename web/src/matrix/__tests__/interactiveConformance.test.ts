import { describe, expect, it } from 'vitest';
import vectors from '../../../../docs/conformance/interactive_v1.json';
import type { EventOrigin } from '@/domain/origin';
import { computeCardStatus } from '@/domain/interactive/card';
import { decodeInteractiveEvent } from '@/domain/interactive/envelope';
import { reduceInteractive, type InteractiveState } from '../timeline';

interface InteractiveVector {
  name: string;
  events: Array<{
    eventID: string;
    sender: string;
    timestamp: number;
    type: string;
    content: Record<string, unknown>;
    redacted?: boolean;
    origin?: EventOrigin;
  }>;
  expected: Record<string, unknown>;
}

/** The state in the words of the vectors, which iOS writes. */
function summary({ kind, state }: InteractiveState): unknown {
  switch (kind) {
    case 'dice':
      return { kind, sides: state.sides, values: state.values };
    case 'list': {
      const { title, mode, creator, closed, items } = state;
      return { kind, title, mode, creator, closed, items };
    }
    case 'ledger':
      return {
        kind,
        title: state.title,
        currency: state.currency,
        creator: state.creator,
        entries: state.entries.map((entry) => ({
          id: entry.kind === 'expense' ? `e:${entry.id}` : `s:${entry.id}`,
          text: entry.kind === 'expense' ? entry.description : `${entry.from} > ${entry.to}`,
          amount: entry.amountMinor,
          addedBy: entry.addedBy,
          voided: entry.voided,
        })),
        balances: Object.fromEntries(state.balances),
        transfers: state.transfers.map((transfer) => `${transfer.from} > ${transfer.to} ${transfer.amountMinor}`),
      };
    case 'wheel':
      return {
        kind,
        title: state.title,
        description: state.description,
        maxPlays: state.maxPlays,
        creator: state.creator,
        items: state.items,
        spins: state.spins.map((spin) => ({
          eventID: spin.eventId,
          user: spin.sender,
          item: spin.winningItem.id,
          offset: Math.round(spin.offset * 1_000_000),
          opID: spin.opId,
        })),
        rejected: [...state.rejectedOpIds].sort(),
      };
    case 'card':
      return {
        kind,
        cardID: state.cardId,
        template: state.template,
        category: state.category,
        title: state.title,
        description: state.description,
        artTemplate: state.art.template,
        emoji: state.art.emoji,
        issuer: state.issuer,
        recipient: state.recipient,
        issuedAt: state.issuedAt,
        expiresAt: state.expiresAt,
        phase: state.phase,
        statusAfterExpiry: state.expiresAt === undefined ? undefined : computeCardStatus(state, state.expiresAt + 1),
        history: state.history,
      };
    case 'coinNotice': {
      const { ledger, seq, hash, from, to, amount, code, decimals } = state;
      return { kind, ledger, seq, hash, from, to, amount, code, decimals };
    }
    case 'effect':
      return undefined;
  }
}

// iOS writes and checks the same file in InteractiveConformanceTests.
describe('Interactive message conformance (shared with iOS)', () => {
  it.each((vectors as unknown as InteractiveVector[]).map((vector) => [vector.name, vector] as const))('%s', async (_name, vector) => {
    const events = vector.events.flatMap(
      (event) =>
        decodeInteractiveEvent({
          eventId: event.eventID,
          type: event.type,
          sender: event.sender,
          originServerTs: event.timestamp,
          content: event.content,
          isRedacted: event.redacted,
          origin: event.origin,
        }) ?? [],
    );
    const states = await reduceInteractive(events);
    expect(Object.fromEntries([...states].map(([eventId, state]) => [eventId, summary(state)]))).toEqual(vector.expected);
  });
});
