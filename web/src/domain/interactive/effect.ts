import { fnv1a64 } from '@/lib/utils';
import { buildInteractiveRootContent, type DecodedInteractiveEvent } from './envelope';

export const EFFECT_KIND = 'express.effect';

export interface EffectCatalogEntry {
  id: string;
  label: string;
  emoji: string;
  category: 'classics' | 'engine' | 'express' | 'expanded';
  presentation: 'fullScreen' | 'inline';
  motion: 'floatUp' | 'fallDown' | 'burst';
}

export const EFFECT_CATALOG: readonly EffectCatalogEntry[] = [
  // Classics (4)
  { id: 'heart', label: 'Heart', emoji: '❤️', category: 'classics', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'celebration', label: 'Celebration', emoji: '🎉', category: 'classics', presentation: 'fullScreen', motion: 'burst' },
  { id: 'fireworks', label: 'Fireworks', emoji: '🎆', category: 'classics', presentation: 'fullScreen', motion: 'burst' },
  { id: 'firecrackers', label: 'Firecrackers', emoji: '🧨', category: 'classics', presentation: 'fullScreen', motion: 'burst' },
  // Engine (7)
  { id: 'heart_rain', label: 'Heart Rain', emoji: '💕', category: 'engine', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'hug', label: 'Hug', emoji: '🤗', category: 'engine', presentation: 'fullScreen', motion: 'burst' },
  { id: 'star_shower', label: 'Star Shower', emoji: '🌟', category: 'engine', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'cherry_blossom', label: 'Cherry Blossom', emoji: '🌸', category: 'engine', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'balloons', label: 'Balloons', emoji: '🎈', category: 'engine', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'snow', label: 'Snow', emoji: '❄️', category: 'engine', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'sparkles', label: 'Sparkles', emoji: '✨', category: 'engine', presentation: 'inline', motion: 'burst' },
  // Express (22)
  { id: 'champagne', label: 'Champagne', emoji: '🥂', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'golden_rain', label: 'Golden Rain', emoji: '🪙', category: 'express', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'victory', label: 'Victory', emoji: '🏆', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'heartbeat', label: 'Heartbeat', emoji: '💓', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'rose_petals', label: 'Rose Petals', emoji: '🌹', category: 'express', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'love_bubbles', label: 'Love Bubbles', emoji: '🫧', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'lol', label: 'LOL', emoji: '😂', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'boom', label: 'Boom', emoji: '💥', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'slap', label: 'Slap', emoji: '👋', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'sunshine', label: 'Sunshine', emoji: '☀️', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'rain', label: 'Rain', emoji: '🌧️', category: 'express', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'good_night', label: 'Good Night', emoji: '🌙', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'fired_up', label: 'Fired Up', emoji: '🔥', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'mind_blown', label: 'Mind Blown', emoji: '🤯', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'autumn_leaves', label: 'Autumn Leaves', emoji: '🍂', category: 'express', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'butterflies', label: 'Butterflies', emoji: '🦋', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'fireflies', label: 'Fireflies', emoji: '✨', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'lightning', label: 'Lightning', emoji: '⚡', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'aurora', label: 'Aurora', emoji: '🌌', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'high_five', label: 'High Five', emoji: '🙌', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  { id: 'thank_you', label: 'Thank You', emoji: '🙏', category: 'express', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'you_got_this', label: 'You Got This', emoji: '💪', category: 'express', presentation: 'fullScreen', motion: 'burst' },
  // Expanded (30)
  { id: 'birthday_cake', label: 'Birthday Cake', emoji: '🎂', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'sky_lanterns', label: 'Sky Lanterns', emoji: '🏮', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'red_envelopes', label: 'Red Envelopes', emoji: '🧧', category: 'expanded', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'disco_ball', label: 'Disco Ball', emoji: '🪩', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'flying_kisses', label: 'Flying Kisses', emoji: '😘', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'love_letter', label: 'Love Letter', emoji: '💌', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'ring_sparkle', label: 'Ring Sparkle', emoji: '💍', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'ghost_boo', label: 'Ghost Boo', emoji: '👻', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'popcorn_pop', label: 'Popcorn Pop', emoji: '🍿', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'make_it_rain', label: 'Make It Rain', emoji: '💸', category: 'expanded', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'silly_honk', label: 'Silly Honk', emoji: '🤡', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'freeze', label: 'Freeze', emoji: '🥶', category: 'expanded', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'wind_gust', label: 'Wind Gust', emoji: '💨', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'rainbow', label: 'Rainbow', emoji: '🌈', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'cozy_steam', label: 'Cozy Steam', emoji: '☕', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'sleepy_zzz', label: 'Sleepy Zzz', emoji: '💤', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'steam_puff', label: 'Steam Puff', emoji: '😤', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'ocean_wave', label: 'Ocean Wave', emoji: '🌊', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'dandelion_wishes', label: 'Dandelion Wishes', emoji: '🌼', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'lucky_clovers', label: 'Lucky Clovers', emoji: '🍀', category: 'expanded', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'spooky_bats', label: 'Spooky Bats', emoji: '🦇', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'holiday_lights', label: 'Holiday Lights', emoji: '🎄', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'crystal_aura', label: 'Crystal Aura', emoji: '🔮', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'magic_wand', label: 'Magic Wand', emoji: '🪄', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'ufo_beam', label: 'UFO Beam', emoji: '🛸', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'comet', label: 'Comet', emoji: '☄️', category: 'expanded', presentation: 'fullScreen', motion: 'fallDown' },
  { id: 'standing_ovation', label: 'Standing Ovation', emoji: '👏', category: 'expanded', presentation: 'fullScreen', motion: 'burst' },
  { id: 'flower_bouquet', label: 'Flower Bouquet', emoji: '💐', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'get_well_soon', label: 'Get Well Soon', emoji: '🩹', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
  { id: 'graduation_caps', label: 'Graduation Caps', emoji: '🎓', category: 'expanded', presentation: 'fullScreen', motion: 'floatUp' },
];

export const EFFECT_BY_ID = new Map<string, EffectCatalogEntry>(
  EFFECT_CATALOG.map((e) => [e.id, e]),
);

export interface EffectState {
  effect: EffectCatalogEntry;
  text?: string;
  seed: bigint;
  intensity: 1 | 2 | 3;
  presentation: 'fullScreen' | 'inline';
}

export function decodeEffect(root: DecodedInteractiveEvent): EffectState | null {
  if (root.envelope.kind !== EFFECT_KIND || root.envelope.version !== 1) return null;
  const data = root.envelope.data;
  const effectId = typeof data.effect === 'string' ? data.effect : '';
  const entry = EFFECT_BY_ID.get(effectId);
  if (!entry) return null;

  let text: string | undefined;
  if (typeof data.text === 'string') {
    const trimmed = data.text.trim();
    if (trimmed.length > 200) return null;
    if (trimmed.length > 0) text = trimmed;
  }

  let seed: bigint;
  if (typeof data.seed === 'number' && Number.isInteger(data.seed) && data.seed >= 0) {
    seed = BigInt(data.seed >>> 0);
  } else {
    seed = fnv1a64(root.eventId);
  }

  let intensity: 1 | 2 | 3 = 2;
  if (typeof data.intensity === 'number' && Number.isInteger(data.intensity)) {
    intensity = Math.max(1, Math.min(3, data.intensity)) as 1 | 2 | 3;
  }

  const presentation = text ? 'fullScreen' : entry.presentation;
  return { effect: entry, text, seed, intensity, presentation };
}

export function buildEffectRootContent(params: {
  effectId: string;
  text?: string;
  intensity?: 1 | 2 | 3;
}): Record<string, unknown> {
  const entry = EFFECT_BY_ID.get(params.effectId);
  const data: Record<string, unknown> = { effect: params.effectId };
  const trimmed = params.text?.trim();
  if (trimmed) data.text = trimmed.slice(0, 200);
  if (params.intensity && params.intensity !== 2) {
    data.intensity = params.intensity;
  }
  const body = trimmed
    ? `${entry?.emoji ?? '✨'} ${trimmed}`
    : `${entry?.emoji ?? '✨'} ${entry?.label ?? params.effectId}`;
  return buildInteractiveRootContent({ kind: EFFECT_KIND, data, body });
}
