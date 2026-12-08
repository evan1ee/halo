import {
  type EffectStage,
  type Point,
  type RGBA,
  type Vector,
  makeParticle,
  rgb,
  white,
} from '../effectScript';

const ZERO: Vector = { dx: 0, dy: 0 };

const COLOR_BROWN = rgb(0.64, 0.52, 0.37);
const COLOR_RED = rgb(1, 0.23, 0.19);
const COLOR_GREEN = rgb(0.2, 0.78, 0.35);
const COLOR_ORANGE = rgb(1, 0.58, 0);
const COLOR_BLACK = rgb(0, 0, 0);
const COLOR_PURPLE = rgb(0.69, 0.32, 0.87);
const COLOR_YELLOW = rgb(1, 0.8, 0);
const COLOR_PINK = rgb(1, 0.18, 0.33);
const COLOR_MINT = rgb(0, 0.78, 0.75);
const COLOR_INDIGO = rgb(0.35, 0.34, 0.84);

function withAlpha(color: RGBA, a: number): RGBA {
  return { ...color, a };
}

// MARK: - Mood (4)

/** `rainbow`: luminous prism ribbons sweep across the sky surrounded by soft mist sparkles. */
function rainbow(stage: EffectStage): void {
  const { width, height, scale } = stage;
  const prism = [
    rgb(1, 0.3, 0.34),
    rgb(1, 0.62, 0.18),
    rgb(1, 0.88, 0.24),
    rgb(0.24, 0.84, 0.48),
    rgb(0.22, 0.72, 1),
    rgb(0.6, 0.42, 1),
  ] as const;
  const prismWithWhite = [...prism, white()] as const;

  const archCenter: Point = { x: width / 2, y: height * 0.62 };
  for (let index = 0; index < prism.length; index++) {
    const color = prism[index]!;
    stage.back(
      makeParticle({
        kind: 'arc',
        color,
        origin: archCenter,
        velocity: ZERO,
        delay: 0.06 + index * 0.08,
        life: stage.range(3.1, 3.5),
        size: width * 0.72 - index * 16 * scale,
        trail: Math.PI * 0.88,
        sway: 14 * scale,
        phase: -Math.PI / 2,
      }),
    );
  }
  for (let i = 0; i < stage.count(65); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(prismWithWhite),
        origin: { x: width * stage.unit(), y: height * stage.range(0.15, 0.72) },
        velocity: { dx: stage.range(-18, 18) * scale, dy: -stage.range(8, 30) * scale },
        delay: stage.range(0.2, 2.2),
        life: stage.range(1.1, 1.8),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(22); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: white(),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.16, 0.65) },
        velocity: ZERO,
        delay: stage.range(0.35, 2.6),
        life: stage.range(0.6, 1.0),
        size: stage.range(4, 8) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('breeze', 0.05, 0.42, width * 0.3);
  stage.cue('harp', 0.25, 0.6, width / 2, 1.05);
  stage.cue('windChime', 1.25, 0.48, width * 0.65, 1.15);
}

/** `cozy_steam`: warm coffee-house glow and rising curled wisps of steam. */
function cozySteam(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['☕️'];
  const center: Point = { x: width / 2, y: height * 0.62 };
  const warm = [
    rgb(1, 0.8, 0.52),
    rgb(0.92, 0.62, 0.34),
    rgb(1, 0.93, 0.82),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: warm[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.4,
      size: 200 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_BROWN,
      origin: { x: center.x, y: center.y + 44 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.3,
      size: 96 * scale,
      trail: 0,
      motion: { kind: 'spring', target: center, stiffness: 5.5, damping: 3.8 },
    }),
  );

  const steamColors = [warm[2], white()] as const;
  for (let i = 0; i < stage.count(48); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: stage.pick(steamColors),
        origin: { x: center.x + stage.range(-34, 34) * scale, y: center.y - 26 * scale },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -height * stage.range(0.16, 0.28) },
        delay: stage.range(0.1, 2.1),
        life: stage.range(1.6, 2.4),
        size: stage.range(20, 46) * scale,
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(14, 28) * scale, frequency: stage.range(1.5, 2.8) },
      }),
    );
  }
  for (let i = 0; i < stage.count(35); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.15, 0.85), y: height * stage.range(0.25, 0.8) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(15, 45) * scale },
        delay: stage.range(0.2, 2.2),
        life: stage.range(1.2, 2.0),
        size: stage.range(1.2, 2.4) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('breeze', 0.1, 0.38, center.x);
  stage.cue('windChime', 0.65, 0.48, center.x, 0.86);
  stage.cue('shimmer', 1.7, 0.38, center.x);
}

