# Halo Coin — Copy and App Review notes (draft for legal review)

> Status: **draft, not approved** (D190, Q-COIN-LEGAL). The wallet is reachable only in DEBUG builds until the founder signs
> this off after legal review. Nothing here is legal advice.

## 1. In-app copy (as built in `FeatureCoin`)
| Where | Text |
|---|---|
| Every wallet screen, footer | Points have no cash value. They can't be bought, sold or exchanged for money, and Halo doesn't hold them for anyone. |
| New points sheet | This phone settles every request for these points. Keep the app on this phone. |
| Status `incomplete` | Entries sent while you weren't in this chat, or whose keys haven't arrived, can't be read. Balances may be out of date. |
| Status `degraded` | Someone deleted entries of this ledger. Nothing new is settled until the issuer resolves it. |
| Status `frozen` | Two different entries follow the same one. Nothing new is settled until the issuer picks one. |
| Transfer notice (sent to the chat) | 🪙 @sender sent @recipient 30 STAR |

## 2. App Review notes (proposed)
- Halo Coin lets people in an end-to-end encrypted chat keep a shared tally of community points (for example a book club's
  stars). Points are created by a person in the chat, not by Halo, and are recorded only as encrypted Matrix messages in that
  chat.
- Points have no monetary value. There is no purchase, sale, cash-out, exchange or transfer outside the chat, no in-app
  purchase, and Halo operates no server, wallet or custody for them (ADR-0032, K9).
- They are not a cryptocurrency or token: no blockchain, no keys, nothing tradable; the "ledger" is a list of chat messages
  that every member's app checks the same way.
- To review: sign in with the review account (D146), open the More menu → Points, start points in the sample encrypted chat,
  add points to yourself and send some to the second review account.

## 3. Questions for legal review
1. Is "points" plus the footer enough to keep this outside money-transmission and gaming rules in the launch countries?
2. Does a person who issues points in a group take on obligations Halo should warn about?
3. Guideline 3.1.1 / 3.1.5: is anything here read as digital currency or a loyalty program needing more disclosure?
4. Should the transfer notice avoid the word "sent"?
