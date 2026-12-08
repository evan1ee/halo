# Halo Advanced Effects — Final Acceptance

**Status: accepted for Simulator/Web. Physical-device checks are PENDING.**

## Document set

1. [Baseline](HALO_ADVANCED_EFFECTS_BASELINE.md)
2. [Innovation Roadmap](HALO_ADVANCED_EFFECTS_INNOVATION_ROADMAP.md)
3. [Research](HALO_ADVANCED_EFFECTS_RESEARCH.md)
4. [Prototype Report](HALO_ADVANCED_EFFECTS_PROTOTYPE_REPORT.md)
5. [Integration Report](HALO_ADVANCED_EFFECTS_INTEGRATION_REPORT.md)
6. [Visual Validation](HALO_ADVANCED_EFFECTS_VISUAL_VALIDATION.md)
7. [Performance Report](HALO_ADVANCED_EFFECTS_PERFORMANCE_REPORT.md)
8. [Sensory Report](HALO_ADVANCED_EFFECTS_SENSORY_REPORT.md)

Evidence images are in `evidence/`. In each image the top row is the baseline and the bottom row is the current build.

## Outcome

- **Adopted (7 visual techniques + 3 sensory fixes):** combustion flame, black-body embers, billow smoke (campfire only), snow depth/defocus/gust/tumble, falling-plate glide, beam-lit dust, and paper/foil shading.
- **Rejected:** stateful curl-noise, heat distortion, a general material engine, volcano billow, and gold_star foil.
- **Effects changed:** 12 of 119, all opted in explicitly. The other 107 are pixel-identical in both themes, including every Tier-A effect.
- **Determinism:** seeded particle values are unchanged in every effect. The only changes are 8 particles appended to snow and 3 cue edits.
- **Identity:** no effect changed its nearest neighbour, and the largest pairwise similarity rise is +0.048.
- **Performance:** campfire p95 rose by +0.8 ms on Web; every other change is within noise.
- **Platforms:** the regression numbers (pixel diff, census, similarity, perf) are Web. Rendered frames were checked on both Web and the iOS Simulator, baseline and current, for 13 effects. Cross-platform difference is 0.1–4.0/255 and did not change with Phase 2. One pre-existing iOS/Web gap was found in disco_ball's dot layer; it is not fixed here.
- **Dependencies:** none added. No external code was copied.

## Quality gates (run 2026-12-08 on the final code)

| Gate | Command | Result |
|---|---|---|
| iOS design-system tests (incl. EffectScript, EffectAdvanced, render-evidence) | `xcodebuild -scheme HaloApple-Package -destination "platform=iOS Simulator,name=iPhone 17" -only-testing:HaloDesignSystemTests test` | **Pass**: 90 tests in 21 suites |
| HaloCore tests | `swift test --package-path ios/Packages/HaloCore -Xswiftc -warnings-as-errors` | **Pass**: 445 + 432 + 17 + 11 tests |
| SwiftLint | `swiftlint --strict` | **Pass**: 0 violations |
| Web tests | `npm test` (vitest) | **Pass**: 45 tests in 8 files |
| Web typecheck | `tsc -b --force` | **Pass** |
| Web lint | `npm run lint` | **Pass**: 0 errors; 2 pre-existing warnings in untouched files (`RoomSidebar.tsx`, `TimelineView.tsx`) |
| Web build | `npm run build` (Node 22) | **Pass** |
| Boundaries | `scripts/check-boundaries.sh` | **Pass** |
| Design tokens | `scripts/check-design-tokens.sh` | **Pass** |
| Localisation | `python3 scripts/check_localisation.py` | **Pass** |
| TLS | `scripts/check-tls.sh` | **Pass** |
| Pre-push | `HALO_UI_TESTS=testExpressTabSendsEffectsAndMoreTabRollsDice scripts/prepush.sh` | **Pass**: all steps incl. full HaloApple-Package tests, Halo-Debug build, gitleaks; only skip = other HaloUITests |

**Notes**

- `EffectRenderEvidenceTests` writes images only when `HALO_EFFECT_RENDER_DIR` is set. Otherwise it is a no-op.
- Pre-push runs only the one UI test that sends effects, by project convention. The other HaloUITests did not run.

## Physical device — PENDING

No physical iPhone was available. Everything below is **not verified**.

| Check | What to do | Status |
|---|---|---|
| GPU / frame cost | Instruments (SwiftUI + Metal System Trace) on campfire, snow, fired_up, volcano, spotlight, celebration; compare with the parent commit | PENDING |
| Frame pacing | 120 Hz ProMotion and 60 Hz devices; look for hitches at flame/ember peaks | PENDING |
| Peak load | Campfire in a busy room with a timeline scroll; older device (A15-class) | PENDING |
| Audio audition | New cues (red_alert zap, volcano aftershock, glitch_rain timing) on speaker and headphones | PENDING |
| Taptic feel | Haptics derived from the changed cues | PENDING |
| Low Power Mode | Thinned campfire/snow on device; embers and defocus still read | PENDING |
| Reduce Motion | Changed effects under Reduce Motion | PENDING |
| Light / Dark on device | Billow smoke tone and defocus opacity on OLED versus Simulator | PENDING |

## Known limitations

- Flames are 2D silhouettes, with no heat distortion.
- The gust is a single front, not turbulence.
- Beam light has no occlusion.
- The foil glint uses one fixed virtual light.
- Billow smoke is restricted to low-puff-count effects because of its cost.
- Lab timings are relative (headless, with readback); they are not on-screen frame cost.
