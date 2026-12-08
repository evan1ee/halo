# Halo Advanced Effects — Sensory Report

## Model

Each effect is one shared script. Visual peaks (flashes, shakes), audio cues and haptics all sit on the same timeline, which is evaluated identically on iOS and Web. Because of that, no new synchronisation system was needed. The work was to audit how the existing timelines line up and fix the gaps.

## Audit

- **Rule:** across all 119 effects (seed 42), every *strong* visual peak must have an audio cue within ±60 ms. A strong peak is a flash with strength ≥ 0.2 or a shake with amplitude ≥ 5 pt.
- **First pass:** 19 peaks were flagged.
- **Over-flagging:** several of those were false positives. In fireworks and similar effects, the haptic pattern comes from the boom cues, so peaks that looked "unaccented" were already covered by their own boom.
- **Triage:** each remaining flag was rendered and judged by eye against its timeline. This produced three real defects and five intentionally silent moments.

### Fixed

| Effect | Defect | Fix (timeline only) |
|---|---|---|
| glitch_rain | The `zap` landed 100 ms after the glitch flash at 0.45 s, so the sound trailed the picture | Moved `zap` from 0.55 s to 0.45 s |
| red_alert | The third alarm flash at 1.55 s had no accent (the first two did) | Added `zap @ 1.55` (intensity 0.6), centred |
| volcano | The aftershock shake (eruption + 0.62 s ≈ 1.02 s) was silent | Added `bassDrop @ 1.02` (intensity 0.52) at the vent |

Both new cues are appended at the end of their choreographies. `cue()` draws from the seeded stream, so appending them leaves every particle unchanged (census: identical particle signatures).

### Intentionally silent (allowlist in the regression test)

| Peak | Why silent |
|---|---|
| boom @ 0.05 | A low pre-tremor under a haptic swell, building anticipation before the hit |
| mind_blown @ 0.54 | Anticipation tremor before the burst |
| volcano @ 0.05 | Ground rumble before the eruption |
| lightning @ 2.35 | Distant sheet lightning; silence sells the distance |
| drumroll @ 0.2 | The roll is already sounding; a separate accent would double it |

## Regression

The test `gives every strong visual impact an audio accent…` (`web/src/features/effects/effectAdvanced.test.ts`) and its Swift twin (`EffectAdvancedTests.swift`) enforce the ±60 ms rule over the whole catalogue, with exactly this allowlist. Any new unaccented peak will fail CI.

## Not verified (PENDING, physical device)

- Audio audition on device speakers and headphones, including loudness of the new cues relative to their neighbours.
- Taptic Engine feel of haptics derived from the changed cues.
- Perceived audio/visual latency under load.

These need a physical iPhone and are tracked in [Final Acceptance](HALO_ADVANCED_EFFECTS_FINAL_ACCEPTANCE.md).
