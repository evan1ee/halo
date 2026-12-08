import {
  EffectStage,
  makeParticle,
  particlePosition,
  rgb,
  white,
  type Point,
  type RGBA,
} from '../effectScript';

const WHITE = white(1);
const ORANGE = rgb(1, 0.58, 0);
const YELLOW = rgb(1, 0.85, 0.2);
const RED = rgb(1, 0.23, 0.19);
const PINK = rgb(1, 0.35, 0.65);
const PURPLE = rgb(0.69, 0.32, 0.87);
const BLACK = rgb(0, 0, 0);

const GOLD_PALETTE: readonly RGBA[] = [
  rgb(1, 0.84, 0.35),
  rgb(1, 0.74, 0.2),
  rgb(1, 0.93, 0.62),
  rgb(0.93, 0.66, 0.22),
];

const LOVE_REDS: readonly RGBA[] = [
  rgb(1, 0.23, 0.4),
  rgb(0.95, 0.15, 0.3),
  rgb(1, 0.42, 0.6),
  rgb(1, 0.6, 0.75),
];

function boltPath(s: EffectStage, start: Point, end: Point, kinks: number, jitter: number): Point[] {
  const points: Point[] = [start];
  for (let step = 1; step < kinks; step++) {
    const along = step / kinks;
    points.push({
      x: start.x + (end.x - start.x) * along + s.range(-jitter, jitter),
      y: start.y + (end.y - start.y) * along + s.range(-jitter, jitter) * 0.3,
    });
  }
  points.push(end);
  return points;
}

function champagne(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['🍾', '🥂'];
  const mouth: Point = { x: s.width * s.range(0.42, 0.58), y: s.height * 0.85 };
  const pop = 0.38;
  s.vignette(pop, GOLD_PALETTE[0]!, 0.2, 2.8);
  s.front(
    makeParticle({
      kind: 'glyph',
      color: rgb(0.2, 0.78, 0.35),
      origin: { x: mouth.x, y: mouth.y + 44 * s.scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 1.5,
      size: 74 * s.scale,
      trail: 0,
      beats: [pop - 0.02],
      motion: { kind: 'spring', target: mouth, stiffness: 8, damping: 4 },
    }),
  );
  s.haptic('swell', 0.14, 0.32, 0.3, 0.22);
  s.cue('corkPop', pop, 1, mouth.x, 1);
  s.cue('cannon', pop + 0.03, 0.48, mouth.x, 1.18);
  s.shake(pop, 4.5, 0.22, 32);
  s.haptic('thud', pop, 0.88, 0.86, 0.1);
  s.light(makeParticle({ kind: 'flash', color: GOLD_PALETTE[2]!, origin: mouth, velocity: { dx: 0, dy: 0 }, delay: pop, life: 0.36, size: 138 * s.scale }));
  s.light(makeParticle({ kind: 'ring', color: GOLD_PALETTE[2]!, origin: mouth, velocity: { dx: 0, dy: 0 }, delay: pop, life: 0.58, size: 125 * s.scale }));
  for (let idx = 0; idx < s.count(125); idx++) {
    const angle = -Math.PI / 2 + s.range(-0.42, 0.42);
    const speed = s.range(0.75, 1.2) * s.height;
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(GOLD_PALETTE),
        origin: mouth,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: s.height * 1.25,
        drag: 0.9,
        delay: pop + s.range(0, 0.4),
        life: s.range(1.6, 2.2),
        size: s.range(4, 8) * s.scale,
        trail: idx % 5 === 0 ? 10 : 1,
        spin: s.range(-2, 2),
        flip: s.range(0.8, 1.6),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(12); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(GOLD_PALETTE),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.3, 0.92) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(18, 42) * s.scale },
        delay: pop + s.range(0.1, 1.0),
        life: s.range(1.8, 2.6),
        size: s.range(14, 28) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(38); i++) {
    const size = s.range(4, 11) * s.scale;
    s.front(
      makeParticle({
        kind: 'bubble',
        color: rgb(0.96, 0.74, 0.24),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height + size },
        velocity: { dx: 0, dy: -s.height * s.range(0.24, 0.44) },
        delay: pop + s.range(0.18, 2.1),
        life: s.range(1.6, 2.4),
        size,
        sway: s.range(4, 12) * s.scale,
        swayRate: s.range(3, 6),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('fizz', pop + 0.14, 0.72, s.width / 2, 1.08);
  s.haptic('flutter', pop + 0.35, 0.28, 0.88, 0.45);

  const clink = 2.05;
  const toastPoint: Point = { x: s.width / 2, y: s.height * 0.38 };
  s.light(makeParticle({ kind: 'flash', color: GOLD_PALETTE[2]!, origin: toastPoint, velocity: { dx: 0, dy: 0 }, delay: clink, life: 0.44, size: 135 * s.scale }));
  s.light(makeParticle({ kind: 'ring', color: GOLD_PALETTE[0]!, origin: toastPoint, velocity: { dx: 0, dy: 0 }, delay: clink, life: 0.76, size: 185 * s.scale }));
  s.front(
    makeParticle({
      kind: 'glyph',
      color: YELLOW,
      origin: { x: s.width / 2, y: s.height * 0.5 },
      velocity: { dx: 0, dy: 0 },
      delay: clink - 0.45,
      life: 1.9,
      size: 98 * s.scale,
      trail: 1,
      beats: [0.45],
      motion: { kind: 'spring', target: toastPoint, stiffness: 6.5, damping: 3.8 },
    }),
  );
  s.cue('clink', clink, 0.88, s.width / 2, 1.15);
  s.cue('crystalChoir', clink + 0.08, 0.46, s.width / 2, 1.25);
  s.haptic('tap', clink, 0.56, 0.96, 0.04);
  for (let i = 0; i < s.count(18); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const reach = s.range(32, 98) * s.scale;
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(GOLD_PALETTE),
        origin: { x: toastPoint.x + Math.cos(angle) * reach, y: toastPoint.y + Math.sin(angle) * reach },
        velocity: { dx: 0, dy: 0 },
        delay: clink + s.range(0, 0.4),
        life: s.range(0.6, 1.0),
        size: s.range(5, 9.5) * s.scale,
        spin: s.range(-2, 2),
        phase: s.range(0, 6.28),
      }),
    );
  }
}

