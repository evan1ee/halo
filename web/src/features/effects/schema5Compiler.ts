/**
 * Schema 5 Recipe → Web `EffectScript` compiler (ADR-0034).
 *
 * Compiles any Halo Emoji Schema 5 recipe (the 34 official v1.0 catalogue recipes or an ADR-0013
 * custom shared recipe) into a deterministic `EffectScript` for Web's native Canvas 2D renderer,
 * Web Audio synthesizer (`effectAudio.ts`), and Web Vibration haptics (`effectHaptics.ts`).
 */
import { SplitMix } from './splitMix';
import {
  createEmptyScript,
  EFFECT_MAX_DURATION,
  makeParticle,
  rgb,
  type AcousticSpace,
  type CharacterActor,
  type CharacterKeyframe,
  type CueKind,
  type EffectPlayerIntensity,
  type EffectScript,
  type HapticKind,
  type ParticleKind,
  type RGBA,
} from './effectScript';

type NumOrRange = number | [number, number];

export interface Schema5Recipe {
  format: string;
  schema: number;
  id: string;
  meta?: {
    name?: string;
    summary?: string;
    category?: string;
  };
  stage?: {
    space?: string;
  };
  characters?: Schema5Character[];
  visual?: {
    layers?: Schema5Layer[];
    lights?: Schema5Light[];
    washes?: Schema5Wash[];
    text?: Record<string, unknown>;
  };
  fx?: Schema5FxCue[];
  audio?: {
    tracks?: { events?: Schema5AudioEvent[] }[];
  };
  haptics?: {
    tracks?: { events?: Schema5HapticEvent[] }[];
  };
}

interface Schema5Character {
  id: string;
  emoji: string;
  at: [number, number];
  scale?: number;
  rotation?: number;
  opacity?: number;
  zIndex?: number;
  start?: number;
  duration?: number;
  enter?: { style?: string; duration?: number };
  exit?: { style?: string; duration?: number };
  keyframes?: {
    t: number;
    at?: [number, number];
    scale?: number;
    rotation?: number;
    opacity?: number;
    emoji?: string;
    glow?: number;
    glowColor?: string;
    wobble?: number;
    ease?: string;
  }[];
}

interface Schema5Layer {
  shape?: string;
  layer?: 'back' | 'light' | 'front';
  count?: number;
  fixedCount?: boolean;
  colors?: string[];
  glyphs?: string[];
  emitter?: {
    type?: string;
    at?: [number, number];
    offsetX?: NumOrRange;
    offsetY?: NumOrRange;
    size?: [number, number];
    width?: number;
    height?: number;
    radius?: number;
  };
  timing?: {
    delay?: NumOrRange;
    life?: NumOrRange;
  };
  size?: NumOrRange;
  velocity?: {
    speed?: NumOrRange;
    angle?: NumOrRange;
  };
  forces?: {
    gravity?: number;
    drag?: number;
  };
  modifiers?: {
    spin?: NumOrRange;
    flip?: NumOrRange;
    sway?: NumOrRange;
    swayRate?: NumOrRange;
    twinkle?: boolean;
    trail?: NumOrRange;
  };
}

interface Schema5Light {
  at?: [number, number];
  color?: string;
  radius?: number;
  start?: number;
  end?: number;
}

interface Schema5Wash {
  color?: string;
  opacity?: number;
  start?: number;
  end?: number;
}

interface Schema5FxCue {
  fx?: string;
  at?: [number, number];
  start?: number;
  duration?: number;
  color?: string;
  params?: Record<string, number | string | boolean>;
}

interface Schema5AudioEvent {
  t?: number;
  sound?: string;
  gain?: number;
  pitch?: NumOrRange;
  pan?: number;
}

interface Schema5HapticEvent {
  t?: number;
  kind?: string;
  style?: string;
  intensity?: number;
  duration?: number;
}

const VALID_SPACES = new Set<AcousticSpace>(['intimate', 'studio', 'outdoor', 'cathedral']);

const VALID_CUES = new Set<CueKind>([
  'launch', 'whistle', 'boom', 'crackle', 'pop', 'bang', 'cannon', 'chime',
  'heartbeat', 'shimmer', 'swoosh', 'breeze', 'squeeze', 'thunder', 'zap',
  'fizz', 'clap', 'boing', 'fanfare', 'rain', 'lullaby', 'clink', 'siren',
  'drumroll', 'arcade', 'bell', 'harp', 'splash', 'fire', 'ice', 'vortex',
  'applause', 'bubblePop', 'sparklePing', 'honk', 'glitch', 'gong', 'bassDrop',
  'windChime', 'notePluck', 'padSwell', 'kissPop', 'snip', 'lockClick',
  'steamHiss', 'corkPop', 'laughChime', 'roar', 'flutter', 'discoBeat',
  'cameraSnap', 'crystalChoir',
]);

