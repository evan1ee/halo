import {
  rgb,
  white,
  type EffectPlayerIntensity,
  type Point,
  type RGBA,
  type TextDisperse,
  type TextHold,
  type TextParticle,
  type TextShape,
  type TextSpawn,
} from './effectScript';
import { SplitMix } from './splitMix';

export interface TextFormationProfile {
  shape: TextShape;
  spawn: TextSpawn;
  hold: TextHold;
  disperse: TextDisperse;
  additive: boolean;
  colors: readonly RGBA[];
  minBackdrop: number;
  backdropColor: RGBA;
}

export interface TextFormationResult {
  particles: TextParticle[];
  additive: boolean;
  minBackdrop: number;
  backdropColor: RGBA;
}

const WHITE = white(1);

export const DEFAULT_TEXT_FORMATION_PROFILE: TextFormationProfile = {
  shape: 'confetti',
  spawn: 'popIn',
  hold: 'gentleBob',
  disperse: 'flutterDown',
  additive: false,
  colors: [rgb(1, 0.38, 0.48), rgb(0.98, 0.8, 0.12), rgb(0.28, 0.76, 0.98), rgb(0.66, 0.54, 0.98)],
  minBackdrop: 0.5,
  backdropColor: rgb(0.05, 0.06, 0.11),
};

export function textFormationProfile(effect: string): TextFormationProfile {
  return explicitTextFormationProfile(effect) ?? DEFAULT_TEXT_FORMATION_PROFILE;
}