function goldenRain(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  s.script.backdrop = 0.48;
  s.script.backdropColor = rgb(0.12, 0.07, 0.02);
  s.vignette(0.2, GOLD_PALETTE[0]!, 0.22, 3.6);
  for (const xFrac of [0.2, 0.5, 0.8]) {
    s.back(
      makeParticle({
        kind: 'beam',
        color: GOLD_PALETTE[2]!,
        origin: { x: s.width * xFrac, y: -20 * s.scale },
        velocity: { dx: 0.18, dy: 1 },
        delay: s.range(0, 0.35),
        life: 3.8,
        size: s.height * 1.18,
        trail: 0.15,
        sway: 0.06,
        swayRate: 0.85,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(GOLD_PALETTE),
        origin: { x: s.width * s.range(0.06, 0.94), y: s.height * s.range(0.08, 0.88) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: s.range(14, 30) * s.scale },
        delay: s.range(0, 0.8),
        life: s.range(2.5, 3.4),
        size: s.range(14, 30) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  const split = s.count(30);
  for (let idx = 0; idx < s.count(74); idx++) {
    const wave2 = idx >= split;
    const speed = s.height * s.range(0.75, 1.15);
    const col = s.pick(GOLD_PALETTE);
    s.front(
      makeParticle({
        kind: 'drop',
        color: { ...col, a: 0.92 },
        origin: { x: s.width * s.range(0, 1), y: -s.height * s.range(0.02, 0.3) },
        velocity: { dx: s.range(-8, 8) * s.scale, dy: speed },
        delay: wave2 ? s.range(0.95, 2.55) : s.range(0, 0.95),
        life: s.range(1.15, 1.55),
        size: s.range(1.2, 2.5) * s.scale,
        trail: s.range(0.06, 0.13),
      }),
    );
  }
  for (let index = 0; index < s.count(62); index++) {
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(GOLD_PALETTE),
        origin: { x: s.width * s.range(0, 1), y: s.height * s.range(-0.1, 0.4) },
        velocity: { dx: s.range(-10, 10) * s.scale, dy: s.height * s.range(0.15, 0.26) },
        delay: s.range(0, 1.9),
        life: s.range(2.4, 3.1),
        size: s.range(3.8, 6.6) * s.scale,
        trail: index % 2 === 0 ? 6 : 10,
        spin: s.range(-4, 4),
        flip: s.range(1, 3),
        sway: s.range(6, 14) * s.scale,
        swayRate: s.range(1.5, 3),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(28); i++) {
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(GOLD_PALETTE),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.05, 0.9) },
        velocity: { dx: 0, dy: s.range(10, 30) * s.scale },
        delay: s.range(0.2, 3.0),
        life: s.range(0.5, 0.9),
        size: s.range(4, 9.5) * s.scale,
        spin: s.range(-2, 2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('rain', 0.1, 0.28, s.width / 2, 1.25);
  s.motif([
    [0.16, 1.587, 0.46],
    [0.44, 1.782, 0.48],
    [0.72, 2.0, 0.52],
    [1.02, 2.245, 0.56],
    [1.36, 2.378, 0.58],
    [1.76, 2.996, 0.54],
  ]);
  s.cue('crystalChoir', 1.25, 0.42, s.width / 2, 1.18);
  s.haptic('flutter', 0.35, 0.18, 0.86, 0.28);
  s.haptic('flutter', 1.35, 0.24, 0.92, 0.36);
  s.haptic('tap', 1.76, 0.22, 0.94, 0.03);
}

function victory(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.glyphs = ['🏆'];
  const center: Point = { x: s.width / 2, y: s.height * 0.41 };
  const peak = 0.56;
  s.vignette(peak - 0.1, GOLD_PALETTE[0]!, 0.22, 2.8);
  s.cue('fanfare', 0.08, 0.88, s.width / 2, 1.0);
  s.haptic('swell', 0.08, 0.42, 0.45, 0.45);
  for (const side of [-1, 1]) {
    s.back(
      makeParticle({
        kind: 'beam',
        color: GOLD_PALETTE[2]!,
        origin: { x: side < 0 ? 0 : s.width, y: s.height * 0.96 },
        velocity: { dx: -side * 0.42, dy: -1 },
        delay: 0.12,
        life: 3.1,
        size: s.height * 1.1,
        trail: 0.14,
        sway: 0.04,
        swayRate: 1.2,
        phase: side,
      }),
    );
  }
  s.back(makeParticle({ kind: 'ray', color: GOLD_PALETTE[0]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.26, life: 3.0, size: 340 * s.scale, trail: 14, spin: 0.28, phase: s.range(0, 6.28) }));
  s.back(makeParticle({ kind: 'glow', color: GOLD_PALETTE[1]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.28, life: 2.9, size: 185 * s.scale }));
  s.front(
    makeParticle({
      kind: 'glyph',
      color: YELLOW,
      origin: { x: center.x, y: center.y + s.height * 0.36 },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 3.15,
      size: 124 * s.scale,
      trail: 0,
      beats: [peak, peak + 0.42],
      motion: { kind: 'spring', target: center, stiffness: 7.2, damping: 3.8 },
    }),
  );
  s.light(makeParticle({ kind: 'ring', color: GOLD_PALETTE[0]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: peak, life: 0.82, size: 185 * s.scale }));
  s.light(makeParticle({ kind: 'flash', color: GOLD_PALETTE[2]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: peak, life: 0.42, size: 180 * s.scale }));
  s.haptic('thud', peak, 0.82, 0.6, 0.14);
  const finale = peak + 0.42;
  s.shake(finale, 5.5, 0.28, 28);
  const pal = [...GOLD_PALETTE, WHITE];
  for (const corner of [0, 1]) {
    const origin: Point = { x: s.width * corner, y: s.height * 0.95 };
    s.cue('cannon', finale, 0.84, origin.x, corner === 0 ? 0.96 : 1.06);
    for (let i = 0; i < s.count(60); i++) {
      const angle = -Math.PI / 2 + (corner === 0 ? 1 : -1) * s.range(0.15, 0.6);
      const speed = s.range(0.7, 1.05) * s.height;
      s.confetti(origin, { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed }, finale + s.range(0, 0.15), pal, s.height * 0.55, 1.8);
    }
  }
  s.haptic('thud', finale, 0.95, 0.58, 0.18);
  for (let i = 0; i < s.count(26); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const reach = s.range(80, 180) * s.scale;
    s.light(
      makeParticle({
        kind: 'shard',
        color: s.pick(GOLD_PALETTE),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: { dx: 0, dy: 0 },
        delay: peak + s.range(0, 1.6),
        life: s.range(0.6, 1.0),
        size: s.range(5, 10) * s.scale,
        twinkle: true,
        spin: s.range(-2, 2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('applause', finale + 0.14, 0.78, s.width / 2, 1.04);
  s.cue('shimmer', finale + 0.42, 0.52, s.width / 2, 1.15);
}

function heartbeat(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  s.script.backdrop = 0.28;
  s.script.backdropColor = rgb(0.16, 0.02, 0.06);
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const beats = [0.42, 0.64, 1.28, 1.5, 2.14, 2.36];
  s.back(makeParticle({ kind: 'glow', color: LOVE_REDS[0]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.1, life: 3.3, size: 225 * s.scale }));
  s.light(makeParticle({ kind: 'heart', color: { ...LOVE_REDS[2]!, a: 0.55 }, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.1, life: 3.25, size: 184 * s.scale, twinkle: true, spin: 0.02, swayRate: 1.8, beats: beats.map((t) => t - 0.1) }));
  s.front(makeParticle({ kind: 'heart', color: LOVE_REDS[1]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.1, life: 3.3, size: 158 * s.scale, twinkle: true, spin: 0.03, swayRate: 1.8, beats: beats.map((t) => t - 0.1) }));
  for (let index = 0; index < beats.length; index++) {
    const time = beats[index]!;
    const lub = index % 2 === 0;
    s.cue('heartbeat', time, lub ? 0.96 : 0.64, s.width / 2, lub ? 0.86 : 1.2);
    s.haptic('tap', time, lub ? 0.92 : 0.62, lub ? 0.11 : 0.28, 0.05);
    if (lub) s.vignette(time - 0.02, LOVE_REDS[1]!, 0.28, 0.56);
    s.light(makeParticle({ kind: 'ring', color: lub ? LOVE_REDS[2]! : LOVE_REDS[3]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: time, life: lub ? 0.98 : 0.68, size: (lub ? 215 : 145) * s.scale }));
    if (!lub) continue;
    for (let i = 0; i < s.count(10); i++) {
      const angle = s.range(0, 2 * Math.PI);
      const speed = s.range(65, 155) * s.scale;
      s.light(
        makeParticle({
          kind: 'star',
          color: LOVE_REDS[3]!,
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          drag: 1.5,
          delay: time,
          life: s.range(0.5, 0.85),
          size: s.range(3.5, 6.5) * s.scale,
          spin: s.range(-2, 2),
          phase: s.range(0, 6.28),
        }),
      );
    }
  }
  for (let i = 0; i < s.count(18); i++) {
    s.front(
      makeParticle({
        kind: 'heart',
        color: s.pick(LOVE_REDS),
        origin: { x: center.x + s.range(-50, 50) * s.scale, y: center.y + s.range(-20, 30) * s.scale },
        velocity: { dx: s.range(-60, 60) * s.scale, dy: -s.range(90, 175) * s.scale },
        drag: 0.6,
        delay: 2.3 + s.range(0, 0.45),
        life: s.range(1.2, 1.75),
        size: s.range(14, 28) * s.scale,
        twinkle: s.chance(0.35),
        spin: 0.25,
        sway: s.range(6, 14) * s.scale,
        swayRate: s.range(2, 4),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('padSwell', 1.85, 0.36, s.width / 2, 0.95);
  s.cue('shimmer', 2.52, 0.38, s.width / 2, 1.1);
}

function rosePetals(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const petals = [rgb(0.78, 0.04, 0.16), rgb(0.92, 0.12, 0.24), rgb(0.56, 0.02, 0.12), rgb(0.98, 0.32, 0.42)];
  s.vignette(0.1, petals[0]!, 0.28, 3.7);
  s.back(makeParticle({ kind: 'glow', color: rgb(0.95, 0.22, 0.36), origin: { x: s.width / 2, y: s.height * 0.38 }, velocity: { dx: 0, dy: 0 }, delay: 0, life: 3.8, size: 270 * s.scale }));
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick([petals[1]!, petals[3]!, rgb(1, 0.78, 0.5)]),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.15, 0.88) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(6, 16) * s.scale },
        delay: s.range(0, 0.8),
        life: s.range(2.6, 3.5),
        size: s.range(16, 34) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  const center: Point = { x: s.width / 2, y: s.height * 0.45 };
  for (let idx = 0; idx < s.count(20); idx++) {
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(petals),
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0.1, 1.2),
        life: s.range(2.4, 3.2),
        size: s.range(11, 16) * s.scale,
        trail: 3,
        spin: s.range(-1.6, 1.6),
        flip: s.range(0.45, 0.9),
        phase: idx * 0.62,
        motion: { kind: 'orbital', center, startRadius: s.range(65, 195) * s.scale, radialVelocity: s.range(-18, 12) * s.scale, angularVelocity: s.range(0.55, 1.05) },
      }),
    );
  }
  const drift = s.range(-20, 20) * s.scale;
  for (let i = 0; i < s.count(58); i++) {
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(petals),
        origin: { x: s.width * s.range(-0.05, 1.05), y: s.height * s.range(-0.12, 0.4) },
        velocity: { dx: drift + s.range(-12, 12) * s.scale, dy: s.height * s.range(0.12, 0.2) },
        delay: s.range(0, 1.5),
        life: s.range(3.0, 3.6),
        size: s.range(10, 16.5) * s.scale,
        trail: 3,
        spin: s.range(-1.4, 1.4),
        flip: s.range(0.4, 0.95),
        sway: s.range(14, 28) * s.scale,
        swayRate: s.range(0.85, 1.6),
        phase: s.range(0, 6.28),
        motion: { kind: 'wave', amplitude: s.range(12, 24) * s.scale, frequency: s.range(1.1, 2.0) },
      }),
    );
  }
  s.cue('breeze', 0, 0.4, s.width / 2, 0.82);
  s.cue('padSwell', 0.2, 0.42, s.width / 2, 0.78);
  s.motif([
    [0.28, 1.0, 0.44],
    [0.64, 1.189, 0.46],
    [1.0, 1.498, 0.5],
    [1.42, 1.888, 0.48],
    [1.88, 2.0, 0.54],
  ]);
  s.haptic('pulse', 0.35, 0.24, 0.14, 0.34);
  s.haptic('pulse', 1.45, 0.26, 0.18, 0.38);
}

function loveBubbles(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  const tints = [rgb(1, 0.55, 0.75), rgb(0.8, 0.6, 1), rgb(0.55, 0.82, 1)];
  for (let i = 0; i < s.count(10); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(tints),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.15, 0.9) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(16, 32) * s.scale },
        delay: s.range(0, 0.9),
        life: s.range(2.2, 3.0),
        size: s.range(16, 30) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  const bubbles = s.count(22);
  for (let index = 0; index < bubbles; index++) {
    const size = s.range(17, 34) * s.scale;
    const x = s.width * s.range(0.08, 0.92);
    const delay = (index / Math.max(bubbles, 1)) * 1.9 + s.range(0, 0.18);
    const life = s.range(1.55, 2.15);
    const rise = -s.height * s.range(0.3, 0.42);
    const sway = s.range(8, 18) * s.scale;
    const rate = s.range(1.5, 3);
    const phase = s.range(0, 6.28);
    const waveMotion = { kind: 'wave' as const, amplitude: s.range(8, 18) * s.scale, frequency: s.range(1.4, 2.6) };
    const tint = s.pick(tints);
    const bubble = makeParticle({
      kind: 'bubble',
      color: tint,
      origin: { x, y: s.height + size },
      velocity: { dx: 0, dy: rise },
      delay,
      life,
      size,
      sway: sway * 0.4,
      swayRate: rate,
      phase,
      motion: waveMotion,
    });
    s.front(bubble);
    s.front(
      makeParticle({
        kind: 'heart',
        color: s.pick(LOVE_REDS),
        origin: { x, y: s.height + size },
        velocity: { dx: 0, dy: rise },
        delay,
        life: life * 0.92,
        size: size * 0.9,
        twinkle: index % 4 === 0,
        spin: 0.2,
        sway: sway * 0.4,
        swayRate: rate,
        phase,
        motion: waveMotion,
      }),
    );
    if (index % 3 === 0) {
      const popTime = delay + life * 0.92;
      const popPos = particlePosition(bubble, life * 0.92);
      s.light(makeParticle({ kind: 'ring', color: tint, origin: popPos, velocity: { dx: 0, dy: 0 }, delay: popTime, life: 0.34, size: size * 1.65 }));
      s.cue('bubblePop', popTime, 0.62, popPos.x, s.range(0.85, 1.45));
      s.haptic('tap', popTime, 0.3, 0.88, 0.03);
    }
  }
  for (let i = 0; i < s.count(28); i++) {
    const size = s.range(3, 7) * s.scale;
    s.front(
      makeParticle({
        kind: 'bubble',
        color: s.pick(tints),
        origin: { x: s.width * s.range(0, 1), y: s.height + size },
        velocity: { dx: 0, dy: -s.height * s.range(0.3, 0.5) },
        delay: s.range(0, 2.4),
        life: s.range(1.2, 1.8),
        size,
        sway: s.range(4, 10) * s.scale,
        swayRate: s.range(2, 4),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('shimmer', 0.08, 0.4, s.width / 2, 1.22);
  s.cue('fizz', 0.3, 0.36, s.width / 2, 1.15);
}

function lol(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['😂', '🤣', '😆', '😹'];
  const kinds = s.script.glyphs.length;
  for (let wave = 0; wave < 5; wave++) {
    const time = 0.08 + wave * 0.46;
    const x = s.width * s.range(0.2, 0.8);
    const pitch = 0.82 + wave * 0.13;
    s.cue('boing', time, s.range(0.56, 0.82), x, pitch);
    s.haptic('tap', time, 0.36 + wave * 0.06, 0.48, 0.04);
    if (wave === 2) {
      s.front(makeParticle({ kind: 'burst', color: rgb(1, 0.88, 0.2), origin: { x, y: s.height * 0.56 }, velocity: { dx: 0, dy: 0 }, delay: time + 0.12, life: 0.72, size: 115 * s.scale, spin: 0.35, phase: s.range(0, 6.28) }));
      s.cue('laughChime', time + 0.08, 0.78, x, 1.08);
    }
    for (let i = 0; i < s.count(7); i++) {
      const angle = -Math.PI / 2 + s.range(-0.45, 0.45);
      const speed = s.height * s.range(0.86, 1.22);
      s.front(
        makeParticle({
          kind: 'glyph',
          color: YELLOW,
          origin: { x: x + s.range(-30, 30) * s.scale, y: s.height * 0.88 },
          velocity: { dx: Math.cos(angle) * speed * 0.45, dy: Math.sin(angle) * speed },
          gravity: s.height * 1.45,
          delay: time + s.range(0, 0.12),
          life: s.range(1.7, 2.1),
          size: s.range(34, 58) * s.scale,
          trail: s.random.nextMod(kinds),
          spin: s.range(-3, 3),
          phase: s.range(-0.3, 0.3),
          motion: { kind: 'bounce', floorY: s.height * 0.88, restitution: s.range(0.52, 0.72) },
        }),
      );
    }
    for (let i = 0; i < s.count(6); i++) {
      const side = s.chance(0.5) ? 1 : -1;
      s.front(
        makeParticle({
          kind: 'drop',
          color: rgb(0.35, 0.82, 1),
          origin: { x: x + side * 16 * s.scale, y: s.height * 0.65 },
          velocity: { dx: side * s.range(120, 260) * s.scale, dy: -s.range(180, 340) * s.scale },
          gravity: 540 * s.scale,
          delay: time + s.range(0.08, 0.25),
          life: s.range(0.55, 0.85),
          size: s.range(2.2, 3.8) * s.scale,
          trail: 0.05,
        }),
      );
    }
  }
  for (let i = 0; i < s.count(28); i++) {
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick([YELLOW, ORANGE, rgb(1, 0.85, 0.4)]),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.15, 0.85) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0.35, 2.55),
        life: s.range(0.4, 0.7),
        size: s.range(5, 10) * s.scale,
        spin: s.range(-3, 3),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('laughChime', 0.2, 0.68, s.width * 0.35, 0.96);
  s.cue('pop', 2.05, 0.48, s.width * 0.7, 1.32);
}

function boom(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['💥'];
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const hit = 0.24;
  s.haptic('swell', 0.02, 0.38, 0.6, 0.2);
  s.shake(0.05, 2.5, 0.18, 42);
  s.cue('bang', hit, 1, center.x, 0.94);
  s.cue('bassDrop', hit + 0.01, 0.92, center.x, 0.84);
  s.shake(hit, 15, 0.44, 34);
  s.haptic('thud', hit, 1.0, 0.42, 0.3);
  s.flash(hit, WHITE, 0.52, 0.26);
  s.vignette(hit, rgb(1, 0.22, 0.08), 0.36, 0.95);
  const spin = s.range(-0.15, 0.15);
  s.front(makeParticle({ kind: 'burst', color: rgb(0.95, 0.15, 0.1), origin: center, velocity: { dx: 0, dy: 0 }, delay: hit, life: 1.9, size: 185 * s.scale, spin, phase: s.range(0, 6.28) }));
  s.front(makeParticle({ kind: 'burst', color: rgb(1, 0.86, 0.12), origin: center, velocity: { dx: 0, dy: 0 }, delay: hit + 0.04, life: 1.85, size: 132 * s.scale, spin: -spin, phase: s.range(0, 6.28) }));
  s.front(makeParticle({ kind: 'burst', color: WHITE, origin: center, velocity: { dx: 0, dy: 0 }, delay: hit + 0.07, life: 0.55, size: 76 * s.scale, spin: spin * 1.5, phase: s.range(0, 6.28) }));
  s.light(makeParticle({ kind: 'ring', color: rgb(1, 0.65, 0.15), origin: center, velocity: { dx: 0, dy: 0 }, delay: hit, life: 0.65, size: 250 * s.scale }));
  s.front(makeParticle({ kind: 'glyph', color: ORANGE, origin: center, velocity: { dx: 0, dy: 0 }, delay: hit + 0.12, life: 1.75, size: 108 * s.scale, trail: 0, beats: [0.22] }));
  const lines = s.count(24);
  for (let index = 0; index < lines; index++) {
    const angle = (index / Math.max(lines, 1)) * 2 * Math.PI + s.range(-0.08, 0.08);
    const speed = s.range(920, 1_350) * s.scale;
    s.front(
      makeParticle({
        kind: 'drop',
        color: white(0.12, 0.78),
        origin: { x: center.x + Math.cos(angle) * 120 * s.scale, y: center.y + Math.sin(angle) * 120 * s.scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 3,
        delay: hit + 0.02,
        life: 0.45,
        size: s.range(2, 4.2) * s.scale,
        trail: 0.06,
      }),
    );
  }
  for (let i = 0; i < s.count(16); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(65, 175) * s.scale;
    s.back(
      makeParticle({
        kind: 'smoke',
        color: white(0.55),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 30 * s.scale },
        drag: 1.4,
        delay: hit + s.range(0.05, 0.3),
        life: s.range(1.4, 2.0),
        size: s.range(42, 74) * s.scale,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(32); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(260, 540) * s.scale;
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick([YELLOW, RED, ORANGE, BLACK]),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 500 * s.scale,
        drag: 2.2,
        delay: hit,
        life: s.range(1.2, 1.7),
        size: s.range(5, 9) * s.scale,
        trail: 0,
        spin: s.range(-8, 8),
        flip: s.range(1, 3),
        phase: s.range(0, 6.28),
      }),
    );
  }
}

function slap(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['🖐️', '💫'];
  const side = s.chance(0.5) ? 1 : -1;
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const hit = 0.42;
  s.cue('swoosh', 0.05, 0.82, center.x + side * s.width * 0.4, 1.18);
  s.haptic('swell', 0.08, 0.26, 0.55, 0.28);
  const arcPts: Point[] = [];
  for (let step = 0; step <= 10; step++) {
    const u = step / 10;
    arcPts.push({ x: center.x + side * s.width * 0.72 * (1 - u), y: center.y - 44 * s.scale * Math.sin(u * Math.PI) });
  }
  s.stroke(arcPts, rgb(1, 0.92, 0.6), 0.04, 0.52, 6 * s.scale, 0.42, false, true);

  s.front(makeParticle({ kind: 'burst', color: rgb(1, 0.9, 0.2), origin: center, velocity: { dx: 0, dy: 0 }, delay: hit, life: 0.92, size: 158 * s.scale, spin: 0.2, phase: s.range(0, 6.28) }));
  s.light(makeParticle({ kind: 'ring', color: ORANGE, origin: center, velocity: { dx: 0, dy: 0 }, delay: hit, life: 0.62, size: 205 * s.scale }));
  s.shake(hit, 11, 0.34, 32);
  s.haptic('thud', hit, 0.98, 0.85, 0.12);
  s.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: { x: center.x + side * s.width * 0.9, y: center.y - 30 * s.scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 1.55,
      size: 120 * s.scale,
      trail: 0,
      flip: side < 0 ? -1 : 1,
      phase: side * 0.3,
      beats: [hit],
      motion: { kind: 'spring', target: center, stiffness: 10.5, damping: 5.5 },
    }),
  );
  s.cue('clap', hit, 1, center.x, 1.12);
  s.flash(hit, WHITE, 0.34, 0.18);
  for (let index = 0; index < 5; index++) {
    const angle = (index / 5) * 2 * Math.PI;
    s.front(
      makeParticle({
        kind: 'glyph',
        color: YELLOW,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: hit + 0.24,
        life: 1.65,
        size: 30 * s.scale,
        trail: 1,
        phase: angle,
        motion: { kind: 'orbital', center: { x: center.x, y: center.y - 108 * s.scale }, startRadius: 68 * s.scale, radialVelocity: 0, angularVelocity: 4.8 },
      }),
    );
  }
  for (let i = 0; i < s.count(24); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(180, 380) * s.scale;
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick([YELLOW, ORANGE, WHITE]),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.5,
        delay: hit,
        life: s.range(0.5, 0.85),
        size: s.range(5, 10) * s.scale,
        spin: s.range(-3, 3),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('boing', hit + 0.36, 0.56, center.x, 0.92);
  s.haptic('flutter', hit + 0.38, 0.24, 0.5, 0.32);
  s.cue('shimmer', hit + 0.52, 0.34, center.x, 1.15);
}

function sunshine(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.backdrop = 0.18;
  s.script.backdropColor = rgb(1, 0.78, 0.3);
  const left = s.chance(0.3);
  const sun: Point = { x: left ? s.width * 0.12 : s.width * 0.88, y: s.height * 0.08 };
  const warm = rgb(1, 0.82, 0.35);
  s.vignette(0.1, warm, 0.22, 3.6);
  s.back(makeParticle({ kind: 'ray', color: warm, origin: sun, velocity: { dx: 0, dy: 0 }, delay: 0, life: 3.9, size: Math.max(s.width, s.height) * 1.12, trail: 16, spin: left ? 0.06 : -0.06, phase: s.range(0, 6.28) }));
  for (const offset of [-0.25, 0.08, 0.38]) {
    const dx = left ? 0.7 + offset * 0.3 : -0.7 + offset * 0.3;
    s.back(makeParticle({ kind: 'beam', color: rgb(1, 0.92, 0.6), origin: sun, velocity: { dx, dy: 0.9 }, delay: 0.05, life: 3.8, size: Math.max(s.width, s.height) * 1.18, trail: 0.14, sway: 0.06, swayRate: 0.65, phase: offset * 4 }));
  }
  s.back(makeParticle({ kind: 'orb', color: warm, origin: sun, velocity: { dx: 0, dy: 0 }, delay: 0.02, life: 3.9, size: 78 * s.scale, trail: 6 }));
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick([warm, rgb(1, 0.94, 0.7)]),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.12, 0.85) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(6, 16) * s.scale },
        delay: s.range(0.1, 1.0),
        life: s.range(2.4, 3.3),
        size: s.range(16, 36) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(45); i++) {
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick([warm, WHITE, rgb(1, 0.95, 0.75)]),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.1, 0.85) },
        velocity: { dx: s.range(-8, 8) * s.scale, dy: -s.range(6, 20) * s.scale },
        delay: s.range(0.2, 3.0),
        life: s.range(0.8, 1.4),
        size: s.range(3, 7) * s.scale,
        spin: s.range(-1, 1),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('padSwell', 0.08, 0.48, sun.x, 1.335);
  s.motif(
    [
      [0.24, 1.335, 0.46],
      [0.52, 1.682, 0.5],
      [0.8, 2.0, 0.54],
      [1.12, 2.245, 0.52],
      [1.48, 2.67, 0.58],
    ],
    'notePluck',
    sun.x,
  );
  s.cue('breeze', 0.35, 0.24, s.width / 2, 1.1);
  s.haptic('swell', 0.2, 0.26, 0.14, 0.75);
  s.haptic('pulse', 1.48, 0.22, 0.35, 0.32);
}

function rain(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.backdrop = 0.36;
  s.script.backdropColor = rgb(0.1, 0.15, 0.24);
  const slant = s.range(-0.2, 0.05);
  const blue = rgb(0.82, 0.9, 1);
  s.vignette(0.1, rgb(0.18, 0.28, 0.45), 0.28, 3.8);
  for (let i = 0; i < s.count(10); i++) {
    s.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(0.28, 0.34, 0.46),
        origin: { x: s.width * s.range(-0.05, 1.05), y: s.height * s.range(-0.02, 0.1) },
        velocity: { dx: s.range(8, 20) * s.scale, dy: 0 },
        delay: s.range(0, 0.4),
        life: s.range(3.3, 3.9),
        size: s.range(65, 110) * s.scale,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(128); i++) {
    const speed = s.height * s.range(1.1, 1.52);
    s.front(
      makeParticle({
        kind: 'drop',
        color: { ...blue, a: s.range(0.55, 0.92) },
        origin: { x: s.width * s.range(-0.1, 1.2), y: -s.height * s.range(0.02, 0.2) },
        velocity: { dx: speed * slant, dy: speed },
        delay: s.range(0, 3.0),
        life: s.range(0.68, 1.0),
        size: s.range(1.2, 2.2) * s.scale,
        trail: s.range(0.05, 0.085),
      }),
    );
  }
  for (let i = 0; i < s.count(38); i++) {
    s.front(
      makeParticle({
        kind: 'ring',
        color: blue,
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.78, 0.97) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0.55, 3.45),
        life: s.range(0.45, 0.68),
        size: s.range(11, 22) * s.scale,
        flip: 0.3,
      }),
    );
  }
  s.cue('rain', 0, 0.72, s.width / 2, 0.95);
  s.motif([
    [0.48, 1.335, 0.36],
    [0.94, 1.587, 0.38],
    [1.38, 2.0, 0.4],
    [1.88, 2.378, 0.36],
    [2.38, 1.498, 0.34],
    [2.82, 1.335, 0.38],
  ]);
  s.haptic('flutter', 0.55, 0.15, 0.72, 0.32);
  s.haptic('flutter', 1.85, 0.16, 0.68, 0.35);
}