/** `sleepy_zzz`: dreamy indigo twilight with drifting Zzz glyphs, fluffy clouds, and gentle starlight. */
function sleepyZzz(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['😴', '💤'];
  stage.script.backdrop = 0.54;
  stage.script.backdropColor = rgb(0.04, 0.05, 0.16);
  const dream = [
    rgb(0.72, 0.78, 1),
    rgb(0.86, 0.74, 1),
    rgb(1, 0.94, 0.7),
  ] as const;

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: { x: width * 0.48, y: height * 0.58 },
      velocity: ZERO,
      delay: 0.05,
      life: 3.4,
      size: 88 * scale,
      trail: 0,
    }),
  );
  const zzzCount = Math.max(6, stage.count(12));
  for (let index = 0; index < zzzCount; index++) {
    const delay = 0.2 + index * 0.24;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: white(),
        origin: { x: width * stage.range(0.45, 0.62), y: height * 0.52 },
        velocity: { dx: stage.range(12, 40) * scale, dy: -height * stage.range(0.14, 0.22) },
        delay,
        life: stage.range(1.8, 2.4),
        size: stage.range(26, 48) * scale,
        trail: 1,
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(12, 24) * scale, frequency: stage.range(1.2, 2.2) },
      }),
    );
  }
  for (let i = 0; i < stage.count(10); i++) {
    stage.front(
      makeParticle({
        kind: 'note',
        color: dream[1],
        origin: { x: width * stage.range(0.2, 0.8), y: height * stage.range(0.35, 0.72) },
        velocity: { dx: stage.range(-10, 14) * scale, dy: -stage.range(24, 48) * scale },
        delay: stage.range(0.35, 2.3),
        life: stage.range(1.4, 2.0),
        size: stage.range(10, 15) * scale,
        sway: 10 * scale,
        swayRate: 1.6,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(50); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(dream),
        origin: { x: width * stage.unit(), y: height * stage.range(0.05, 0.82) },
        velocity: ZERO,
        delay: stage.range(0, 1.4),
        life: stage.range(2.2, 3.2),
        size: stage.range(0.9, 2.0) * scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(18); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: dream[0],
        origin: { x: width * stage.unit(), y: height * stage.range(0.65, 0.96) },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(4, 14) * scale },
        delay: stage.range(0, 1.0),
        life: stage.range(2.6, 3.4),
        size: stage.range(55, 105) * scale,
      }),
    );
  }

  stage.cue('lullaby', 0.15, 0.52, width / 2, 0.85);
  stage.cue('breeze', 0.8, 0.32, width * 0.4);
  stage.cue('windChime', 1.85, 0.38, width * 0.6, 0.78);
}

/** `steam_puff`: dramatic red heat haze and twin jets of white steam puffing out from both sides. */
function steamPuff(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['😤'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const heat = [rgb(1, 0.28, 0.18), rgb(1, 0.58, 0.18)] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: heat[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 2.8,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_RED,
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: 2.9,
      size: 108 * scale,
      trail: 0,
      beats: [0.35, 1.05, 1.75],
    }),
  );

  for (const puffTime of [0.35, 1.05, 1.75]) {
    stage.shake(puffTime, 5.0, 0.22, 34);
    stage.front(
      makeParticle({
        kind: 'flame',
        color: heat[0],
        origin: { x: center.x, y: center.y - 44 * scale },
        velocity: { dx: 0, dy: -50 * scale },
        delay: puffTime,
        life: 0.45,
        size: 20 * scale,
        phase: puffTime * 5,
      }),
    );
    for (const dir of [-1.0, 1.0]) {
      for (let i = 0; i < stage.count(14); i++) {
        stage.back(
          makeParticle({
            kind: 'smoke',
            color: white(1, 0.85),
            origin: { x: center.x + dir * 28 * scale, y: center.y + 8 * scale },
            velocity: {
              dx: dir * stage.range(130, 280) * scale,
              dy: stage.range(-65, 25) * scale,
            },
            drag: 1.8,
            delay: puffTime + stage.range(0, 0.16),
            life: stage.range(0.8, 1.3),
            size: stage.range(22, 46) * scale,
          }),
        );
      }
      for (let i = 0; i < stage.count(10); i++) {
        stage.light(
          makeParticle({
            kind: 'spark',
            color: stage.pick(heat),
            origin: { x: center.x + dir * 28 * scale, y: center.y + 6 * scale },
            velocity: {
              dx: dir * stage.range(140, 260) * scale,
              dy: stage.range(-80, 40) * scale,
            },
            drag: 2.0,
            delay: puffTime + stage.range(0, 0.12),
            life: stage.range(0.45, 0.8),
            size: stage.range(1.6, 3.0) * scale,
            twinkle: true,
          }),
        );
      }
    }
  }

  stage.cue('fire', 0.32, 0.65, center.x);
  stage.cue('fizz', 0.38, 0.72, center.x);
  stage.cue('honk', 1.05, 0.65, center.x, 0.78);
  stage.cue('fizz', 1.12, 0.65, center.x);
  stage.cue('pop', 1.75, 0.7, center.x, 0.88);
}

// MARK: - Nature & Seasons (5)

