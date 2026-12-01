# Interactive Messages — Implementation Roadmap

> Status: proposal for review (2026-12-01; revised after D152 / [ADR-0027](../adr/0027-patched-sdk-ffi-build.md)). Each milestone is
> one feature branch and one pull request (D75), behind a Debug setting until IM-2 ships. IMQ-5 is answered (D155): IM-1+ ship in 1.0
> relative to M22. In the project [ROADMAP](../ROADMAP.md) these are milestone **M23**: IM-0 = M23-1, IM-0b = M23-2,
> IM-1…IM-6 = M23-3…M23-8, IM-7 = M23-9.

## 1. Order and dependencies

```mermaid
flowchart LR
  IM0["IM-0 Decisions + spikes"] --> IM0b["IM-0b Patched SDK build"]
  IM0b --> IM1["IM-1 Foundation"]
  IM0b -.-> M2019["M20-19 closes (GA-31)"]
  IM1 --> IM2["IM-2 Play: dice + effects"]
  IM2 --> IM3["IM-3 Express"]
  IM1 --> IM4["IM-4 Polls entry"]
  IM1 --> IM5["IM-5 Organize"]
  IM5 --> IM6["IM-6 Manage"]
  IM5 --> IM7["IM-7 Cross-room index + bot-card replacement"]
  IM6 --> IM7
```

Why this order: the patched SDK is the foundation's only external dependency, so it is proven first and on its own (it
must not change anything Halo already does). Immutable kinds (dice, effects) then exercise the send/receive/render path
with no reducer. Organize brings the reducer and update events; Manage reuses it with stricter math; the cross-room index
and bot replacement come last because they need persistence and decision changes.

## 2. Milestones

### IM-0 — Decisions and spikes (no product code)
- Founder answers IMQ-1, IMQ-4, IMQ-5, Q-SDK-HOST (the ones blocking IM-0b/IM-1); ADR "Interactive Message Protocol"
  (IMD-1…IMD-7); decisions and items moved into DECISION_LOG / OPEN_QUESTIONS.
- Spike as **contract tests only** on the prebuilt SDK: IMV-1, IMV-2 (notify-update half), IMV-8.
- **Acceptance:** ADR accepted; spikes pass 3 runs in a row and leave nothing behind (`scripts/contract-test.sh`).

### IM-0b — Patched SDK build (ADR-0027)
- Free ~40 GB on the build Mac (R4). Clone `matrix-rust-sdk` at `b93751e` outside the repo.
- Write the bindings patch (`bindings/matrix-sdk-ffi` only): `TimelineFilter::IncludeCustom { msgtypes, event_types,
  all_unknown_msgtypes }` and `Timeline::send_raw_queued(event_type, content_json) -> SendHandle`, with Rust unit tests;
  `cargo clippy -D warnings`, `rustfmt` (AGENTS §7). Store it in the repo as a reviewed `.patch` file with its SHA-256.
- Build with `cargo xtask swift build-framework` (features `sentry`, profile `small-release-stripped`); publish per
  Q-SDK-HOST; pin URL + checksum in the app's package; update `ios/SDKVERSION.md` (patch hash, build settings) and the
  licence inventory (`--check` must show no change).
- Adapter: no behaviour change yet except an opt-in path to open timelines with `includeCustom`.
- Offer the patch upstream (IMQ-8).
- **Acceptance:** V-SDKPATCH-1, -2, -3 pass (full `scripts/prepush.sh`, all adapter contract tests, scenario suite, NSE
  memory); with `all_unknown_msgtypes` on, `InteropTests.incoming` passes without its known issue (M20-19 can close).

### IM-1 — Foundation
- `HaloDomain/Interactive`: `InteractiveEnvelope`, `InteractiveKind`, `InteractiveCodec`, `InteractiveRegistry`,
  `InteractiveReducer`, `InteractiveTimelineState`, `OutgoingInteractive`, `InteractiveModule`.
- `TimelineEvent.interactive` and an `.interactiveUpdate` kind for update items; `TimelineSession.sendInteractive`
  (+ default, fake, contract test first).
- Adapter: timelines opened with `includeCustom(["one.mbm.halo.interactive.update"])`; `InteractiveEventExtractor`
  (cache) in `TimelineMapper`; `sendInteractive` via `sendWithExtraContent` (roots, notify-updates) and `sendRawQueued` (updates).
- `InteractiveMessageCoordinator` (send, pending roots and ops). `TimelineViewModel`: state per snapshot, hidden update
  items (rows and items dropped together), `TimelineRow.interactive`, unknown-kind/newer-version fallback.
- **Acceptance:**
  - Unit (Linux): codec round trips, limits, unknown kind/version → fallback; reducer de-dup/order/permission/tombstone;
    property test "any permutation of the same ops gives the same state"; fuzzed payloads never crash.
  - Adapter mapping tests: text, notice, custom update item, edited root, redacted, local echo, no key, malformed key.
  - Contract: IMV-1, IMV-2 kept as permanent tests (rerun at every SDK bump).
  - Perf: IMV-4 within today's room-open p95 and memory budgets on the iPhone 16.
  - Messages without the key render exactly as before (targeted UI tests via `scripts/prepush.sh`).

