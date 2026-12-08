// Advanced effect primitives (Phase 2): combustion flames, cooling embers, billowing smoke, foil/paper flip shading,
// beam-lit dust and defocused near-field snow. Every function is a pure function of (particle, age) — no frame state —
// so frames stay scrubbable and identical to the Swift renderer (`EffectAdvanced.swift`), which mirrors this file.
import { rgbaCss, type LightCone, type Particle, type Point, type RGBA } from './effectScript';

/** Three incommensurate harmonics in [-1, 1]: flicker that never visibly repeats within a 5 s show. */
export function harmonicNoise(t: number, phase: number): number {
  return (
    0.5 * Math.sin(t * 11.3 + phase) +
    0.3 * Math.sin(t * 17.9 + phase * 1.7 + 0.9) +
    0.2 * Math.sin(t * 29.1 + phase * 0.6 + 2.3)
  );
}

const EMBER_STOPS: readonly [number, number, number, number][] = [
  [0.0, 0.32, 0.05, 0.02],
  [0.25, 0.84, 0.19, 0.05],
  [0.5, 1.0, 0.5, 0.12],
  [0.75, 1.0, 0.8, 0.36],
  [1.0, 1.0, 0.97, 0.86],
];

/** Approximate incandescent (black-body) colour for a normalised temperature: 1 = white-hot, 0 = dull ember. */
export function emberColor(heat: number): RGBA {
  const h = Math.min(1, Math.max(0, heat));
  for (let i = 1; i < EMBER_STOPS.length; i++) {
    const hi = EMBER_STOPS[i]!;
    if (h <= hi[0]) {
      const lo = EMBER_STOPS[i - 1]!;
      const u = (h - lo[0]) / (hi[0] - lo[0]);
      return { r: lo[1] + (hi[1] - lo[1]) * u, g: lo[2] + (hi[2] - lo[2]) * u, b: lo[3] + (hi[3] - lo[3]) * u, a: 1 };
    }
  }
  return { r: 1, g: 0.97, b: 0.86, a: 1 };
}

/** Ember heat over life: starts white-hot, cools quickly at first (radiative loss ∝ T⁴), then lingers as a red glow. */
export function emberHeat(progress: number): number {
  return Math.pow(Math.max(0, 1 - progress), 1.6);
}

function tracedTongue(ctx: CanvasRenderingContext2D, w: number, h: number, tipX: number, midX: number): void {
  // Base sits at y = 0.22·h (a rounded root), the tip at y = -0.78·h; widest just above the root, then a neck.
  const baseY = h * 0.22;
  const tipY = -h * 0.78;
  ctx.beginPath();
  ctx.moveTo(0, baseY);
  ctx.bezierCurveTo(w * 1.05, baseY - h * 0.02, w * 0.62 + midX, -h * 0.3, tipX, tipY);
  ctx.bezierCurveTo(-w * 0.5 + midX, -h * 0.32, -w * 1.05, baseY - h * 0.02, 0, baseY);
  ctx.closePath();
}

/**
 * A combustion flame: three nested tongues sharing one root — a translucent outer envelope, an orange mid flame and a
 * pale-yellow core that only fills the lower half. Each layer fades to transparent at its tip, so flames merge into one
 * burning body instead of reading as separate hard-edged drops, and stacked additive flames no longer clip to white.
 */
