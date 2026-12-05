# Interactive Messages — Event Protocol (IMP v1)

> Status: proposal for review (2026-12-01; revised after D152 / [ADR-0027](../adr/0027-patched-sdk-ffi-build.md)) · Evidence:
> [SDK_CAPABILITY_AUDIT](SDK_CAPABILITY_AUDIT.md) · Architecture: [ARCHITECTURE](ARCHITECTURE.md)

## 1. Design rules
1. **Roots are spec messages** (AGENTS §4.5): every object starts as an `m.room.message` / `m.text` that every Matrix client
   shows. No custom msgtype for roots (Element X runs the same SDK and would drop it).
2. **Updates are a Halo event type** under the project namespace, related to the root with the spec's `m.reference`. They
   need Halo's SDK patch (ADR-0027) to appear in the Timeline and to be queued.
3. **One namespaced object** carries everything Halo-defined, in roots and updates alike; Matrix fields keep their meaning.
4. **Every root reads well without Halo** (`body` is a complete English sentence; D129: text sent to others stays English).
5. **State is a pure function of room events**: no account data, no Halo server, no copy of Matrix state in `halo.sqlite`.
6. **Deterministic**: the same events give the same state on every device of every member.

## 2. Namespace
**[OPEN] proposed IMD-1:** content key **`one.mbm.halo.interactive`**, update event type
**`one.mbm.halo.interactive.update`**. The brief suggested `com.halo.interactive`; Halo's accepted rule is the project
namespace root `one.mbm.halo` (D63, D54, AGENTS §4.5), a domain the founder controls. Decision: IMQ-1.

## 3. Event roles

| Role | Matrix shape | Purpose | Unread for others | Room preview | Push (default rules) | Other clients |
|---|---|---|---|---|---|---|
| **Root** | `m.room.message`, `msgtype: m.text`, no relation | Creates an object (dice roll, effect, list, ledger) | yes | yes | like text | the `body` sentence |
| **Update** | `type: one.mbm.halo.interactive.update`, `m.relates_to: {rel_type: m.reference, event_id: <root>}` | One operation (tick an item, add an expense) | no | no | none in unencrypted rooms; encrypted rooms wake the NSE, which suppresses it (V-PUSH-3) | not shown |
| **Notify-update** | `m.room.message`, `msgtype: m.text`, `m.mentions.user_ids`, `m.reference` to the root | An operation that must reach a person (assigning a task) | yes | yes | highlights the mentioned user | the `body` sentence |

Counting and preview facts: [audit](SDK_CAPABILITY_AUDIT.md) rows 22–24. Why `m.reference`: the spec relation for "about
that event"; it keeps the root ID in the cleartext wrapper of encrypted rooms (usable by `/relations`); no client hides or
aggregates it. A reply would quote the root, `m.replace` only works for the original sender, `m.annotation` is for reactions.

**Readers accept both update shapes**: a custom-type update and an `m.notice` with the same object and relation (the
contingency transport if V-SDKPATCH-1/2 fail). Writers use the custom type.

## 4. Field ownership

```text
Root / notify-update content (m.room.message)
├── msgtype            Matrix (m.text)
├── body               Matrix — fallback sentence, English
├── format / formatted_body   Matrix, optional (HTML subset, e.g. a list root as <ul>)
├── m.mentions         Matrix — {} by default; user_ids for notify-updates
├── m.relates_to       Matrix — notify-updates only: {rel_type: "m.reference", event_id}
└── one.mbm.halo.interactive      Halo (below)

Update content (type one.mbm.halo.interactive.update)
├── m.relates_to       Matrix — {rel_type: "m.reference", event_id: <root>}
└── one.mbm.halo.interactive      Halo (below)

one.mbm.halo.interactive
├── kind     "<category>.<type>", e.g. "play.dice", "organize.list"
├── v        integer schema major version of that kind (starts at 1)
├── op       updates only: operation name, e.g. "item.check"
├── op_id    updates only: client-generated unique ID (UUID v4, lowercase)
└── data     kind/op-specific object (§7)
```

