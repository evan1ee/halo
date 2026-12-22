import { SplitMix } from './splitMix';

export type EffectPlayerIntensity = 'subtle' | 'normal' | 'epic';

export const EFFECT_MAX_DURATION = 5.0;

export interface RGBA {
  r: number; // 0..1
  g: number; // 0..1
  b: number; // 0..1
  a?: number; // 0..1, defaults to 1
}

export function rgb(r: number, g: number, b: number, a = 1): RGBA {
  return { r, g, b, a };
}

export function white(w = 1, a = 1): RGBA {
  return { r: w, g: w, b: w, a };
}

export function rgbaCss(color: RGBA, alphaMultiplier = 1): string {
  const a = Math.max(0, Math.min(1, (color.a ?? 1) * alphaMultiplier));
  const r = Math.round(Math.max(0, Math.min(1, color.r)) * 255);
  const g = Math.round(Math.max(0, Math.min(1, color.g)) * 255);
  const b = Math.round(Math.max(0, Math.min(1, color.b)) * 255);
  return `rgba(${r},${g},${b},${a.toFixed(4)})`;
}

export interface Point {
  x: number;
  y: number;
}

export interface Vector {
  dx: number;
  dy: number;
}

export type ParticleKind =
  | 'spark'
  | 'comet'
  | 'flash'
  | 'confetti'
  | 'glyph'
  | 'balloon'
  | 'flake'
  | 'star'
  | 'smoke'
  | 'glow'
  | 'heart'
  | 'bubble'
  | 'butterfly'
  | 'drop'
  | 'ring'
  | 'burst'
  | 'shard'
  | 'flame'
  | 'note'
  | 'stroke'
  | 'orb'
  | 'bokeh'
  | 'pixel'
  | 'hex'
  | 'bolt'
  | 'ray'
  | 'ribbon'
  | 'beam'
  | 'arc';

export type ParticleMotion =
  | { kind: 'ballistic' }
  | {
      kind: 'orbital';
      center: Point;
      startRadius: number;
      radialVelocity: number;
      angularVelocity: number;
    }
  | { kind: 'homing'; target: Point; arcHeight: number }
  | { kind: 'bounce'; floorY: number; restitution: number }
  | { kind: 'spring'; target: Point; stiffness: number; damping: number }
  | { kind: 'figureEight'; center: Point; radiusX: number; radiusY: number; rate: number }
  | { kind: 'bezier'; control1: Point; control2: Point; target: Point }
  | { kind: 'wave'; amplitude: number; frequency: number }
  /** Falling-plate glide on top of ballistic drift: a lateral swing with descent fastest at the swing centre. */
  | { kind: 'glide'; amplitude: number; rate: number; lift: number }
  /** A shared wind gust front on top of ballistic drift: one-sided push sin²(ωt − kx) integrated in closed form. */
  | { kind: 'gust'; strength: number; rate: number; lag: number };

/**
 * Opt-in material for a particle. Unset keeps the original look, so shared kinds (spark, smoke, confetti) only change
 * in the effects that ask for it. combustion: layered flame. ember: black-body cooling spark. billow: rolling smoke.
 * paper / foil: flip-angle shading (foil adds a specular glint). dust: lit only inside the script's light cones.
 * defocus: a near-lens snowflake drawn as a soft disc.
 */
export type ParticleMaterial = 'combustion' | 'ember' | 'billow' | 'paper' | 'foil' | 'dust' | 'defocus';

/** A volumetric light cone dust can be lit by (`material: 'dust'`). Angles are radians, screen space. */
export interface LightCone {
  origin: Point;
  angle: number;
  /** Sweep rate (rad/s), matching the beam particle's `spin`, so the lit region follows a moving beam. */
  spin: number;
  spread: number;
  reach: number;
  start: number;
  life: number;
}

export interface Particle {
  kind: ParticleKind;
  color: RGBA;
  origin: Point;
  velocity: Vector;
  gravity: number;
  drag: number;
  delay: number;
  life: number;
  size: number;
  trail: number;
  twinkle: boolean;
  spin: number;
  flip: number;
  sway: number;
  swayRate: number;
  phase: number;
  beats: number[];
  bob: number;
  points: Point[];
  orientToPath?: boolean;
  motion?: ParticleMotion;
  material?: ParticleMaterial;
}

export function makeParticle(
  partial: Pick<Particle, 'kind' | 'color' | 'origin' | 'velocity' | 'delay' | 'life' | 'size'> &
    Partial<Particle>,
): Particle {
  return {
    gravity: 0,
    drag: 0,
    trail: 0,
    twinkle: false,
    spin: 0,
    flip: 0,
    sway: 0,
    swayRate: 0,
    phase: 0,
    beats: [],
    bob: 0,
    points: [],
    ...partial,
  };
}

