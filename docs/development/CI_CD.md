# CI/CD

Decision: D36 (Linux CI for everything that can run on Linux; Apple builds on the founder's Mac). Platform: GitHub Actions on the private repository.

## 1. Pipelines

| Workflow | Trigger | Runner | Steps | Status |
|---|---|---|---|---|
| `docs.yml` | PR, push to main | ubuntu | `scripts/validate-docs.sh` | **Phase 0** (script exists) |
| `swift-linux.yml` | PR | ubuntu + Docker `swift` image | build + test (warnings as errors) `HaloFoundation`, `HaloDomain`, `HaloTestSupport`, `HaloApplication` (the `HaloCore` package); `HaloPersistence` is in `HaloApple` (ADR-0022) and runs in the iOS Simulator tests | **M0 (in place)** |
| `boundaries.yml` | PR | ubuntu | `scripts/check-boundaries.sh` (forbidden imports, upstream types in public API); `scripts/check_localisation.py` and its tests (AC-UX-10) | **M0 (in place)** |
| `scenarios.yml` | PR touching read state, the adapter or `infra/test`; nightly; by hand | ubuntu + Docker Compose (`infra/test`) | fault proxy unit tests → `infra/test/run.sh scenarios` (S01–S22, F01–F06) → a client broken on purpose must fail F02–F06 | **in place** (M17-6) |
| `handoff.yml` | PR (every push to it) | ubuntu | `scripts/check_handoff.py commit <head sha>`: the tip commit updates `HANDOFF.md`, which has every required section (AGENTS.md §18) | **in place** |
| `secrets.yml` | PR | ubuntu | gitleaks 8.30.1, pinned by checksum, over the full history | **M0 (in place)** |
| `pushkin.yml` | PR touching `infra/sygnal/` or the pinned Sygnal version | ubuntu + Python | pushkin unit tests over Synapse notification fixtures: count-only → background push; **no payload contains `aps.badge`**; no counts in event payloads (ADR-0015) | M1 |
| `licenses.yml` | PR touching `Package.resolved`, `ios/SDKVERSION.md` or `core/` | ubuntu (+ Rust) | check out `sdk_commit` from `ios/SDKVERSION.md`, `scripts/rust-license-inventory.py --check` (inventory diff + allowlist) | **M0 (in place)** |

macOS runners aren't used by default (cost on private repos). Manual `macos-build.yml` (workflow_dispatch, TD-04) runs the full simulator suite for release candidates **[DECISION D71: Q-CI-MAC deferred, no macOS job for now; `scripts/prepush.sh` is the only Mac gate]**. The scale gate (`scripts/scale-gate.sh`, D139) runs on the dev Mac before a release candidate, not in that workflow: it needs the M17-3 fixture server (Synapse with 1,000-room accounts in Docker), which GitHub's macOS runners can't host. Its budget logic is unit-tested in prepush (`scripts/test_scale_budgets.py`).

## 2. Local validation (`scripts/prepush.sh`, in place since M0)
Handoff structure → docs validation → boundaries → design tokens → localisation → package tests (local `swift`, or the `swift:6.2-noble` Docker image) → gitleaks → SwiftLint (once
`.swiftlint.yml` exists). Steps whose tool is missing are listed as SKIPPED, never reported as passed. For adapter changes (M0b): the
simulator FFI smoke + contract tests.

The workflows run on pull requests and on pushes to `main`; work branches get CI results once a pull request is open.

## 3. Required checks on `main`
`docs`, `swift-linux`, `boundaries`, `secrets`, `handoff`, and `scenarios`. A PR can't merge with failing required checks once branch protection is enabled (collaborators phase). Until then the rule is procedural: an agent merges only when every check has passed ([AUTONOMOUS_LOOP.md](AUTONOMOUS_LOOP.md) §3, D70). Branch protection isn't available on the current GitHub plan for this private repository.

## 4. Delivery
No automatic TestFlight upload in the personal phase; the release checklist (BUILD_AND_RELEASE §4) is run locally. Revisit with Xcode Cloud or a macOS runner when external testers join (ROADMAP M22-2).
