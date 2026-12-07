import { fnv1a64 } from '@/lib/utils';
import { buildInteractiveRootContent, type DecodedInteractiveEvent } from './envelope';

export const EFFECT_KIND = 'express.effect';
export const EFFECT_MAX_TEXT_LENGTH = 200;
export const EFFECT_PICKER_MAX_MESSAGE_LENGTH = 30;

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

export const EFFECT_CLASSICS: readonly string[] = [
  'heart',
  'celebration',
  'fireworks',
  'firecrackers',
];

export const EFFECT_FEATURED: readonly string[] = [
  'hug',
  'heartbeat',
  'star_shower',
  'lightning',
  'cherry_blossom',
  'champagne',
  'aurora',
  'high_five',
];

export const EFFECT_COLLECTIONS: readonly EffectCollection[] = [
  {
    id: 'birthday',
    label: 'Birthday',
    emoji: '🎂',
    effects: ['birthday_cake', 'balloons', 'celebration', 'champagne', 'fireworks', 'disco_ball'],
  },
  {
    id: 'congratulations',
    label: 'Congratulations',
    emoji: '🏆',
    effects: ['victory', 'graduation_caps', 'standing_ovation', 'champagne', 'golden_rain', 'you_got_this'],
  },
  {
    id: 'romance',
    label: 'Romance',
    emoji: '💘',
    effects: ['flying_kisses', 'love_letter', 'ring_sparkle', 'heartbeat', 'rose_petals', 'heart_rain'],
  },
  {
    id: 'friendship',
    label: 'Friendship',
    emoji: '🤝',
    effects: ['hug', 'high_five', 'flower_bouquet', 'popcorn_pop', 'lol', 'thank_you'],
  },
  {
    id: 'good_morning',
    label: 'Good Morning',
    emoji: '🌅',
    effects: ['cozy_steam', 'sunshine', 'rainbow', 'butterflies', 'cherry_blossom'],
  },
  {
    id: 'good_night',
    label: 'Good Night',
    emoji: '🌙',
    effects: ['sleepy_zzz', 'good_night', 'sky_lanterns', 'fireflies', 'star_shower', 'aurora'],
  },
  {
    id: 'new_year',
    label: 'Lunar New Year',
    emoji: '🧧',
    effects: ['red_envelopes', 'sky_lanterns', 'firecrackers', 'fireworks', 'golden_rain', 'champagne'],
  },
  {
    id: 'winter',
    label: 'Winter Holidays',
    emoji: '🎄',
    effects: ['holiday_lights', 'snow', 'freeze', 'star_shower', 'golden_rain', 'sparkles'],
  },
  {
    id: 'valentines',
    label: "Valentine's Day",
    emoji: '💝',
    effects: ['love_letter', 'flying_kisses', 'heart_rain', 'rose_petals', 'heartbeat', 'hug'],
  },
];

function toneFor(id: string, category: EffectCategory): EffectTone {
  switch (id) {
    case 'firecrackers':
    case 'fired_up':
    case 'boom':
    case 'sunshine':
      return 'orange';
    case 'balloons':
    case 'heart':
    case 'heart_rain':
    case 'heartbeat':
    case 'rose_petals':
    case 'love_bubbles':
    case 'cherry_blossom':
      return 'rose';
    case 'celebration':
    case 'champagne':
    case 'golden_rain':
    case 'victory':
    case 'star_shower':
      return 'amber';
    case 'fireworks':
    case 'aurora':
    case 'good_night':
    case 'sparkles':
      return 'violet';
    case 'snow':
    case 'rain':
    case 'lightning':
      return 'blue';
    case 'autumn_leaves':
    case 'butterflies':
    case 'fireflies':
      return 'green';
    default:
      switch (category) {
        case 'celebrate':
          return 'amber';
        case 'love':
          return 'rose';
        case 'fun':
          return 'orange';
        case 'mood':
          return 'blue';
        case 'nature':
          return 'green';
        case 'magic':
          return 'violet';
        case 'support':
          return 'teal';
      }
  }
}