export function particlePosition(p: Particle, age: number): Point {
  let x: number;
  let y: number;
  const motion = p.motion;
  if (!motion || motion.kind === 'ballistic') {
    if (p.drag < 0.001) {
      x = p.origin.x + p.velocity.dx * age;
      y = p.origin.y + p.velocity.dy * age + 0.5 * p.gravity * age * age;
    } else {
      const reach = (1 - Math.exp(-p.drag * age)) / p.drag;
      x = p.origin.x + p.velocity.dx * reach;
      y = p.origin.y + (p.velocity.dy - p.gravity / p.drag) * reach + (p.gravity / p.drag) * age;
    }
  } else if (motion.kind === 'orbital') {
    if (motion.radialVelocity < -25 && motion.startRadius > 4) {
      // Exponential infall with analytical angular-momentum spin-up so inward vortexes tighten smoothly.
      const k = Math.min(2.2, Math.abs(motion.radialVelocity) / motion.startRadius);
      const radius = motion.startRadius * Math.exp(-k * age);
      const spinIntegral = (Math.exp(0.65 * k * age) - 1) / (0.65 * k);
      const angle = p.phase + motion.angularVelocity * spinIntegral;
      x = motion.center.x + Math.cos(angle) * radius;
      y = motion.center.y + Math.sin(angle) * radius;
    } else {
      const radius = Math.max(0, motion.startRadius + motion.radialVelocity * age);
      const angle = p.phase + motion.angularVelocity * age;
      x = motion.center.x + Math.cos(angle) * radius;
      y = motion.center.y + Math.sin(angle) * radius;
    }
  } else if (motion.kind === 'homing') {
    const t = Math.min(1, Math.max(0, age / Math.max(0.001, p.life)));
    const u = 1 - Math.pow(1 - t, 3);
    x = p.origin.x + (motion.target.x - p.origin.x) * u;
    y = p.origin.y + (motion.target.y - p.origin.y) * u - Math.sin(u * Math.PI) * motion.arcHeight;
  } else if (motion.kind === 'bounce') {
    // bounce
    x = p.origin.x + p.velocity.dx * age;
    if (p.gravity <= 0.001) {
      y = p.origin.y + p.velocity.dy * age;
    } else {
      const y0 = Math.min(p.origin.y, motion.floorY);
      const disc = Math.max(0, p.velocity.dy * p.velocity.dy - 2 * p.gravity * (y0 - motion.floorY));
      const t0 = (-p.velocity.dy + Math.sqrt(disc)) / p.gravity;
      if (age <= t0) {
        y = y0 + p.velocity.dy * age + 0.5 * p.gravity * age * age;
      } else {
        const r = Math.min(0.92, Math.max(0, motion.restitution));
        let v = Math.abs(p.velocity.dy + p.gravity * t0) * r;
        let rem = age - t0;
        y = motion.floorY;
        for (let b = 0; b < 6; b++) {
          const dur = (2 * v) / p.gravity;
          if (dur < 0.02) break;
          if (rem <= dur) {
            y = motion.floorY - v * rem + 0.5 * p.gravity * rem * rem;
            break;
          }
          rem -= dur;
          v *= r;
        }
      }
    }
  } else if (motion.kind === 'spring') {
    const w = Math.max(0.5, motion.stiffness);
    const z = Math.max(0.5, motion.damping);
    const decay = Math.exp(-z * age);
    const factor = 1 - decay * (Math.cos(w * age) + (z / w) * Math.sin(w * age));
    x = p.origin.x + (motion.target.x - p.origin.x) * factor;
    y = p.origin.y + (motion.target.y - p.origin.y) * factor;
  } else if (motion.kind === 'figureEight') {
    const theta = p.phase + motion.rate * age;
    x = motion.center.x + motion.radiusX * Math.sin(theta);
    y = motion.center.y + motion.radiusY * Math.sin(2 * theta) * 0.5;
  } else if (motion.kind === 'bezier') {
    const t = Math.min(1, Math.max(0, age / Math.max(0.001, p.life)));
    const mt = 1 - t;
    const mt2 = mt * mt;
    const t2 = t * t;
    x =
      mt2 * mt * p.origin.x +
      3 * mt2 * t * motion.control1.x +
      3 * mt * t2 * motion.control2.x +
      t2 * t * motion.target.x;
    y =
      mt2 * mt * p.origin.y +
      3 * mt2 * t * motion.control1.y +
      3 * mt * t2 * motion.control2.y +
      t2 * t * motion.target.y;
  } else if (motion.kind === 'glide' || motion.kind === 'gust') {
    if (p.drag < 0.001) {
      x = p.origin.x + p.velocity.dx * age;
      y = p.origin.y + p.velocity.dy * age + 0.5 * p.gravity * age * age;
    } else {
      const reach = (1 - Math.exp(-p.drag * age)) / p.drag;
      x = p.origin.x + p.velocity.dx * reach;
      y = p.origin.y + (p.velocity.dy - p.gravity / p.drag) * reach + (p.gravity / p.drag) * age;
    }
    if (motion.kind === 'glide') {
      // vy = v0 + lift·cos 2θ: fastest through the bottom of the swing, near-stall (or a small climb) at each end.
      const w = Math.max(0.05, motion.rate);
      const theta = w * age + p.phase;
      x += motion.amplitude * (Math.sin(theta) - Math.sin(p.phase));
      y += (motion.lift / (2 * w)) * (Math.sin(2 * theta) - Math.sin(2 * p.phase));
    } else {
      // ∫ sin²(ωs + φ) ds = s/2 − sin(2(ωs + φ))/(4ω): wind only ever pushes one way, with lulls between gusts.
      const w = Math.max(0.05, motion.rate);
      const phi = -motion.lag * p.origin.x;
      x += motion.strength * (age / 2 - (Math.sin(2 * (w * age + phi)) - Math.sin(2 * phi)) / (4 * w));
    }
  } else {
    // wave
    if (p.drag < 0.001) {
      x = p.origin.x + p.velocity.dx * age;
      y = p.origin.y + p.velocity.dy * age + 0.5 * p.gravity * age * age;
    } else {
      const reach = (1 - Math.exp(-p.drag * age)) / p.drag;
      x = p.origin.x + p.velocity.dx * reach;
      y = p.origin.y + (p.velocity.dy - p.gravity / p.drag) * reach + (p.gravity / p.drag) * age;
    }
    const speed = Math.hypot(p.velocity.dx, p.velocity.dy);
    const perpX = speed > 0.001 ? -p.velocity.dy / speed : 0;
    const perpY = speed > 0.001 ? p.velocity.dx / speed : 1;
    const offset = motion.amplitude * Math.sin(motion.frequency * age + p.phase);
    x += perpX * offset;
    y += perpY * offset;
  }
  if (p.sway !== 0) {
    // Dual-harmonic incommensurate sway avoids pendulum regularity while staying closed-form O(1).
    const harmonic =
      0.74 * Math.sin(p.swayRate * age + p.phase) +
      0.26 * Math.sin(p.swayRate * 1.87 * age + p.phase * 1.63 + 1.1);
    x += p.sway * harmonic;
  }
  if (p.bob !== 0) {
    const rate = p.swayRate * 0.73;
    const harmonic =
      0.76 * Math.cos(rate * age + p.phase) +
      0.24 * Math.cos(rate * 1.79 * age + p.phase * 1.41 + 0.7);
    y += p.bob * harmonic;
  }
  return { x, y };
}