Matrix-defined values (`sender`, `event_id`, `origin_server_ts`, `m.relates_to`, redaction) are **authoritative**: who did
something is the event's `sender`, never a user ID inside `data`; an object's identity is its **root event ID**.

## 5. Examples

**Root — dice (Play)**
```json
{
  "type": "m.room.message",
  "content": {
    "msgtype": "m.text",
    "body": "🎲 rolled 5 (1 die)",
    "m.mentions": {},
    "one.mbm.halo.interactive": { "kind": "play.dice", "v": 1, "data": { "sides": 6, "values": [5] } }
  }
}
```

**Root — effect (Express; also Play's fireworks and firecrackers)**
```json
{
  "msgtype": "m.text",
  "body": "🎆 Happy new year!",
  "m.mentions": {},
  "one.mbm.halo.interactive": { "kind": "express.effect", "v": 1, "data": { "effect": "fireworks", "text": "Happy new year!", "seed": 2840173942, "intensity": 3 } }
}
```

**Root — list (Organize)**
```json
{
  "msgtype": "m.text",
  "body": "☑️ Checklist: Groceries\n• Milk\n• Eggs",
  "m.mentions": {},
  "one.mbm.halo.interactive": {
    "kind": "organize.list", "v": 1,
    "data": {
      "title": "Groceries", "mode": "checklist",
      "items": [ { "id": "k3f9q2", "text": "Milk" }, { "id": "p81mzt", "text": "Eggs" } ]
    }
  }
}
```

**Update — tick an item**
```json
{
  "type": "one.mbm.halo.interactive.update",
  "content": {
    "m.relates_to": { "rel_type": "m.reference", "event_id": "$rootEventId" },
    "one.mbm.halo.interactive": {
      "kind": "organize.list", "v": 1, "op": "item.check",
      "op_id": "0b6f6c1e-8a51-4a5e-9f3a-2f3c6d1c9e47",
      "data": { "item": "k3f9q2", "checked": true }
    }
  }
}
```

**Notify-update — assign a task**
```json
{
  "msgtype": "m.text",
  "body": "📌 assigned “Book the venue” to Bob",
  "m.mentions": { "user_ids": ["@bob:example.org"] },
  "m.relates_to": { "rel_type": "m.reference", "event_id": "$rootEventId" },
  "one.mbm.halo.interactive": {
    "kind": "organize.list", "v": 1, "op": "item.assign",
    "op_id": "7d2b0a64-0c1f-4f0e-a1f7-6c0a2b9e1d33",
    "data": { "item": "a77d0e", "assignee": "@bob:example.org" }
  }
}
```

**Root and update — shared expenses (Manage)**
```json
{ "type": "m.room.message",
  "content": { "msgtype": "m.text", "body": "💰 Shared expenses: Lisbon trip (EUR)", "m.mentions": {},
    "one.mbm.halo.interactive": { "kind": "manage.ledger", "v": 1, "data": { "title": "Lisbon trip", "currency": "EUR" } } } }

{ "type": "one.mbm.halo.interactive.update",
  "content": { "m.relates_to": { "rel_type": "m.reference", "event_id": "$ledgerRoot" },
    "one.mbm.halo.interactive": { "kind": "manage.ledger", "v": 1, "op": "expense.add", "op_id": "c1a4…",
      "data": { "expense": { "id": "e9x2", "payer": "@ann:example.org", "amount_minor": 4200, "description": "Dinner",
        "split": { "type": "equal", "between": ["@ann:example.org", "@bob:example.org", "@cy:example.org"] } } } } } }
```
Money is an **integer in minor units** of the ledger's ISO 4217 currency; no floating point anywhere.

Splits: `{"type": "equal", "between": [user IDs]}` (each member pays `amount / n`; the remainder `amount mod n` goes one minor
unit at a time to members in bytewise user-ID order) or `{"type": "amounts", "shares": {user ID: minor units}}` (must sum to
`amount_minor` exactly). At most 50 members; `amount_minor` 1…10^12. A settlement is
`{"settlement": {"id", "from", "to", "amount_minor"}}` (`from` paid `to` outside Halo); voids are `{"expense": id}` and
`{"settlement": id}`. Balances (payer +amount, each member −share; settlement `from` +, `to` −) always sum to zero;
settle-up matches the largest debt with the largest credit (ties by user ID), at most n − 1 payments.

## 6. Reduction (how every client gets the same state)
For one root, the state is `reduce(rootData, ops)` where:
1. **Collect** updates (either shape, §3) whose `m.relates_to.event_id` is the root and whose `kind` equals the root's.
2. **Drop** redacted events, unknown major `v`, malformed `data`, and ops whose `sender` lacks permission (§7).
3. **De-duplicate** by `op_id` (first in order wins); a retried send can't apply twice.
4. **Order** by `(origin_server_ts, event_id)` — the same on every client, whatever the arrival or pagination order.
5. **Fold** with the kind's pure reducer; ops about unknown items are ignored.

Conflicts: per-field **last-writer-wins** in that order (checks, assignment, renames); **removal is a tombstone**; ledgers
are **additive** (`void` is a tombstone). No CRDT library or vector clocks. Clock skew between homeservers can reorder
near-simultaneous ops; every client still reaches the same result.

## 7. Kinds in v1

| Kind | Root `data` | Ops (`op` → `data`) | Who may |
|---|---|---|---|
| `play.dice` | `sides` (4–100), `values` [Int] (1–5 dice) | — (immutable) | — |
| `express.effect` | `effect`: an ID of the effects catalog ([EFFECTS_ENGINE](EFFECTS_ENGINE.md) §3: `heart`, `celebration`, `fireworks`, `firecrackers`, `heart_rain`, `hug`, `star_shower`, `cherry_blossom`, `balloons`, `snow`, `sparkles`; since D159 also `champagne`, `golden_rain`, `victory`, `heartbeat`, `rose_petals`, `love_bubbles`, `lol`, `boom`, `slap`, `sunshine`, `rain`, `good_night`, `fired_up`, `mind_blown`, `autumn_leaves`, `butterflies`, `fireflies`, `lightning`, `aurora`, `high_five`, `thank_you`, `you_got_this`; an unknown ID renders as the fallback text), optional `text` (≤ 200), optional `seed` (uint32, chosen by the sender; absent → derived from the event ID, D157), optional `intensity` (1 subtle, 2 normal, 3 epic; absent → normal, other numbers clamped, D158) | — | — |
| `play.wheel` (D197) | `title` (≤ 200), `description`? (≤ 500), `items` [{`id`, `label` (≤ 80), `weight` (1–10 000), `lose`?}] 2–50, `max_plays`? (1–100; absent = unlimited) | `wheel.spin` {} | spin: any member (limited by `max_plays`, §11) |
| `organize.list` | `title` (≤ 200), `mode` ∈ {`checklist`, `todo`}, `items` [{`id`, `text`, `assignee`?, `due`? (`YYYY-MM-DD`)}] ≤ 100 | `item.add` {item}, `item.check` {item, checked}, `item.edit` {item, text}, `item.remove` {item}, `item.assign` {item, assignee or null} (notify-update when assigning someone else), `item.due` {item, due or null}, `list.close` {}, `list.reopen` {} | add/check: any member · edit/remove: the item's creator or the list's creator · assign: the list's creator, or anyone assigning themselves · close/reopen: the list's creator |
| `manage.ledger` | `title`, `currency` (ISO 4217) | `expense.add` {expense}, `expense.void` {expense}, `settle.add` {settlement: {id, from, to, amount_minor}}, `settle.void` {settlement} | add: any member · void: whoever added it, or the ledger's creator · settle: `from` or `to` |

`give.card` (Halo Cards, D176) is specified in [cards/PROTOCOL](../cards/PROTOCOL.md): its steps are notify-updates only.
`manage.coin` (D190, amended) is a Halo Coin transfer notice: an immutable root with a mention, sent by a Coin coordinator after a
settlement; data and verification in [coin/CLIENT](../coin/CLIENT.md) §6a. It is a notification only: a reader checks it against
its own Coin ledger, and Coin (HCP) never reads it.

Polls are **not** a Halo kind: they stay native MSC3381 via the SDK's `createPoll`/`sendPollResponse`/`endPoll`. Item and
expense IDs are 6 random base-32 characters, unique within their object; a duplicate ID in an `item.add` is ignored.

**Limits:** content ≤ 16 KB (spec cap 65,536 bytes per event), list ≤ 100 items, ledger ≤ 500 entries before the composer
suggests a new ledger. Oversized or invalid roots render as their fallback text.

## 8. Edits, redactions and replies
- Halo **never edits** interactive events. Delete = redaction (existing `delete(event:)`, `redactionPermissions()`).
- If another client edits an interactive event (root or update), Halo reads only its **original** payload
  (`debugInfo().originalJson`); the edit's content is never read as the object, so an edit can't change a card after the fact (D177).
- Redacted root → the object disappears; its updates have nothing to apply to.
- Replies to roots are normal replies quoting the fallback body.
- Threads: v1 offers interactive messages in the main timeline only (an update can't carry both a reference and a thread relation).

## 9. Versioning and compatibility

| Reader \ event | Known kind, same major `v` | Newer major `v` | Unknown kind |
|---|---|---|---|
| Halo with IM | card / folded op; unknown fields ignored | fallback text + "Update Halo to see this" | fallback text |
| Halo before IM | root: text; update: not shown (prebuilt SDK drops it) | same | same |
| Element and other clients | root: the sentence; update: not shown; notify-update: the sentence | same | same |

Consequence: **other clients see a root's text as first sent**, not its live state (a ticked "Milk" still reads as open).
Acceptable for v1; an owner snapshot (the creator's client editing the root's fallback text) is a possible later addition
([ARCHITECTURE](ARCHITECTURE.md) §9). Additive changes keep `v`; meaning changes bump it. Readers never write back data they
didn't understand.

## 10. Security and privacy
- In encrypted rooms everything except `m.relates_to` (root event ID, `rel_type`) is encrypted; the update's event type is
  inside the encryption too (the server sees `m.room.encrypted`).
- Authorization comes only from `sender` and §7. A modified client can lie in its own data (dice values); the card makes
  no fairness claim (IMQ-9).
- Spend data is financial: the composer warns before a ledger in an unencrypted room (IMQ-6). No payment, card or bank
  data is part of the protocol; Halo never moves money.
- No content in logs (AGENTS §4.6): diagnostics count kinds and rejected ops only.

## 11. Lucky Wheel draws (D197)
A spin carries no result. Every client derives it from two event IDs:

```text
digest  = SHA-256(UTF-8("halo.wheel.v1|" + <wheel root event ID> + "|" + <spin event ID>))
ticket  = big-endian UInt64(digest[0..<8]) mod (sum of weights)      → the first item whose cumulative weight exceeds it
offset  = 0.15 + 0.7 × (big-endian UInt64(digest[8..<16]) >> 11) / 2^53 → where in that slice the pointer stops
```

- **Authoritative and consistent.** The spin's event ID is assigned by the spinner's homeserver when it accepts the event (room
  versions ≥ 3: the reference hash of the event as the server built it, with `prev_events`, `depth` and `origin_server_ts`), so the
  spinning client can't know or choose it before sending. The same events give the same result on every device; nothing is stored
  outside the room, so reopening the room or another device shows the same outcome.
- **Limits.** Spins are folded in §6 order; a sender's spins beyond `max_plays` win nothing (they are listed as rejected by `op_id`, so
  the sender's wheel stops without a prize). Two devices or concurrent sends can't add plays: the order decides which counted, the same
  on every client. Duplicates by `op_id` count once; redacted spins don't count.
- **Limits of the guarantee.** Whoever controls the spinner's homeserver could try event IDs until one wins; a modified client could
  redact a spin it doesn't like (its relation goes with the redaction). Halo never offers to delete a spin.
- **Readers without the kind** see the root's fallback: `🎡 Lucky Wheel: <title> (<n> spins each | unlimited spins)`, the description,
  and one `• <label> (<percent>%)` line per item. Spins are silent updates and show nothing there.

