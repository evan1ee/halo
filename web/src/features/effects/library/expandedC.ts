import {
  type EffectStage,
  type Point,
  type RGBA,
  type Vector,
  makeParticle,
  rgb,
  white,
} from '../effectScript';
import type { EffectChoreography } from './registry';

const ZERO: Vector = { dx: 0, dy: 0 };
const WHITE = white(1);

// MARK: - Celebrate (4)

function cheers(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🍻', '🍺'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const clink = 0.44;
  const gold = [rgb(1, 0.84, 0.28), rgb(1, 0.94, 0.68), WHITE] as const;
  stage.vignette(clink - 0.06, gold[0], 0.22, 2.5);

  stage.cue('swoosh', 0.04, 0.58, width * 0.25, 1.05);
  stage.cue('swoosh', 0.08, 0.58, width * 0.75, 1.15);
  for (const side of [-1.0, 1.0]) {
    const startX = center.x + side * width * 0.56;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: startX, y: center.y + 38 * scale },
        velocity: ZERO,
        delay: 0,
        life: clink + 0.08,
        size: 84 * scale,
        trail: 1,
        spin: -side * 0.55,
        phase: side * 0.3,
        motion: {
          kind: 'spring',
          target: { x: center.x + side * 22 * scale, y: center.y },
          stiffness: 7.5,
          damping: 3.8,
        },
      }),
    );
  }
  stage.back(
    makeParticle({
      kind: 'glow',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: clink - 0.04,
      life: 2.3,
      size: 175 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: clink,
      life: 2.25,
      size: 114 * scale,
      trail: 0,
      beats: [0.02, 0.32],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: clink,
      life: 0.32,
      size: 165 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: clink,
      life: 0.68,
      size: 195 * scale,
    }),
  );
  stage.shake(clink, 5.5, 0.2, 28);

  const bokehCount = stage.count(10);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(gold),
        origin: { x: width * stage.range(0.15, 0.85), y: height * stage.range(0.2, 0.78) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(12, 26) * scale },
        delay: clink + stage.range(0, 0.5),
        life: stage.range(1.6, 2.3),
        size: stage.range(14, 26) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(44);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(95, 325) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(gold),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 40 * scale },
        gravity: 220 * scale,
        drag: 1.8,
        delay: clink + stage.range(0, 0.1),
        life: stage.range(0.7, 1.3),
        size: stage.range(2, 4) * scale,
        trail: 0.05,
        twinkle: true,
      }),
    );
  }
  const bubbleCount = stage.count(36);
  for (let i = 0; i < bubbleCount; i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(gold),
        origin: {
          x: center.x + stage.range(-95, 95) * scale,
          y: center.y + stage.range(0, 85) * scale,
        },
        velocity: { dx: stage.range(-20, 20) * scale, dy: -stage.range(95, 220) * scale },
        drag: 0.6,
        delay: clink + stage.range(0.05, 0.9),
        life: stage.range(1.1, 1.9),
        size: stage.range(8, 18) * scale,
        sway: stage.range(6, 16) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('clink', clink, 0.96, center.x, 1.0);
  stage.cue('clink', clink + 0.09, 0.68, center.x, 1.18);
  stage.cue('fizz', clink + 0.12, 0.62, center.x, 1.05);
  stage.cue('laughChime', clink + 0.42, 0.46, width * 0.55, 1.15);
  stage.haptic('tap', clink, 0.82, 0.92, 0.04);
  stage.haptic('tap', clink + 0.1, 0.52, 0.96, 0.03);
  stage.haptic('flutter', clink + 0.24, 0.22, 0.78, 0.34);
}

function pinata(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🪅', '🍬', '🍭'];
  const center: Point = { x: width / 2, y: height * 0.38 };
  const smash = 0.62;
  const fiesta = [
    rgb(1, 0.25, 0.55),
    rgb(1, 0.78, 0.12),
    rgb(0.16, 0.84, 0.72),
    rgb(0.58, 0.36, 1),
  ] as const;

  stage.stroke(
    [
      { x: center.x, y: -10 * scale },
      { x: center.x, y: center.y - 34 * scale },
    ],
    rgb(0.92, 0.84, 0.66),
    0,
    smash + 0.08,
    2.2 * scale,
    0,
    false,
    false,
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 26 * scale },
      velocity: ZERO,
      delay: 0,
      life: smash + 0.08,
      size: 108 * scale,
      trail: 0,
      sway: 26 * scale,
      swayRate: 6.8,
      phase: 0.4,
      beats: [0.34],
    }),
  );
  stage.front(
    makeParticle({
      kind: 'burst',
      color: fiesta[1],
      origin: center,
      velocity: ZERO,
      delay: smash,
      life: 0.72,
      size: 185 * scale,
      spin: 0.45,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: fiesta[0],
      origin: center,
      velocity: ZERO,
      delay: smash,
      life: 0.65,
      size: 225 * scale,
    }),
  );
  stage.flash(smash, WHITE, 0.3, 0.22);
  stage.shake(smash, 12, 0.38, 30);

  const treatCount = Math.max(8, stage.count(18));
  for (let i = 0; i < treatCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(120, 330) * scale;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 120 * scale },
        gravity: height * 0.85,
        delay: smash + stage.range(0, 0.12),
        life: stage.range(1.6, 2.3),
        size: stage.range(26, 40) * scale,
        trail: stage.chance(0.5) ? 1 : 2,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
        motion: { kind: 'bounce', floorY: height * 0.88, restitution: 0.54 },
      }),
    );
  }
  const confettiCount = stage.count(86);
  for (let idx = 0; idx < confettiCount; idx++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(140, 420) * scale;
    if (idx % 3 === 0) {
      stage.front(
        makeParticle({
          kind: 'confetti',
          color: stage.pick(fiesta),
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 110 * scale },
          gravity: height * 0.52,
          drag: 1.5,
          delay: smash + stage.range(0, 0.14),
          life: stage.range(2.0, 2.7),
          size: stage.range(6.5, 10) * scale,
          trail: 8,
          spin: stage.range(-6, 6),
          flip: stage.range(1.2, 2.8),
          sway: stage.range(6, 14) * scale,
          swayRate: stage.range(2, 4),
          phase: stage.range(0, 6.28),
        }),
      );
    } else {
      stage.confetti(
        center,
        { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 110 * scale },
        smash + stage.range(0, 0.14),
        fiesta,
        height * 0.48,
        1.8,
      );
    }
  }
  stage.cue('swoosh', smash - 0.18, 0.72, width * 0.32, 1.1);
  stage.cue('bang', smash, 0.95, center.x, 1.05);
  stage.cue('cannon', smash + 0.08, 0.82, center.x, 1.08);
  stage.cue('laughChime', smash + 0.24, 0.62, center.x, 1.08);
  stage.cue('pop', smash + 0.44, 0.58, width * 0.65, 1.3);
  stage.haptic('swell', smash - 0.18, 0.35, 0.5, 0.18);
  stage.haptic('thud', smash, 0.94, 0.72, 0.16);
  stage.haptic('flutter', smash + 0.26, 0.38, 0.82, 0.45);
}

