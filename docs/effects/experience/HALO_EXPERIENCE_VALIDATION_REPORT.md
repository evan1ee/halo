# Halo Effects: Experience Validation Report

Date: 2026-12-09. Branch `feat/effect-modules`. **Simulator only** (iPhone simulator on the development Mac). No physical device was used.

This is also deliverable 7 of the GPU brief: validation that existing effects are unchanged ([GPU Implementation Plan](../gpu/HALO_GPU_IMPLEMENTATION_PLAN.md)).

## 1. Verified results

| Check | Result |
|---|---|
| `HaloDesignSystemTests` | 160 tests in 29 suites pass |
| `FeatureSettingsTests` | 82 pass |
| `FeatureTimelineTests` | 221 pass |
| `HaloPlatformTests` | 37 pass |
| HaloCore `swift test` | Passes (445 + 432 + other suites) |
| `swiftlint --strict` on changed files | Clean |
| `scripts/check-boundaries.sh` | Clean |
| `scripts/check_localisation.py` | Clean |
| `scripts/check-design-tokens.sh` | Clean |

New test files in `ios/Packages/HaloApple/Tests/HaloDesignSystemTests/`:

| File | `@Test` functions | Covers |
|---|---|---|
| `ExperienceEngineTests.swift` | 15 | Clock, modality independence, priority, system rules, 8 representative experiences, beat alignment, stream independence, refusal of bad recipes, comfort budget, haptic shapes, audio shape, interaction, Reduce Motion, session lifecycle |
| `EffectVariationTests.swift` | 13 | The 12 variation properties, catalogue identity, profiles, replay, conformance ([mapping](HALO_PROCEDURAL_VARIATION_SPECIFICATION.md)) |
| `EffectGPUTests.swift` | 6 | Buckets, pool reuse, no leaks, shared context, frame stats, tier from shared context |

`ExperienceBook.swift` holds the 8 test-only schema 3 experiences: Black Hole, Portal, Explosion, Fire and Smoke, Energy Shield, Disintegration, Fireworks, Ocean Wave.

### GPU soft-fill rasteriser (GPU plan step 4)

`EffectMetalRendererTests` (5 tests, simulator, 2026-12-09): runtime-compiled shaders build without the Metal Toolchain; Metal and Canvas draw the same frame plan within mean error < 1/255 per channel on fireworks (0.6 s, 1.4 s), comet, star_shower and campfire; frame plans are pure; no pooled resource leaks over 20 renders. Smoke (plain and billow, both themes), lens bokeh, trim-path strokes (with overlaps) and twinkle stars match the same way on 3 to 5 frames each. On-screen layering (plan step 3, behind `-HaloEffectsMetal`): the Metal layer (backdrop, screen flashes, back and light layers) under Canvas above composites to the single-Canvas frame, colour and alpha, within the same bounds on 3 eligible effects plus 11 in both themes; a probe found and the fix removed an alpha mismatch in the first layering (sparks see-through over a transparent backdrop); the frame gate never queues a fourth frame. The `CAMetalLayer` itself has not run on a device or been watched on screen. After the Canvas renderer moved sparks, flashes and glows onto the shared shape definition: HaloDesignSystemTests 165, HaloVisualRegressionTests 4 and FeatureTimelineTests 221 pass.

## 2. Regression: existing effects

| Guard | Why existing effects are unchanged |
|---|---|
| Neutral defaults | `EffectScript` takes `EffectVariation.neutral`; `apply` returns at once for a neutral variation, so scripts built without a variation (all existing goldens and tests) are identical to before. Schema 3 keys are all optional |
| Catalogue identity test | `catalogueIdentity` runs every `EffectRegistry` effect with its own profile and compares to the unvaried script: particle count, duration, particle delays, cue and haptic times, and the cost budget are equal; a message keeps its targets |
| Stream independence | `independentStreams`, `streamsIndependent`: sound, touch and interaction use their own streams and never move a particle |
| Budgets | The 8 experiences fit every tier's `EffectBudget`; the whole catalogue fits `EffectBudget.standard` under variation |
| Conformance | `conformance` compares the RNG, noise and variation core with the committed vectors |

Scope of the claim: scripts and unit-level goldens. Playback through `ExperienceSession` applies a seeded variation by design, so live motion differs between instances within the profile's bounds. Pixel comparison of rendered frames on a device was not done.

## 3. Pending physical-device validation

Nothing below has been run.

- [ ] GPU timing on iPhone 16 and an Apple 7 device (see [Performance Report](HALO_EXPERIENCE_PERFORMANCE_REPORT.md))
- [ ] Audio output latency and the 0.05 s start lead
- [ ] A/V/haptic synchronisation (picture to sound within tens of ms, haptics alignment)
- [ ] Haptics feel: impact presets, ramps, rumble, pattern taper, comfort at the 1.2 budget
- [ ] Interruption behaviour: call, Siri, alarm, AirPods removed, media-services reset
- [ ] Pause and resume on Control Center and system alerts, with all three modalities
- [ ] Reduce Motion still and dissolve on screen
- [ ] Ring/Silent switch and other-audio gate
- [ ] Thermal behaviour: 50-show soak, tier and haptic drops at thermal 1, 2, 3
- [ ] Low Power Mode density and haptic ceiling
- [ ] Memory delta per show and return to baseline
- [ ] On-screen hitch run of the 8 heaviest effects with sound and haptics on
- [ ] Metal renderer parity (not built; blocked on the Metal Toolchain download)
- [ ] WebGPU rendering parity (no Web renderer for the new engine exists). The Web Experience Core layer passes the shared vectors: `web/src/features/effects/experienceCore.test.ts`, 8 tests, Node 22, 2026-12-09; full Web suite 54 tests pass
