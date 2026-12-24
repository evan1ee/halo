import type { CoinLedgerStatus } from '@/domain/coin/reducer';
import { CoinWriteError, type CoinWriteProblem } from '@/matrix/coinHistory';

/** The words for a ledger's state: the same as in Halo for iOS (`CoinWalletText`). */
export const COIN_STATUS_TEXT: Record<CoinLedgerStatus, { label: string; explanation?: string }> = {
  complete: { label: 'Up to date' },
  rebuilding: { label: 'Reading the ledger…' },
  incomplete: {
    label: "Some entries can't be read yet",
    explanation:
      "Entries sent while you weren't in this chat, or whose keys haven't arrived, can't be read. So no balance is shown and nothing can be sent.",
  },
  degraded: {
    label: 'Some entries were deleted',
    explanation: 'Someone deleted entries of this ledger. Nothing new is settled until the issuer resolves it.',
  },
  frozen: {
    label: 'Stopped: the ledger split in two',
    explanation: 'Two different entries follow the same one. Nothing new is settled until the issuer picks one.',
  },
};

const PROBLEM_TEXT: Record<CoinWriteProblem, string> = {
  notReady: "This ledger can't be read to its end right now, so nothing was sent.",
  headMoved: 'The ledger changed in the meantime, so nothing was sent. Check it and try again.',
  entryInvalid: "The ledger's rules don't allow this, for example because the balance is too low. Nothing was sent.",
  roomHasLedger: 'This room already has a points ledger.',
  busy: 'Another entry is still being sent.',
};

export function coinErrorText(error: unknown, fallback: string): string {
  return error instanceof CoinWriteError ? PROBLEM_TEXT[error.problem] : fallback;
}