function goodNight(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  s.script.glyphs = ['🌙', '💤'];
  s.script.backdrop = 0.66;
  s.script.backdropColor = rgb(0.03, 0.04, 0.16);
  const moon: Point = { x: s.width * 0.72, y: s.height * 0.22 };
  const moonColor = rgb(1, 0.94, 0.74);
  s.back(makeParticle({ kind: 'glow', color: moonColor, origin: moon, velocity: { dx: 0, dy: 0 }, delay: 0.22, life: 3.8, size: 175 * s.scale }));
  s.back(makeParticle({ kind: 'arc', color: rgb(1, 0.96, 0.8), origin: moon, velocity: { dx: 0, dy: 0 }, delay: 0.3, life: 3.6, size: 68 * s.scale, trail: Math.PI * 1.15, sway: 5 * s.scale, phase: 2.3 }));
  s.front(
    makeParticle({
      kind: 'orb',
      color: moonColor,
      origin: { x: moon.x, y: moon.y + 66 * s.scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.16,
      life: 3.85,
      size: 44 * s.scale,
      trail: 0,
      motion: { kind: 'spring', target: moon, stiffness: 3.6, damping: 2.8 },
    }),
  );
  for (let i = 0; i < s.count(64); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: s.pick([WHITE, rgb(0.8, 0.86, 1)]),
        origin: { x: s.width * s.unit(), y: s.height * s.range(0, 0.75) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0.2, 2.2),
        life: s.range(1.9, 2.7),
        size: s.range(0.7, 1.8) * s.scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < s.count(12); i++) {
    s.light(
      makeParticle({
        kind: 'note',
        color: rgb(0.85, 0.9, 1),
        origin: { x: s.width * s.range(0.15, 0.82), y: s.height * s.range(0.45, 0.78) },
        velocity: { dx: s.range(-8, 12) * s.scale, dy: -s.range(28, 54) * s.scale },
        delay: s.range(0.5, 2.5),
        life: s.range(1.3, 1.9),
        size: s.range(11, 16) * s.scale,
        sway: 10 * s.scale,
        swayRate: 1.8,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < 3; index++) {
    s.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: s.width * 0.28 + index * 14 * s.scale, y: s.height * 0.56 },
        velocity: { dx: 18 * s.scale, dy: -56 * s.scale },
        delay: 1.0 + index * 0.55,
        life: 2.0,
        size: (24 + index * 8) * s.scale,
        trail: 1,
        sway: 10 * s.scale,
        swayRate: 2,
        phase: index,
      }),
    );
  }
  s.cue('padSwell', 0.12, 0.36, moon.x, 0.75);
  s.cue('lullaby', 0.32, 0.58, s.width / 2, 0.94);
  s.haptic('pulse', 0.32, 0.18, 0.1, 0.45);
  s.haptic('pulse', 1.82, 0.16, 0.1, 0.48);
}