/** `ocean_wave`: translucent turquoise wave bands cresting across the screen with sea-foam bubbles and spray. */
function oceanWave(stage: EffectStage): void {
  const { width, height, scale } = stage;
  const sea = [
    rgb(0.08, 0.56, 0.84),
    rgb(0.14, 0.76, 0.82),
    rgb(0.66, 0.94, 0.98),
    white(),
  ] as const;

  for (let index = 0; index < 4; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: sea[index % 3]!,
        origin: { x: 0, y: height * (0.42 + index * 0.11) },
        velocity: { dx: 0, dy: -height * stage.range(0.05, 0.09) },
        delay: index * 0.2,
        life: stage.range(2.8, 3.4),
        size: height * stage.range(0.16, 0.24),
        sway: stage.range(16, 30) * scale,
        swayRate: stage.range(1.6, 2.6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const foamPalette = [sea[2], white()] as const;
  for (let i = 0; i < stage.count(55); i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(foamPalette),
        origin: { x: width * stage.unit(), y: height * stage.range(0.45, 1.02) },
        velocity: { dx: stage.range(-25, 35) * scale, dy: -height * stage.range(0.14, 0.3) },
        delay: stage.range(0.15, 2.0),
        life: stage.range(1.4, 2.2),
        size: stage.range(4, 12) * scale,
        sway: stage.range(6, 16) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(65); i++) {
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withAlpha(stage.pick(foamPalette), 0.75),
        origin: { x: width * stage.unit(), y: height * stage.range(0.32, 0.68) },
        velocity: { dx: stage.range(40, 140) * scale, dy: -stage.range(60, 160) * scale },
        gravity: height * 0.45,
        delay: stage.range(0.2, 2.0),
        life: stage.range(0.8, 1.4),
        size: stage.range(1.4, 2.6) * scale,
        trail: 0.05,
      }),
    );
  }

  stage.cue('splash', 0.12, 0.82, width * 0.32);
  stage.cue('breeze', 0.25, 0.5, width / 2);
  stage.cue('splash', 1.05, 0.68, width * 0.68);
  stage.cue('fizz', 1.35, 0.48, width * 0.6);
}

