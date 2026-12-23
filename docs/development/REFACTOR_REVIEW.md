# Refactoring review

Working document for the `refactor/deep-review` branch, from commit `7059d5af`. Delete it once the items are done or declined.

**Method:** size and churn ranking, then close reading of the hotspots. Findings come from reading code; none was reproduced
in a running app. Levels are those of [FEATURE_WORKFLOW.md](FEATURE_WORKFLOW.md).

**Baseline:** HaloCore 431 tests, boundaries, SwiftLint, web `tsc -b`, ESLint (2 warnings) and 62 web tests all pass.
HaloApple and UI tests were not run.

**Not reviewed in depth:** effect renderers (iOS and web), Settings, Stickers, Onboarding, the extensions, and scripts.

## Overall

The iOS layering is sound: boundaries are enforced, there are no TODOs, and suppressions are justified. The debt is
concentrated in four places: the app's root view, the Timeline view model, copied adapter plumbing, and the web client, which
is well behind iOS in structure and in some guarantees.

## A. Defects found on the way (fix before refactoring)

| # | Finding | Where | Level |
|---|---|---|---|
| A1 | **Sending fixed on this branch; receiving is open** ([design](../security/WEB_ENCRYPTED_ATTACHMENTS.md)). Attachments are uploaded unencrypted, also in encrypted rooms: the file goes up as is and the event carries a plain `url`. Received encrypted attachments (`content.file`) are never read, so they show as text only. | `web/src/matrix/client.ts` `sendMediaFile`; `web/src/stores/matrixStore.ts` `mediaUrl` | 3 |
| A2 | Restore with a recovery key calls `restoreKeyBackupWithPassphrase`, which derives a key from the text instead of decoding it. A real recovery key cannot work; where the backup has a passphrase salt, a wrong key is also stored. | `web/src/matrix/client.ts` `restoreBackupWithRecoveryKey` | 3 |
| A3 | Web Coin reports `complete` when chain entries are undecryptable, redacted or orphaned. iOS marks these `incomplete` or `degraded` (`classifyLeftovers`). The web can show a stale balance as confirmed. | `web/src/domain/coin/reducer.ts` | 3 |
| A4 | `refreshActiveTimeline` awaits the reducers, then writes without checking the room is still selected. Switching rooms quickly can show one room's messages under another. | `web/src/stores/matrixStore.ts` | 1 |
| A5 | `sendReadReceipt` swallows errors, then the read intent is stored as `confirmed: true`. It also sends a threaded receipt (`unthreaded = false`) where its comment promises unthreaded. | `web/src/matrix/client.ts`, `markActiveRoomRead` | 3 |
| A6 | `npm run typecheck` checks no files: the root config has `files: []` and needs `tsc -b`. The build step still type-checks, so CI is covered only by that. | `web/package.json` | 1 |
| A7 | The `LocalEchoUpdated` listener is anonymous and never removed on unbind. | `web/src/stores/matrixStore.ts` `bindClient` | 1 |
| A8 | The Coin outbox lives in the rebuildable search index. `clear()` and damage recovery delete the whole file, so an entry sent but not yet seen on the chain is forgotten, and the coordinator could then write a second entry at the same position. Move it to `halo.sqlite`, where the Badge outbox is. | `SearchIndexStore.swift` `discard` | 3 |

## B. Refactoring opportunities, ranked

### B1. One timeline mirror in the Matrix adapter (small effort, low risk)
`CoinTimelineMirror` and `HaloBadgeTimelineMirror` differ only in the event type. `HistoryMirror` and `GalleryCollector` repeat
the same state, apply and `settle` code. The SDK-diff-to-`ListDiff` switch exists four times.

- Add a generic `TimelineMirror<Element>` with a convert closure and an injected sleep (`GalleryCollector` already has one), and
  one `ListDiff` mapping. Keep `waitForKeys` and `slice` as search-only extensions. Keep the gallery's shorter wait limits.
- Share the `jsonObject` and `m.reference` helpers of the Coin and Badge extractors, and the bounded cache of the
  Interactive and Life extractors.
- Gain: about 150 fewer lines, and one place to fix the timing-based `settle`.