export interface Flash {
  time: number;
  color: RGBA;
  strength: number;
  life: number;
}

export interface Shake {
  time: number;
  amplitude: number;
  life: number;
  frequency: number;
  phase: number;
}

export interface Vignette {
  time: number;
  color: RGBA;
  strength: number;
  life: number;
}

export type AcousticSpace = 'intimate' | 'studio' | 'outdoor' | 'cathedral';

export type HapticKind = 'tap' | 'thud' | 'swell' | 'flutter' | 'pulse';

export interface HapticEvent {
  time: number;
  kind: HapticKind;
  intensity: number;
  sharpness: number;
  duration: number;
}

export type CueKind =
  | 'launch'
  | 'whistle'
  | 'boom'
  | 'crackle'
  | 'pop'
  | 'bang'
  | 'cannon'
  | 'chime'
  | 'heartbeat'
  | 'shimmer'
  | 'swoosh'
  | 'breeze'
  | 'squeeze'
  | 'thunder'
  | 'zap'
  | 'fizz'
  | 'clap'
  | 'boing'
  | 'fanfare'
  | 'rain'
  | 'lullaby'
  | 'clink'
  | 'siren'
  | 'drumroll'
  | 'arcade'
  | 'bell'
  | 'harp'
  | 'splash'
  | 'fire'
  | 'ice'
  | 'vortex'
  | 'applause'
  | 'bubblePop'
  | 'sparklePing'
  | 'honk'
  | 'glitch'
  | 'gong'
  | 'bassDrop'
  | 'windChime'
  | 'notePluck'
  | 'padSwell'
  | 'kissPop'
  | 'snip'
  | 'lockClick'
  | 'steamHiss'
  | 'corkPop'
  | 'laughChime'
  | 'roar'
  | 'flutter'
  | 'discoBeat'
  | 'cameraSnap'
  | 'crystalChoir';

export interface Cue {
  time: number;
  kind: CueKind;
  intensity: number;
  pan: number;
  variation: bigint;
  pitch?: number;
}