function entry(
  id: string,
  label: string,
  emoji: string,
  defaultSentence: string,
  summary: string,
  category: EffectCategory,
  presentation: 'fullScreen' | 'inline' = 'fullScreen',
): EffectCatalogEntry {
  return {
    id,
    label,
    emoji,
    defaultSentence,
    summary,
    category,
    presentation,
    tone: toneFor(id, category),
  };
}

/**
 * Exact 63-effect catalog matching iOS `HaloDomain.EffectCatalog` & `FeatureTimeline.EffectText`.
 */
export const EFFECT_CATALOG: readonly EffectCatalogEntry[] = [
  entry('fireworks', 'Fireworks', '🎆', 'sent fireworks', 'Rockets, whistles and booming shells', 'celebrate'),
  entry('firecrackers', 'Firecrackers', '🧨', 'set off firecrackers', 'Strings of crackers snapping and popping', 'celebrate'),
  entry('celebration', 'Celebration', '🎉', 'is celebrating', 'Confetti cannons and party poppers', 'celebrate'),
  entry('balloons', 'Balloons', '🎈', 'sent balloons', 'A bunch of balloons floating up and popping', 'celebrate'),
  entry('sparkles', 'Sparkles', '✨', 'sent sparkles', 'A little glitter on the message itself', 'celebrate', 'inline'),
  entry('heart', 'Love', '❤️', 'sent love', 'A big heart that beats with love', 'love'),
  entry('heart_rain', 'Heart Rain', '💕', 'sent a rain of hearts', 'Hearts of every size drifting down', 'love'),
  entry('hug', 'Hug', '🤗', 'sent a hug', 'Warm arms close in for a squeeze', 'support'),
  entry('star_shower', 'Star Shower', '🌠', 'sent a star shower', 'Meteors streaking across a night sky', 'magic'),
  entry('cherry_blossom', 'Cherry Blossom', '🌸', 'sent cherry blossoms', 'Petals carried on a spring breeze', 'nature'),
  entry('snow', 'Snow', '❄️', 'made it snow', 'Snowflakes drifting softly down', 'nature'),
  entry('champagne', 'Champagne', '🍾', 'popped the champagne', 'Pop the cork, then golden spray and fizz', 'celebrate'),
  entry('golden_rain', 'Golden Rain', '🪙', 'made it rain gold', 'Gold streaks and glitter falling at dusk', 'celebrate'),
  entry('victory', 'Victory', '🏆', 'is celebrating a win', 'A fanfare and a trophy in a blaze of gold', 'celebrate'),
  entry('heartbeat', 'Heartbeat', '💓', 'sent a heartbeat', 'One heart beating for them, lub-dub', 'love'),
  entry('rose_petals', 'Rose Petals', '🌹', 'sent rose petals', 'Deep red petals drifting slowly down', 'love'),
  entry('love_bubbles', 'Love Bubbles', '🫧', 'sent love bubbles', 'Bubbles with hearts inside, floating up', 'love'),
  entry('lol', 'LOL Storm', '😂', 'is laughing out loud', 'Laughing faces bouncing everywhere', 'fun'),
  entry('boom', 'BOOM', '💥', 'went BOOM', 'A comic-book explosion', 'fun'),
  entry('slap', 'Cartoon Slap', '🖐️', 'sent a cartoon slap', 'A hand whooshes in and lands with a smack', 'fun'),
  entry('sunshine', 'Sunshine', '☀️', 'sent some sunshine', 'Warm light and slow golden rays', 'mood'),
  entry('rain', 'Rainy Mood', '🌧️', 'is in a rainy mood', 'A quiet grey rain', 'mood'),
  entry('good_night', 'Good Night', '🌙', 'said good night', 'Moonrise, stars and a lullaby', 'mood'),
  entry('fired_up', 'Fired Up', '🔥', 'is fired up', 'Flames, embers and a roar', 'mood'),
  entry('mind_blown', 'Mind Blown', '🤯', 'is mind-blown', 'A head that explodes into sparks', 'mood'),
  entry('autumn_leaves', 'Autumn Leaves', '🍂', 'sent autumn leaves', 'Gusts of amber leaves tumbling past', 'nature'),
  entry('butterflies', 'Butterflies', '🦋', 'sent butterflies', 'Butterflies fluttering up the screen', 'nature'),
  entry('fireflies', 'Fireflies', '🌟', 'sent fireflies', 'Glowing fireflies waking at dusk', 'nature'),
  entry('lightning', 'Lightning', '⚡', 'sent lightning', 'A storm, forked bolts and rolling thunder', 'magic'),
  entry('aurora', 'Aurora', '🌌', 'sent the northern lights', 'Curtains of northern lights rippling', 'magic'),
  entry('high_five', 'High Five', '🙌', 'sent a high five', 'Two hands meet with a clap', 'support'),
  entry('thank_you', 'Thank You', '🙏', 'says thank you', 'A warm glow and a grateful bow', 'support'),
  entry('you_got_this', 'You Got This', '💪', "says you've got this", 'A flex, a fanfare and a cheer', 'support'),
  // Expanded Express pack (30 effects)
  entry('birthday_cake', 'Birthday Cake', '🎂', 'sent a birthday cake', 'Candles flicker, then blow out in a burst of confetti', 'celebrate'),
  entry('sky_lanterns', 'Sky Lanterns', '🏮', 'released sky lanterns', 'Warm glowing lanterns drifting up into a dusk sky', 'celebrate'),
  entry('red_envelopes', 'Red Envelopes', '🧧', 'sent lucky red envelopes', 'Lucky red packets and gold sparks tumbling down', 'celebrate'),
  entry('disco_ball', 'Disco Ball', '🪩', 'started a disco party', 'A spinning mirror ball casting sweeping rainbow beams', 'celebrate'),
  entry('flying_kisses', 'Flying Kisses', '💋', 'sent flying kisses', 'Lipstick kisses and tiny pink sparks drifting across', 'love'),
  entry('love_letter', 'Love Letter', '💌', 'sent a love letter', 'A sealed envelope glides in and opens into hearts', 'love'),
  entry('ring_sparkle', 'Ring Sparkle', '💍', 'sent a sparkling ring', 'A dazzling diamond glint with golden light rings', 'love'),
  entry('ghost_boo', 'Ghost Boo', '👻', 'said boo!', 'Playful ghosts swooping through misty moonlight', 'fun'),
  entry('popcorn_pop', 'Popcorn Pop', '🍿', 'popped some popcorn', 'Kernels bursting upward into tumbling popcorn', 'fun'),
  entry('make_it_rain', 'Make It Rain', '💸', 'made it rain cash', 'Banknotes fluttering down in a shimmering gust', 'fun'),
  entry('silly_honk', 'Silly Honk', '🤡', 'sent a silly surprise', 'Bouncy comic bursts and goofy rainbow streamers', 'fun'),
  entry('freeze', 'Freeze', '🧊', 'froze the chat', 'Icy frost creeping in from the edges with crystalline flakes', 'fun'),
  entry('wind_gust', 'Wind Gust', '💨', 'blew a gust of wind', 'Swirling silver wind ribbons rushing past', 'fun'),
  entry('rainbow', 'Rainbow', '🌈', 'sent a rainbow', 'Luminous prism bands sweeping across soft mist sparkles', 'mood'),
  entry('cozy_steam', 'Cozy Steam', '☕️', 'sent a warm cup of coffee', 'Warm rising steam curls and an amber coffee glow', 'mood'),
  entry('sleepy_zzz', 'Sleepy Zzz', '😴', 'is feeling sleepy', 'Soft floating Zzz wisps, clouds and dreamy starlight', 'mood'),
  entry('steam_puff', 'Steam Puff', '😤', 'is letting off steam', 'Red heat haze with twin puffs of steam from both sides', 'mood'),
  entry('ocean_wave', 'Ocean Wave', '🌊', 'sent an ocean wave', 'Turquoise waves cresting into sparkling sea foam', 'nature'),
  entry('dandelion_wishes', 'Dandelion Wishes', '🌻', 'sent dandelion wishes', 'Fluffy white seeds lifting off on a gentle breeze', 'nature'),
  entry('lucky_clovers', 'Lucky Clovers', '🍀', 'sent lucky clovers', 'Emerald four-leaf clovers swirling in with gold glints', 'nature'),
  entry('spooky_bats', 'Spooky Bats', '🎃', 'sent spooky bats', 'Bats fluttering past a glowing amber harvest moon', 'nature'),
  entry('holiday_lights', 'Holiday Lights', '🎄', 'lit up holiday lights', 'Twinkling red, green and gold fairy lights with soft snow', 'nature'),
  entry('crystal_aura', 'Crystal Aura', '🔮', 'sent a crystal aura', 'Concentric violet mystic rings and floating sparks', 'magic'),
  entry('magic_wand', 'Magic Wand', '🪄', 'waved a magic wand', 'A glittering sweep that bursts into stardust', 'magic'),
  entry('ufo_beam', 'UFO Beam', '🛸', 'beamed a UFO overhead', 'A hovering UFO casting a neon tractor beam', 'magic'),
  entry('comet', 'Comet', '☄️', 'sent a blazing comet', 'A blazing cyan and gold comet streaking across the sky', 'magic'),
  entry('standing_ovation', 'Standing Ovation', '👏', 'is giving a standing ovation', 'Rhythmic applause waves and rising golden cheers', 'support'),
  entry('flower_bouquet', 'Flower Bouquet', '💐', 'sent a flower bouquet', 'Assorted blossoms and petals bursting up together', 'support'),
  entry('get_well_soon', 'Get Well Soon', '🩹', 'wishes you well soon', 'A soothing mint glow with gentle floating hearts', 'support'),
  entry('graduation_caps', 'Graduation Caps', '🎓', 'tossed graduation caps', 'Mortarboards tossing high with gold confetti', 'support'),
];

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

