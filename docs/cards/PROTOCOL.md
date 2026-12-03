# Halo Cards — Event Protocol (`give.card` v1)

> Status: accepted (D176, [ADR-0030](../adr/0030-cards.md)) · Base protocol: [IMP v1](../interactive-message/PROTOCOL.md) ·
> Feature: [CARDS](../features/CARDS.md)

## 1. Rules
1. A card is an **IMP object of kind `give.card`**: everything in IMP §1–§4, §6, §9, §10 applies; this document adds only
   the kind's `data`, its operations and its permissions.
2. The **root is immutable**. Halo never edits or replaces it; an edit from another client is ignored (IMP §8).
3. **Every lifecycle step is a notify-update** (IMP §3): `m.room.message`, `msgtype: m.text`, an English `body`,
   `m.mentions.user_ids: [<the other party>]`, `m.relates_to: {rel_type: m.reference, event_id: <root>}`, and the IMP object
   with `op` and `op_id`. Silent updates and `m.notice` forms of a card step are ignored.
4. **Identity and authority come from Matrix:** the card is its root event ID; the issuer is the root's `sender`; the actor of
   a step is the step's `sender`; times are `origin_server_ts`. No user ID or time inside `data` is trusted for these.

## 2. Root

```json
{
  "type": "m.room.message",
  "content": {
    "msgtype": "m.text",
    "body": "🎁 A card for Bob: Breakfast in bed — Pancakes, coffee, the works",
    "m.mentions": { "user_ids": ["@bob:example.org"] },
    "one.mbm.halo.interactive": {
      "kind": "give.card", "v": 1,
      "data": {
        "card_id": "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11",
        "template": "breakfast_in_bed",
        "category": "experience",
        "title": "Breakfast in bed",
        "description": "Pancakes, coffee, the works",
        "art": { "template": "sunrise", "emoji": "🥞" },
        "recipient": "@bob:example.org",
        "expires_at": 1798761600000
      }
    }
  }
}
```

