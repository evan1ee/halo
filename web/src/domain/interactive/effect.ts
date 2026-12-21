import { fnv1a64 } from '@/lib/utils';
import { buildInteractiveRootContent, type DecodedInteractiveEvent } from './envelope';
import { EFFECT_MAX_RECIPE_BYTES, validateWebRecipeJSON } from './recipeValidator';
import haloEmojiV1Catalogue from './conformance/catalogue_v1.json';

export { EFFECT_MAX_RECIPE_BYTES };

export interface HaloEmojiV1Entry {
  id: string;
  emoji: string;
  name: string;
  category: string;
  meaning: string;
  engines: readonly string[];
}

/** Canonical 34-effect Halo Emoji v1.0 Schema 5 catalogue from `evan1ee/halo-emoji` `spec/catalogue/v1.json` (ADR-0034). */
export const HALO_EMOJI_V1_CATALOG: readonly HaloEmojiV1Entry[] = haloEmojiV1Catalogue.effects;
export const HALO_EMOJI_V1_BY_ID: ReadonlyMap<string, HaloEmojiV1Entry> = new Map(
  HALO_EMOJI_V1_CATALOG.map((e) => [e.id, e]),
);

export const EFFECT_KIND = 'express.effect';
export const EFFECT_MAX_TEXT_LENGTH = 200;
export const EFFECT_PICKER_MAX_MESSAGE_LENGTH = 30;
/** Per-send variation derivation version (halo-emoji ADR-0031, matching iOS `EffectModule.currentVariation`). */
export const EFFECT_CURRENT_VARIATION = 2;
const MAX_WIRE_SEED = 0xffff_ffff;
const MAX_VARIATION_VERSION = 1_000_000;

export type EffectCategory =
  | 'celebrate'
  | 'love'
  | 'fun'
  | 'mood'
  | 'nature'
  | 'magic'
  | 'support';

export type EffectTone = 'orange' | 'rose' | 'amber' | 'violet' | 'blue' | 'green' | 'teal';

export interface EffectCatalogEntry {
  id: string;
  label: string;
  emoji: string;
  defaultSentence: string;
  summary: string;
  category: EffectCategory;
  presentation: 'fullScreen' | 'inline';
  tone: EffectTone;
}

export interface EffectCollection {
  id: string;
  label: string;
  emoji: string;
  effects: readonly string[];
}

export const EFFECT_CATEGORY_ORDER: readonly EffectCategory[] = [
  'celebrate',
  'love',
  'fun',
  'mood',
  'nature',
  'magic',
  'support',
];

export const EFFECT_CATEGORY_LABELS: Record<EffectCategory, string> = {
  celebrate: 'Celebrate',
  love: 'Love & Romance',
  fun: 'Fun',
  mood: 'Mood',
  nature: 'Nature & Seasons',
  magic: 'Magic',
  support: 'Support',
};

/** Default four effects matching iOS `EffectCatalog.classics`. */
export const EFFECT_CLASSICS: readonly string[] = [
  'heart_explosion',
  'celebration_burst',
  'firework_burst',
  'firecracker_burst',
];

/** Showcase effects matching iOS `EffectCatalog.featured`. */
export const EFFECT_FEATURED: readonly string[] = [
  'firework_burst',
  'heart_explosion',
  'warm_hug',
  'laugh_explosion',
  'lightning_strike',
  'tidal_wave',
  'rocket_launch',
  'diamond_glory',
];

export const EFFECT_COLLECTIONS: readonly EffectCollection[] = [];

const CATEGORY_TONE: Record<EffectCategory, EffectTone> = {
  celebrate: 'amber',
  love: 'rose',
  fun: 'orange',
  mood: 'blue',
  nature: 'green',
  magic: 'violet',
  support: 'teal',
};