export function explicitTextFormationProfile(effect: string): TextFormationProfile | null {
  switch (effect) {
    // Fireworks & celestial bursts
    case 'fireworks':
    case 'comet':
      return {
        shape: 'spark',
        spawn: 'burst',
        hold: 'shimmer',
        disperse: 'gravity',
        additive: true,
        colors: [
          rgb(1, 0.82, 0.4),
          rgb(1, 0.36, 0.56),
          rgb(0.36, 0.88, 0.9),
          rgb(0.65, 0.55, 0.98),
          rgb(1, 0.95, 0.69),
        ],
        minBackdrop: 0.62,
        backdropColor: rgb(0.02, 0.03, 0.1),
      };
    case 'firecrackers':
      return {
        shape: 'spark',
        spawn: 'burst',
        hold: 'glitchJitter',
        disperse: 'crackle',
        additive: true,
        colors: [rgb(0.96, 0.25, 0.22), rgb(0.99, 0.52, 0.12), rgb(0.98, 0.8, 0.08), rgb(1, 0.94, 0.58)],
        minBackdrop: 0.58,
        backdropColor: rgb(0.1, 0.02, 0.02),
      };
    // Festive coins, cash & champagne
    case 'red_envelopes':
      return {
        shape: 'coin',
        spawn: 'matrixDrop',
        hold: 'shimmer',
        disperse: 'flutterDown',
        additive: false,
        colors: [rgb(0.92, 0.18, 0.18), rgb(1, 0.82, 0.24), rgb(1, 0.5, 0.18), rgb(1, 0.93, 0.58)],
        minBackdrop: 0.54,
        backdropColor: rgb(0.12, 0.02, 0.02),
      };
    case 'make_it_rain':
      return {
        shape: 'coin',
        spawn: 'matrixDrop',
        hold: 'shimmer',
        disperse: 'flutterDown',
        additive: false,
        colors: [rgb(0.16, 0.78, 0.38), rgb(0.38, 0.9, 0.52), rgb(1, 0.84, 0.26), rgb(0.12, 0.64, 0.3)],
        minBackdrop: 0.5,
        backdropColor: rgb(0.03, 0.09, 0.05),
      };
    case 'golden_rain':
      return {
        shape: 'coin',
        spawn: 'matrixDrop',
        hold: 'shimmer',
        disperse: 'gravity',
        additive: false,
        colors: [rgb(1, 0.86, 0.34), rgb(0.98, 0.72, 0.16), rgb(1, 0.95, 0.68), WHITE],
        minBackdrop: 0.56,
        backdropColor: rgb(0.08, 0.05, 0.02),
      };
    case 'champagne':
    case 'cheers':
      return {
        shape: 'coin',
        spawn: 'fountain',
        hold: 'shimmer',
        disperse: 'popBurst',
        additive: false,
        colors: [rgb(1, 0.86, 0.4), rgb(0.98, 0.74, 0.2), rgb(1, 0.95, 0.74), WHITE],
        minBackdrop: 0.54,
        backdropColor: rgb(0.08, 0.05, 0.02),
      };
    case 'victory':
    case 'first_place':
    case 'gold_star':
    case 'standing_ovation':
      return {
        shape: 'coin',
        spawn: 'corners',
        hold: 'shimmer',
        disperse: 'gravity',
        additive: false,
        colors: [rgb(1, 0.84, 0.28), rgb(1, 0.94, 0.62), rgb(0.96, 0.66, 0.14), WHITE],
        minBackdrop: 0.56,
        backdropColor: rgb(0.07, 0.05, 0.02),
      };
    // Confetti, party & comic pop
    case 'celebration':
    case 'graduation_caps':
      return {
        shape: 'confetti',
        spawn: 'corners',
        hold: 'gentleBob',
        disperse: 'flutterDown',
        additive: false,
        colors: [
          rgb(1, 0.3, 0.43),
          rgb(0.98, 0.8, 0.08),
          rgb(0.22, 0.74, 0.97),
          rgb(0.2, 0.83, 0.6),
          rgb(0.65, 0.55, 0.98),
          rgb(0.98, 0.57, 0.24),
        ],
        minBackdrop: 0.48,
        backdropColor: rgb(0.05, 0.06, 0.11),
      };
    case 'birthday_cake':
      return {
        shape: 'ember',
        spawn: 'fountain',
        hold: 'heatRise',
        disperse: 'popBurst',
        additive: true,
        colors: [rgb(1, 0.85, 0.35), rgb(1, 0.52, 0.28), rgb(1, 0.45, 0.68), rgb(0.42, 0.86, 1)],
        minBackdrop: 0.54,
        backdropColor: rgb(0.08, 0.04, 0.12),
      };
    case 'popcorn_pop':
    case 'pizza_party':
      return {
        shape: 'confetti',
        spawn: 'fountain',
        hold: 'gentleBob',
        disperse: 'popBurst',
        additive: false,
        colors: [rgb(1, 0.88, 0.36), rgb(0.98, 0.42, 0.22), rgb(1, 0.96, 0.76), rgb(0.96, 0.64, 0.18)],
        minBackdrop: 0.48,
        backdropColor: rgb(0.09, 0.05, 0.03),
      };
    case 'lol':
    case 'silly_honk':
    case 'facepalm':
    case 'drumroll':
    case 'pinata':
    case 'chefs_kiss':
      return {
        shape: 'confetti',
        spawn: 'popIn',
        hold: 'gentleBob',
        disperse: 'popBurst',
        additive: false,
        colors: [rgb(1, 0.36, 0.48), rgb(1, 0.82, 0.16), rgb(0.24, 0.78, 0.98), rgb(0.68, 0.48, 0.98)],
        minBackdrop: 0.5,
        backdropColor: rgb(0.05, 0.06, 0.12),
      };
    case 'balloons':
      return {
        shape: 'balloon',
        spawn: 'bottom',
        hold: 'gentleBob',
        disperse: 'floatUp',
        additive: false,
        colors: [
          rgb(1, 0.36, 0.56),
          rgb(1, 0.62, 0.11),
          rgb(0.18, 0.77, 0.71),
          rgb(0.61, 0.36, 0.9),
          rgb(0.22, 0.74, 0.97),
          rgb(0.98, 0.8, 0.08),
        ],
        minBackdrop: 0.44,
        backdropColor: rgb(0.05, 0.06, 0.13),
      };
    // Love & warmth
    case 'heart':
    case 'heart_rain':
    case 'heartbeat':
    case 'blush':
      return {
        shape: 'heart',
        spawn: 'swirl',
        hold: 'heartbeat',
        disperse: 'floatUp',
        additive: false,
        colors: [rgb(1, 0.18, 0.39), rgb(1, 0.42, 0.62), rgb(1, 0.62, 0.73), rgb(0.96, 0.25, 0.37)],
        minBackdrop: 0.52,
        backdropColor: rgb(0.11, 0.03, 0.07),
      };
    case 'hug':
    case 'love_lock':
    case 'cuddle_bear':
      return {
        shape: 'heart',
        spawn: 'sidesMeet',
        hold: 'heartbeat',
        disperse: 'floatUp',
        additive: false,
        colors: [rgb(1, 0.42, 0.52), rgb(1, 0.68, 0.42), rgb(1, 0.76, 0.8), rgb(0.96, 0.34, 0.46)],
        minBackdrop: 0.5,
        backdropColor: rgb(0.11, 0.04, 0.06),
      };
    case 'flying_kisses':
    case 'love_letter':
    case 'starry_kiss':
    case 'forever_infinity':
      return {
        shape: 'heart',
        spawn: 'swirl',
        hold: 'shimmer',
        disperse: 'floatUp',
        additive: false,
        colors: [rgb(1, 0.26, 0.52), rgb(1, 0.58, 0.76), rgb(1, 0.84, 0.46), WHITE],
        minBackdrop: 0.54,
        backdropColor: rgb(0.1, 0.03, 0.08),
      };
    case 'cupid_arrow':
    case 'red_thread':
      return {
        shape: 'heart',
        spawn: 'sidesMeet',
        hold: 'wave',
        disperse: 'wander',
        additive: false,
        colors: [rgb(0.96, 0.14, 0.3), rgb(1, 0.42, 0.56), rgb(1, 0.76, 0.82), rgb(1, 0.84, 0.4)],
        minBackdrop: 0.52,
        backdropColor: rgb(0.11, 0.02, 0.05),
      };
    // Petals & botanicals
    case 'cherry_blossom':
    case 'sakura_night':
      return {
        shape: 'petal',
        spawn: 'windLeft',
        hold: 'gentleBob',
        disperse: 'windRight',
        additive: false,
        colors: [rgb(1, 0.72, 0.84), rgb(1, 0.56, 0.72), rgb(1, 0.84, 0.91), rgb(1, 0.94, 0.96)],
        minBackdrop: 0.5,
        backdropColor: rgb(0.09, 0.04, 0.09),
      };
    case 'flower_bouquet':
    case 'tropical_bloom':
    case 'zen_lotus':
    case 'wedding_bells':
    case 'housewarming':
      return {
        shape: 'petal',
        spawn: 'bottom',
        hold: 'gentleBob',
        disperse: 'floatUp',
        additive: false,
        colors: [rgb(1, 0.62, 0.78), rgb(1, 0.84, 0.42), rgb(0.62, 0.9, 0.74), rgb(1, 0.94, 0.96)],
        minBackdrop: 0.48,
        backdropColor: rgb(0.08, 0.05, 0.08),
      };
    case 'rose_petals':
      return {
        shape: 'petal',
        spawn: 'top',
        hold: 'gentleBob',
        disperse: 'flutterDown',
        additive: false,
        colors: [rgb(0.86, 0.11, 0.25), rgb(0.95, 0.24, 0.37), rgb(0.72, 0.08, 0.2), rgb(1, 0.45, 0.55)],
        minBackdrop: 0.52,
        backdropColor: rgb(0.1, 0.02, 0.05),
      };
    case 'autumn_leaves':
      return {
        shape: 'leaf',
        spawn: 'windLeft',
        hold: 'gentleBob',
        disperse: 'flutterDown',
        additive: false,
        colors: [rgb(0.92, 0.42, 0.12), rgb(0.84, 0.24, 0.14), rgb(0.96, 0.68, 0.14), rgb(0.76, 0.32, 0.1)],
        minBackdrop: 0.48,
        backdropColor: rgb(0.09, 0.05, 0.03),
      };
    case 'lucky_clovers':
    case 'spring_sprout':
      return {
        shape: 'leaf',
        spawn: 'top',
        hold: 'gentleBob',
        disperse: 'flutterDown',
        additive: false,
        colors: [rgb(0.16, 0.78, 0.38), rgb(0.38, 0.9, 0.52), rgb(0.72, 0.96, 0.48), rgb(0.1, 0.62, 0.28)],
        minBackdrop: 0.5,
        backdropColor: rgb(0.03, 0.09, 0.05),
      };
    // Snow, ice & crystals
    case 'snow':
    case 'alpine_gust':
      return {
        shape: 'flake',
        spawn: 'top',
        hold: 'freezeLock',
        disperse: 'waveWash',
        additive: false,
        colors: [WHITE, rgb(0.88, 0.95, 1), rgb(0.73, 0.9, 0.99)],
        minBackdrop: 0.56,
        backdropColor: rgb(0.04, 0.08, 0.16),
      };
    case 'freeze':
    case 'brain_freeze':
      return {
        shape: 'crystal',
        spawn: 'edgeFreeze',
        hold: 'freezeLock',
        disperse: 'shatter',
        additive: false,
        colors: [rgb(0.68, 0.94, 1), rgb(0.42, 0.82, 1), WHITE, rgb(0.82, 0.96, 1)],
        minBackdrop: 0.58,
        backdropColor: rgb(0.03, 0.08, 0.18),
      };
    case 'shield_up':
      return {
        shape: 'crystal',
        spawn: 'edgeFreeze',
        hold: 'freezeLock',
        disperse: 'shatter',
        additive: true,
        colors: [rgb(0.28, 0.78, 1), rgb(0.46, 0.92, 1), rgb(0.36, 0.56, 1), WHITE],
        minBackdrop: 0.6,
        backdropColor: rgb(0.02, 0.06, 0.14),
      };
    case 'crown_royalty':
    case 'ring_sparkle':
      return {
        shape: 'crystal',
        spawn: 'beamDown',
        hold: 'shimmer',
        disperse: 'wander',
        additive: true,
        colors: [WHITE, rgb(1, 0.88, 0.44), rgb(0.8, 0.94, 1), rgb(1, 0.78, 0.88)],
        minBackdrop: 0.6,
        backdropColor: rgb(0.04, 0.04, 0.12),
      };
    case 'crystal_aura':
    case 'prism_beam':
    case 'magic_wand':
    case 'spellbook':
      return {
        shape: 'crystal',
        spawn: 'vortexIn',
        hold: 'shimmer',
        disperse: 'wander',
        additive: true,
        colors: [rgb(0.68, 0.46, 1), rgb(0.36, 0.88, 1), rgb(1, 0.48, 0.86), WHITE],
        minBackdrop: 0.64,
        backdropColor: rgb(0.04, 0.03, 0.12),
      };
    // Water, bubbles & waves
    case 'love_bubbles':
    case 'bubble_tea':
      return {
        shape: 'bubble',
        spawn: 'bottom',
        hold: 'gentleBob',
        disperse: 'popBurst',
        additive: false,
        colors: [rgb(1, 0.64, 0.82), rgb(0.74, 0.92, 1), rgb(0.92, 0.78, 0.58), WHITE],
        minBackdrop: 0.5,
        backdropColor: rgb(0.06, 0.06, 0.12),
      };
    case 'ocean_wave':
    case 'jellyfish':
    case 'coral_reef':
      return {
        shape: 'bubble',
        spawn: 'windLeft',
        hold: 'wave',
        disperse: 'waveWash',
        additive: false,
        colors: [rgb(0.24, 0.84, 0.98), rgb(0.48, 0.96, 0.92), rgb(0.66, 0.62, 1), WHITE],
        minBackdrop: 0.54,
        backdropColor: rgb(0.02, 0.07, 0.15),
      };
    case 'rain':
      return {
        shape: 'drop',
        spawn: 'matrixDrop',
        hold: 'wave',
        disperse: 'gravity',
        additive: false,
        colors: [rgb(0.68, 0.85, 0.98), rgb(0.52, 0.74, 0.95), WHITE],
        minBackdrop: 0.54,
        backdropColor: rgb(0.04, 0.07, 0.13),
      };
    // Winged creatures & flight
    case 'butterflies':
      return {
        shape: 'butterfly',
        spawn: 'bottom',
        hold: 'gentleBob',
        disperse: 'floatUp',
        additive: false,
        colors: [rgb(0.98, 0.68, 0.24), rgb(0.65, 0.55, 0.98), rgb(0.22, 0.78, 0.94), rgb(0.98, 0.46, 0.72)],
        minBackdrop: 0.48,
        backdropColor: rgb(0.04, 0.07, 0.1),
      };
    case 'spooky_bats':
      return {
        shape: 'wing',
        spawn: 'edgeFreeze',
        hold: 'vortexHum',
        disperse: 'wander',
        additive: false,
        colors: [rgb(0.68, 0.42, 0.98), rgb(0.96, 0.54, 0.18), rgb(0.46, 0.28, 0.78), rgb(0.86, 0.78, 1)],
        minBackdrop: 0.64,
        backdropColor: rgb(0.05, 0.02, 0.09),
      };
    case 'duck_parade':
      return {
        shape: 'wing',
        spawn: 'popIn',
        hold: 'wave',
        disperse: 'waveWash',
        additive: false,
        colors: [rgb(1, 0.84, 0.22), rgb(1, 0.62, 0.18), rgb(0.42, 0.84, 0.98), WHITE],
        minBackdrop: 0.48,
        backdropColor: rgb(0.04, 0.09, 0.14),
      };
    // Stars, night & warm encouragement
    case 'star_shower':
    case 'sparkles':
    case 'good_night':
    case 'full_moon':
      return {
        shape: 'star',
        spawn: 'swirl',
        hold: 'shimmer',
        disperse: 'wander',
        additive: true,
        colors: [rgb(1, 0.9, 0.48), rgb(1, 0.78, 0.22), WHITE, rgb(0.76, 0.88, 1)],
        minBackdrop: 0.62,
        backdropColor: rgb(0.03, 0.04, 0.12),
      };
    case 'thank_you':
    case 'you_got_this':
    case 'new_journey':
    case 'slow_dance':
    case 'get_well_soon':
      return {
        shape: 'star',
        spawn: 'swirl',
        hold: 'gentleBob',
        disperse: 'floatUp',
        additive: true,
        colors: [rgb(1, 0.86, 0.48), rgb(0.56, 0.9, 0.82), rgb(1, 0.68, 0.78), WHITE],
        minBackdrop: 0.56,
        backdropColor: rgb(0.04, 0.05, 0.11),
      };
    case 'sunshine':
    case 'spotlight':
      return {
        shape: 'spark',
        spawn: 'beamDown',
        hold: 'shimmer',
        disperse: 'wander',
        additive: true,
        colors: [rgb(1, 0.88, 0.36), rgb(1, 0.74, 0.18), rgb(1, 0.96, 0.76), WHITE],
        minBackdrop: 0.56,
        backdropColor: rgb(0.08, 0.06, 0.02),
      };
    // Fireflies & warm lanterns
    case 'fireflies':
    case 'holiday_lights':
    case 'sunset_glow':
      return {
        shape: 'firefly',
        spawn: 'random',
        hold: 'shimmer',
        disperse: 'wander',
        additive: true,
        colors: [rgb(0.99, 0.94, 0.54), rgb(0.98, 0.76, 0.24), rgb(1, 0.48, 0.3), rgb(0.75, 0.95, 0.46)],
        minBackdrop: 0.64,
        backdropColor: rgb(0.03, 0.05, 0.08),
      };
    case 'sky_lanterns':
    case 'diwali_lamps':
      return {
        shape: 'ember',
        spawn: 'bottom',
        hold: 'heatRise',
        disperse: 'emberAscend',
        additive: true,
        colors: [rgb(1, 0.76, 0.26), rgb(1, 0.52, 0.18), rgb(1, 0.9, 0.54), WHITE],
        minBackdrop: 0.62,
        backdropColor: rgb(0.05, 0.04, 0.1),
      };
    // Fire, embers & volcanic eruption
    case 'fired_up':
    case 'campfire':
    case 'volcano':
    case 'phoenix':
    case 'rocket_launch':
      return {
        shape: 'ember',
        spawn: 'fountain',
        hold: 'heatRise',
        disperse: 'emberAscend',
        additive: true,
        colors: [rgb(1, 0.34, 0.14), rgb(1, 0.62, 0.12), rgb(1, 0.88, 0.34), WHITE],
        minBackdrop: 0.6,
        backdropColor: rgb(0.1, 0.03, 0.02),
      };
    case 'dragon_flight':
      return {
        shape: 'ember',
        spawn: 'vortexIn',
        hold: 'vortexHum',
        disperse: 'emberAscend',
        additive: true,
        colors: [rgb(1, 0.26, 0.18), rgb(1, 0.76, 0.2), rgb(1, 0.92, 0.5), WHITE],
        minBackdrop: 0.62,
        backdropColor: rgb(0.09, 0.02, 0.03),
      };
    // Steam, mist & breeze
    case 'cozy_steam':
    case 'warm_bowl':
    case 'steam_puff':
    case 'sleepy_zzz':
      return {
        shape: 'wisp',
        spawn: 'bottom',
        hold: 'heatRise',
        disperse: 'steamDissipate',
        additive: false,
        colors: [rgb(1, 0.94, 0.86), rgb(0.96, 0.84, 0.7), rgb(0.88, 0.84, 0.96), WHITE],
        minBackdrop: 0.52,
        backdropColor: rgb(0.07, 0.05, 0.06),
      };
    case 'dandelion_wishes':
    case 'wind_gust':
      return {
        shape: 'wisp',
        spawn: 'windLeft',
        hold: 'wave',
        disperse: 'waveWash',
        additive: false,
        colors: [WHITE, rgb(0.86, 0.95, 1), rgb(0.95, 0.98, 0.86)],
        minBackdrop: 0.5,
        backdropColor: rgb(0.04, 0.08, 0.12),
      };
    case 'ghost_boo':
    case 'ninja_vanish':
      return {
        shape: 'wisp',
        spawn: 'edgeFreeze',
        hold: 'vortexHum',
        disperse: 'steamDissipate',
        additive: false,
        colors: [rgb(0.82, 0.86, 1), rgb(0.62, 0.54, 0.96), WHITE, rgb(0.46, 0.86, 0.92)],
        minBackdrop: 0.62,
        backdropColor: rgb(0.04, 0.03, 0.09),
      };
    // Impacts & collisions
    case 'boom':
    case 'mind_blown':
    case 'mic_drop':
      return {
        shape: 'spark',
        spawn: 'burst',
        hold: 'glitchJitter',
        disperse: 'shatter',
        additive: true,
        colors: [rgb(1, 0.42, 0.16), rgb(1, 0.84, 0.24), rgb(1, 0.26, 0.42), WHITE],
        minBackdrop: 0.6,
        backdropColor: rgb(0.09, 0.03, 0.04),
      };
    case 'slap':
    case 'high_five':
    case 'fist_bump':
    case 'ribbon_cut':
      return {
        shape: 'spark',
        spawn: 'sidesMeet',
        hold: 'shimmer',
        disperse: 'shatter',
        additive: true,
        colors: [rgb(1, 0.82, 0.28), rgb(1, 0.44, 0.34), rgb(0.42, 0.86, 1), WHITE],
        minBackdrop: 0.56,
        backdropColor: rgb(0.07, 0.04, 0.08),
      };
    // Electric, digital & neon
    case 'lightning':
      return {
        shape: 'spark',
        spawn: 'beamDown',
        hold: 'glitchJitter',
        disperse: 'glitchOut',
        additive: true,
        colors: [rgb(0.56, 0.86, 1), rgb(0.72, 0.54, 1), WHITE],
        minBackdrop: 0.66,
        backdropColor: rgb(0.02, 0.04, 0.12),
      };
    case 'red_alert':
      return {
        shape: 'pixel',
        spawn: 'beamDown',
        hold: 'glitchJitter',
        disperse: 'glitchOut',
        additive: true,
        colors: [rgb(1, 0.18, 0.22), rgb(1, 0.48, 0.16), rgb(1, 0.84, 0.26), WHITE],
        minBackdrop: 0.64,
        backdropColor: rgb(0.14, 0.02, 0.02),
      };
    case 'glitch_rain':
    case 'level_up':
      return {
        shape: 'pixel',
        spawn: 'matrixDrop',
        hold: 'glitchJitter',
        disperse: 'glitchOut',
        additive: true,
        colors: [rgb(0.16, 0.96, 0.56), rgb(0.28, 0.86, 1), rgb(0.96, 0.32, 0.84), WHITE],
        minBackdrop: 0.66,
        backdropColor: rgb(0.02, 0.06, 0.05),
      };
    case 'ufo_beam':
      return {
        shape: 'pixel',
        spawn: 'beamDown',
        hold: 'glitchJitter',
        disperse: 'glitchOut',
        additive: true,
        colors: [rgb(0.24, 0.98, 0.68), rgb(0.42, 0.92, 1), rgb(0.76, 1, 0.52), WHITE],
        minBackdrop: 0.66,
        backdropColor: rgb(0.02, 0.07, 0.08),
      };
    case 'disco_ball':
    case 'music_vibe':
      return {
        shape: 'pixel',
        spawn: 'burst',
        hold: 'wave',
        disperse: 'glitchOut',
        additive: true,
        colors: [rgb(1, 0.28, 0.76), rgb(0.24, 0.88, 1), rgb(1, 0.86, 0.24), rgb(0.68, 0.4, 1)],
        minBackdrop: 0.64,
        backdropColor: rgb(0.04, 0.02, 0.12),
      };
    // Cosmic vortices & singularities
    case 'black_hole':
    case 'portal':
    case 'time_warp':
    case 'solar_eclipse':
      return {
        shape: 'spark',
        spawn: 'vortexIn',
        hold: 'vortexHum',
        disperse: 'implode',
        additive: true,
        colors: [rgb(0.68, 0.36, 1), rgb(0.28, 0.84, 1), rgb(1, 0.64, 0.26), WHITE],
        minBackdrop: 0.68,
        backdropColor: rgb(0.02, 0.01, 0.07),
      };
    // Aurora, rainbow & energy waves
    case 'aurora':
    case 'rainbow':
    case 'recharge':
      return {
        shape: 'firefly',
        spawn: 'windLeft',
        hold: 'wave',
        disperse: 'waveWash',
        additive: true,
        colors: [rgb(0.2, 0.92, 0.72), rgb(0.34, 0.78, 0.98), rgb(0.68, 0.48, 0.98), rgb(0.98, 0.84, 0.32)],
        minBackdrop: 0.64,
        backdropColor: rgb(0.02, 0.05, 0.1),
      };
    default:
      return null;
  }
}

