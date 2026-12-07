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
const TWO_PI = 2 * Math.PI;

const WHITE: RGBA = white(1);
const BLACK: RGBA = white(0);
const YELLOW: RGBA = rgb(1, 0.8, 0);
const ORANGE: RGBA = rgb(1, 0.58, 0);
const RED: RGBA = rgb(1, 0.23, 0.19);
const GREEN: RGBA = rgb(0.2, 0.78, 0.35);
const PINK: RGBA = rgb(1, 0.18, 0.33);
const PURPLE: RGBA = rgb(0.69, 0.32, 0.87);

function withOpacity(color: RGBA, opacity: number): RGBA {
  return { r: color.r, g: color.g, b: color.b, a: (color.a ?? 1) * opacity };
}

// ============================================================================
// Celebrate (Celebrate.swift)
// ============================================================================

const GOLD_PALETTE: readonly RGBA[] = [
  rgb(1, 0.84, 0.35),
  rgb(1, 0.74, 0.2),
  rgb(1, 0.93, 0.62),
  rgb(0.93, 0.66, 0.22),
];

function champagne(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🍾', '🥂'];
  const mouth: Point = { x: width * stage.range(0.4, 0.6), y: height * 0.86 };
  const pop = 0.35;
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: GREEN,
      origin: { x: mouth.x, y: mouth.y + 30 * scale },
      velocity: { dx: 0, dy: -60 * scale },
      drag: 3,
      delay: 0,
      life: 1.4,
      size: 70 * scale,
      trail: 0,
      spin: 0,
      beats: [pop - 0.02],
    }),
  );
  stage.cue('pop', pop, 1, mouth.x);
  stage.cue('cannon', pop + 0.02, 0.55, mouth.x);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: GOLD_PALETTE[0]!,
      origin: mouth,
      velocity: ZERO,
      delay: pop,
      life: 0.35,
      size: 120 * scale,
    }),
  );
  // The spray: golden drops that fountain up and fall back.
  for (let i = 0; i < stage.count(130); i++) {
    const angle = -Math.PI / 2 + stage.range(-0.42, 0.42);
    const speed = stage.range(0.75, 1.2) * height;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(GOLD_PALETTE),
        origin: mouth,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 1.25,
        drag: 0.9,
        delay: pop + stage.range(0, 0.4),
        life: stage.range(1.6, 2.2),
        size: stage.range(4, 8) * scale,
        trail: 1,
        spin: stage.range(-2, 2),
        flip: stage.range(0.8, 1.6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  // Bubbles fizzing up from the bottom.
  for (let i = 0; i < stage.count(34); i++) {
    const size = stage.range(4, 11) * scale;
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: rgb(0.92, 0.66, 0.16),
        origin: { x: width * stage.range(0.05, 0.95), y: height + size },
        velocity: { dx: 0, dy: -height * stage.range(0.22, 0.4) },
        delay: pop + stage.range(0.2, 2.2),
        life: stage.range(1.6, 2.4),
        size,
        sway: stage.range(4, 12) * scale,
        swayRate: stage.range(3, 6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('fizz', pop + 0.15, 0.7, width / 2);
  const clink = 2.1;
  stage.light(
    makeParticle({
      kind: 'flash',
      color: GOLD_PALETTE[2]!,
      origin: { x: width / 2, y: height * 0.38 },
      velocity: ZERO,
      delay: clink,
      life: 0.4,
      size: 110 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: YELLOW,
      origin: { x: width / 2, y: height * 0.46 },
      velocity: { dx: 0, dy: -height * 0.06 * 3 },
      drag: 3,
      delay: clink - 0.45,
      life: 1.9,
      size: 96 * scale,
      trail: 1,
      beats: [0.45],
    }),
  );
  stage.cue('chime', clink, 0.65, width / 2);
  for (let i = 0; i < stage.count(16); i++) {
    const angle = stage.range(0, TWO_PI);
    const reach = stage.range(30, 90) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(GOLD_PALETTE),
        origin: { x: width / 2 + Math.cos(angle) * reach, y: height * 0.4 + Math.sin(angle) * reach },
        velocity: ZERO,
        delay: clink + stage.range(0, 0.4),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
}

function goldenRain(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.42;
  stage.script.backdropColor = rgb(0.12, 0.07, 0.02);
  for (let i = 0; i < stage.count(70); i++) {
    const speed = height * stage.range(0.75, 1.1);
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withOpacity(stage.pick(GOLD_PALETTE), 0.9),
        origin: { x: width * stage.range(0, 1), y: -height * stage.range(0.02, 0.3) },
        velocity: { dx: stage.range(-8, 8) * scale, dy: speed },
        delay: stage.range(0, 2.4),
        life: stage.range(1.2, 1.6),
        size: stage.range(1.2, 2.4) * scale,
        trail: stage.range(0.06, 0.12),
      }),
    );
  }
  for (let i = 0; i < stage.count(60); i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(GOLD_PALETTE),
        origin: { x: width * stage.range(0, 1), y: height * stage.range(-0.1, 0.4) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: height * stage.range(0.12, 0.22) },
        delay: stage.range(0, 1.8),
        life: stage.range(2.4, 3.0),
        size: stage.range(2.5, 4.5) * scale,
        trail: 1,
        spin: stage.range(-4, 4),
        flip: stage.range(1, 3),
        sway: stage.range(6, 14) * scale,
        swayRate: stage.range(1.5, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(30); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(GOLD_PALETTE),
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.05, 0.9) },
        velocity: { dx: 0, dy: stage.range(10, 30) * scale },
        delay: stage.range(0.2, 3.0),
        life: stage.range(0.5, 0.9),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('shimmer', 0.1, 0.6, width * 0.35);
  stage.cue('rain', 0.2, 0.35, width / 2);
  stage.cue('shimmer', 1.4, 0.5, width * 0.65);
  stage.cue('chime', 2.6, 0.5, width / 2);
}

function victory(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🏆'];
  const center: Point = { x: width / 2, y: height * 0.4 };
  const peak = 0.55;
  stage.cue('fanfare', 0.1, 0.85, width / 2);
  stage.back(
    makeParticle({
      kind: 'ray',
      color: GOLD_PALETTE[0]!,
      origin: center,
      velocity: ZERO,
      delay: 0.25,
      life: 3.0,
      size: 330 * scale,
      trail: 14,
      spin: 0.25,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: GOLD_PALETTE[1]!,
      origin: center,
      velocity: ZERO,
      delay: 0.3,
      life: 2.8,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: YELLOW,
      origin: { x: center.x, y: center.y + height * 0.35 },
      velocity: { dx: 0, dy: -height * 0.35 * 4 },
      drag: 4,
      delay: 0,
      life: 3.1,
      size: 120 * scale,
      trail: 0,
      beats: [peak, peak + 0.42],
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: GOLD_PALETTE[0]!,
      origin: center,
      velocity: ZERO,
      delay: peak,
      life: 0.8,
      size: 160 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: GOLD_PALETTE[2]!,
      origin: center,
      velocity: ZERO,
      delay: peak,
      life: 0.4,
      size: 160 * scale,
    }),
  );
  const finale = peak + 0.42;
  const goldAndWhite: readonly RGBA[] = [...GOLD_PALETTE, WHITE];
  for (const corner of [0.0, 1.0]) {
    const origin: Point = { x: width * corner, y: height * 0.95 };
    stage.cue('cannon', finale, 0.8, origin.x);
    for (let i = 0; i < stage.count(60); i++) {
      const angle = -Math.PI / 2 + (corner === 0 ? 1 : -1) * stage.range(0.15, 0.6);
      const speed = stage.range(0.7, 1.05) * height;
      stage.confetti(
        origin,
        { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        finale + stage.range(0, 0.15),
        goldAndWhite,
        height * 0.55,
        1.8,
      );
    }
  }
  for (let i = 0; i < stage.count(24); i++) {
    const angle = stage.range(0, TWO_PI);
    const reach = stage.range(80, 170) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(GOLD_PALETTE),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: ZERO,
        delay: peak + stage.range(0, 1.6),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 10) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('shimmer', finale + 0.3, 0.5, width / 2);
}

// ============================================================================
// Love (Love.swift)
// ============================================================================

const LOVE_REDS: readonly RGBA[] = [
  rgb(1, 0.23, 0.4),
  rgb(0.95, 0.15, 0.3),
  rgb(1, 0.42, 0.6),
  rgb(1, 0.6, 0.75),
];

function heartbeat(stage: EffectStage): void {
  const { width, height, scale } = stage;
  const center: Point = { x: width / 2, y: height * 0.42 };
  const beats = [0.45, 0.68, 1.35, 1.58, 2.25, 2.48];
  stage.back(
    makeParticle({
      kind: 'glow',
      color: LOVE_REDS[0]!,
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.3,
      size: 200 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'heart',
      color: LOVE_REDS[1]!,
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.3,
      size: 150 * scale,
      twinkle: true,
      spin: 0.04,
      swayRate: 2,
      beats: beats.map((t) => t - 0.1),
    }),
  );
  for (let index = 0; index < beats.length; index++) {
    const time = beats[index]!;
    const lub = index % 2 === 0;
    stage.cue('heartbeat', time, lub ? 0.95 : 0.6, width / 2);
    if (!lub) continue;
    stage.front(
      makeParticle({
        kind: 'ring',
        color: LOVE_REDS[2]!,
        origin: center,
        velocity: ZERO,
        delay: time,
        life: 0.9,
        size: 170 * scale,
      }),
    );
    for (let i = 0; i < stage.count(10); i++) {
      const angle = stage.range(0, TWO_PI);
      const speed = stage.range(60, 140) * scale;
      stage.front(
        makeParticle({
          kind: 'star',
          color: LOVE_REDS[3]!,
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          drag: 1.5,
          delay: time,
          life: stage.range(0.5, 0.8),
          size: stage.range(3, 6) * scale,
          spin: stage.range(-2, 2),
          phase: stage.range(0, 6.28),
        }),
      );
    }
  }
  for (let i = 0; i < stage.count(14); i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(LOVE_REDS),
        origin: {
          x: center.x + stage.range(-50, 50) * scale,
          y: center.y + stage.range(-20, 30) * scale,
        },
        velocity: { dx: stage.range(-60, 60) * scale, dy: -stage.range(90, 170) * scale },
        drag: 0.6,
        delay: 2.3 + stage.range(0, 0.4),
        life: stage.range(1.2, 1.7),
        size: stage.range(14, 26) * scale,
        spin: 0.25,
        sway: stage.range(6, 14) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('shimmer', 2.5, 0.4, width / 2);
}

function rosePetals(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌹'];
  const petals: readonly RGBA[] = [
    rgb(0.78, 0.05, 0.16),
    rgb(0.9, 0.12, 0.22),
    rgb(0.62, 0.03, 0.12),
    rgb(0.98, 0.3, 0.38),
  ];
  stage.back(
    makeParticle({
      kind: 'glow',
      color: rgb(1, 0.4, 0.5),
      origin: { x: width / 2, y: height * 0.35 },
      velocity: ZERO,
      delay: 0,
      life: 3.8,
      size: 260 * scale,
    }),
  );
  const drift = stage.range(-30, 30) * scale;
  for (let i = 0; i < stage.count(60); i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(petals),
        origin: { x: width * stage.range(-0.05, 1.05), y: height * stage.range(-0.12, 0.4) },
        velocity: { dx: drift + stage.range(-15, 15) * scale, dy: height * stage.range(0.14, 0.22) },
        delay: stage.range(0, 1.4),
        life: stage.range(3.0, 3.6),
        size: stage.range(10, 15) * scale,
        trail: 3,
        spin: stage.range(-1.6, 1.6),
        flip: stage.range(0.4, 1),
        sway: stage.range(16, 36) * scale,
        swayRate: stage.range(0.9, 1.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(5); i++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: RED,
        origin: { x: width * stage.range(0.1, 0.9), y: -40 * scale },
        velocity: { dx: drift, dy: height * stage.range(0.18, 0.24) },
        delay: stage.range(0.2, 1.2),
        life: stage.range(3.0, 3.4),
        size: stage.range(30, 42) * scale,
        trail: 0,
        spin: stage.range(-0.5, 0.5),
        sway: stage.range(10, 22) * scale,
        swayRate: stage.range(0.8, 1.4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0, 0.5, width / 2);
  stage.cue('chime', 0.6, 0.4, width * stage.range(0.3, 0.7));
  stage.cue('lullaby', 1.4, 0.35, width / 2);
}

function loveBubbles(stage: EffectStage): void {
  const { width, height, scale } = stage;
  const tints: readonly RGBA[] = [
    rgb(1, 0.55, 0.75),
    rgb(0.8, 0.6, 1),
    rgb(0.55, 0.8, 1),
  ];
  const bubbles = stage.count(22);
  for (let index = 0; index < bubbles; index++) {
    const size = stage.range(16, 34) * scale;
    const x = width * stage.range(0.08, 0.92);
    const delay = (index / Math.max(bubbles, 1)) * 2.0 + stage.range(0, 0.2);
    const life = stage.range(1.6, 2.2);
    const rise = -height * stage.range(0.3, 0.42);
    const sway = stage.range(8, 18) * scale;
    const rate = stage.range(1.5, 3);
    const phase = stage.range(0, 6.28);
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(tints),
        origin: { x, y: height + size },
        velocity: { dx: 0, dy: rise },
        delay,
        life,
        size,
        sway,
        swayRate: rate,
        phase,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(LOVE_REDS),
        origin: { x, y: height + size },
        velocity: { dx: 0, dy: rise },
        delay,
        life: life * 0.9,
        size: size * 0.9,
        spin: 0.2,
        sway,
        swayRate: rate,
        phase,
      }),
    );
    if (index % 3 === 0) {
      stage.cue('pop', delay + life * 0.92, 0.4, x);
    }
  }
  for (let i = 0; i < stage.count(26); i++) {
    const size = stage.range(3, 7) * scale;
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(tints),
        origin: { x: width * stage.range(0, 1), y: height + size },
        velocity: { dx: 0, dy: -height * stage.range(0.3, 0.5) },
        delay: stage.range(0, 2.4),
        life: stage.range(1.2, 1.8),
        size,
        sway: stage.range(4, 10) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('shimmer', 0.1, 0.45, width / 2);
  stage.cue('fizz', 0.3, 0.4, width / 2);
}

// ============================================================================
// Fun (Fun.swift)
// ============================================================================

function lol(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['😂', '🤣', '😆', '😹'];
  const kinds = BigInt(stage.script.glyphs.length);
  const waves = 5;
  for (let wave = 0; wave < waves; wave++) {
    const time = 0.1 + wave * 0.48;
    const x = width * stage.range(0.2, 0.8);
    stage.cue('boing', time, stage.range(0.55, 0.8), x);
    for (let i = 0; i < stage.count(7); i++) {
      const angle = -Math.PI / 2 + stage.range(-0.45, 0.45);
      const speed = height * stage.range(0.95, 1.3);
      stage.front(
        makeParticle({
          kind: 'glyph',
          color: YELLOW,
          origin: { x: x + stage.range(-30, 30) * scale, y: height + 30 * scale },
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          gravity: height * 1.4,
          delay: time + stage.range(0, 0.12),
          life: stage.range(1.6, 1.9),
          size: stage.range(34, 58) * scale,
          trail: Number(stage.random.next() % kinds),
          spin: stage.range(-3, 3),
          phase: stage.range(-0.3, 0.3),
        }),
      );
    }
  }
  // Little bursts of glee.
  const gleeColors: readonly RGBA[] = [YELLOW, ORANGE, rgb(1, 0.85, 0.4)];
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(gleeColors),
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.15, 0.85) },
        velocity: ZERO,
        delay: stage.range(0.4, 2.6),
        life: stage.range(0.4, 0.7),
        size: stage.range(5, 10) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('pop', 1.2, 0.45, width * 0.3);
  stage.cue('pop', 1.9, 0.45, width * 0.7);
}

function boom(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💥'];
  const center: Point = { x: width / 2, y: height * 0.42 };
  const hit = 0.2;
  stage.cue('bang', hit, 1, center.x);
  stage.cue('boom', hit + 0.02, 0.7, center.x);
  stage.flash(hit, WHITE, 0.45, 0.25);
  const spin = stage.range(-0.15, 0.15);
  stage.front(
    makeParticle({
      kind: 'burst',
      color: rgb(0.95, 0.15, 0.1),
      origin: center,
      velocity: ZERO,
      delay: hit,
      life: 1.9,
      size: 175 * scale,
      spin,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'burst',
      color: rgb(1, 0.85, 0.1),
      origin: center,
      velocity: ZERO,
      delay: hit + 0.05,
      life: 1.85,
      size: 125 * scale,
      spin: -spin,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: center,
      velocity: ZERO,
      delay: hit + 0.1,
      life: 1.75,
      size: 110 * scale,
      trail: 0,
      beats: [0.25],
    }),
  );
  // Speed lines, then smoke, then a scatter of comic sparks.
  const speedLines = stage.count(22);
  for (let index = 0; index < speedLines; index++) {
    const angle = (index / Math.max(speedLines, 1)) * TWO_PI + stage.range(-0.08, 0.08);
    const speed = stage.range(900, 1300) * scale;
    const start: Point = {
      x: center.x + Math.cos(angle) * 120 * scale,
      y: center.y + Math.sin(angle) * 120 * scale,
    };
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withOpacity(white(0.12), 0.75),
        origin: start,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 3,
        delay: hit + 0.02,
        life: 0.45,
        size: stage.range(2, 4) * scale,
        trail: 0.06,
      }),
    );
  }
  for (let i = 0; i < stage.count(14); i++) {
    const angle = stage.range(0, TWO_PI);
    const speed = stage.range(60, 160) * scale;
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(0.55),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 30 * scale },
        drag: 1.4,
        delay: hit + stage.range(0.05, 0.3),
        life: stage.range(1.4, 2.0),
        size: stage.range(40, 70) * scale,
      }),
    );
  }
  const comicPalette: readonly RGBA[] = [YELLOW, RED, ORANGE, BLACK];
  for (let i = 0; i < stage.count(30); i++) {
    const angle = stage.range(0, TWO_PI);
    const speed = stage.range(250, 520) * scale;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(comicPalette),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 500 * scale,
        drag: 2.2,
        delay: hit,
        life: stage.range(1.2, 1.7),
        size: stage.range(5, 9) * scale,
        trail: 0,
        spin: stage.range(-8, 8),
        flip: stage.range(1, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
}

function slap(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🖐️', '💫'];
  const side = stage.chance(0.5) ? 1 : -1;
  const center: Point = { x: width / 2, y: height * 0.42 };
  const hit = 0.42;
  stage.cue('swoosh', 0.05, 0.8, center.x + side * width * 0.4);
  // The smack behind the hand: a burst and a ring.
  stage.front(
    makeParticle({
      kind: 'burst',
      color: rgb(1, 0.9, 0.2),
      origin: center,
      velocity: ZERO,
      delay: hit,
      life: 0.9,
      size: 150 * scale,
      spin: 0.2,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: ORANGE,
      origin: center,
      velocity: ZERO,
      delay: hit,
      life: 0.6,
      size: 190 * scale,
    }),
  );
  stage.shake(hit, 10, 0.32, 32);
  // Fast in (with drag it eases to a stop in the middle as it lands).
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: { x: center.x + side * width * 0.9, y: center.y - 30 * scale },
      velocity: { dx: -side * width * 0.9 * 7, dy: 30 * scale * 7 },
      drag: 7,
      delay: 0.0,
      life: 1.5,
      size: 120 * scale,
      trail: 0,
      spin: 0,
      phase: side * 0.3,
      beats: [hit],
    }),
  );
  stage.cue('clap', hit, 1, center.x);
  stage.flash(hit, WHITE, 0.3, 0.18);
  // Dizzy stars circle above the impact.
  for (let index = 0; index < 5; index++) {
    const angle = (index / 5) * TWO_PI;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: YELLOW,
        origin: { x: center.x, y: center.y - 110 * scale },
        velocity: ZERO,
        delay: hit + 0.25,
        life: 1.5,
        size: 30 * scale,
        trail: 1,
        sway: 70 * scale,
        swayRate: 5,
        phase: angle,
        bob: 22 * scale,
      }),
    );
  }
  const starPalette: readonly RGBA[] = [YELLOW, ORANGE, WHITE];
  for (let i = 0; i < stage.count(24); i++) {
    const angle = stage.range(0, TWO_PI);
    const speed = stage.range(180, 380) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(starPalette),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.5,
        delay: hit,
        life: stage.range(0.5, 0.8),
        size: stage.range(5, 10) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('boing', hit + 0.35, 0.5, center.x);
  stage.cue('shimmer', hit + 0.5, 0.35, center.x);
}