function diwaliLamps(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🪔'];
  stage.script.backdrop = 0.6;
  stage.script.backdropColor = rgb(0.09, 0.03, 0.12);
  const warm = [rgb(1, 0.82, 0.25), rgb(1, 0.52, 0.16), rgb(1, 0.94, 0.62)] as const;
  stage.vignette(0.1, warm[1], 0.28, 3.4);

  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.18, 0.86) },
        velocity: { dx: stage.range(-4, 4) * scale, dy: -stage.range(8, 18) * scale },
        delay: stage.range(0.15, 1.0),
        life: stage.range(2.2, 3.0),
        size: stage.range(15, 30) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const lampCount = Math.max(8, stage.count(15));
  for (let index = 0; index < lampCount; index++) {
    const row = Math.floor(index / 5);
    const col = index % 5;
    const x = width * (0.12 + 0.76 * (col / 4)) + stage.range(-14, 14) * scale;
    const y = height * (0.28 + 0.46 * (row / 2.2)) + stage.range(-10, 10) * scale;
    const delay = row * 0.26 + col * 0.08;
    const life = stage.range(2.4, 3.1);
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(warm),
        origin: { x, y: y - 14 * scale },
        velocity: ZERO,
        delay,
        life,
        size: stage.range(68, 112) * scale,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x, y: y + 18 * scale },
        velocity: { dx: 0, dy: -45 * scale },
        drag: 2.5,
        delay,
        life,
        size: stage.range(42, 58) * scale,
        trail: 0,
        sway: stage.range(2, 6) * scale,
        swayRate: stage.range(1.4, 2.0),
        phase: stage.range(0, 6.28),
      }),
    );
    stage.light(
      makeParticle({
        kind: 'flame',
        color: warm[1],
        origin: { x, y: y - 19 * scale },
        velocity: ZERO,
        delay: delay + 0.08,
        life: life - 0.1,
        size: stage.range(12, 17) * scale,
        sway: 2.0 * scale,
        swayRate: 5.5,
        phase: stage.range(0, 6.28),
      }),
    );
    stage.light(
      makeParticle({
        kind: 'ring',
        color: warm[0],
        origin: { x, y: y - 12 * scale },
        velocity: ZERO,
        delay: delay + 0.16,
        life: 1.0,
        size: stage.range(45, 72) * scale,
      }),
    );
  }
  const sparkCount = stage.count(60);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.2, 0.85) },
        velocity: { dx: stage.range(-16, 16) * scale, dy: -stage.range(35, 95) * scale },
        drag: 1.1,
        delay: stage.range(0.1, 2.0),
        life: stage.range(0.8, 1.5),
        size: stage.range(1.6, 3.2) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('padSwell', 0.1, 0.42, width / 2, 0.78);
  stage.motif([
    [0.16, 1.189, 0.46],
    [0.44, 1.335, 0.48],
    [0.72, 1.498, 0.52],
    [1.02, 1.782, 0.54],
    [1.34, 2.0, 0.56],
    [1.72, 2.378, 0.6],
  ]);
  stage.cue('windChime', 1.5, 0.48, width / 2, 1.08);
  stage.haptic('tap', 0.16, 0.24, 0.72, 0.03);
  stage.haptic('tap', 0.44, 0.26, 0.72, 0.03);
  stage.haptic('tap', 0.72, 0.28, 0.72, 0.03);
  stage.haptic('pulse', 1.34, 0.24, 0.18, 0.45);
}

