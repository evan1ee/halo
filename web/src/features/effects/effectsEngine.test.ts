import { describe, expect, it } from 'vitest';
import {
  buildEffectRootContent,
  decodeEffect,
  EFFECT_CATALOG,
  EFFECT_KIND,
  type EffectState,
} from '@/domain/interactive/effect';
import { decodeInteractiveEvent } from '@/domain/interactive/envelope';
import { buildEffectScript } from './buildScript';
import { renderEffectAudioChannels } from './effectAudio';
import { EFFECT_MAX_DURATION, type EffectPlayerIntensity } from './effectScript';
import { EFFECT_REGISTRY_IDS } from './library/registry';
import {
  EffectPlaybackCoordinator,
  MemoryPlayedEffects,
  PlayedEffectsLog,
} from './playbackCoordinator';
import { SplitMix } from './splitMix';

describe('Halo Effects Engine parity with iOS', () => {
  it('registers all 119 catalog effects 1:1 with EffectRegistry', () => {
    const catalogIds = new Set(EFFECT_CATALOG.map((e) => e.id));
    const registryIds = new Set(EFFECT_REGISTRY_IDS);
    expect(catalogIds.size).toBe(119);
    expect(registryIds).toEqual(catalogIds);
  });

  it('builds every effect across all intensities within maximumDuration (5.0s)', () => {
    const intensities: EffectPlayerIntensity[] = ['subtle', 'normal', 'epic'];
    for (const entry of EFFECT_CATALOG) {
      for (const intensity of intensities) {
        const script = buildEffectScript({
          effect: entry.id,
          seed: 42n,
          width: 390,
          height: 844,
          intensity,
        });
        expect(script.duration, `${entry.id} (${intensity}) duration`).toBeGreaterThan(0);
        expect(script.duration, `${entry.id} (${intensity}) max`).toBeLessThanOrEqual(
          EFFECT_MAX_DURATION,
        );
        const totalParticles = script.back.length + script.light.length + script.front.length;
        expect(totalParticles, `${entry.id} (${intensity}) particles`).toBeGreaterThan(0);

        for (let i = 1; i < script.cues.length; i++) {
          expect(script.cues[i]!.time).toBeGreaterThanOrEqual(script.cues[i - 1]!.time);
        }
      }
    }
  });

  it('produces identical deterministic scripts for the same seed', () => {
    const a = buildEffectScript({
      effect: 'fireworks',
      seed: 0xdead_beefn,
      width: 390,
      height: 844,
      intensity: 'normal',
    });
    const b = buildEffectScript({
      effect: 'fireworks',
      seed: 0xdead_beefn,
      width: 390,
      height: 844,
      intensity: 'normal',
    });
    expect(a.duration).toBe(b.duration);
    expect(a.light.length).toBe(b.light.length);
    expect(a.cues).toEqual(b.cues);
    expect(a.light[0]?.origin).toEqual(b.light[0]?.origin);
  });

  it('matches SplitMix 64-bit sequence deterministically', () => {
    const rng = new SplitMix(1n);
    const first = rng.next();
    expect(first).toBe(0x910a_2dec_8902_5cc1n);
  });

  it('synthesizes bounded stereo PCM audio from cues', () => {
    const script = buildEffectScript({
      effect: 'fireworks',
      seed: 7n,
      width: 390,
      height: 844,
    });
    const { left, right } = renderEffectAudioChannels(script.cues, script.duration);
    expect(left.length).toBeGreaterThan(44_100);
    expect(right.length).toBe(left.length);
    let maxAbs = 0;
    for (let i = 0; i < left.length; i += 37) {
      maxAbs = Math.max(maxAbs, Math.abs(left[i]!), Math.abs(right[i]!));
    }
    expect(maxAbs).toBeGreaterThan(0.01);
    expect(maxAbs).toBeLessThanOrEqual(0.8001);
  });

  it('synthesizes audible clink, siren, drumroll and arcade cues and scales screen shake by intensity', () => {
    for (const kind of ['clink', 'siren', 'drumroll', 'arcade'] as const) {
      const { left } = renderEffectAudioChannels(
        [{ time: 0, kind, intensity: 1, pan: 0, variation: 5n }],
        1.2,
      );
      let peak = 0;
      for (let i = 0; i < left.length; i += 19) peak = Math.max(peak, Math.abs(left[i]!));
      expect(peak, `${kind} peak`).toBeGreaterThan(0.01);
      expect(peak, `${kind} bounded`).toBeLessThanOrEqual(0.8001);
    }

    for (const effect of [
      'mic_drop',
      'volcano',
      'fist_bump',
      'pinata',
      'red_alert',
      'slap',
      'drumroll',
      'dragon_flight',
      'black_hole',
    ]) {
      const subtle = buildEffectScript({ effect, seed: 7n, width: 390, height: 844, intensity: 'subtle' });
      const normal = buildEffectScript({ effect, seed: 7n, width: 390, height: 844, intensity: 'normal' });
      const epic = buildEffectScript({ effect, seed: 7n, width: 390, height: 844, intensity: 'epic' });
      expect(normal.shakes.length, `${effect} shakes`).toBeGreaterThan(0);
      expect(subtle.shakes[0]!.amplitude).toBeLessThan(normal.shakes[0]!.amplitude);
      expect(normal.shakes[0]!.amplitude).toBeLessThan(epic.shakes[0]!.amplitude);
    }
  });

  it('encodes wire payload with UInt32 seed, defaultSentence fallback, and forces fullScreen for sparkles with text', () => {
    const normalContent = buildEffectRootContent({ effectId: 'fireworks', seed: 12345 });
    expect(normalContent.body).toBe('🎆 sent fireworks');
    const env = (normalContent['one.mbm.halo.interactive'] as Record<string, unknown>)
      .data as Record<string, unknown>;
    expect(env.seed).toBe(12345);
    expect(env.intensity).toBeUndefined();

    const sparkleWithText = buildEffectRootContent({
      effectId: 'sparkles',
      text: 'Congrats!',
      intensity: 3,
      seed: 99,
    });
    expect(sparkleWithText.body).toBe('✨ Congrats!');
    const decodedImp = decodeInteractiveEvent({
      eventId: '$ev1',
      type: 'm.room.message',
      sender: '@a:example.com',
      originServerTs: 1_000,
      content: sparkleWithText,
      isRedacted: false,
    });
    expect(decodedImp?.envelope.kind).toBe(EFFECT_KIND);
    const state = decodeEffect(decodedImp!);
    expect(state?.presentation).toBe('fullScreen');
    expect(state?.seed).toBe(99n);
    expect(state?.intensity).toBe(3);
  });
});