// ============================================================================
// Mood (Mood.swift)
// ============================================================================

function sunshine(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.16;
  stage.script.backdropColor = rgb(1, 0.78, 0.3);
  const left = stage.chance(0.3);
  const sun: Point = { x: left ? width * 0.12 : width * 0.88, y: height * 0.08 };
  const warm = rgb(1, 0.82, 0.35);
  stage.back(
    makeParticle({
      kind: 'ray',
      color: warm,
      origin: sun,
      velocity: ZERO,
      delay: 0,
      life: 3.8,
      size: Math.max(width, height) * 1.1,
      trail: 16,
      spin: left ? 0.06 : -0.06,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: rgb(1, 0.9, 0.55),
      origin: sun,
      velocity: ZERO,
      delay: 0,
      life: 3.8,
      size: 260 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: WHITE,
      origin: sun,
      velocity: ZERO,
      delay: 0.1,
      life: 3.6,
      size: 90 * scale,
    }),
  );
  const moteColors: readonly RGBA[] = [warm, WHITE, rgb(1, 0.95, 0.75)];
  for (let i = 0; i < stage.count(45); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(moteColors),
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.1, 0.85) },
        velocity: { dx: stage.range(-8, 8) * scale, dy: -stage.range(6, 20) * scale },
        delay: stage.range(0.2, 3.0),
        life: stage.range(0.8, 1.4),
        size: stage.range(3, 7) * scale,
        spin: stage.range(-1, 1),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('chime', 0.2, 0.55, sun.x);
  stage.cue('shimmer', 0.9, 0.45, width / 2);
  stage.cue('breeze', 0.4, 0.3, width / 2);
}

