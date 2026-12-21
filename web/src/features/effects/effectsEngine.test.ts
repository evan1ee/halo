import { describe, expect, it } from 'vitest';
import {
  buildEffectRootContent,
  decodeEffect,
  EFFECT_CATALOG,
  type EffectState,
} from '@/domain/interactive/effect';
import { decodeInteractiveEvent } from '@/domain/interactive/envelope';
import { buildEffectScript } from './buildScript';
import { renderEffectAudioChannels } from './effectAudio';
import { EFFECT_MAX_DURATION, type CueKind } from './effectScript';
import { textFormationProfile } from './effectTextFormation';
import {
  EffectPlaybackCoordinator,
  MemoryPlayedEffects,
  PlayedEffectsLog,
} from './playbackCoordinator';
import { HALO_EMOJI_V1_RECIPES } from './recipes';

describe('Halo Effects Engine — Schema 5 Web Runner (ADR-0034)', () => {
  it('registers all 34 official Halo Emoji v1.0 Schema 5 recipes matching EFFECT_CATALOG 1-for-1', () => {
    expect(EFFECT_CATALOG).toHaveLength(34);
    const catalogIds = EFFECT_CATALOG.map((e) => e.id).sort();
    const recipeIds = Object.keys(HALO_EMOJI_V1_RECIPES).sort();
    expect(recipeIds).toEqual(catalogIds);
  });

  it('builds every v1.0 Schema 5 recipe across all intensities within EFFECT_MAX_DURATION (5.0s)', () => {
    for (const entry of EFFECT_CATALOG) {
      for (const intensity of ['subtle', 'normal', 'epic'] as const) {
        const script = buildEffectScript({
          effect: entry.id,
          seed: 42n,
          width: 390,
          height: 844,
          intensity,
        });
        expect(script.duration, `${entry.id} (${intensity}) duration`).toBeGreaterThan(0.2);
        expect(script.duration, `${entry.id} (${intensity}) duration <= max`).toBeLessThanOrEqual(
          EFFECT_MAX_DURATION,
        );
        const totalVisuals =
          script.back.length + script.light.length + script.front.length + script.characters.length;
        expect(totalVisuals, `${entry.id} (${intensity}) has visuals`).toBeGreaterThan(0);
      }
    }
  });

  it('produces identical deterministic scripts for the same (effect, seed, size, intensity)', () => {
    const a = buildEffectScript({
      effect: 'firework_burst',
      seed: 0xdeadbeefn,
      width: 390,
      height: 844,
      intensity: 'epic',
      message: 'Happy New Year!',
    });
    const b = buildEffectScript({
      effect: 'firework_burst',
      seed: 0xdeadbeefn,
      width: 390,
      height: 844,
      intensity: 'epic',
      message: 'Happy New Year!',
    });
    expect(a.duration).toBe(b.duration);
    expect(a.characters).toEqual(b.characters);
    expect(a.back.length).toBe(b.back.length);
    expect(a.light.length).toBe(b.light.length);
    expect(a.front.length).toBe(b.front.length);
    expect(a.cues).toEqual(b.cues);
    expect(a.haptics).toEqual(b.haptics);
  });

  it('applies Low Power density thinning without changing show duration', () => {
    const full = buildEffectScript({
      effect: 'firework_burst',
      seed: 7n,
      width: 390,
      height: 844,
      density: 1,
    });
    const thin = buildEffectScript({
      effect: 'firework_burst',
      seed: 7n,
      width: 390,
      height: 844,
      density: 0.5,
    });
    const count = (s: typeof full) => s.back.length + s.light.length + s.front.length;
    expect(count(thin)).toBeLessThan(count(full));
    expect(thin.duration).toBeGreaterThan(0);
  });

  it('compiles ADR-0013 custom Schema 5 recipes passed directly via recipe JSON', () => {
    const customRecipe = JSON.stringify({
      format: 'halo-emoji.recipe',
      schema: 5,
      id: 'custom.hello',
      meta: { name: 'Hello', summary: 'Custom test', category: 'reaction', revision: 1 },
      characters: [{ id: 'hero', emoji: '👋', at: [0.5, 0.5], start: 0, duration: 2.0 }],
      visual: {
        layers: [
          {
            shape: 'spark',
            layer: 'light',
            count: 10,
            colors: ['#ffd54f'],
            emitter: { type: 'point', at: [0.5, 0.5] },
            timing: { delay: 0, life: 1.0 },
            size: 8,
            velocity: { speed: [60, 140], angle: [0, 6.28] },
          },
        ],
      },
    });
    const script = buildEffectScript({
      effect: 'custom.hello',
      seed: 99n,
      width: 390,
      height: 844,
      recipe: customRecipe,
    });
    expect(script.characters).toHaveLength(1);
    expect(script.characters[0]!.emoji).toBe('👋');
    expect(script.light.length).toBe(10);
    expect(script.duration).toBeGreaterThanOrEqual(2.0);
  });

  it('provides valid text formation profiles for all 34 v1.0 effects', () => {
    for (const entry of EFFECT_CATALOG) {
      const profile = textFormationProfile(entry.id);
      expect(profile.colors.length).toBeGreaterThan(0);
      expect(profile.minBackdrop).toBeGreaterThanOrEqual(0);
    }
  });

  it('synthesizes bounded stereo PCM audio from Schema 5 cues without clipping', () => {
    const script = buildEffectScript({
      effect: 'heart_explosion',
      seed: 42n,
      width: 390,
      height: 844,
    });
    expect(script.cues.length).toBeGreaterThan(0);
    const audio = renderEffectAudioChannels(script.cues, script.duration, script.acousticSpace);
    let maxSample = 0;
    for (let i = 0; i < audio.left.length; i++) {
      maxSample = Math.max(maxSample, Math.abs(audio.left[i]!), Math.abs(audio.right[i]!));
    }
    expect(maxSample).toBeGreaterThan(0.01);
    expect(maxSample).toBeLessThanOrEqual(1.0);
  });

  it('synthesizes all 52 audio cue voices cleanly without clipping', () => {
    const voices: CueKind[] = [
      'launch', 'whistle', 'boom', 'crackle', 'pop', 'bang', 'cannon', 'chime',
      'heartbeat', 'shimmer', 'swoosh', 'breeze', 'squeeze', 'thunder', 'zap',
      'fizz', 'clap', 'boing', 'fanfare', 'rain', 'lullaby', 'clink', 'siren',
      'drumroll', 'arcade', 'bell', 'harp', 'splash', 'fire', 'ice', 'vortex',
      'applause', 'bubblePop', 'sparklePing', 'honk', 'glitch', 'gong', 'bassDrop',
      'windChime', 'notePluck', 'padSwell', 'kissPop', 'snip', 'lockClick',
      'steamHiss', 'corkPop', 'laughChime', 'roar', 'flutter', 'discoBeat',
      'cameraSnap', 'crystalChoir',
    ];
    for (const kind of voices) {
      const pcm = renderEffectAudioChannels(
        [{ time: 0, kind, intensity: 0.8, pan: 0, variation: 7n, pitch: 1.0 }],
        0.6,
        'outdoor',
      );
      let peak = 0;
      for (let i = 0; i < pcm.left.length; i++) {
        peak = Math.max(peak, Math.abs(pcm.left[i]!), Math.abs(pcm.right[i]!));
      }
      expect(peak, `voice ${kind} peak`).toBeGreaterThan(0.001);
      expect(peak, `voice ${kind} no clipping`).toBeLessThanOrEqual(1.0);
    }
  });

  it('encodes and decodes express.effect wire roots for v1.0 catalogue effects', () => {
    const content = buildEffectRootContent({ effectId: 'firework_burst', seed: 12345, intensity: 3 });
    const decoded = decodeInteractiveEvent({
      eventId: '$ev1:example.org',
      sender: '@alice:example.org',
      originServerTs: 1000,
      type: 'm.room.message',
      content,
    })!;
    const state = decodeEffect(decoded)!;
    expect(state.effect.id).toBe('firework_burst');
    expect(state.seed).toBe(12345n);
    expect(state.intensity).toBe(3);
    expect(state.variation).toBe(2);
  });
});

