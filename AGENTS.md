# AGENTS.md — Halo Domain Contract

Architecture boundaries, Swift 6 strict concurrency, typed `HaloError` ports, ViewModel conventions, logging privacy, TLS, localisation, design tokens, and dependency pinning are enforced automatically by `scripts/prepush.sh` (`scripts/check-boundaries.sh`, `swiftlint --strict`, `scripts/check-tls.sh`, `scripts/check-design-tokens.sh`, `scripts/check_localisation.py`). Do not bypass them.

## Irreducible Domain Invariants
1. **Single source of truth:** Matrix state (events, receipts, room state, counts) lives on the server and SDK replica. `halo.sqlite` holds only derived, rebuildable data and explicit local intents (pending read receipts) — never a second copy of Matrix sync state.
2. **One read-state authority:** Attention, display counts, and the app badge come solely from `ReadStatePolicy` and `BadgeCalculator` in `HaloDomain`. `serverZero` may advance `notifiedThroughTs` but NEVER `readPosTs`. Pushes are synchronization hints only, never counts or truth.
3. **Honest UI:** Unconfirmed states (sending, pending bot actions, approximate counts) must look distinct from confirmed states. Never treat reaction delivery as bot-action completion or react to a todo-list message.
4. **Matrix interoperability:** Use standard Matrix spec events first; Halo-specific extensions live under `one.mbm.halo.*` and must degrade cleanly in non-Halo clients.
5. **Clean-room legal rule:** Halo is proprietary. Never read, copy, or paste Element X (AGPL-3.0) or other copyleft code, assets, strings, or layouts.
6. **Tests & verification:** Add regression tests (with injected clocks, no sleeps) for every behavior change or bug fix. Run `swift test --package-path ios/Packages/HaloCore -Xswiftc -warnings-as-errors`, `scripts/check-boundaries.sh`, and `swiftlint --strict`, and report actual results.
7. **Code comment principles:** **Code explains What. Comments explain Why. Tests prove What must remain true.** Comment non-obvious security, privacy, protocol, SDK-limit, and concurrency invariants; omit obvious narration and dead doc IDs.

## Authoritative Docs (Read On Demand)
- Choosing feature depth (small / domain / core): [FEATURE_WORKFLOW.md](docs/development/FEATURE_WORKFLOW.md)
- Read-state policy invariants: [UNREAD_STATE.md](docs/matrix/UNREAD_STATE.md)
- Architecture rationale (search, SDK patch, IMP, LifeShare, Cards, multi-account, Coin): [ARCHITECTURE_RATIONALE.md](docs/ARCHITECTURE_RATIONALE.md)
- Pinned Matrix SDK & upgrade checklist: [SDKVERSION.md](ios/SDKVERSION.md)
- Release readiness, privacy flows & licences: [SHIP_CHECKLIST.md](docs/release/SHIP_CHECKLIST.md), [APP_STORE_METADATA.md](docs/release/APP_STORE_METADATA.md), [LICENSE_COMPLIANCE.md](docs/security/LICENSE_COMPLIANCE.md)
- Local dev, App Review & Sygnal runbooks: [infra/dev](infra/dev/README.md), [infra/review](infra/review/README.md), [infra/sygnal](infra/sygnal/README.md)
