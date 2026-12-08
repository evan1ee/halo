# Halo Effects — Capability Gap Analysis

**Date:** 2026-12-08  
**Halo Files Audited:** `EffectScript.swift`, `EffectRenderer.swift`, `EffectStage.swift`, `effectScript.ts`, `effectRenderer.ts`, `buildScript.ts`, `EffectAudioEngine.swift`, `EffectHapticsEngine.swift`, `EffectScriptTests.swift`, `effectsEngine.test.ts`.

---

## 1. Capability Comparison Matrix

| Capability | Halo Current (Pre-Research) | Sparkle | Vortex | Gnist | Opportunity & Decision |
|---|---|---|---|---|---|
| **Particle lifecycle** | Stateless closed-form `EffectScript` (`delay`, `life`, O(1) random-access at any `time`) | Stateful `tick(dt)` with recycling | Stateful `Date`-delta Euler loop | Stateful `update(dt)` with object pooling | **REJECT** external loops — Halo's closed-form architecture is superior for determinism, scrubbing, and audio/haptic sync. |
| **Emission patterns** | Procedural choreography on `EffectStage` with seeded `SplitMix` | Per-effect bespoke JS loops | `.point`, `.box`, `.ellipse`, `.ring` + sub-emitters | Point, Line, Rect, Ellipse, Image emitters | **REJECT** — Halo's choreography helpers already cover all shapes deterministically. |
| **Natural particle motion** | Single-sine `sway * sin(swayRate*age + phase)` + `bob` | 3-harmonic global wind + dual-harmonic firefly wander | Linear acceleration + damping | `SineWave` + white-noise `Turbulence` | **ADAPT (P1)** — Upgrade Halo's `sway`/`bob` to closed-form dual-harmonic incommensurate waves (eliminates pendulum regularity at O(1) cost). |
| **Force fields** | 8 closed-form `Motion` models (`ballistic`, `orbital`, `homing`, `bounce`, `spring`, `figureEight`, `bezier`, `wave`) | Ad-hoc per-effect velocity updates | Single `attractionCenter` + `acceleration` | `DirectionalForce`, `RadialForce`, `LinearDrag`, `OrbitalForce`, `Vortex` | **ADAPT (P1)** — Upgrade inward `.orbital` (`radialVelocity < -25`) to closed-form exponential infall + Keplerian angular-momentum spin-up. |
| **Turbulence** | None (single-frequency `sway`/`bob`/`wave`) | Multi-harmonic sine sums | None | Discontinuous trig white-noise hash (`Turbulence.js`) | **REJECT** Gnist's white-noise hash; **ADAPT** smooth dual-harmonic closed-form sway instead. |
| **Orbital motion** | Constant `angularVelocity` + linear `radialVelocity` (clamped at 0) | `orbits/layer.ts` fixed ellipses | None | `OrbitalForce` + `Vortex` with proximity scaling & soft core aging | **ADAPT (P1)** — Analytical spin-up integral for inward `.orbital` (`black_hole`, `portal`). |
| **Organic particle shapes** | 25 kinds + 15 confetti subtypes + 7 orbs + 4 aerials + 3 snow crystals + flames + butterflies | 3 leaf species, 1 snow crystal, 1 petal, basic butterfly | 3 static PNGs (`circle`, `confetti`, `sparkle`) | None (renderer-agnostic) | **ADAPT (P1)** — Upgrade `confetti` leaf (`trail: 4`) from 1 generic almond to 3 deterministic botanical leaf species (maple, veined broadleaf, birch). **REJECT** replacing Halo's superior snow, flames, and butterflies. |
| **Fire simulation** | Asymmetric S-swaying Bezier `.flame` tongues + incandescent core + radiant heat aura | Additive wobbling ellipses + glowing ember sprites | Additive `circle.png` with brown ramp | None | **REJECT** replacing Halo's flames (Halo is superior); **ADAPT (P2)** smooth thermal cooling on sparks/embers. |
| **Smoke simulation** | Shared 3-lobe soft radial `drawSmokePuff` across back/front | 4 offscreen multi-lobe sprites in `screen` blend | Grey `circle.png` scaling up | None | **REJECT** — Halo's `drawSmokePuff` already delivers multi-lobe volumetric softness on both Light and Dark Mode. |
| **Snow simulation** | 3 rotating crystal silhouettes + feathered tufts + Light-Mode frost halo | 1 crystal sprite + 3 soft glow sprites + 3-harmonic wind | White `circle.png` falling | None | **ADAPT** multi-harmonic sway motion; **REJECT** replacing Halo's superior snow geometry. |
| **Petal simulation** | Notched sakura (`11`), velvet bloom (`14`), classic petal (`3`) with 3D `cos(flip)` tumble | 1 curved petal sprite with vein + 3D `cos(flip)` tumble | None | None | **REJECT** geometry replacement (Halo already has 3 distinct petal species); **ADAPT** dual-harmonic drift motion. |
| **Aurora / atmospheric light** | Flat horizontal wavy `.ribbon` band with uniform vertical gradient | Vertical Gaussian curtain rays with bright lower fringe + violet upper hue shift | None | None | **ADAPT (P0)** — Add vertical shimmering polar aurora curtain rays to `drawRibbon` strictly gated on `particle.twinkle == true` (`aurora` only, preserving `ocean_wave` & `sunset_glow`). |
| **Lighting & lifetime color** | Static `particle.color`; `.spark` hard-snaps `.white` → `color` at `age == 0.07s` | Per-effect gradients + additive/screen blends | `ColorMode.ramp` over `lifeProgress` | Pre-computed `ColorRamp` over normalized age | **ADAPT (P2)** — Smooth quadratic incandescent white-hot cooling ramp over first 18% of `.spark`/`.comet` lifetime. |
| **Trails & motion blur** | Closed-form multi-segment motion trails (`position(at: age - trail)`) | Ring-buffer `Trail` class with `shadowBlur` | `stretchFactor` velocity scaling | None | **REJECT** — Halo's closed-form curved trails are already more accurate and faster than `shadowBlur` or bounding-box stretch. |
| **Deterministic simulation** | 100% deterministic (`SplitMix` + closed-form `position(at:)`) | Mostly seeded `MULBERRY`, stateful `dt` drift | Non-deterministic (`Date`, `Double.random`) | Non-deterministic (`Math.random()`, `dt`) | **RETAIN HALO** — Core architectural advantage. |
| **Performance optimization** | O(1) stateless evaluation, Low Power thinning, `0.05–0.40 ms/frame` | Offscreen sprite caching, `mobileCount` | `targetFrameRate`, offscreen Canvas filters | Object pooling, flat `Float32Array` | **RETAIN HALO** — All adapted upgrades stay under `0.45 ms/frame` (< 3% of 16.6ms budget). |
| **iOS/Web parity** | 1:1 Swift `EffectScript`/`EffectRenderer` ↔ TS `effectScript`/`effectRenderer` | Web Canvas 2D only | Apple SwiftUI only | JS simulation only | **RETAIN HALO** — Every adapted improvement implemented 1:1 on both iOS and Web. |

