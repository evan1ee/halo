# Halo Effects: CPU/GPU Responsibility Matrix

Tags: [V] verified, [R] recommendation, [U] unverified (needs a device measurement).

**Rule.** Work goes to the GPU when it is per-pixel or massively parallel, *and* its result is consumed on the GPU (rasterised or composited). Otherwise it stays on the CPU. A decision is revisited only with a device measurement: offscreen raster p95 on iPhone 16, plus one older device.

## 1. Matrix

| Responsibility | CPU | GPU | Today [V] | Decision [R] and threshold |
|---|---|---|---|---|
| Effect lifecycle, playback queue, cancellation | ● | | CPU | CPU, always |
| Recipe interpretation and validation | ● | | CPU | CPU, always (platform-independent) |
| Timeline, acts, beats, remap | ● | | CPU | CPU. The remap is evaluated per frame and passed as a uniform |
| Engine composition, budgets | ● | | CPU | CPU, always |
| Seeds and random streams (`SplitMix`, `EffectNoise.derive`) | ● | (consumes) | CPU | CPU derives every seed. The GPU only receives seeds as uniforms |
| Quality tier, adaptive scaling decisions | ● | | CPU | CPU. Reads GPU timings, decides between frames |
| GPU work preparation and dispatch | ● | | — | CPU: encode one command buffer per frame |
| Particle motion, ≤ 2k particles | ● | | CPU closed form or bake | **CPU.** Evaluation is O(n) table lookups and costs < 0.1 ms [U] |
| Particle motion, > 2k particles or per-frame forces | | ● | — | **GPU compute**, ping-pong state buffers. Only for effects that need it (dense swarms, sand) |
| Field & Flow integration | ● | ○ | CPU bake | CPU bake (deterministic, golden-hashed). GPU only together with GPU particles above |
| Procedural noise, per particle | ● | | CPU | CPU |
| Procedural noise, per pixel (fog, plasma, dissolve) | | ● | Metal twin in `EffectPasses.metal` | **GPU**, always |
| Fluid and smoke approximations | | ● | Smoke = stamped sprites (CPU) | Sprites stay CPU while cheap. A grid fluid (P3) is a GPU texture sim, 128² to 256² |
| Shape & Growth geometry generation | ● | | CPU | CPU (build time) |
| Geometry deformation per frame (morph, wobble) | ● | ○ | CPU (`morphTarget` lerp) | CPU for strokes. Vertex shader once strokes are on the Metal renderer |
| **Soft fills: smoke, fog, glow, beams, ribbons** | (fallback) | ● | **CPU raster, the measured bottleneck** | **GPU first.** Instanced quads, analytic or sprite falloff, additive blend |
| Hard fills: sparks, confetti, shards, glyphs | ● | ● | CPU raster | GPU in the Metal renderer for parity (one draw path). Canvas fallback |
| Lighting and glow / bloom | | ● | Canvas `plusLighter` | GPU: additive blending, then two-pass bloom on Tier 3 |
| Screen-space distortion and colour passes | | ● | SwiftUI shaders (inert) | GPU. SwiftUI path now; moves into the Metal renderer's pass chain later |
| Compositing over the app UI | | ● | Core Animation | Unchanged. The Metal surface is a transparent layer |
| Audio render | ● | | CPU offline | CPU, always (never on the GPU, never on the render loop) |
| Haptics | ● | | Core Haptics | CPU, always |

● primary · ○ possible · (fallback) used when the GPU path is unavailable

## 2. Data-flow rule

- **CPU → GPU once per show:** script particle tables, baked tracks and pass parameters are uploaded at show start into shared-storage `MTLBuffer`s. That is ≤ 500 particles × ~64 B plus ≤ 60k track samples × 8 B, about 0.5 MB.
- **CPU → GPU per frame:** a uniform block only (`t`, remapped `t`, viewport, tier), about 64 B.
- **GPU → CPU:** never on the frame path. Timing comes from command-buffer timestamps, not readbacks.
- **Between engines:** shared GPU resources within the frame ([composition design](HALO_GPU_MULTI_ENGINE_COMPOSITION.md)).

## 3. When to revisit

| Signal | Move |
|---|---|
| An effect needs > 2k live particles | GPU particle compute for that effect's layer |
| Soft-fill p95 still > 8 ms on the Metal renderer | Lower the render scale for soft fills (½-res offscreen target) |
| CPU bake > 30 ms at build on the oldest supported device [U] | Move that module's bake to GPU compute, keeping a CPU reference for tests |
| A pass costs > 2 ms GPU at full screen | Run the pass at ½ resolution, then upsample |
