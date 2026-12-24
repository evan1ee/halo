import { describe, expect, it } from 'vitest';
import { verifyCoinNotice, type CoinNotice } from '../interactive/coinNotice';
import { parseCoinAmount } from '../coin/protocol';
import type { CoinLedgerState, CoinLedgerStatus } from '../coin/reducer';

const HASH = 'a'.repeat(64);

const notice: CoinNotice = {
  eventId: '$notice',
  sender: '@alice:s',
  ledger: '$genesis',
  seq: 1,
  hash: HASH,
  from: '@bob:s',
  to: '@carol:s',
  amount: 30,
  code: 'STAR',
  decimals: 0,
};

function ledger(status: CoinLedgerStatus, settledAmount: number | null): CoinLedgerState {
  const seq = settledAmount === null ? 0 : 1;
  return {
    roomId: '!room:s',
    genesisEventId: '$genesis',
    issuer: '@alice:s',
    currency: { code: 'STAR', name: 'Stars', decimals: 0 },
    coordinator: { user: '@alice:s', device: 'PHONE' },
    epoch: 0,
    head: { seq, hash: HASH, eventId: '$head' },
    supply: 100,
    balances: new Map(),
    entries:
      settledAmount === null
        ? []
        : [
            {
              eventId: '$head',
              hash: HASH,
              seq: 1,
              sender: '@alice:s',
              timestamp: 1,
              operation: { op: 'transfer', intent: '$intent', from: '@bob:s', to: '@carol:s', amount: settledAmount },
            },
          ],
    pendingIntents: [],
    status,
    issues: [],
    isHeldByUnprovenOnly: false,
  };
}

describe('Coin transfer notices', () => {
  it('are settled only by the same entry on the verified chain, whatever is missing after it', () => {
    expect(verifyCoinNotice(notice, ledger('complete', 30))).toBe('settled');
    expect(verifyCoinNotice(notice, ledger('incomplete', 30))).toBe('settled');
    expect(verifyCoinNotice(notice, ledger('complete', 31))).toBe('mismatch');
  });

  it("can't be judged while the entry isn't readable here", () => {
    expect(verifyCoinNotice(notice, null)).toBe('checking');
    expect(verifyCoinNotice(notice, ledger('rebuilding', null))).toBe('checking');
    expect(verifyCoinNotice(notice, ledger('incomplete', null))).toBe('unverifiable');
  });
});

describe('Coin amounts', () => {
  it('are read exactly, in the smallest unit', () => {
    expect(parseCoinAmount('12.5', 2)).toBe(1250);
    expect(parseCoinAmount('1.1', 6)).toBe(1_100_000);
    expect(parseCoinAmount('.5', 1)).toBe(5);
    expect(parseCoinAmount('90071992547409.91', 2)).toBe(Number.MAX_SAFE_INTEGER);
  });

  it.each(['', '.', '0', '-1', '1.234', '1e3', 'abc', '90071992547409.92'])('refuse %j', (text) => {
    expect(parseCoinAmount(text, 2)).toBeNull();
  });
});
