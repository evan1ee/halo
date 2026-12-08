# Open-Source Effects Research — Sparkle, Vortex & Gnist

**Date:** 2026-12-08  
**Scope:** Deep source-code investigation and license audit of three open-source particle/effects repositories to identify engineering ideas capable of demonstrably improving Halo's 119-effect engine across iOS and Web.

> **Verification Legend:** All repository versions, file paths, algorithms, and license texts below are **verified directly from cloned upstream source code**. No features were assumed from READMEs or marketing demos.

---

## 1. Repositories & Commits Examined

| Project | Repository | Commit Examined | Commit Date | Language / Runtime | License | Runtime Dependencies |
|---|---|---|---|---|---|---|
| **Sparkle** | `github.com/basmilius/sparkle` | `2e9480246213946a594cc096b3ab56d9ab4c4160` | 2026-06-16 | TypeScript / HTML5 Canvas 2D | **MIT** (© 2020–2024 Bas Milius) | `@basmilius/utils` |
| **Vortex** | `github.com/twostraws/Vortex` | `6c01f073c48bc718fed1a97e859eee7bd9914cb8` | 2026-11-25 | Swift / SwiftUI `Canvas` + `TimelineView` | **MIT** (© 2024 Paul Hudson) | None (Apple frameworks only) |
| **Gnist** | `github.com/gergelybardos/gnist` | `def48715fa67c9d412e0a4619ae18d97b20e5b01` | 2026-10-28 | Vanilla JS (ESM) — renderer-agnostic | **MIT** (© 2026 Gergely Bárdos) | None (zero runtime deps) |

---

## 2. Sparkle (`basmilius/sparkle`)

### Architecture & Source Files Examined
- Core: `src/layer.ts`, `src/sprite.ts`, `src/trail.ts`, `src/effect.ts`
- Natural & atmospheric layers: `src/snow/layer.ts`, `src/petals/layer.ts`, `src/leaves/layer.ts`, `src/firepit/layer.ts`, `src/smoke/layer.ts`, `src/fireflies/layer.ts`, `src/fireflies/particle.ts`, `src/butterflies/layer.ts`, `src/aurora/layer.ts`, `src/pollen/layer.ts`

### Key Technical Discoveries
1. **Multi-harmonic atmospheric wind (`snow/layer.ts:69-71`, `petals/layer.ts:67-69`):**
   - Computes global wind from three incommensurate sine harmonics: `sin(t*0.7)*0.5 + sin(t*1.9+3)*0.25 + sin(t*4.3+1)*0.1`, modulated by per-particle `depth` (`0.3..1.0`) and individual `swingAmplitude`/`swingFrequency`.
   - Breaks the robotic pendulum feel of single-sine oscillation.
2. **Dual-harmonic organic wander (`fireflies/particle.ts:103-107`):**
   - Combines two incommensurate frequencies per axis (`sin(t*f1 + p1) + 0.5*sin(t*f2 + p2)`) so fireflies wander smoothly without repeating simple ellipses.
3. **Pre-rendered offscreen sprite caches (`sprite.ts`, `snow/layer.ts:144-222`, `leaves/layer.ts`, `smoke/layer.ts`):**
   - Renders radial glow profiles and botanical silhouettes once onto `64×64` / `128×128` offscreen canvases, then blits via `drawImage` per frame.
4. **Multi-species botanical leaf silhouettes (`leaves/layer.ts`):**
   - Generates three distinct leaf shapes: oval broadleaf with midrib + curved lateral veins, 5-point maple leaf with radiating veins, and slender pointed birch/willow leaf.
5. **Vertical polar aurora curtains (`aurora/layer.ts:91-148`):**
   - Renders vertical ray columns (`step = 4`) with Gaussian horizontal brightness falloff (`exp(-dx^2 / 2σ^2)`), a bright lower emission fringe (`stops 0.04..0.10`), and an upward hue shift toward deep violet (`TOP_HUE = 265`).
