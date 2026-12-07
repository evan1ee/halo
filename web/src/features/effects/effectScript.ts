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
  | 'bolt'
  | 'ray'
  | 'ribbon';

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
  if (p.drag < 0.001) {
    x = p.origin.x + p.velocity.dx * age;
    y = p.origin.y + p.velocity.dy * age + 0.5 * p.gravity * age * age;
  } else {
    const reach = (1 - Math.exp(-p.drag * age)) / p.drag;
    x = p.origin.x + p.velocity.dx * reach;
    y = p.origin.y + (p.velocity.dy - p.gravity / p.drag) * reach + (p.gravity / p.drag) * age;
  }
  if (p.sway !== 0) x += p.sway * Math.sin(p.swayRate * age + p.phase);
  if (p.bob !== 0) y += p.bob * Math.cos(p.swayRate * 0.73 * age + p.phase);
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
  | 'arcade';

export interface Cue {
  time: number;
  kind: CueKind;
  intensity: number;
  pan: number;
  variation: bigint;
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
  | 'drop';

export type TextSpawn = 'burst' | 'bottom' | 'corners' | 'swirl' | 'windLeft' | 'top' | 'random';

export type TextDisperse =
  | 'gravity'
  | 'floatUp'
  | 'windRight'
  | 'flutterDown'
  | 'crackle'
  | 'wander';

export interface TextParticle {
  shape: TextShape;
  disperse: TextDisperse;
  color: RGBA;
  origin: Point;
  target: Point;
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

function dispersedPosition(p: TextParticle, dt: number): Point {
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
    const u = 1 - Math.pow(1 - age / p.assembleDuration, 3);
    const prevAge = Math.max(0, age - 0.04);
    const pu = 1 - Math.pow(1 - prevAge / p.assembleDuration, 3);
    const arc = p.arcHeight > 0 ? -Math.sin(u * Math.PI) * p.arcHeight : 0;
    const prevArc = p.arcHeight > 0 ? -Math.sin(pu * Math.PI) * p.arcHeight : 0;
    const x = p.origin.x + (p.target.x - p.origin.x) * u;
    const y = p.origin.y + (p.target.y - p.origin.y) * u + arc;
    const px = p.origin.x + (p.target.x - p.origin.x) * pu;
    const py = p.origin.y + (p.target.y - p.origin.y) * pu + prevArc;
    return {
      position: { x, y },
      previous: { x: px, y: py },
      alpha: Math.min(1, age / 0.14),
      scale: 0.65 + 0.35 * u,
    };
  }
  if (age < holdLocalEnd) {
    const bobAmp = p.shape === 'balloon' ? 1.3 : p.shape === 'firefly' ? 1.1 : 0.55;
    const x = p.target.x + Math.cos(time * 3.1 + p.phase) * bobAmp * 0.7;
    const y = p.target.y + Math.sin(time * 3.6 + p.phase) * bobAmp;
    let alpha = 1.0;
    if (p.shape === 'spark' || p.shape === 'firefly') {
      alpha = 0.7 + 0.3 * Math.sin(time * p.twinkleRate + p.phase);
    }
    const point = { x, y };
    return { position: point, previous: point, alpha, scale: 1.0 };
  }

  const dt = Math.max(0, age - holdLocalEnd);
  const pdt = Math.max(0, dt - 0.04);
  const disperseSpan = Math.max(0.2, p.life - holdLocalEnd);
  const prog = Math.min(1, dt / disperseSpan);
  const pos = dispersedPosition(p, dt);
  const prev = dispersedPosition(p, pdt);
  let alpha = Math.max(0, 1 - Math.pow(prog, 1.35));
  if (p.shape === 'spark') {
    alpha *= 0.45 + 0.55 * Math.sin(time * 26 + p.phase);
  }
  return { position: pos, previous: prev, alpha, scale: Math.max(0.3, 1 - prog * 0.35) };
}

export interface EffectScript {
  back: Particle[];
  light: Particle[];
  front: Particle[];
  textParticles: TextParticle[];
  textAdditive: boolean;
  flashes: Flash[];
  shakes: Shake[];
  cues: Cue[];
  glyphs: string[];
  backdrop: number;
  backdropColor: RGBA;
  duration: number;
}

export function createEmptyScript(): EffectScript {
  return {
    back: [],
    light: [],
    front: [],
    textParticles: [],
    textAdditive: false,
    flashes: [],
    shakes: [],
    cues: [],
    glyphs: [],
    backdrop: 0,
    backdropColor: rgb(0.02, 0.03, 0.1),
    duration: 0,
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

  cue(kind: CueKind, time: number, intensity: number, x: number): void {
    const level = intensity * intensityLoudness(this.intensity);
    this.script.cues.push({
      time,
      kind,
      intensity: Math.min(Math.max(level, 0), 1),
      pan: this.pan(x),
      variation: this.random.next(),
    });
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