export type TextShape =
  | 'spark'
  | 'firefly'
  | 'balloon'
  | 'confetti'
  | 'heart'
  | 'petal'
  | 'leaf'
  | 'flake'
  | 'star'
  | 'bubble'
  | 'butterfly'
  | 'drop'
  | 'crystal'
  | 'pixel'
  | 'ember'
  | 'wisp'
  | 'coin'
  | 'wing';

export type TextSpawn =
  | 'burst'
  | 'bottom'
  | 'corners'
  | 'swirl'
  | 'windLeft'
  | 'top'
  | 'random'
  | 'fountain'
  | 'sidesMeet'
  | 'vortexIn'
  | 'beamDown'
  | 'matrixDrop'
  | 'edgeFreeze'
  | 'popIn';

export type TextHold =
  | 'gentleBob'
  | 'heartbeat'
  | 'shimmer'
  | 'wave'
  | 'heatRise'
  | 'freezeLock'
  | 'glitchJitter'
  | 'vortexHum';

export type TextDisperse =
  | 'gravity'
  | 'floatUp'
  | 'windRight'
  | 'flutterDown'
  | 'crackle'
  | 'wander'
  | 'implode'
  | 'shatter'
  | 'steamDissipate'
  | 'waveWash'
  | 'glitchOut'
  | 'popBurst'
  | 'emberAscend';

export interface TextParticle {
  shape: TextShape;
  spawn: TextSpawn;
  hold: TextHold;
  disperse: TextDisperse;
  color: RGBA;
  origin: Point;
  target: Point;
  center: Point;
  delay: number;
  assembleDuration: number;
  holdEnd: number;
  life: number;
  size: number;
  arcHeight: number;
  phase: number;
  spin: number;
  twinkleRate: number;
  disperseVelocity: Vector;
}

function assembledPosition(p: TextParticle, age: number): Point {
  const t = Math.min(1, Math.max(0, age / Math.max(0.001, p.assembleDuration)));
  const u = 1 - Math.pow(1 - t, 3);
  if (p.spawn === 'vortexIn') {
    const dx = p.origin.x - p.target.x;
    const dy = p.origin.y - p.target.y;
    const rem = 1 - u;
    const theta = rem * 2.4;
    const cosT = Math.cos(theta);
    const sinT = Math.sin(theta);
    return {
      x: p.target.x + (dx * cosT - dy * sinT) * rem,
      y: p.target.y + (dx * sinT + dy * cosT) * rem,
    };
  }
  const arc = p.arcHeight > 0 ? -Math.sin(u * Math.PI) * p.arcHeight : 0;
  return {
    x: p.origin.x + (p.target.x - p.origin.x) * u,
    y: p.origin.y + (p.target.y - p.origin.y) * u + arc,
  };
}