const VALID_PARTICLE_KINDS = new Set<ParticleKind>([
  'spark', 'comet', 'flash', 'confetti', 'glyph', 'balloon', 'flake', 'star',
  'smoke', 'glow', 'heart', 'bubble', 'butterfly', 'drop', 'ring', 'burst',
  'shard', 'flame', 'note', 'stroke', 'orb', 'bokeh', 'pixel', 'hex', 'bolt',
  'ray', 'ribbon', 'beam', 'arc',
]);

/** Maps Schema 5 `confetti.<subtype>` to `effectRenderer`'s `Math.trunc(p.trail)` confetti shape code. */
const CONFETTI_SUBSHAPE: Record<string, number> = {
  rectangle: 0,
  circle: 1,
  streamer: 2,
  petal: 3,
  leaf: 4,
  miniHeart: 5,
  coin: 6,
  banknote: 7,
};

function parseHexColor(hex: string | undefined, fallback: RGBA = rgb(1, 1, 1)): RGBA {
  if (!hex || typeof hex !== 'string') return fallback;
  const clean = hex.trim().replace(/^#/, '');
  if (clean.length === 3) {
    const r = parseInt(clean[0]! + clean[0]!, 16);
    const g = parseInt(clean[1]! + clean[1]!, 16);
    const b = parseInt(clean[2]! + clean[2]!, 16);
    if (!Number.isNaN(r) && !Number.isNaN(g) && !Number.isNaN(b)) {
      return rgb(r / 255, g / 255, b / 255);
    }
  } else if (clean.length === 6 || clean.length === 8) {
    const r = parseInt(clean.slice(0, 2), 16);
    const g = parseInt(clean.slice(2, 4), 16);
    const b = parseInt(clean.slice(4, 6), 16);
    const a = clean.length === 8 ? parseInt(clean.slice(6, 8), 16) / 255 : 1;
    if (!Number.isNaN(r) && !Number.isNaN(g) && !Number.isNaN(b) && !Number.isNaN(a)) {
      return rgb(r / 255, g / 255, b / 255, a);
    }
  }
  return fallback;
}

function sampleRange(rng: SplitMix, value: NumOrRange | undefined, fallback: number): number {
  if (typeof value === 'number' && Number.isFinite(value)) return value;
  if (Array.isArray(value) && value.length >= 2) {
    const lo = Number(value[0]);
    const hi = Number(value[1]);
    if (Number.isFinite(lo) && Number.isFinite(hi)) {
      return lo === hi ? lo : rng.range(Math.min(lo, hi), Math.max(lo, hi));
    }
  }
  return fallback;
}

function resolveShape(rawShape: string | undefined): { kind: ParticleKind; trailHint?: number } {
  if (!rawShape) return { kind: 'spark' };
  const [base, sub] = rawShape.split('.');
  if (base === 'confetti') {
    return { kind: 'confetti', trailHint: sub !== undefined ? (CONFETTI_SUBSHAPE[sub] ?? 0) : 0 };
  }
  if (base && VALID_PARTICLE_KINDS.has(base as ParticleKind)) {
    return { kind: base as ParticleKind };
  }
  return { kind: 'spark' };
}

function mapHapticKind(kind: string | undefined): HapticKind {
  switch (kind) {
    case 'impact':
    case 'thud':
      return 'thud';
    case 'tap':
    case 'pattern':
      return 'tap';
    case 'flutter':
      return 'flutter';
    case 'pulse':
      return 'pulse';
    default:
      return 'swell';
  }
}

function intensityMultiplier(intensity: EffectPlayerIntensity): number {
  if (intensity === 'subtle') return 0.65;
  if (intensity === 'epic') return 1.35;
  return 1.0;
}

/**
 * Compiles a validated Schema 5 recipe into a Web `EffectScript`.
 */
export function compileSchema5Recipe(params: {
  recipe: Schema5Recipe;
  seed: bigint;
  width: number;
  height: number;
  intensity?: EffectPlayerIntensity;
}): EffectScript {
  const { recipe, seed, width, height, intensity = 'normal' } = params;
  const script = createEmptyScript();
  const rng = new SplitMix(seed);
  const scale = intensityMultiplier(intensity);

  // 1. Acoustic space
  const rawSpace = recipe.stage?.space;
  if (rawSpace && VALID_SPACES.has(rawSpace as AcousticSpace)) {
    script.acousticSpace = rawSpace as AcousticSpace;
  }

  // 2. Emoji characters
  if (Array.isArray(recipe.characters)) {
    for (const ch of recipe.characters) {
      if (!ch || typeof ch.emoji !== 'string' || !Array.isArray(ch.at)) continue;
      const keyframes: CharacterKeyframe[] = Array.isArray(ch.keyframes)
        ? ch.keyframes
            .filter((k) => typeof k.t === 'number')
            .map((k) => ({
              t: k.t,
              at: Array.isArray(k.at) && k.at.length >= 2 ? ([k.at[0]!, k.at[1]!] as [number, number]) : undefined,
              scale: k.scale,
              rotation: k.rotation,
              opacity: k.opacity,
              emoji: k.emoji,
              glow: k.glow,
              glowColor: k.glowColor ? parseHexColor(k.glowColor) : undefined,
              wobble: k.wobble,
              ease: k.ease,
            }))
            .sort((a, b) => a.t - b.t)
        : [];
      const actor: CharacterActor = {
        id: ch.id || 'char',
        emoji: ch.emoji,
        at: [ch.at[0] ?? 0.5, ch.at[1] ?? 0.5],
        scale: ch.scale ?? 1,
        rotation: ch.rotation ?? 0,
        opacity: ch.opacity ?? 1,
        zIndex: ch.zIndex ?? 0,
        start: Math.max(0, ch.start ?? 0),
        duration: Math.max(0.2, Math.min(ch.duration ?? 2.8, EFFECT_MAX_DURATION)),
        enterStyle: ch.enter?.style ?? 'pop',
        enterDuration: Math.max(0.05, ch.enter?.duration ?? 0.18),
        exitStyle: ch.exit?.style ?? 'fade',
        exitDuration: Math.max(0.05, ch.exit?.duration ?? 0.35),
        keyframes,
      };
      script.characters.push(actor);
    }
    script.characters.sort((a, b) => a.zIndex - b.zIndex);
  }

  // 3. Visual washes -> backdrop / vignette
  if (Array.isArray(recipe.visual?.washes)) {
    for (const wash of recipe.visual.washes) {
      const c = parseHexColor(wash.color, rgb(0.06, 0.08, 0.16));
      const opacity = Math.max(0, Math.min(0.6, wash.opacity ?? 0.25));
      if (opacity > script.backdrop) {
        script.backdrop = opacity;
        script.backdropColor = c;
      }
      const start = Math.max(0, wash.start ?? 0);
      const life = Math.max(0.2, (wash.end ?? 2.4) - start);
      script.vignettes.push({ time: start, color: c, strength: opacity * 0.85, life });
    }
  }

  // 4. Visual particle layers
  if (Array.isArray(recipe.visual?.layers)) {
    for (const layer of recipe.visual.layers) {
      const { kind, trailHint } = resolveShape(layer.shape);
      const rawCount = Math.max(1, Math.round(layer.count ?? 12));
      const count = layer.fixedCount ? rawCount : Math.max(1, Math.round(rawCount * scale));
      const palette = (layer.colors && layer.colors.length > 0 ? layer.colors : ['#ffffff']).map((h) =>
        parseHexColor(h),
      );
      const glyphBaseIndex = script.glyphs.length;
      const layerGlyphs = Array.isArray(layer.glyphs) ? layer.glyphs.filter((g) => typeof g === 'string' && g.length > 0) : [];
      if (kind === 'glyph' && layerGlyphs.length > 0) {
        script.glyphs.push(...layerGlyphs);
      }

      const emitter = layer.emitter;
      const baseX = (emitter?.at?.[0] ?? 0.5) * width;
      const baseY = (emitter?.at?.[1] ?? 0.5) * height;
      const areaW = (emitter?.size?.[0] ?? emitter?.width ?? 0.8) * width;
      const areaH = (emitter?.size?.[1] ?? emitter?.height ?? 0.2) * height;

      const targetList =
        layer.layer === 'back' ? script.back : layer.layer === 'light' ? script.light : script.front;

      for (let i = 0; i < count; i++) {
        let ox = baseX;
        let oy = baseY;
        if (emitter?.type === 'area') {
          ox = baseX + rng.range(-areaW / 2, areaW / 2);
          oy = baseY + rng.range(-areaH / 2, areaH / 2);
        } else {
          if (emitter?.offsetX !== undefined) ox += sampleRange(rng, emitter.offsetX, 0);
          if (emitter?.offsetY !== undefined) oy += sampleRange(rng, emitter.offsetY, 0);
          if (emitter?.radius && emitter.radius > 0) {
            const a = rng.range(0, Math.PI * 2);
            const r = Math.sqrt(rng.range(0, 1)) * emitter.radius;
            ox += Math.cos(a) * r;
            oy += Math.sin(a) * r;
          }
        }

        const speed = sampleRange(rng, layer.velocity?.speed, 0);
        const angle = sampleRange(rng, layer.velocity?.angle, -Math.PI / 2);
        const delay = Math.max(0, sampleRange(rng, layer.timing?.delay, 0));
        const life = Math.max(0.08, sampleRange(rng, layer.timing?.life, 1.0));
        const size = Math.max(1, sampleRange(rng, layer.size, 12));
        const color = palette[i % palette.length]!;
        const spin = sampleRange(rng, layer.modifiers?.spin, 0);
        const flip = sampleRange(rng, layer.modifiers?.flip, 0);
        const sway = sampleRange(rng, layer.modifiers?.sway, 0);
        const swayRate = sampleRange(rng, layer.modifiers?.swayRate, sway !== 0 ? 3.2 : 0);
        let trail = trailHint ?? sampleRange(rng, layer.modifiers?.trail, 0);
        if (kind === 'glyph' && layerGlyphs.length > 0) {
          trail = glyphBaseIndex + (i % layerGlyphs.length);
        }

        targetList.push(
          makeParticle({
            kind,
            color,
            origin: { x: ox, y: oy },
            velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
            gravity: layer.forces?.gravity ?? 0,
            drag: layer.forces?.drag ?? 0,
            delay,
            life,
            size,
            trail,
            twinkle: Boolean(layer.modifiers?.twinkle),
            spin,
            flip,
            sway,
            swayRate,
            phase: rng.range(0, Math.PI * 2),
          }),
        );
      }
    }
  }

  // 5. Visual lights -> soft additive glow particles
  if (Array.isArray(recipe.visual?.lights)) {
    for (const light of recipe.visual.lights) {
      const start = Math.max(0, light.start ?? 0);
      const life = Math.max(0.2, (light.end ?? 2.2) - start);
      const color = parseHexColor(light.color, rgb(1, 0.9, 0.7));
      script.light.push(
        makeParticle({
          kind: 'glow',
          color: rgb(color.r, color.g, color.b, 0.32),
          origin: { x: (light.at?.[0] ?? 0.5) * width, y: (light.at?.[1] ?? 0.5) * height },
          velocity: { dx: 0, dy: 0 },
          delay: start,
          life,
          size: Math.min(Math.max(light.radius ?? 180, 40), Math.max(width, height) * 0.7),
        }),
      );
    }
  }

  // 6. Top-level fx cues
  if (Array.isArray(recipe.fx)) {
    for (const cue of recipe.fx) {
      const start = Math.max(0, cue.start ?? 0);
      const duration = Math.max(0.1, cue.duration ?? 0.35);
      const color = parseHexColor(cue.color, rgb(1, 0.96, 0.85));
      if (cue.fx === 'fx.impact.flash') {
        const strength = typeof cue.params?.strength === 'number' ? cue.params.strength : 0.45;
        script.flashes.push({ time: start, color, strength: Math.min(0.85, Math.max(0.05, strength)), life: duration });
      } else {
        script.light.push(
          makeParticle({
            kind: 'glow',
            color: rgb(color.r, color.g, color.b, 0.45),
            origin: { x: (cue.at?.[0] ?? 0.5) * width, y: (cue.at?.[1] ?? 0.5) * height },
            velocity: { dx: 0, dy: 0 },
            delay: start,
            life: duration,
            size: 140,
          }),
        );
      }
    }
  }

  // 7. Audio tracks
  if (Array.isArray(recipe.audio?.tracks)) {
    for (const track of recipe.audio.tracks) {
      for (const ev of track.events ?? []) {
        if (!ev.sound || !VALID_CUES.has(ev.sound as CueKind)) continue;
        script.cues.push({
          time: Math.max(0, ev.t ?? 0),
          kind: ev.sound as CueKind,
          intensity: Math.max(0.05, Math.min(1.2, (ev.gain ?? 0.7) * scale)),
          pan: Math.max(-1, Math.min(1, ev.pan ?? 0)),
          variation: rng.next(),
          pitch: ev.pitch !== undefined ? sampleRange(rng, ev.pitch, 1) : undefined,
        });
      }
    }
  }

  // 8. Haptics tracks
  if (Array.isArray(recipe.haptics?.tracks)) {
    for (const track of recipe.haptics.tracks) {
      for (const ev of track.events ?? []) {
        script.haptics.push({
          time: Math.max(0, ev.t ?? 0),
          kind: mapHapticKind(ev.kind),
          intensity: Math.max(0.05, Math.min(1, (ev.intensity ?? 0.6) * scale)),
          sharpness: ev.style === 'heavy' ? 0.85 : ev.style === 'light' ? 0.3 : 0.55,
          duration: Math.max(0.04, ev.duration ?? 0.08),
        });
      }
    }
  }

  return script;
}
