// Isolated, seeded prototype scenes for the six innovation areas. Each scene builds one synthetic script twice —
// "baseline" (no material / original motion) and "advanced" (opt-in material or motion) — and renders both with the
// production renderer, so the comparison isolates exactly one technique on identical particles.
import { drawEffectScript } from '../src/features/effects/effectRenderer';
import {
  createEmptyScript,
  makeParticle,
  particlePosition,
  rgb,
  type EffectScript,
  type Particle,
} from '../src/features/effects/effectScript';
import { SplitMix } from '../src/features/effects/splitMix';

export interface ProtoArgs { variant: string; t: number; seed: number; light: boolean; width: number; height: number }
export interface Prototype { variants: string[]; draw(ctx: CanvasRenderingContext2D, args: ProtoArgs): void }

type Build = (adv: boolean, W: number, H: number, r: SplitMix) => EffectScript;

function scene(build: Build): Prototype {
  const cache = new Map<string, EffectScript>();
  return {
    variants: ['baseline', 'advanced'],
    draw(ctx, a) {
      const key = `${a.variant}:${a.seed}:${a.width}`;
      let script = cache.get(key);
      if (!script) {
        script = build(a.variant === 'advanced', a.width, a.height, new SplitMix(BigInt(a.seed)));
        script.duration = 5;
        cache.set(key, script);
      }
      drawEffectScript(script, a.t, ctx, a.width, a.height, a.light);
    },
  };
}

const fire: Build = (adv, W, H, r) => {
  const s = createEmptyScript();
  s.backdrop = 0.7;
  s.backdropColor = rgb(0.04, 0.025, 0.09);
  const fx = W / 2;
  const fy = H * 0.62;
  s.back.push(makeParticle({ kind: 'glow', color: rgb(0.96, 0.34, 0.08), origin: { x: fx, y: fy }, velocity: { dx: 0, dy: 0 }, delay: 0, life: 4, size: 200 }));
  for (let i = 0; i < 14; i++) {
    s.back.push(makeParticle({
      kind: 'smoke', color: rgb(0.46, 0.46, 0.46), origin: { x: fx + r.range(-22, 22), y: fy - 60 },
      velocity: { dx: r.range(-14, 14), dy: -r.range(62, 118) }, drag: 0.6, delay: r.range(0.1, 2.2), life: r.range(1.4, 2.2),
      size: r.range(30, 56), sway: r.range(10, 22), swayRate: 1.6, phase: r.range(0, 6.28), material: adv ? 'billow' : undefined,
    }));
  }
  for (let i = 0; i < 22; i++) {
    const flame = makeParticle({
      kind: 'flame', color: i % 2 ? rgb(1, 0.64, 0.16) : rgb(0.96, 0.34, 0.08),
      origin: { x: fx + r.range(-34, 34), y: fy - r.range(4, 18) }, velocity: { dx: r.range(-8, 8), dy: -r.range(18, 48) },
      drag: 1.3, delay: r.range(0, 2.4), life: r.range(0.75, 1.3), size: r.range(20, 36), sway: r.range(3, 8), swayRate: 5.2,
      phase: r.range(0, 6.28), material: adv ? 'combustion' : undefined,
    });
    (i % 2 ? s.light : s.front).push(flame);
  }
  for (let i = 0; i < 60; i++) {
    s.light.push(makeParticle({
      kind: 'spark', color: r.pick([rgb(0.96, 0.34, 0.08), rgb(1, 0.64, 0.16), rgb(1, 0.88, 0.42)]),
      origin: { x: fx + r.range(-38, 38), y: fy - r.range(4, 34) }, velocity: { dx: r.range(-24, 24), dy: -r.range(88, 225) },
      drag: 0.9, delay: r.range(0, 2.4), life: r.range(0.95, 1.75), size: r.range(1.6, 3.2), trail: 0.06, twinkle: true,
      phase: r.range(0, 6.28), motion: { kind: 'wave', amplitude: r.range(12, 26), frequency: r.range(1.8, 3.4) },
      material: adv ? 'ember' : undefined,
    }));
  }
  return s;
};

const smoke: Build = (adv, W, H, r) => {
  const s = createEmptyScript();
  for (let i = 0; i < 18; i++) {
    s.back.push(makeParticle({
      kind: 'smoke', color: rgb(0.5, 0.5, 0.52), origin: { x: W / 2 + r.range(-16, 16), y: H * 0.8 },
      velocity: { dx: r.range(-18, 18), dy: -r.range(90, 140) }, drag: 0.5, delay: i * 0.14, life: r.range(2.0, 2.6),
      size: r.range(36, 60), sway: r.range(10, 20), swayRate: 1.4, phase: r.range(0, 6.28), material: adv ? 'billow' : undefined,
    }));
  }
  return s;
};