### B2. One authenticated HTTP client in the adapter (small effort, medium risk)
`ClientServerGET` refreshes an expired token on a 401. Password, devices and keywords each build their own request, URL check,
transport and status mapping. The devices list and keywords go straight to `unauthorized` on a 401, with no refresh and retry.

- Extend `ClientServerGET` to a `ClientServerRequest` with method and body, and one status-to-`HaloError` mapping.
- Extract the two-step password authentication shared by change password and sign out devices. Its first 401 is a challenge,
  so it must bypass the refresh path.

### B3. Split `matrixStore.ts` (medium effort, highest web value)
`refreshActiveTimeline` is about 320 lines and mixes SDK access, normalising, reducing, indexing and view mapping. It has no unit
tests. The badge event-type list is repeated three times. Edits and replies read relations two ways: the first pass merges the
wire relation, the second does not, so edits in encrypted rooms may show as extra messages.

- Extract pure functions: `normaliseEvent`, `collectTimeline`, `reduceInteractive` and `toTimelineItem`. Test them without the SDK.
- Leave the store with subscriptions, selection and state. Drop the unused `rawEvent` field.
- Fix A4 and A7 as part of this.

### B4. Shared conformance vectors for Coin, Badge, interactive messages and read state (medium effort, Level 3)
Only effects have cross-platform vectors. The other reducers are hand-written twice, and A3 is what that drift looks like.

- Export JSON vectors from the iOS fixtures into one shared folder and run them in both test suites, as the effects do.
- Start with Coin: complete, incomplete, degraded, forked and takeover ledgers.

### B5. Break up `RootView` in `HaloApp.swift` (medium effort, medium risk)
The file is 1,315 lines; `RootView.body` alone is about 310, with some 20 `@State` values and three separate `scenePhase` handlers.

- First move whole types to their own files: `PushDelegate`, `TimelineScreen`, `RoomDetailsScreen`, `ThreadScreen`,
  `HaloCommands`, `OwnProfileCache`. This is mechanical.
- Then group the body into modifiers: app lock and privacy cover, scene lifecycle, matrix links, sheets.
- Replace the sheet booleans with one `Identifiable` enum. Order matters in the scene-phase handlers, so move them unchanged and
  cover them with the App Lock UI tests.

### B6. Slim `TimelineViewModel` (large effort, medium risk)
Child models exist, but about 49 members only forward to `composer` or `mediaState`, so the split has not reduced the surface. Another
12 dependencies are set after `init`, and a missed one silently hides a feature.

- Extract `TimelineLifecycleModel` (banner, leave, forget, cancel request): self-contained, five closures.
- Extract `TimelineNavigationModel` (landing, jumping, focus, unread marker, detached count). It interacts with receipts, so do it alone.
- Pass a `TimelineDependencies` value to `init` in place of the optional closures.
- Point views at the child models directly and delete the forwarders, one child at a time.
- Move `collapsingStateRuns` and `groupingRuns` to the tests: production uses only `buildRows`, and they are its test oracle.

### B7. Split `SearchIndexStore` by projection (small effort, low risk)
One 863-line file holds the message index, cards, lists and ledgers, the Coin projection and the Coin outbox. Move each to an
extension file over the same database pool; do not change the schema. Handle the outbox separately (A8).

### B8. Split `HaloUITests.swift` (small effort, low risk)
66 tests and shared helpers sit in one 4,280-line class, the third most changed file in 60 days. Move the helpers to a base class
and split by area. `HALO_UI_TESTS` in `scripts/prepush.sh` assumes one class name, so update it in the same change.

## C. Looked at and best left alone

- **Merging the Coin and Badge services.** They look parallel but have different write models: Coin settles a chain through one
  coordinator, Badge anchors in room state. Share the plumbing (B1), not the domain.
- **`MatrixSessionPort`.** Long, but the generation checks tie its parts together. Only the delegates and keychain types at the end
  are worth moving out.
- **The repeated `HaloError` rethrow** (28 places). A wrapper saves little and complicates typed throws.

## Suggested order

1. A1 to A3, A5 and A8, each designed and approved first (Level 3).
2. A6, then B3 with A4 and A7.
3. B1, B7, B8 and the file moves of B5: mechanical, one PR.
4. B4, starting with Coin.
5. B2, then the rest of B5, then B6 in steps.
