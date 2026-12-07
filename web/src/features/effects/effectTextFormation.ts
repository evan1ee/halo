import {
  rgb,
  white,
  type EffectPlayerIntensity,
  type Point,
  type RGBA,
  type TextDisperse,
  type TextParticle,
  type TextShape,
  type TextSpawn,
} from './effectScript';
import { SplitMix } from './splitMix';

export interface TextFormationProfile {
  shape: TextShape;
  spawn: TextSpawn;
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

export function textFormationProfile(effect: string): TextFormationProfile {
  switch (effect) {
    case 'fireworks':
    case 'comet':
      return {
        shape: 'spark',
        spawn: 'burst',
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
    case 'red_envelopes':
      return {
        shape: 'spark',
        spawn: 'burst',
        disperse: 'crackle',
        additive: true,
        colors: [
          rgb(0.96, 0.25, 0.22),
          rgb(0.99, 0.52, 0.12),
          rgb(0.98, 0.8, 0.08),
          rgb(1, 0.94, 0.58),
        ],
        minBackdrop: 0.58,
        backdropColor: rgb(0.1, 0.02, 0.02),
      };
    case 'celebration':
    case 'birthday_cake':
    case 'silly_honk':
    case 'graduation_caps':
      return {
        shape: 'confetti',
        spawn: 'corners',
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
    case 'balloons':
      return {
        shape: 'balloon',
        spawn: 'bottom',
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
    case 'heart':
    case 'heart_rain':
    case 'heartbeat':
    case 'hug':
    case 'flying_kisses':
    case 'love_letter':
    case 'cupid_arrow':
    case 'blush':
    case 'red_thread':
    case 'love_lock':
    case 'cuddle_bear':
    case 'starry_kiss':
    case 'forever_infinity':
      return {
        shape: 'heart',
        spawn: 'swirl',
        disperse: 'floatUp',
        additive: false,
        colors: [
          rgb(1, 0.18, 0.39),
          rgb(1, 0.42, 0.62),
          rgb(1, 0.62, 0.73),
          rgb(0.96, 0.25, 0.37),
        ],
        minBackdrop: 0.52,
        backdropColor: rgb(0.11, 0.03, 0.07),
      };
    case 'cherry_blossom':
    case 'flower_bouquet':
    case 'tropical_bloom':
    case 'zen_lotus':
    case 'wedding_bells':
    case 'sakura_night':
    case 'housewarming':
      return {
        shape: 'petal',
        spawn: 'windLeft',
        disperse: 'windRight',
        additive: false,
        colors: [
          rgb(1, 0.72, 0.84),
          rgb(1, 0.56, 0.72),
          rgb(1, 0.84, 0.91),
          rgb(1, 0.94, 0.96),
        ],
        minBackdrop: 0.48,
        backdropColor: rgb(0.1, 0.05, 0.09),
      };
    case 'rose_petals':
      return {
        shape: 'petal',
        spawn: 'top',
        disperse: 'flutterDown',
        additive: false,
        colors: [
          rgb(0.86, 0.11, 0.25),
          rgb(0.95, 0.24, 0.37),
          rgb(0.72, 0.08, 0.2),
          rgb(1, 0.45, 0.55),
        ],
        minBackdrop: 0.52,
        backdropColor: rgb(0.1, 0.02, 0.05),
      };
    case 'autumn_leaves':
      return {
        shape: 'leaf',
        spawn: 'windLeft',
        disperse: 'flutterDown',
        additive: false,
        colors: [
          rgb(0.92, 0.42, 0.12),
          rgb(0.84, 0.24, 0.14),
          rgb(0.96, 0.68, 0.14),
          rgb(0.76, 0.32, 0.1),
        ],
        minBackdrop: 0.48,
        backdropColor: rgb(0.09, 0.05, 0.03),
      };
    case 'lucky_clovers':
    case 'make_it_rain':
    case 'spring_sprout':
      return {
        shape: 'leaf',
        spawn: 'top',
        disperse: 'flutterDown',
        additive: false,
        colors: [
          rgb(0.16, 0.78, 0.38),
          rgb(0.38, 0.9, 0.52),
          rgb(1, 0.86, 0.32),
          rgb(0.1, 0.62, 0.28),
        ],
        minBackdrop: 0.5,
        backdropColor: rgb(0.03, 0.09, 0.05),
      };
    case 'snow':
    case 'freeze':
    case 'dandelion_wishes':
    case 'brain_freeze':
    case 'alpine_gust':
      return {
        shape: 'flake',
        spawn: 'top',
        disperse: 'windRight',
        additive: false,
        colors: [WHITE, rgb(0.88, 0.95, 1), rgb(0.73, 0.9, 0.99)],
        minBackdrop: 0.56,
        backdropColor: rgb(0.04, 0.08, 0.16),
      };
    case 'love_bubbles':
    case 'ocean_wave':
    case 'jellyfish':
    case 'bubble_tea':
    case 'coral_reef':
    case 'duck_parade':
      return {
        shape: 'bubble',
        spawn: 'bottom',
        disperse: 'floatUp',
        additive: false,
        colors: [rgb(0.44, 0.88, 0.98), rgb(0.7, 0.94, 1), rgb(1, 0.64, 0.82), WHITE],
        minBackdrop: 0.5,
        backdropColor: rgb(0.04, 0.08, 0.14),
      };
    case 'butterflies':
      return {
        shape: 'butterfly',
        spawn: 'bottom',
        disperse: 'floatUp',
        additive: false,
        colors: [
          rgb(0.98, 0.68, 0.24),
          rgb(0.65, 0.55, 0.98),
          rgb(0.22, 0.78, 0.94),
          rgb(0.98, 0.46, 0.72),
        ],
        minBackdrop: 0.48,
        backdropColor: rgb(0.04, 0.07, 0.1),
      };
    case 'star_shower':
    case 'sparkles':
    case 'good_night':
    case 'victory':
    case 'thank_you':
    case 'you_got_this':
    case 'ring_sparkle':
    case 'magic_wand':
    case 'standing_ovation':
    case 'sleepy_zzz':
    case 'full_moon':
    case 'slow_dance':
    case 'chefs_kiss':
    case 'gold_star':
    case 'time_warp':
    case 'crown_royalty':
    case 'first_place':
    case 'new_journey':
    case 'solar_eclipse':
      return {
        shape: 'star',
        spawn: 'swirl',
        disperse: 'wander',
        additive: true,
        colors: [rgb(1, 0.9, 0.48), rgb(1, 0.78, 0.22), WHITE, rgb(0.76, 0.88, 1)],
        minBackdrop: 0.62,
        backdropColor: rgb(0.03, 0.04, 0.12),
      };
    case 'fireflies':
    case 'sky_lanterns':
    case 'holiday_lights':
    case 'diwali_lamps':
    case 'sunset_glow':
      return {
        shape: 'firefly',
        spawn: 'random',
        disperse: 'wander',
        additive: true,
        colors: [
          rgb(0.99, 0.94, 0.54),
          rgb(0.98, 0.76, 0.24),
          rgb(1, 0.48, 0.3),
          rgb(0.75, 0.95, 0.46),
        ],
        minBackdrop: 0.64,
        backdropColor: rgb(0.03, 0.05, 0.08),
      };
    case 'golden_rain':
    case 'champagne':
    case 'sunshine':
    case 'cozy_steam':
    case 'popcorn_pop':
    case 'cheers':
    case 'warm_bowl':
    case 'fist_bump':
    case 'spotlight':
    case 'pizza_party':
      return {
        shape: 'spark',
        spawn: 'top',
        disperse: 'gravity',
        additive: true,
        colors: [rgb(1, 0.86, 0.38), rgb(0.98, 0.74, 0.16), rgb(1, 0.95, 0.72), WHITE],
        minBackdrop: 0.58,
        backdropColor: rgb(0.07, 0.05, 0.02),
      };
    case 'fired_up':
    case 'boom':
    case 'mind_blown':
    case 'steam_puff':
    case 'spooky_bats':
    case 'volcano':
    case 'phoenix':
    case 'red_alert':
    case 'rocket_launch':
    case 'campfire':
    case 'ribbon_cut':
      return {
        shape: 'spark',
        spawn: 'burst',
        disperse: 'crackle',
        additive: true,
        colors: [rgb(1, 0.34, 0.14), rgb(1, 0.62, 0.12), rgb(1, 0.88, 0.34), WHITE],
        minBackdrop: 0.6,
        backdropColor: rgb(0.1, 0.03, 0.02),
      };
    case 'lightning':
    case 'crystal_aura':
    case 'ghost_boo':
    case 'disco_ball':
    case 'portal':
    case 'music_vibe':
    case 'mic_drop':
    case 'ninja_vanish':
    case 'level_up':
    case 'spellbook':
    case 'black_hole':
    case 'prism_beam':
      return {
        shape: 'spark',
        spawn: 'burst',
        disperse: 'crackle',
        additive: true,
        colors: [rgb(0.66, 0.44, 1), rgb(0.38, 0.86, 1), rgb(1, 0.42, 0.84), WHITE],
        minBackdrop: 0.66,
        backdropColor: rgb(0.03, 0.04, 0.11),
      };
    case 'aurora':
    case 'ufo_beam':
    case 'get_well_soon':
    case 'rainbow':
    case 'recharge':
    case 'glitch_rain':
    case 'dragon_flight':
    case 'shield_up':
      return {
        shape: 'firefly',
        spawn: 'windLeft',
        disperse: 'windRight',
        additive: true,
        colors: [
          rgb(0.2, 0.92, 0.72),
          rgb(0.34, 0.78, 0.98),
          rgb(0.68, 0.48, 0.98),
          rgb(0.98, 0.84, 0.32),
        ],
        minBackdrop: 0.64,
        backdropColor: rgb(0.02, 0.05, 0.1),
      };
    case 'rain':
    case 'wind_gust':
      return {
        shape: 'drop',
        spawn: 'top',
        disperse: 'gravity',
        additive: false,
        colors: [rgb(0.68, 0.85, 0.98), rgb(0.52, 0.74, 0.95), WHITE],
        minBackdrop: 0.54,
        backdropColor: rgb(0.04, 0.07, 0.13),
      };
    default:
      return {
        shape: 'confetti',
        spawn: 'burst',
        disperse: 'flutterDown',
        additive: false,
        colors: [
          rgb(1, 0.38, 0.48),
          rgb(0.98, 0.8, 0.12),
          rgb(0.28, 0.76, 0.98),
          rgb(0.66, 0.54, 0.98),
        ],
        minBackdrop: 0.5,
        backdropColor: rgb(0.05, 0.06, 0.11),
      };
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
      : shape === 'butterfly'
        ? 240
        : shape === 'heart' || shape === 'petal' || shape === 'leaf' || shape === 'bubble'
          ? 460
          : shape === 'confetti'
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
      : shape === 'heart' || shape === 'petal' || shape === 'leaf' || shape === 'butterfly'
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
  for (const pt of targetPoints) {
    if (pt.x < minX) minX = pt.x;
    if (pt.x > maxX) maxX = pt.x;
  }
  const spanX = Math.max(1, maxX - minX);

  const assembleDuration = profile.spawn === 'burst' ? 0.72 : 0.82;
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
    }

    const delay = profile.spawn === 'burst' ? rng.range(0.26, 0.44) : rng.range(0.06, 0.34);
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
    }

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
    }

    particles.push({
      shape: profile.shape,
      disperse: profile.disperse,
      color,
      origin,
      target: { x: point.x + rng.range(-0.35, 0.35), y: point.y + rng.range(-0.35, 0.35) },
      delay,
      assembleDuration,
      holdEnd,
      life: Math.max(0.8, totalLife - delay),
      size: baseSize,
      arcHeight: profile.spawn === 'corners' ? rng.range(65, 115) * sizeScale : 0,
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