function fullMoon(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.68;
  stage.script.backdropColor = rgb(0.03, 0.05, 0.14);
  const center: Point = { x: width / 2, y: height * 0.34 };
  const lunar = [rgb(1, 0.93, 0.68), rgb(0.85, 0.9, 1), WHITE] as const;
  stage.vignette(0.1, lunar[1], 0.2, 3.5);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: lunar[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.5,
      size: 215 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'arc',
      color: lunar[0],
      origin: { x: center.x, y: center.y + 8 * scale },
      velocity: ZERO,
      delay: 0.25,
      life: 3.2,
      size: 175 * scale,
      trail: 0.14,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: lunar[0],
      origin: center,
      velocity: ZERO,
      delay: 0.2,
      life: 3.3,
      size: 255 * scale,
      trail: 10,
      spin: 0.08,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'orb',
      color: lunar[0],
      origin: { x: center.x, y: center.y + 86 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.55,
      size: 56 * scale,
      trail: 0,
      motion: { kind: 'spring', target: center, stiffness: 3.8, damping: 2.9 },
    }),
  );
  const cloudCount = stage.count(16);
  for (let i = 0; i < cloudCount; i++) {
    const y = center.y + stage.range(-40, 120) * scale;
    stage.front(
      makeParticle({
        kind: 'smoke',
        color: rgb(0.76, 0.82, 0.96, 0.68),
        origin: { x: -60 * scale, y },
        velocity: { dx: stage.range(65, 130) * scale, dy: stage.range(-5, 5) * scale },
        delay: stage.range(0, 1.2),
        life: stage.range(2.4, 3.2),
        size: stage.range(65, 110) * scale,
      }),
    );
  }
  const starCount = stage.count(52);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(lunar),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.08, 0.82) },
        velocity: ZERO,
        delay: stage.range(0.15, 2.2),
        life: stage.range(0.8, 1.5),
        size: stage.range(3.5, 8.5) * scale,
        spin: stage.range(-1.8, 1.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0.05, 0.36, width / 2, 0.84);
  stage.cue('padSwell', 0.18, 0.44, center.x, 0.749);
  stage.motif([
    [0.34, 1.335, 0.44],
    [0.76, 1.682, 0.46],
    [1.2, 2.0, 0.48],
    [1.66, 2.52, 0.5],
    [2.14, 2.0, 0.44],
    [2.6, 1.682, 0.4],
  ]);
  stage.haptic('pulse', 0.45, 0.2, 0.1, 0.55);
  stage.haptic('pulse', 1.7, 0.18, 0.1, 0.58);
}

// MARK: - Love & Romance (4)

function cupidArrow(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['💘'];
  const center: Point = { x: width / 2, y: height * 0.44 };
  const strike = 0.54;
  const rose = [rgb(1, 0.22, 0.46), rgb(1, 0.48, 0.66), rgb(1, 0.84, 0.36), WHITE] as const;
  stage.vignette(strike - 0.06, rose[0], 0.24, 2.5);

  stage.front(
    makeParticle({
      kind: 'heart',
      color: rose[0],
      origin: center,
      velocity: ZERO,
      delay: 0.02,
      life: strike + 0.04,
      size: 72 * scale,
      beats: [0.16],
    }),
  );

  const start: Point = { x: -40 * scale, y: height * 0.74 };
  const c1: Point = { x: width * 0.18, y: height * 0.26 };
  const c2: Point = { x: width * 0.38, y: height * 0.32 };
  const arrowPts: Point[] = [];
  for (let step = 0; step <= 16; step++) {
    const t = step / 16;
    const mt = 1 - t;
    arrowPts.push({
      x: mt * mt * mt * start.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * center.x,
      y: mt * mt * mt * start.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * center.y,
    });
  }
  stage.stroke(arrowPts, rose[2], 0, strike + 0.28, 4.2 * scale, 0.38, true, true);
  stage.light(
    makeParticle({
      kind: 'comet',
      color: rose[2],
      origin: start,
      velocity: ZERO,
      delay: 0,
      life: strike + 0.04,
      size: 5.5 * scale,
      trail: 0.16,
      motion: { kind: 'bezier', control1: c1, control2: c2, target: center },
    }),
  );

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: strike - 0.02,
      life: 2.35,
      size: 114 * scale,
      trail: 0,
      beats: [0.05, 0.44, 0.84],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: rose[0],
      origin: center,
      velocity: ZERO,
      delay: strike,
      life: 0.36,
      size: 165 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: rose[0],
      origin: center,
      velocity: ZERO,
      delay: strike,
      life: 0.78,
      size: 220 * scale,
    }),
  );
  const heartCount = stage.count(38);
  for (let i = 0; i < heartCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 315) * scale;
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(rose),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 60 * scale },
        gravity: 160 * scale,
        drag: 1.5,
        delay: strike + stage.range(0, 0.16),
        life: stage.range(1.3, 2.1),
        size: stage.range(14, 28) * scale,
        twinkle: true,
        sway: stage.range(6, 14) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(40);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(rose),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.0,
        delay: strike + stage.range(0, 0.1),
        life: stage.range(0.6, 1.1),
        size: stage.range(2, 3.8) * scale,
        trail: 0.05,
        twinkle: true,
      }),
    );
  }
  stage.cue('swoosh', 0.04, 0.82, width * 0.2, 1.32);
  stage.cue('kissPop', strike, 0.85, center.x, 1.12);
  stage.cue('sparklePing', strike + 0.06, 0.72, center.x, 1.3);
  stage.cue('heartbeat', strike + 0.38, 0.74, center.x, 0.96);
  stage.haptic('thud', strike, 0.82, 0.82, 0.12);
  stage.haptic('pulse', strike + 0.38, 0.44, 0.22, 0.16);
  stage.haptic('pulse', strike + 0.56, 0.32, 0.18, 0.14);
}

