# Halo Cards

> Status: built on `feat/cards` (M25, D176) · Decision: [ADR-0030](../adr/0030-cards.md) · Wire: [cards/PROTOCOL](../cards/PROTOCOL.md) ·
> Base: [INTERACTIVE_MESSAGES](INTERACTIVE_MESSAGES.md)

## 1. Purpose
A **Card** is a digital promise, privilege, gift, service or experience one person gives another ("Breakfast in bed",
"One day off chores"). The recipient accepts it into their **Card Collection**, redeems it when they want, the issuer fulfils
it, and the recipient confirms. Matrix events are the only record; the collection is a derived view.

## 2. Flow
1. **Create (FR-C1):** Chat → attachment panel → More → Give → **Card** opens the designer: template gallery, title (≤ 80),
   description (≤ 500), category (Experience · Gift · Service · Time · Privilege · Challenge · Mystery · Friendship), artwork
   (drawn templates + optional emoji), recipient (the other member in a DM; a member picker in a group), optional expiry
   date. A live preview shows the finished card; Send queues the root (encrypted rooms stay encrypted). Unencrypted chats show
   the usual notice.
2. **In the chat (FR-C4):** the root renders as a card (artwork, title, description, issuer → recipient, expiry, status
   ribbon) with actions for the signed-in person only (PROTOCOL §3):

   | Status | Recipient sees | Issuer sees | Others see |
   |---|---|---|---|
   | issued | Accept · Decline | Withdraw | status |
   | accepted | Redeem · View in Collection | "Accepted" | status |
   | redeemed | "Waiting for <issuer>" | Mark fulfilled | status |
   | fulfilled | Confirm · Not yet | "Waiting for <recipient>" | status |
   | completed | "Used" · History | "Used" · History | status |
   | rejected / cancelled / expired | status | status | status |

   Each step is a message in the chat (a compact card-step row in Halo, a sentence elsewhere). Redeem, Mark fulfilled and
   Not yet take an optional note. Actions are disabled while a step is sending; a failed step shows Retry.
3. **Collection (FR-C2):** More → **Cards**. Received / Sent switch; tabs **All · Available · Pending · Used · Expired**
   (`CardCollectionTab`); a badge counts cards waiting for the person (accept/decline, confirm, fulfil). Cards from every
   room, newest activity first, loaded a page at a time. A card opens its detail: the big card, its actions (the same rules,
   sent into the card's room without opening it), the history (every step with who and when), and "Open in chat".
4. **History (FR-C5):** the applied steps in protocol order, plus a count of ignored events (invalid senders or steps).

## 3. Rules (FR-C3)
- Only the recipient accepts, declines, redeems, confirms or disputes; only the issuer withdraws (before acceptance) and
  fulfils. Expired cards can't be accepted or redeemed; completed, declined and withdrawn cards take no more steps. A card to
  oneself is invalid.
- The UI only offers what `CardModule.State.allowedOperations` allows; the reducer checks every received step again
  (sender, phase, expiry) — the UI is not the security boundary (PROTOCOL §8).

## 4. Collection index (FR-C6)
- Rows of `card_event` in the account's search index file (ADR-0030), written by the search lanes from decrypted events,
  deleted with the message (redaction, leaving the room, sign-out). Reduced with `CardModule` on each load; never a source
  of truth. Settings → Search → Rebuild rebuilds it with the search index.
- The collection refreshes whenever the indexer writes (live sync, history slices) and when a step is sent.
- Other devices of the same account get the same events through sync and compute the same collection.

## 5. Notifications (FR-C7)
- New card, accepted, declined, withdrawn, redeem request, fulfilment claim, confirmed, disputed: each event mentions the
  other party, so Matrix push rules notify them on every device (the NSE shows the body). Read on one device clears on the
  others through the normal read state.
- **Expiry:** for each available received card with an expiry, the device schedules one local notification a day before
  (or at) the expiry, identified by the card's root event ID (idempotent); cancelled when the card is used or gone.

## 6. Acceptance criteria
- AC-CARD-1 Alice sends Bob a card; Bob accepts; it is in Bob's collection under Available.
- AC-CARD-2 Bob redeems; Alice is notified; only Alice can mark it fulfilled; Bob is notified and confirms or disputes.
- AC-CARD-3 After confirmation the card is under Used for Bob and the history shows every step.
- AC-CARD-4 The same events in any order, duplicated, or with invalid senders give the same state (`CardModuleTests`).
- AC-CARD-5 Works in encrypted and unencrypted rooms (V-CARD-1).
- AC-CARD-6 Existing interactive kinds render and behave as before.

## 7. Limits
See ADR-0030 Trade-offs and PROTOCOL §8. One-time cards only; drawn artwork only (no uploaded pictures) in v1.