function holdState(
  p: TextParticle,
  time: number,
): { position: Point; previous: Point; alpha: number; scale: number } {
  switch (p.hold) {
    case 'gentleBob': {
      const bobAmp = p.shape === 'balloon' ? 1.3 : p.shape === 'firefly' || p.shape === 'wisp' ? 1.1 : 0.55;
      const point = {
        x: p.target.x + Math.cos(time * 3.1 + p.phase) * bobAmp * 0.7,
        y: p.target.y + Math.sin(time * 3.6 + p.phase) * bobAmp,
      };
      const alpha =
        p.shape === 'spark' || p.shape === 'firefly'
          ? 0.7 + 0.3 * Math.sin(time * p.twinkleRate + p.phase)
          : 1.0;
      return { position: point, previous: point, alpha, scale: 1.0 };
    }
    case 'heartbeat': {
      const cycle = (time * 1.14) % 1.0;
      const beat1 = Math.exp(-Math.pow((cycle - 0.14) / 0.055, 2));
      const beat2 = 0.72 * Math.exp(-Math.pow((cycle - 0.3) / 0.055, 2));
      const pulse = Math.min(1, beat1 + beat2);
      const point = {
        x: p.target.x + (p.target.x - p.center.x) * pulse * 0.035,
        y: p.target.y + (p.target.y - p.center.y) * pulse * 0.035,
      };
      return { position: point, previous: point, alpha: Math.min(1, 0.88 + 0.12 * pulse), scale: 1.0 + pulse * 0.18 };
    }
    case 'shimmer': {
      const point = {
        x: p.target.x + Math.cos(time * 2.4 + p.phase) * 0.45,
        y: p.target.y + Math.sin(time * 2.8 + p.phase) * 0.45,
      };
      const tw = 0.55 + 0.45 * Math.sin(time * p.twinkleRate + p.phase);
      return { position: point, previous: point, alpha: tw, scale: 0.88 + 0.24 * tw };
    }
    case 'wave': {
      const wavePhase = p.target.x * 0.032 - time * 5.2;
      const point = {
        x: p.target.x + Math.cos(wavePhase + p.phase * 0.2) * 1.2,
        y: p.target.y + Math.sin(wavePhase) * 3.6,
      };
      return {
        position: point,
        previous: point,
        alpha: 0.84 + 0.16 * Math.sin(wavePhase + 1.0),
        scale: 0.94 + 0.1 * Math.sin(wavePhase),
      };
    }
    case 'heatRise': {
      const point = {
        x: p.target.x + Math.sin(time * 9.5 + p.phase) * 1.1,
        y: p.target.y - Math.abs(Math.sin(time * 6.0 + p.phase)) * 1.8,
      };
      return {
        position: point,
        previous: point,
        alpha: 0.76 + 0.24 * Math.sin(time * (p.twinkleRate * 0.8) + p.phase),
        scale: 0.92 + 0.16 * Math.sin(time * 7.5 + p.phase),
      };
    }
    case 'freezeLock': {
      const glint = Math.pow(Math.max(0, Math.sin((p.target.x + p.target.y) * 0.018 - time * 4.2)), 6);
      return { position: p.target, previous: p.target, alpha: 0.86 + 0.14 * glint, scale: 1.0 + 0.14 * glint };
    }
    case 'glitchJitter': {
      const tick = Math.floor(time * 14);
      const raw = Math.sin(tick * 12.9898 + p.phase * 78.233) * 43_758.5453;
      const frac = raw - Math.floor(raw);
      if (frac > 0.82) {
        const point = {
          x: p.target.x + (frac - 0.91) * 46,
          y: p.target.y + Math.sin(tick + p.phase) * 1.5,
        };
        return {
          position: point,
          previous: point,
          alpha: 0.45 + 0.55 * Math.abs(Math.sin(tick * 3 + p.phase)),
          scale: 1.0,
        };
      }
      return { position: p.target, previous: p.target, alpha: 0.95, scale: 1.0 };
    }
    case 'vortexHum': {
      const dx = p.target.x - p.center.x;
      const dy = p.target.y - p.center.y;
      const swirl = 0.028 * Math.sin(time * 3.4);
      const breathe = 1.0 + 0.025 * Math.sin(time * 2.8 + p.phase * 0.15);
      const cosS = Math.cos(swirl);
      const sinS = Math.sin(swirl);
      const point = {
        x: p.center.x + (dx * cosS - dy * sinS) * breathe,
        y: p.center.y + (dx * sinS + dy * cosS) * breathe,
      };
      return {
        position: point,
        previous: point,
        alpha: 0.82 + 0.18 * Math.sin(time * 5.0 + p.phase),
        scale: 0.94 + 0.12 * Math.sin(time * 4.2 + p.phase),
      };
    }
  }
}

function dispersedPosition(p: TextParticle, dt: number, span: number): Point {
  switch (p.disperse) {
    case 'gravity':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt * 0.65,
        y: p.target.y + p.disperseVelocity.dy * dt * 0.75 + 210 * dt * dt,
      };
    case 'floatUp':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt + Math.sin(dt * 4 + p.phase) * 16,
        y: p.target.y + p.disperseVelocity.dy * dt,
      };
    case 'windRight':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt,
        y: p.target.y + p.disperseVelocity.dy * dt + Math.sin(dt * 5 + p.phase) * 18,
      };
    case 'flutterDown':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt + Math.sin(dt * 6 + p.phase) * 14,
        y: p.target.y + p.disperseVelocity.dy * dt + 140 * dt * dt,
      };
    case 'crackle':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt,
        y: p.target.y + p.disperseVelocity.dy * dt + 165 * dt * dt,
      };
    case 'wander':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt + Math.cos(p.phase + dt * 2.5) * 24,
        y: p.target.y + p.disperseVelocity.dy * dt + Math.sin(p.phase + dt * 2.1) * 24,
      };
    case 'implode': {
      const pull = Math.min(1, Math.pow(dt / span, 1.45));
      const dx = p.target.x - p.center.x;
      const dy = p.target.y - p.center.y;
      const angle = pull * 4.2;
      const rem = 1 - pull;
      return {
        x: p.center.x + (dx * Math.cos(angle) - dy * Math.sin(angle)) * rem,
        y: p.center.y + (dx * Math.sin(angle) + dy * Math.cos(angle)) * rem,
      };
    }
    case 'shatter':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt,
        y: p.target.y + p.disperseVelocity.dy * dt + 260 * dt * dt,
      };
    case 'steamDissipate':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt + Math.sin(dt * 3.2 + p.phase) * 22,
        y: p.target.y + p.disperseVelocity.dy * dt,
      };
    case 'waveWash':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt,
        y: p.target.y + p.disperseVelocity.dy * dt + Math.sin(p.target.x * 0.025 + dt * 7.0) * 24,
      };
    case 'glitchOut': {
      const step = Math.floor(dt * 18) / 18;
      return {
        x: p.target.x + p.disperseVelocity.dx * step,
        y: p.target.y + p.disperseVelocity.dy * step,
      };
    }
    case 'popBurst': {
      const reach = (1 - Math.exp(-4.5 * dt)) * 0.35;
      return {
        x: p.target.x + p.disperseVelocity.dx * reach,
        y: p.target.y + p.disperseVelocity.dy * reach,
      };
    }
    case 'emberAscend':
      return {
        x: p.target.x + p.disperseVelocity.dx * dt + Math.sin(dt * 7.5 + p.phase) * 18,
        y: p.target.y + p.disperseVelocity.dy * dt - 120 * dt * dt,
      };
  }
}

