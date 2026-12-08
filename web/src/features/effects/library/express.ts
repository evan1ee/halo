import {
  assignSheetMaterials,
  assignMaterial,
  isWarmEmber,
  EffectStage,
  fallingPlate,
  makeParticle,
  particlePosition,
  rgb,
  white,
  type Particle,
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
  for (let idx = 0; idx < s.count(120); idx++) {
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
  for (let i = 0; i < s.count(48); i++) {
    const size = s.range(2.8, 8.5) * s.scale;
    s.front(
      makeParticle({
        kind: 'bubble',
        color: rgb(0.94, 0.72, 0.22),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height + size },
        velocity: { dx: 0, dy: -s.height * s.range(0.28, 0.48) },
        delay: pop + s.range(0.16, 2.1),
        life: s.range(1.5, 2.3),
        size,
        sway: s.range(3, 9) * s.scale,
        swayRate: s.range(3.5, 6.5),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('fizz', pop + 0.14, 0.72, s.width / 2, 1.08);
  s.haptic('flutter', pop + 0.35, 0.28, 0.88, 0.45);

  const clink = 2.05;
  const toastPoint: Point = { x: s.width / 2, y: s.height * 0.38 };
  s.light(makeParticle({ kind: 'flash', color: GOLD_PALETTE[2]!, origin: toastPoint, velocity: { dx: 0, dy: 0 }, delay: clink, life: 0.44, size: 135 * s.scale }));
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
    s.front(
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
  // Phase 2 materials: gold/silver sheets flash like foil as they flip; coloured sheets shade like paper.
  assignSheetMaterials(s.script);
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
  s.motif(
    [
      [0.16, 1.18, 0.42],
      [0.48, 1.38, 0.48],
      [0.86, 1.56, 0.5],
      [1.32, 1.78, 0.52],
    ],
    'clink',
  );
  s.motif(
    [
      [0.32, 1.35, 0.44],
      [0.74, 1.62, 0.48],
      [1.18, 1.92, 0.52],
      [1.68, 2.24, 0.5],
    ],
    'sparklePing',
  );
  s.cue('crystalChoir', 1.15, 0.4, s.width / 2, 1.18);
  s.haptic('flutter', 0.35, 0.18, 0.86, 0.28);
  s.haptic('flutter', 1.35, 0.24, 0.92, 0.36);
  s.haptic('tap', 1.76, 0.22, 0.94, 0.03);
  // Phase 2 materials: gold/silver sheets flash like foil as they flip; coloured sheets shade like paper.
  assignSheetMaterials(s.script);
}

function victory(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.glyphs = ['🏆'];
  s.script.backdrop = 0.15;
  s.script.backdropColor = rgb(0.18, 0.12, 0.02);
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
    s.front(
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
  // Phase 2 materials: gold/silver sheets flash like foil as they flip; coloured sheets shade like paper.
  assignSheetMaterials(s.script);
}

function heartbeat(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  s.script.backdrop = 0.44;
  s.script.backdropColor = rgb(0.12, 0.015, 0.045);
  const center: Point = { x: s.width / 2, y: s.height * 0.48 };
  const beats = [0.42, 0.64, 1.28, 1.5, 2.14, 2.36];
  const ecgRed = rgb(1, 0.22, 0.36);
  s.back(makeParticle({ kind: 'glow', color: LOVE_REDS[0]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.06, life: 3.1, size: 225 * s.scale }));
  s.front(
    makeParticle({
      kind: 'heart',
      color: { ...LOVE_REDS[1]!, a: 0.92 },
      origin: { x: center.x, y: s.height * 0.32 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 3.0,
      size: 78 * s.scale,
      twinkle: true,
      spin: 0,
      swayRate: 0,
      beats: beats.map((t) => t - 0.08),
    }),
  );
  const ecgY = s.height * 0.56;
  const spikeOffsets: readonly (readonly [number, number])[] = [
    [0, 0], [0.1, 0], [0.13, -12], [0.16, 0], [0.18, 18], [0.205, -76], [0.23, 30], [0.255, 0], [0.29, -18], [0.33, 0],
    [0.41, 0], [0.44, -12], [0.47, 0], [0.49, 18], [0.515, -82], [0.54, 32], [0.565, 0], [0.6, -18], [0.64, 0],
    [0.72, 0], [0.75, -12], [0.78, 0], [0.8, 18], [0.825, -74], [0.85, 28], [0.875, 0], [0.91, -18], [0.95, 0], [1, 0],
  ];
  const ecgPts: Point[] = spikeOffsets.map(([u, dy]) => ({ x: s.width * (-0.02 + 1.04 * u), y: ecgY + dy * s.scale }));
  s.stroke(ecgPts, ecgRed, 0.06, 3.15, 3.6 * s.scale, 0.42, true, true);
  s.stroke(ecgPts, rgb(1, 0.45, 0.58), 0.06, 3.15, 2.2 * s.scale, 0.42, false, false);

  for (let index = 0; index < beats.length; index++) {
    const time = beats[index]!;
    const lub = index % 2 === 0;
    s.cue('heartbeat', time, lub ? 0.96 : 0.64, s.width / 2, lub ? 0.86 : 1.2);
    s.haptic('tap', time, lub ? 0.92 : 0.62, lub ? 0.11 : 0.28, 0.05);
    if (lub) {
      s.vignette(time - 0.02, LOVE_REDS[1]!, 0.34, 0.54);
      s.back(makeParticle({ kind: 'glow', color: ecgRed, origin: { x: center.x, y: s.height * 0.32 }, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.46, size: 175 * s.scale }));
      for (let i = 0; i < s.count(8); i++) {
        const angle = s.range(0, 2 * Math.PI);
        const speed = s.range(55, 130) * s.scale;
        s.light(
          makeParticle({
            kind: 'spark',
            color: LOVE_REDS[3]!,
            origin: { x: center.x, y: s.height * 0.32 },
            velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
            drag: 1.8,
            delay: time,
            life: s.range(0.45, 0.72),
            size: s.range(1.8, 3.2) * s.scale,
            twinkle: true,
          }),
        );
      }
    }
  }
  s.cue('padSwell', 1.85, 0.32, s.width / 2, 0.92);
}

function rosePetals(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const petals = [rgb(0.74, 0.03, 0.14), rgb(0.88, 0.1, 0.22), rgb(0.52, 0.02, 0.11), rgb(0.95, 0.24, 0.34)];
  const candleGold = rgb(1, 0.78, 0.44);
  s.vignette(0.08, rgb(0.62, 0.08, 0.16), 0.26, 3.7);
  s.back(makeParticle({ kind: 'glow', color: rgb(0.92, 0.34, 0.26), origin: { x: s.width / 2, y: s.height * 0.78 }, velocity: { dx: 0, dy: 0 }, delay: 0, life: 3.7, size: 240 * s.scale }));
  const center: Point = { x: s.width / 2, y: s.height * 0.44 };
  for (let idx = 0; idx < s.count(22); idx++) {
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(petals),
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0.08, 1.15),
        life: s.range(2.5, 3.2),
        size: s.range(12.5, 18.0) * s.scale,
        trail: 14,
        spin: s.range(-1.1, 1.1),
        flip: s.range(0.32, 0.72),
        phase: idx * 0.62,
        motion: { kind: 'orbital', center, startRadius: s.range(55, 185) * s.scale, radialVelocity: s.range(-14, 10) * s.scale, angularVelocity: s.range(0.45, 0.85) },
      }),
    );
  }
  for (let i = 0; i < s.count(52); i++) {
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(petals),
        origin: { x: s.width * s.range(0.04, 0.96), y: s.height * s.range(-0.14, 0.32) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: s.height * s.range(0.09, 0.16) },
        delay: s.range(0, 1.45),
        life: s.range(2.8, 3.5),
        size: s.range(12.0, 18.5) * s.scale,
        trail: 14,
        spin: s.range(-0.9, 0.9),
        flip: s.range(0.28, 0.68),
        sway: s.range(22, 44) * s.scale,
        swayRate: s.range(0.68, 1.25),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(16); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: candleGold,
        origin: { x: s.width * s.range(0.15, 0.85), y: s.height * s.range(0.62, 0.98) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(18, 42) * s.scale },
        delay: s.range(0.15, 2.2),
        life: s.range(1.1, 1.8),
        size: s.range(1.4, 2.3) * s.scale,
        twinkle: true,
      }),
    );
  }
  s.cue('padSwell', 0.12, 0.42, s.width / 2, 0.78);
  s.motif(
    [
      [0.26, 1.0, 0.42],
      [0.68, 1.189, 0.44],
      [1.12, 1.498, 0.48],
      [1.64, 1.888, 0.46],
      [2.14, 2.0, 0.5],
    ],
    'harp',
  );
  s.haptic('pulse', 0.45, 0.12, 0.08, 0.42);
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
  for (let wave = 0; wave < 4; wave++) {
    const time = 0.08 + wave * 0.52;
    const x = s.width * (0.22 + wave * 0.19) + s.range(-18, 18) * s.scale;
    const pitch = 0.84 + wave * 0.14;
    s.cue('boing', time, s.range(0.56, 0.82), x, pitch);
    s.haptic('tap', time, 0.36 + wave * 0.06, 0.48, 0.04);
    if (wave === 2) {
      s.cue('laughChime', time + 0.08, 0.78, x, 1.08);
    }
    const waveFaces = Math.max(2, s.count(4));
    for (let i = 0; i < waveFaces; i++) {
      const angle = -Math.PI / 2 + s.range(-0.42, 0.42);
      const speed = s.height * s.range(0.84, 1.18);
      s.front(
        makeParticle({
          kind: 'glyph',
          color: YELLOW,
          origin: { x: x + s.range(-26, 26) * s.scale, y: s.height * 0.88 },
          velocity: { dx: Math.cos(angle) * speed * 0.42, dy: Math.sin(angle) * speed },
          gravity: s.height * 1.45,
          delay: time + s.range(0, 0.14),
          life: s.range(1.65, 2.05),
          size: s.range(38, 56) * s.scale,
          trail: s.random.nextMod(kinds),
          spin: s.range(-2.5, 2.5),
          phase: s.range(-0.3, 0.3),
          motion: { kind: 'bounce', floorY: s.height * 0.88, restitution: s.range(0.52, 0.72) },
        }),
      );
    }
    for (let i = 0; i < s.count(7); i++) {
      const side = s.chance(0.5) ? 1 : -1;
      s.front(
        makeParticle({
          kind: 'drop',
          color: rgb(0.25, 0.76, 1),
          origin: { x: x + side * 16 * s.scale, y: s.height * 0.65 },
          velocity: { dx: side * s.range(120, 260) * s.scale, dy: -s.range(180, 340) * s.scale },
          gravity: 540 * s.scale,
          delay: time + s.range(0.08, 0.25),
          life: s.range(0.55, 0.85),
          size: s.range(2.4, 4.0) * s.scale,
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
  s.script.backdrop = 0.18;
  s.script.backdropColor = rgb(0.12, 0.04, 0.02);
  s.script.backdropDelay = 0.22;
  s.script.backdropHoldEnd = 1.65;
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

  s.front(makeParticle({ kind: 'burst', color: rgb(1, 0.86, 0.18), origin: center, velocity: { dx: 0, dy: 0 }, delay: hit, life: 0.92, size: 158 * s.scale, spin: 0.2, phase: s.range(0, 6.28) }));
  for (let idx = 0; idx < 10; idx++) {
    const angle = (idx / 10) * 2 * Math.PI + s.range(-0.1, 0.1);
    const speed = s.range(520, 780) * s.scale;
    s.front(
      makeParticle({
        kind: 'drop',
        color: rgb(0.95, 0.45, 0.08),
        origin: { x: center.x + Math.cos(angle) * 58 * s.scale, y: center.y + Math.sin(angle) * 58 * s.scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.6,
        delay: hit,
        life: 0.36,
        size: s.range(2.2, 3.8) * s.scale,
        trail: 0.05,
      }),
    );
  }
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
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick([rgb(0.96, 0.64, 0.08), ORANGE, rgb(0.98, 0.32, 0.14)]),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.5,
        delay: hit,
        life: s.range(0.5, 0.85),
        size: s.range(5.5, 10.5) * s.scale,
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
  s.script.backdrop = 0.05;
  s.script.backdropColor = rgb(0.96, 0.66, 0.14);
  const left = s.chance(0.3);
  const sun: Point = { x: left ? s.width * 0.12 : s.width * 0.88, y: s.height * 0.08 };
  const amber = rgb(0.96, 0.62, 0.1);
  const honey = rgb(1, 0.78, 0.22);
  s.vignette(0.08, amber, 0.18, 3.5);
  s.back(makeParticle({ kind: 'ray', color: amber, origin: sun, velocity: { dx: 0, dy: 0 }, delay: 0, life: 3.7, size: Math.max(s.width, s.height) * 1.1, trail: 12, spin: left ? 0.05 : -0.05, phase: s.range(0, 6.28) }));
  for (const offset of [-0.28, -0.04, 0.22, 0.44]) {
    const dx = left ? 0.68 + offset * 0.35 : -0.68 + offset * 0.35;
    s.back(makeParticle({ kind: 'beam', color: honey, origin: sun, velocity: { dx, dy: 0.92 }, delay: 0.04, life: 3.6, size: Math.max(s.width, s.height) * 1.15, trail: 0.13, sway: 0.05, swayRate: 0.58, phase: offset * 4 }));
  }
  s.back(makeParticle({ kind: 'orb', color: honey, origin: sun, velocity: { dx: 0, dy: 0 }, delay: 0.02, life: 3.7, size: 72 * s.scale, trail: 6 }));
  for (let i = 0; i < s.count(28); i++) {
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick([amber, honey, rgb(0.92, 0.56, 0.08)]),
        origin: { x: s.width * s.range(0.06, 0.94), y: s.height * s.range(0.1, 0.84) },
        velocity: { dx: (left ? 1 : -1) * s.range(4, 14) * s.scale, dy: -s.range(6, 18) * s.scale },
        delay: s.range(0.18, 2.7),
        life: s.range(0.75, 1.3),
        size: s.range(3.6, 7.2) * s.scale,
        spin: s.range(-0.9, 0.9),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(18); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: honey,
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.08, 0.78) },
        velocity: { dx: s.range(-8, 8) * s.scale, dy: -s.range(4, 14) * s.scale },
        delay: s.range(0.15, 2.6),
        life: s.range(0.9, 1.5),
        size: s.range(1.4, 2.4) * s.scale,
        twinkle: true,
      }),
    );
  }
  s.cue('padSwell', 0.06, 0.44, sun.x, 1.335);
  s.motif(
    [
      [0.22, 1.335, 0.42],
      [0.5, 1.682, 0.46],
      [0.8, 2.0, 0.5],
      [1.14, 2.67, 0.52],
    ],
    'harp',
    sun.x,
  );
  s.cue('breeze', 0.35, 0.22, s.width / 2, 1.12);
  s.haptic('swell', 0.2, 0.16, 0.12, 0.72);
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
  s.haptic('swell', 0.45, 0.1, 0.06, 0.68);
}

function firedUp(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.backdrop = 0.24;
  s.script.backdropColor = rgb(0.14, 0.03, 0.01);
  const crimson = rgb(0.92, 0.18, 0.04);
  const orange = rgb(1, 0.44, 0.05);
  const gold = rgb(1, 0.78, 0.16);
  const flames = [crimson, orange, gold];
  s.vignette(0.06, crimson, 0.38, 3.1);
  s.shake(0.32, 6.5, 0.34, 30);
  for (let i = 0; i < s.count(28); i++) {
    s.back(
      makeParticle({
        kind: 'glow',
        color: s.pick(flames),
        origin: { x: s.width * s.range(-0.04, 1.04), y: s.height * s.range(0.92, 1.04) },
        velocity: { dx: s.range(-10, 10) * s.scale, dy: -s.height * s.range(0.06, 0.14) },
        delay: s.range(0, 2.2),
        life: s.range(0.85, 1.35),
        size: s.range(75, 140) * s.scale,
      }),
    );
  }
  for (let index = 0; index < s.count(34); index++) {
    const xFrac = ((index % 17) + s.range(0.1, 0.9)) / 17;
    const isFront = index % 2 === 0;
    const p = makeParticle({
      kind: 'flame',
      color: isFront ? crimson : orange,
      origin: { x: s.width * xFrac, y: s.height * s.range(0.9, 1.03) },
      velocity: { dx: s.range(-14, 14) * s.scale, dy: -s.height * s.range(0.1, 0.22) },
      delay: s.range(0, 2.0),
      life: s.range(0.72, 1.2),
      size: s.range(26, 52) * s.scale,
      phase: s.range(0, 6.28),
    });
    if (isFront) s.front(p);
    else s.light(p);
  }
  for (let i = 0; i < s.count(18); i++) {
    s.light(
      makeParticle({
        kind: 'flame',
        color: gold,
        origin: { x: s.width * s.range(0.06, 0.94), y: s.height * s.range(0.94, 1.04) },
        velocity: { dx: s.range(-10, 10) * s.scale, dy: -s.height * s.range(0.08, 0.18) },
        delay: s.range(0.08, 2.1),
        life: s.range(0.6, 1.0),
        size: s.range(18, 32) * s.scale,
        phase: s.range(0, 6.28),
      }),
    );
  }
  const embers = [orange, gold, rgb(1, 0.92, 0.55)];
  for (let i = 0; i < s.count(64); i++) {
    const isFront = s.chance(0.35);
    const origin = { x: s.width * s.range(0.02, 0.98), y: s.height * s.range(0.84, 1.0) };
    const velocity = { dx: s.range(-26, 26) * s.scale, dy: -s.height * s.range(0.3, 0.62) };
    const delay = s.range(0, 2.4);
    const life = s.range(0.85, 1.45);
    const phase = s.range(0, 6.28);
    const motion = { kind: 'wave' as const, amplitude: s.range(10, 26) * s.scale, frequency: s.range(3.2, 6.0) };
    if (isFront) {
      s.front(
        makeParticle({
          kind: 'star',
          color: orange,
          origin,
          velocity,
          drag: 0.4,
          delay,
          life: life * 0.85,
          size: s.range(2.8, 5.2) * s.scale,
          spin: s.range(-3, 3),
          phase,
          motion,
        }),
      );
    } else {
      s.light(
        makeParticle({
          kind: 'spark',
          color: s.pick(embers),
          origin,
          velocity,
          drag: 0.35,
          delay,
          life,
          size: s.range(1.3, 2.6) * s.scale,
          trail: 0.065,
          twinkle: true,
          phase,
          motion,
        }),
      );
    }
  }
  s.cue('fire', 0.06, 0.85, s.width / 2, 0.95);
  s.cue('crackle', 0.22, 0.62, s.width * 0.42, 1.08);
  s.cue('roar', 0.26, 0.78, s.width / 2, 1.02);
  s.cue('bassDrop', 0.32, 0.72, s.width / 2, 0.9);
  s.haptic('swell', 0.08, 0.54, 0.28, 0.3);
  s.haptic('thud', 0.32, 0.88, 0.3, 0.26);
  s.haptic('flutter', 1.15, 0.32, 0.45, 0.55);
  s.cue('fire', 1.32, 0.72, s.width * 0.6, 1.08);
  // Phase 2 materials: layered combustion tongues, black-body cooling embers.
  assignMaterial(s.script, ['flame'], 'combustion');
  assignMaterial(s.script, ['spark'], 'ember', (p) => isWarmEmber(p.color));
}

function mindBlown(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  s.script.glyphs = ['🤯'];
  s.script.backdrop = 0.42;
  s.script.backdropColor = rgb(0.08, 0.02, 0.18);
  s.script.backdropDelay = 0.8;
  s.script.backdropHoldEnd = 2.45;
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
  for (let i = 0; i < s.count(14); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: s.pick(palette),
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: blast + 0.04,
        life: s.range(1.0, 1.5),
        size: s.range(2.0, 3.4) * s.scale,
        trail: 0.14,
        twinkle: true,
        phase: s.range(0, 6.28),
        motion: { kind: 'orbital', center, startRadius: 24 * s.scale, radialVelocity: s.range(140, 240) * s.scale, angularVelocity: s.range(3.2, 5.2) },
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
  for (const gust of gusts) {
    for (let i = 0; i < s.count(42); i++) {
      s.front(
        fallingPlate(makeParticle({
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
        }), i % 2 === 0),
      );
    }
    s.cue('breeze', gust, gust < 0.5 ? 0.65 : 0.52, dir > 0 ? s.width * 0.2 : s.width * 0.8, gust < 0.5 ? 0.92 : 1.08);
    s.haptic('swell', gust, 0.24, 0.22, 0.52);
  }
  s.cue('flutter', 0.28, 0.42, s.width / 2, 0.84);
  s.motif(
    [
      [0.36, 1.335, 0.38],
      [0.76, 1.189, 0.4],
      [1.16, 1.0, 0.42],
      [1.64, 0.891, 0.38],
    ],
    'harp',
  );
}

function butterflies(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  const wings = [
    rgb(0.98, 0.54, 0.14),
    rgb(0.22, 0.62, 0.98),
    rgb(0.94, 0.36, 0.62),
    rgb(0.62, 0.4, 0.96),
    rgb(0.96, 0.78, 0.18),
  ];
  for (let index = 0; index < s.count(18); index++) {
    const size = s.range(15, 25) * s.scale;
    const color = s.pick(wings);
    const delay = s.range(0, 1.25);
    const life = s.range(2.7, 3.35);
    const fromLeft = index % 2 === 0;
    const isHoverer = index % 4 === 0;
    let origin: Point;
    let motion: Particle['motion'];
    if (isHoverer) {
      const anchor: Point = { x: s.width * s.range(0.22, 0.78), y: s.height * s.range(0.24, 0.72) };
      origin = anchor;
      motion = {
        kind: 'figureEight',
        center: anchor,
        radiusX: s.range(58, 115) * s.scale,
        radiusY: s.range(36, 72) * s.scale,
        rate: s.range(1.1, 1.8),
      };
    } else {
      const startY = s.height * s.range(0.22, 0.82);
      const endY = s.height * s.range(0.1, 0.66);
      origin = { x: fromLeft ? -size * 2 : s.width + size * 2, y: startY };
      const c1: Point = {
        x: s.width * (fromLeft ? s.range(0.25, 0.55) : s.range(0.45, 0.75)),
        y: s.height * s.range(0.15, 0.78),
      };
      const c2: Point = {
        x: s.width * (fromLeft ? s.range(0.55, 0.85) : s.range(0.15, 0.45)),
        y: s.height * s.range(0.12, 0.72),
      };
      motion = {
        kind: 'bezier',
        control1: c1,
        control2: c2,
        target: { x: fromLeft ? s.width + size * 2 : -size * 2, y: endY },
      };
    }
    const bfly = makeParticle({
      kind: 'butterfly',
      color,
      origin,
      velocity: { dx: 0, dy: 0 },
      delay,
      life,
      size,
      spin: fromLeft ? 0.28 : -0.28,
      flip: s.range(3.4, 5.4),
      sway: s.range(6, 14) * s.scale,
      swayRate: s.range(1.8, 3.2),
      phase: s.range(0, 6.28),
      bob: s.range(6, 14) * s.scale,
      motion,
    });
    s.front(bfly);
    for (let sIdx = 1; sIdx <= 2; sIdx++) {
      const sampleAge = life * (0.26 + sIdx * 0.24);
      const pt = particlePosition(bfly, sampleAge);
      s.front(
        makeParticle({
          kind: 'star',
          color: rgb(1, 0.82, 0.34),
          origin: pt,
          velocity: { dx: s.range(-10, 10) * s.scale, dy: s.range(6, 18) * s.scale },
          delay: delay + sampleAge,
          life: s.range(0.55, 0.85),
          size: s.range(3.2, 5.8) * s.scale,
          spin: s.range(-1.8, 1.8),
          phase: s.range(0, 6.28),
        }),
      );
    }
  }
  s.cue('flutter', 0.14, 0.46, s.width * 0.35, 1.28);
  s.cue('flutter', 1.12, 0.4, s.width * 0.65, 1.42);
  s.motif(
    [
      [0.2, 1.498, 0.34],
      [0.64, 1.782, 0.36],
      [1.16, 2.0, 0.38],
      [1.72, 2.67, 0.36],
    ],
    'windChime',
  );
  s.haptic('flutter', 0.22, 0.14, 0.38, 0.28);
  s.haptic('flutter', 1.22, 0.14, 0.4, 0.26);
}

function fireflies(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.backdrop = 0.62;
  s.script.backdropColor = rgb(0.02, 0.07, 0.08);
  const glows = [rgb(0.86, 1, 0.4), rgb(1, 0.96, 0.52), rgb(0.68, 1, 0.56)];
  s.back(makeParticle({ kind: 'glow', color: rgb(0.16, 0.42, 0.26), origin: { x: s.width / 2, y: s.height * 0.92 }, velocity: { dx: 0, dy: 0 }, delay: 0.05, life: 4.0, size: 280 * s.scale }));
  for (let i = 0; i < s.count(48); i++) {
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
  s.motif(
    [
      [0.24, 1.498, 0.32],
      [0.88, 2.0, 0.34],
      [1.56, 1.682, 0.34],
      [2.28, 1.498, 0.34],
    ],
    'windChime',
  );
  s.cue('padSwell', 0.4, 0.28, s.width / 2, 0.84);
  s.haptic('swell', 0.55, 0.1, 0.08, 0.55);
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
        delay: s.range(0, 0.4),
        life: s.range(2.4, 2.8),
        size: s.range(72, 122) * s.scale,
      }),
    );
  }
  const strikes = [0.28, 1.38];
  if (s.intensity === 'epic' || s.chance(0.5)) strikes.push(2.15);
  for (let index = 0; index < strikes.length; index++) {
    const time = strikes[index]!;
    const start: Point = { x: s.width * s.range(0.2, 0.8), y: -10 * s.scale };
    const end: Point = { x: start.x + s.width * s.range(-0.25, 0.25), y: s.height * s.range(0.55, 0.85) };
    const path = boltPath(s, start, end, 9, 38 * s.scale);
    s.light(makeParticle({ kind: 'bolt', color: electric, origin: start, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.5, size: 2.3 * s.scale, phase: s.range(0, 6.28), points: path }));
    const forks = index === 0 ? 3 : 2;
    for (let f = 0; f < forks; f++) {
      const from = path[s.random.nextMod(path.length - 3) + 1]!;
      const to: Point = { x: from.x + s.range(-125, 125) * s.scale, y: from.y + s.range(75, 195) * s.scale };
      s.light(makeParticle({ kind: 'bolt', color: electric, origin: from, velocity: { dx: 0, dy: 0 }, delay: time + 0.03, life: 0.34, size: 1.2 * s.scale, phase: s.range(0, 6.28), points: boltPath(s, from, to, 5, 22 * s.scale) }));
    }
    s.light(makeParticle({ kind: 'ring', color: electric, origin: end, velocity: { dx: 0, dy: 0 }, delay: time + 0.02, life: 0.42, size: 95 * s.scale, flip: 0.35 }));
    s.vignette(time, electric, 0.34, 0.48);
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
          life: s.range(0.3, 0.62),
          size: s.range(1.1, 1.9) * s.scale,
          twinkle: true,
        }),
      );
    }
  }
  s.flash(2.35, rgb(0.72, 0.84, 1), 0.22, 0.18);
  for (let i = 0; i < s.count(48); i++) {
    const speed = s.height * s.range(1.2, 1.52);
    s.front(
      makeParticle({
        kind: 'drop',
        color: { ...electric, a: 0.45 },
        origin: { x: s.width * s.range(-0.1, 1.1), y: -s.height * s.range(0.02, 0.2) },
        velocity: { dx: -speed * 0.1, dy: speed },
        delay: s.range(0.2, 2.35),
        life: s.range(0.55, 0.82),
        size: s.range(0.8, 1.3) * s.scale,
        trail: 0.04,
      }),
    );
  }
}