function blush(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['😊'];
  const center: Point = { x: width / 2, y: height * 0.45 };
  const pink = [rgb(1, 0.44, 0.62), rgb(1, 0.62, 0.76), rgb(1, 0.8, 0.86)] as const;
  stage.vignette(0.1, pink[0], 0.28, 3.1);

  for (const side of [-1.0, 1.0]) {
    stage.back(
      makeParticle({
        kind: 'glow',
        color: pink[0],
        origin: { x: center.x + side * width * 0.28, y: center.y + 28 * scale },
        velocity: ZERO,
        delay: 0.1,
        life: 3.1,
        size: 170 * scale,
      }),
    );
  }
  const bokehCount = stage.count(10);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(pink),
        origin: { x: width * stage.range(0.12, 0.88), y: height * stage.range(0.22, 0.8) },
        velocity: { dx: stage.range(-5, 5) * scale, dy: -stage.range(8, 18) * scale },
        delay: stage.range(0.15, 1.0),
        life: stage.range(2.0, 2.8),
        size: stage.range(15, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 2.9,
      size: 108 * scale,
      trail: 0,
      sway: 6 * scale,
      swayRate: 2.2,
      phase: 0,
      beats: [0.42, 1.25],
    }),
  );
  const heartCount = stage.count(30);
  for (let i = 0; i < heartCount; i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(pink),
        origin: { x: width * stage.range(0.15, 0.85), y: height * stage.range(0.35, 0.78) },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -stage.range(45, 110) * scale },
        drag: 0.7,
        delay: stage.range(0.1, 1.5),
        life: stage.range(1.4, 2.2),
        size: stage.range(12, 24) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(10, 22) * scale,
          frequency: stage.range(2.2, 3.8),
        },
      }),
    );
  }
  const pinkWhite: readonly RGBA[] = [...pink, WHITE];
  const starCount = stage.count(36);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(pinkWhite),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.18, 0.75) },
        velocity: ZERO,
        delay: stage.range(0.15, 2.0),
        life: stage.range(0.7, 1.2),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.motif([
    [0.18, 1.498, 0.44],
    [0.48, 1.888, 0.48],
    [0.82, 2.245, 0.5],
    [1.22, 2.0, 0.46],
  ]);
  stage.cue('shimmer', 0.65, 0.44, width * 0.4, 1.18);
  stage.haptic('pulse', 0.42, 0.24, 0.2, 0.22);
  stage.haptic('pulse', 1.25, 0.22, 0.2, 0.24);
}