export function textParticleState(
  p: TextParticle,
  time: number,
): { position: Point; previous: Point; alpha: number; scale: number } | null {
  const age = time - p.delay;
  if (age < 0 || age > p.life) return null;

  const holdLocalEnd = p.holdEnd - p.delay;
  if (age < p.assembleDuration) {
    const pos = assembledPosition(p, age);
    const prev = assembledPosition(p, Math.max(0, age - 0.04));
    const t = Math.min(1, age / Math.max(0.001, p.assembleDuration));
    const u = 1 - Math.pow(1 - t, 3);
    const scale =
      p.spawn === 'popIn'
        ? t < 0.7
          ? 0.12 + 1.13 * (t / 0.7)
          : 1.25 - 0.25 * ((t - 0.7) / 0.3)
        : 0.65 + 0.35 * u;
    return {
      position: pos,
      previous: prev,
      alpha: Math.min(1, age / 0.14),
      scale,
    };
  }
  if (age < holdLocalEnd) {
    return holdState(p, time);
  }

  const dt = Math.max(0, age - holdLocalEnd);
  const pdt = Math.max(0, dt - 0.04);
  const disperseSpan = Math.max(0.2, p.life - holdLocalEnd);
  const prog = Math.min(1, dt / disperseSpan);
  const pos = dispersedPosition(p, dt, disperseSpan);
  const prev = dispersedPosition(p, pdt, disperseSpan);
  let alpha = Math.max(0, 1 - Math.pow(prog, 1.35));
  if (p.shape === 'spark' || p.shape === 'ember') {
    alpha *= Math.max(0, 0.45 + 0.55 * Math.sin(time * 26 + p.phase));
  }
  if (p.disperse === 'glitchOut') {
    alpha *= Math.sin(time * 38 + p.phase) > -0.25 ? 1.0 : 0.15;
  }
  alpha = Math.min(1, Math.max(0, alpha));
  let scale: number;
  if (p.disperse === 'implode') {
    scale = Math.max(0.12, 1 - prog * 0.85);
  } else if (p.disperse === 'steamDissipate') {
    scale = 1.0 + prog * 0.75;
  } else if (p.disperse === 'popBurst') {
    scale = 1.0 + prog * 0.55;
  } else {
    scale = Math.max(0.3, 1 - prog * 0.35);
  }
  return { position: pos, previous: prev, alpha, scale };
}

/**
 * Re-cast a wave-drifting leaf or petal as a falling plate, using only values it already drew (the seeded stream is
 * untouched). Fluttering plates swing side to side and glide (descending fastest through the bottom of each swing);
 * tumbling plates keep their spin and wave. Mixing both regimes is what real leaf fall looks like.
 */
export function fallingPlate(p: Particle, flutter: boolean, plate: 'leaf' | 'petal' = 'leaf'): Particle {
  if (!flutter || p.motion?.kind !== 'wave') return p;
  const { amplitude, frequency } = p.motion;
  // A leaf is heavier and broader: slow, wide swings with deep stalls. A petal is light: quick, shallow, hovering swings.
  const [ampK, rateK, liftK] = plate === 'leaf' ? [1.35, 0.65, 0.9] : [0.8, 1.0, 0.5];
  p.motion = { kind: 'glide', amplitude: amplitude * ampK, rate: frequency * rateK, lift: amplitude * frequency * liftK };
  p.spin *= 0.12;
  p.sway *= 0.5;
  return p;
}

/** Warm incandescent colours (red/orange/yellow, not white stars or cool sparks): the sparks that should cool as embers. */
export function isWarmEmber(color: RGBA): boolean {
  return color.r > 0.85 && color.b < 0.5 && color.r - color.b > 0.45;
}