function aurora(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  s.script.backdrop = 0.78;
  s.script.backdropColor = rgb(0.01, 0.025, 0.09);
  const curtains = [
    rgb(0.14, 0.96, 0.58),
    rgb(0.16, 0.84, 0.92),
    rgb(0.62, 0.34, 0.98),
    rgb(0.32, 1, 0.72),
    rgb(0.22, 0.68, 1),
    rgb(0.74, 0.36, 0.92),
  ];
  s.vignette(0.2, curtains[0]!, 0.18, 3.7);
  for (let index = 0; index < 6; index++) {
    const dir = index % 2 === 0 ? 1 : -1;
    const ribbon = makeParticle({
      kind: 'ribbon',
      color: curtains[index]!,
      origin: { x: 0, y: s.height * (0.06 + 0.055 * index) + s.range(-14, 14) * s.scale },
      velocity: { dx: 0, dy: s.range(-5, 5) * s.scale },
      delay: 0.06 + index * 0.22,
      life: s.range(3.1, 3.65),
      size: s.height * s.range(0.24, 0.36),
      twinkle: true,
      sway: s.range(22, 42) * s.scale,
      swayRate: s.range(0.55, 1.1) * dir,
      phase: s.range(0, 6.28),
    });
    if (index < 4) s.back(ribbon);
    else s.light(ribbon);
  }
  for (let i = 0; i < s.count(76); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: WHITE,
        origin: { x: s.width * s.unit(), y: s.height * s.range(0, 0.82) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0, 0.75),
        life: s.range(3.2, 3.9),
        size: s.range(0.6, 1.65) * s.scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < s.count(10); i++) {
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(curtains),
        origin: { x: s.width * s.range(0.06, 0.94), y: s.height * s.range(0.1, 0.56) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0.45, 2.8),
        life: s.range(0.7, 1.1),
        size: s.range(3.6, 6.8) * s.scale,
        spin: s.range(-0.8, 0.8),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('breeze', 0, 0.28, s.width / 2, 0.84);
  s.cue('padSwell', 0.16, 0.54, s.width * 0.38, 0.72);
  s.cue('crystalChoir', 0.92, 0.48, s.width * 0.62, 0.96);
  s.cue('padSwell', 1.75, 0.44, s.width / 2, 0.96);
  s.haptic('swell', 0.35, 0.09, 0.06, 0.85);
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
  s.flash(meet, rgb(1, 0.92, 0.72), 0.28, 0.18);
  s.front(makeParticle({ kind: 'glyph', color: YELLOW, origin: center, velocity: { dx: 0, dy: -60 * s.scale }, drag: 1.5, delay: meet + 0.34, life: 1.9, size: 112 * s.scale, trail: 2, beats: [0.48] }));
  const palette = [rgb(0.98, 0.7, 0.12), rgb(0.98, 0.44, 0.18), rgb(0.95, 0.3, 0.38)];
  for (let i = 0; i < s.count(38); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(200, 470) * s.scale;
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick(palette),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.2,
        delay: meet,
        life: s.range(0.6, 1.0),
        size: s.range(5.5, 10.5) * s.scale,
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
  s.cue('sparklePing', meet + 0.32, 0.6, center.x, 1.24);
  s.cue('applause', meet + 0.42, 0.62, center.x, 1.06);
  s.haptic('tap', meet + 0.36, 0.52, 0.85, 0.04);
}

function thankYou(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  s.script.glyphs = ['🙏'];
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const bows = [0.68, 1.58];
  const peach = rgb(1, 0.76, 0.44);
  const roseGold = rgb(1, 0.68, 0.72);
  s.vignette(0.08, peach, 0.22, 3.4);
  s.back(makeParticle({ kind: 'glow', color: peach, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0, life: 3.5, size: 245 * s.scale }));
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
    s.cue('squeeze', time, 0.52, center.x, idx === 0 ? 1.0 : 1.12);
    s.haptic('pulse', time, 0.32, 0.14, 0.44);
    s.back(makeParticle({ kind: 'glow', color: idx === 0 ? peach : roseGold, origin: center, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.95, size: 215 * s.scale }));
  }
  for (let i = 0; i < s.count(32); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const reach = s.range(60, 175) * s.scale;
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick(GOLD_PALETTE),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: { dx: 0, dy: -s.range(22, 52) * s.scale },
        delay: s.range(0.28, 2.5),
        life: s.range(0.7, 1.2),
        size: s.range(4.2, 8.2) * s.scale,
        spin: s.range(-1.5, 1.5),
        phase: s.range(0, 6.28),
      }),
    );
  }
  const petalPal = [rgb(0.96, 0.68, 0.42), roseGold, rgb(0.98, 0.78, 0.44)];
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
      [0.34, 1.189, 0.42],
      [0.68, 1.335, 0.44],
      [1.02, 1.498, 0.48],
      [1.42, 2.0, 0.5],
      [1.88, 1.782, 0.5],
    ],
    'harp',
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
  }
  const cheer = 0.94;
  for (let idx = 0; idx < s.count(20); idx++) {
    s.front(
      makeParticle({
        kind: 'pixel',
        color: idx % 2 === 0 ? rgb(0.96, 0.58, 0.08) : rgb(0.98, 0.76, 0.16),
        origin: { x: s.width * s.range(0.12, 0.88), y: s.height * s.range(0.66, 0.98) },
        velocity: { dx: 0, dy: -s.height * s.range(0.45, 0.72) },
        delay: cheer + s.range(0, 0.48),
        life: s.range(0.8, 1.25),
        size: s.range(10, 16) * s.scale,
        trail: 1,
      }),
    );
  }
  const starPal = [rgb(0.96, 0.66, 0.1), rgb(0.96, 0.42, 0.18), rgb(1, 0.78, 0.24)];
  for (let i = 0; i < s.count(38); i++) {
    const angle = -Math.PI / 2 + s.range(-0.35, 0.35);
    const speed = s.height * s.range(0.7, 1.05);
    s.front(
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