function redThread(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.42;
  stage.script.backdropColor = rgb(0.1, 0.02, 0.05);
  const center: Point = { x: width / 2, y: height * 0.48 };
  const crimson = [rgb(0.96, 0.16, 0.28), rgb(1, 0.42, 0.52), rgb(1, 0.84, 0.46)] as const;
  const meet = 0.82;
  stage.vignette(0.12, crimson[0], 0.26, 3.1);

  for (const side of [-1.0, 1.0]) {
    const pts: Point[] = [];
    const edgeX = side < 0 ? -20 * scale : width + 20 * scale;
    for (let step = 0; step <= 18; step++) {
      const u = step / 18;
      pts.push({
        x: edgeX + (center.x - edgeX) * u,
        y: center.y + Math.sin(u * Math.PI * 2.5) * 44 * scale * side * (1 - u * 0.55),
      });
    }
    for (let loop = 1; loop <= 10; loop++) {
      const a = (loop / 10) * 2 * Math.PI;
      pts.push({
        x: center.x + Math.sin(a) * 26 * scale * side,
        y: center.y + Math.sin(2 * a) * 14 * scale,
      });
    }
    stage.stroke(pts, crimson[side < 0 ? 0 : 1], 0.04, 3.1, 4.0 * scale, 0, true, true);
  }
  stage.back(
    makeParticle({
      kind: 'glow',
      color: crimson[0],
      origin: center,
      velocity: ZERO,
      delay: meet - 0.12,
      life: 2.4,
      size: 195 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'heart',
      color: crimson[0],
      origin: center,
      velocity: ZERO,
      delay: meet,
      life: 2.2,
      size: 56 * scale,
      beats: [0.05, 0.55],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: crimson[2],
      origin: center,
      velocity: ZERO,
      delay: meet,
      life: 0.42,
      size: 165 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: crimson[0],
      origin: center,
      velocity: ZERO,
      delay: meet,
      life: 0.95,
      size: 225 * scale,
    }),
  );
  const sparkCount = stage.count(48);
  for (let i = 0; i < sparkCount; i++) {
    const fromLeft = stage.chance(0.5);
    const start: Point = {
      x: fromLeft ? -stage.range(10, 45) * scale : width + stage.range(10, 45) * scale,
      y: center.y + stage.range(-95, 95) * scale,
    };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(crimson),
        origin: start,
        velocity: ZERO,
        delay: stage.range(0.05, meet - 0.12),
        life: stage.range(0.75, 1.25),
        size: stage.range(2, 3.6) * scale,
        trail: 0.08,
        twinkle: true,
        motion: { kind: 'homing', target: center, arcHeight: stage.range(-55, 55) * scale },
      }),
    );
  }
  stage.cue('swoosh', 0.06, 0.56, width * 0.2, 0.92);
  stage.cue('swoosh', 0.1, 0.56, width * 0.8, 1.06);
  stage.cue('squeeze', meet, 0.8, center.x, 0.96);
  stage.motif(
    [
      [meet + 0.06, 1.335, 0.48],
      [meet + 0.3, 1.498, 0.52],
      [meet + 0.56, 1.782, 0.56],
      [meet + 0.88, 2.0, 0.52],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('swell', 0.1, 0.34, 0.22, 0.68);
  stage.haptic('pulse', meet, 0.56, 0.35, 0.38);
}

function slowDance(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['💃', '🕺'];
  stage.script.backdrop = 0.64;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.12);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const warm = [rgb(1, 0.78, 0.42), rgb(1, 0.52, 0.72), rgb(0.74, 0.66, 1)] as const;

  stage.back(
    makeParticle({
      kind: 'beam',
      color: warm[0],
      origin: { x: width * 0.24, y: -10 * scale },
      velocity: ZERO,
      delay: 0.05,
      life: 3.5,
      size: height * 0.88,
      trail: 0.24,
      spin: 0.12,
      phase: 1.38,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: warm[1],
      origin: { x: width * 0.76, y: -10 * scale },
      velocity: ZERO,
      delay: 0.15,
      life: 3.4,
      size: height * 0.88,
      trail: 0.24,
      spin: -0.12,
      phase: 1.76,
    }),
  );
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.15, 0.85) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(6, 16) * scale },
        delay: stage.range(0.1, 1.0),
        life: stage.range(2.3, 3.2),
        size: stage.range(16, 32) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < 2; index++) {
    const phase = index * Math.PI;
    const waltz = {
      kind: 'figureEight' as const,
      center,
      radiusX: 64 * scale,
      radiusY: 28 * scale,
      rate: 1.85,
    };
    stage.back(
      makeParticle({
        kind: 'glow',
        color: warm[index]!,
        origin: center,
        velocity: ZERO,
        delay: 0.1,
        life: 3.3,
        size: 92 * scale,
        phase,
        motion: waltz,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: center,
        velocity: ZERO,
        delay: 0.1,
        life: 3.3,
        size: 76 * scale,
        trail: index,
        phase,
        motion: waltz,
      }),
    );
  }
  const noteCount = stage.count(16);
  for (let i = 0; i < noteCount; i++) {
    stage.light(
      makeParticle({
        kind: 'note',
        color: stage.pick(warm),
        origin: {
          x: center.x + stage.range(-110, 110) * scale,
          y: center.y + stage.range(-40, 80) * scale,
        },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(38, 80) * scale },
        drag: 0.5,
        delay: stage.range(0.2, 2.0),
        life: stage.range(1.3, 2.0),
        size: stage.range(12, 19) * scale,
        sway: stage.range(8, 16) * scale,
        swayRate: stage.range(1.8, 2.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const warmWhite: readonly RGBA[] = [...warm, WHITE];
  const starCount = stage.count(42);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(warmWhite),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.1, 0.85) },
        velocity: { dx: 0, dy: -stage.range(10, 28) * scale },
        delay: stage.range(0.1, 2.2),
        life: stage.range(0.9, 1.5),
        size: stage.range(4, 8.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('padSwell', 0.1, 0.42, center.x, 0.794);
  stage.motif(
    [
      [0.16, 0.794, 0.52],
      [0.5, 1.189, 0.36],
      [0.84, 1.498, 0.36],
      [1.18, 0.891, 0.52],
      [1.52, 1.335, 0.38],
      [1.86, 1.782, 0.38],
      [2.2, 1.0, 0.5],
      [2.54, 1.498, 0.36],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('pulse', 0.16, 0.32, 0.16, 0.24);
  stage.haptic('pulse', 1.18, 0.32, 0.16, 0.24);
  stage.haptic('pulse', 2.2, 0.28, 0.16, 0.24);
}

// MARK: - Fun (4)

function micDrop(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🎤'];
  stage.script.backdrop = 0.5;
  stage.script.backdropColor = rgb(0.04, 0.04, 0.09);
  const center: Point = { x: width / 2, y: height * 0.45 };
  const floorY = height * 0.72;
  const impact = 0.5;
  const stageColors = [rgb(0.36, 0.84, 1), rgb(0.82, 0.44, 1), WHITE] as const;

  stage.back(
    makeParticle({
      kind: 'beam',
      color: stageColors[0],
      origin: { x: center.x, y: -12 * scale },
      velocity: ZERO,
      delay: 0,
      life: 2.8,
      size: height * 0.92,
      trail: 0.28,
      spin: 0.03,
      phase: Math.PI / 2,
    }),
  );
  const dropDist = floorY - height * 0.2;
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: height * 0.2 },
      velocity: { dx: 16 * scale, dy: 0 },
      gravity: (2 * dropDist) / (impact * impact),
      delay: 0,
      life: 2.4,
      size: 96 * scale,
      trail: 0,
      spin: 3.6,
      motion: { kind: 'bounce', floorY, restitution: 0.42 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: stageColors[0],
      origin: { x: center.x, y: floorY },
      velocity: ZERO,
      delay: impact,
      life: 0.72,
      size: 235 * scale,
      flip: 0.35,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: stageColors[1],
      origin: { x: center.x, y: floorY },
      velocity: ZERO,
      delay: impact + 0.12,
      life: 0.72,
      size: 295 * scale,
      flip: 0.35,
    }),
  );
  stage.flash(impact, stageColors[0], 0.3, 0.22);
  stage.shake(impact, 15, 0.44, 32);
  const sparkCount = stage.count(58);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(-Math.PI, 0);
    const speed = stage.range(120, 390) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(stageColors),
        origin: { x: center.x, y: floorY },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 340 * scale,
        drag: 1.5,
        delay: impact + stage.range(0, 0.08),
        life: stage.range(0.7, 1.3),
        size: stage.range(2, 4) * scale,
        trail: 0.05,
        twinkle: true,
      }),
    );
  }
  stage.cue('swoosh', 0.08, 0.56, center.x, 0.85);
  stage.cue('bassDrop', impact, 1.0, center.x, 0.82);
  stage.cue('clink', impact + 0.42, 0.55, center.x, 0.72);
  stage.cue('applause', impact + 0.56, 0.84, center.x, 1.02);
  stage.haptic('thud', impact, 1.0, 0.45, 0.22);
  stage.haptic('tap', impact + 0.42, 0.48, 0.72, 0.05);
}