/** `dandelion_wishes`: fluffy white dandelion seeds lift off from the bottom-left and drift softly across the sky. */
function dandelionWishes(stage: EffectStage): void {
  const { width, height, scale } = stage;
  const wish = [white(), rgb(1, 0.97, 0.84), rgb(0.9, 0.96, 1)] as const;
  const origin: Point = { x: width * 0.16, y: height * 0.76 };

  stage.back(
    makeParticle({
      kind: 'glow',
      color: wish[1],
      origin,
      velocity: ZERO,
      delay: 0,
      life: 3.0,
      size: 140 * scale,
    }),
  );
  for (let i = 0; i < stage.count(80); i++) {
    const startPt: Point = {
      x: origin.x + stage.range(-24, 34) * scale,
      y: origin.y + stage.range(-34, 24) * scale,
    };
    const c1: Point = { x: width * stage.range(0.32, 0.56), y: height * stage.range(0.32, 0.66) };
    const c2: Point = { x: width * stage.range(0.62, 0.88), y: height * stage.range(0.12, 0.48) };
    const endPt: Point = { x: width * stage.range(0.95, 1.15), y: height * stage.range(-0.08, 0.42) };
    stage.front(
      makeParticle({
        kind: 'flake',
        color: stage.pick(wish),
        origin: startPt,
        velocity: ZERO,
        delay: stage.range(0, 1.55),
        life: stage.range(2.3, 3.2),
        size: stage.range(3.5, 7.2) * scale,
        phase: stage.range(0, 6.28),
        motion: { kind: 'bezier', control1: c1, control2: c2, target: endPt },
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: wish[1],
        origin: { x: width * stage.range(0.15, 0.95), y: height * stage.range(0.12, 0.78) },
        velocity: ZERO,
        delay: stage.range(0.4, 2.8),
        life: stage.range(0.6, 1.0),
        size: stage.range(4, 8) * scale,
        spin: stage.range(-1.5, 1.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('breeze', 0.05, 0.52, width * 0.25);
  stage.cue('windChime', 0.55, 0.48, width * 0.55, 1.28);
  stage.cue('harp', 1.55, 0.42, width * 0.75, 1.15);
}

/** `lucky_clovers`: emerald four-leaf clovers swirl across the screen with bright green and gold glints. */
function luckyClovers(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🍀'];
  const emerald = [
    rgb(0.14, 0.76, 0.36),
    rgb(0.34, 0.88, 0.46),
    rgb(0.08, 0.58, 0.26),
    rgb(1, 0.86, 0.32),
  ] as const;

  const cloverCount = Math.max(8, stage.count(18));
  for (let i = 0; i < cloverCount; i++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_GREEN,
        origin: { x: -35 * scale, y: height * stage.range(0.08, 0.86) },
        velocity: { dx: width * stage.range(0.32, 0.58), dy: stage.range(-35, 55) * scale },
        delay: stage.range(0, 1.6),
        life: stage.range(2.2, 3.0),
        size: stage.range(34, 56) * scale,
        trail: 0,
        spin: stage.range(-3, 3),
        sway: stage.range(10, 22) * scale,
        swayRate: stage.range(1.8, 3.2),
        phase: stage.range(0, 6.28),
        bob: stage.range(12, 24) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(65); i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(emerald),
        origin: { x: width * stage.range(-0.08, 0.9), y: height * stage.range(-0.05, 0.85) },
        velocity: { dx: width * stage.range(0.18, 0.38), dy: stage.range(-20, 60) * scale },
        delay: stage.range(0, 1.7),
        life: stage.range(1.9, 2.8),
        size: stage.range(6.5, 11) * scale,
        trail: i % 4 === 0 ? 6 : 5,
        spin: stage.range(-4, 4),
        flip: stage.range(1.0, 2.4),
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(10, 22) * scale, frequency: stage.range(1.8, 3.2) },
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: emerald[3],
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.88) },
        velocity: ZERO,
        delay: stage.range(0.25, 2.7),
        life: stage.range(0.55, 0.95),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('breeze', 0.05, 0.45, width * 0.25);
  stage.cue('harp', 0.48, 0.52, width / 2, 1.12);
  stage.cue('windChime', 1.45, 0.46, width * 0.72, 1.2);
}

/** `spooky_bats`: an amber harvest moon glows behind a flock of flapping bats swooping across the night sky. */
function spookyBats(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎃', '🦇'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.06, 0.03, 0.1);
  const moon: Point = { x: width * 0.72, y: height * 0.24 };
  const halloween = [
    rgb(1, 0.52, 0.1),
    rgb(0.66, 0.28, 0.94),
    rgb(1, 0.78, 0.28),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: halloween[0],
      origin: moon,
      velocity: ZERO,
      delay: 0.05,
      life: 3.4,
      size: 165 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'arc',
      color: halloween[2],
      origin: moon,
      velocity: ZERO,
      delay: 0.08,
      life: 3.3,
      size: 72 * scale,
      trail: Math.PI * 2,
      sway: 5 * scale,
      phase: 0,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_ORANGE,
      origin: { x: width / 2, y: height * 0.74 },
      velocity: ZERO,
      delay: 0.1,
      life: 3.2,
      size: 84 * scale,
      trail: 0,
      beats: [0.5, 1.5],
    }),
  );
  const batCount = Math.max(8, stage.count(18));
  for (let i = 0; i < batCount; i++) {
    const fromLeft = stage.chance(0.5);
    const y0 = height * stage.range(0.14, 0.66);
    const startPt: Point = { x: fromLeft ? -35 * scale : width + 35 * scale, y: y0 };
    const endPt: Point = {
      x: fromLeft ? width + 40 * scale : -40 * scale,
      y: y0 - stage.range(20, 90) * scale,
    };
    const c1: Point = { x: width * stage.range(0.25, 0.45), y: y0 + stage.range(-80, 60) * scale };
    const c2: Point = { x: width * stage.range(0.55, 0.78), y: y0 + stage.range(-90, 50) * scale };
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_BLACK,
        origin: startPt,
        velocity: ZERO,
        delay: stage.range(0.05, 1.6),
        life: stage.range(1.5, 2.3),
        size: stage.range(32, 54) * scale,
        trail: 1,
        phase: stage.range(0, 6.28),
        motion: { kind: 'bezier', control1: c1, control2: c2, target: endPt },
      }),
    );
  }
  for (let i = 0; i < stage.count(50); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(halloween),
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.9) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(20, 65) * scale },
        delay: stage.range(0.1, 2.3),
        life: stage.range(0.8, 1.5),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('swoosh', 0.15, 0.75, width * 0.25);
  stage.cue('thunder', 0.55, 0.7, width * 0.7);
  stage.cue('vortex', 1.2, 0.45, width * 0.5, 0.85);
}

