/**
 * Per-room Dashboard aggregator (matching iOS `RoomDashboard.swift`).
 * Purely derived from the active room's timeline items & badges — never persisted separately.
 */
import { computeCardStatus, type CardState } from './interactive/card';
import { allowedCardOps } from './interactive/cardCatalog';
import type { ListState } from './interactive/list';
import type { LedgerState } from './interactive/ledger';
import type { PollState } from './interactive/poll';
import type { BadgeGrant } from './badge/reducer';

export interface RoomDashboardSnapshot {
  openTodosCount: number;
  unsettledLedgersCount: number;
  openPollsCount: number;
  activeCardsCount: number;
  pendingBadgesCount: number;
  needsMe: boolean;
  lists: ListState[];
  ledgers: LedgerState[];
  polls: PollState[];
  cards: CardState[];
  pendingBadges: BadgeGrant[];
}

export function buildRoomDashboard(params: {
  lists: ListState[];
  ledgers: LedgerState[];
  polls: PollState[];
  cards: CardState[];
  badges: BadgeGrant[];
  myUserId: string;
  nowMs: number;
}): RoomDashboardSnapshot {
  const openLists = params.lists.filter((l) => !l.closed);
  const openTodosCount = openLists.reduce(
    (sum, l) => sum + l.items.filter((i) => !i.checked).length,
    0,
  );
  const unsettledLedgers = params.ledgers.filter((l) => l.transfers.length > 0);
  const openPolls = params.polls.filter((p) => !p.ended);
  const activeCards = params.cards.filter((c) => {
    const status = computeCardStatus(c, params.nowMs);
    return status === 'issued' || status === 'accepted' || status === 'redeemed' || status === 'fulfilled';
  });
  const pendingBadges = params.badges.filter(
    (g) => g.recipient === params.myUserId && g.status === 'pending',
  );

  const hasUnvotedPoll = openPolls.some((p) => !(p.votesByUser.get(params.myUserId)?.length));
  const hasWaitingCard = activeCards.some((c) =>
    allowedCardOps(c, params.myUserId, params.nowMs).some((op) => op !== 'cancel' && op !== 'redeem'),
  );

  return {
    openTodosCount,
    unsettledLedgersCount: unsettledLedgers.length,
    openPollsCount: openPolls.length,
    activeCardsCount: activeCards.length,
    pendingBadgesCount: pendingBadges.length,
    needsMe: pendingBadges.length > 0 || hasWaitingCard || hasUnvotedPoll,
    lists: openLists,
    ledgers: params.ledgers,
    polls: openPolls,
    cards: activeCards,
    pendingBadges,
  };
}