function chefsKiss(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🤌'];
  const center: Point = { x: width / 2, y: height * 0.5 };
  const kiss = 0.45;
  const gold = [rgb(1, 0.86, 0.32), rgb(1, 0.46, 0.66), WHITE] as const;
  stage.vignette(kiss - 0.05, gold[0], 0.2, 2.3);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 2.4,
      size: 150 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: 2.5,
      size: 110 * scale,
      trail: 0,
      beats: [kiss, kiss + 0.4],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: kiss,
      life: 0.68,
      size: 190 * scale,
    }),
  );
  const starCount = stage.count(30);
  for (let i = 0; i < starCount; i++) {
    const angle = stage.range(-2.6, -0.5);
    const speed = stage.range(140, 360) * scale;
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(gold),
        origin: { x: center.x, y: center.y - 20 * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 160 * scale,
        drag: 1.6,
        delay: kiss + stage.range(0, 0.25),
        life: stage.range(0.9, 1.5),
        size: stage.range(5, 11) * scale,
        spin: stage.range(-4, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const shardCount = stage.count(16);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(-2.5, -0.6);
    const speed = stage.range(150, 320) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(gold),
        origin: { x: center.x, y: center.y - 20 * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 120 * scale,
        drag: 1.8,
        delay: kiss + stage.range(0.02, 0.2),
        life: stage.range(0.8, 1.3),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const heartCount = stage.count(18);
  for (let i = 0; i < heartCount; i++) {
    const angle = stage.range(-2.4, -0.7);
    const speed = stage.range(110, 260) * scale;
    stage.front(
      makeParticle({
        kind: 'heart',
        color: gold[1],
        origin: { x: center.x, y: center.y - 20 * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 90 * scale,
        drag: 1.5,
        delay: kiss + stage.range(0.05, 0.35),
        life: stage.range(1.1, 1.7),
        size: stage.range(14, 24) * scale,
        sway: stage.range(5, 12) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('kissPop', kiss, 0.92, center.x, 1.08);
  stage.cue('sparklePing', kiss + 0.1, 0.72, center.x, 1.45);
  stage.motif(
    [
      [kiss + 0.16, 1.498, 0.44],
      [kiss + 0.28, 1.782, 0.48],
      [kiss + 0.42, 2.245, 0.52],
      [kiss + 0.58, 2.378, 0.56],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('tap', kiss, 0.62, 0.88, 0.04);
  stage.haptic('tap', kiss + 0.42, 0.32, 0.92, 0.03);
}

function ninjaVanish(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🥷'];
  stage.script.backdrop = 0.42;
  stage.script.backdropColor = rgb(0.05, 0.06, 0.1);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const poof = 0.42;
  const silver = [rgb(0.88, 0.88, 0.88), rgb(0.65, 0.78, 0.96), WHITE] as const;

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: poof + 0.03,
      size: 108 * scale,
      trail: 0,
    }),
  );
  stage.flash(poof, WHITE, 0.4, 0.16);
  stage.shake(poof, 9, 0.28, 36);
  stage.stroke(
    [
      { x: center.x - 135 * scale, y: center.y + 75 * scale },
      { x: center.x + 135 * scale, y: center.y - 75 * scale },
    ],
    WHITE,
    poof,
    0.42,
    4.0 * scale,
    0.38,
    false,
    true,
  );
  stage.stroke(
    [
      { x: center.x + 125 * scale, y: center.y + 70 * scale },
      { x: center.x - 125 * scale, y: center.y - 70 * scale },
    ],
    silver[1],
    poof + 0.05,
    0.42,
    3.4 * scale,
    0.38,
    false,
    true,
  );

  const smokeCount = stage.count(34);
  for (let i = 0; i < smokeCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(70, 260) * scale;
    const gray = stage.range(0.55, 0.85);
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(gray, gray, gray),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 35 * scale },
        drag: 1.3,
        delay: poof + stage.range(0, 0.14),
        life: stage.range(1.4, 2.2),
        size: stage.range(52, 96) * scale,
      }),
    );
  }
  const shardCount = stage.count(18);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(260, 560) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(silver),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.0,
        delay: poof + stage.range(0, 0.06),
        life: stage.range(0.45, 0.8),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-14, 14),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(30);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(220, 520) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(silver),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.2,
        delay: poof + stage.range(0, 0.1),
        life: stage.range(0.45, 0.85),
        size: stage.range(2, 3.6) * scale,
        trail: 0.07,
        twinkle: true,
      }),
    );
  }
  stage.cue('bang', poof, 0.92, center.x, 1.18);
  stage.cue('swoosh', poof + 0.08, 0.85, width * 0.65, 1.55);
  stage.cue('breeze', poof + 0.3, 0.45, center.x, 1.12);
  stage.haptic('thud', poof, 0.9, 0.88, 0.12);
  stage.haptic('flutter', poof + 0.12, 0.4, 0.95, 0.28);
}

function redAlert(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🚨'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.14, 0.02, 0.03);
  const center: Point = { x: width / 2, y: height * 0.44 };
  const crimson = rgb(1, 0.14, 0.2);
  const amber = rgb(1, 0.62, 0.12);

  stage.back(
    makeParticle({
      kind: 'beam',
      color: crimson,
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: 2.8,
      size: height * 0.78,
      trail: 0.34,
      spin: 3.2,
      phase: 0,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: crimson,
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: 2.8,
      size: height * 0.78,
      trail: 0.34,
      spin: 3.2,
      phase: Math.PI,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: amber,
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 2.7,
      size: height * 0.66,
      trail: 0.26,
      spin: -2.4,
      phase: Math.PI / 2,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: 2.75,
      size: 112 * scale,
      trail: 0,
      beats: [0.2, 0.85, 1.5, 2.15],
    }),
  );
  for (const beat of [0.15, 0.85, 1.55]) {
    stage.flash(beat, crimson, 0.32, 0.28);
    stage.vignette(beat, crimson, 0.45, 0.55);
    stage.light(
      makeParticle({
        kind: 'ring',
        color: crimson,
        origin: center,
        velocity: ZERO,
        delay: beat,
        life: 0.65,
        size: 245 * scale,
      }),
    );
    stage.haptic('thud', beat, 0.84, 0.72, 0.18);
  }
  stage.shake(0.15, 8, 0.32, 30);
  stage.shake(0.85, 7, 0.28, 30);
  const sparkCount = stage.count(44);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(120, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick([crimson, amber, WHITE]),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: stage.range(0.15, 2.0),
        life: stage.range(0.5, 0.9),
        size: stage.range(2, 3.8) * scale,
        trail: 0.05,
        twinkle: true,
      }),
    );
  }
  stage.cue('siren', 0.05, 0.86, center.x, 1.0);
  stage.cue('zap', 0.15, 0.7, center.x, 1.15);
  stage.cue('bang', 0.85, 0.66, center.x, 0.95);
  stage.cue('siren', 1.3, 0.78, center.x, 1.22);
}

