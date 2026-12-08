# Halo Effects: GPU Architecture Audit

Tags: [V] verified from code or measurement, [R] recommendation, [U] unverified.
Scope: the iOS Multi-Engine VFX system (`ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/`). Web is out of scope (iOS-first until 500 effects).

## 1. What runs where today [V]

| Stage | Where it runs | Evidence |
|---|---|---|
| Recipe interpretation, composition, capability modules | CPU, off main, once per show | `EffectPlayer.run` builds the script in a detached task; `EffectStage.compose` |
| Simulation | **None per frame.** Motion is closed form (`Motion.position(at:)`) or a baked track (`ParticleTrack`, Catmull-Rom). Baking happens at build time on the CPU, ≤ 60,000 samples per show | `Engine/EffectScript.swift`, `Modules/FlowFieldModule.swift`, `Modules/EffectBudget.swift` |
| Rasterisation | **CPU.** SwiftUI `Canvas(rendersAsynchronously: true)` → Core Graphics paths, gradients and sprite stamps, drawn off the main thread | `Engine/EffectPlayer.swift`, `Engine/EffectRenderer.swift` |
| Compositing to screen | GPU, by Core Animation / the render server (implicit; no app code) | — |
| Screen-space passes (distortion, generated light, colour) | GPU, through **SwiftUI's own Metal pipeline** (`distortionEffect` / `colorEffect` with `[[stitchable]]` functions). Built in this branch; inert, because the `.metal` file is excluded until the Metal Toolchain is installed | `Engine/EffectPassLayer.swift`, `Shaders/EffectPasses.metal`, `Package.swift` |
| Audio | CPU, offline render into one buffer | `Engine/EffectAudioEngine.swift` |
| Haptics | Core Haptics, one pattern | `Engine/EffectHapticsEngine.swift` |
| Quality | CPU. GPU family from `MTLCreateSystemDefaultDevice().supportsFamily`, plus heat and Low Power | `Modules/EffectQuality.swift` |

**Explicit Metal objects in the codebase:** one `MTLDevice`, created once to read the GPU family. There is no command queue, no pipeline state, no buffer and no texture [V: `grep` over `ios/`].

## 2. Measured cost [V]

The iPhone 16 measurement covers all 175 effects × 2 themes, offscreen raster at 3× ([Scalability Plan §1.1](../audit/HALO_500_EFFECT_SCALABILITY_PLAN.md)):

| Fact | Value |
|---|---|
| Median effect, p95 frame (Dark) | 4.7 ms |
| Heaviest (`genie_lamp`) | 11.6 ms |
| Effects above the 8 ms budget | 8 of 175 |
| Correlation of frame cost with particle count | **0.05** |
| What frame cost tracks | Soft-fill area (smoke, fog, beams, ribbons, glows) |
| Cheaper smoke (cached sprite instead of per-lobe gradients) | p95 −1.4 to −3.0 ms on the smoke effects |

**Conclusion:**
- **Halo's bottleneck is fill-rate on the CPU rasteriser, not simulation.**
- Peak particles are capped at 500 [V: `EffectBudget.standard`], and motion costs almost nothing per frame (closed form or a table lookup).
- A GPU particle simulator would speed up the part that is already cheap.
- Moving **soft fills** to the GPU speeds up the part that is expensive.

## 3. Requirement-by-requirement status

| Requirement (brief §) | Status | Notes |
|---|---|---|
| §1 CPU: lifecycle, recipes, timeline, composition, seeds, quality | **Satisfied [V]** | `EffectPlayer`, `EffectRecipe`, `EffectChoreography`, `EffectStage`, `SplitMix` / `EffectNoise.derive`, `EffectQuality` |
| §1 CPU: GPU workload preparation and dispatch | Missing | Nothing to dispatch yet |
| §1 GPU: shader-based effects, screen-space distortion | **Partly [V]** | Light & Surface passes via SwiftUI. Inert until the toolchain is installed |
| §1 GPU: particle sim, fields, fluids, noise, geometry, lighting, compositing | Missing | Fields and noise exist on the CPU (bake). Noise has a Metal twin in `EffectPasses.metal` |
| §2 Shared device, queue, pipelines, buffers, textures, pools, lifetime | Missing | The only device is in `EffectQuality`, used for the family query alone |
| §3 GPU simulation (ping-pong, compute fields, fluid textures, indirect) | Missing | Not needed by any shipped effect (see §2). Needed for P3 fluids and > 2k-particle effects |
| §4 Multi-engine GPU composition | Missing at GPU level; **satisfied at script level [V]** | Engines already compose into one `EffectScript`, in a fixed order with a shared budget |
| §5 Frame time, GPU time, memory, adaptive quality | **Partly [V]** | Static tiers, tier-scaled budgets, heat and Low Power. No runtime frame or GPU timing. No adaptive step-down |
| §5 Tiers from capability, not device names | **Satisfied [V]** | Tiers use `MTLGPUFamily`, never model names |
| §6 Determinism with a fixed seed | **Satisfied for the CPU path [V]** | Goldens hash particles, motion and cues. GPU simulation needs its own policy ([Performance & Profiling](HALO_GPU_PERFORMANCE_AND_PROFILING_STRATEGY.md) §5) |
| §6 Command-buffer failure, leaks, main-thread blocking | N/A today | Nothing is submitted |
| §6 Profiling on physical iPhones | **Partly [V]** | Offscreen raster on iPhone 16 measured. On-screen pacing and GPU time not measured |
| §7 Recipes platform-independent | **Satisfied [V]** | Recipes name passes and blocks, never Metal types |

## 4. Constraints the design must respect [V]

1. **SwiftUI owns the screen.** Effects are SwiftUI views over the timeline. The timeline is a UIKit-backed `List`, so the host hook cannot reach it today.
2. **SwiftUI shaders run on SwiftUI's device and queue.** The app cannot share buffers or textures with them, or put them in its own command buffer. Shared infrastructure only becomes possible once Halo draws into its own Metal surface (`CAMetalLayer` / `MTKView` wrapped in a `UIViewRepresentable`).
3. **The Metal Toolchain is not installed** on the build machine. Any `.metal` source breaks the build until it is, which is why `EffectPasses.metal` is excluded. Swift-side Metal API code compiles without it.
4. **Determinism contract:** goldens hash the *script*, not pixels. Anything simulated on the GPU at show time sits outside that contract unless it is baked or tested with tolerances.
5. **Show shape:** ≤ 5 s, one show at a time (`EffectPlaybackCoordinator`), never interactive. Resources can live per show and be released at its end.

## 5. Verdict [R]

**Make the GPU first-class for rasterising fills, passes and compositing.** Treat it as a *second rasteriser of the same `EffectScript`* (`EffectMetalRenderer`) behind a shared `EffectGPU` context, not as a new engine stack.
- Keep simulation on the CPU bake by default.
- Add GPU compute only where a measured workload needs it: grid fluids, > 2k particles, per-pixel fields.
- Canvas stays the reference renderer, the fallback, and the Web-parity path.

The concrete layering is in the [Shared Metal Resource Architecture](HALO_GPU_SHARED_METAL_RESOURCE_ARCHITECTURE.md) and the [Multi-Engine GPU Composition](HALO_GPU_MULTI_ENGINE_COMPOSITION.md) docs.
