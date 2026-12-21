# Halo Advanced Effects — Baseline (Phase 0)

**Baseline commit:** `3f69258a` (branch `feat/halo-web`). Production code was not modified during this phase.
**Evidence harness:** `web/effects-lab/` (dev-only Vite page + Playwright capture; see [Prototype Report](HALO_ADVANCED_EFFECTS_PROTOTYPE_REPORT.md#harness)).
The lab freezes the baseline engine with `git archive 3f69258a web/src/features/effects` into the git-ignored `web/effects-lab/.baseline/`, so every later comparison renders the *real* baseline, not a reimplementation.

## 1. Architecture as found

| Concern | iOS (`HaloDesignSystem/Components/Effects/Engine`) | Web (`web/src/features/effects`) |
|---|---|---|
| Script model | `EffectScript.swift` (549 lines) | `effectScript.ts` (958) |
| Choreographies | `Library/**` via `EffectStage` | `library/*.ts` via `EffectStage` |
| Renderer | `EffectRenderer.swift` (SwiftUI `Canvas`, 1527) | `effectRenderer.ts` (Canvas 2D, 2038) |
| Audio | `EffectAudioEngine.swift` (52 procedural voices, 4 acoustic spaces) | `effectAudio.ts` |
| Haptics | `EffectHapticsEngine.swift` (CoreHaptics; tap/thud/swell/flutter/pulse) | `effectHaptics.ts` (Vibration patterns) |

- **Determinism:** `SplitMix` seeded stream; Low Power thinning is index-hashed *after* the build so timing/sound never change.
- **Closed-form motion:** `Particle.position(at:)` evaluates ballistic+drag, orbital (Keplerian infall), homing, bounce, spring, figure-eight, Bézier, wave; plus dual-harmonic `sway`/`bob`. Every frame is a pure function of `(script, t)` → O(1) scrubbing.
- **Layers:** veil/backdrop (Light Mode uses a radial "night window") → flashes → shake → `back` (smoke, glow, ray, ribbon, beam, arc, bokeh, orb, stroke) → `light` (additive) → `front` → vignettes → text formation.
- **Shared timeline:** cues and haptics are authored at the same `t` as the visual events inside each choreography; there is no separate timing system.

## 2. Catalogue census (seed 42, 390×844, baseline engine)

119 effects registered. Particle kinds by total count (effects using them): spark 4197 (64), confetti 2568 (37), star 1214 (41), drop 708 (13), **smoke 446 (17)**, shard 432 (21), heart 405 (15), bubble 378 (9), **flake 368 (5)**, glyph 302 (73), **glow 250 (65)**, stroke 166 (42), **flame 160 (10)**, butterfly 116 (4), **beam 34 (13)**, others < 100.

- **Flame users (10):** firecrackers, fired_up, birthday_cake, steam_puff, diwali_lamps, volcano, phoenix, rocket_launch, campfire, dragon_flight.
- **Smoke users (17):** fireworks, firecrackers, boom, rain, lightning, birthday_cake, ghost_boo, cozy_steam, sleepy_zzz, steam_puff, full_moon, ninja_vanish, volcano, rocket_launch, warm_bowl, campfire, housewarming.
- **Flake users (5):** snow, freeze, holiday_lights, brain_freeze, alpine_gust.
- **Beam users (13):** golden_rain, victory, sunshine, disco_ball, ufo_beam, standing_ovation, slow_dance, mic_drop, red_alert, spring_sprout, spotlight, coral_reef, prism_beam.

Raw census: regenerate with `node effects-lab/capture.mjs - "mode=census&impl=baseline"`.

## 3. Rendered observations (actual frames, Light + Dark)

**Platforms.** The first audit pass rendered **Web only** (Canvas 2D, headless Chromium, `web/effects-lab/out/base_*.png`). The **iOS Simulator** baseline was rendered afterwards from the Swift renderer (`EffectRenderer.swift`, SwiftUI `Canvas` via `ImageRenderer`), built from a worktree checked out at `3f69258a`.

- **iOS setup:** `EffectRenderEvidenceTests` was copied into that worktree and run on the iPhone 17 Simulator.
- **Coverage:** 13 effects, both themes, at t = 0.8 / 1.6 / 2.4 s, seed 42, 390×844 pt at scale 1. The effects are campfire, fired_up, volcano, snow, rain, wind_gust, autumn_leaves, prism_beam, spotlight, ufo_beam, disco_ball, celebration and champagne.
- **Web counterparts:** Web sheets were captured at the same times.
- **Combined sheets:** `web/effects-lab/out/cmp/<effect>_<theme>.png` holds four rows: Web baseline, iOS baseline, Web current, iOS current.
- **Committed samples:** `evidence/platform_*.png`.

The census in §2 is computed from the Web build.

| Area | Seen on | Observed in rendered frames | Root cause in code |
|---|---|---|---|
| Fire | Both (campfire, fired_up, volcano) | Each flame is an isolated teardrop "sticker" with its own round aura; a fire reads as a cluster of droplets, not one combustion body. Every tongue carries a near-white bulb core, so stacked additive flames clip to white (volcano t≈0.8–1.0 s, identical on iOS). | `drawFlame` (both renderers): one closed Bézier tongue + white core per particle, uniform gradient, single-sine flicker (`sin(19t)`), additive layer for half the flames. |
| Embers | Both | Sparks stay yellow for their whole life; the only cooling is a white→colour flash in the first 18 % of life. Nothing reddens or dims as it rises. | `drawLight` `heat = 1 - progress/0.18` (TS and Swift). |
| Smoke | Both | Campfire smoke is almost invisible on the dark veil (grey 0.28 α); volcano's plume is one large featureless disc (t = 2.4 s). Three equal radial gradients per puff → round blobs, no billows, no upward shear. | `drawSmokePuff`: 3 lobes, equal falloff, α `0.28·(1-p)`. |
| Snow | Both (Light + Dark) | Three size bands exist (1.8–11.8 px) but render with equal opacity/contrast and the same blue halo, so the scene reads flat — no near/far depth. Motion is per-flake `sway`, no shared wind; flakes never tumble. | `snow()` layers only vary size/speed; renderer ignores depth. |
| Leaves | Both | Leaves translate down with side sway and rotate at a constant `spin`; descent speed is constant across the swing (no glide/flutter coupling). iOS and Web frames are indistinguishable. | `sway` adds x only; y is ballistic. |
| Light | Both (spotlight, ufo_beam) | Spotlight/UFO cones are good, but dust motes are uniform white dots that are just as bright *outside* the cone as inside — light does not occupy space. | Motes are ordinary sparks/stars, unaware of beams. |
| Materials | Both (celebration, champagne) | Confetti paper, foil and coins share one flat fill; the 3D flip only scales Y and dims the back face. Metal never glints. | Default confetti branch. |
| Sensory | Platform-independent (script data) | Cues/haptics are hand-placed per choreography; no automated check that visual peaks (flashes, shakes) have a matching transient. | — |

### iOS vs Web differences (baseline, pre-existing)

Mean absolute pixel difference between the Web and iOS frames, on a 0–255 scale, over 11 effects × 2 themes × 3 times:

- **Range:** 0.1 (wind_gust) to 4.0 (volcano Dark, t = 1.6 s).
- **Unchanged by Phase 2:** the current build shows the same per-frame values within ±0.1.

On inspection, the differences come from the following:

| Effect | Difference | Assessment |
|---|---|---|
| disco_ball | Floating sparkle dots sat at **different positions** on iOS and Web (ball, beams and timing matched) | **Fixed.** The Web spark loop drew `pick(colour)` before the origin's `unit()`/`range()`, while Swift draws the origin first, so every spark's seeded values shifted by one draw. The Web loop now uses the Swift order. Golden positions (seed 42, 390×844) are locked in `effectAdvanced.test.ts` and `EffectAdvancedTests.discoBallParity`. Mean iOS↔Web difference fell from 2.1–2.9/255 to 0.9–1.0/255 (anti-aliasing only). `evidence/platform_disco_ball_dark.png` (before), `evidence/platform_disco_ball_dark_fixed.png` (columns: iOS, Web fixed, Web old; rows: t = 0.8 / 1.6 / 2.4 s) |
| volcano | iOS backdrop glow is stronger at the top/bottom edges; the late ash plume is slightly fainter and softer | Renderer backdrop/blur differences (SwiftUI gradient vs Canvas 2D). Cosmetic. `evidence/platform_volcano_dark.png` |
| spotlight, ufo_beam, prism_beam | Soft cone edges and emoji glyph raster differ slightly (≈2–3/255) | Anti-aliasing and Apple Color Emoji rasterisation; not a design difference |
| campfire, fired_up, snow, rain, autumn_leaves, wind_gust | Visually indistinguishable (≤ 2.5/255) | — |

Effects judged already strong and **protected** (no changes planned): aurora curtains, prism_beam dispersion, disco_ball, black_hole vortex, rain, wind_gust, ocean_wave.

## 4. Performance & sensory baseline

Frame-time and PCM/haptic baselines are the ones recorded in [HALO_EFFECTS_FINAL_RELEASE_ACCEPTANCE.md](../HALO_EFFECTS_FINAL_RELEASE_ACCEPTANCE.md) §A (headless Chromium, 390×844). New measurements in this phase use the lab's `mode=perf` with identical warm-up and are reported in the [Performance Report](HALO_ADVANCED_EFFECTS_PERFORMANCE_REPORT.md).