/** `holiday_lights`: warm red, green, and gold fairy lights twinkle across garlands with soft falling snow. */
function holidayLights(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.03, 0.06, 0.1);
  const bulbs = [
    rgb(1, 0.24, 0.24),
    rgb(0.18, 0.86, 0.42),
    rgb(1, 0.82, 0.24),
    rgb(0.36, 0.78, 1),
  ] as const;

  // Three draped garlands of glowing lights across the screen.
  const perRow = Math.max(6, stage.count(14));
  for (let row = 0; row < 3; row++) {
    const baseY = height * (0.14 + row * 0.16);
    for (let idx = 0; idx < perRow; idx++) {
      const u = idx / Math.max(1, perRow - 1);
      const x = width * (0.04 + u * 0.92);
      const drape = Math.sin(u * Math.PI) * 34 * scale;
      const color = bulbs[(idx + row) % bulbs.length]!;
      const pt: Point = { x, y: baseY + drape };
      const delay = row * 0.15 + u * 0.35;
      stage.back(
        makeParticle({
          kind: 'glow',
          color,
          origin: pt,
          velocity: ZERO,
          delay,
          life: 3.1,
          size: 28 * scale,
        }),
      );
      stage.light(
        makeParticle({
          kind: 'spark',
          color,
          origin: pt,
          velocity: ZERO,
          delay,
          life: 3.1,
          size: stage.range(3.2, 4.8) * scale,
          twinkle: true,
        }),
      );
    }
  }
  for (let i = 0; i < stage.count(55); i++) {
    const crystal = i % 4 === 0;
    stage.front(
      makeParticle({
        kind: 'flake',
        color: white(),
        origin: { x: width * stage.unit(), y: -stage.range(10, 120) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: height * stage.range(0.16, 0.28) },
        delay: stage.range(0, 1.8),
        life: stage.range(2.2, 3.0),
        size: (crystal ? stage.range(5, 8) : stage.range(2.2, 4.4)) * scale,
        twinkle: crystal,
        spin: crystal ? stage.range(-1.2, 1.2) : 0,
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(1.4, 2.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('windChime', 0.15, 0.52, width * 0.3, 1.22);
  stage.cue('lullaby', 0.85, 0.48, width * 0.6, 1.08);
  stage.cue('shimmer', 2.2, 0.45, width / 2);
}

// MARK: - Magic (4)

/** `crystal_aura`: concentric violet & cyan mystic rings expand from a glowing crystal ball amid floating sparks. */
function crystalAura(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🔮'];
  stage.script.backdrop = 0.64;
  stage.script.backdropColor = rgb(0.05, 0.02, 0.14);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const mystic = [
    rgb(0.68, 0.36, 1),
    rgb(0.32, 0.82, 1),
    rgb(1, 0.48, 0.9),
    white(),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: mystic[0],
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.5,
      size: 190 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_PURPLE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.4,
      size: 102 * scale,
      trail: 0,
      beats: [0.5, 1.4, 2.3],
    }),
  );
  const ringTimes = [0.4, 1.0, 1.6, 2.2];
  for (let i = 0; i < ringTimes.length; i++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: mystic[i % mystic.length]!,
        origin: center,
        velocity: ZERO,
        delay: ringTimes[i]!,
        life: 1.15,
        size: 195 * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(72); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const reach = stage.range(42, 165) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(mystic),
        origin: center,
        velocity: ZERO,
        delay: stage.range(0.1, 1.9),
        life: stage.range(1.4, 2.3),
        size: stage.range(1.5, 3.0) * scale,
        twinkle: true,
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: reach,
          radialVelocity: stage.range(-12, 18) * scale,
          angularVelocity: stage.range(1.4, 2.8),
        },
      }),
    );
  }
  for (let i = 0; i < stage.count(24); i++) {
    stage.front(
      makeParticle({
        kind: 'shard',
        color: stage.pick(mystic),
        origin: { x: width * stage.unit(), y: height * stage.range(0.12, 0.85) },
        velocity: ZERO,
        delay: stage.range(0.2, 2.7),
        life: stage.range(0.6, 1.0),
        size: stage.range(4.5, 9.5) * scale,
        twinkle: true,
        spin: stage.range(-2.5, 2.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('breeze', 0.08, 0.42, center.x);
  stage.cue('harp', 0.38, 0.56, center.x, 0.85);
  stage.cue('windChime', 1.45, 0.48, center.x, 1.05);
}

/** `magic_wand`: a glittering wand sweeps diagonally across the screen leaving a glowing stardust ribbon and burst. */
function magicWand(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🪄'];
  stage.script.backdrop = 0.46;
  stage.script.backdropColor = rgb(0.04, 0.03, 0.14);
  const magic = [
    rgb(1, 0.88, 0.36),
    rgb(0.72, 0.5, 1),
    rgb(0.42, 0.88, 1),
    white(),
  ] as const;

  const sweepStart: Point = { x: width * 0.12, y: height * 0.68 };
  const sweepEnd: Point = { x: width * 0.82, y: height * 0.28 };
  const burstAt = 0.75;

  const c1: Point = { x: width * 0.32, y: height * 0.24 };
  const c2: Point = { x: width * 0.62, y: height * 0.52 };
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: sweepStart,
      velocity: ZERO,
      delay: 0.05,
      life: burstAt + 0.35,
      size: 78 * scale,
      trail: 0,
      spin: -0.6,
      motion: { kind: 'bezier', control1: c1, control2: c2, target: sweepEnd },
    }),
  );

  // Glittering arc trail along the sweep path.
  for (let i = 0; i < stage.count(95); i++) {
    const u = stage.unit();
    const pt: Point = {
      x: sweepStart.x + (sweepEnd.x - sweepStart.x) * u + stage.range(-14, 14) * scale,
      y:
        sweepStart.y +
        (sweepEnd.y - sweepStart.y) * u -
        Math.sin(u * Math.PI) * 55 * scale +
        stage.range(-14, 14) * scale,
    };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(magic),
        origin: pt,
        velocity: { dx: stage.range(-35, 35) * scale, dy: stage.range(-20, 60) * scale },
        gravity: 40 * scale,
        drag: 1.2,
        delay: 0.08 + u * burstAt,
        life: stage.range(1.1, 2.0),
        size: stage.range(1.6, 3.4) * scale,
        twinkle: true,
      }),
    );
  }
  // Finale burst at the wand tip.
  stage.light(
    makeParticle({
      kind: 'flash',
      color: magic[0],
      origin: sweepEnd,
      velocity: ZERO,
      delay: burstAt,
      life: 0.4,
      size: 155 * scale,
    }),
  );
  for (let i = 0; i < stage.count(34); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(70, 240) * scale;
    stage.front(
      makeParticle({
        kind: i % 2 === 0 ? 'shard' : 'star',
        color: stage.pick(magic),
        origin: sweepEnd,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: burstAt + stage.range(0, 0.18),
        life: stage.range(0.9, 1.6),
        size: stage.range(5, 11) * scale,
        twinkle: true,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('swoosh', 0.1, 0.72, width * 0.25);
  stage.cue('sparklePing', burstAt, 0.82, sweepEnd.x, 1.3);
  stage.cue('harp', burstAt + 0.1, 0.62, sweepEnd.x, 1.18);
}

/** `ufo_beam`: a UFO zips across the top, hovers briefly to cast a neon tractor beam, and lifts glowing alien orbs. */
function ufoBeam(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🛸'];
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.02, 0.06, 0.1);
  const hover: Point = { x: width * 0.5, y: height * 0.24 };
  const alien = [
    rgb(0.22, 1, 0.62),
    rgb(0.26, 0.9, 1),
    rgb(0.72, 1, 0.44),
  ] as const;
  const beamStart = 0.55;

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_GREEN,
      origin: { x: -55 * scale, y: hover.y },
      velocity: ZERO,
      delay: 0,
      life: 3.3,
      size: 96 * scale,
      trail: 0,
      sway: 10 * scale,
      swayRate: 3.2,
      bob: 6 * scale,
      motion: { kind: 'spring', target: hover, stiffness: 6.0, damping: 3.4 },
    }),
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: alien[0],
      origin: { x: hover.x, y: hover.y + 18 * scale },
      velocity: { dx: 0, dy: 1 },
      delay: beamStart,
      life: 2.4,
      size: height * 0.78,
      trail: 0.24,
      sway: 0.04,
      swayRate: 2.2,
      phase: 0,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: alien[0],
      origin: { x: hover.x, y: height * 0.52 },
      velocity: ZERO,
      delay: beamStart,
      life: 2.3,
      size: 175 * scale,
    }),
  );

  // Tractor beam rings descending & glowing orbs floating up inside the beam.
  for (let i = 0; i < 5; i++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: alien[i % 2]!,
        origin: { x: hover.x, y: hover.y + 40 * scale },
        velocity: { dx: 0, dy: height * 0.22 },
        delay: beamStart + i * 0.32,
        life: 1.4,
        size: 115 * scale,
        flip: 0.35,
      }),
    );
  }
  for (let i = 0; i < stage.count(65); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(alien),
        origin: { x: hover.x + stage.range(-75, 75) * scale, y: height * stage.range(0.55, 0.96) },
        velocity: { dx: stage.range(-18, 18) * scale, dy: -height * stage.range(0.26, 0.44) },
        delay: beamStart + stage.range(0, 1.5),
        life: stage.range(1.1, 1.8),
        size: stage.range(1.8, 3.8) * scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(20); i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(alien),
        origin: { x: hover.x + stage.range(-55, 55) * scale, y: height * stage.range(0.6, 0.92) },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -height * stage.range(0.22, 0.36) },
        delay: beamStart + stage.range(0.1, 1.3),
        life: stage.range(1.2, 1.9),
        size: stage.range(5, 11) * scale,
      }),
    );
  }

  stage.cue('swoosh', 0.08, 0.7, width * 0.2);
  stage.cue('vortex', beamStart, 0.75, hover.x, 1.2);
  stage.cue('glitch', beamStart + 0.45, 0.55, hover.x, 1.1);
}

