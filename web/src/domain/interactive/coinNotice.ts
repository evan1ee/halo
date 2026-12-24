import { isValidMatrixEventId, isValidMatrixUserId } from '../identifiers';
import { buildInteractiveRootContent, type DecodedInteractiveEvent } from './envelope';
import { formatCoinAmount, isValidCoinAmount, isValidCoinCode, isValidHex64 } from '../coin/protocol';
import type { CoinLedgerState } from '../coin/reducer';

export const COIN_NOTICE_KIND = 'manage.coin';

export interface CoinNotice {
  eventId: string;
  sender: string;
  ledger: string;
  seq: number;
  hash: string;
  from: string;
  to: string;
  amount: number;
  code: string;
  decimals: number;
}

export type CoinNoticeVerification = 'settled' | 'checking' | 'unverifiable' | 'mismatch';

export function decodeCoinNotice(root: DecodedInteractiveEvent): CoinNotice | null {
  if (root.envelope.kind !== COIN_NOTICE_KIND || root.envelope.version !== 1) return null;
  const d = root.envelope.data;
  const ledger = typeof d.ledger === 'string' ? d.ledger : '';
  const seq = typeof d.seq === 'number' ? d.seq : 0;
  const hash = typeof d.hash === 'string' ? d.hash : '';
  const from = typeof d.from === 'string' ? d.from : '';
  const to = typeof d.to === 'string' ? d.to : '';
  const amount = d.amount;
  const code = typeof d.code === 'string' ? d.code : '';
  const decimals = typeof d.decimals === 'number' ? d.decimals : -1;

  if (
    !isValidMatrixEventId(ledger) ||
    !Number.isInteger(seq) ||
    seq < 1 ||
    !isValidHex64(hash) ||
    !isValidMatrixUserId(from) ||
    !isValidMatrixUserId(to) ||
    from === to ||
    !isValidCoinAmount(amount) ||
    !isValidCoinCode(code) ||
    !Number.isInteger(decimals) ||
    decimals < 0 ||
    decimals > 6
  ) {
    return null;
  }

  return {
    eventId: root.eventId,
    sender: root.sender,
    ledger,
    seq,
    hash,
    from,
    to,
    amount,
    code,
    decimals,
  };
}

/** Checks a notice against this device's ledger, like iOS `CoinTransferModule.verify`. */
export function verifyCoinNotice(
  notice: CoinNotice,
  ledger: CoinLedgerState | null,
): CoinNoticeVerification {
  if (!ledger || ledger.genesisEventId !== notice.ledger) return 'checking';
  const entry = ledger.entries.find((e) => e.seq === notice.seq);
  if (entry) {
    // On the verified chain, so this holds whatever is missing after it.
    const { operation } = entry;
    const matches =
      entry.hash === notice.hash &&
      entry.sender === notice.sender &&
      operation.op === 'transfer' &&
      operation.from === notice.from &&
      operation.to === notice.to &&
      operation.amount === notice.amount &&
      ledger.currency.code === notice.code &&
      ledger.currency.decimals === notice.decimals;
    return matches ? 'settled' : 'mismatch';
  }
  if (ledger.status === 'incomplete') return 'unverifiable';
  // A head past that position without the entry means that another entry holds it.
  return notice.seq <= ledger.head.seq ? 'mismatch' : 'checking';
}

export function buildCoinNoticeRootContent(params: {
  ledger: string;
  seq: number;
  hash: string;
  from: string;
  to: string;
  amount: number;
  code: string;
  decimals: number;
}): Record<string, unknown> {
  const formatted = formatCoinAmount(params.amount, { code: params.code, decimals: params.decimals });
  return buildInteractiveRootContent({
    kind: COIN_NOTICE_KIND,
    data: {
      ledger: params.ledger,
      seq: params.seq,
      hash: params.hash,
      from: params.from,
      to: params.to,
      amount: params.amount,
      code: params.code,
      decimals: params.decimals,
    },
    body: `🪙 Transferred ${formatted} to ${params.to}`,
    mentions: [params.to],
  });
}
