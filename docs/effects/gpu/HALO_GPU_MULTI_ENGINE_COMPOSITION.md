# Halo Effects: Multi-Engine GPU Composition

Tags: [V] verified, [R] recommendation.

## 1. Starting point [V]

Engines already compose at **build time** into one `EffectScript`:
- recipe layers → Field & Flow → Shape & Growth → Environment → Light & Surface passes;
- the order is fixed, there is one budget, and engines share the timeline and named curves.

The GPU design keeps that. Engines do not render; they **contribute data to the script**. One renderer turns the script into a frame. That is how duplicate simulation and duplicate rendering are avoided by construction.

## 2. Frame plan, not a general render graph [R]

At show start, `EffectMetalRenderer.prepare(script)` derives a **static frame plan** from the script. It is a short ordered list of nodes, each declaring what it reads and writes:

| # | Node | Kind | Reads | Writes | Present when |
|---|---|---|---|---|---|
| 1 | `simulate` | compute | particle table, state[A], fields | state[B] | Script has GPU-simulated particles (none today) |
| 2 | `fluid` | compute | density/velocity tex[A] | tex[B] | Script has a grid fluid block (P3) |
| 3 | `softFills` | render (instanced, additive, ½ or full res) | particle table, tracks, sprite atlas | `softTarget` (`rgba16Float`) | Any smoke, fog, glow, beam or ribbon |
| 4 | `shapes` | render (instanced quads, stroke meshes) | particle table, tracks, glyph atlas | `sceneTarget` | Always |
| 5 | `generators` | render (full-screen) | pass params | `sceneTarget` (behind or in front) | Fog, ring or sky passes |
| 6 | `bloom` | 2× render (down/up) | `sceneTarget` | `bloomTarget` | Tier 3 and the script asks for glow |
| 7 | `composite` | render | `softTarget`, `sceneTarget`, `bloomTarget` | drawable | Always |
| 8 | `distort` / `color` | render (full-screen, reads previous) | drawable copy or `sceneTarget` | drawable | Distortion or colour passes (≤ tier limit) |

**Why a static list:**
- Halo frames have ≤ 8 nodes, and their set is known when the show is built.
- A dynamic render graph (with resource aliasing and pass culling at runtime) would be a parallel architecture with no measured need.
- The plan is data, so tests can assert it: "the portal plan has softFills → shapes → generators → composite → distort".

## 3. Dependencies and synchronisation [R]

- **One command buffer per frame, nodes encoded in plan order.** Metal tracks hazards on resources from the same queue, so compute → render dependencies within one command buffer need no fences (`.hazardTrackingModeTracked`, the default).
- Ping-pong state uses index swaps, never CPU copies. State[B] of frame *n* is state[A] of frame *n+1*.
- Intermediate textures (`softTarget`, `bloomTarget`) come from the texture pool, one set per in-flight frame, and are returned in the completion handler.
- When the renderer composites from its own targets, a distortion pass samples `sceneTarget` directly, so the drawable is never read back.

## 4. Shared resources between engines [R]

| Resource | Producer | Consumers |
|---|---|---|
| Particle table (all layers, one buffer) | Script upload | `simulate`, `softFills`, `shapes` |
| Track buffer (Field & Flow, Shape & Growth, Environment bakes) | Script upload | `softFills`, `shapes` |
| Noise | `EffectShaderCommon.h` functions with seeds from `EffectNoise.derive` | `generators`, `distort`, `fluid` |
| Named curves (portal radius, and so on) | Choreography → pass params buffer | `generators`, `distort` (same curve, no recomputation) |
| Sprite atlas (smoke disc, glyphs) | Process-lifetime upload | `softFills`, `shapes` |

There is no engine-owned GPU state. Engines contribute only through the script, so adding an engine adds data, not render passes. The exception is a genuinely new primitive (a fluid grid), which adds one plan node.

## 5. Canvas parity [R]

- The Canvas renderer stays the reference.
- A parity test renders a fixed set of frames from both renderers, at 1× on the simulator, and compares them:
  - per-channel mean error < 2/255 for hard shapes;
  - SSIM > 0.95 for soft fills, since the analytic falloff differs slightly from Core Graphics gradients.
- It runs for every effect in the catalogue before the Metal renderer becomes the default for any tier.

## 6. Rollout [R]

The rollout is per tier and per effect, behind `EffectGPU.shared != nil && tier >= .high`:
1. The 8 effects above 8 ms (fill-bound) first.
2. Then all effects, once parity and on-screen pacing pass.
3. Inline previews stay on Canvas. They are small, and Canvas is cheaper than a Metal surface there.