/** Maps `halo-emoji` v1.0 catalogue IDs to Halo's UI category and English fallback sentence (matching iOS `EffectCatalog.swift`). */
const V1_META: Record<string, { category: EffectCategory; defaultSentence: string }> = {
  firework_burst: { category: 'celebrate', defaultSentence: 'sent a fireworks show' },
  celebration_burst: { category: 'celebrate', defaultSentence: 'started the party' },
  firecracker_burst: { category: 'celebrate', defaultSentence: 'set off a string of firecrackers' },
  red_envelope_rain: { category: 'celebrate', defaultSentence: 'sent a rain of red envelopes' },
  victory_burst: { category: 'celebrate', defaultSentence: 'is celebrating a victory' },
  heart_explosion: { category: 'love', defaultSentence: 'sent an explosion of love' },
  kiss_burst: { category: 'love', defaultSentence: 'sent a kiss' },
  warm_hug: { category: 'support', defaultSentence: 'sent a warm hug' },
  heartbreak: { category: 'love', defaultSentence: 'is heartbroken' },
  love_support: { category: 'support', defaultSentence: 'sent love and support' },
  laugh_explosion: { category: 'fun', defaultSentence: 'is laughing out loud' },
  crying_rain: { category: 'mood', defaultSentence: 'is in tears' },
  rage_burst: { category: 'mood', defaultSentence: 'is furious' },
  mind_blown: { category: 'mood', defaultSentence: 'is mind-blown' },
  gratitude_burst: { category: 'support', defaultSentence: 'is grateful' },
  bomb_explosion: { category: 'fun', defaultSentence: 'dropped a bomb' },
  emoji_fight: { category: 'fun', defaultSentence: 'started an Emoji Fight' },
  lightning_strike: { category: 'magic', defaultSentence: 'called down lightning' },
  inferno_burst: { category: 'magic', defaultSentence: 'set the chat on fire' },
  tidal_wave: { category: 'nature', defaultSentence: 'sent a tidal wave' },
  fire_and_ice_fight: { category: 'fun', defaultSentence: 'started a Fire vs Ice battle' },
  tornado_chaos: { category: 'nature', defaultSentence: 'unleashed a tornado' },
  meteor_impact: { category: 'magic', defaultSentence: 'called down a meteor' },
  energy_shield: { category: 'magic', defaultSentence: 'raised an energy shield' },
  frost_explosion: { category: 'nature', defaultSentence: 'sent a blast of frost' },
  rocket_launch: { category: 'support', defaultSentence: 'launched a rocket' },
  royal_crown: { category: 'celebrate', defaultSentence: 'crowned someone' },
  money_rain: { category: 'celebrate', defaultSentence: 'made it rain money' },
  diamond_glory: { category: 'magic', defaultSentence: 'sent a diamond' },
  rose_gift: { category: 'love', defaultSentence: 'sent a rose' },
  surprise_party: { category: 'celebrate', defaultSentence: 'threw a surprise party' },
  wilting_rose: { category: 'love', defaultSentence: 'sent a wilting rose' },
  hat_trick: { category: 'magic', defaultSentence: 'pulled off a hat trick' },
  disco_dancer: { category: 'celebrate', defaultSentence: 'hit the disco floor' },
};

/** The 34 official Halo Emoji v1.0 Schema 5 effects, matching iOS `EffectCatalog.all` 1-for-1 (ADR-0034). */
export const EFFECT_CATALOG: readonly EffectCatalogEntry[] = HALO_EMOJI_V1_CATALOG.map((e) => {
  const meta = V1_META[e.id] ?? { category: 'fun' as EffectCategory, defaultSentence: `sent ${e.name}` };
  return {
    id: e.id,
    label: e.name,
    emoji: e.emoji,
    defaultSentence: meta.defaultSentence,
    summary: e.meaning,
    category: meta.category,
    presentation: 'fullScreen' as const,
    tone: CATEGORY_TONE[meta.category],
  };
});

export const EFFECT_BY_ID = new Map<string, EffectCatalogEntry>(
  EFFECT_CATALOG.map((e) => [e.id, e]),
);

export function effectsInCategory(category: EffectCategory): EffectCatalogEntry[] {
  return EFFECT_CATALOG.filter((e) => e.category === category);
}

export function searchEffects(query: string): EffectCatalogEntry[] {
  const needle = query.trim().toLowerCase();
  if (!needle) return [...EFFECT_CATALOG];
  return EFFECT_CATALOG.filter(
    (e) =>
      e.label.toLowerCase().includes(needle) ||
      e.summary.toLowerCase().includes(needle) ||
      EFFECT_CATEGORY_LABELS[e.category].toLowerCase().includes(needle) ||
      e.id.replace(/_/g, ' ').includes(needle) ||
      e.emoji.includes(needle),
  );
}

export interface WireEffectData {
  effect: string;
  seed: bigint;
  variation: number;
  intensity: 1 | 2 | 3;
  text?: string;
}

/**
 * Pure ADR-0031 wire decoder matching iOS `EffectModule.Root` and `halo-emoji` `readMessageEffect`
 * (verified against `conformance/send_seed_v1_wire.json`).
 */
export function decodeWireEffectData(
  data: Record<string, unknown>,
  eventId?: string,
): WireEffectData | null {
  const effect = data.effect;
  if (typeof effect !== 'string' || effect.length === 0) return null;

  let seed: bigint | null = null;
  if (
    typeof data.seed === 'number' &&
    Number.isInteger(data.seed) &&
    data.seed >= 0 &&
    data.seed <= MAX_WIRE_SEED
  ) {
    seed = BigInt(data.seed >>> 0);
  } else if (eventId !== undefined) {
    seed = fnv1a64(eventId);
  }
  if (seed === null) return null;

  const rawVariation = data.variation;
  const variation =
    typeof rawVariation === 'number' &&
    Number.isInteger(rawVariation) &&
    rawVariation >= 1 &&
    rawVariation <= MAX_VARIATION_VERSION
      ? rawVariation
      : 1;

  let intensity: 1 | 2 | 3 = 2;
  if (typeof data.intensity === 'number' && Number.isInteger(data.intensity)) {
    intensity = Math.max(1, Math.min(3, data.intensity)) as 1 | 2 | 3;
  }

  const out: WireEffectData = { effect, seed, variation, intensity };
  if (typeof data.text === 'string') out.text = data.text;
  return out;
}