function rain(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.32;
  stage.script.backdropColor = rgb(0.12, 0.16, 0.24);
  const slant = stage.range(-0.2, 0.05);
  const blue = rgb(0.84, 0.9, 1);
  for (let i = 0; i < stage.count(120); i++) {
    const speed = height * stage.range(1.1, 1.5);
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withOpacity(blue, stage.range(0.55, 0.9)),
        origin: { x: width * stage.range(-0.1, 1.2), y: -height * stage.range(0.02, 0.2) },
        velocity: { dx: speed * slant, dy: speed },
        delay: stage.range(0, 3.0),
        life: stage.range(0.7, 1.0),
        size: stage.range(1.2, 2.2) * scale,
        trail: stage.range(0.05, 0.08),
      }),
    );
  }
  for (let i = 0; i < stage.count(34); i++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: blue,
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.8, 0.97) },
        velocity: ZERO,
        delay: stage.range(0.6, 3.4),
        life: stage.range(0.45, 0.65),
        size: stage.range(10, 20) * scale,
        flip: 0.3,
      }),
    );
  }
  stage.cue('rain', 0, 0.7, width / 2);
  stage.cue('lullaby', 1.0, 0.25, width / 2);
}

function goodNight(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌙', '💤'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.03, 0.04, 0.16);
  const moon: Point = { x: width * 0.72, y: height * 0.22 };
  stage.back(
    makeParticle({
      kind: 'glow',
      color: rgb(0.95, 0.9, 0.65),
      origin: moon,
      velocity: ZERO,
      delay: 0.3,
      life: 3.7,
      size: 150 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: YELLOW,
      origin: { x: moon.x, y: moon.y + 60 * scale },
      velocity: { dx: 0, dy: -60 * scale * 2 },
      drag: 2,
      delay: 0.2,
      life: 3.8,
      size: 96 * scale,
      trail: 0,
    }),
  );
  const nightStarColors: readonly RGBA[] = [WHITE, rgb(0.8, 0.85, 1)];
  for (let i = 0; i < stage.count(60); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(nightStarColors),
        origin: { x: width * stage.unit(), y: height * stage.range(0, 0.75) },
        velocity: ZERO,
        delay: stage.range(0.2, 2.2),
        life: stage.range(1.8, 2.6),
        size: stage.range(0.7, 1.7) * scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(12); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: rgb(1, 0.95, 0.75),
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.05, 0.6) },
        velocity: ZERO,
        delay: stage.range(0.5, 3.0),
        life: stage.range(0.8, 1.2),
        size: stage.range(4, 8) * scale,
        spin: stage.range(-1, 1),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < 3; index++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: width * 0.3 + index * 14 * scale, y: height * 0.55 },
        velocity: { dx: 18 * scale, dy: -60 * scale },
        delay: 1.0 + index * 0.55,
        life: 2.0,
        size: (26 + index * 8) * scale,
        trail: 1,
        sway: 10 * scale,
        swayRate: 2,
        phase: index,
      }),
    );
  }
  stage.cue('lullaby', 0.3, 0.6, width / 2);
  stage.cue('shimmer', 1.8, 0.3, moon.x);
}

