# Halo Effects: GPU Performance & Profiling Strategy

Tags: [V] verified, [R] recommendation, [U] unverified.

## 1. What is measured today [V]

| Measure | Tool | Status |
|---|---|---|
| Offscreen raster p50, p95 and max per effect, iPhone 16 at 3× | `EffectDevicePerfBenchmark` (throwaway host) | Done for 175 effects ([evidence](../audit/evidence/device_perf_iphone16.json)) |
| Cost budget (peak particles, soft fill, track samples) | `EffectCost.measure`, unit tests | Every effect, every CI run |
| On-screen pacing, hitches | — | Not measured |
| GPU execution time | — | Nothing on the GPU yet |
| Memory | — | Not measured |

## 2. Runtime instrumentation [R]

| Metric | Source | Cost |
|---|---|---|
| Frame interval and missed frames | `CADisplayLink` `targetTimestamp` vs the actual callback time | Free |
| CPU encode time | `ContinuousClock` around encoding | Free |
| **GPU time per frame** | `MTLCommandBuffer.gpuEndTime − gpuStartTime` in the completion handler | Free |
| GPU time per node (debug builds) | `MTLCounterSampleBuffer` at stage boundaries where `device.supportsCounterSampling(.atStageBoundary)` | Debug only |
| GPU memory | `MTLDevice.currentAllocatedSize` at show start and end | Free |
| Pool occupancy | `EffectGPU` pools: outstanding and cached bytes | Free |
| Signposts | `os_signpost` intervals: `show.build`, `show.prepare`, `frame.encode`, `frame.gpu` (subsystem `one.mbm.halo.effects`) | ~µs |

All of it goes into a `EffectFrameStats` ring (last 120 frames: rolling p50 and p95 of frame, CPU and GPU time). Nothing is logged per frame in release builds.

## 3. Quality controls [R]

| Control | Values | Who sets it |
|---|---|---|
| Tier | mobile / high / experimental | `EffectQuality.tier(for:)` at show start [V] |
| Particle budget | `tier.budget` (×0.6 / ×1 / ×1.4 of standard) [V] | Budget check at compose [V] |
| Pass limit | 1 / 2 / 3 [V] | `fitPasses` [V] |
| Render scale (soft fills) | 1, ¾, ½ | Tier, then adaptive |
| Render scale (passes) | 1, ½ | Tier, then adaptive |
| Simulation resolution (grid fluid) | 256², 192², 128² | Tier |
| Bloom | off / on | Tier 3 only |
| Frame rate | 120 → 60 cap | Adaptive, ProMotion only |

## 4. Adaptive scaling, without losing identity [R]

**At show start:**
- start from the tier;
- then demote one step if the **persisted rolling p95 of GPU time** for that tier exceeds 8 ms over the last 3 shows (stored in `UserDefaults`, per app version).

This makes the tier reflect *measured* performance on this device, not its name.

**During a show**, only cheap, invisible steps are allowed, in this order. Each step triggers after 6 consecutive frames over budget and waits 30 frames before the next:
1. Frame-rate cap 120 → 60.
2. Soft-fill render scale 1 → ¾ → ½.
3. Pass render scale 1 → ½.
4. Drop non-identity passes (identity passes and their substitutes stay).

**Never during a show:**
- change particle counts, tracks, timing or colours;
- drop an identity pass.

Those are the effect's identity, and changing them mid-show would read as a glitch.

**Thermal:**
- `fair` lowers one tier at the next show [V];
- `serious` means mobile [V];
- `critical` means no show [V].

A `thermalStateDidChangeNotification` mid-show to `serious` applies steps 1–3 at once.

## 5. Determinism [R]

| Path | Guarantee |
|---|---|
| CPU script and bake | Bit-exact per seed; golden-hashed [V] |
| GPU rendering of the script | Same frame for the same script and `t` on one GPU family. Pixels may differ across families (fp rounding); parity is tolerance-tested, not hashed |
| GPU simulation (future) | Deterministic for a fixed seed, fixed step and the same GPU family. Fixed `dt` per step, no atomics in reductions that feed positions, seeds from `EffectNoise.derive`. Tests compare against a CPU reference over 2 s with tolerance (positions ±0.5 pt) |

## 6. Profiling protocol on physical iPhones [R]

**Devices:** iPhone 16 (A18, Apple 9) and one Apple 7 device (A14/A15), as the floor of the high tier [U: which devices the team has].

For each wave:
1. Run the offscreen benchmark on both devices (Canvas, and Metal once it exists).
2. Run an on-screen hitch test: an `XCTHitchMetric` UI test playing the 8 heaviest effects full-screen on a test account, ×5 runs.
3. Take an Instruments **Metal System Trace** for the 3 heaviest effects. Record GPU time per encoder, bandwidth, and whether tile memory stays resident.
4. Run a thermal soak: 50 consecutive shows. Record thermal-state transitions and the tier chosen.

**Acceptance:**

| Measure | Target |
|---|---|
| Frame p95 (on-screen) | ≤ 8.3 ms on ProMotion at 120 Hz; ≤ 16.7 ms otherwise |
| GPU time p95 | ≤ 6 ms at the high tier |
| Hitch ratio | < 5 ms/s |
| Memory delta per show | ≤ 24 MB peak, back to baseline after the show |
| Leaked GPU objects | 0 |
