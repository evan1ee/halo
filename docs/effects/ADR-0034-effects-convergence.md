# ADR-0034 — Halo Effects Cross-Platform Convergence (iOS & Web)

**Status:** Accepted; web rendering (Decision 2, the WASM non-goal, Slice 3) superseded on 2027-01-01, see [Amendment](#amendment-2027-01-01--halo-web-plays-the-halo-emoji-engine)  
**Date:** 2026-12-21  
**Baseline:** iOS `evan1ee/halo-emoji` `0.5.0` (34 Schema 5 effects) vs. Halo Web (`web/src/features/effects/`, 20,072 lines, 119 legacy imperative effects)

---

## Context

iOS extracted its effects engine into the first-party repository `evan1ee/halo-emoji` (currently pinned at `0.5.0`), split into:
- **Portable core & spec (`HaloFXCore`, `spec/`):** Schema 5 JSON recipe format (`spec/recipe/v5/recipe.schema.json`), 34-effect official catalogue (`spec/catalogue/v1.json`), 338-entry cross-platform Capability Registry (`spec/capabilities/registry.json`, `platforms/web.json`), deterministic `SplitMix64`/noise/variation (`experience_core_v1.json`, `send_seed_v1.json`), and portable audio synthesis.
- **Native Apple backends (`HaloFXVisual`, `HaloFXAudio`, `HaloFXHaptics`, `HaloFXUI`):** Metal compositor (`EffectMetalCompositor`, `.metal` shaders), CoreText, AVFoundation, and CoreHaptics.
- **Portable Web core (`packages/web/core` = `@halo-fx/core`):** DOM-free TypeScript implementing `SplitMix64`, `experienceCore` (variation v1/v2), `messageEffect` (ADR-0031), and `performancePlan`.

Meanwhile, Halo Web (`web/src/features/effects/`) still carries **20,072 lines** (64% of `web/src/`) of the pre-extraction imperative Canvas 2D engine (`effectRenderer.ts`, `effectTextFormation.ts`, `effectAudio.ts`, `effectHaptics.ts`, and 119 hand-coded choreographies in `library/*.ts`). Audit findings:
- **Catalogue drift:** Only **2 of 34** official `halo-emoji` v1.0 effects (`mind_blown`, `rocket_launch`) exist in Web's `EFFECT_CATALOG`; **32 of 34** effects sent by iOS `0.5.0` are unknown on Web and fall back to plain text.
- **Wire drift:** Web's `decodeEffect()` ignores ADR-0031 `variation` and ADR-0013 custom `recipe` payloads (<= 32 KB).
- **Clean consumer seam:** Only 4 files outside `web/src/features/effects/` import from it (`App.tsx`, `HaloComposerModals.tsx`, `TimelineView.tsx`, `matrixStore.ts`).
- **Web capability reality:** In `halo-emoji/spec/capabilities/platforms/web.json`, 8 capabilities are implemented (`variation.profile.*`), 2 are permanently `unsupported` (`render.metal.softfill`, `render.metal.compositor`), and 328 are `planned`.

---

## Problem

How should Halo converge iOS and Web effects so both platforms share one catalogue, wire format, recipe schema, and deterministic variation semantics without sacrificing native rendering quality or carrying 20k lines of duplicated choreographies indefinitely?

---

## Considered Alternatives

| Criterion | Option A: Shared Recipe Schema + Portable Core + Separate Native Renderers | Option B: Shared Cross-Platform Runtime (WASM / Unified WebGPU-Canvas) | Option C: Independent iOS and Web Engines |
|---|---|---|---|
| **Rendering quality** | **High** — iOS keeps Metal 120Hz shaders & CoreHaptics; Web uses idiomatic Canvas 2D / WebGL2 | **Medium/Low** — lowest-common-denominator visuals; loses iOS Metal/CoreText/CoreHaptics ergonomics | **High locally, diverged globally** — visuals drift per platform |
| **Performance** | **High** — zero WASM bridge overhead; Web avoids adding MBs atop its existing 7.8 MB `matrix_sdk_crypto_wasm_bg.wasm` | **Lower on Web** — large WASM bundle + JS/WASM boundary copies; poor cold-start on mobile Web | **High** |
| **Maintenance cost** | **Low long-term** — 1 recipe per effect (JSON), 1 capability registry, 1 conformance suite; only renderer primitives live per platform | **Medium-High** — complex cross-compilation toolchain, FFI/WASM glue, debugging friction | **Very High** — 2× authoring for every effect, already caused 32/34 catalogue drift |
| **Schema compatibility** | **Native** — Schema 5 + capability gate enforced identically on iOS & Web | **Native** — single validator, but couples schema upgrades to runtime binary releases | **Weak** — already diverged on ADR-0031 `variation` and ADR-0013 `recipe` |
| **Audio behavior** | **Native** — shared cue/synth spec, native AVFoundation (iOS) and Web Audio API (Web) | **Complex** — AudioWorklet + WASM memory plumbing, Safari autoplay quirks | **Duplicated** — 893-line Web synth drifts from `HaloFXAudio` |
| **Feature completeness** | **Incremental** — legacy 119 effects stay playable while Schema 5 runner rolls out slice-by-slice | **All-or-nothing** — huge upfront rewrite before shipping | **Stalled** — Web stuck on legacy 119, missing 32/34 v1.0 effects & custom recipes |
| **Long-term velocity** | **High** — new effects authored once as Schema 5 JSON ship to both platforms | **Medium** — blocked by cross-platform graphics lowest common denominator | **Low** — every new effect requires porting to 20k-line imperative TS |

---

## Decision

**Adopt Option A: Shared Recipe Schema (v5) + Shared Spec/Conformance/Portable Core + Separate Native Rendering Engines.**

1. **Single source of truth for semantics & data (`evan1ee/halo-emoji`):**
   - Recipe Schema v5 (`spec/recipe/v5/recipe.schema.json`), official catalogue (`spec/catalogue/v1.json`), capability registry (`spec/capabilities/registry.json`, `platforms/web.json`), and conformance vectors (`experience_core_v1.json`, `send_seed_v1.json`, `schema_v5_validation_v1.json`) govern both platforms.
   - Portable deterministic logic (`SplitMix64`, noise, variation v1/v2, ADR-0031 wire codec, `applyPerformance`) is shared via `@halo-fx/core` (`halo-emoji/packages/web/core`) on Web and `HaloFXCore` on iOS.
2. **Separate native rendering backends:**
   - **iOS:** Keeps `HaloFXVisual` (Metal shaders + CoreText), `HaloFXAudio` (AVFoundation), and `HaloFXHaptics` (CoreHaptics).
   - **Web:** Retains native Canvas 2D (with optional WebGL2 acceleration later), Web Audio API, and Vibration API, driven by a Schema 5 recipe runner built incrementally behind the existing 4-file Web consumer seam.
3. **Fail-closed capability gate:**
   - Recipes requiring `unsupported` (e.g., `render.metal.*`) or not-yet-implemented Web capabilities must be rejected cleanly with typed reasons and fall back to the `m.text` message body or declared `requires.fallback` — never silently degraded or half-played.

---

## Explicit Non-Goals

- **No Web/Metal renderer unification** and no shared WASM graphics/shader runtime.
- **No legacy schema (v4) or legacy archive retention:** Halo is in pre-release development, not a final product release. Neither iOS (`HaloFXArchive`, legacy non-v1.0 `EffectCatalog` IDs) nor Web (the 119-effect legacy imperative library in `web/src/features/effects/library/*.ts`) needs backwards compatibility with pre-Schema-5 effects.
- **No changes to Matrix `express.effect` v1 envelope** (`version: 1` remains the wire container for Schema 5 built-in and custom effects).
- **No duplicate hand-maintained capability lists** in Halo Web; Web reads directly from the canonical `halo-emoji` platform capability snapshot.

---

## Migration Boundaries (Incremental Slices)

1. **Slice 1 (Completed — Wire & Schema 5 Contract Convergence):**
   - Converge Web `express.effect` codec (`web/src/domain/interactive/effect.ts`) with ADR-0031 (`variation: 2`) and ADR-0013 (`recipe` <= 32 KB).
   - Add Schema 5-only structural validator (explicitly rejecting `schema !== 5`) + fail-closed Web capability gate backed by the canonical `halo-emoji` Web capability snapshot.
   - Commit cross-platform conformance tests (`send_seed_v1`, `schema_v5_validation_v1`).
2. **Slice 2 (Package Wiring & 34-Effect Catalogue Convergence):**
   - Consume `@halo-fx/core` (`halo-emoji/packages/web/core`) to replace duplicated `splitMix.ts` and `experienceCore.ts`.
   - Drop legacy archive IDs on iOS (`HaloFXArchive` and the 181 legacy IDs in `EffectCatalog.swift`) and align both iOS and Web catalogues strictly to the 34 official `halo-emoji` v1.0 effects (`spec/catalogue/v1.json`).
3. **Slice 3 (Web Schema 5 Recipe Runner & Legacy Engine Removal):**
   - Implement a Web Canvas 2D Schema 5 recipe runner behind `EffectPlayer.tsx` for the 34 v1.0 effects and valid custom recipes, updating `platforms/web.json` capabilities as primitives land.
   - Delete the superseded ~20k-line legacy imperative Web engine (`web/src/features/effects/library/*.ts` and legacy-only helpers) once the 34 v1.0 Schema 5 effects render on Web — no archive compatibility layer required.

---

## Compatibility Requirements

- **Wire format:** `express.effect` v1 (`effect`, `seed`, `intensity`, `text`, optional `variation`, optional `recipe` <= 32 KB UTF-8). Missing `variation` decodes as `1`; malformed `seed`/`intensity`/`variation` fall back cleanly per `send_seed_v1.json`.
- **Fallback safety:** Unknown built-in effect IDs without a valid supported recipe return `null` from `decodeEffect()` so the timeline renders the Matrix `m.text` fallback body cleanly.
- **Determinism:** Identical `(effect, seed, variation, intensity)` inputs produce identical seed/variation outputs on iOS and Web.

---

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Private `evan1ee/halo-emoji` repo cannot be fetched directly in public/unauthenticated Web CI | Commit versioned conformance & capability snapshots in `web/src/domain/interactive/conformance/` (matching `experience_core_v1.json` precedent) until `@halo-fx/core` is published to a CI-accessible registry. |
| Visual/audio parity expectations vs. Metal-only passes (`render.metal.*`) | Capability Registry explicitly marks `render.metal.*` as `unsupported` on Web; recipes that require them fail closed or declare a portable fallback. |
| Dual-engine maintenance during transition (Slices 1–3) | Strict 4-file consumer seam (`EffectPlayer`, `EffectCard`, `playbackCoordinator`, `effect.ts`) isolates legacy engine from UI; no new imperative effects added to `web/src/features/effects/library/`, and legacy engine is deleted outright in Slice 3 with no archive bridge. |

---

## Acceptance Criteria

- [x] ADR-0034 recorded and linked from `docs/ARCHITECTURE_RATIONALE.md`.
- [x] Web `express.effect` codec passes `send_seed_v1` wire conformance vectors (ADR-0031) and enforces ADR-0013 32 KB recipe limit.
- [x] Web Schema 5 validator passes all 8 `schema_v5_validation_v1` fixtures and rejects unsupported schema versions and unsupported/unimplemented Web capabilities without silent degradation.
- [x] Zero regressions in existing Web tests (`vitest`), typecheck (`tsc`), lint (`eslint`), production build (`vite build`), and Halo docs/boundary/core gates.

---

## Amendment 2027-01-01 — Halo Web plays the Halo Emoji engine

**Problem.** The same effect looked like a different effect on Web and iPhone. Web drew recipes with its own Canvas 2D runner, which has no expressions, actions, camera, lighting, distortion or bloom and draws nearly every `fx.*` as one round glow; its 34 recipe copies had also stayed at 0.5.0. Over 34 effects × 3 moments (dark, Normal) its frames differed from the iOS renderer's by a mean of 33–152 of 255. A second renderer written by hand can't keep up with the first.

**Decision.** Web plays effects with halo-emoji's own web player: the same Swift core compiled to WebAssembly, drawing with WebGPU, or WebGL 2 where that is missing. It is vendored, because the built engine is neither in halo-emoji's git nor published: code in `web/vendor/halo-emoji`, assets in `web/public/halo-emoji/<digest>`. The same frames now differ by a mean of at most 0.126 of 255. On a light page, at Epic and with a 64-bit seed, the mean is at most 0.366, which is rounding.

**Reverses.** This ADR rejected a shared WASM runtime for its size and its lowest-common-denominator visuals. The engine has since been built and measured: iOS keeps Metal and CoreHaptics untouched, and the vendored assets are about 5.6 MB, fetched when the first effect card appears rather than at startup.

**Rules.**
- The vendored version equals the version iOS pins. `haloEmojiStage.test.ts` fails when they differ or when the engine is older than its sources.
- Update both folders with halo-emoji's `npm run pack:host --workspace packages/web/player -- <halo>/web/vendor/halo-emoji <halo>/web/public/halo-emoji`, and copy its `spec/capabilities/platforms/web.json` to `web/src/domain/interactive/conformance/web_capabilities.json`. Never edit the vendored files.
- Where no GPU is available, Web shows the message as plain text. It never falls back to a different drawing of the effect.
- The Canvas 2D runner no longer draws. `schema5Compiler.ts` still times Android vibration.