describe('EffectPlaybackCoordinator', () => {
  function makeEffect(
    id: string,
    effectId = 'firework_burst',
    text?: string,
    presentation?: 'fullScreen' | 'inline',
  ): EffectState {
    const entry = EFFECT_CATALOG.find((e) => e.id === effectId)!;
    return {
      eventId: id,
      effect: entry,
      text,
      seed: 1n,
      variation: 2,
      intensity: 2,
      presentation: presentation ?? (text ? 'fullScreen' : entry.presentation),
    };
  }

  it('auto-plays live fullScreen effects within 120s once, queues up to 3, and ignores stale ones', () => {
    const now = 1_000_000;
    const log = new PlayedEffectsLog(new MemoryPlayedEffects());
    const coord = new EffectPlaybackCoordinator(log, () => now);

    const e1 = makeEffect('$e1');
    const e2 = makeEffect('$e2');
    const e3 = makeEffect('$e3');
    const e4 = makeEffect('$e4');
    const e5 = makeEffect('$e5');
    const stale = makeEffect('$stale');

    coord.arrived(stale, now - 125_000);
    expect(coord.snapshot().playing).toBeNull();

    for (const e of [e1, e2, e3, e4, e5]) coord.arrived(e, now - 1_000);
    expect(coord.snapshot().playing?.eventId).toBe('$e1');
    coord.finished(e1);
    expect(coord.snapshot().playing?.eventId).toBe('$e2');
    coord.finished(e2);
    expect(coord.snapshot().playing?.eventId).toBe('$e3');
    coord.finished(e3);
    expect(coord.snapshot().playing?.eventId).toBe('$e4');
    coord.finished(e4);
    expect(coord.snapshot().playing).toBeNull();

    // Already played: never auto-plays again on cardAppeared.
    coord.cardAppeared(e1, now - 1_000);
    expect(coord.snapshot().playing).toBeNull();
  });

  it('handles inline effects concurrently and cancelAll clears everything', () => {
    const now = 1_000_000;
    const log = new PlayedEffectsLog(new MemoryPlayedEffects());
    const coord = new EffectPlaybackCoordinator(log, () => now);

    const s1 = makeEffect('$s1', 'firework_burst', undefined, 'inline');
    const s2 = makeEffect('$s2', 'heart_explosion', undefined, 'inline');
    const full = makeEffect('$f1', 'frost_explosion');

    coord.arrived(s1, now - 1_000);
    expect(Object.keys(coord.snapshot().playingInline)).toHaveLength(0);

    coord.cardAppeared(s1, now - 1_000);
    coord.cardAppeared(s2, now - 1_000);
    coord.arrived(full, now - 1_000);
    expect(Object.keys(coord.snapshot().playingInline)).toHaveLength(2);
    expect(coord.snapshot().playing?.eventId).toBe('$f1');

    coord.cancelAll();
    expect(coord.snapshot().playing).toBeNull();
    expect(Object.keys(coord.snapshot().playingInline)).toHaveLength(0);
  });
});