6. **Stateful Euler loop & Web-only Canvas:**
   - Every layer mutates particle arrays inside `tick(dt)` with `MULBERRY` PRNG (or `Math.random()` in `fireflies/particle.ts`), so animation is continuous/ambient rather than finite, scrubbable, or audio-synced.

### Strengths vs. Limitations for Halo
- **Strengths:** Natural multi-harmonic wind/wander math, 3-species botanical leaves with veins, and vertical Gaussian polar aurora curtains.
- **Limitations:** Stateful `tick(dt)` loop cannot scrub or lock to Halo's synchronized audio/haptics; `butterflies/layer.ts` is actually simpler than Halo's existing `drawButterfly` (which already includes forewings, hindwings, veins, wing spots, thorax, and antennae); `firepit/layer.ts` uses simple additive ellipses rather than Halo's asymmetric swaying flame tongues; `snow/layer.ts` only has 1 crystal silhouette vs. Halo's 3 crystal silhouettes + feathered tufts.

---

## 3. Vortex (`twostraws/Vortex`)

### Architecture & Source Files Examined
- Core: `Sources/Vortex/System/VortexSystem.swift`, `Sources/Vortex/System/VortexSystem-Behavior.swift`, `Sources/Vortex/System/Particle.swift`, `Sources/Vortex/System/ColorMode.swift`, `Sources/Vortex/Views/VortexView.swift`
- Presets: `Presets/Snow.swift`, `Presets/Fire.swift`, `Presets/Smoke.swift`, `Presets/Fireflies.swift`, `Presets/Magic.swift`, `Presets/Fireworks.swift`, `Presets/Confetti.swift`

### Key Technical Discoveries
1. **SwiftUI `TimelineView` + `Canvas` symbol blitting (`VortexView.swift:21-119`):**
   - Resolves tagged SwiftUI views (`circle.png`, `confetti.png`, `sparkle.png`) via `context.resolveSymbol(id:)` and draws them per particle.
   - Applies `.colorMultiply` and `.projectionTransform(ProjectionTransform(CATransform3D))` via `contextCopy.addFilter(...)` on every particle.
2. **Lifetime color ramps (`ColorMode.ramp`, `VortexSystem-Behavior.swift:80`):**
   - Smoothly interpolates particle color through an ordered stop array over `lifeProgress` (`0..1`), enabling natural cooling/fading transitions.
3. **Velocity-aligned stretch (`VortexView.swift:102-108`):**
   - Elongates particles along `atan2(speed.y, speed.x)` proportional to `velocityMagnitude * stretchFactor`.
4. **Secondary sub-emitters (`SpawnOccasion`: `.onBirth`, `.onUpdate`, `.onDeath`):**
   - Enables fireworks trails (`onUpdate`) and bursts (`onDeath`) by spawning child `VortexSystem` instances.

### Strengths vs. Limitations for Halo
- **Strengths:** Clean API ergonomics for SwiftUI-only apps; lifetime color ramp concept.
- **Limitations:**
  - **Visual simplicity:** Every preset (`Snow`, `Fire`, `Smoke`, `Fireflies`, `Fireworks`) renders the same blurred `circle.png` raster image (`tags: ["circle"]`) — dramatically less distinctive than Halo's custom vector primitives.
  - **Non-deterministic & un-scrubbable:** Uses `Date.timeIntervalSince1970` delta integration and `Double.random`; breaks frame-rate independence and audio/haptic lock.
  - **GPU filter overhead:** Per-particle `addFilter(.colorMultiply)` and `addFilter(.projectionTransform)` trigger SwiftUI `Canvas` offscreen filter passes.
  - **iOS/Apple-only:** Zero Web parity, no Low Power Mode thinning, no Reduced Motion, no audio/haptics.

---

## 4. Gnist (`gergelybardos/gnist`)

