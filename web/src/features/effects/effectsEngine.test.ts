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
import {
  buildHapticPulses,
  buildHapticPulsesForScript,
  buildVibrationPattern,
  HAPTIC_FAST_SPACING_SEC,
  HAPTIC_MAX_TAPS,
} from './effectHaptics';
import {
  EFFECT_MAX_DURATION,
  particlePosition,
  textParticleState,
  type AcousticSpace,
  type CueKind,
  type EffectPlayerIntensity,
  type ParticleKind,
  type TextDisperse,
  type TextHold,
  type TextParticle,
  type TextShape,
  type TextSpawn,
} from './effectScript';
import { explicitTextFormationProfile, textFormationProfile } from './effectTextFormation';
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

  it('gives all 119 effects explicit text-formation profiles and evaluates every behavior model finitely', () => {
    const allShapes: TextShape[] = [
      'spark', 'firefly', 'balloon', 'confetti', 'heart', 'petal', 'leaf', 'flake', 'star',
      'bubble', 'butterfly', 'drop', 'crystal', 'pixel', 'ember', 'wisp', 'coin', 'wing',
    ];
    const allSpawns: TextSpawn[] = [
      'burst', 'bottom', 'corners', 'swirl', 'windLeft', 'top', 'random',
      'fountain', 'sidesMeet', 'vortexIn', 'beamDown', 'matrixDrop', 'edgeFreeze', 'popIn',
    ];
    const allHolds: TextHold[] = [
      'gentleBob', 'heartbeat', 'shimmer', 'wave', 'heatRise', 'freezeLock', 'glitchJitter', 'vortexHum',
    ];
    const allDisperses: TextDisperse[] = [
      'gravity', 'floatUp', 'windRight', 'flutterDown', 'crackle', 'wander',
      'implode', 'shatter', 'steamDissipate', 'waveWash', 'glitchOut', 'popBurst', 'emberAscend',
    ];

    const usedShapes = new Set<TextShape>();
    const usedSpawns = new Set<TextSpawn>();
    const usedHolds = new Set<TextHold>();
    const usedDisperses = new Set<TextDisperse>();

    for (const id of EFFECT_REGISTRY_IDS) {
      const profile = explicitTextFormationProfile(id);
      expect(profile, `${id} explicit profile`).not.toBeNull();
      if (profile) {
        usedShapes.add(profile.shape);
        usedSpawns.add(profile.spawn);
        usedHolds.add(profile.hold);
        usedDisperses.add(profile.disperse);
      }
    }

    expect(usedShapes).toEqual(new Set(allShapes));
    expect(usedSpawns).toEqual(new Set(allSpawns));
    expect(usedHolds).toEqual(new Set(allHolds));
    expect(usedDisperses).toEqual(new Set(allDisperses));

    const blackHole = textFormationProfile('black_hole');
    expect(blackHole.spawn).toBe('vortexIn');
    expect(blackHole.hold).toBe('vortexHum');
    expect(blackHole.disperse).toBe('implode');

    const glitch = textFormationProfile('glitch_rain');
    expect(glitch.shape).toBe('pixel');
    expect(glitch.spawn).toBe('matrixDrop');
    expect(glitch.hold).toBe('glitchJitter');
    expect(glitch.disperse).toBe('glitchOut');

    for (const spawn of allSpawns) {
      for (const hold of allHolds) {
        for (const disperse of allDisperses) {
          const particle: TextParticle = {
            shape: 'crystal',
            spawn,
            hold,
            disperse,
            color: { r: 1, g: 1, b: 1, a: 1 },
            origin: { x: 20, y: 40 },
            target: { x: 195, y: 360 },
            center: { x: 195, y: 360 },
            delay: 0.1,
            assembleDuration: 0.7,
            holdEnd: 3.35,
            life: 4.5,
            size: 4,
            arcHeight: 60,
            phase: 1.2,
            spin: 2.1,
            twinkleRate: 12,
            disperseVelocity: { dx: 120, dy: -90 },
          };
          for (const t of [0.3, 0.75, 1.8, 3.6, 4.3]) {
            const st = textParticleState(particle, t);
            expect(st).not.toBeNull();
            if (st) {
              expect(Number.isFinite(st.position.x)).toBe(true);
              expect(Number.isFinite(st.position.y)).toBe(true);
              expect(st.alpha).toBeGreaterThanOrEqual(0);
              expect(st.alpha).toBeLessThanOrEqual(1.0001);
              expect(st.scale).toBeGreaterThan(0);
              expect(Number.isFinite(st.scale)).toBe(true);
            }
          }
        }
      }
    }
  });

  it('evaluates closed-form orbital, homing, and bounce particle motion modes accurately', () => {
    const blackHole = buildEffectScript({ effect: 'black_hole', seed: 7n, width: 390, height: 844 });
    const orbitalSparks = blackHole.light.filter((p) => p.motion?.kind === 'orbital');
    expect(orbitalSparks.length).toBeGreaterThan(0);
    for (const spark of orbitalSparks) {
      if (spark.motion?.kind === 'orbital') {
        const { center, startRadius } = spark.motion;
        const p0 = particlePosition(spark, 0);
        const pEnd = particlePosition(spark, spark.life);
        expect(Math.hypot(p0.x - center.x, p0.y - center.y)).toBeCloseTo(startRadius, 2);
        expect(Math.hypot(pEnd.x - center.x, pEnd.y - center.y)).toBeLessThan(startRadius);
      }
    }

    const redThread = buildEffectScript({ effect: 'red_thread', seed: 7n, width: 390, height: 844 });
    const homingSparks = redThread.light.filter((p) => p.motion?.kind === 'homing');
    expect(homingSparks.length).toBeGreaterThan(0);
    for (const spark of homingSparks) {
      if (spark.motion?.kind === 'homing') {
        const p0 = particlePosition(spark, 0);
        const pEnd = particlePosition(spark, spark.life);
        expect(Math.hypot(p0.x - spark.origin.x, p0.y - spark.origin.y)).toBeLessThan(0.01);
        expect(Math.hypot(pEnd.x - spark.motion.target.x, pEnd.y - spark.motion.target.y)).toBeLessThan(0.01);
      }
    }

    const popcorn = buildEffectScript({ effect: 'popcorn_pop', seed: 7n, width: 390, height: 844 });
    const bouncing = popcorn.front.filter((p) => p.motion?.kind === 'bounce');
    expect(bouncing.length).toBeGreaterThan(0);
    for (const kernel of bouncing) {
      if (kernel.motion?.kind === 'bounce') {
        for (let step = 0; step <= 20; step++) {
          const pos = particlePosition(kernel, (kernel.life * step) / 20);
          expect(Number.isFinite(pos.x)).toBe(true);
          expect(Number.isFinite(pos.y)).toBe(true);
          expect(pos.y).toBeLessThanOrEqual(kernel.motion.floorY + 0.01);
        }
      }
    }
  });

  it('evaluates spring, figureEight, bezier, and wave motion modes finitely and accurately', () => {
    const cheers = buildEffectScript({ effect: 'cheers', seed: 7n, width: 390, height: 844 });
    const springs = cheers.front.filter((p) => p.motion?.kind === 'spring');
    expect(springs.length).toBeGreaterThan(0);
    for (const p of springs) {
      if (p.motion?.kind === 'spring') {
        const start = particlePosition(p, 0);
        expect(Math.hypot(start.x - p.origin.x, start.y - p.origin.y)).toBeLessThan(0.01);
        const settled = particlePosition(p, 3.0);
        expect(Math.hypot(settled.x - p.motion.target.x, settled.y - p.motion.target.y)).toBeLessThan(1.0);
      }
    }

    const infinity = buildEffectScript({ effect: 'forever_infinity', seed: 7n, width: 390, height: 844 });
    const figs = infinity.light.filter((p) => p.motion?.kind === 'figureEight');
    expect(figs.length).toBeGreaterThan(0);
    for (const p of figs) {
      if (p.motion?.kind === 'figureEight') {
        const pos = particlePosition(p, 0.5);
        expect(Math.abs(pos.x - p.motion.center.x)).toBeLessThanOrEqual(p.motion.radiusX + 0.01);
        expect(Math.abs(pos.y - p.motion.center.y)).toBeLessThanOrEqual(p.motion.radiusY + 0.01);
      }
    }

    const cupid = buildEffectScript({ effect: 'cupid_arrow', seed: 7n, width: 390, height: 844 });
    const beziers = cupid.light.filter((p) => p.motion?.kind === 'bezier');
    expect(beziers.length).toBeGreaterThan(0);
    for (const p of beziers) {
      if (p.motion?.kind === 'bezier') {
        const p0 = particlePosition(p, 0);
        const pEnd = particlePosition(p, p.life);
        expect(Math.hypot(p0.x - p.origin.x, p0.y - p.origin.y)).toBeLessThan(0.01);
        expect(Math.hypot(pEnd.x - p.motion.target.x, pEnd.y - p.motion.target.y)).toBeLessThan(0.01);
      }
    }

    const jellyfish = buildEffectScript({ effect: 'jellyfish', seed: 7n, width: 390, height: 844 });
    const waves = jellyfish.front.filter((p) => p.motion?.kind === 'wave');
    expect(waves.length).toBeGreaterThan(0);
    for (const p of waves) {
      const pos = particlePosition(p, 0.8);
      expect(Number.isFinite(pos.x)).toBe(true);
      expect(Number.isFinite(pos.y)).toBe(true);
    }
  });

  it(
    'synthesizes all 52 audio cue voices cleanly without clipping and responds to pitch',
    () => {
      const allKinds: CueKind[] = [
        'launch', 'whistle', 'boom', 'bang', 'pop', 'cannon', 'clink', 'shimmer', 'chime',
        'heartbeat', 'squeeze', 'swoosh', 'breeze', 'crackle', 'clap', 'fanfare',
        'thunder', 'zap', 'fizz', 'rain', 'boing', 'lullaby', 'siren', 'drumroll', 'arcade',
        'bell', 'harp', 'splash', 'fire', 'ice', 'vortex', 'applause', 'bubblePop',
        'sparklePing', 'honk', 'glitch', 'gong', 'bassDrop', 'windChime',
        'notePluck', 'padSwell', 'kissPop', 'snip', 'lockClick', 'steamHiss', 'corkPop',
        'laughChime', 'roar', 'flutter', 'discoBeat', 'cameraSnap', 'crystalChoir',
      ];
      for (const kind of allKinds) {
        const low = renderEffectAudioChannels(
          [{ time: 0, kind, intensity: 1, pan: 0, variation: 5n, pitch: 0.7 }],
          0.9,
        );
        const high = renderEffectAudioChannels(
          [{ time: 0, kind, intensity: 1, pan: 0, variation: 5n, pitch: 1.5 }],
          0.9,
        );
        let lowPeak = 0;
        let highPeak = 0;
        let maxDiff = 0;
        for (let i = 0; i < low.left.length; i += 17) {
          lowPeak = Math.max(lowPeak, Math.abs(low.left[i]!), Math.abs(low.right[i]!));
          highPeak = Math.max(highPeak, Math.abs(high.left[i]!), Math.abs(high.right[i]!));
          maxDiff = Math.max(maxDiff, Math.abs(low.left[i]! - high.left[i]!));
        }
        expect(lowPeak, `${kind} low audible`).toBeGreaterThan(0.01);
        expect(lowPeak, `${kind} low bounded`).toBeLessThanOrEqual(0.8001);
        expect(highPeak, `${kind} high audible`).toBeGreaterThan(0.01);
        expect(highPeak, `${kind} high bounded`).toBeLessThanOrEqual(0.8001);
        expect(maxDiff, `${kind} pitch responsive`).toBeGreaterThan(0.005);
      }
    },
    15_000,
  );

  it('produces bespoke synchronized Web haptic patterns for all 119 effects within spacing and cap limits', () => {
    for (const id of EFFECT_REGISTRY_IDS) {
      const script = buildEffectScript({ effect: id, seed: 5n, width: 390, height: 844 });
      const pulses = buildHapticPulsesForScript(script);
      expect(pulses.length, `${id} haptics non-empty`).toBeGreaterThan(0);
      expect(pulses.length, `${id} haptics capped`).toBeLessThanOrEqual(HAPTIC_MAX_TAPS);
      for (let i = 1; i < pulses.length; i++) {
        expect(pulses[i]!.time - pulses[i - 1]!.time, `${id} haptic spacing`).toBeGreaterThanOrEqual(
          HAPTIC_FAST_SPACING_SEC - 0.001,
        );
      }
      const pattern = buildVibrationPattern(script.cues, script.haptics);
      expect(pattern.length, `${id} vibration pattern`).toBeGreaterThan(0);
    }

    const fireworks = buildEffectScript({ effect: 'fireworks', seed: 7n, width: 390, height: 844 });
    expect(buildHapticPulses(fireworks.cues).length).toBeGreaterThan(0);
  });

  it('enforces handcrafted quality invariants across all 119 effects', () => {
    const usedKinds = new Set<ParticleKind>();
    const usedSpaces = new Set<AcousticSpace>();
    let vignetteEffects = 0;

    for (const id of EFFECT_REGISTRY_IDS) {
      const script = buildEffectScript({ effect: id, seed: 7n, width: 390, height: 844 });
      usedSpaces.add(script.acousticSpace);
      if (script.vignettes.length > 0) vignetteEffects++;
      for (const p of [...script.back, ...script.light, ...script.front]) {
        usedKinds.add(p.kind);
        if (p.motion?.kind === 'spring') {
          expect(p.motion.stiffness, `${id} smooth spring stiffness`).toBeLessThanOrEqual(15);
          expect(p.motion.damping, `${id} spring damping`).toBeGreaterThanOrEqual(2.0);
        }
      }
    }

    for (const kind of ['stroke', 'orb', 'bokeh', 'pixel', 'hex'] as const) {
      expect(usedKinds.has(kind), `uses primitive ${kind}`).toBe(true);
    }
    expect(usedSpaces).toEqual(new Set(['intimate', 'studio', 'outdoor', 'cathedral']));
    expect(vignetteEffects).toBeGreaterThan(40);

    const ducks = buildEffectScript({ effect: 'duck_parade', seed: 7n, width: 390, height: 844 });
    expect(ducks.front.filter((p) => p.kind === 'glyph').every((p) => p.flip < 0)).toBe(true);
    const dragon = buildEffectScript({ effect: 'dragon_flight', seed: 7n, width: 390, height: 844 });
    expect(dragon.front.filter((p) => p.kind === 'glyph').every((p) => p.flip < 0)).toBe(true);
    const reef = buildEffectScript({ effect: 'coral_reef', seed: 7n, width: 390, height: 844 });
    const rightFish = reef.front.filter((p) => p.kind === 'glyph' && p.velocity.dx > 0);
    expect(rightFish.length).toBeGreaterThan(0);
    expect(rightFish.every((p) => p.flip < 0)).toBe(true);

    const eclipse = buildEffectScript({ effect: 'solar_eclipse', seed: 7n, width: 390, height: 844 });
    expect(eclipse.front.filter((p) => p.kind === 'orb').length).toBe(2);
    const blackHole = buildEffectScript({ effect: 'black_hole', seed: 7n, width: 390, height: 844 });
    expect(blackHole.front.some((p) => p.kind === 'orb' && p.trail === 2)).toBe(true);
    const loveLock = buildEffectScript({ effect: 'love_lock', seed: 7n, width: 390, height: 844 });
    expect(loveLock.glyphs.length).toBe(2);
    const rocket = buildEffectScript({ effect: 'rocket_launch', seed: 7n, width: 390, height: 844 });
    expect(rocket.front.some((p) => p.kind === 'glyph' && p.orientToPath)).toBe(true);
    const rainbow = buildEffectScript({ effect: 'rainbow', seed: 7n, width: 390, height: 844 });
    expect(rainbow.light.filter((p) => p.kind === 'stroke').length).toBe(6);
  });

  it('guarantees renderer layer safety for every particle in all 119 effects', () => {
    const backSupported = new Set<ParticleKind>([
      'ray', 'ribbon', 'beam', 'arc', 'bokeh', 'orb', 'stroke', 'glow', 'smoke',
    ]);
    const lightSupported = new Set<ParticleKind>([
      'stroke', 'ray', 'beam', 'arc', 'ribbon', 'bokeh', 'flame', 'shard', 'note', 'star', 'heart',
      'ring', 'orb', 'pixel', 'hex', 'bolt', 'flash', 'spark', 'comet',
    ]);
    const frontSupported = new Set<ParticleKind>([
      'stroke', 'bokeh', 'smoke', 'glow', 'glyph', 'balloon', 'flake', 'star', 'heart', 'bubble',
      'butterfly', 'shard', 'flame', 'note', 'orb', 'pixel', 'hex', 'ring', 'drop', 'burst', 'confetti',
    ]);
    for (const id of EFFECT_REGISTRY_IDS) {
      const script = buildEffectScript({ effect: id, seed: 7n, width: 390, height: 844 });
      for (const p of script.back) expect(backSupported.has(p.kind), `${id} back:${p.kind}`).toBe(true);
      for (const p of script.light) expect(lightSupported.has(p.kind), `${id} light:${p.kind}`).toBe(true);
      for (const p of script.front) expect(frontSupported.has(p.kind), `${id} front:${p.kind}`).toBe(true);
    }
  });

  it('enforces Keplerian inward vortex spin-up, non-periodic dual-harmonic sway, and aurora-only curtain gating', () => {
    const blackHole = buildEffectScript({ effect: 'black_hole', seed: 7n, width: 390, height: 844 });
    const inwardOrbital = blackHole.light.find((p) => p.motion?.kind === 'orbital' && p.motion.radialVelocity < -25);
    expect(inwardOrbital).toBeDefined();
    if (inwardOrbital && inwardOrbital.motion?.kind === 'orbital') {
      const { center } = inwardOrbital.motion;
      const p0 = particlePosition(inwardOrbital, 0);
      const p1 = particlePosition(inwardOrbital, 0.5);
      const p2 = particlePosition(inwardOrbital, 1.0);
      const r0 = Math.hypot(p0.x - center.x, p0.y - center.y);
      const r1 = Math.hypot(p1.x - center.x, p1.y - center.y);
      const r2 = Math.hypot(p2.x - center.x, p2.y - center.y);
      expect(r0).toBeGreaterThan(r1);
      expect(r1).toBeGreaterThan(r2);
      expect(r2).toBeGreaterThan(0);
    }

    const snow = buildEffectScript({ effect: 'snow', seed: 7n, width: 390, height: 844 });
    const swaying = snow.front.find((p) => p.sway !== 0 && p.swayRate > 0.5);
    expect(swaying).toBeDefined();
    if (swaying) {
      const staticSway = {
        ...swaying,
        velocity: { dx: 0, dy: 0 },
        gravity: 0,
        drag: 0,
        sway: 20,
        swayRate: 2.0,
        phase: 0.0,
      };
      const period = (2 * Math.PI) / staticSway.swayRate;
      expect(Math.abs(particlePosition(staticSway, period).x - particlePosition(staticSway, 0).x)).toBeGreaterThan(1.0);
    }

    const aurora = buildEffectScript({ effect: 'aurora', seed: 7n, width: 390, height: 844 });
    const auroraRibbons = [...aurora.back, ...aurora.light].filter((p) => p.kind === 'ribbon');
    expect(auroraRibbons.length).toBeGreaterThan(0);
    expect(auroraRibbons.every((p) => p.twinkle)).toBe(true);

    for (const preserved of ['ocean_wave', 'sunset_glow']) {
      const s = buildEffectScript({ effect: preserved, seed: 7n, width: 390, height: 844 });
      const ribbons = [...s.back, ...s.light].filter((p) => p.kind === 'ribbon');
      expect(ribbons.length).toBeGreaterThan(0);
      expect(ribbons.every((p) => !p.twinkle)).toBe(true);
    }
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