function firedUp(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🔥'];
  const flames: readonly RGBA[] = [
    rgb(1, 0.45, 0.05),
    rgb(1, 0.25, 0.05),
    rgb(1, 0.7, 0.15),
  ];
  for (let i = 0; i < stage.count(40); i++) {
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(flames),
        origin: { x: width * stage.range(-0.05, 1.05), y: height * stage.range(0.92, 1.05) },
        velocity: { dx: stage.range(-15, 15) * scale, dy: -height * stage.range(0.12, 0.25) },
        delay: stage.range(0, 2.6),
        life: stage.range(0.9, 1.4),
        size: stage.range(60, 120) * scale,
      }),
    );
  }
  const emberColors: readonly RGBA[] = [...flames, rgb(1, 0.9, 0.5)];
  for (let i = 0; i < stage.count(70); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(emberColors),
        origin: { x: width * stage.range(0, 1), y: height * stage.range(0.85, 1.0) },
        velocity: { dx: stage.range(-20, 20) * scale, dy: -height * stage.range(0.3, 0.6) },
        drag: 0.4,
        delay: stage.range(0, 2.8),
        life: stage.range(0.9, 1.5),
        size: stage.range(1, 2.2) * scale,
        trail: 0.06,
        twinkle: true,
        sway: stage.range(8, 24) * scale,
        swayRate: stage.range(3, 6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const flameGlyphCount = stage.count(5);
  for (let index = 0; index < flameGlyphCount; index++) {
    const x = width * (0.15 + (0.7 * index) / Math.max(flameGlyphCount - 1, 1));
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: ORANGE,
        origin: { x, y: height + 40 * scale },
        velocity: { dx: 0, dy: -height * 0.45 },
        gravity: height * 0.12,
        delay: 0.3 + stage.range(0, 0.4),
        life: 2.2,
        size: stage.range(46, 70) * scale,
        trail: 0,
        sway: stage.range(6, 12) * scale,
        swayRate: 4,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('swoosh', 0.25, 0.9, width / 2);
  stage.cue('crackle', 0.4, 0.7, width * 0.3);
  stage.cue('crackle', 1.3, 0.6, width * 0.7);
  stage.cue('swoosh', 1.6, 0.6, width / 2);
}

function mindBlown(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🤯'];
  const center: Point = { x: width / 2, y: height * 0.4 };
  const blast = 0.85;
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 2.6,
      size: 110 * scale,
      trail: 0,
      beats: [0.35, 0.6, blast - 0.05],
    }),
  );
  stage.cue('whistle', 0.15, 0.5, center.x);
  stage.cue('bang', blast, 1, center.x);
  stage.flash(blast, rgb(1, 0.85, 0.6), 0.4, 0.3);
  const ringColors: readonly RGBA[] = [ORANGE, PURPLE, PINK, YELLOW];
  const ringSizes = [150.0, 240, 330];
  for (let index = 0; index < ringSizes.length; index++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: stage.pick(ringColors),
        origin: center,
        velocity: ZERO,
        delay: blast + index * 0.08,
        life: 0.9,
        size: ringSizes[index]! * scale,
      }),
    );
  }
  const palette: readonly RGBA[] = [ORANGE, YELLOW, PINK, PURPLE, rgb(0.3, 0.8, 1)];
  for (let i = 0; i < stage.count(70); i++) {
    const angle = stage.range(0, TWO_PI);
    const speed = stage.range(300, 700) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(palette),
        origin: { x: center.x, y: center.y - 30 * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 220 * scale,
        drag: 1.6,
        delay: blast,
        life: stage.range(0.9, 1.4),
        size: stage.range(1.4, 2.4) * scale,
        trail: 0.1,
        twinkle: stage.chance(0.4),
      }),
    );
  }
  for (let i = 0; i < stage.count(50); i++) {
    const angle = stage.range(0, TWO_PI);
    const speed = stage.range(250, 600) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 150 * scale },
      blast,
      palette,
      420 * scale,
      1.9,
    );
  }
  stage.cue('crackle', blast + 0.2, 0.55, center.x);
  stage.cue('shimmer', blast + 0.5, 0.4, center.x);
}

