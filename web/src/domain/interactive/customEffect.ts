/**
 * Custom Halo Emoji (Schema 5) authoring helpers (matching iOS `CustomEffectScript.swift`).
 */
import { EFFECT_MAX_RECIPE_BYTES, validateSchema5Recipe } from './recipeValidator';

export const CUSTOM_EFFECT_MAX_NAME_LENGTH = 40;

export const CUSTOM_EFFECT_STARTER_RECIPE = JSON.stringify(
  {
    format: 'halo-emoji.recipe',
    schema: 5,
    meta: { name: 'My Halo Emoji', category: 'custom', tags: ['custom'] },
    requires: {
      registry: 20,
      capabilities: [
        'emoji.character',
        'fx.magic.sparkles',
        'fx.light.glow',
        'audio.tracks',
        'audio.sound.sparklePing',
        'haptic.tap',
      ],
      audio: 'preferred',
      haptics: 'preferred',
      fallback: 'none',
    },
    characters: [
      {
        id: 'hero',
        role: 'lead',
        emoji: '🤩',
        at: [0.5, 0.55],
        scale: 1.25,
        start: 0,
        duration: 2.8,
        enter: { style: 'pop', duration: 0.25 },
        exit: { style: 'fade', duration: 0.4 },
      },
    ],
    fx: [
      { fx: 'fx.magic.sparkles', at: { character: 'hero' }, start: 0.3, duration: 2.2, intensity: 0.85 },
      { fx: 'fx.light.glow', at: { character: 'hero' }, start: 0.42, duration: 2, intensity: 0.85 },
    ],
    audio: {
      tracks: [{ role: 'impact', events: [{ t: 0.3, sound: 'sparklePing', gain: 0.9 }] }],
    },
    haptics: {
      tracks: [{ events: [{ t: 0.3, kind: 'tap', intensity: 0.7 }] }],
    },
  },
  null,
  2,
);

export function randomHex32(): string {
  const bytes = new Uint8Array(16);
  if (typeof crypto !== 'undefined' && typeof crypto.getRandomValues === 'function') {
    crypto.getRandomValues(bytes);
  } else {
    for (let i = 0; i < bytes.length; i++) bytes[i] = Math.floor(Math.random() * 256);
  }
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

export function randomCreatorId(): string {
  const alphabet = 'abcdefghijklmnopqrstuvwxyz234567';
  const bytes = new Uint8Array(26);
  if (typeof crypto !== 'undefined' && typeof crypto.getRandomValues === 'function') {
    crypto.getRandomValues(bytes);
  } else {
    for (let i = 0; i < bytes.length; i++) bytes[i] = Math.floor(Math.random() * 256);
  }
  return `cr_${Array.from(bytes, (b) => alphabet[b % 32]!).join('')}`;
}

export interface NormalizedCustomEffect {
  recipe: string;
  emoji: string;
  name: string;
}

export type NormalizeResult =
  | { ok: true; value: NormalizedCustomEffect }
  | { ok: false; error: string };

export function normalizeCustomEffectRecipe(params: {
  json: string;
  id: string;
  revision: number;
  creatorId: string;
}): NormalizeResult {
  let obj: unknown;
  try {
    obj = JSON.parse(params.json);
  } catch {
    return { ok: false, error: 'Recipe must be valid JSON.' };
  }
  if (!obj || typeof obj !== 'object' || Array.isArray(obj)) {
    return { ok: false, error: 'Recipe root must be a JSON object.' };
  }
  const root = obj as Record<string, unknown>;
  const metaRaw = root.meta && typeof root.meta === 'object' && !Array.isArray(root.meta)
    ? (root.meta as Record<string, unknown>)
    : {};
  const rawName = typeof metaRaw.name === 'string' ? metaRaw.name.trim() : '';
  if (!rawName) {
    return { ok: false, error: 'meta.name must be a non-empty string.' };
  }

  const chars = Array.isArray(root.characters) ? root.characters : [];
  const firstChar = chars[0] && typeof chars[0] === 'object' ? (chars[0] as Record<string, unknown>) : null;
  const emoji = typeof firstChar?.emoji === 'string' ? firstChar.emoji.trim() : '';
  if (!emoji) {
    return { ok: false, error: 'Add at least one character with an emoji in characters[0].emoji.' };
  }

  root.id = params.id;
  metaRaw.revision = params.revision;
  metaRaw.author = { kind: 'creator', id: params.creatorId };
  if (!metaRaw.sharing) {
    metaRaw.sharing = { permission: 'recipient-only' };
  }
  if (typeof metaRaw.category !== 'string' || !metaRaw.category.trim()) {
    metaRaw.category = 'custom';
  }
  root.meta = metaRaw;

  const recipe = JSON.stringify(root);
  const bytes = new TextEncoder().encode(recipe).length;
  if (bytes > EFFECT_MAX_RECIPE_BYTES) {
    return { ok: false, error: `Recipe exceeds 32 KB (${bytes} bytes).` };
  }

  const checked = validateSchema5Recipe(root);
  if (!checked.ok) {
    return { ok: false, error: checked.errors.join('; ') };
  }

  return {
    ok: true,
    value: {
      recipe,
      emoji,
      name: Array.from(rawName).slice(0, CUSTOM_EFFECT_MAX_NAME_LENGTH).join(''),
    },
  };
}
