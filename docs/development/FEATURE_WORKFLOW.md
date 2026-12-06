# Feature Workflow

Product intent → UX exploration → architecture review → plan → implementation → verification → knowledge capture.
Depth scales with risk. Documentation supports development; it is not a deliverable of every feature.
Rules already enforced by `scripts/prepush.sh` and the invariants in [AGENTS.md](../../AGENTS.md) are not repeated here.

## Choosing a level

Pick the highest level any one criterion reaches. When unsure between two, take the higher and say why.

| Level | Use when | Ask the human first? |
|---|---|---|
| 1 Small | Localized UI or behavior change inside one existing module; no new persistence, event type, or dependency | No |
| 2 Domain | New business domain, or a feature crossing modules or layers (new model, event flow, persistence, integration) | Only for product questions the code cannot answer |
| 3 Core | Touches E2EE, Matrix protocol or custom `one.mbm.halo.*` events, multi-account, sync, read-state/badge authority, financial ledger (Coin), security, privacy, or data migration | Yes: approval of the design before any implementation |

Reaching Level 3 on any single criterion is enough, even for a small diff.

## Level 1: implement directly
1. Restate the requested behavior; inspect the relevant code and nearby patterns.
2. Implement. No spec.
3. Add a regression test for any behavior change, then run focused tests plus the relevant regression checks.

## Level 2: plan, then stage
1. Clarify product behavior and the MVP boundary. Explore key UX states (empty, loading, unconfirmed, error, offline) per AGENTS.md invariant 3.
2. Inspect existing architecture and reusable components before proposing any new abstraction.
3. Write a concise plan (in the PR or chat): affected modules, data model, event flow, persistence, integration points, stages, and open assumptions.
4. Implement in stages that each build and pass tests on their own. Tests land with the stage.
5. Capture only decisions that code and tests cannot carry (see Documentation). A short design doc is justified only if it will still be useful in six months.

## Level 3: design, approve, then build
1. Produce a complete technical design before writing code: state machines, event schemas, invariants, failure handling, security/privacy/compatibility/migration risks, rejected alternatives.
2. Record decisions in the authoritative doc for that area (extend an existing one such as `docs/matrix/UNREAD_STATE.md` or `docs/ARCHITECTURE_RATIONALE.md` before creating a new file).
3. **Stop for explicit human approval.** Do not implement on silence.
4. Implement incrementally with integration and regression tests, including multi-device or multi-account behavior where relevant.
5. Update the doc if implementation diverged from the approved design, and flag the divergence to the human.

## Agent rules (all levels)
- Understand the intended outcome before choosing an implementation.
- Inspect existing code first; prefer existing Halo architecture and dependencies.
- Name the affected modules and integration boundaries.
- Separate confirmed facts from assumptions; do not invent requirements.
- Do not silently change product behavior or architecture.
- Preserve unrelated working-tree changes.
- Review the whole diff before declaring completion.
- Report actual test and build output, and any incomplete work or unresolved risk.

## Documentation
Write a doc only for knowledge that cannot be reliably inferred from code and tests:
- architectural decisions and rejected alternatives
- custom Matrix event protocols and compatibility rules
- security and privacy boundaries
- data-consistency and synchronization invariants
- SDK limitations and required workarounds
- migration and operational procedures

Do not write permanent docs for ordinary implementation detail, UI descriptions, or code narration.
Code explains What. Comments explain Why. Tests prove What must remain true.
