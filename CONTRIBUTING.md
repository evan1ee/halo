# Contributing to Halo

Halo is proprietary software ([LICENSE](LICENSE)). Follow [AGENTS.md](AGENTS.md).

## Clean-Room Policy
- Element X is AGPL-3.0: never read its source while working on Halo, never copy its code, strings, assets, icons, or layouts, and never paste copyleft code into prompts.
- Allowed references: Matrix specification/MSCs, `matrix-rust-sdk` (Apache-2.0), and observed black-box client behavior.
- External dependencies must be pinned to an exact version and approved in `scripts/allowed-deps.json` (no GPL/LGPL/AGPL/SSPL/BUSL).