/** `comet`: a massive cyan-and-gold comet streaks diagonally across the night sky with a blazing tail and stardust wake. */
function comet(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.66;
  stage.script.backdropColor = rgb(0.02, 0.03, 0.11);
  const palette = [rgb(0.45, 0.92, 1), rgb(1, 0.86, 0.42), white()] as const;
  const start: Point = { x: -width * 0.08, y: height * 0.18 };
  const vx = width * 1.15;
  const vy = height * 0.48;

  stage.light(
    makeParticle({
      kind: 'comet',
      color: palette[0],
      origin: start,
      velocity: { dx: vx, dy: vy },
      delay: 0.18,
      life: 1.15,
      size: 7.5 * scale,
      trail: 0.24,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'comet',
      color: palette[1],
      origin: { x: start.x - 10 * scale, y: start.y + 8 * scale },
      velocity: { dx: vx * 0.96, dy: vy * 0.96 },
      delay: 0.22,
      life: 1.15,
      size: 5.5 * scale,
      trail: 0.2,
    }),
  );
  stage.flash(0.55, palette[0], 0.3, 0.35);
  stage.shake(0.55, 5.5, 0.28, 24);

  for (let i = 0; i < stage.count(120); i++) {
    const u = stage.unit();
    const t = 0.22 + u * 0.95;
    const pos: Point = {
      x: start.x + vx * u + stage.range(-14, 14) * scale,
      y: start.y + vy * u + stage.range(-14, 14) * scale,
    };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(palette),
        origin: pos,
        velocity: {
          dx: -vx * stage.range(0.06, 0.18) + stage.range(-30, 30) * scale,
          dy: -vy * stage.range(0.06, 0.18) + stage.range(-20, 45) * scale,
        },
        drag: 1.2,
        delay: t,
        life: stage.range(1.2, 2.2),
        size: stage.range(1.4, 3.2) * scale,
        trail: 0.04,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(palette),
        origin: { x: width * stage.unit(), y: height * stage.range(0.08, 0.85) },
        velocity: ZERO,
        delay: stage.range(0.3, 2.7),
        life: stage.range(0.6, 1.0),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('swoosh', 0.15, 0.85, width * 0.2);
  stage.cue('bassDrop', 0.55, 0.82, width * 0.55, 1.05);
  stage.cue('sparklePing', 0.92, 0.6, width * 0.8, 1.2);
}

// MARK: - Support (4)

/** `standing_ovation`: rhythmic clapping hands rise along the bottom with expanding applause rings and golden sparkles. */
function standingOvation(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['👏'];
  const gold = [rgb(1, 0.84, 0.34), rgb(1, 0.66, 0.24), white()] as const;

  for (const side of [-1, 1]) {
    stage.back(
      makeParticle({
        kind: 'beam',
        color: gold[0],
        origin: { x: side < 0 ? 0 : width, y: 0 },
        velocity: { dx: -side * 0.45, dy: 0.9 },
        delay: 0.1,
        life: 2.6,
        size: height * 1.1,
        trail: 0.16,
        sway: 0.08,
        swayRate: 1.2,
        phase: side,
      }),
    );
  }
  const handCount = Math.max(8, stage.count(18));
  for (let i = 0; i < handCount; i++) {
    const x = width * stage.range(0.08, 0.92);
    const delay = stage.range(0, 1.5);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_YELLOW,
        origin: { x, y: height * stage.range(0.55, 0.92) },
        velocity: { dx: stage.range(-16, 16) * scale, dy: -height * stage.range(0.18, 0.3) },
        delay,
        life: stage.range(1.6, 2.3),
        size: stage.range(42, 62) * scale,
        trail: 0,
        beats: [0.25, 0.65, 1.05],
      }),
    );
  }
  for (const clapTime of [0.2, 0.52, 0.84, 1.16, 1.48]) {
    const x = width * stage.range(0.22, 0.78);
    stage.front(
      makeParticle({
        kind: 'ring',
        color: gold[0],
        origin: { x, y: height * stage.range(0.45, 0.72) },
        velocity: ZERO,
        delay: clapTime,
        life: 0.7,
        size: 115 * scale,
      }),
    );
    stage.cue('clap', clapTime, stage.range(0.65, 0.9), x);
  }
  for (let i = 0; i < stage.count(60); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(gold),
        origin: { x: width * stage.unit(), y: height * stage.range(0.35, 0.95) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(60, 160) * scale },
        delay: stage.range(0.15, 2.0),
        life: stage.range(1.0, 1.7),
        size: stage.range(1.6, 3.2) * scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(24); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(gold),
        origin: { x: width * stage.unit(), y: height * stage.range(0.12, 0.72) },
        velocity: ZERO,
        delay: stage.range(0.3, 2.5),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('applause', 0.18, 0.82, width / 2);
  stage.cue('shimmer', 1.65, 0.55, width / 2);
}