// ============================================================================
// Nature (Nature.swift)
// ============================================================================

function autumnLeaves(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🍁', '🍂'];
  const leaves: readonly RGBA[] = [
    rgb(0.9, 0.45, 0.1),
    rgb(0.78, 0.25, 0.08),
    rgb(0.95, 0.7, 0.2),
    rgb(0.6, 0.32, 0.12),
    rgb(0.85, 0.55, 0.15),
  ];
  const wind = stage.range(60, 120) * scale * (stage.chance(0.5) ? 1 : -1);
  // Two gusts: the leaves of each set off together.
  for (const gust of [0.0, 1.3]) {
    for (let i = 0; i < stage.count(30); i++) {
      stage.front(
        makeParticle({
          kind: 'confetti',
          color: stage.pick(leaves),
          origin: {
            x: width * stage.range(-0.2, 1.2) - wind,
            y: height * stage.range(-0.15, 0.35),
          },
          velocity: {
            dx: wind * stage.range(0.8, 1.4),
            dy: height * stage.range(0.16, 0.26),
          },
          delay: gust + stage.range(0, 0.9),
          life: stage.range(2.8, 3.4),
          size: stage.range(9, 15) * scale,
          trail: 4,
          spin: stage.range(-3, 3),
          flip: stage.range(0.5, 1.2),
          sway: stage.range(14, 30) * scale,
          swayRate: stage.range(1.2, 2.4),
          phase: stage.range(0, 6.28),
        }),
      );
    }
    stage.cue('breeze', gust, gust === 0 ? 0.65 : 0.5, wind > 0 ? width * 0.2 : width * 0.8);
  }
  for (let i = 0; i < stage.count(6); i++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: ORANGE,
        origin: { x: width * stage.range(0, 1) - wind, y: -40 * scale },
        velocity: { dx: wind, dy: height * stage.range(0.2, 0.26) },
        delay: stage.range(0.2, 1.6),
        life: stage.range(2.9, 3.3),
        size: stage.range(26, 40) * scale,
        trail: Number(stage.random.next() % 2n),
        spin: stage.range(-1.5, 1.5),
        sway: stage.range(10, 22) * scale,
        swayRate: stage.range(1, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('chime', 0.8, 0.3, width * stage.range(0.3, 0.7));
}

function butterflies(stage: EffectStage): void {
  const { width, height, scale } = stage;
  const wings: readonly RGBA[] = [
    rgb(0.55, 0.75, 1),
    rgb(1, 0.7, 0.3),
    rgb(1, 0.55, 0.75),
    rgb(0.7, 0.55, 1),
    rgb(1, 0.88, 0.4),
  ];
  for (let i = 0; i < stage.count(14); i++) {
    const size = stage.range(14, 24) * scale;
    const drift = stage.range(-40, 40) * scale;
    stage.front(
      makeParticle({
        kind: 'butterfly',
        color: stage.pick(wings),
        origin: { x: width * stage.range(0.1, 0.9), y: height + size * 2 },
        velocity: { dx: drift, dy: -height * stage.range(0.24, 0.34) },
        delay: stage.range(0, 1.4),
        life: stage.range(3.0, 3.5),
        size,
        spin: drift > 0 ? 0.35 : -0.35,
        flip: stage.range(5, 8),
        sway: stage.range(20, 45) * scale,
        swayRate: stage.range(1.2, 2.2),
        phase: stage.range(0, 6.28),
        bob: stage.range(10, 24) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(30); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(wings),
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.2, 0.9) },
        velocity: ZERO,
        delay: stage.range(0.3, 3.0),
        life: stage.range(0.5, 0.8),
        size: stage.range(3, 6) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('shimmer', 0.2, 0.45, width / 2);
  stage.cue('breeze', 0.3, 0.3, width / 2);
  stage.cue('chime', 1.6, 0.4, width * stage.range(0.3, 0.7));
}

function fireflies(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.55;
  stage.script.backdropColor = rgb(0.02, 0.07, 0.08);
  const glows: readonly RGBA[] = [
    rgb(0.85, 1, 0.4),
    rgb(1, 0.95, 0.5),
    rgb(0.7, 1, 0.55),
  ];
  for (let i = 0; i < stage.count(40); i++) {
    const color = stage.pick(glows);
    const origin: Point = { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.2, 0.95) };
    const velocity: Vector = { dx: stage.range(-18, 18) * scale, dy: -stage.range(5, 25) * scale };
    const delay = stage.range(0, 2.4);
    const life = stage.range(1.2, 2.0);
    const sway = stage.range(10, 30) * scale;
    const rate = stage.range(0.8, 1.8);
    const phase = stage.range(0, 6.28);
    const bob = stage.range(8, 20) * scale;
    stage.back(
      makeParticle({
        kind: 'glow',
        color,
        origin,
        velocity,
        delay,
        life,
        size: stage.range(14, 24) * scale,
        sway,
        swayRate: rate,
        phase,
        bob,
      }),
    );
    stage.light(
      makeParticle({
        kind: 'spark',
        color,
        origin,
        velocity,
        delay,
        life,
        size: stage.range(1.4, 2.4) * scale,
        sway,
        swayRate: rate,
        phase,
        bob,
      }),
    );
  }
  stage.cue('lullaby', 0.2, 0.45, width / 2);
  stage.cue('shimmer', 1.5, 0.35, width * stage.range(0.3, 0.7));
  stage.cue('breeze', 0.1, 0.25, width / 2);
}

// ============================================================================
// Magic (Magic.swift)
// ============================================================================

function boltPath(
  stage: EffectStage,
  start: Point,
  end: Point,
  kinks: number,
  jitter: number,
): Point[] {
  const points: Point[] = [start];
  for (let step = 1; step < kinks; step++) {
    const along = step / kinks;
    points.push({
      x: start.x + (end.x - start.x) * along + stage.range(-jitter, jitter),
      y: start.y + (end.y - start.y) * along + stage.range(-jitter, jitter) * 0.3,
    });
  }
  points.push(end);
  return points;
}

function lightning(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.05, 0.05, 0.14);
  const electric = rgb(0.65, 0.75, 1);
  // Storm clouds rolling along the top.
  for (let i = 0; i < stage.count(16); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(0.2, 0.22, 0.3),
        origin: { x: width * stage.range(-0.1, 1.1), y: height * stage.range(-0.04, 0.1) },
        velocity: { dx: stage.range(-12, 12) * scale, dy: 0 },
        delay: stage.range(0, 0.6),
        life: stage.range(3.0, 3.6),
        size: stage.range(70, 120) * scale,
      }),
    );
  }
  const strikes = [0.35, 1.55];
  if (stage.intensity === 'epic' || stage.chance(0.5)) {
    strikes.push(2.45);
  }
  for (let index = 0; index < strikes.length; index++) {
    const time = strikes[index]!;
    const start: Point = { x: width * stage.range(0.2, 0.8), y: -10 * scale };
    const end: Point = {
      x: start.x + width * stage.range(-0.25, 0.25),
      y: height * stage.range(0.55, 0.85),
    };
    const path = boltPath(stage, start, end, 9, 38 * scale);
    stage.light(
      makeParticle({
        kind: 'bolt',
        color: electric,
        origin: start,
        velocity: ZERO,
        delay: time,
        life: 0.5,
        size: 2.2 * scale,
        phase: stage.range(0, 6.28),
        points: path,
      }),
    );
    // A fork or two off the main bolt.
    const forkCount = index === 0 ? 2 : 1;
    for (let f = 0; f < forkCount; f++) {
      const from = path[Number(stage.random.next() % BigInt(path.length - 3)) + 1]!;
      const to: Point = {
        x: from.x + stage.range(-120, 120) * scale,
        y: from.y + stage.range(80, 200) * scale,
      };
      stage.light(
        makeParticle({
          kind: 'bolt',
          color: electric,
          origin: from,
          velocity: ZERO,
          delay: time + 0.03,
          life: 0.35,
          size: 1.3 * scale,
          phase: stage.range(0, 6.28),
          points: boltPath(stage, from, to, 5, 22 * scale),
        }),
      );
    }
    stage.flash(time, rgb(0.85, 0.9, 1), 0.55, 0.22);
    stage.flash(time + 0.12, rgb(0.85, 0.9, 1), 0.3, 0.15);
    stage.cue('zap', time, 0.9, start.x);
    stage.cue('thunder', time + 0.15, index === 0 ? 0.95 : 0.8, end.x);
    for (let i = 0; i < stage.count(18); i++) {
      const angle = stage.range(-Math.PI, 0);
      const speed = stage.range(80, 220) * scale;
      stage.light(
        makeParticle({
          kind: 'spark',
          color: electric,
          origin: end,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          gravity: 300 * scale,
          drag: 2,
          delay: time + 0.02,
          life: stage.range(0.3, 0.6),
          size: stage.range(1, 1.8) * scale,
          twinkle: true,
        }),
      );
    }
  }
  // A light rain through the storm.
  for (let i = 0; i < stage.count(45); i++) {
    const speed = height * stage.range(1.2, 1.5);
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withOpacity(electric, 0.45),
        origin: { x: width * stage.range(-0.1, 1.1), y: -height * stage.range(0.02, 0.2) },
        velocity: { dx: -speed * 0.1, dy: speed },
        delay: stage.range(0.3, 3.2),
        life: stage.range(0.6, 0.9),
        size: stage.range(0.8, 1.3) * scale,
        trail: 0.04,
      }),
    );
  }
}