const snow: Build = (adv, W, H, r) => {
  const s = createEmptyScript();
  s.backdrop = 0.16;
  s.backdropColor = rgb(0.1, 0.16, 0.28);
  const gust = r.range(-26, 26);
  for (let i = 0; i < 118; i++) {
    const layer = i % 3;
    const crystal = layer === 2;
    const size = crystal ? r.range(6.8, 11.8) : layer === 0 ? r.range(1.8, 3.0) : r.range(3.6, 5.4);
    const fall = H * (layer === 0 ? r.range(0.12, 0.17) : layer === 1 ? r.range(0.17, 0.24) : r.range(0.22, 0.31));
    const p = makeParticle({
      kind: 'flake', color: crystal ? rgb(0.76, 0.88, 0.99) : rgb(0.8, 0.9, 0.99),
      origin: { x: W * r.range(-0.1, 1.1), y: H * r.range(-0.1, 0.5) }, velocity: { dx: gust * (0.65 + 0.35 * layer) + r.range(-10, 10), dy: fall },
      delay: r.range(0, 1), life: r.range(2.4, 2.85), size, trail: i % 3, twinkle: crystal, spin: crystal ? r.range(-0.95, 0.95) : 0,
      sway: r.range(9, 24), swayRate: r.range(0.55, 1.65), phase: r.range(0, 6.28),
    });
    if (adv) {
      // Depth: far flakes ride the gust less (parallax) and a shared gust front replaces most of the per-flake sway.
      p.motion = { kind: 'gust', strength: 46 * (0.45 + 0.4 * layer), rate: 1.25, lag: 0.006 };
      p.sway *= 0.45;
      if (crystal) p.flip = r.range(0.25, 0.6);
    }
    s.front.push(p);
  }
  if (adv) {
    for (let i = 0; i < 9; i++) {
      s.front.push(makeParticle({
        kind: 'flake', color: rgb(0.9, 0.95, 1), origin: { x: W * r.range(0, 1), y: H * r.range(-0.3, 0.4) },
        velocity: { dx: 10, dy: H * r.range(0.36, 0.48) }, delay: r.range(0, 1.6), life: r.range(1.8, 2.4), size: r.range(15, 24),
        phase: r.range(0, 6.28), material: 'defocus', motion: { kind: 'gust', strength: 80, rate: 1.25, lag: 0.006 },
      }));
    }
  }
  return s;
};

const leaf: Build = (adv, W, H, r) => {
  const s = createEmptyScript();
  const palette = [rgb(0.86, 0.36, 0.1), rgb(0.95, 0.62, 0.16), rgb(0.7, 0.2, 0.08)];
  for (let i = 0; i < 6; i++) {
    const p = makeParticle({
      kind: 'confetti', color: palette[i % 3]!, origin: { x: W * (0.12 + i * 0.15), y: H * 0.06 }, velocity: { dx: 6, dy: 74 },
      delay: 0, life: 4.8, size: 12, trail: 4, spin: r.range(-1.2, 1.2), flip: r.range(0.4, 0.9), sway: r.range(18, 34),
      swayRate: r.range(1.4, 2.2), phase: r.range(0, 6.28),
    });
    if (adv) {
      p.sway = 0;
      p.spin *= 0.15;
      p.motion = { kind: 'glide', amplitude: r.range(26, 40), rate: r.range(1.9, 2.5), lift: r.range(40, 62) };
    }
    s.front.push(p);
    // Faint path trace (dev evidence only): where this leaf has been, sampled every 0.05 s.
    const ghosts: Particle[] = [];
    for (let k = 1; k < 96; k++) {
      const pt = particlePosition(p, k * 0.05);
      ghosts.push(makeParticle({ kind: 'spark', color: rgb(0.5, 0.5, 0.5), origin: pt, velocity: { dx: 0, dy: 0 }, delay: k * 0.05, life: 5, size: 0.9 }));
    }
    s.light.push(...ghosts);
  }
  return s;
};

const light: Build = (adv, W, H, r) => {
  const s = createEmptyScript();
  s.backdrop = 0.82;
  s.backdropColor = rgb(0.04, 0.02, 0.08);
  // Same beam the production `spotlight` uses: aimed by phase, sweeping by spin, half-spread = trail.
  const origin = { x: W * 0.14, y: -12 };
  s.back.push(makeParticle({ kind: 'beam', color: rgb(1, 0.9, 0.58), origin, velocity: { dx: 0, dy: 0 }, delay: 0.05, life: 3.6, size: H * 0.95, trail: 0.28, spin: 0.1, phase: 1.18 }));
  if (adv) s.lights.push({ origin, angle: 1.18, spin: 0.1, spread: 0.28, reach: H * 0.95, start: 0.05, life: 3.6 });
  for (let i = 0; i < 110; i++) {
    s.light.push(makeParticle({
      kind: 'spark', color: rgb(1, 0.95, 0.85), origin: { x: W * r.unit(), y: H * r.unit() }, velocity: { dx: r.range(-6, 6), dy: r.range(-8, 8) },
      delay: r.range(0, 0.6), life: 3.6, size: r.range(0.9, 2.0), sway: r.range(4, 10), swayRate: r.range(0.6, 1.2), phase: r.range(0, 6.28),
      bob: r.range(3, 8), material: adv ? 'dust' : undefined,
    }));
  }
  return s;
};

const material: Build = (adv, W, H) => {
  const s = createEmptyScript();
  const gold = rgb(0.95, 0.74, 0.2);
  const silver = rgb(0.78, 0.8, 0.84);
  const paper = rgb(0.32, 0.62, 0.95);
  const rows = [gold, silver, paper];
  for (let row = 0; row < 3; row++) {
    for (let col = 0; col < 5; col++) {
      s.front.push(makeParticle({
        kind: 'confetti', color: rows[row]!, origin: { x: W * (0.14 + col * 0.18), y: H * (0.25 + row * 0.22) }, velocity: { dx: 0, dy: 0 },
        delay: 0, life: 5, size: 22, trail: row === 0 ? 6 : 0, spin: 0.3, flip: 0.55, phase: col * 0.63,
        material: adv ? (row === 2 ? 'paper' : 'foil') : undefined,
      }));
    }
  }
  return s;
};

export const PROTOTYPES: Record<string, Prototype> = {
  fire: scene(fire),
  smoke: scene(smoke),
  snow: scene(snow),
  leaf: scene(leaf),
  light: scene(light),
  material: scene(material),
};