function wrapTextLines(
  ctx: CanvasRenderingContext2D,
  text: string,
  maxWidth: number,
  maxLines: number,
): string[] {
  const lines: string[] = [];
  const paragraphs = text.split(/\r?\n/);
  for (const para of paragraphs) {
    if (lines.length >= maxLines) break;
    let current = '';
    // Split on spaces while preserving CJK/long words by falling back to character wrapping.
    const tokens = para.match(/\S+\s*/g) ?? [para];
    for (const token of tokens) {
      if (lines.length >= maxLines) break;
      const candidate = current + token;
      if (ctx.measureText(candidate.trimEnd()).width <= maxWidth) {
        current = candidate;
      } else if (current.length > 0) {
        lines.push(current.trimEnd());
        current = '';
        if (lines.length >= maxLines) break;
        if (ctx.measureText(token.trimEnd()).width <= maxWidth) {
          current = token;
        } else {
          for (const ch of Array.from(token)) {
            if (ctx.measureText(current + ch).width > maxWidth && current.length > 0) {
              lines.push(current);
              current = ch;
              if (lines.length >= maxLines) break;
            } else {
              current += ch;
            }
          }
        }
      } else {
        for (const ch of Array.from(token)) {
          if (ctx.measureText(current + ch).width > maxWidth && current.length > 0) {
            lines.push(current);
            current = ch;
            if (lines.length >= maxLines) break;
          } else {
            current += ch;
          }
        }
      }
    }
    if (current.trimEnd().length > 0 && lines.length < maxLines) {
      lines.push(current.trimEnd());
    }
  }
  return lines;
}

