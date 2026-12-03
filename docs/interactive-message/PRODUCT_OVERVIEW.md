# Interactive Messages — Product Overview

> Status: proposal for review (2026-12-01; revised after D152) · Research only, nothing built · Read next: [SDK_CAPABILITY_AUDIT](SDK_CAPABILITY_AUDIT.md),
> [ARCHITECTURE](ARCHITECTURE.md), [PROTOCOL](PROTOCOL.md), [EFFECTS_ENGINE](EFFECTS_ENGINE.md), [IMPLEMENTATION_ROADMAP](IMPLEMENTATION_ROADMAP.md), [RISKS_AND_DECISIONS](RISKS_AND_DECISIONS.md)

## 1. Goal
Let people *do* things together inside a chat — roll dice, celebrate, keep a shared checklist, split a bill, vote — as
native SwiftUI cards in the timeline, end-to-end encrypted, synced through Matrix like any message, readable by every other
Matrix client as plain text. Interactive Messages **replace Halo's bot cards** (founder, 2026-12-01; see
[ARCHITECTURE](ARCHITECTURE.md) §10).

## 2. Principles
- **A message first.** Every interactive message is a real Matrix message with a readable sentence; Halo draws a card on top.
- **No new backend, no WebViews, no SDK fork.** State comes from room events only.
- **Honest UI** (AGENTS §4.4): a tick that hasn't reached the server looks pending; a list that may be incomplete says so.
- **Interoperable.** Element users see "✓ completed “Milk” in Groceries", not JSON.
- **Polls stay native** Matrix polls (already shipped, M20-4).

## 3. Categories

| Category | v1 items | Behaviour | Mutable? |
|---|---|---|---|
| **Play** | Dice; Fireworks; Firecrackers; Lucky Wheel (D176) | Dice: the sender's phone rolls (1–5 dice, 4–100 sides), the card animates to the result. Fireworks/firecrackers: a full-screen effect for people in the chat when it arrives. Lucky Wheel: the creator names 2–50 prizes with weights (equal by default) and a per-person spin limit; anyone spins from the card, the wheel lands on a result drawn from the spin's server-assigned event ID (no phone picks it), the same on every device | Dice: no; wheel: spins |
| **Express** | Heart; Celebration; animated effects | A message with an optional short text that plays an effect on arrival and stays as a small card | No |
| **Organize** | Checklist; Todo; Task assignment | A shared list: anyone in the room adds and ticks items; the creator renames, removes, assigns, closes; assignment notifies the assignee | Yes |
| **Manage** | Spend; expense tracking; bill splitting | A shared ledger per trip/household: add an expense (who paid, how much, split equally or by amounts), see balances and "who owes whom", record settlements | Yes |
| **Polls** | Native Matrix polls | Existing poll composer and card (D100), reachable from the same entry point | (native) |

Fireworks and firecrackers are effects (same protocol kind as Express); they appear under Play in the picker because
that is how people look for them.

## 4. What people see

- **Root messages** are cards: a die showing 5, a "Groceries" checklist, a "Lisbon trip" ledger with balances.
- **Changes** (a tick, a new expense) update the card in place, with its latest change under it ("Ann ✓ Milk · 2 min").
  They are silent: they don't mark the chat unread, don't change its preview and don't notify — except an assignment,
  which is a normal message that notifies the assignee. (This needs Halo's own SDK build, D152/ADR-0027.)
- **In other apps** (Element Web/X, older Halo): roots read as a sentence ("☑️ Checklist: Groceries • Milk • Eggs");
  changes are not shown, so they see the list as it was created. Assignments show as messages. Nobody sees raw data.
- **Effects** play once, only for messages that arrive while the chat is open; never when scrolling history; never with
  Reduce Motion on.

## 5. User stories (v1)
- I roll a die in a group; everyone sees the same number, with a short roll animation, and my friends on Element see "🎲 rolled 5".
- I send fireworks on New Year; friends who have the chat open see the effect; later readers see a small fireworks card.
- I make a "Groceries" checklist; my partner ticks "Milk" at the shop; my list updates on my phone within a second; it's
  the same on my iPad, and the chat doesn't turn unread for anyone because of the tick.
- I assign "Book the venue" to Bob; Bob gets a mention notification and sees the task assigned to him.
- On a trip, each of us adds what we paid; the ledger shows who owes whom, using the fewest transfers; nobody's money moves
  through Halo.
- I open a chat from a search result deep in history; a list card there tells me it may be out of date until I open it in the chat.

## 6. Out of scope for v1
Payments of any kind; recurring tasks and reminders with alarms; due-date notifications; multi-currency ledgers and
exchange rates; editing a sent dice roll; interactive messages inside threads; cross-room "My tasks" (IM-7);
third-party extensions/mini-apps; web views.

## 7. Success measures
- Interactive messages never break the timeline: unknown or invalid ones show their sentence (fuzzed in tests).
- Room-open time and memory stay within today's iPhone 16 budgets with 100 interactive messages in view (IMV-4).
- State is identical on two devices and two accounts after random op orders (property tests + a contract test).
- Element shows every root and assignment as readable text and nothing else from Interactive Messages (interop checklist, V-INTEROP-1 style).
