# Halo Effects — Sensory & Cross-Platform QA Report (Visual, Audio, Haptics, iOS & Web)

**Date:** 2026-12-08  
**Scope:** End-to-end verification of all **119 Halo Effects** across visual rendering, procedural audio synthesis (52 voices, 4 acoustic spaces), haptic choreography (iOS CoreHaptics + Web Vibration API), automated regression tests, static lint/boundary checks, and iOS/Web parity.

---

## 1. Automated Verification Results (Actual Runs — Post Final Edit)

Every verification command below was executed **after** the final Round-2B and `cuddle_bear` edits, with **zero tests weakened or deleted**:

| Verification Suite | Command Executed | Actual Result |
| --- | --- | --- |
| **iOS `HaloDesignSystemTests` (iOS Simulator `iPhone 17`)** | `cd ios/Packages/HaloApple && xcodebuild -scheme HaloApple-Package -destination "platform=iOS Simulator,name=iPhone 17" -only-testing:HaloDesignSystemTests test -quiet` | **PASSED (exit 0)** — includes all 119 parameterized tests for `deterministic`, `scaled`, `budget` (3 intensities × 25 seeds + Low Power thinning), `intensity`, `sound` (PCM), `voices` (52/52), `haptics` (CoreHaptics), `handcraftedQualityInvariants`, and new `rendererLayerSafety`. |
| **iOS `HaloCore` Swift Tests (`-warnings-as-errors`)** | `swift test --package-path ios/Packages/HaloCore -Xswiftc -warnings-as-errors` | **PASSED (exit 0)** — `432 tests in 53 suites passed`, 0 warnings. |
| **Web Effects Engine Tests (Vitest)** | `cd web && npx vitest run src/features/effects/effectsEngine.test.ts` | **PASSED (exit 0)** — `17 / 17 tests passed` (119-effect registry parity, SplitMix64 parity, audio PCM + 52-voice synthesis, Web haptic spacing/caps, handcrafted quality invariants, and new `rendererLayerSafety`). |
| **Web TypeScript Typecheck** | `cd web && npx tsc --noEmit` | **PASSED (exit 0)** — 0 errors. |
| **Architecture Boundaries** | `scripts/check-boundaries.sh` | **PASSED (exit 0)**. |
| **SwiftLint Strict** | `swiftlint --strict` | **PASSED (exit 0)** — `0 violations, 0 serious in 563 files`. |
| **Design Tokens** | `scripts/check-design-tokens.sh` | **PASSED (exit 0)** — `all checks passed`. |
| **Localisation Catalog Check** | `python3 scripts/check_localisation.py` | **PASSED (exit 0)** — `all strings come from catalogs`. |
| **TLS / Security Check** | `scripts/check-tls.sh` | **PASSED (exit 0)** — `TLS check: ok`. |

---

## 2. Visual QA Summary (Engine Primitives & Dual-Theme Verification)

### 2.1 Shared Engine Primitives Upgraded (100% iOS SwiftUI Canvas ↔ Web HTML5 Canvas Parity)
1. **Layer-Safe `.smoke` in `drawFront` + Regression Tests:** Extracted shared multi-lobe `drawSmokePuff` helper in `EffectRenderer.swift` and `effectRenderer.ts`, fixing `full_moon`'s critical white-square fallback bug. Enforced permanently via `rendererLayerSafety` unit tests on both iOS and Web.
2. **Rimless Photographic `drawBokeh`:** Deleted the crisp white soap-bubble outline and hollow-center gradient; replaced with soft center-weighted photographic defocus (`alpha ≤ 0.26`), and reduced `.bokeh` usage across the catalog from **39 → 2 effects** (`love_bubbles`, `holiday_lights`).
3. **3-Variant Crystalline + Feathered Tuft `.flake`:** Replaced outlined bubble dots with feathered radial snow tufts (zero crisp rim, soft cool frost halo for Light-mode contrast) and 3 rotating crystal silhouettes (`dendrite`, `stellar plate`, `dual-branch fern`).
4. **Organic Turbulent `drawFlame`:** Replaced static symmetric candle teardrops + white dot with asymmetric S-swaying tapering flame tongues, feathered ember aura, and dynamic incandescent inner core.
5. **Volumetric Feathered `drawBeam`:** Replaced razor-sharp triangle cutouts with 3-pass concentric feathered light cones (`1.45×`, `1.0×`, `0.55×` spread).
6. **Upgraded `drawButterfly`, `drawBalloon`, and 4 Bespoke Botanical/Hero Shapes:** Organic tapered Bezier butterfly wings, 3D offset radial specular balloons, notched sakura petals (`confetti:11`), multi-lobe buttered popcorn kernels (`confetti:12`), beveled 5-point metallic gold stars (`confetti:13`), and broad velvet bloom petals (`confetti:14`).

### 2.2 Visual Render Inspection Coverage
- **Phase 1 QA (`scratch/qa_phase1/`):** All 18 Tier-D critical effects visually rendered and inspected on Dark (`#12151C`) and Light (`#F4F6FA`).
- **Phase 2A/2B QA (`scratch/qa_phase2ab/`):** All 21 refined Classics & Core Express effects visually rendered and inspected side-by-side across Romance, Celebration, Nature, and Magic families.
- **Blind Recognition Renders (`scratch/blind_sheets/blind_01..10.png` & `scratch/blind_sheets_r2/blind_r2_01..02.png`):** 60 high-risk & formerly-clustered effects rendered unlabelled across 6 frames each (`D 20%`, `D 45%`, `D 72%`, `L 20%`, `L 45%`, `L 72%`) and audited by isolated blind reviewers, followed by Round-2 and Round-2B visual re-verification.