/** Gold and silver tones: the confetti colours that should read as metal foil rather than paper. */
export function isMetallic(color: RGBA): boolean {
  const max = Math.max(color.r, color.g, color.b);
  const min = Math.min(color.r, color.g, color.b);
  const gold = color.r > 0.9 && color.g > 0.6 && color.b < 0.65 && color.r - color.b > 0.3;
  const silver = min > 0.72 && max - min < 0.12;
  return gold || silver;
}

/**
 * Flat-sheet confetti shapes (rectangle, disc, streamer, coin, banknote) that flip like foil or paper. Shapes with their
 * own drawn gradient (stars, sakura, hibiscus) keep it.
 */
const SHEET_SHAPES = new Set([0, 1, 2, 6, 7]);

/** Foil for metallic sheets, paper for the rest; petals, leaves and other drawn shapes keep their own look. */
export function assignSheetMaterials(script: { back: Particle[]; light: Particle[]; front: Particle[] }): void {
  assignMaterial(script, ['confetti'], 'foil', (p) => SHEET_SHAPES.has(Math.trunc(p.trail)) && isMetallic(p.color));
  assignMaterial(script, ['confetti'], 'paper', (p) => SHEET_SHAPES.has(Math.trunc(p.trail)) && !isMetallic(p.color));
}

/**
 * Opt a choreography's finished particles of the given kinds into a material. A post-pass, so it draws nothing from
 * the seeded stream and every position, cue and haptic stays exactly where the original choreography put it.
 */
export function assignMaterial(
  script: { back: Particle[]; light: Particle[]; front: Particle[] },
  kinds: readonly ParticleKind[],
  material: ParticleMaterial,
  filter: (p: Particle) => boolean = () => true,
): void {
  for (const layer of [script.back, script.light, script.front]) {
    for (const p of layer) if (kinds.includes(p.kind) && filter(p)) p.material = material;
  }
}

/** Bank angle of a gliding particle: it leans into the direction of its lateral swing (0 for other motions). */
export function glideTilt(p: Particle, age: number): number {
  if (p.motion?.kind !== 'glide') return 0;
  return 0.85 * Math.cos(p.motion.rate * age + p.phase);
}

export interface CharacterKeyframe {
  t: number;
  at?: [number, number];
  scale?: number;
  rotation?: number;
  opacity?: number;
  emoji?: string;
  glow?: number;
  glowColor?: RGBA;
  wobble?: number;
  ease?: string;
}

export interface CharacterActor {
  id: string;
  emoji: string;
  at: [number, number];
  scale: number;
  rotation: number;
  opacity: number;
  zIndex: number;
  start: number;
  duration: number;
  enterStyle: string;
  enterDuration: number;
  exitStyle: string;
  exitDuration: number;
  keyframes: CharacterKeyframe[];
}

export interface EffectScript {
  back: Particle[];
  light: Particle[];
  front: Particle[];
  characters: CharacterActor[];
  textParticles: TextParticle[];
  textAdditive: boolean;
  flashes: Flash[];
  shakes: Shake[];
  vignettes: Vignette[];
  cues: Cue[];
  haptics: HapticEvent[];
  glyphs: string[];
  backdrop: number;
  backdropColor: RGBA;
  backdropDelay: number;
  backdropFadeIn: number;
  backdropHoldEnd?: number;
  acousticSpace: AcousticSpace;
  duration: number;
  lights: LightCone[];
}

export function createEmptyScript(): EffectScript {
  return {
    back: [],
    light: [],
    front: [],
    characters: [],
    textParticles: [],
    textAdditive: false,
    flashes: [],
    shakes: [],
    vignettes: [],
    cues: [],
    haptics: [],
    glyphs: [],
    backdrop: 0,
    backdropColor: rgb(0.02, 0.03, 0.1),
    backdropDelay: 0,
    backdropFadeIn: 0.35,
    acousticSpace: 'outdoor',
    duration: 0,
    lights: [],
  };
}

export function intensityParticles(intensity: EffectPlayerIntensity): number {
  switch (intensity) {
    case 'subtle':
      return 0.55;
    case 'normal':
      return 1;
    case 'epic':
      return 1.3;
  }
}

export function intensityLoudness(intensity: EffectPlayerIntensity): number {
  return intensity === 'subtle' ? 0.7 : 1;
}

export function wireIntensityToPlayer(intensity: 1 | 2 | 3): EffectPlayerIntensity {
  if (intensity === 1) return 'subtle';
  if (intensity === 3) return 'epic';
  return 'normal';
}

export class EffectStage {
  script: EffectScript = createEmptyScript();
  random: SplitMix;
  readonly width: number;
  readonly height: number;
  readonly scale: number;
  readonly intensity: EffectPlayerIntensity;

  constructor(seed: bigint, width: number, height: number, intensity: EffectPlayerIntensity = 'normal') {
    this.random = new SplitMix(seed);
    this.width = Math.max(width, 1);
    this.height = Math.max(height, 1);
    this.scale = Math.min(this.width, this.height) / 390;
    this.intensity = intensity;
  }