export function drawCombustionFlame(ctx: CanvasRenderingContext2D, p: Particle, age: number, progress: number): void {
  const side = p.size;
  const n1 = harmonicNoise(age, p.phase);
  const n2 = harmonicNoise(age * 0.83 + 3.1, p.phase * 1.3);
  const grow = Math.min(1, age / 0.14);
  const h = side * (2.25 + 0.42 * n1) * grow * (1 - 0.45 * progress);
  const w = side * (0.8 + 0.1 * n2) * (1 - 0.3 * progress);
  if (h <= 0.5) return;
  ctx.globalAlpha = Math.min(1, age / 0.08) * (progress < 0.7 ? 1 : (1 - progress) / 0.3);
  const tipX = side * 0.55 * n2;
  const midX = side * 0.22 * n1;

  // Outer envelope: the particle's own colour (deep orange/red), feathered at the tip.
  tracedTongue(ctx, w, h, tipX, midX);
  const outer = ctx.createLinearGradient(0, h * 0.22, tipX * 0.5, -h * 0.78);
  // The cooler envelope thins out first as a tongue dies, so a fading flame stays orange instead of turning to a dull drop.
  const envelope = 0.58 * (1 - 0.7 * progress);
  outer.addColorStop(0, rgbaCss(p.color, envelope));
  outer.addColorStop(0.45, rgbaCss(p.color, envelope * 0.8));
  outer.addColorStop(1, rgbaCss(p.color, 0));
  ctx.fillStyle = outer;
  ctx.fill();

  // Mid flame: hotter orange → yellow, 70 % of the envelope, tip feathered sooner.
  tracedTongue(ctx, w * 0.68, h * 0.78, tipX * 0.75, midX * 0.7);
  const mid = ctx.createLinearGradient(0, h * 0.2, 0, -h * 0.6);
  mid.addColorStop(0, 'rgba(255,200,70,0.95)');
  mid.addColorStop(0.5, 'rgba(255,146,34,0.7)');
  mid.addColorStop(1, 'rgba(255,110,20,0)');
  ctx.fillStyle = mid;
  ctx.fill();

  // Core: the hottest gas hugs the fuel, so it is short and base-anchored — never a white bulb in the middle.
  tracedTongue(ctx, w * 0.38, h * 0.42, tipX * 0.3, midX * 0.3);
  const core = ctx.createLinearGradient(0, h * 0.1, 0, -h * 0.33);
  core.addColorStop(0, 'rgba(255,246,200,0.9)');
  core.addColorStop(1, 'rgba(255,226,120,0)');
  ctx.fillStyle = core;
  ctx.fill();

  // Late in life the tongue necks and sheds a flamelet that rises and burns out above the tip.
  if (progress > 0.45) {
    const shed = (progress - 0.45) / 0.55;
    const fy = -h * 0.78 - side * 0.9 * shed;
    const fr = side * 0.26 * (1 - shed);
    if (fr > 0.3) {
      ctx.save();
      ctx.translate(tipX * 1.2, fy);
      tracedTongue(ctx, fr, fr * 2.4, fr * 0.3 * n1, 0);
      ctx.fillStyle = `rgba(255,150,40,${(0.6 * (1 - shed)).toFixed(3)})`;
      ctx.fill();
      ctx.restore();
    }
  }
}

function hash01(i: number, phase: number): number {
  const v = Math.sin(i * 12.9898 + phase * 78.233) * 43758.5453;
  return v - Math.floor(v);
}

/** Theme-aware smoke tone: lit grey reads against a dark veil, ink grey against white chat chrome. */
export function smokeTone(color: RGBA, lightMode: boolean): RGBA {
  const luma = 0.3 * color.r + 0.59 * color.g + 0.11 * color.b;
  const target = lightMode ? Math.min(luma, 0.44) : Math.max(luma, 0.55);
  const k = target / Math.max(0.01, luma);
  return { r: Math.min(1, color.r * k), g: Math.min(1, color.g * k), b: Math.min(1, color.b * k), a: color.a };
}

/**
 * A billowing smoke puff: five seeded lobes of different sizes around the centre, expanding like √t (fast at the
 * source, slowing as it entrains air), sheared upward (upper lobes lead and grow), and rolling about the centre — a
 * solid-body vortex term, the curl of ψ = r², so the roll adds no net expansion. Density falls off as (1-p)^1.3.
 */