### IM-2 — Play: dice, fireworks, firecrackers
- `DiceModule` (injected RNG; `SystemRandomNumberGenerator` in production), `EffectModule`; dice card with roll animation;
  `EffectsOverlay` + `EffectPlayer`; composer entry point: the 5th attachment tab "More" (D154).
- **Acceptance:** two simulators (two accounts) see the same value; an effect plays once on live arrival, never from
  history or with Reduce Motion; Element shows the sentence (IMV-3); VoiceOver reads the result; light/dark/AX5 pictures.

### IM-3 — Express: heart, celebration, animated effects
- More effect names on the same kind; optional text; small persistent card.
- **Acceptance:** as IM-2 per effect; no more than 2 hitches during an effect on the iPhone 16.

### IM-4 — Polls in the same entry point
- The sheet's Polls item opens the existing poll composer; no protocol change.
- **Acceptance:** existing poll UI tests pass from the new entry point.

### IM-5 — Organize: checklist, todo, task assignment
- `ListModule`; list card (tick, add, assign, close) with "latest change" line; update events for ops; notify-update for
  assignment; focused-timeline "may be out of date" state.
- **Acceptance:**
  - Two accounts and a second device of one account converge after interleaved ticks sent offline and replayed.
  - A tick doesn't make the chat unread for others or change its preview (IMV-5); assignment highlights the assignee
    (IMV-7); contiguity (IMV-6).
  - A tick shows pending until its update item arrives; a failed tick offers Retry/Discard.
  - Redacting the root or an update recomputes state on all clients.

### IM-6 — Manage: spend, expenses, bill splitting
- `LedgerModule`: equal/exact splits with deterministic remainder cents, balances, fewest-transfer settle-up with a
  deterministic tie-break, voids; ledger card and add-expense sheet; unencrypted-room warning (IMQ-6).
- **Acceptance:** exhaustive unit tests of split/balance math (balances always sum to zero; no floating point); property
  tests for op permutations; two-account convergence contract test; amounts formatted per locale, fallback English (D129).

### IM-7 — Cross-room index, Activity, bot-card replacement (needs the IMQ-3 ADR)
- `InteractiveIndexStore` (HaloPersistence, append-only migration) fed by the search index's lanes plus a live listener for
  the update type (`Room.subscribeToMessageLikeEvents`), fully rebuildable; Activity view (replaces Bot Activity).
- The founder's bot sends `organize.list` roots and update events; legacy parsers render old history read-only; after the
  cutoff remove Layer 2 bot cards, `BotTaskTracker`, `BotActionCoordinator`, allowlist, `bot_task`/`bot_action` tables.
- **Acceptance:** index rebuilt from scratch equals the incremental one; Activity lists items from 300 rooms within the
  scale-gate budgets (D139); bot fixtures render as IMP cards; Layer 1 HTML rendering unchanged.

## 3. Definition of done (every milestone)
Docs in the same change (feature spec `docs/features/INTERACTIVE_MESSAGES.md` from IM-1; MESSAGING/TIMELINE cross-links;
DECISION_LOG); `scripts/validate-docs.sh`, `check-boundaries.sh`, HaloCore tests with `-warnings-as-errors`,
`HaloApple-Package` tests, targeted UI tests, gitleaks, SwiftLint 0; Rust: `cargo test`, `clippy -D warnings`, `rustfmt` for
the patch; strings localised except fallback text (`// l10n:exempt: message body sent to other clients`); HANDOFF updated
before every push (AGENTS §18).

## 4. Day 1 and Day 2 (after review)

**Day 1 — the patch**
1. Founder: Q-SDK-HOST, IMQ-1, IMQ-5; free disk space to ~40 GB.
2. Clone `matrix-rust-sdk` at `b93751e` into a directory outside the repo; confirm `cargo xtask swift build-framework`
   builds the **unpatched** tree and that its output matches the prebuilt package's API (diff the generated Swift) — the
   baseline for V-SDKPATCH-3.
3. Write the patch: `TimelineFilter::IncludeCustom` (default filter OR listed types) and `Timeline::send_raw_queued` over
   `RoomSendQueue::send_raw`; Rust unit tests for the filter (custom type in, custom msgtype in, edit/reaction/redaction
   still out); clippy and rustfmt clean. Save as a `.patch` file in the repo.
4. Start the patched build (30–60 min).

**Day 2 — prove it**
1. Point the app's package at the local build on a branch (local path, not pinned yet); fix adapter compile errors only.
2. Contract tests: V-SDKPATCH-1 (peer sends a custom update event and a custom msgtype in an unencrypted and an encrypted
   room; both appear; an edit and a reaction still don't), V-SDKPATCH-2 (queued raw send offline → kill → relaunch →
   delivered, encrypted wrapper, local echo recorded), plus IMV-1.
3. Full `scripts/prepush.sh` and all adapter contract tests on the patched build (V-SDKPATCH-3, first pass).
4. Record results in OPEN_QUESTIONS; set up hosting per Q-SDK-HOST and pin the checksum once everything is green.
