# Halo Effects: Experience Performance Report

Tags: [V] measured or computed, with a source. [PENDING] not measured; no number is claimed.

**No physical-device measurement of the new Experience Engine exists.** Everything under §1 predates it and measures the visual renderer only. The engine adds audio scheduling, haptics scheduling, variation and a shared Metal context, none of which has a device number yet.

## 1. Measured: visual renderer, iPhone 16 [V]

Source: [GPU Architecture Audit §2](../gpu/HALO_GPU_ARCHITECTURE_AUDIT.md), from [Scalability Plan §1.1](../audit/HALO_500_EFFECT_SCALABILITY_PLAN.md) and its [raw results](../audit/evidence/device_perf_iphone16.json). Offscreen raster at 3× of the production `EffectRenderer`, 175 effects, before the Experience Engine.

| Fact | Value |
|---|---|
| Median effect, p95 frame (Dark) | 4.7 ms |
| Heaviest (`genie_lamp`) | 11.6 ms |
| Effects above the 8 ms budget | 8 of 175 |
| Correlation of frame cost with particle count | 0.05 |
| Frame cost tracks | Soft-fill area |
| Cached smoke sprite | p95 down 1.4 to 3.0 ms on smoke effects |

The renderer is fill-bound, not simulation-bound. This is offscreen; on-screen pacing and hitches were not measured.

## 2. Computed or tested without a device [V]

| Item | Result | Source |
|---|---|---|
| Show audio buffer | `(duration + 0.45 s) × 44.1 kHz × 2 ch × 4 B`; about 1.9 MB for a 5 s show | `EffectAudioEngine.render`, [Audio Engine](HALO_AUDIO_ENGINE_ARCHITECTURE.md) |
| Haptic pattern | At most 28 events plus recipe energy at most 1.2 | `EffectHapticsEngine.limit`, `experienceProblems` |
| Cost budgets, all 8 representative experiences, every tier | Within `EffectBudget` (peak particles, soft fill, track samples) | `ExperienceEngineTests.representativeExperiences` (simulator) |
| Every catalogue effect within `EffectBudget.standard` under variation | Holds | `EffectVariationTests.catalogueIdentity` (simulator) |
| Pool and stats behaviour | Buffers in power-of-two buckets from 4 KB; a show's frames leak 0 objects | `EffectGPUTests` (simulator) |

These are logic and budget checks. They are not timing.

## 3. Pending: device numbers for the new engine [PENDING]

| Measure | Target source | Status |
|---|---|---|
| Show start latency (script build, audio render, engine start) | Earlier audio render target < 40 ms [U]; no committed target for the total | [PENDING] |
| Audio output latency and the 0.05 s lead | [Timeline Design §3](HALO_MULTIMODAL_TIMELINE_DESIGN.md) | [PENDING] |
| A/V/haptic skew | Earlier proposal: audio within ± 20 ms, haptics within ± 30 ms | [PENDING] |
| Variation cost per frame (`organic()` fbm, 2 octaves) | none | [PENDING] |
| On-screen frame p95 and hitch ratio, 8 heaviest effects | ≤ 8.3 ms at 120 Hz; hitch < 5 ms/s | [PENDING] |
| Memory delta per show | ≤ 24 MB peak, back to baseline | [PENDING] |
| Thermal soak: 50 consecutive shows, tier chosen | none | [PENDING] |
| Engine creation cost (audio, haptics) | none | [PENDING] |
| GPU time | Nothing renders on the GPU yet | n/a |

## 4. Measurement plan

Follows [GPU Performance & Profiling Strategy §6](../gpu/HALO_GPU_PERFORMANCE_AND_PROFILING_STRATEGY.md): iPhone 16 and one Apple 7 device.
1. Offscreen benchmark on both devices with the engine's variation applied (repeat of §1 with the seeded variation, compare per effect).
2. On-screen hitch test (`XCTHitchMetric`), 8 heaviest effects, 5 runs, with sound and haptics on.
3. Start latency: timestamp preparing, audio start and first frame; record per device and Ring/Silent state.
4. Sync: record an experience with an external camera and microphone plus the haptic log; measure audio and haptic offsets against the first frame.
5. Thermal soak and memory as in §6 of the strategy.
6. Record results in this file, device and OS named, replacing [PENDING] one row at a time.

`EffectFrameStats` (`GPU/EffectFrameStats.swift`, tested) is available to collect frame-interval percentiles and the over-budget streak. It is not wired into playback.