export interface EffectState {
  eventId: string;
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
  const catalogEntry = EFFECT_BY_ID.get(effectId);
  if (!catalogEntry) return null;

  let text: string | undefined;
  if (typeof data.text === 'string') {
    if (Array.from(data.text).length > EFFECT_MAX_TEXT_LENGTH) return null;
    const trimmed = data.text.trim();
    if (trimmed.length > 0) text = trimmed;
  }

  let seed: bigint;
  if (typeof data.seed === 'number' && Number.isInteger(data.seed) && data.seed >= 0 && data.seed <= 0xffffffff) {
    seed = BigInt(data.seed >>> 0);
  } else {
    seed = fnv1a64(root.eventId);
  }

  let intensity: 1 | 2 | 3 = 2;
  if (typeof data.intensity === 'number' && Number.isInteger(data.intensity)) {
    intensity = Math.max(1, Math.min(3, data.intensity)) as 1 | 2 | 3;
  }

  // Any effect carrying a message plays full-screen so the formed text has room to read.
  const presentation = text ? 'fullScreen' : catalogEntry.presentation;
  return {
    eventId: root.eventId,
    effect: catalogEntry,
    text,
    seed,
    intensity,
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
}): Record<string, unknown> {
  const catalogEntry = EFFECT_BY_ID.get(params.effectId);
  const seed = (params.seed ?? randomUInt32()) >>> 0;
  const data: Record<string, unknown> = { effect: params.effectId, seed };
  const trimmed = params.text?.trim();
  if (trimmed) data.text = trimmed.slice(0, EFFECT_MAX_TEXT_LENGTH);
  if (params.intensity && params.intensity !== 2) {
    data.intensity = params.intensity;
  }
  const sentence = catalogEntry?.defaultSentence ?? 'sent an effect';
  const body = `${catalogEntry?.emoji ?? '✨'} ${trimmed || sentence}`;
  return buildInteractiveRootContent({ kind: EFFECT_KIND, data, body });
}