// MARK: - Mood (4)

function musicVibe(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🎵', '🎶'];
  stage.script.backdrop = 0.5;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.14);
  const center: Point = { x: width / 2, y: height * 0.5 };
  const neon = [
    rgb(0.22, 0.86, 1),
    rgb(0.98, 0.34, 0.78),
    rgb(0.64, 0.42, 1),
    rgb(0.32, 0.96, 0.68),
  ] as const;
  stage.vignette(0.12, neon[1], 0.24, 3.0);

  const beatDur = 60.0 / 122.0;
  for (let step = 0; step < 5; step++) {
    const beat = 0.16 + step * beatDur;
    stage.light(
      makeParticle({
        kind: 'ring',
        color: neon[step % neon.length]!,
        origin: center,
        velocity: ZERO,
        delay: beat,
        life: 0.72,
        size: 235 * scale,
      }),
    );
    stage.haptic('tap', beat, step % 2 === 0 ? 0.62 : 0.44, 0.55, 0.05);
  }
  const bokehCount = stage.count(10);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(neon),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.15, 0.85) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(12, 24) * scale },
        delay: stage.range(0.1, 1.0),
        life: stage.range(2.0, 2.9),
        size: stage.range(15, 30) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const glyphCount = Math.max(8, stage.count(14));
  for (let i = 0; i < glyphCount; i++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: width * stage.range(0.1, 0.9), y: height + stage.range(10, 75) * scale },
        velocity: { dx: stage.range(-16, 16) * scale, dy: -height * stage.range(0.28, 0.42) },
        delay: stage.range(0, 1.3),
        life: stage.range(2.0, 2.9),
        size: stage.range(34, 54) * scale,
        trail: stage.chance(0.5) ? 0 : 1,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(18, 34) * scale,
          frequency: stage.range(2.6, 4.4),
        },
      }),
    );
  }
  const noteCount = stage.count(26);
  for (let i = 0; i < noteCount; i++) {
    stage.light(
      makeParticle({
        kind: 'note',
        color: stage.pick(neon),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.55, 0.98) },
        velocity: { dx: stage.range(-18, 18) * scale, dy: -stage.range(95, 190) * scale },
        drag: 0.5,
        delay: stage.range(0.05, 1.6),
        life: stage.range(1.3, 2.2),
        size: stage.range(13, 20) * scale,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(14, 28) * scale,
          frequency: stage.range(2.4, 4.0),
        },
      }),
    );
  }
  const sparkCount = stage.count(42);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(neon),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.2, 0.9) },
        velocity: { dx: stage.range(-24, 24) * scale, dy: -stage.range(45, 120) * scale },
        drag: 1.0,
        delay: stage.range(0.1, 2.0),
        life: stage.range(0.7, 1.3),
        size: stage.range(2, 3.8) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('discoBeat', 0.16, 0.82, center.x, 1.0);
  stage.motif(
    [
      [0.4, 1.189, 0.48],
      [0.65, 1.414, 0.52],
      [1.02, 1.587, 0.54],
      [1.38, 1.782, 0.56],
      [1.76, 2.119, 0.58],
    ],
    'notePluck',
    center.x,
  );
  stage.cue('sparklePing', 1.95, 0.5, center.x, 1.32);
}

function zenLotus(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🪷'];
  stage.script.backdrop = 0.48;
  stage.script.backdropColor = rgb(0.03, 0.1, 0.12);
  const center: Point = { x: width / 2, y: height * 0.48 };
  const zen = [rgb(0.42, 0.88, 0.84), rgb(1, 0.66, 0.82), rgb(0.78, 0.74, 1)] as const;
  stage.vignette(0.1, zen[0], 0.24, 3.5);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: zen[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.4,
      size: 195 * scale,
    }),
  );
  const bokehCount = stage.count(10);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(zen),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.18, 0.84) },
        velocity: { dx: stage.range(-4, 4) * scale, dy: -stage.range(6, 14) * scale },
        delay: stage.range(0.15, 1.0),
        life: stage.range(2.3, 3.1),
        size: stage.range(15, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.3,
      size: 108 * scale,
      trail: 0,
      swayRate: 1.4,
      bob: 9 * scale,
    }),
  );
  for (let index = 0; index < 5; index++) {
    stage.light(
      makeParticle({
        kind: 'ring',
        color: zen[index % zen.length]!,
        origin: { x: center.x, y: center.y + 30 * scale },
        velocity: ZERO,
        delay: 0.2 + index * 0.48,
        life: 1.55,
        size: 265 * scale,
        flip: 0.36,
      }),
    );
  }
  const zenWhite: readonly RGBA[] = [...zen, WHITE];
  const sparkCount = stage.count(40);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(zenWhite),
        origin: { x: width * stage.range(0.12, 0.88), y: height * stage.range(0.22, 0.8) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(16, 48) * scale },
        drag: 0.6,
        delay: stage.range(0.15, 2.2),
        life: stage.range(1.0, 1.7),
        size: stage.range(1.6, 3.0) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('gong', 0.12, 0.52, center.x, 0.82);
  stage.cue('padSwell', 0.24, 0.42, center.x, 0.75);
  stage.cue('windChime', 0.95, 0.46, center.x, 0.95);
  stage.cue('crystalChoir', 1.55, 0.36, center.x, 1.0);
  stage.haptic('pulse', 0.2, 0.22, 0.08, 0.65);
  stage.haptic('pulse', 1.55, 0.2, 0.08, 0.65);
}

