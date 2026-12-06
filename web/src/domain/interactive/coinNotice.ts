import { buildInteractiveRootContent, isValidMatrixUserId, type DecodedInteractiveEvent } from './envelope';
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
    !ledger ||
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

export function verifyCoinNotice(
  notice: CoinNotice,
  ledgerState: CoinLedgerState | null,
): CoinNoticeVerification {
  if (!ledgerState || ledgerState.genesisEventId !== notice.ledger) return 'checking';
  if (ledgerState.status === 'incomplete' || ledgerState.status === 'declaredUnreadable') {
    return 'unverifiable';
  }
  if (notice.seq > ledgerState.head.seq) return 'checking';

  const entry = ledgerState.entries.find((e) => e.seq === notice.seq);
  if (!entry) return 'mismatch';
  if (
    entry.hash === notice.hash &&
    entry.sender === notice.sender &&
    entry.op === 'transfer' &&
    entry.content.from === notice.from &&
    entry.content.to === notice.to &&
    entry.content.amount === notice.amount &&
    ledgerState.currency.code === notice.code &&
    ledgerState.currency.decimals === notice.decimals
  ) {
    return 'settled';
  }
  return 'mismatch';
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
