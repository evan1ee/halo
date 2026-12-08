# Halo Effects: GPU Incremental Implementation Plan

Each step lands on its own, keeps every existing effect unchanged (goldens, budgets, all tests), and is gated by the measurement listed for it. The ordering puts the measured bottleneck (fills) before speculative work (GPU simulation).

**Status (2026-12-09):** step 1 is done: the shared Metal context, buffer and texture pools and frame statistics exist and are tested on the simulator. Nothing draws through them yet: the Metal renderer (steps 3 to 5) is not built, and step 0 blocks steps 2 to 6. Step 0 was approved on 2026-12-09, but `xcodebuild -downloadComponent MetalToolchain` failed twice on Xcode 27.2 (27B52) with "Failed fetching catalog for assetType (com.apple.MobileAsset.MetalToolchain)", RequestedBuild 27B47. Retry from Xcode › Settings › Components or after an Xcode update. No GPU timing has been taken on a device. Existing-effect regression validation (this brief's deliverable 7) is in the [Experience Validation Report](../experience/HALO_EXPERIENCE_VALIDATION_REPORT.md).

| # | Step | Depends on | Gate to merge | Status |
|---|---|---|---|---|
| 0 | **Install the Metal Toolchain** on build machines and CI (`xcodebuild -downloadComponent MetalToolchain`) and re-include `EffectPasses.metal` | User approval (download) | Build passes; Light & Surface passes go live; pass tests run with real shaders | **Blocked**: the Metal Toolchain is not installed and its download awaits user approval. `EffectPasses.metal` stays excluded from the package, so the SwiftUI pass shaders are inert |
| 1 | **`EffectGPU` core**: shared device (used by `EffectQuality`), lazy queue, buffer pool and texture pool with lifetimes, `EffectFrameStats` ring | — | Unit tests: pool reuse, buckets, leak count 0, stats p95; no behaviour change | **Done** (2026-12-09, simulator-tested; `GPU/EffectGPU.swift`, `GPU/EffectFrameStats.swift`, `EffectGPUTests`, 6 tests) |
| 2 | Shared shader header `EffectShaderCommon.h`; `EffectPasses.metal` calls it; Swift ↔ header layout test | 0 | Pass output unchanged (snapshot) | Planned |
| 3 | `EffectMetalSurface` (`CAMetalLayer` + display link) and `FrameScheduler` (3 in flight), drawing *only* the composite of a cleared frame | 0, 1 | No leaks over 300 frames; main thread never waits; command-buffer error fallback test | Planned |
| 4 | `EffectMetalRenderer` **soft fills** (instanced sprites, additive, `rgba16Float` target), Canvas for the rest | 3 | Parity SSIM > 0.95 on the 8 heavy effects; device p95 for those 8 ≤ 8 ms on iPhone 16 | Planned |
| 5 | Metal renderer for all kinds (hard shapes, strokes with morph in the vertex shader, glyph atlas) | 4 | Parity for every catalogue effect; on-screen hitch run | Planned |
| 6 | Passes inside the Metal frame (`generators`, `distort`, `color` nodes), sharing the header with the SwiftUI path | 2, 5 | Pass parity with the SwiftUI path | Planned |
| 7 | Adaptive scaling (render scale, frame-rate cap, persisted GPU-time demotion) | 1, 5 | Thermal soak; identity checks (counts and timing unchanged under scaling) | Planned |
| 8 | Bloom (Tier 3) | 5 | GPU time ≤ +1 ms on iPhone 16 | Planned |
| 9 | GPU particle compute (ping-pong) for > 2k-particle effects | 5, and an effect that needs it | CPU reference parity ±0.5 pt over 2 s; budget extended per tier | On demand |
| 10 | Grid fluid (texture sim, 128²–256²) for ink and volumetric smoke | 5, and an effect that needs it | Device GPU time ≤ 2 ms at 192² | On demand |
| 11 | Indirect rendering (ICBs) | 9 or 10, if CPU encode is measured > 1 ms | Encode-time reduction measured | Only if measured |

**Not planned:**
- a dynamic render graph;
- GPU audio;
- GPU-side recipe interpretation;
- moving the CPU bake to the GPU without a measured build-time problem;
- any third-party dependency (Metal, QuartzCore and Synchronization are system frameworks).

**Web** follows after 500 effects. Its counterparts are WebGL2 or WebGPU for steps 4–8, and the recipe schema needs no change.