  unit(): number {
    return this.random.unit();
  }

  range(low: number, high: number): number {
    return this.random.range(low, high);
  }

  chance(probability: number): boolean {
    return this.random.chance(probability);
  }

  pick<T>(values: readonly T[]): T {
    return this.random.pick(values);
  }

  count(base: number): number {
    return Math.trunc(base * intensityParticles(this.intensity));
  }

  pan(x: number): number {
    return Math.min(Math.max((x / this.width) * 2 - 1, -1), 1);
  }

  cue(kind: CueKind, time: number, intensity: number, x: number, pitch = 1): void {
    const level = intensity * intensityLoudness(this.intensity);
    this.script.cues.push({
      time,
      kind,
      intensity: Math.min(Math.max(level, 0), 1),
      pan: this.pan(x),
      variation: this.random.next(),
      pitch: Math.max(0.25, Math.min(4.0, pitch)),
    });
  }

  motif(
    notes: readonly (readonly [number, number, number])[],
    kind: CueKind = 'notePluck',
    x?: number,
  ): void {
    const count = Math.max(1, notes.length - 1);
    for (let idx = 0; idx < notes.length; idx++) {
      const [time, pitch, intensity] = notes[idx]!;
      const pos = x ?? this.width * (0.25 + (0.5 * idx) / count);
      this.cue(kind, time, intensity, pos, pitch);
    }
  }

  haptic(
    kind: HapticKind,
    time: number,
    intensity: number,
    sharpness = 0.5,
    duration = 0.08,
  ): void {
    const level = Math.min(Math.max(intensity * intensityLoudness(this.intensity), 0.04), 1);
    this.script.haptics.push({
      time,
      kind,
      intensity: level,
      sharpness: Math.min(Math.max(sharpness, 0), 1),
      duration: Math.max(0.02, duration),
    });
  }

  vignette(time: number, color: RGBA, strength: number, life: number): void {
    this.script.vignettes.push({ time, color, strength, life });
  }

  petal(
    origin: Point,
    velocity: Vector,
    time: number,
    palette: readonly RGBA[],
    gravity: number,
    drag: number,
  ): void {
    this.front(
      makeParticle({
        kind: 'confetti',
        color: this.pick(palette),
        origin,
        velocity,
        gravity,
        drag,
        delay: time,
        life: this.range(2.3, 3.2),
        size: this.range(6, 10) * this.scale,
        trail: 3,
        spin: this.range(-4.5, 4.5),
        flip: this.range(1.0, 2.6),
        sway: this.range(10, 26) * this.scale,
        swayRate: this.range(1.8, 3.8),
        phase: this.range(0, 6.28),
      }),
    );
  }

  stroke(
    points: Point[],
    color: RGBA,
    delay: number,
    life: number,
    width: number,
    segment = 0,
    twinkle = true,
    additive = true,
  ): void {
    const particle = makeParticle({
      kind: 'stroke',
      color,
      origin: { x: 0, y: 0 },
      velocity: { dx: 0, dy: 0 },
      delay,
      life,
      size: width,
      trail: segment,
      twinkle,
      points,
    });
    if (additive) this.light(particle);
    else this.front(particle);
  }

  light(particle: Particle): void {
    this.script.light.push(particle);
  }

  front(particle: Particle): void {
    this.script.front.push(particle);
  }

  back(particle: Particle): void {
    this.script.back.push(particle);
  }

  flash(time: number, color: RGBA, strength: number, life: number): void {
    this.script.flashes.push({ time, color, strength, life });
  }

  shake(time: number, amplitude: number, life: number, frequency = 28): void {
    const factor =
      this.intensity === 'subtle' ? 0.55 : this.intensity === 'epic' ? 1.25 : 1;
    this.script.shakes.push({
      time,
      amplitude: amplitude * this.scale * factor,
      life,
      frequency,
      phase: this.range(0, 6.28),
    });
  }

  confetti(
    origin: Point,
    velocity: Vector,
    time: number,
    palette: readonly RGBA[],
    gravity: number,
    drag: number,
  ): void {
    const shape =
      this.random.next() % 6n === 0n ? 2 : this.random.next() % 4n === 0n ? 1 : 0;
    this.front(
      makeParticle({
        kind: 'confetti',
        color: this.pick(palette),
        origin,
        velocity,
        gravity,
        drag,
        delay: time,
        life: this.range(2.4, 3.1),
        size: this.range(5, 8) * this.scale,
        trail: shape,
        spin: this.range(-7, 7),
        flip: this.range(1.2, 3.5),
        sway: this.range(6, 18) * this.scale,
        swayRate: this.range(2, 5),
        phase: this.range(0, 6.28),
      }),
    );
  }
}