function firedUp(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  const flames = [rgb(1, 0.45, 0.05), rgb(1, 0.24, 0.05), rgb(1, 0.74, 0.16)];
  s.vignette(0.08, flames[1]!, 0.34, 3.1);
  s.shake(0.32, 6.5, 0.34, 30);
  for (let i = 0; i < s.count(38); i++) {
    s.back(
      makeParticle({
        kind: 'glow',
        color: s.pick(flames),
        origin: { x: s.width * s.range(-0.05, 1.05), y: s.height * s.range(0.92, 1.05) },
        velocity: { dx: s.range(-15, 15) * s.scale, dy: -s.height * s.range(0.14, 0.28) },
        delay: s.range(0, 2.5),
        life: s.range(0.9, 1.4),
        size: s.range(65, 128) * s.scale,
      }),
    );
  }
  for (let i = 0; i < s.count(38); i++) {
    s.light(
      makeParticle({
        kind: 'flame',
        color: s.pick(flames),
        origin: { x: s.width * s.range(0.02, 0.98), y: s.height * s.range(0.86, 1.02) },
        velocity: { dx: s.range(-18, 18) * s.scale, dy: -s.height * s.range(0.22, 0.42) },
        delay: s.range(0, 2.2),
        life: s.range(0.75, 1.3),
        size: s.range(20, 40) * s.scale,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let idx = 0; idx < 3; idx++) {
    const pts: Point[] = [];
    const bx = s.width * (0.22 + idx * 0.28);
    for (let step = 0; step <= 12; step++) {
      const u = step / 12;
      pts.push({ x: bx + Math.sin(u * 8 + idx) * 28 * s.scale, y: s.height * (0.98 - 0.78 * u) });
    }
    s.stroke(pts, flames[idx]!, 0.24 + idx * 0.14, 1.55, 4.5 * s.scale, 0.45, true, true);
  }
  const embers = [...flames, rgb(1, 0.92, 0.55)];
  for (let i = 0; i < s.count(78); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: s.pick(embers),
        origin: { x: s.width * s.range(0, 1), y: s.height * s.range(0.85, 1.0) },
        velocity: { dx: s.range(-22, 22) * s.scale, dy: -s.height * s.range(0.32, 0.64) },
        drag: 0.4,
        delay: s.range(0, 2.7),
        life: s.range(0.9, 1.5),
        size: s.range(1.1, 2.4) * s.scale,
        trail: 0.06,
        twinkle: true,
        sway: s.range(8, 24) * s.scale,
        swayRate: s.range(3, 6),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('fire', 0.06, 0.85, s.width / 2, 0.95);
  s.cue('roar', 0.26, 0.78, s.width / 2, 1.05);
  s.cue('bassDrop', 0.32, 0.72, s.width / 2, 0.9);
  s.haptic('swell', 0.08, 0.52, 0.28, 0.3);
  s.haptic('thud', 0.32, 0.88, 0.3, 0.26);
  s.haptic('flutter', 1.15, 0.32, 0.45, 0.55);
  s.cue('fire', 1.32, 0.72, s.width * 0.6, 1.08);
}

function mindBlown(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['🤯'];
  const center: Point = { x: s.width / 2, y: s.height * 0.4 };
  const blast = 0.85;
  s.front(makeParticle({ kind: 'glyph', color: ORANGE, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.05, life: 2.65, size: 112 * s.scale, trail: 0, beats: [0.35, 0.6, blast - 0.05] }));
  s.cue('whistle', 0.14, 0.54, center.x, 1.15);
  s.haptic('swell', 0.18, 0.58, 0.65, 0.62);
  s.shake(0.54, 3.8, 0.29, 38);
  s.cue('bassDrop', blast, 0.96, center.x, 0.88);
  s.cue('bang', blast + 0.02, 0.92, center.x, 1.06);
  s.shake(blast, 13.5, 0.4, 30);
  s.haptic('thud', blast, 1.0, 0.48, 0.28);
  s.flash(blast, rgb(1, 0.86, 0.62), 0.44, 0.3);
  s.vignette(blast, rgb(0.85, 0.28, 1), 0.3, 1.1);
  const ringColors = [ORANGE, PURPLE, PINK, YELLOW];
  for (let index = 0; index < 3; index++) {
    s.light(makeParticle({ kind: 'ring', color: s.pick(ringColors), origin: center, velocity: { dx: 0, dy: 0 }, delay: blast + index * 0.08, life: 0.92, size: (155 + index * 95) * s.scale }));
  }
  const palette = [ORANGE, YELLOW, PINK, PURPLE, rgb(0.3, 0.8, 1)];
  for (let i = 0; i < s.count(68); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(300, 720) * s.scale;
    s.light(
      makeParticle({
        kind: 'spark',
        color: s.pick(palette),
        origin: { x: center.x, y: center.y - 30 * s.scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 220 * s.scale,
        drag: 1.6,
        delay: blast,
        life: s.range(0.9, 1.45),
        size: s.range(1.5, 2.5) * s.scale,
        trail: 0.1,
        twinkle: s.chance(0.45),
      }),
    );
  }
  for (let i = 0; i < s.count(22); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(220, 490) * s.scale;
    s.light(
      makeParticle({
        kind: 'shard',
        color: s.pick(palette),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.0,
        delay: blast + 0.04,
        life: s.range(0.75, 1.25),
        size: s.range(5.5, 10.5) * s.scale,
        twinkle: true,
        spin: s.range(-4, 4),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(42); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(250, 600) * s.scale;
    s.confetti(center, { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 150 * s.scale }, blast, palette, 420 * s.scale, 1.9);
  }
  s.cue('glitch', blast + 0.24, 0.56, center.x, 1.18);
  s.cue('crackle', blast + 0.4, 0.46, center.x, 1.1);
}

function autumnLeaves(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  const leaves = [rgb(0.92, 0.44, 0.08), rgb(0.78, 0.22, 0.06), rgb(0.96, 0.72, 0.18), rgb(0.62, 0.3, 0.1), rgb(0.86, 0.54, 0.14)];
  const dir = s.chance(0.5) ? 1 : -1;
  const wind = s.range(64, 122) * s.scale * dir;
  s.vignette(0.1, leaves[0]!, 0.22, 3.6);
  s.back(makeParticle({ kind: 'glow', color: rgb(1, 0.62, 0.2), origin: { x: dir > 0 ? s.width * 0.18 : s.width * 0.82, y: s.height * 0.18 }, velocity: { dx: 0, dy: 0 }, delay: 0.05, life: 3.8, size: 235 * s.scale }));
  const gusts = [0.05, 1.32];
  for (let idx = 0; idx < gusts.length; idx++) {
    const gust = gusts[idx]!;
    const pts: Point[] = [];
    for (let step = 0; step <= 14; step++) {
      const u = step / 14;
      const x = dir > 0 ? -20 + (s.width + 40) * u : s.width + 20 - (s.width + 40) * u;
      const y = s.height * (0.28 + idx * 0.26) + Math.sin(u * 9.5 + idx) * 42 * s.scale;
      pts.push({ x, y });
    }
    s.stroke(pts, rgb(1, 0.84, 0.52), gust, 1.5, 2.8 * s.scale, 0.36, false, true);
    for (let i = 0; i < s.count(38); i++) {
      s.front(
        makeParticle({
          kind: 'confetti',
          color: s.pick(leaves),
          origin: { x: s.width * s.range(-0.2, 1.2) - wind, y: s.height * s.range(-0.15, 0.35) },
          velocity: { dx: wind * s.range(0.85, 1.45), dy: s.height * s.range(0.16, 0.26) },
          delay: gust + s.range(0, 0.85),
          life: s.range(2.8, 3.4),
          size: s.range(9.5, 16.5) * s.scale,
          trail: 4,
          spin: s.range(-3.2, 3.2),
          flip: s.range(0.55, 1.3),
          sway: s.range(10, 24) * s.scale,
          swayRate: s.range(1.2, 2.4),
          phase: s.range(0, 6.28),
          motion: { kind: 'wave', amplitude: s.range(14, 30) * s.scale, frequency: s.range(1.8, 3.2) },
        }),
      );
    }
    s.cue('breeze', gust, gust < 0.5 ? 0.65 : 0.52, dir > 0 ? s.width * 0.2 : s.width * 0.8, gust < 0.5 ? 0.92 : 1.08);
    s.haptic('swell', gust, 0.26, 0.22, 0.52);
  }
  s.cue('flutter', 0.28, 0.42, s.width / 2, 0.84);
  s.motif([
    [0.36, 1.335, 0.4],
    [0.72, 1.189, 0.42],
    [1.08, 1.0, 0.44],
    [1.52, 0.891, 0.4],
    [1.94, 1.0, 0.46],
  ]);
}

function butterflies(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  const wings = [rgb(0.52, 0.76, 1), rgb(1, 0.7, 0.28), rgb(1, 0.54, 0.76), rgb(0.72, 0.54, 1), rgb(1, 0.88, 0.38)];
  for (let i = 0; i < s.count(12); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(wings),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.15, 0.9) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(10, 22) * s.scale },
        delay: s.range(0, 0.9),
        life: s.range(2.4, 3.3),
        size: s.range(16, 32) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < s.count(16); index++) {
    const size = s.range(15, 25) * s.scale;
    const startX = s.width * s.range(0.08, 0.92);
    const endX = s.width * s.range(0.08, 0.92);
    const c1: Point = { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.55, 0.85) };
    const c2: Point = { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.15, 0.5) };
    const color = s.pick(wings);
    const delay = s.range(0, 1.35);
    const life = s.range(2.9, 3.5);
    const bfly = makeParticle({
      kind: 'butterfly',
      color,
      origin: { x: startX, y: s.height + size * 2 },
      velocity: { dx: 0, dy: 0 },
      delay,
      life,
      size,
      spin: index % 2 === 0 ? 0.32 : -0.32,
      flip: s.range(5.8, 8.8),
      sway: s.range(8, 16) * s.scale,
      swayRate: s.range(1.6, 2.8),
      phase: s.range(0, 6.28),
      bob: s.range(6, 12) * s.scale,
      motion: { kind: 'bezier', control1: c1, control2: c2, target: { x: endX, y: -size * 2 } },
    });
    s.front(bfly);
    for (let sIdx = 1; sIdx <= 2; sIdx++) {
      const sampleAge = life * (0.28 + sIdx * 0.24);
      const pt = particlePosition(bfly, sampleAge);
      s.light(
        makeParticle({
          kind: 'star',
          color,
          origin: pt,
          velocity: { dx: s.range(-8, 8) * s.scale, dy: s.range(4, 16) * s.scale },
          delay: delay + sampleAge,
          life: s.range(0.55, 0.85),
          size: s.range(3.5, 6.5) * s.scale,
          spin: s.range(-2, 2),
          phase: s.range(0, 6.28),
        }),
      );
    }
  }
  s.cue('flutter', 0.14, 0.45, s.width * 0.35, 1.3);
  s.cue('flutter', 1.15, 0.38, s.width * 0.65, 1.45);
  s.motif([
    [0.16, 1.782, 0.42],
    [0.38, 2.0, 0.46],
    [0.6, 2.245, 0.48],
    [0.86, 2.67, 0.52],
    [1.14, 2.996, 0.5],
    [1.46, 2.67, 0.46],
  ]);
  s.haptic('flutter', 0.18, 0.18, 0.72, 0.3);
  s.haptic('flutter', 1.18, 0.16, 0.76, 0.28);
}

function fireflies(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.backdrop = 0.62;
  s.script.backdropColor = rgb(0.02, 0.07, 0.08);
  const glows = [rgb(0.86, 1, 0.4), rgb(1, 0.96, 0.52), rgb(0.68, 1, 0.56)];
  s.back(makeParticle({ kind: 'glow', color: rgb(0.16, 0.42, 0.26), origin: { x: s.width / 2, y: s.height * 0.92 }, velocity: { dx: 0, dy: 0 }, delay: 0.05, life: 4.0, size: 280 * s.scale }));
  for (let i = 0; i < s.count(8); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(glows),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.2, 0.9) },
        velocity: { dx: s.range(-8, 8) * s.scale, dy: -s.range(6, 16) * s.scale },
        delay: s.range(0.1, 1.4),
        life: s.range(2.2, 3.0),
        size: s.range(20, 38) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(44); i++) {
    const color = s.pick(glows);
    const anchor: Point = { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.18, 0.92) };
    const delay = s.range(0, 2.2);
    const life = s.range(1.5, 2.4);
    const phase = s.range(0, 6.28);
    const orbit = { kind: 'figureEight' as const, center: anchor, radiusX: s.range(18, 44) * s.scale, radiusY: s.range(14, 36) * s.scale, rate: s.range(0.9, 1.9) };
    s.back(makeParticle({ kind: 'glow', color, origin: anchor, velocity: { dx: 0, dy: 0 }, delay, life, size: s.range(16, 28) * s.scale, phase, motion: orbit }));
    s.light(makeParticle({ kind: 'spark', color, origin: anchor, velocity: { dx: 0, dy: 0 }, delay, life, size: s.range(1.6, 2.6) * s.scale, twinkle: true, phase, motion: orbit }));
  }
  s.cue('breeze', 0.06, 0.24, s.width / 2, 0.86);
  s.motif([
    [0.24, 1.498, 0.36],
    [0.68, 2.245, 0.4],
    [1.12, 2.0, 0.38],
    [1.62, 1.682, 0.36],
    [2.14, 1.498, 0.38],
    [2.68, 1.888, 0.42],
  ]);
  s.cue('padSwell', 0.4, 0.28, s.width / 2, 0.84);
  s.haptic('tap', 0.68, 0.14, 0.65, 0.03);
  s.haptic('tap', 1.62, 0.15, 0.68, 0.03);
  s.haptic('tap', 2.68, 0.14, 0.65, 0.03);
}

function lightning(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.backdrop = 0.62;
  s.script.backdropColor = rgb(0.04, 0.05, 0.14);
  const electric = rgb(0.65, 0.78, 1);
  for (let i = 0; i < s.count(16); i++) {
    s.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(0.18, 0.2, 0.3),
        origin: { x: s.width * s.range(-0.1, 1.1), y: s.height * s.range(-0.04, 0.1) },
        velocity: { dx: s.range(-12, 12) * s.scale, dy: 0 },
        delay: s.range(0, 0.6),
        life: s.range(3.1, 3.7),
        size: s.range(72, 122) * s.scale,
      }),
    );
  }
  const strikes = [0.32, 1.52];
  if (s.intensity === 'epic' || s.chance(0.5)) strikes.push(2.42);
  for (let index = 0; index < strikes.length; index++) {
    const time = strikes[index]!;
    const start: Point = { x: s.width * s.range(0.2, 0.8), y: -10 * s.scale };
    const end: Point = { x: start.x + s.width * s.range(-0.25, 0.25), y: s.height * s.range(0.55, 0.85) };
    const path = boltPath(s, start, end, 9, 38 * s.scale);
    s.light(makeParticle({ kind: 'bolt', color: electric, origin: start, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.52, size: 2.3 * s.scale, phase: s.range(0, 6.28), points: path }));
    const forks = index === 0 ? 2 : 1;
    for (let f = 0; f < forks; f++) {
      const from = path[s.random.nextMod(path.length - 3) + 1]!;
      const to: Point = { x: from.x + s.range(-120, 120) * s.scale, y: from.y + s.range(80, 200) * s.scale };
      s.light(makeParticle({ kind: 'bolt', color: electric, origin: from, velocity: { dx: 0, dy: 0 }, delay: time + 0.03, life: 0.36, size: 1.3 * s.scale, phase: s.range(0, 6.28), points: boltPath(s, from, to, 5, 22 * s.scale) }));
    }
    s.light(makeParticle({ kind: 'ring', color: electric, origin: end, velocity: { dx: 0, dy: 0 }, delay: time + 0.02, life: 0.45, size: 95 * s.scale, flip: 0.35 }));
    s.vignette(time, electric, 0.34, 0.52);
    s.flash(time, rgb(0.86, 0.92, 1), 0.56, 0.22);
    s.flash(time + 0.12, rgb(0.86, 0.92, 1), 0.32, 0.15);
    s.shake(time + 0.03, index === 0 ? 8.5 : 6, 0.32, 30);
    s.cue('zap', time, 0.94, start.x, index === 0 ? 0.96 : 1.16);
    s.haptic('tap', time, 0.95, 0.98, 0.04);
    s.cue('thunder', time + 0.15, index === 0 ? 0.96 : 0.82, end.x, index === 0 ? 0.88 : 1.05);
    s.haptic('thud', time + 0.16, index === 0 ? 0.86 : 0.68, 0.16, 0.42);
    for (let i = 0; i < s.count(20); i++) {
      const angle = s.range(-Math.PI, 0);
      const speed = s.range(80, 240) * s.scale;
      s.light(
        makeParticle({
          kind: 'spark',
          color: electric,
          origin: end,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          gravity: 300 * s.scale,
          drag: 2,
          delay: time + 0.02,
          life: s.range(0.3, 0.65),
          size: s.range(1.1, 1.9) * s.scale,
          twinkle: true,
        }),
      );
    }
  }
  for (let i = 0; i < s.count(48); i++) {
    const speed = s.height * s.range(1.2, 1.52);
    s.front(
      makeParticle({
        kind: 'drop',
        color: { ...electric, a: 0.45 },
        origin: { x: s.width * s.range(-0.1, 1.1), y: -s.height * s.range(0.02, 0.2) },
        velocity: { dx: -speed * 0.1, dy: speed },
        delay: s.range(0.25, 3.2),
        life: s.range(0.6, 0.9),
        size: s.range(0.8, 1.3) * s.scale,
        trail: 0.04,
      }),
    );
  }
}

