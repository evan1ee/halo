# AGENTS.md — Halo Domain Contract

Architecture boundaries, Swift 6 concurrency, logging privacy, TLS, localisation, design tokens, and dependency pinning are enforced automatically by `scripts/prepush.sh` (`scripts/check-boundaries.sh`, `swiftlint --strict`, `scripts/check-tls.sh`, `scripts/check-design-tokens.sh`, `scripts/check_localisation.py`). Do not bypass them.

## Irreducible Domain Invariants
1. **Single source of truth:** Matrix state (events, receipts, room state, counts) lives on the server and SDK replica. `halo.sqlite` holds only derived, rebuildable data and explicit local intents (pending read receipts) — never a second copy of Matrix sync state.
2. **One read-state authority:** Attention, display counts, and the app badge come solely from `ReadStatePolicy` and `BadgeCalculator` in `HaloDomain`. `serverZero` may advance `notifiedThroughTs` but NEVER `readPosTs`. Pushes are synchronization hints only, never counts or truth.
3. **Honest UI:** Unconfirmed states (sending, pending bot actions, approximate counts) must look distinct from confirmed states. Never treat reaction delivery as bot-action completion or react to a todo-list message.
4. **Matrix interoperability:** Use standard Matrix spec events first; Halo-specific extensions live under `one.mbm.halo.*` and must degrade cleanly in non-Halo clients.
5. **Clean-room legal rule:** Halo is proprietary. Never read, copy, or paste Element X (AGPL-3.0) or other copyleft code, assets, strings, or layouts.
6. **Tests & verification:** Add regression tests (with injected clocks, no sleeps) for every behavior change or bug fix. Run `swift test --package-path ios/Packages/HaloCore -Xswiftc -warnings-as-errors`, `scripts/check-boundaries.sh`, and `swiftlint --strict`, and report actual results.

## Domain Protocol Specs
- Read state, receipts & pushes: [UNREAD_STATE.md](docs/matrix/UNREAD_STATE.md), [READ_RECEIPTS.md](docs/matrix/READ_RECEIPTS.md), [PUSH_NOTIFICATIONS.md](docs/matrix/PUSH_NOTIFICATIONS.md)
- Wire protocols: [IMP](docs/interactive-message/PROTOCOL.md), [Cards](docs/cards/PROTOCOL.md), [Coin](docs/coin/PROTOCOL.md), [LifeShare](docs/lifeshare/PROTOCOL.md)