describe('EffectPlaybackCoordinator', () => {
  function makeEffect(id: string, effectId = 'fireworks', text?: string): EffectState {
    const entry = EFFECT_CATALOG.find((e) => e.id === effectId)!;
    return {
      eventId: id,
      effect: entry,
      text,
      seed: 1n,
      intensity: 2,
      presentation: text ? 'fullScreen' : entry.presentation,
    };
  }

  it('auto-plays live fullScreen effects within 120s once, queues up to 3, and ignores stale ones', () => {
    const now = 1_000_000;
    const log = new PlayedEffectsLog(new MemoryPlayedEffects());
    const coord = new EffectPlaybackCoordinator(log, () => now);

    const e1 = makeEffect('$1');
    const e2 = makeEffect('$2');
    const e3 = makeEffect('$3');
    const e4 = makeEffect('$4');
    const e5 = makeEffect('$5');
    const stale = makeEffect('$stale');

    // Stale (> 120s old) does not auto-play on arrival
    coord.arrived(stale, now - 121_000);
    expect(coord.snapshot().playing).toBeNull();

    // Queue: e1 plays, e2..e4 queued (limit 3), e5 dropped from autoplay
    coord.arrived(e1, now - 5_000);
    coord.arrived(e2, now - 4_000);
    coord.arrived(e3, now - 3_000);
    coord.arrived(e4, now - 2_000);
    coord.arrived(e5, now - 1_000);

    expect(coord.snapshot().playing?.eventId).toBe('$1');
    expect(log.contains('$1')).toBe(true);
    expect(log.contains('$4')).toBe(true);
    expect(log.contains('$5')).toBe(false);

    coord.finished(e1);
    expect(coord.snapshot().playing?.eventId).toBe('$2');
    coord.finished(e2);
    expect(coord.snapshot().playing?.eventId).toBe('$3');
    coord.finished(e3);
    expect(coord.snapshot().playing?.eventId).toBe('$4');
    coord.finished(e4);
    expect(coord.snapshot().playing).toBeNull();

    // Already-played e1 does not auto-play again when cardAppeared fires
    coord.cardAppeared(e1, now - 5_000);
    expect(coord.snapshot().playing).toBeNull();

    // Tapping e1 replays it; tapping again stops it
    coord.toggle(e1);
    expect(coord.isPlaying('$1')).toBe(true);
    coord.toggle(e1);
    expect(coord.isPlaying('$1')).toBe(false);
  });

  it('plays inline effects concurrently on cardAppeared within 24h and cancels all on room change', () => {
    const now = 10_000_000;
    const log = new PlayedEffectsLog(new MemoryPlayedEffects());
    const coord = new EffectPlaybackCoordinator(log, () => now);

    const s1 = makeEffect('$s1', 'sparkles');
    const s2 = makeEffect('$s2', 'sparkles');
    const old = makeEffect('$old', 'sparkles');

    // Inline effects do not auto-play on arrived()
    coord.arrived(s1, now - 1_000);
    expect(coord.isPlaying('$s1')).toBe(false);

    // Inline effects play concurrently on cardAppeared() within 24h
    coord.cardAppeared(s1, now - 60_000);
    coord.cardAppeared(s2, now - 60_000);
    coord.cardAppeared(old, now - 25 * 60 * 60 * 1000);
    expect(coord.isPlaying('$s1')).toBe(true);
    expect(coord.isPlaying('$s2')).toBe(true);
    expect(coord.isPlaying('$old')).toBe(false);

    coord.cancelAll();
    expect(coord.isPlaying('$s1')).toBe(false);
    expect(coord.isPlaying('$s2')).toBe(false);
  });

  it('caps PlayedEffectsLog at 400 entries', () => {
    const log = new PlayedEffectsLog(new MemoryPlayedEffects());
    for (let i = 0; i < 420; i++) {
      log.record(`$ev-${i}`);
    }
    expect(log.contains('$ev-0')).toBe(false);
    expect(log.contains('$ev-19')).toBe(false);
    expect(log.contains('$ev-20')).toBe(true);
    expect(log.contains('$ev-419')).toBe(true);
  });
});