function aurora(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.backdrop = 0.72;
  stage.script.backdropColor = rgb(0.01, 0.03, 0.1);
  const curtains: readonly RGBA[] = [
    rgb(0.25, 1, 0.6),
    rgb(0.2, 0.85, 0.9),
    rgb(0.65, 0.4, 1),
    rgb(0.4, 1, 0.75),
  ];
  for (let index = 0; index < 4; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: curtains[index]!,
        origin: { x: 0, y: height * (0.1 + 0.08 * index) + stage.range(-20, 20) * scale },
        velocity: { dx: 0, dy: stage.range(-6, 6) * scale },
        delay: 0.1 + index * 0.35,
        life: stage.range(3.0, 3.6),
        size: height * stage.range(0.22, 0.32),
        sway: stage.range(18, 34) * scale,
        swayRate: stage.range(0.5, 1.1),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(70); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: WHITE,
        origin: { x: width * stage.unit(), y: height * stage.range(0, 0.8) },
        velocity: ZERO,
        delay: stage.range(0, 0.8),
        life: stage.range(3.2, 3.9),
        size: stage.range(0.6, 1.5) * scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(10); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(curtains),
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.1, 0.6) },
        velocity: ZERO,
        delay: stage.range(0.6, 3.0),
        life: stage.range(0.7, 1.1),
        size: stage.range(4, 7) * scale,
        spin: stage.range(-1, 1),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0, 0.45, width / 2);
  stage.cue('shimmer', 0.6, 0.45, width * 0.3);
  stage.cue('shimmer', 1.9, 0.4, width * 0.7);
  stage.cue('chime', 1.2, 0.35, width / 2);
}