/** Canonical sorted-key JSON for `express.effect` data, matching iOS `HaloEmojiMessageEffect.jsonData()`. */
export function encodeCanonicalWireEffectData(message: WireEffectData): string {
  if (message.seed < 0n || message.seed > BigInt(MAX_WIRE_SEED)) {
    throw new RangeError('express.effect seeds must be 32-bit unsigned integers');
  }
  const obj: Record<string, unknown> = {
    effect: message.effect,
    seed: Number(message.seed),
    variation: message.variation,
  };
  if (message.intensity !== 2) obj.intensity = message.intensity;
  if (message.text !== undefined) obj.text = message.text;
  return JSON.stringify(
    Object.fromEntries(Object.keys(obj).sort().map((k) => [k, obj[k]])),
  );
}

export interface EffectState {
  eventId: string;
  effect: EffectCatalogEntry;
  text?: string;
  seed: bigint;
  variation: number;
  intensity: 1 | 2 | 3;
  presentation: 'fullScreen' | 'inline';
  recipe?: string;
}

export function decodeEffect(root: DecodedInteractiveEvent): EffectState | null {
  if (root.envelope.kind !== EFFECT_KIND || root.envelope.version !== 1) return null;
  const data = root.envelope.data;
  const wire = decodeWireEffectData(data, root.eventId);
  if (!wire) return null;

  let text: string | undefined;
  if (wire.text !== undefined) {
    if (Array.from(wire.text).length > EFFECT_MAX_TEXT_LENGTH) return null;
    const trimmed = wire.text.trim();
    if (trimmed.length > 0) text = trimmed;
  }

  // ADR-0013 / ADR-0034: Custom Schema 5 recipes must validate structurally AND pass the fail-closed
  // Web capability gate; unsupported or invalid recipes return null so the timeline renders the fallback text.
  if (data.recipe !== undefined) {
    if (typeof data.recipe !== 'string') return null;
    const checked = validateWebRecipeJSON(data.recipe);
    if (!checked.ok) return null;
    const catalogEntry = EFFECT_BY_ID.get(wire.effect) ?? {
      id: wire.effect,
      label: checked.summary.name,
      emoji: checked.summary.emoji,
      defaultSentence: `sent ${checked.summary.name}`,
      summary: checked.summary.name,
      category: 'fun' as EffectCategory,
      presentation: 'fullScreen' as const,
      tone: 'amber' as EffectTone,
    };
    return {
      eventId: root.eventId,
      effect: catalogEntry,
      text,
      seed: wire.seed,
      variation: wire.variation,
      intensity: wire.intensity,
      presentation: 'fullScreen',
      recipe: data.recipe,
    };
  }

  const catalogEntry = EFFECT_BY_ID.get(wire.effect);
  if (!catalogEntry) return null;

  // Any effect carrying a message plays full-screen so the formed text has room to read.
  const presentation = text ? 'fullScreen' : catalogEntry.presentation;
  return {
    eventId: root.eventId,
    effect: catalogEntry,
    text,
    seed: wire.seed,
    variation: wire.variation,
    intensity: wire.intensity,
    presentation,
  };
}

function randomUInt32(): number {
  if (typeof crypto !== 'undefined' && typeof crypto.getRandomValues === 'function') {
    const buf = new Uint32Array(1);
    crypto.getRandomValues(buf);
    return buf[0] ?? 0;
  }
  return Math.floor(Math.random() * 0x1_0000_0000) >>> 0;
}

export function buildEffectRootContent(params: {
  effectId: string;
  text?: string;
  intensity?: 1 | 2 | 3;
  seed?: number;
  variation?: number;
}): Record<string, unknown> {
  const catalogEntry = EFFECT_BY_ID.get(params.effectId);
  const seed = (params.seed ?? randomUInt32()) >>> 0;
  const variation = params.variation ?? EFFECT_CURRENT_VARIATION;
  const data: Record<string, unknown> = { effect: params.effectId, seed, variation };
  const trimmed = params.text?.trim();
  if (trimmed) data.text = trimmed.slice(0, EFFECT_MAX_TEXT_LENGTH);
  if (params.intensity && params.intensity !== 2) {
    data.intensity = params.intensity;
  }
  const sentence = catalogEntry?.defaultSentence ?? 'sent an effect';
  const body = `${catalogEntry?.emoji ?? '✨'} ${trimmed || sentence}`;
  return buildInteractiveRootContent({ kind: EFFECT_KIND, data, body });
}
