# Scheduled Send

Decision: [ADR-0042](../ARCHITECTURE_RATIONALE.md). Approved by the founder on 2026-12-26: the design, marking the chat unread (section 5),
and cancelling at sign-out with a warning (section 6).

## 1. What it does
Hold Send, choose a time, and the homeserver sends the message then, also when the phone is off. It uses delayed events
([MSC4140](https://github.com/matrix-org/matrix-spec-proposals/pull/4140)). Where the server doesn't offer them, nothing is shown.

iOS only; text, mentions, replies, bold and code. Not included: attachments, edits, threads, other Markdown (the SDK can't hand Halo the
content it builds), repeating messages, messages scheduled on another device, Halo Web.

**Server setup (Synapse):** delayed events are off by default. `max_event_delay_duration: 30d` in `homeserver.yaml` turns them on and
sets how far ahead a message can be scheduled; `msc4140_max_delayed_events_per_user` (100) limits how many. Halo reads both from the
server's capabilities and remembers them. `infra/dev` and `infra/test` have it on.

## 2. Facts the design rests on
Observed on Synapse 1.165.0 with `max_event_delay_duration: 30d`, 2026-12-26 (`infra/test/run.sh scheduled` repeats the main ones):

| Fact | Consequence |
|---|---|
| The capability `org.matrix.msc4140.delayed_events` gives `max_delay_ms` and `max_scheduled` (30 days, 100) | It decides whether the feature is shown and the last date offered |
| Each entry of the list (`delayed_events`) has `delay_ms` and `delayed_since_ts`, and no send time | Halo Web shows the sum of the two as the send time |
| A sent message carries `unsigned["org.matrix.msc4140.delay_id"]`, for its sender's devices only | Proof that it was sent |
| After sending, cancelling or failing, the server answers 404 and says no more | 404 alone never means "sent" |
| The sender was removed from the room: the message is dropped, the error is only in the server's log | Halo must find out and say so |
| Signing out does not stop it | Halo cancels first (section 6) |
| The server was down at the time: sent on start, with the scheduled time as `origin_server_ts` | Lateness can't be read from the timestamp |
| An own message leaves the server's unread count as it was | Section 5 |

From the source, not provoked: Synapse doesn't retry a failed send, and a crash between sending and forgetting can send twice.
The SDK encrypts when the message is scheduled, not when it is sent.

## 3. States
A row is written before the request, so a crash never loses the text.

| State | Meaning | Next |
|---|---|---|
| `scheduling` | No clear answer: the server may or may not have it | `scheduled` when the server's list has it; `notSent` after 60 s when neither the list nor the chat has it |
| `scheduled` | The server confirmed it | `checking` when it is gone from the server's list |
| `cancelling` | Cancelling asked for, no clear answer | row removed once the server doesn't have it; asked again otherwise |
| `checking` | Gone from the list, or cancelling found nothing | row removed when the chat has the message with its `delay_id`; `notSent` when it still hasn't after 60 s |
| `notSent` | Not in the chat, can't tell, or cancelled because the chat got encrypted | the person edits or removes it |

- **Refused** by the server: no row stays and the text stays in the message field.
- **Never scheduled again by itself.** After an unclear answer a second request could send twice.
- **Matching after a lost answer:** the SDK doesn't return its transaction ID, so an entry is recognised by room and exact `delay_ms`.
- **When it checks:** at launch, on coming to the front, in the background refresh, when the list opens, and shortly after a due time
  while Halo runs. One request covers all rows.
- When the chat can't be read far enough back, the row says that Halo can't tell, not that it wasn't sent.

## 4. Modules
| Module | Added |
|---|---|
| `HaloDomain` | `ScheduledMessage`, its state machine, `ScheduledSendPort`, `ScheduledMessagePort` |
| `HaloApplication` | `ScheduledSendCoordinator`, one per account, clock injected |
| `HaloPersistence` | Migration `v17-scheduled-message`; text and mentions encrypted with the account's `FieldCipher`. No key: the feature is off |
| `HaloMatrixAdapter` | `sendDelayedEvent` and `updateDelayedEvent` of the SDK; capability, list and proof through `ClientServerAPI`. No SDK patch |
| `FeatureTimeline` | Menu on the send button, time picker, a line above the composer ("1 scheduled"), the list |

The table is a local intent like `coin_outbox`, not a copy of Matrix state (AGENTS.md, invariant 1). A scheduled message never appears
in the timeline before the server sent it (invariant 3).

## 5. Read state
Rule E1b ([UNREAD_STATE.md](UNREAD_STATE.md)) takes an own latest message as proof that the chat was read, and the SDK resets its counts
there. A message that sends itself proves nothing: what came in overnight would lose its unread mark.

When Halo finds a scheduled message in the chat, the server still counts unread messages there, the chat notifies about all messages, and it
isn't open on screen, Halo marks the chat unread (`m.marked_unread`, rule E5). `ReadStatePolicy` doesn't change and other clients see it too.
**Cost:** a dot instead of the number, set when Halo next runs. Reading the chat clears it.

## 6. Privacy and safety
- The server learns that a message is planned, for which room and when. In an encrypted room it doesn't learn the text.
- Someone who joins after scheduling can't read the message. The picker says so in encrypted groups.
- If a room became encrypted after scheduling, the waiting message is still cleartext: Halo cancels it and shows it as not sent.
- **Signing out** cancels the account's waiting messages first and says how many. Offline this can't work; the dialog says they will
  still be sent.
- Only counts and states are logged.

## 7. Rejected
- **A queue on the phone, or background refresh:** iOS decides when it runs, if at all.
- **Waking the phone by push:** background pushes may be dropped, and a Halo service would learn everybody's plans.
- **Editing on the server:** there is no such call. Edit cancels, waits for the confirmation, and puts the text back in the composer.