// ============================================================================
// Support (Support.swift)
// ============================================================================

function highFive(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🫸', '🫷', '🙌'];
  const center: Point = { x: width / 2, y: height * 0.42 };
  const meet = 0.5;
  const sides = [-1.0, 1.0] as const;
  for (let index = 0; index < sides.length; index++) {
    const side = sides[index]!;
    const reach = width * 0.6;
    // Rushes in, eased (drag), stopping 34 points short of the middle, then fades.
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: ORANGE,
        origin: { x: center.x + side * (reach + 34 * scale), y: center.y },
        velocity: { dx: -side * reach * 7, dy: 0 },
        drag: 7,
        delay: 0,
        life: 0.85,
        size: 96 * scale,
        trail: index,
        beats: [meet],
      }),
    );
  }
  stage.cue('swoosh', 0.05, 0.5, width / 2);
  stage.cue('clap', meet, 1, center.x);
  stage.flash(meet, rgb(1, 0.95, 0.8), 0.3, 0.2);
  stage.front(
    makeParticle({
      kind: 'ring',
      color: rgb(1, 0.75, 0.2),
      origin: center,
      velocity: ZERO,
      delay: meet,
      life: 0.7,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: rgb(1, 0.5, 0.4),
      origin: center,
      velocity: ZERO,
      delay: meet + 0.1,
      life: 0.8,
      size: 250 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: YELLOW,
      origin: center,
      velocity: { dx: 0, dy: -60 * scale },
      drag: 1.5,
      delay: meet + 0.35,
      life: 1.9,
      size: 110 * scale,
      trail: 2,
      beats: [0.5],
    }),
  );
  const palette: readonly RGBA[] = [YELLOW, ORANGE, rgb(1, 0.5, 0.4), WHITE];
  for (let i = 0; i < stage.count(36); i++) {
    const angle = stage.range(0, TWO_PI);
    const speed = stage.range(200, 460) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(palette),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.2,
        delay: meet,
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 10) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(30); i++) {
    const angle = stage.range(-Math.PI, 0);
    const speed = stage.range(250, 520) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
      meet + 0.35,
      palette,
      450 * scale,
      2,
    );
  }
  stage.cue('pop', meet + 0.38, 0.6, center.x);
  stage.cue('chime', meet + 0.5, 0.45, center.x);
}