export function sampleTextPoints(
  message: string,
  canvasWidth: number,
  canvasHeight: number,
  shape: TextShape,
  seed: bigint,
  intensity: EffectPlayerIntensity,
  density: number,
): Point[] {
  const trimmed = message.trim();
  if (!trimmed || typeof document === 'undefined') return [];

  const isCompactPreview = canvasHeight < 360;
  const bitmapWidth = 360;
  const bitmapHeight = isCompactPreview ? 190 : 240;

  const canvas = document.createElement('canvas');
  canvas.width = bitmapWidth;
  canvas.height = bitmapHeight;
  const ctx = canvas.getContext('2d', { willReadFrequently: true });
  if (!ctx) return [];

  ctx.clearRect(0, 0, bitmapWidth, bitmapHeight);

  const maxTextWidth = bitmapWidth - 28;
  const maxTextHeight = bitmapHeight - 24;
  const charCount = Array.from(trimmed).length;
  let fontSize = charCount <= 5 ? 78 : charCount <= 12 ? 58 : charCount <= 20 ? 46 : 38;
  let lines: string[] = [];
  let lineHeight = fontSize * 1.24;

  while (fontSize >= 22) {
    ctx.font = `400 ${fontSize}px -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, sans-serif`;
    const wrapped = wrapTextLines(ctx, trimmed, maxTextWidth, isCompactPreview ? 2 : 3);
    const widest = wrapped.reduce((m, l) => Math.max(m, ctx.measureText(l).width), 0);
    lineHeight = fontSize * 1.24;
    const totalHeight = wrapped.length * lineHeight;
    lines = wrapped;
    if (widest <= maxTextWidth && totalHeight <= maxTextHeight) {
      break;
    }
    fontSize -= 3;
  }

  if (lines.length === 0) return [];

  ctx.fillStyle = '#ffffff';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  const totalBlockHeight = lines.length * lineHeight;
  const startY = bitmapHeight * 0.5 - totalBlockHeight * 0.5 + lineHeight * 0.5;
  for (let i = 0; i < lines.length; i++) {
    ctx.fillText(lines[i]!, bitmapWidth * 0.5, startY + i * lineHeight);
  }

  const imageData = ctx.getImageData(0, 0, bitmapWidth, bitmapHeight).data;

  const intensityMultiplier = intensity === 'subtle' ? 0.8 : intensity === 'epic' ? 1.2 : 1.0;
  const baseCap =
    shape === 'balloon'
      ? 320
      : shape === 'butterfly' || shape === 'wing'
        ? 240
        : shape === 'heart' ||
            shape === 'petal' ||
            shape === 'leaf' ||
            shape === 'bubble' ||
            shape === 'wisp' ||
            shape === 'coin'
          ? 460
          : shape === 'confetti' || shape === 'crystal'
            ? 520
            : 640;
  const cap = Math.max(
    60,
    Math.trunc(baseCap * intensityMultiplier * Math.max(0.45, Math.min(1, density))),
  );

  let litCount = 0;
  for (let i = 3; i < imageData.length; i += 4) {
    if (imageData[i]! > 130) litCount++;
  }
  if (litCount === 0) return [];

  const minStride =
    shape === 'balloon'
      ? 4
      : shape === 'heart' ||
          shape === 'petal' ||
          shape === 'leaf' ||
          shape === 'butterfly' ||
          shape === 'wing' ||
          shape === 'wisp'
        ? 3
        : 2;
  const idealStride = Math.ceil(Math.sqrt(litCount / cap));
  const step = Math.max(minStride, idealStride);

  const scale = Math.min(
    (canvasWidth * 0.92) / bitmapWidth,
    (canvasHeight * (isCompactPreview ? 0.74 : 0.46)) / bitmapHeight,
  );
  const offsetX = (canvasWidth - bitmapWidth * scale) * 0.5;
  const offsetY = canvasHeight * (isCompactPreview ? 0.44 : 0.43) - bitmapHeight * scale * 0.5;

  const points: Point[] = [];
  for (let row = 0; row < bitmapHeight; row += step) {
    const rowOffset = row * bitmapWidth * 4;
    for (let col = 0; col < bitmapWidth; col += step) {
      if (imageData[rowOffset + col * 4 + 3]! > 130) {
        points.push({ x: offsetX + col * scale, y: offsetY + row * scale });
      }
    }
  }

  if (points.length > cap) {
    const rng = new SplitMix(seed);
    for (let index = points.length - 1; index >= 1; index--) {
      const swap = Number(rng.next() % BigInt(index + 1));
      const tmp = points[index]!;
      points[index] = points[swap]!;
      points[swap] = tmp;
    }
    points.length = cap;
  }
  return points;
}

