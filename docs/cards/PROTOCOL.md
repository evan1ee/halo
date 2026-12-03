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

## 8. What Matrix doesn't guarantee
- **No server-side enforcement.** The homeserver accepts any event from a joined member. Halo's rules are applied by every
  Halo client when reading; a modified client can send invalid steps, which every Halo shows as ignored.
- **No atomic transitions.** Concurrent steps are ordered by `origin_server_ts` then `event_id`; homeserver clock skew can
  reorder near-simultaneous steps across servers. The result is still the same on every client.
- **Redaction** removes a step's content, so a redacted step no longer counts; a redacted root removes the card.
- **Leaving the room** ends the card for the person who left: they can no longer read or send its steps.