function thankYou(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🙏'];
  const center: Point = { x: width / 2, y: height * 0.42 };
  const bows = [0.7, 1.6];
  stage.back(
    makeParticle({
      kind: 'glow',
      color: rgb(1, 0.75, 0.4),
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: 3.4,
      size: 230 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: { x: center.x, y: center.y + 30 * scale },
      velocity: { dx: 0, dy: -30 * scale * 2 },
      drag: 2,
      delay: 0.1,
      life: 3.1,
      size: 120 * scale,
      trail: 0,
      beats: bows.map((t) => t - 0.1),
    }),
  );
  for (const time of bows) {
    stage.cue('squeeze', time, 0.6, center.x);
  }
  const starPalette: readonly RGBA[] = [...GOLD_PALETTE, WHITE];
  for (let i = 0; i < stage.count(36); i++) {
    const angle = stage.range(0, TWO_PI);
    const reach = stage.range(60, 170) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(starPalette),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: { dx: 0, dy: -stage.range(20, 50) * scale },
        delay: stage.range(0.3, 2.6),
        life: stage.range(0.7, 1.2),
        size: stage.range(4, 8) * scale,
        spin: stage.range(-1.5, 1.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const petalPalette: readonly RGBA[] = [
    rgb(1, 0.8, 0.6),
    rgb(1, 0.7, 0.75),
    rgb(1, 0.88, 0.6),
  ];
  for (let i = 0; i < stage.count(24); i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(petalPalette),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.75, 1.0) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -height * stage.range(0.12, 0.2) },
        delay: stage.range(0.2, 2.0),
        life: stage.range(2.0, 2.6),
        size: stage.range(7, 10) * scale,
        trail: 3,
        spin: stage.range(-1.5, 1.5),
        flip: stage.range(0.5, 1),
        sway: stage.range(10, 20) * scale,
        swayRate: stage.range(1, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('chime', 0.3, 0.55, center.x);
  stage.cue('shimmer', 1.9, 0.4, center.x);
}

function youGotThis(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💪', '⭐️'];
  const center: Point = { x: width / 2, y: height * 0.45 };
  const flexes = [0.45, 0.95];
  stage.cue('fanfare', 0.1, 0.7, center.x);
  stage.back(
    makeParticle({
      kind: 'ray',
      color: rgb(1, 0.7, 0.3),
      origin: center,
      velocity: ZERO,
      delay: 0.2,
      life: 2.6,
      size: 300 * scale,
      trail: 12,
      spin: -0.3,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 2.6,
      size: 120 * scale,
      trail: 0,
      beats: flexes.map((t) => t - 0.05),
    }),
  );
  for (const time of flexes) {
    stage.cue('pop', time, 0.6, center.x);
  }
  const cheer = 0.95;
  const cheerPalette: readonly RGBA[] = [...GOLD_PALETTE, rgb(1, 0.5, 0.3)];
  for (let i = 0; i < stage.count(40); i++) {
    const angle = -Math.PI / 2 + stage.range(-0.35, 0.35);
    const speed = height * stage.range(0.7, 1.05);
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(cheerPalette),
        origin: { x: center.x, y: height * 0.95 },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.5,
        drag: 1.2,
        delay: cheer + stage.range(0, 0.4),
        life: stage.range(1.0, 1.5),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(6); i++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: YELLOW,
        origin: { x: center.x + stage.range(-80, 80) * scale, y: height * 0.95 },
        velocity: { dx: stage.range(-60, 60) * scale, dy: -height * stage.range(0.8, 1.0) },
        gravity: height * 0.55,
        drag: 1,
        delay: cheer + stage.range(0, 0.3),
        life: 1.6,
        size: stage.range(24, 36) * scale,
        trail: 1,
        spin: stage.range(-2, 2),
      }),
    );
  }
  stage.cue('cannon', cheer, 0.7, center.x);
  stage.cue('shimmer', cheer + 0.3, 0.45, center.x);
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