export function buildTextFormation(params: {
  message: string;
  effect: string;
  seed: bigint;
  width: number;
  height: number;
  intensity: EffectPlayerIntensity;
  density: number;
}): TextFormationResult {
  const { message, effect, seed, width, height, intensity, density } = params;
  const profile = textFormationProfile(effect);
  if (width < 60 || height < 60) {
    return {
      particles: [],
      additive: profile.additive,
      minBackdrop: 0,
      backdropColor: profile.backdropColor,
    };
  }

  const targetPoints = sampleTextPoints(
    message,
    width,
    height,
    profile.shape,
    seed ^ 0x517c_c1b7_2722_0a95n,
    intensity,
    density,
  );
  if (targetPoints.length === 0) {
    return {
      particles: [],
      additive: profile.additive,
      minBackdrop: 0,
      backdropColor: profile.backdropColor,
    };
  }

  const rng = new SplitMix(seed ^ 0xa5a5_5a5a_1234_5678n);
  const scale = Math.min(width / 390, height / 760);
  const sizeScale = Math.max(0.55, Math.min(1.15, scale));

  let minX = Infinity;
  let maxX = -Infinity;
  let minY = Infinity;
  let maxY = -Infinity;
  for (const pt of targetPoints) {
    if (pt.x < minX) minX = pt.x;
    if (pt.x > maxX) maxX = pt.x;
    if (pt.y < minY) minY = pt.y;
    if (pt.y > maxY) maxY = pt.y;
  }
  const spanX = Math.max(1, maxX - minX);
  const textCenter: Point = { x: (minX + maxX) * 0.5, y: (minY + maxY) * 0.5 };

  const assembleDuration =
    profile.spawn === 'burst'
      ? 0.72
      : profile.spawn === 'popIn'
        ? 0.52
        : profile.spawn === 'vortexIn' || profile.spawn === 'sidesMeet'
          ? 0.88
          : 0.82;
  const holdEnd = 3.35;
  const disperseDuration = 1.25;
  const totalLife = holdEnd + disperseDuration;

  const burstCenters: Point[] = [
    { x: width * 0.28, y: height * 0.44 },
    { x: width * 0.5, y: height * 0.42 },
    { x: width * 0.72, y: height * 0.45 },
  ];

  const particles: TextParticle[] = [];
  for (const point of targetPoints) {
    const color = rng.pick(profile.colors);
    let origin: Point;
    switch (profile.spawn) {
      case 'burst': {
        const bucket = Math.min(2, Math.max(0, Math.trunc(((point.x - minX) / spanX) * 3)));
        const center = burstCenters[bucket]!;
        origin = { x: center.x + rng.range(-18, 18), y: center.y + rng.range(-18, 18) };
        break;
      }
      case 'bottom':
        origin = { x: point.x + rng.range(-90, 90), y: height + rng.range(24, 150) };
        break;
      case 'corners': {
        const fromLeft = rng.unit() < 0.5;
        origin = { x: fromLeft ? 16 : width - 16, y: height - 20 };
        break;
      }
      case 'swirl': {
        const angle = rng.range(0, Math.PI * 2);
        const radius = Math.max(width, height) * 0.55 + rng.range(0, 90);
        origin = { x: width * 0.5 + Math.cos(angle) * radius, y: height * 0.45 + Math.sin(angle) * radius };
        break;
      }
      case 'windLeft':
        origin = { x: -rng.range(30, 140), y: point.y + rng.range(-120, 120) };
        break;
      case 'top':
        origin = { x: point.x + rng.range(-100, 100), y: -rng.range(24, 150) };
        break;
      case 'random':
        origin = { x: rng.range(0, width), y: rng.range(0, height) };
        break;
      case 'fountain':
        origin = { x: width * 0.5 + rng.range(-28, 28), y: height + rng.range(12, 64) };
        break;
      case 'sidesMeet': {
        const fromLeft = point.x < textCenter.x;
        origin = {
          x: fromLeft ? -rng.range(28, 120) : width + rng.range(28, 120),
          y: point.y + rng.range(-36, 36),
        };
        break;
      }
      case 'vortexIn': {
        const angle = Math.atan2(point.y - textCenter.y, point.x - textCenter.x);
        const radius = Math.max(width, height) * 0.52 + rng.range(20, 110);
        origin = {
          x: textCenter.x + Math.cos(angle) * radius,
          y: textCenter.y + Math.sin(angle) * radius,
        };
        break;
      }
      case 'beamDown':
        origin = { x: width * 0.5 + rng.range(-26, 26), y: -rng.range(24, 130) };
        break;
      case 'matrixDrop': {
        const col = Math.floor(point.x / 14) * 14 + 7;
        origin = { x: col, y: -rng.range(20, 170) };
        break;
      }
      case 'edgeFreeze': {
        const dLeft = point.x;
        const dRight = width - point.x;
        const dTop = point.y;
        const dBottom = height - point.y;
        const m = Math.min(dLeft, dRight, dTop, dBottom);
        if (m === dLeft) {
          origin = { x: -rng.range(16, 60), y: point.y + rng.range(-28, 28) };
        } else if (m === dRight) {
          origin = { x: width + rng.range(16, 60), y: point.y + rng.range(-28, 28) };
        } else if (m === dTop) {
          origin = { x: point.x + rng.range(-28, 28), y: -rng.range(16, 60) };
        } else {
          origin = { x: point.x + rng.range(-28, 28), y: height + rng.range(16, 60) };
        }
        break;
      }
      case 'popIn':
        origin = { x: point.x + rng.range(-18, 18), y: point.y + rng.range(-18, 18) };
        break;
    }

    const delay =
      profile.spawn === 'burst'
        ? rng.range(0.26, 0.44)
        : profile.spawn === 'matrixDrop'
          ? 0.04 + ((point.x - minX) / spanX) * 0.22 + rng.range(0, 0.14)
          : profile.spawn === 'popIn'
            ? 0.06 + ((point.x - minX) / spanX) * 0.24 + rng.range(0, 0.08)
            : rng.range(0.06, 0.34);

    let baseSize: number;
    switch (profile.shape) {
      case 'balloon':
        baseSize = rng.range(5.2, 7.6) * sizeScale;
        break;
      case 'heart':
        baseSize = rng.range(3.8, 5.8) * sizeScale;
        break;
      case 'petal':
      case 'leaf':
        baseSize = rng.range(3.6, 5.6) * sizeScale;
        break;
      case 'confetti':
        baseSize = rng.range(3.0, 4.8) * sizeScale;
        break;
      case 'flake':
        baseSize = rng.range(2.8, 4.4) * sizeScale;
        break;
      case 'star':
        baseSize = rng.range(3.2, 5.2) * sizeScale;
        break;
      case 'bubble':
        baseSize = rng.range(3.4, 5.4) * sizeScale;
        break;
      case 'butterfly':
        baseSize = rng.range(3.8, 5.8) * sizeScale;
        break;
      case 'firefly':
        baseSize = rng.range(2.0, 3.4) * sizeScale;
        break;
      case 'drop':
        baseSize = rng.range(1.6, 2.6) * sizeScale;
        break;
      case 'spark':
        baseSize = rng.range(1.7, 2.9) * sizeScale;
        break;
      case 'crystal':
        baseSize = rng.range(3.0, 4.8) * sizeScale;
        break;
      case 'pixel':
        baseSize = rng.range(2.6, 4.0) * sizeScale;
        break;
      case 'ember':
        baseSize = rng.range(2.0, 3.4) * sizeScale;
        break;
      case 'wisp':
        baseSize = rng.range(3.2, 5.2) * sizeScale;
        break;
      case 'coin':
        baseSize = rng.range(3.2, 5.0) * sizeScale;
        break;
      case 'wing':
        baseSize = rng.range(3.4, 5.4) * sizeScale;
        break;
    }

    const outDx = point.x - textCenter.x;
    const outDy = point.y - textCenter.y;
    const outLen = Math.max(1, Math.hypot(outDx, outDy));
    let disperseVelocity: { dx: number; dy: number };
    switch (profile.disperse) {
      case 'gravity':
        disperseVelocity = { dx: rng.range(-65, 65), dy: rng.range(-80, -15) };
        break;
      case 'floatUp':
        disperseVelocity = { dx: rng.range(-28, 28), dy: -rng.range(115, 220) };
        break;
      case 'windRight':
        disperseVelocity = { dx: rng.range(140, 260), dy: rng.range(-45, 45) };
        break;
      case 'flutterDown':
        disperseVelocity = { dx: rng.range(-60, 60), dy: rng.range(20, 70) };
        break;
      case 'crackle':
        disperseVelocity = { dx: rng.range(-160, 160), dy: rng.range(-150, 90) };
        break;
      case 'wander': {
        const angle = rng.range(0, Math.PI * 2);
        const speed = rng.range(70, 150);
        disperseVelocity = { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 35 };
        break;
      }
      case 'implode':
        disperseVelocity = { dx: 0, dy: 0 };
        break;
      case 'shatter': {
        const speed = rng.range(130, 260);
        disperseVelocity = {
          dx: (outDx / outLen) * speed + rng.range(-35, 35),
          dy: (outDy / outLen) * speed - rng.range(30, 90),
        };
        break;
      }
      case 'steamDissipate':
        disperseVelocity = { dx: rng.range(-24, 24), dy: -rng.range(75, 145) };
        break;
      case 'waveWash':
        disperseVelocity = { dx: rng.range(150, 260), dy: -rng.range(30, 85) };
        break;
      case 'glitchOut': {
        const dir = rng.unit() < 0.5 ? -1 : 1;
        disperseVelocity = { dx: dir * rng.range(140, 290), dy: rng.range(-18, 18) };
        break;
      }
      case 'popBurst': {
        const speed = rng.range(90, 210);
        disperseVelocity = {
          dx: (outDx / outLen) * speed + rng.range(-30, 30),
          dy: (outDy / outLen) * speed + rng.range(-30, 30),
        };
        break;
      }
      case 'emberAscend':
        disperseVelocity = { dx: rng.range(-36, 36), dy: -rng.range(80, 160) };
        break;
    }

    const arcHeight =
      profile.spawn === 'corners'
        ? rng.range(65, 115) * sizeScale
        : profile.spawn === 'fountain'
          ? rng.range(40, 90) * sizeScale
          : 0;

    particles.push({
      shape: profile.shape,
      spawn: profile.spawn,
      hold: profile.hold,
      disperse: profile.disperse,
      color,
      origin,
      target: { x: point.x + rng.range(-0.35, 0.35), y: point.y + rng.range(-0.35, 0.35) },
      center: textCenter,
      delay,
      assembleDuration,
      holdEnd,
      life: Math.max(0.8, totalLife - delay),
      size: baseSize,
      arcHeight,
      phase: rng.range(0, Math.PI * 2),
      spin: rng.range(-4.5, 4.5),
      twinkleRate: rng.range(9, 20),
      disperseVelocity,
    });
  }

  return {
    particles,
    additive: profile.additive,
    minBackdrop: profile.minBackdrop,
    backdropColor: profile.backdropColor,
  };
}