---

## 2. Prioritized Opportunities

| Priority | Opportunity | Source Inspiration | Target Halo Effects | Expected User-Visible Impact |
|---|---|---|---|---|
| **P0** | Vertical shimmering polar aurora curtains (`ribbon` with `twinkle: true`) | Sparkle `aurora/layer.ts` | `aurora` (with `ocean_wave`, `sunset_glow` untouched) | Transforms `aurora` from flat wavy bands into unmistakable Northern Lights curtains. |
| **P1** | 3-species botanical leaves with veins (`confetti` subtype `4`) | Sparkle `leaves/layer.ts` | `autumn_leaves`, `wind_gust`, `tropical_bloom`, leaf gusts | Replaces uniform almond darts with upright 5-lobe maple, veined broadleaf, and birch leaves. |
| **P1** | Conservation-of-angular-momentum inward vortex spiral (`.orbital`) | Gnist `Vortex.js` / `OrbitalForce.js` | `black_hole`, `portal` | Accelerates infall streaks tightly around the event horizon without snapping at `r = 0`. |
| **P1** | Dual-harmonic incommensurate organic sway & bob | Sparkle `snow/layer.ts`, `petals/layer.ts`, `fireflies/particle.ts` | `snow`, `cherry_blossom`, `rose_petals`, `autumn_leaves`, `dandelion_wishes`, `fireflies` | Eliminates metronomic single-sine pendulum oscillation across all drifting natural effects. |
| **P2** | Smooth incandescent thermal cooling ramp on `.spark`/`.comet` | Vortex `ColorMode.ramp` + Gnist `ColorRamp.js` | `fireworks`, `campfire`, `fired_up`, `volcano`, all spark bursts | Replaces abrupt 0.07s white→color snap with smooth glowing thermal fade. |
| **P3 (Rejected)** | Stateful Euler physics, `VortexView`, `Turbulence.js` hash, `stretchFactor`, raster `circle.png` presets, butterfly/flame/snow replacements | Sparkle, Vortex, Gnist | None | Rejected — either inferior to existing Halo primitives or incompatible with Halo's deterministic cross-platform architecture. |