function recharge(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🔋'];
  stage.script.backdrop = 0.46;
  stage.script.backdropColor = rgb(0.02, 0.09, 0.06);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const full = 1.45;
  const volt = [rgb(0.18, 0.94, 0.48), rgb(0.48, 1, 0.72), WHITE] as const;
  stage.vignette(0.1, volt[0], 0.24, 2.8);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: volt[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 2.8,
      size: 175 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 2.85,
      size: 110 * scale,
      trail: 0,
      beats: [0.45, 0.95, full],
    }),
  );
  for (let bar = 0; bar < 5; bar++) {
    const t = 0.18 + bar * 0.24;
    const y = center.y + 44 * scale - bar * 22 * scale;
    for (const side of [-1.0, 1.0]) {
      stage.light(
        makeParticle({
          kind: 'pixel',
          color: bar === 4 ? WHITE : volt[0],
          origin: { x: center.x + side * 66 * scale, y },
          velocity: ZERO,
          delay: t,
          life: 2.2 - t * 0.5,
          size: 12 * scale,
          trail: 0,
        }),
      );
    }
    stage.haptic('tap', t, 0.26 + bar * 0.08, 0.85, 0.03);
  }
  const sparkCount = stage.count(58);
  for (let i = 0; i < sparkCount; i++) {
    const x = center.x + stage.range(-105, 105) * scale;
    const startY = height * stage.range(0.68, 0.98);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(volt),
        origin: { x, y: startY },
        velocity: ZERO,
        delay: stage.range(0, full - 0.18),
        life: stage.range(0.55, 0.88),
        size: stage.range(2, 3.8) * scale,
        trail: 0.08,
        twinkle: true,
        motion: { kind: 'homing', target: center, arcHeight: stage.range(-45, 45) * scale },
      }),
    );
  }
  stage.flash(full, volt[0], 0.34, 0.26);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: volt[0],
      origin: center,
      velocity: ZERO,
      delay: full,
      life: 0.38,
      size: 185 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: volt[0],
      origin: center,
      velocity: ZERO,
      delay: full,
      life: 0.78,
      size: 240 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: volt[1],
      origin: center,
      velocity: ZERO,
      delay: full + 0.14,
      life: 0.78,
      size: 295 * scale,
    }),
  );

  stage.cue('zap', 0.22, 0.52, center.x, 0.9);
  stage.cue('zap', 0.72, 0.6, center.x, 1.18);
  stage.cue('arcade', 1.15, 0.62, center.x, 1.24);
  stage.cue('lockClick', full, 0.86, center.x, 1.2);
  stage.cue('sparklePing', full + 0.06, 0.82, center.x, 1.42);
  stage.haptic('swell', 0.9, 0.48, 0.55, 0.52);
  stage.haptic('thud', full, 0.88, 0.85, 0.14);
}

function sunsetGlow(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.18, 0.05, 0.14);
  const horizon: Point = { x: width / 2, y: height * 0.56 };
  const dusk = [
    rgb(1, 0.48, 0.24),
    rgb(1, 0.32, 0.52),
    rgb(1, 0.8, 0.34),
    rgb(0.62, 0.36, 0.88),
  ] as const;
  stage.vignette(0.1, dusk[1], 0.28, 3.5);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: dusk[0],
      origin: horizon,
      velocity: ZERO,
      delay: 0.05,
      life: 3.5,
      size: 265 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'arc',
      color: dusk[2],
      origin: { x: horizon.x, y: horizon.y + 18 * scale },
      velocity: ZERO,
      delay: 0.12,
      life: 3.3,
      size: 215 * scale,
      trail: 0.18,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: dusk[2],
      origin: horizon,
      velocity: ZERO,
      delay: 0.1,
      life: 3.4,
      size: height * 0.82,
      trail: 12,
      spin: 0.06,
      phase: stage.range(0, 6.28),
    }),
  );
  for (let index = 0; index < 3; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: dusk[index]!,
        origin: { x: width / 2, y: height * (0.26 + index * 0.14) },
        velocity: ZERO,
        delay: index * 0.15,
        life: 3.2,
        size: 78 * scale,
        sway: 20 * scale,
        swayRate: 1.3,
        phase: index * 1.6,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'orb',
      color: dusk[2],
      origin: { x: horizon.x, y: height * 0.44 },
      velocity: { dx: 0, dy: 26 * scale },
      delay: 0.05,
      life: 3.45,
      size: 54 * scale,
      trail: 6,
    }),
  );
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(dusk),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.18, 0.82) },
        velocity: { dx: stage.range(6, 18) * scale, dy: -stage.range(6, 16) * scale },
        delay: stage.range(0.15, 1.1),
        life: stage.range(2.2, 3.0),
        size: stage.range(16, 32) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(48);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(dusk),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.22, 0.85) },
        velocity: { dx: stage.range(15, 45) * scale, dy: -stage.range(15, 48) * scale },
        drag: 0.6,
        delay: stage.range(0.1, 2.2),
        life: stage.range(1.0, 1.8),
        size: stage.range(1.8, 3.4) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('breeze', 0.08, 0.36, width / 2, 0.84);
  stage.cue('padSwell', 0.16, 0.48, width / 2, 0.841);
  stage.motif([
    [0.42, 1.0, 0.44],
    [0.82, 1.26, 0.46],
    [1.24, 1.498, 0.5],
    [1.68, 1.682, 0.48],
    [2.14, 1.498, 0.44],
    [2.6, 1.26, 0.38],
  ]);
  stage.haptic('pulse', 0.5, 0.22, 0.12, 0.52);
  stage.haptic('pulse', 1.7, 0.18, 0.1, 0.58);
}

export const EXPANDED_C_CHOREOGRAPHIES: Record<string, EffectChoreography> = {
  cheers,
  pinata,
  diwali_lamps: diwaliLamps,
  full_moon: fullMoon,
  cupid_arrow: cupidArrow,
  blush,
  red_thread: redThread,
  slow_dance: slowDance,
  mic_drop: micDrop,
  chefs_kiss: chefsKiss,
  ninja_vanish: ninjaVanish,
  red_alert: redAlert,
  music_vibe: musicVibe,
  zen_lotus: zenLotus,
  recharge,
  sunset_glow: sunsetGlow,
};