---

## 3. Procedural Audio QA Summary

| Audio Metric | Baseline (Pre-Refinement) | Post-Refinement | Verification Method |
| --- | ---: | ---: | --- |
| **Total Procedural Voices Available** | 52 | **52** | Automated synthesis & pitch-response tests on iOS (`EffectScriptTests.voices`) & Web (`effectsEngine.test.ts`) |
| **Unique Voices Actively Used Across 119 Effects** | < 52 (skewed to `notePluck`) | **52 / 52 (100%)** | Measured across all 119 scripts (`seed = 42`, `normal`) |
| **`notePluck` Usage** | **59 / 119 (49.6%)** | **8 / 119 (6.7%)** | Reduced **−86.4%** (target was `≤20`) |
| **Top Balanced Melodic & Atmospheric Voices** | `notePluck` (59) | `harp` (28), `breeze` (24), `crystalChoir` (24), `padSwell` (23), `swoosh` (20), `sparklePing` (17), `bassDrop` (13), `bell` (13), `applause` (12), `flutter` (12), `windChime` (11) | Verified via automated script inspection |
| **`arcade` Voice Exclusivity** | 2 (`level_up`, `recharge`) | **1 (`level_up` only)** | Verified |
| **Acoustic Space Distribution** | All 4 used | `cathedral` (36), `outdoor` (31), `studio` (30), `intimate` (22) | Balanced across all 119 effects |
| **PCM Peak & Clipping Guard** | `0.02 < peak ≤ 0.80` | **119 / 119 PASSED** | Verified on both iOS `EffectAudioEngine` & Web `effectAudio` |

> **Honesty Note on Audio:** Audio synthesis was verified via automated stereo PCM peak/clipping/pitch-response tests and DSP/cue-schedule inspection on both iOS and Web. **Live listening through physical speakers/headphones was not performed in this environment** and should be spot-checked during QA playback on device.

---

## 4. Haptic Choreography QA Summary

| Haptic Dynamic Tier (Max Intensity) | Effect Count | Representative Effects | Design Intent |
| --- | ---: | --- | --- |
| **Whisper-Quiet (`≤ 0.16`)** | **17** | `snow` (`0.08`), `cherry_blossom` (`0.10`), `dandelion_wishes` (`0.11`), `full_moon` (`0.10`), `zen_lotus` (`0.10`), `aurora`, `good_night`, `fireflies`, `sky_lanterns` | Preserves delicate, weightless atmosphere while satisfying the engine's `≥1` haptic event invariant (`EffectScriptTests.haptics`). |
| **Gentle / Expressive (`0.17 – 0.45`)** | **29** | `cozy_steam`, `warm_bowl`, `cuddle_bear`, `wind_gust`, `sakura_night`, `lucky_clovers`, `butterflies`, `bubble_tea` | Soft tactile warmth, gentle swells, or flutter cues without harsh mechanical thuds. |
| **Physical Impact / Climax (`> 0.45`)** | **73** | `fireworks`, `firecrackers`, `boom`, `slap`, `fist_bump`, `mic_drop`, `volcano`, `lightning`, `heartbeat`, `hug`, `cheers`, `pinata`, `popcorn_pop`, `red_alert` | Crisp transients, double-thump heartbeats, warm squeeze swells, and physical impact shakes. |

- **iOS CoreHaptics:** All 119 effects pass `EffectScriptTests.haptics` (non-empty, transient count `≤ EffectHapticsEngine.limit`, minimum spacing `≥ fastSpacing`).
- **Web Haptics:** All 119 effects pass `effectsEngine.test.ts` haptic spacing and cap assertions via `buildVibrationPattern`. Note: `navigator.vibrate` is a no-op on iOS Safari and desktop browsers (browser platform limitation).

> **Honesty Note on Haptics:** Haptic schedules and CoreHaptics `CHHapticEvent` structures were verified via unit tests on iOS Simulator and Web Vitest. **Physical Taptic Engine sensation on an iPhone was not felt in this environment** and should be spot-checked on hardware.

---

## 5. Cross-Platform iOS ↔ Web Parity Summary

- **Registry & Catalog:** `119 / 119` exact 1:1 ID parity (`EffectRegistry.ids` ↔ `EFFECT_REGISTRY_IDS`).
- **Expanded Pack Structural Parity:** Automated Swift ↔ TypeScript particle-kind parity scan across all 86 Expanded effects (`ExpandedA..F.swift` ↔ `expandedA..F.ts`) confirmed **0 mismatches**; Classics (`11`) and Core Express (`22`) were edited 1:1 in lockstep.
- **Renderer Primitive Parity:** All 6 upgraded rendering primitives (`drawSmokePuff`, `drawBokeh`, `flake`, `drawFlame`, `drawBeam`, `drawButterfly`/`drawBalloon`/confetti `11..14`) share identical geometry, gradient stops, alpha curves, and phase math across `EffectRenderer.swift` and `effectRenderer.ts`.
- **Known Platform Differences (Expected / Unavoidable):**
  - OS emoji glyph artwork differs slightly between Apple Color Emoji (iOS/macOS) and Segoe/Noto Color Emoji (Windows/Linux Web) on effects that retain an emoji centerpiece.
  - Web `navigator.vibrate` does not fire on desktop browsers or iOS Safari (unlike native CoreHaptics on iOS).