function aurora(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  s.script.backdrop = 0.75;
  s.script.backdropColor = rgb(0.01, 0.03, 0.1);
  const curtains = [rgb(0.22, 1, 0.6), rgb(0.18, 0.86, 0.94), rgb(0.68, 0.38, 1), rgb(0.38, 1, 0.78), rgb(0.28, 0.62, 1)];
  s.vignette(0.2, curtains[0]!, 0.2, 3.8);
  for (let index = 0; index < 5; index++) {
    s.back(
      makeParticle({
        kind: 'ribbon',
        color: curtains[index]!,
        origin: { x: 0, y: s.height * (0.08 + 0.075 * index) + s.range(-18, 18) * s.scale },
        velocity: { dx: 0, dy: s.range(-6, 6) * s.scale },
        delay: 0.08 + index * 0.28,
        life: s.range(3.1, 3.7),
        size: s.height * s.range(0.22, 0.34),
        sway: s.range(18, 36) * s.scale,
        swayRate: s.range(0.55, 1.15),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < 5; index++) {
    const x = s.width * (0.12 + 0.19 * index);
    s.light(
      makeParticle({
        kind: 'beam',
        color: curtains[index]!,
        origin: { x, y: s.height * 0.03 },
        velocity: { dx: 0, dy: 1 },
        delay: 0.2 + index * 0.22,
        life: 3.4,
        size: s.height * 0.56,
        trail: 0.15,
        sway: 0.08,
        swayRate: 0.8,
        phase: index * 1.4,
      }),
    );
  }
  for (let i = 0; i < s.count(72); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: WHITE,
        origin: { x: s.width * s.unit(), y: s.height * s.range(0, 0.8) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0, 0.8),
        life: s.range(3.2, 4.0),
        size: s.range(0.6, 1.6) * s.scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < s.count(12); i++) {
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(curtains),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.1, 0.6) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0.5, 3.0),
        life: s.range(0.7, 1.1),
        size: s.range(4, 7.5) * s.scale,
        spin: s.range(-1, 1),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('breeze', 0, 0.34, s.width / 2, 0.85);
  s.cue('padSwell', 0.18, 0.56, s.width * 0.38, 0.72);
  s.cue('crystalChoir', 0.95, 0.48, s.width * 0.62, 0.96);
  s.cue('padSwell', 1.75, 0.46, s.width / 2, 0.96);
  s.haptic('swell', 0.25, 0.26, 0.08, 0.9);
  s.haptic('swell', 1.8, 0.22, 0.1, 0.85);
}

function highFive(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['🫸', '🫷', '🙌'];
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const meet = 0.48;
  for (let index = 0; index < 2; index++) {
    const side = index === 0 ? -1 : 1;
    const reach = s.width * 0.6;
    const pts: Point[] = [];
    for (let step = 0; step <= 10; step++) {
      const u = step / 10;
      pts.push({ x: center.x + side * reach * (1 - u), y: center.y - 26 * s.scale * Math.sin(u * Math.PI) });
    }
    s.stroke(pts, index === 0 ? rgb(1, 0.78, 0.24) : rgb(1, 0.5, 0.36), 0.02, 0.65, 4.5 * s.scale, 0.4, true, true);
    s.front(
      makeParticle({
        kind: 'glyph',
        color: ORANGE,
        origin: { x: center.x + side * (reach + 34 * s.scale), y: center.y },
        velocity: { dx: 0, dy: 0 },
        delay: 0,
        life: 0.86,
        size: 96 * s.scale,
        trail: index,
        beats: [meet],
        motion: { kind: 'spring', target: { x: center.x + side * 34 * s.scale, y: center.y }, stiffness: 9.5, damping: 5.2 },
      }),
    );
  }
  s.cue('swoosh', 0.04, 0.52, s.width / 2, 1.15);
  s.cue('clap', meet, 1, center.x, 1.04);
  s.shake(meet, 8, 0.28, 30);
  s.haptic('thud', meet, 0.94, 0.82, 0.1);
  s.flash(meet, rgb(1, 0.95, 0.8), 0.32, 0.2);
  s.light(makeParticle({ kind: 'ring', color: rgb(1, 0.75, 0.2), origin: center, velocity: { dx: 0, dy: 0 }, delay: meet, life: 0.72, size: 180 * s.scale }));
  s.light(makeParticle({ kind: 'ring', color: rgb(1, 0.5, 0.4), origin: center, velocity: { dx: 0, dy: 0 }, delay: meet + 0.1, life: 0.82, size: 265 * s.scale }));
  s.front(makeParticle({ kind: 'glyph', color: YELLOW, origin: center, velocity: { dx: 0, dy: -60 * s.scale }, drag: 1.5, delay: meet + 0.34, life: 1.9, size: 112 * s.scale, trail: 2, beats: [0.48] }));
  const palette = [YELLOW, ORANGE, rgb(1, 0.5, 0.4), WHITE];
  for (let i = 0; i < s.count(38); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(200, 470) * s.scale;
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(palette),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.2,
        delay: meet,
        life: s.range(0.6, 1.0),
        size: s.range(5, 10) * s.scale,
        spin: s.range(-3, 3),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(32); i++) {
    const angle = s.range(-Math.PI, 0);
    const speed = s.range(250, 520) * s.scale;
    s.confetti(center, { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed }, meet + 0.34, palette, 450 * s.scale, 2);
  }
  s.motif(
    [
      [meet + 0.32, 1.498, 0.55],
      [meet + 0.42, 1.888, 0.6],
      [meet + 0.54, 2.245, 0.65],
    ],
    'notePluck',
    center.x,
  );
  s.cue('applause', meet + 0.44, 0.58, center.x, 1.06);
  s.haptic('tap', meet + 0.36, 0.52, 0.85, 0.04);
}

function thankYou(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  s.script.glyphs = ['🙏'];
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const bows = [0.68, 1.58];
  const peach = rgb(1, 0.76, 0.44);
  const roseGold = rgb(1, 0.68, 0.72);
  s.vignette(0.08, peach, 0.24, 3.4);
  s.back(makeParticle({ kind: 'glow', color: peach, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0, life: 3.5, size: 245 * s.scale }));
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick([peach, roseGold, WHITE]),
        origin: { x: s.width * s.range(0.1, 0.9), y: s.height * s.range(0.15, 0.88) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(10, 22) * s.scale },
        delay: s.range(0.1, 1.0),
        life: s.range(2.2, 3.0),
        size: s.range(15, 30) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: { x: center.x, y: center.y + 42 * s.scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 3.2,
      size: 120 * s.scale,
      trail: 0,
      beats: bows.map((t) => t - 0.08),
      motion: { kind: 'spring', target: center, stiffness: 4.5, damping: 3.4 },
    }),
  );
  for (let idx = 0; idx < bows.length; idx++) {
    const time = bows[idx]!;
    s.cue('squeeze', time, 0.56, center.x, idx === 0 ? 1.0 : 1.12);
    s.haptic('pulse', time, 0.46, 0.14, 0.48);
    s.light(makeParticle({ kind: 'ring', color: idx === 0 ? peach : roseGold, origin: center, velocity: { dx: 0, dy: 0 }, delay: time, life: 1.05, size: 210 * s.scale }));
  }
  const starPal = [...GOLD_PALETTE, WHITE];
  for (let i = 0; i < s.count(34); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const reach = s.range(60, 175) * s.scale;
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(starPal),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: { dx: 0, dy: -s.range(20, 50) * s.scale },
        delay: s.range(0.3, 2.6),
        life: s.range(0.7, 1.2),
        size: s.range(4, 8) * s.scale,
        spin: s.range(-1.5, 1.5),
        phase: s.range(0, 6.28),
      }),
    );
  }
  const petalPal = [rgb(1, 0.8, 0.6), roseGold, rgb(1, 0.88, 0.6)];
  for (let i = 0; i < s.count(28); i++) {
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(petalPal),
        origin: { x: s.width * s.range(0.1, 0.9), y: s.height * s.range(0.75, 1.0) },
        velocity: { dx: s.range(-10, 10) * s.scale, dy: -s.height * s.range(0.12, 0.22) },
        delay: s.range(0.2, 2.0),
        life: s.range(2.0, 2.7),
        size: s.range(7.5, 11) * s.scale,
        trail: 3,
        spin: s.range(-1.5, 1.5),
        flip: s.range(0.5, 1),
        sway: s.range(10, 20) * s.scale,
        swayRate: s.range(1, 2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('padSwell', 0.18, 0.44, center.x, 1.0);
  s.motif(
    [
      [0.34, 1.189, 0.44],
      [0.68, 1.335, 0.46],
      [1.02, 1.498, 0.5],
      [1.42, 2.0, 0.52],
      [1.88, 1.782, 0.54],
    ],
    'notePluck',
    center.x,
  );
}

function youGotThis(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['💪', '⭐️'];
  const center: Point = { x: s.width / 2, y: s.height * 0.45 };
  const flexes = [0.44, 0.94];
  const amber = rgb(1, 0.68, 0.24);
  s.vignette(0.35, rgb(1, 0.5, 0.15), 0.24, 2.3);
  s.back(makeParticle({ kind: 'ray', color: amber, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.2, life: 2.7, size: 320 * s.scale, trail: 12, spin: -0.32, phase: s.range(0, 6.28) }));
  s.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: { x: center.x, y: center.y + 72 * s.scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.04,
      life: 2.7,
      size: 122 * s.scale,
      trail: 0,
      beats: flexes.map((t) => t - 0.04),
      motion: { kind: 'spring', target: center, stiffness: 8.5, damping: 4.2 },
    }),
  );
  for (let idx = 0; idx < flexes.length; idx++) {
    const time = flexes[idx]!;
    s.cue('pop', time, 0.68, center.x, idx === 0 ? 1.02 : 1.24);
    s.shake(time, idx === 0 ? 4.5 : 7.5, 0.24, 32);
    s.haptic('thud', time, idx === 0 ? 0.72 : 0.96, 0.68, 0.14);
    s.light(makeParticle({ kind: 'ring', color: amber, origin: center, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.62, size: (idx === 0 ? 155 : 230) * s.scale }));
  }
  const cheer = 0.94;
  for (let idx = 0; idx < s.count(14); idx++) {
    s.light(
      makeParticle({
        kind: 'pixel',
        color: idx % 2 === 0 ? GOLD_PALETTE[0]! : WHITE,
        origin: { x: s.width * s.range(0.14, 0.86), y: s.height * s.range(0.68, 0.98) },
        velocity: { dx: 0, dy: -s.height * s.range(0.45, 0.72) },
        delay: cheer + s.range(0, 0.45),
        life: s.range(0.8, 1.2),
        size: s.range(10, 16) * s.scale,
        trail: 1,
      }),
    );
  }
  for (let i = 0; i < s.count(14); i++) {
    s.light(
      makeParticle({
        kind: 'flame',
        color: rgb(1, 0.55, 0.15),
        origin: { x: center.x + s.range(-80, 80) * s.scale, y: s.height * 0.95 },
        velocity: { dx: s.range(-20, 20) * s.scale, dy: -s.height * s.range(0.45, 0.72) },
        delay: cheer + s.range(0, 0.35),
        life: s.range(0.75, 1.15),
        size: s.range(16, 26) * s.scale,
        phase: s.range(0, 6.28),
      }),
    );
  }
  const starPal = [...GOLD_PALETTE, rgb(1, 0.5, 0.3)];
  for (let i = 0; i < s.count(38); i++) {
    const angle = -Math.PI / 2 + s.range(-0.35, 0.35);
    const speed = s.height * s.range(0.7, 1.05);
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(starPal),
        origin: { x: center.x, y: s.height * 0.95 },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: s.height * 0.5,
        drag: 1.2,
        delay: cheer + s.range(0, 0.4),
        life: s.range(1.0, 1.5),
        size: s.range(6, 11) * s.scale,
        spin: s.range(-3, 3),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.motif(
    [
      [0.1, 0.891, 0.58],
      [0.24, 1.189, 0.64],
      [0.38, 1.335, 0.68],
      [0.56, 1.498, 0.72],
      [0.94, 1.782, 0.86],
    ],
    'notePluck',
    center.x,
  );
  s.cue('bassDrop', cheer, 0.76, center.x, 1.12);
  s.cue('applause', cheer + 0.18, 0.64, center.x, 1.08);
}

export const EXPRESS_CHOREOGRAPHIES: Record<string, (stage: EffectStage) => void> = {
  champagne,
  golden_rain: goldenRain,
  victory,
  heartbeat,
  rose_petals: rosePetals,
  love_bubbles: loveBubbles,
  lol,
  boom,
  slap,
  sunshine,
  rain,
  good_night: goodNight,
  fired_up: firedUp,
  mind_blown: mindBlown,
  autumn_leaves: autumnLeaves,
  butterflies,
  fireflies,
  lightning,
  aurora,
  high_five: highFive,
  thank_you: thankYou,
  you_got_this: youGotThis,
};