| Field | Type | Rule |
|---|---|---|
| `card_id` | string | 8–64 of `a-z 0-9 -`; a lowercase UUID v4 when Halo writes it. Informational: identity is the root event ID |
| `template` | string | 1–64; a design template ID or `custom` |
| `category` | string | 1–32; known: `experience`, `gift`, `service`, `time`, `privilege`, `challenge`, `mystery`, `friendship`; others draw as `gift` |
| `title` | string | 1–80 characters, not only whitespace |
| `description` | string? | ≤ 500 |
| `art` | object | `template` (1–64, an artwork ID; unknown → the category's default), optional `emoji` (≤ 8 characters) |
| `recipient` | user ID | must differ from the root's `sender`, else the card is invalid (fallback text) |
| `expires_at` | int? | milliseconds since 1970, > 0 |
| `uses` | int? | absent or `1` in v1 (reserved for multi-use cards) |

Issue time = the root's `origin_server_ts`; version = IMP `v`. Unknown fields are ignored (IMP §9). Future additive fields
(rarity, quantity, room-bound cards, Halo Coin value) keep `v` 1; a change of meaning bumps it.

## 3. Steps (operations)

```json
{
  "type": "m.room.message",
  "content": {
    "msgtype": "m.text",
    "body": "🎟️ would like to use the card “Breakfast in bed”: Saturday?",
    "m.mentions": { "user_ids": ["@alice:example.org"] },
    "m.relates_to": { "rel_type": "m.reference", "event_id": "$cardRoot" },
    "one.mbm.halo.interactive": {
      "kind": "give.card", "v": 1, "op": "redeem",
      "op_id": "0b6f6c1e-8a51-4a5e-9f3a-2f3c6d1c9e47",
      "data": { "note": "Saturday?" }
    }
  }
}
```

`data` is `{}` or `{"note": string ≤ 200}`. Bodies (sender's side; clients show the sender's name before them):

| `op` | By | From phase | To phase | Body |
|---|---|---|---|---|
| `accept` | recipient | issued, before `expires_at` | accepted | ✅ accepted the card “T” |
| `reject` | recipient | issued | rejected | 🚫 declined the card “T” |
| `cancel` | issuer | issued | cancelled | ↩️ withdrew the card “T” |
| `redeem` | recipient | accepted, before `expires_at` | redeemed | 🎟️ would like to use the card “T” |
| `fulfill` | issuer | redeemed | fulfilled | 🤝 fulfilled the card “T” — please confirm |
| `confirm` | recipient | fulfilled | completed | 🎉 confirmed the card “T” was fulfilled |
| `dispute` | recipient | fulfilled | redeemed | ⏳ says the card “T” isn't fulfilled yet |

`rejected`, `cancelled` and `completed` are terminal. "Before `expires_at`" compares the step's `origin_server_ts`.

## 4. Lifecycle

```mermaid
stateDiagram-v2
  [*] --> issued: root
  issued --> accepted: accept (recipient)
  issued --> rejected: reject (recipient)
  issued --> cancelled: cancel (issuer)
  accepted --> redeemed: redeem (recipient)
  redeemed --> fulfilled: fulfill (issuer)
  fulfilled --> completed: confirm (recipient)
  fulfilled --> redeemed: dispute (recipient)
  issued --> expired: now > expires_at (derived)
  accepted --> expired: now > expires_at (derived)
  rejected --> [*]
  cancelled --> [*]
  completed --> [*]
```

`expired` is never stored or sent: it is the status of an `issued` or `accepted` card read after `expires_at`. A redemption
that began before the expiry runs to completion. Halo shows "Used" for `completed`.

## 5. Reduction
For a root `R` (issuer `I` = `R.sender`, recipient `P` = `R.data.recipient`):
1. `R` must decode as a valid v1 card with `P ≠ I`, else render the fallback text.
2. Take the IMP candidates for `R` (IMP §6 steps 1–2), **then keep only events whose `sender` is `I` or `P`**, then
   de-duplicate by `op_id` and order by `(origin_server_ts, event_id)` (IMP §6 steps 3–4). Filtering before de-duplication
   stops a third member from suppressing a step by copying its `op_id` into an earlier-stamped event.
3. Fold: apply each step whose role is notify-update, whose `op` is known, whose `data` is valid, whose sender and phase
   match §3. Anything else is recorded as ignored and changes nothing.
4. The history is the list of applied steps (event ID, op, sender, time, note).

Every device of both people (and any other member) computes the same phase from the same events, whatever order they arrived
in; duplicates (retries, a second device repeating a tap) apply once (same `op_id`) or are ignored (wrong phase).

## 6. Rendering in other clients
The root and every step are plain `m.text` sentences with a mention: Element and every client show the card and its history
as readable messages and notify the mentioned party. They don't show live state on the root (IMP §9).

## 7. Privacy
In encrypted rooms everything but `m.relates_to` is encrypted, including the card's title and the recipient. In unencrypted
rooms the card is readable by the server; Halo shows the usual unencrypted-chat notice in the designer.

## 8. Security: what Matrix guarantees and what only Halo enforces
Audited 2026-12-03 for release (every rule below has a test: `CardModuleTests` covers every op × sender × phase, 200 random
orders, duplicates, races, expiry and redaction; V-CARD-1 runs a forged step, two devices racing and a forged edit on a real
server).

| Threat | Protection | Guaranteed by |
|---|---|---|
| Someone claims to be a party | The step's authenticated `sender` (set by the sender's homeserver, signed between servers) is compared with the issuer (root `sender`) and recipient (`data.recipient`); nothing in `content` names who acted. | Matrix for `sender`; Halo for the comparison |
| A third room member sends steps | Dropped before `op_id` de-duplication (§5 step 2), so they can neither act nor suppress a party's step. | Halo client |
| A party sends a step it may not (issuer redeems, recipient fulfils) | The transition table (§3, §4): the step is recorded as ignored; it still shows as a sentence in the room. | Halo client |
| The same step twice (retry, double tap, two devices) | The send queue's transaction ID makes a retry one event (per device); the same `op_id` applies once; a second step from the other device is in the wrong phase and is ignored. | Matrix (transaction ID) + Halo client |
| Two steps at the same moment (cancel vs accept, two redeems) | Ordered by `(origin_server_ts, event_id)`; the first valid one wins on every device. Matrix has no compare-and-set: the loser was already sent and shows as ignored. Clock skew between homeservers can decide a near tie. | Halo client (deterministic), not atomic |
| Expired cards | `accept` and `redeem` count only when `origin_server_ts ≤ expires_at`; `expired` is derived at read time. The timestamp is the sender's homeserver's: a dishonest homeserver could backdate. | Halo client, trusting the homeserver clock |
| Changing a card after sending | Halo never edits interactive events and reads only the **original** payload of an edited event (the edit's own content is ignored), so an `m.replace` can't change recipient, title or expiry. Matrix already limits edits to the original sender. | Matrix (edit sender) + Halo client |
| Redaction | Redacting needs the sender or a moderator (room power levels). A redacted step stops counting; a redacted root removes the card. A moderator can therefore undo either party's step; the redaction itself stays visible. | Matrix (who may redact) + Halo client (effect) |
| Reading a card | End-to-end encryption (Megolm) in encrypted rooms; only `m.relates_to` stays in the clear, so the server sees which events are steps of which root and how many there are, not what they say. Unencrypted rooms: the server reads everything. | Matrix |
| A step from an unverified or new device of a party | Counts like any other: the party's account sent it. The SDK's authenticity warnings apply as for any message. | Not checked (as every message) |
| A collection that differs from the chat | Same events, same `CardModule`; the collection's index is repaired from the server's relations (ADR-0030 resync). | Halo client |

What this means: **the homeserver accepts any event from a joined member**. Every rule is applied by every Halo client when
it reads, so a modified client can *send* an invalid step but can't make any Halo show it as applied. A non-Halo client shows
the sentences only, and a forged sentence there reads like a real one (§6).

- **Leaving the room** ends the card for the person who left: they can no longer read or send its steps, and their collection
  drops the room's cards.