/** `flower_bouquet`: a vibrant bouquet pops up from the bottom accompanied by assorted petals and ribbons. */
function flowerBouquet(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💐', '🌷', '🌼'];
  const center: Point = { x: width / 2, y: height * 0.48 };
  const floral = [
    rgb(1, 0.42, 0.66),
    rgb(1, 0.78, 0.24),
    rgb(0.72, 0.46, 1),
    rgb(0.26, 0.8, 0.52),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: floral[0],
      origin: center,
      velocity: ZERO,
      delay: 0.15,
      life: 2.9,
      size: 165 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_PINK,
      origin: { x: center.x, y: height + 30 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.2,
      size: 118 * scale,
      trail: 0,
      beats: [0.42],
      motion: { kind: 'spring', target: center, stiffness: 6.5, damping: 3.6 },
    }),
  );
  const bloomCount = Math.max(6, stage.count(12));
  for (let i = 0; i < bloomCount; i++) {
    const angle = -Math.PI / 2 + stage.range(-0.85, 0.85);
    const speed = stage.range(180, 340) * scale;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_PINK,
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.42,
        drag: 1.4,
        delay: 0.35 + stage.range(0, 0.3),
        life: stage.range(1.9, 2.6),
        size: stage.range(32, 48) * scale,
        trail: stage.chance(0.5) ? 1 : 2,
        spin: stage.range(-3, 3),
      }),
    );
  }
  for (let i = 0; i < stage.count(85); i++) {
    const angle = -Math.PI / 2 + stage.range(-1.1, 1.1);
    const speed = stage.range(120, 340) * scale;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(floral),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.28,
        drag: 1.7,
        delay: 0.35 + stage.range(0, 0.35),
        life: stage.range(1.9, 2.7),
        size: stage.range(5, 9) * scale,
        trail: 3,
        spin: stage.range(-4, 4),
        flip: stage.range(1, 2.8),
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('cannon', 0.35, 0.72, center.x);
  stage.cue('harp', 0.48, 0.58, center.x, 1.15);
  stage.cue('sparklePing', 1.1, 0.52, center.x, 1.2);
}

