import { describe, expect, it } from 'vitest';
import vectors from '../../../../docs/effects/experience/conformance/experience_core_v1.json';
import { SplitMix } from './splitMix';
import {
  VARIATION_VERSION, VariationProfiles, decodeVariation, derive, encodeVariation, eventEnergy, fbm, makeVariation,
  profileFamily, temporal, valueNoise,
} from './experienceCore';

const hex = (s: string) => BigInt(`0x${s}`);
const close = (a: number, b: number) => Math.abs(a - b) <= 1e-12 * Math.max(1, Math.abs(b));

// The same committed vectors iOS checks in EffectVariationTests.conformance: one specification, two native cores.
describe('Experience Core conformance (shared with iOS)', () => {
  it('uses the vector file version this core implements', () => {
    expect(vectors.version).toBe(VARIATION_VERSION);
  });

  it('reproduces SplitMix64', () => {
    for (const v of vectors.splitmix) {
      const rng = new SplitMix(hex(v.seed));
      expect(v.next.map(() => rng.next().toString(16))).toEqual(v.next);
    }
  });

  it('reproduces stream derivation', () => {
    for (const v of vectors.derive) expect(derive(hex(v.seed), hex(v.salt)).toString(16)).toBe(v.value);
  });

  it('reproduces value noise and fbm', () => {
    for (const v of vectors.noise) {
      expect(close(valueNoise(v.x, v.y, v.z, hex(v.seed)), v.value)).toBe(true);
      expect(close(fbm(v.x, v.y, v.z, hex(v.seed), 4), v.fbm)).toBe(true);
    }
  });

  it('reproduces instance variations, event energies and temporal noise', () => {
    for (const v of vectors.variation) {
      const family = VariationProfiles[v.profile as keyof typeof VariationProfiles];
      const made = makeVariation(hex(v.seed), family);
      for (const key of ['energy', 'hue', 'warmth', 'windX', 'windY', 'flicker'] as const) {
        expect(close(made[key], v[key]), `${v.profile} ${v.seed} ${key}`).toBe(true);
      }
      expect(made.temporalSeed.toString(16)).toBe(v.temporalSeed);
      [0, 0.4, 1.2, 3.33].forEach((t, i) => expect(close(eventEnergy(made, t), v.eventEnergy[i]!)).toBe(true));
      [0, 0.5, 2.25].forEach((t, i) => expect(close(temporal(made, t, 4), v.temporal[i]!)).toBe(true));
    }
  });
});

describe('Experience Core behaviour', () => {
  it('keeps every variation inside its profile bounds', () => {
    for (const family of Object.values(VariationProfiles)) {
      for (let s = 1n; s <= 300n; s++) {
        const v = makeVariation(s * 2654435761n, family);
        expect(v.energy).toBeGreaterThanOrEqual(family.energy[0] - 1e-12);
        expect(v.energy).toBeLessThanOrEqual(family.energy[1] + 1e-12);
        expect(Math.abs(v.hue)).toBeLessThanOrEqual(family.hue + 1e-12);
        expect(Math.hypot(v.windX, v.windY)).toBeLessThanOrEqual(family.wind + 1e-9);
      }
    }
  });

  it('round-trips through JSON and refuses another version', () => {
    const v = makeVariation(0xdeadbeefn, VariationProfiles.weather);
    expect(decodeVariation(encodeVariation(v))).toEqual(v);
    expect(decodeVariation(encodeVariation({ ...v, version: 99 }))).toBeNull();
  });

  it('maps effects to the same families as iOS', () => {
    expect(profileFamily('campfire')).toBe('fire');
    expect(profileFamily('black_hole')).toBe('cosmic');
    expect(profileFamily('heart_burst')).toBe('symbolic');
    expect(profileFamily('snowfall')).toBe('weather');
  });
});
