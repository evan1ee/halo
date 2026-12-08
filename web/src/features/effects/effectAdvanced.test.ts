import { describe, expect, it } from 'vitest';
import { buildEffectScript } from './buildScript';
import { beamIllumination, emberColor, emberHeat, flipShade, harmonicNoise, smokeTone } from './effectAdvanced';
import {
  fallingPlate,
  glideTilt,
  isMetallic,
  makeParticle,
  particlePosition,
  rgb,
  type LightCone,
  type ParticleMaterial,
} from './effectScript';
import { EFFECT_REGISTRY_IDS } from './library/registry';

describe('Phase 2 advanced effect primitives', () => {
  it('evaluates glide and gust motion in closed form, matching the Swift golden values', () => {
    const leaf = makeParticle({
      kind: 'confetti', color: rgb(1, 0.5, 0.1), origin: { x: 100, y: 50 }, velocity: { dx: 6, dy: 74 },
      delay: 0, life: 4, size: 10, phase: 0.4, motion: { kind: 'glide', amplitude: 30, rate: 2, lift: 60 },
    });
    expect(particlePosition(leaf, 0)).toEqual({ x: 100, y: 50 });
    const p = particlePosition(leaf, 1.3);
    expect(p.x).toBeCloseTo(100.3510499725365, 9);
    expect(p.y).toBeCloseTo(131.24842616352325, 9);
    // Descent is fastest through the bottom of the swing (θ = 0) and slowest at its ends (θ = π/2).
    const at = (theta: number) => (theta - 0.4) / 2;
    const vy = (age: number) => (particlePosition(leaf, age + 1e-4).y - particlePosition(leaf, age - 1e-4).y) / 2e-4;
    expect(vy(at(Math.PI))).toBeGreaterThan(vy(at(Math.PI * 1.5)) + 100);
    expect(Math.abs(glideTilt(leaf, at(Math.PI)))).toBeCloseTo(0.85, 6);

    const flake = makeParticle({
      kind: 'flake', color: rgb(1, 1, 1), origin: { x: 200, y: 10 }, velocity: { dx: 0, dy: 100 },
      delay: 0, life: 3, size: 4, motion: { kind: 'gust', strength: 40, rate: 1.25, lag: 0.006 },
    });
    const g = particlePosition(flake, 1.7);
    expect(g.x).toBeCloseTo(220.9060929317884, 9);
    expect(g.y).toBeCloseTo(180, 9);
    // A gust only ever pushes one way: x never moves back against the wind.
    let last = -Infinity;
    for (let t = 0; t <= 3; t += 0.01) {
      const x = particlePosition(flake, t).x;
      expect(x).toBeGreaterThanOrEqual(last - 1e-9);
      last = x;
    }
  });

  it('re-casts only fluttering wave particles as gliding plates', () => {
    const wave = () => makeParticle({
      kind: 'confetti', color: rgb(1, 0.5, 0.1), origin: { x: 0, y: 0 }, velocity: { dx: 0, dy: 50 }, delay: 0, life: 3,
      size: 10, spin: 2, sway: 20, motion: { kind: 'wave', amplitude: 20, frequency: 2 },
    });
    const flutter = fallingPlate(wave(), true);
    expect(flutter.motion).toEqual({ kind: 'glide', amplitude: 27, rate: 1.3, lift: 36 });
    expect(fallingPlate(wave(), true, 'petal').motion).toEqual({ kind: 'glide', amplitude: 16, rate: 2, lift: 20 });
    expect(flutter.spin).toBeCloseTo(0.24, 9);
    expect(fallingPlate(wave(), false).motion?.kind).toBe('wave');
  });

  it('cools embers along a black-body ramp and keeps flicker bounded', () => {
    expect(emberHeat(0)).toBe(1);
    expect(emberHeat(1)).toBe(0);
    let lastG = Infinity;
    for (let p = 0; p <= 1; p += 0.05) {
      const c = emberColor(emberHeat(p));
      expect(c.g).toBeLessThanOrEqual(lastG + 1e-9);
      expect(c.r).toBeGreaterThanOrEqual(c.g);
      expect(c.g).toBeGreaterThanOrEqual(c.b);
      lastG = c.g;
    }
    expect(emberColor(1)).toEqual({ r: 1, g: 0.97, b: 0.86, a: 1 });
    for (let t = 0; t < 5; t += 0.013) expect(Math.abs(harmonicNoise(t, 1.1))).toBeLessThanOrEqual(1);
  });

  it('lights dust only inside a (sweeping) beam cone', () => {
    const cone: LightCone = { origin: { x: 0, y: 0 }, angle: Math.PI / 2, spin: 0.2, spread: 0.25, reach: 800, start: 0, life: 4 };
    expect(beamIllumination([cone], 0, 300, 0.5)).toBeGreaterThan(0.3);
    expect(beamIllumination([cone], 0, 300, 2)).toBeLessThan(0.05);
    // At t = 2 the beam points 0.4 rad past straight down: a point on that ray is lit, one on the old axis much less.
    const onRay = { x: 300 * Math.cos(Math.PI / 2 + 0.4), y: 300 * Math.sin(Math.PI / 2 + 0.4) };
    expect(beamIllumination([cone], onRay.x, onRay.y, 2)).toBeGreaterThan(0.6);
    expect(beamIllumination([cone], 300, 40, 2)).toBeLessThan(0.01);
    expect(beamIllumination([cone], onRay.x, onRay.y, 5)).toBe(0);
  });

  it('separates foil from paper and keeps smoke readable in both themes', () => {
    const gold = rgb(1, 0.84, 0.35);
    expect(isMetallic(gold)).toBe(true);
    expect(isMetallic(rgb(0.3, 0.6, 0.95))).toBe(false);
    expect(flipShade(gold, 1, 'foil').b).toBeGreaterThan(0.95);
    expect(flipShade(gold, 0.2, 'foil').r).toBeLessThan(0.7);
    expect(flipShade(gold, 1, 'paper')).toEqual(gold);
    const luma = (c: { r: number; g: number; b: number }) => 0.3 * c.r + 0.59 * c.g + 0.11 * c.b;
    expect(luma(smokeTone(rgb(0.46, 0.46, 0.46), false))).toBeGreaterThanOrEqual(0.549);
    expect(luma(smokeTone(rgb(0.7, 0.7, 0.7), true))).toBeLessThanOrEqual(0.441);
  });

  it('keeps materials scoped to the effects that opted in (protects the rest of the catalogue)', () => {
    const allowed: Record<ParticleMaterial, readonly string[]> = {
      combustion: ['campfire', 'fired_up', 'volcano'],
      ember: ['campfire', 'fired_up', 'volcano'],
      billow: ['campfire'],
      dust: ['spotlight'],
      defocus: ['snow'],
      foil: ['celebration', 'champagne', 'golden_rain', 'victory', 'make_it_rain'],
      paper: ['celebration', 'champagne', 'golden_rain', 'victory', 'make_it_rain'],
    };
    for (const id of EFFECT_REGISTRY_IDS) {
      const script = buildEffectScript({ effect: id, seed: 11n, width: 390, height: 844 });
      for (const p of [...script.back, ...script.light, ...script.front]) {
        if (p.material) expect(allowed[p.material], `${id} uses ${p.material}`).toContain(id);
        if (p.motion?.kind === 'glide') expect(['autumn_leaves', 'cherry_blossom']).toContain(id);
        if (p.motion?.kind === 'gust') expect(id).toBe('snow');
      }
      if (script.lights.length > 0) expect(id).toBe('spotlight');
    }
    // Low Power thinning drops particles but never strips the material from the ones it keeps.
    const thin = buildEffectScript({ effect: 'campfire', seed: 11n, width: 390, height: 844, density: 0.55 });
    const full = buildEffectScript({ effect: 'campfire', seed: 11n, width: 390, height: 844 });
    const embers = (s: typeof full) => s.light.filter((p) => p.material === 'ember').length;
    expect(embers(thin)).toBeGreaterThan(0);
    expect(embers(thin)).toBeLessThan(embers(full));
    expect(thin.duration).toBe(full.duration);
    const spot = buildEffectScript({ effect: 'spotlight', seed: 11n, width: 390, height: 844 });
    expect(spot.lights).toHaveLength(2);
    const campfire = buildEffectScript({ effect: 'campfire', seed: 11n, width: 390, height: 844 });
    const stars = campfire.light.filter((p) => p.kind === 'spark' && p.color.b > 0.9);
    expect(stars.length).toBeGreaterThan(0);
    expect(stars.every((p) => p.material === undefined)).toBe(true);
  });

  it('gives every strong visual impact an audio accent, except documented silent anticipation/afterglow', () => {
    // Silent by design: long low tremors that build anticipation under a haptic swell, and distant sheet lightning.
    const silent = new Set(['boom@0.05', 'mind_blown@0.54', 'volcano@0.05', 'lightning@2.35', 'drumroll@0.2']);
    for (const id of EFFECT_REGISTRY_IDS) {
      const script = buildEffectScript({ effect: id, seed: 42n, width: 390, height: 844 });
      const peaks = [
        ...script.flashes.filter((f) => f.strength >= 0.2).map((f) => f.time),
        ...script.shakes.filter((sh) => sh.amplitude >= 5).map((sh) => sh.time),
      ];
      for (const t of peaks) {
        if (silent.has(`${id}@${Math.round(t * 100) / 100}`)) continue;
        const nearest = Math.min(...script.cues.map((c) => Math.abs(c.time - t)));
        expect(nearest, `${id} peak at ${t.toFixed(2)}s has no cue within 60 ms`).toBeLessThanOrEqual(0.06);
      }
    }
  });
});