/** `get_well_soon`: soothing mint-and-sunlight glow, gentle floating hearts and calming sparkles. */
function getWellSoon(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🩹'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const calm = [
    rgb(0.34, 0.88, 0.74),
    rgb(0.62, 0.94, 0.84),
    rgb(1, 0.88, 0.56),
    rgb(1, 0.66, 0.76),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: calm[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.4,
      size: 195 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_MINT,
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.2,
      size: 92 * scale,
      trail: 0,
      beats: [0.6, 1.7],
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: calm[0],
      origin: center,
      velocity: ZERO,
      delay: 0.6,
      life: 1.2,
      size: 165 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: calm[2],
      origin: center,
      velocity: ZERO,
      delay: 1.7,
      life: 1.2,
      size: 165 * scale,
    }),
  );

  const heartColors = [calm[0], calm[3]] as const;
  for (let i = 0; i < stage.count(22); i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(heartColors),
        origin: { x: width * stage.range(0.14, 0.86), y: height * stage.range(0.45, 0.92) },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -height * stage.range(0.12, 0.22) },
        delay: stage.range(0.15, 1.9),
        life: stage.range(1.8, 2.5),
        size: stage.range(12, 20) * scale,
        sway: stage.range(8, 16) * scale,
        swayRate: stage.range(1.5, 2.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(55); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(calm),
        origin: { x: width * stage.unit(), y: height * stage.range(0.15, 0.88) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(15, 42) * scale },
        delay: stage.range(0.1, 2.2),
        life: stage.range(1.2, 2.0),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('lullaby', 0.15, 0.46, center.x, 1.05);
  stage.cue('harp', 0.65, 0.48, center.x, 0.95);
  stage.cue('shimmer', 1.7, 0.42, center.x);
}

/** `graduation_caps`: mortarboards toss high into the sky in a joyous arc with gold tassels and celebratory confetti. */
function graduationCaps(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎓'];
  const grad = [
    rgb(1, 0.82, 0.26),
    rgb(0.22, 0.52, 0.96),
    rgb(1, 0.94, 0.62),
    white(),
  ] as const;

  const capCount = Math.max(9, stage.count(18));
  for (let i = 0; i < capCount; i++) {
    const x = width * stage.range(0.1, 0.9);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_INDIGO,
        origin: { x, y: height + 25 * scale },
        velocity: { dx: stage.range(-85, 85) * scale, dy: -height * stage.range(0.82, 1.18) },
        gravity: height * 0.95,
        drag: 0.45,
        delay: stage.range(0.05, 0.95),
        life: stage.range(2.0, 2.8),
        size: stage.range(44, 68) * scale,
        trail: 0,
        spin: stage.range(-4.5, 4.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (const corner of [0.0, 1.0]) {
    const origin: Point = { x: width * corner, y: height * 0.94 };
    stage.cue('cannon', 0.35 + corner * 0.18, 0.78, origin.x);
    for (let i = 0; i < stage.count(48); i++) {
      const angle = -Math.PI / 2 + (corner === 0 ? 1 : -1) * stage.range(0.18, 0.65);
      const speed = stage.range(0.68, 1.02) * height;
      stage.confetti(
        origin,
        { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        0.35 + stage.range(0, 0.25),
        grad,
        height * 0.52,
        1.75,
      );
    }
  }
  for (let i = 0; i < stage.count(24); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: grad[0],
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.65) },
        velocity: ZERO,
        delay: stage.range(0.4, 2.5),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('fanfare', 0.08, 0.85, width / 2, 1.04);
  stage.cue('applause', 0.72, 0.68, width / 2);
  stage.cue('bell', 1.35, 0.55, width / 2, 1.2);
}

export const EXPANDED_B_CHOREOGRAPHIES: Record<string, (stage: EffectStage) => void> = {
  rainbow,
  cozy_steam: cozySteam,
  sleepy_zzz: sleepyZzz,
  steam_puff: steamPuff,
  ocean_wave: oceanWave,
  dandelion_wishes: dandelionWishes,
  lucky_clovers: luckyClovers,
  spooky_bats: spookyBats,
  holiday_lights: holidayLights,
  crystal_aura: crystalAura,
  magic_wand: magicWand,
  ufo_beam: ufoBeam,
  comet,
  standing_ovation: standingOvation,
  flower_bouquet: flowerBouquet,
  get_well_soon: getWellSoon,
  graduation_caps: graduationCaps,
};
