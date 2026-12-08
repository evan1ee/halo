# Halo Effects: Shared Metal Resource Architecture

Tags: [V] verified, [R] recommendation, [U] unverified.

## 1. One context, owned by the effects system [R]

```
EffectGPU (process-wide, lazily created, iOS only — HaloDesignSystem/Components/Effects/GPU/)
├── device: MTLDevice                       one, shared (replaces the ad-hoc device in EffectQuality)
├── queue: MTLCommandQueue                  one; every engine encodes into the frame's command buffer
├── library: MTLLibrary?                    Bundle.module default.metallib; nil when shaders are not built
├── pipelines: PipelineCache                compute + render states keyed by (function, constants, pixel format)
├── buffers: BufferPool                     size-bucketed (powers of two ≥ 4 KB), .storageModeShared
├── textures: TexturePool                   keyed by (width, height, pixelFormat, usage); .private, memoryless where possible
├── frames: FrameScheduler                  ≤ 3 frames in flight (counter + skip), per-frame uniform ring
└── stats: GPUStats                         frame time, GPU time, allocated size (see the profiling strategy)
```

| Rule | Why |
|---|---|
| Engines never call `MTLCreateSystemDefaultDevice` or `makeCommandQueue` | One device and one queue; a single submission order |
| Engines request pipelines by name from `PipelineCache` | Each pipeline is compiled once, asynchronously (`makeComputePipelineState(function:) async`), off main |
| Engines borrow buffers and textures from the pools for one frame or one show, and return them | No per-frame allocation; bounded memory |
| Only `FrameScheduler` creates command buffers | Coordinated submission; one completion handler per frame |
| `EffectGPU` is `nil` when there is no device or library | Callers fall back to Canvas; no crash path |

**Isolation:**
- `EffectGPU` is a `final class` marked `Sendable`. Metal objects are thread-safe for creation and encoding.
- Pools are guarded by a `Mutex` (Swift `Synchronization`, no new dependency).
- Nothing touches the main actor except publishing a finished drawable.

## 2. Resource lifetimes [R]

| Lifetime | Resources | Created | Released |
|---|---|---|---|
| Process | device, queue, library, pipeline cache | First show that needs the GPU | Never. `PipelineCache` is trimmed on memory warning |
| Show | Particle table buffer, track buffer, pass parameter buffer, sim state (ping-pong pair), sim textures | `EffectMetalRenderer.prepare(script)` at show start, off main | Show end or cancel; returned to the pools |
| Frame | Uniform slice, transient intermediate textures (bloom, ½-res soft-fill target) | Each frame from the ring or pool | Returned in the command buffer's completion handler |
| Pool idle | Pooled buffers and textures unused for 10 s or on memory warning | — | Purged (`UIApplication.didReceiveMemoryWarningNotification`, `setPurgeableState(.empty)`) |

**Leak guard:** a debug assertion at show end checks that the pool's outstanding count is 0, and a test drives prepare → 300 frames → end and asserts it.

## 3. Buffers [R]

- **Layout:** Swift structs mirrored in a shared header (`EffectGPUTypes.h`), with `SIMD` types and explicit padding. A unit test checks `MemoryLayout<T>.stride` and `.alignment` against the header's sizes, so a mismatch fails CI, not the GPU.
- **Alignment:** uniform slices are 256-byte aligned in the ring, which meets every `setBuffer(offset:)` rule on all Apple GPUs. Storage buffers are 16-byte aligned.
- **Storage modes:**
  - `.shared` for buffers the CPU writes once per show or per frame (Apple GPUs use unified memory, so there is no blit);
  - `.private` for GPU-only simulation state and intermediates.
- **Ping-pong:** sim state is two `.private` buffers or textures, swapped by index per step. No CPU copy.

## 4. Textures [R]

- Formats: `.bgra8Unorm_srgb` for the drawable, `.rgba16Float` for HDR accumulation of additive light (bloom), `.r8Unorm` or `.r16Float` for masks and density fields.
- `.memoryless` storage for attachments that live inside one render pass (MSAA resolve, depth if used) on Apple GPUs.
- Sprites (the smoke disc, glyph atlas) are uploaded once per process and kept in the pool's pinned set.

## 5. Frame scheduling [R]

- The **surface** is one `CAMetalLayer` in a `UIViewRepresentable` (`EffectMetalSurface`), transparent and `isOpaque = false`, the size of the show. Frames are driven by `CADisplayLink` (ProMotion-aware `preferredFrameRateRange`), not `TimelineView`.
- **Per frame:**
  1. if 3 frames are already in flight, skip this tick. Never block: the repo lint bans `DispatchSemaphore`, and waiting on the display-link thread would only add latency;
  2. write the uniforms;
  3. encode compute, then render, then passes;
  4. `present(drawable)`;
  5. commit;
  6. decrement the in-flight counter in the completion handler.
- **Time** comes from the display link's `targetTimestamp` minus the show start. That is the same show time the audio and haptics use ([timeline design](../experience/HALO_MULTIMODAL_TIMELINE_DESIGN.md)).

## 6. Failure handling [R]

| Failure | Handling |
|---|---|
| No device / no library (toolchain not installed, simulator without support) | `EffectGPU.shared == nil` → Canvas renderer |
| Pipeline compile error | Logged once. That feature (pass kind or sim) is marked unavailable for the process, and its substitute is used |
| Command buffer `status == .error` (`MTLCommandBufferError`: timeout, page fault, `notPermitted` in background) | The completion handler flags `degraded`. The rest of the show plays on Canvas from the next frame; the next show retries the GPU. Three failures in a session disable the GPU path until relaunch |
| App enters background | Stop the display link and drop the show (shows never run in the background). Background GPU submission is not permitted on iOS |
| Memory warning | Purge pools; the current show keeps its own resources |

## 7. Relation to SwiftUI shaders [V → R]

SwiftUI's `distortionEffect` and `colorEffect` run on SwiftUI's own Metal device and queue, so they cannot share buffers or command buffers with `EffectGPU`. The shader **source** can be shared:
- the maths lives in `inline` functions in a header (`EffectShaderCommon.h`): noise, SDF ring, lens, swirl;
- the `[[stitchable]]` wrappers (SwiftUI) and the Metal renderer's fragment functions both call it.

One implementation, two hosts:
- the SwiftUI path serves inline cards, and also full screen until the Metal renderer ships;
- the Metal renderer then runs passes inside its own frame.