export function drawBillowSmoke(
  ctx: CanvasRenderingContext2D,
  p: Particle,
  age: number,
  progress: number,
  center: Point,
  lightMode: boolean,
): void {
  const R = p.size * (0.45 + 1.15 * Math.sqrt(progress));
  // Five overlapping lobes sum to roughly the original three-disc puff's peak opacity, not double it.
  const density = (lightMode ? 0.15 : 0.13) * Math.pow(1 - progress, 1.3) * Math.min(1, age / 0.12);
  if (R <= 0.5 || density <= 0.003) return;
  const tone = smokeTone(p.color, lightMode);
  const roll = 0.55 * age + p.phase;
  for (let i = 0; i < 5; i++) {
    const a = roll + i * 2.39996 + p.phase * 1.7;
    const dist = R * (0.18 + 0.3 * hash01(i, p.phase));
    let lx = center.x + Math.cos(a) * dist;
    let ly = center.y + Math.sin(a) * dist * 0.8;
    const upper = ly < center.y;
    if (upper) ly -= R * 0.22 * progress;
    lx += Math.sin(age * 0.9 + i + p.phase) * R * 0.06;
    const r = R * (0.5 + 0.32 * hash01(i + 7, p.phase)) * (upper ? 1 + 0.18 * progress : 1);
    const la = density * (i === 0 ? 0.95 : 0.62);
    const grad = ctx.createRadialGradient(lx, ly, 0, lx, ly, r);
    grad.addColorStop(0, rgbaCss(tone, la));
    grad.addColorStop(0.55, rgbaCss(tone, la * 0.5));
    grad.addColorStop(1, rgbaCss(tone, 0));
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(lx, ly, r, 0, Math.PI * 2);
    ctx.fill();
  }
}

/** Flip-angle material shading for confetti. Paper: Lambert-like diffuse. Foil: diffuse plus a narrow specular glint. */
export function flipShade(color: RGBA, turn: number, material: 'paper' | 'foil'): RGBA {
  const facing = Math.abs(turn);
  const diffuse = material === 'foil' ? 0.5 + 0.5 * facing : 0.62 + 0.38 * facing;
  const glint = material === 'foil' ? Math.pow(facing, 18) : 0;
  return {
    r: Math.min(1, color.r * diffuse + glint * (1 - color.r * diffuse)),
    g: Math.min(1, color.g * diffuse + glint * (1 - color.g * diffuse)),
    b: Math.min(1, color.b * diffuse + glint * (1 - color.b * diffuse)),
    a: color.a,
  };
}

/** Light a cone gives a point at time t: Gaussian across the cone × gentle distance falloff × the beam's own envelope. */
export function beamIllumination(lights: readonly LightCone[], x: number, y: number, time: number): number {
  let best = 0;
  for (const l of lights) {
    const age = time - l.start;
    if (age < 0 || age > l.life) continue;
    const env = Math.pow(Math.sin((age / l.life) * Math.PI), 0.5);
    const dx = x - l.origin.x;
    const dy = y - l.origin.y;
    const dist = Math.hypot(dx, dy);
    if (dist > l.reach || dist < 0.001) continue;
    let diff = Math.atan2(dy, dx) - (l.angle + l.spin * age);
    diff = Math.atan2(Math.sin(diff), Math.cos(diff));
    const across = diff / Math.max(0.01, l.spread);
    const lit = Math.exp(-across * across * 1.6) * (1 - 0.55 * (dist / l.reach)) * env;
    if (lit > best) best = lit;
  }
  return best;
}

/** Defocused near-field snowflake: a faint, edge-less blur (no rim, so it never reads as a bubble), like a flake close to the lens. */
export function drawDefocusFlake(ctx: CanvasRenderingContext2D, p: Particle, lightMode: boolean): void {
  const r = p.size;
  const grad = ctx.createRadialGradient(0, 0, 0, 0, 0, r);
  const c = lightMode ? { r: 0.7, g: 0.8, b: 0.93, a: 1 } : { r: 0.92, g: 0.95, b: 1, a: 1 };
  const peak = lightMode ? 0.26 : 0.2;
  grad.addColorStop(0, rgbaCss(c, peak));
  grad.addColorStop(0.45, rgbaCss(c, peak * 0.7));
  grad.addColorStop(1, rgbaCss(c, 0));
  ctx.fillStyle = grad;
  ctx.beginPath();
  ctx.arc(0, 0, r, 0, Math.PI * 2);
  ctx.fill();
}