describe('disco_ball iOS/Web parity', () => {
  // Golden values shared verbatim with EffectAdvancedTests.swift (seed 42, 390×844). The spark loop must draw its
  // origin before its colour on both platforms, or every floor dot lands somewhere else.
  it('places the spark and shard dots at the same seeded positions as iOS', () => {
    const script = buildEffectScript({ effect: 'disco_ball', seed: 42n, width: 390, height: 844 });
    const sparks = script.light.filter((p) => p.kind === 'spark');
    const shards = script.light.filter((p) => p.kind === 'shard');
    expect(sparks).toHaveLength(92);
    expect(shards).toHaveLength(30);
    const golden: [typeof sparks[number], number, number, number, number, number][] = [
      [sparks[0]!, 62.36505322199884, 272.0912379237432, -60.05607808976799, 13.256210755675163, 0.6195711664811964],
      [sparks[1]!, 241.20800587889258, 217.9753170532049, 1.7414951218794243, 0.7204787857166473, 1.5800927332193573],
      [sparks[45]!, 165.4945904059077, 209.19729783911959, -60.91226310846471, -7.9959236769116515, 0.5185997703956361],
      [sparks[91]!, 45.200013193215824, 563.3895506215705, -54.54851360832316, -1.0223389176968496, 1.3797105264013019],
      [shards[0]!, 43.40759829585742, 366.2790801336121, 0, 0, 0.5800707424172893],
      [shards[29]!, 321.85359678048513, 137.56556473077228, 0, 0, 0.3568839079286861],
    ];
    for (const [p, x, y, dx, dy, delay] of golden) {
      expect(p.origin.x).toBeCloseTo(x, 9);
      expect(p.origin.y).toBeCloseTo(y, 9);
      expect(p.velocity.dx).toBeCloseTo(dx, 9);
      expect(p.velocity.dy).toBeCloseTo(dy, 9);
      expect(p.delay).toBeCloseTo(delay, 9);
    }
    expect(sparks[0]!.color).toEqual(rgb(1, 1, 1));
    expect(sparks[1]!.color).toEqual(rgb(0.22, 0.88, 1));
    const moving = particlePosition(sparks[0]!, 0.5);
    expect(moving.x).toBeCloseTo(32.337014177114845, 9);
    expect(moving.y).toBeCloseTo(278.7193433015808, 9);
    const late = particlePosition(sparks[91]!, 0.9);
    expect(late.x).toBeCloseTo(-3.8936490542750235, 9);
    expect(late.y).toBeCloseTo(562.4694455956434, 9);
  });
});