### Architecture & Source Files Examined
- Core: `src/core/Gnist.js`, `src/core/Particle.js`
- Forces: `src/forces/Force.js`, `src/forces/DirectionalForce.js`, `src/forces/LinearDrag.js`, `src/forces/OrbitalForce.js`, `src/forces/RadialForce.js`, `src/forces/Vortex.js`
- Path & visual modifiers: `src/modifiers/path/Turbulence.js`, `src/modifiers/path/ElasticAnchor.js`, `src/modifiers/path/SineWave.js`, `src/modifiers/visual/ColorRamp.js`, `src/modifiers/visual/OpacityFade.js`, `src/modifiers/visual/ScaleTween.js`, `src/modifiers/visual/Spin.js`

### Key Technical Discoveries
1. **Clean simulation architecture (`Gnist.js`):**
   - Strict separation between physics simulation and rendering (exports flat `Float32Array` for WebGL or object pool for Canvas 2D), with zero-allocation object pooling and in-place dual-pointer array compaction.
2. **Vortex & Orbital steering with soft-aging core (`Vortex.js:113-169`, `OrbitalForce.js:19-78`):**
   - Combines radial suction (`nx * suctionSpeed`) and tangential spin (`tx * rotationSpeed`) scaled by proximity (`factor = 1 - distance/radius`), plus a **soft-aging buffer zone** near `cullingRadius` so particles fade smoothly instead of popping out at the center.
3. **Pre-computed piecewise-linear `ColorRamp` (`ColorRamp.js:14-64`):**
   - Pre-computes per-segment `dr/dg/db` deltas at construction for O(1) runtime RGB interpolation over normalized particle age.
4. **Critical source-code finding on `Turbulence.js` (`Turbulence.js:114-119`):**
   - Despite its name, `#noise2D(x, y, t)` is implemented as `const n = Math.sin(x * 12.9898 + y * 78.233 + t * 43758.5453); return (n - Math.floor(n)) * 2 - 1;`.
   - This is a **discontinuous white-noise hash** (jumping wildly every frame due to `t * 43758.5453`), NOT smooth Perlin, Simplex, or curl noise. Importing or adapting it would create high-frequency jitter rather than smooth wind currents.

### Strengths vs. Limitations for Halo
- **Strengths:** Vortex radial+tangential swirl intuition (highlighting that Halo's constant-`angularVelocity` `.orbital` lacks angular-momentum spin-up), `ColorRamp` lifetime thermal cooling, and clean force-pipeline design.
- **Limitations:** Stateful Euler integration (`x += vx * dt`, `dt` capped at `0.1s`) is non-deterministic across frame rates and non-scrubbable; zero rendering layer; `Turbulence.js` is white-noise jitter, not smooth flow.

---

## 5. Open-Source License & Dependency Audit

| Repository | License | Commercial Use | Modification | Attribution Obligation | Halo Decision |
|---|---|---|---|---|---|
| `basmilius/sparkle` | MIT | Permitted | Permitted | Copyright + license notice if substantial source copied | **Zero code copied; zero dependency added.** Only high-level mathematical/visual concepts independently reimplemented in Halo's closed-form Swift & TS architecture. |
| `twostraws/Vortex` | MIT | Permitted | Permitted | Copyright + license notice if substantial source copied | **Zero code copied; zero dependency added.** Only thermal color-cooling concept independently reimplemented. |
| `gergelybardos/gnist` | MIT | Permitted | Permitted | Copyright + license notice if substantial source copied | **Zero code copied; zero dependency added.** Only angular-momentum spiral concept independently reimplemented in closed form. |

- **Third-party assets/shaders/textures:** None imported (Vortex's `circle.png`/`confetti.png`/`sparkle.png` are unused and inferior to Halo's procedural vector paths).
- **Runtime dependencies introduced:** **0** (both iOS `Package.swift` and Web `package.json` remain completely untouched).
- **Clean-room compliance:** 100% Halo-owned original Swift and TypeScript code; zero copyleft code or assets read or used.
