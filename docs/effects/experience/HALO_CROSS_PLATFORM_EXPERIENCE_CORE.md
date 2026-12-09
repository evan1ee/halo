# Halo Effects: Cross-Platform Experience Core

**One Effect Definition. One Experience Instance. One Deterministic Simulation Specification. Multiple Native Rendering Backends.**

Tags: [V] exists and is verified, [P] planned.

## 1. Decision (2026-12-09)

**Shared specification plus conformance vectors, with a native core per platform** (decided by the product owner). The Swift core on iOS and a TypeScript core on Web both implement this specification. Both prove it against the same committed vectors in `conformance/`. Swift→Wasm and a Rust shared core were considered and not chosen; the trade-offs are kept in the next sections. The core layer exists on both platforms: iOS (`EffectNoise`, `EffectVariation`) and Web (`web/src/features/effects/experienceCore.ts`, with the existing `splitMix.ts`). Both pass the same vectors: `EffectVariationTests.conformance` on iOS and `experienceCore.test.ts` (vitest) on Web. The Web core is not yet wired into the Web player, and no WebGPU renderer exists (§7).

## 2. Platform-independent [V unless marked]

| Piece | Form | Status |
|---|---|---|
| Effect definition | Recipe JSON, schema 3 ([Recipe Specification](HALO_EXPERIENCE_RECIPE_SPECIFICATION.md)); names of sounds and feelings, no framework types | [V] on iOS |
| Experience instance | A seed plus an `EffectVariation` (Codable, `currentVersion` 1) | [V] |
| RNG | SplitMix64; `EffectNoise.derive(seed, salt)`; named streams | [V] |
| Variation | Profiles, ceilings, event energy, response curves ([Variation Specification](HALO_PROCEDURAL_VARIATION_SPECIFICATION.md)) | [V] |
| Noise | Seeded value noise and fbm | [V] |
| Timeline | Acts, beats, time references, remap, resolution rules ([Timeline Design](HALO_MULTIMODAL_TIMELINE_DESIGN.md)) | [V] on iOS; remap + sound/touch refused until the inverse remap exists |
| Preference resolution | Pure function of preferences, system state, restrictions, defaults ([Preferences](HALO_EXPERIENCE_PREFERENCES_SPECIFICATION.md)) | [V] on iOS |
| Versioning | Recipe `schema`, variation `version`, conformance file `version` | [V] |

The composition itself (modules that turn blocks into a script) is Swift on iOS. A second platform needs an equivalent that gives the same script for the same recipe and seed; that equivalence is not specified or tested yet [P].

## 3. Per platform

| Concern | iOS [V] | Web [P] |
|---|---|---|
| Picture | SwiftUI `Canvas` (CPU). Metal renderer: shared context only, renderer not built | WebGL2 or WebGPU with WGSL shaders |
| Audio | `AVAudioEngine`, offline-rendered buffer | Web Audio |
| Haptics | Core Haptics | Vibration API where available; many browsers have none |
| Clock | `CACurrentMediaTime` host time | `performance.now()` / `AudioContext` time |
| Device facts | GPU family, thermal state, Low Power | Adapter limits, no thermal API |

## 4. Capability spec

Each backend declares what it can do; the resolver and recipe `requires` (only `optional` or `preferred`) degrade around gaps.

| Capability | iOS today | Web (planned) |
|---|---|---|
| Soft-fill particles, hard shapes, flashes, shakes | Yes (CPU) | Needed |
| Light and Surface passes (swirl, lens, shockwave, …) | Live on iOS through SwiftUI shaders (`EffectPasses.metal`); substitutes where a tier drops them | WGSL equivalents needed |
| Procedural voices (52) | Yes | Must be re-implemented to match |
| Looped, enveloped events | Yes | Needed |
| Transient and continuous haptics | Yes (hardware iPhone) | Optional |
| Gesture responses | Yes | Needed |
| Quality tiers (`mobile`, `high`, `experimental`) | From GPU family, thermal, Low Power | Map from adapter limits [P] |

## 5. Conformance vectors [V]

`docs/effects/experience/conformance/experience_core_v1.json` (version 1) holds, as hex strings and doubles:
- `splitmix`: 5 seeds, 4 outputs each (seed 0 starts `e220a8397b1dcdaf`, the published reference);
- `derive`: stream derivation for 5 (seed, salt) pairs, including the playback, event and temporal salts;
- `noise`: value noise and fbm samples;
- `variation`: 9 instance variations (3 profiles × 3 seeds) with their event energies and temporal values.

Process:
1. `EffectVariationTests.conformance` compares iOS output with the file and fails on any divergence (doubles within 1e-12 relative).
2. A new core must reproduce the file exactly before it ships.
3. A deliberate change bumps the relevant version, then the file is regenerated with `TEST_RUNNER_HALO_WRITE_CONFORMANCE=1` and the diff is reviewed.

What the file does **not** cover: recipe composition, script contents, audio samples, haptic patterns and rendered pixels. Those would need their own vectors or goldens [P].

## 6. Options considered for sharing the core

| | A. Shared spec and vectors, two native implementations | B. Swift compiled to Wasm | C. A separate shared core (for example Rust or C++) |
|---|---|---|---|
| Single source of logic | No: two codebases kept equal by vectors | Yes, if the Swift code is portable | Yes |
| Fits current iOS code | Unchanged | Needs Foundation, Observation and SwiftUI separated out | iOS composition rewritten or bridged |
| Web bundle and startup | Small, native JS or TS | Adds a Wasm runtime and Swift stdlib size | Smaller Wasm than Swift, plus a bridge |
| Toolchain and CI | Existing, plus a Web test runner | Swift Wasm toolchain, a second build target | New language and build in both apps |
| Drift risk | Caught only where vectors exist | Low for shared code | Low for shared code |
| Debugging on device | Native on each | Wasm boundary on Web | FFI boundary on iOS |
| Maturity risk | Low | Depends on the Swift Wasm toolchain state | Low, but new to the team |

Not weighed here: schedule, staffing, and the Web port timing (planned after 500 effects, iOS first).

## 7. Not done [P]

- Wiring the Web core into the Web player (instance variation applied at creation, as `ExperienceSession` does on iOS).
- Any WebGPU renderer.
- One JSON encoding for a stored variation: iOS `Codable` writes UInt64 seeds as JSON numbers, Web writes decimal strings (JS numbers cannot hold them exactly). Pick strings on both before variations travel between platforms.
- Conformance for composition, audio and haptics.
- Conformance vectors for composition (recipe + seed → script), so the Web core can prove the same script.
