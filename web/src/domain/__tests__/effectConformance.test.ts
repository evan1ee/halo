import { describe, expect, it } from 'vitest';
import { fnv1a64 } from '@/lib/utils';
import { decodeInteractiveEvent, buildInteractiveRootContent } from '../interactive/envelope';
import {
  buildEffectRootContent,
  decodeEffect,
  decodeWireEffectData,
  EFFECT_CURRENT_VARIATION,
  EFFECT_KIND,
  EFFECT_MAX_RECIPE_BYTES,
  encodeCanonicalWireEffectData,
  HALO_EMOJI_V1_BY_ID,
  HALO_EMOJI_V1_CATALOG,
} from '../interactive/effect';
import {
  findUnsupportedCapabilities,
  validateSchema5Recipe,
  validateWebRecipeJSON,
  WEB_CAPABILITIES,
} from '../interactive/recipeValidator';
import schemaV5Vectors from '../interactive/conformance/schema_v5_validation_v1.json';
import sendSeedVectors from '../interactive/conformance/send_seed_v1_wire.json';

describe('Cross-platform Effects Conformance (ADR-0034)', () => {
  describe('ADR-0031 send_seed_v1 wire vectors (iOS HaloFXCore / EffectModule parity)', () => {
    it('derives identical FNV-1a 64-bit seeds for all eventId vectors', () => {
      for (const vec of sendSeedVectors.eventIds) {
        expect(fnv1a64(vec.eventId).toString(16)).toBe(vec.seed);
      }
    });

    it('produces byte-identical canonical JSON for all encoded vectors', () => {
      for (const vec of sendSeedVectors.encoded) {
        const encoded = encodeCanonicalWireEffectData({
          effect: vec.message.effect,
          seed: BigInt(`0x${vec.message.seed}`),
          variation: vec.message.variation,
          intensity: vec.message.intensity as 1 | 2 | 3,
          ...(vec.message.text !== undefined ? { text: vec.message.text } : {}),
        });
        expect(encoded).toBe(vec.json);
      }
    });

    it('decodes all 13 malformed/edge wire message vectors identically to iOS', () => {
      for (const vec of sendSeedVectors.messages) {
        const parsed = JSON.parse(vec.json) as Record<string, unknown>;
        const decoded = decodeWireEffectData(parsed, vec.eventId);
        if (vec.decoded === null) {
          expect(decoded).toBeNull();
        } else {
          expect(decoded).not.toBeNull();
          expect(decoded!.effect).toBe(vec.decoded.effect);
          expect(decoded!.seed.toString(16)).toBe(vec.decoded.seed);
          expect(decoded!.variation).toBe(vec.decoded.variation);
          expect(decoded!.intensity).toBe(vec.decoded.intensity);
          expect(decoded!.text).toBe(vec.decoded.text);
        }
      }
    });

    it('emits variation version 2 from buildEffectRootContent and decodes v1.0 catalogue effects', () => {
      const content = buildEffectRootContent({ effectId: 'firework_burst', text: 'Cheers!', seed: 42 });
      const ev = decodeInteractiveEvent({
        eventId: '$v2:example.org',
        sender: '@alice:example.org',
        originServerTs: 1000,
        type: 'm.room.message',
        content,
      })!;
      const state = decodeEffect(ev)!;
      expect(state.variation).toBe(EFFECT_CURRENT_VARIATION);
      expect(state.seed).toBe(42n);
      expect(state.effect.id).toBe('firework_burst');
    });
  });

  describe('Schema 5 structural validation (halo-emoji schema_v5_validation_v1.json)', () => {
    for (const testCase of schemaV5Vectors.cases) {
      it(`${testCase.id} -> valid=${String(testCase.valid)}`, () => {
        const result = validateSchema5Recipe(testCase.recipe);
        expect(result.ok).toBe(testCase.valid);
      });
    }

    it('explicitly rejects unsupported schema versions without silent degradation', () => {
      const base = schemaV5Vectors.cases[0]!.recipe;
      for (const badSchema of [4, 6, '5']) {
        const result = validateSchema5Recipe({ ...base, schema: badSchema });
        expect(result.ok).toBe(false);
        if (!result.ok) {
          expect(result.reason).toBe('unsupported_schema');
        }
      }
    });

    it('enforces ADR-0013 32 KB UTF-8 wire limit', () => {
      const oversized = JSON.stringify({
        ...schemaV5Vectors.cases[0]!.recipe,
        meta: {
          ...schemaV5Vectors.cases[0]!.recipe.meta,
          summary: 'x'.repeat(EFFECT_MAX_RECIPE_BYTES + 1),
        },
      });
      const result = validateWebRecipeJSON(oversized);
      expect(result.ok).toBe(false);
      if (!result.ok) {
        expect(result.reason).toBe('too_large');
      }
    });
  });

  describe('Fail-closed Web capability gate (single-source web_capabilities.json)', () => {
    it('marks Metal-only capabilities as unsupported on Web', () => {
      expect(WEB_CAPABILITIES['render.metal.compositor']?.status).toBe('unsupported');
      expect(WEB_CAPABILITIES['render.metal.softfill']?.status).toBe('unsupported');
      expect(findUnsupportedCapabilities(['render.metal.compositor', 'variation.profile.standard'])).toEqual([
        'render.metal.compositor',
      ]);
    });

    it('rejects recipes requiring unsupported or planned Web capabilities rather than half-playing', () => {
      const minimal = schemaV5Vectors.cases[0]!.recipe as Record<string, unknown>;
      // The drawn emblems are `planned` in web_capabilities.json — must fail closed.
      const requires = { ...(minimal.requires as object), capabilities: ['emoji.character', 'shape.emblem'] };
      const minimalRecipeJson = JSON.stringify({ ...minimal, requires });
      const check = validateWebRecipeJSON(minimalRecipeJson);
      expect(check.ok).toBe(false);
      if (!check.ok) {
        expect(check.reason).toBe('unsupported_capabilities');
        expect(check.unsupportedCapabilities).toEqual(['shape.emblem']);
      }

      // End-to-end via decodeEffect: unsupported recipe returns null (timeline falls back to m.text body).
      const rawContent = buildInteractiveRootContent({
        kind: EFFECT_KIND,
        data: { effect: 'custom_test', seed: 99, variation: 2, recipe: minimalRecipeJson },
        body: '😀 sent Valid Minimal',
      });
      const decoded = decodeInteractiveEvent({
        eventId: '$custom1:example.org',
        sender: '@alice:example.org',
        originServerTs: 1000,
        type: 'm.room.message',
        content: rawContent,
      })!;
      expect(decodeEffect(decoded)).toBeNull();
    });

    it('plays what halo-emoji measured to match iOS, and never refuses a recipe for its touch alone', () => {
      expect(validateWebRecipeJSON(JSON.stringify(schemaV5Vectors.cases[0]!.recipe)).ok).toBe(true);
      expect(findUnsupportedCapabilities(['emoji.character', 'haptic.thud', 'haptics.curves'])).toEqual([]);
      expect(findUnsupportedCapabilities(['haptic.invented', 'shape.invented'])).toEqual(['haptic.invented', 'shape.invented']);
    });

    it('accepts a valid Schema 5 recipe when all required capabilities are implemented on Web', () => {
      const supportedRecipeJson = JSON.stringify({
        format: 'halo-emoji.recipe',
        schema: 5,
        id: 'fixture.web_supported',
        meta: {
          name: 'Web Supported',
          summary: 'Uses only capabilities marked engine in web_capabilities.json.',
          category: 'reaction',
          revision: 1,
        },
        requires: {
          registry: 26,
          capabilities: ['variation.profile.standard'],
          fallback: 'none',
        },
        characters: [{ id: 'hero', emoji: '✨', at: [0.5, 0.5] }],
      });
      const check = validateWebRecipeJSON(supportedRecipeJson);
      expect(check.ok).toBe(true);

      const rawContent = buildInteractiveRootContent({
        kind: EFFECT_KIND,
        data: { effect: 'custom_supported', seed: 1234, variation: 2, recipe: supportedRecipeJson },
        body: '✨ sent Web Supported',
      });
      const decoded = decodeInteractiveEvent({
        eventId: '$custom2:example.org',
        sender: '@alice:example.org',
        originServerTs: 1000,
        type: 'm.room.message',
        content: rawContent,
      })!;
      const state = decodeEffect(decoded);
      expect(state).not.toBeNull();
      expect(state!.effect.emoji).toBe('✨');
      expect(state!.effect.label).toBe('Web Supported');
      expect(state!.variation).toBe(2);
      expect(state!.recipe).toBe(supportedRecipeJson);
    });
  });

  describe('Canonical 34-effect Halo Emoji v1.0 catalogue (spec/catalogue/v1.json)', () => {
    it('exposes exactly the 34 unique v1.0 effects with unique emojis matching iOS EffectCatalog', () => {
      expect(HALO_EMOJI_V1_CATALOG).toHaveLength(34);
      expect(HALO_EMOJI_V1_BY_ID.size).toBe(34);
      const emojis = new Set(HALO_EMOJI_V1_CATALOG.map((e) => e.emoji));
      expect(emojis.size).toBe(34);
      for (const id of ['firework_burst', 'heart_explosion', 'fire_and_ice_fight', 'emoji_fight', 'disco_dancer']) {
        expect(HALO_EMOJI_V1_BY_ID.has(id)).toBe(true);
      }
    });
  });
});
