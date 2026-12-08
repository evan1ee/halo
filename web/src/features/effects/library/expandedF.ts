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

// MARK: - Nature & Seasons (4)

function solarEclipse(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.8;
  stage.script.backdropColor = rgb(0.02, 0.02, 0.08);
  stage.script.backdropDelay = 0.22;
  stage.script.backdropFadeIn = 0.56;
  const center: Point = { x: width / 2, y: height * 0.42 };
  const corona = [rgb(1, 0.84, 0.34), rgb(1, 0.56, 0.18), WHITE] as const;
  const totality = 0.78;
  stage.vignette(totality - 0.18, corona[1], 0.28, 2.8);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: corona[1],
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.4,
      size: 210 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'arc',
      color: corona[0],
      origin: { x: center.x, y: center.y + 8 * scale },
      velocity: ZERO,
      delay: totality - 0.06,
      life: 2.7,
      size: 165 * scale,
      trail: 0.16,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: corona[0],
      origin: center,
      velocity: ZERO,
      delay: totality,
      life: 2.7,
      size: 295 * scale,
      trail: 14,
      spin: 0.12,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'orb',
      color: corona[0],
      origin: center,
      velocity: ZERO,
      delay: 0.04,
      life: 3.35,
      size: 52 * scale,
      trail: 6,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'orb',
      color: corona[0],
      origin: { x: center.x - 108 * scale, y: center.y - 34 * scale },
      velocity: ZERO,
      delay: 0.04,
      life: 3.35,
      size: 51 * scale,
      trail: 3,
      beats: [totality],
      motion: { kind: 'spring', target: center, stiffness: 4.0, damping: 3.2 },
    }),
  );
  stage.flash(totality, corona[0], 0.36, 0.28);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: WHITE,
      origin: { x: center.x + 42 * scale, y: center.y - 32 * scale },
      velocity: ZERO,
      delay: totality,
      life: 0.52,
      size: 165 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'star',
      color: WHITE,
      origin: { x: center.x + 42 * scale, y: center.y - 32 * scale },
      velocity: ZERO,
      delay: totality,
      life: 0.9,
      size: 38 * scale,
      spin: 0.5,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: corona[0],
      origin: center,
      velocity: ZERO,
      delay: totality,
      life: 1.25,
      size: 245 * scale,
    }),
  );
  const starCount = stage.count(52);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(corona),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.08, 0.85) },
        velocity: ZERO,
        delay: totality - 0.15 + stage.range(0, 1.9),
        life: stage.range(0.9, 1.5),
        size: stage.range(4, 8.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('vortex', 0.08, 0.65, center.x, 0.7);
  stage.cue('gong', totality, 0.9, center.x, 0.82);
  stage.cue('crystalChoir', totality + 0.25, 0.56, center.x, 1.05);
  stage.haptic('swell', 0.12, 0.56, 0.2, totality - 0.14);
  stage.haptic('thud', totality, 0.86, 0.45, 0.28);
}

function sakuraNight(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.66;
  stage.script.backdropColor = rgb(0.03, 0.04, 0.14);
  const night = [rgb(1, 0.68, 0.84), rgb(1, 0.86, 0.6), rgb(1, 0.88, 0.94), WHITE] as const;
  stage.vignette(0.1, night[0], 0.22, 3.5);

  stage.back(
    makeParticle({
      kind: 'orb',
      color: night[1],
      origin: { x: width * 0.78, y: height * 0.2 },
      velocity: ZERO,
      delay: 0.05,
      life: 3.5,
      size: 36 * scale,
      trail: 0,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: night[0],
      origin: { x: width * 0.78, y: height * 0.2 },
      velocity: ZERO,
      delay: 0.1,
      life: 3.5,
      size: 190 * scale,
    }),
  );
  const bokehCount = stage.count(14);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick([night[0], night[1], night[2]]),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.16, 0.88) },
        velocity: { dx: stage.range(6, 18) * scale, dy: -stage.range(6, 16) * scale },
        delay: stage.range(0.05, 1.1),
        life: stage.range(2.3, 3.2),
        size: stage.range(15, 30) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const petalCount = stage.count(78);
  for (let i = 0; i < petalCount; i++) {
    stage.petal(
      { x: -20 * scale, y: height * stage.range(0.06, 0.82) },
      { dx: width * stage.range(0.28, 0.48), dy: stage.range(15, 65) * scale },
      stage.range(0, 1.65),
      [night[0], night[2], WHITE],
      42 * scale,
      0.65,
    );
  }
  const sparkCount = stage.count(28);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(night),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.1, 0.85) },
        velocity: { dx: stage.range(12, 32) * scale, dy: -stage.range(8, 22) * scale },
        delay: stage.range(0.1, 2.2),
        life: stage.range(1.0, 1.8),
        size: stage.range(1.4, 2.6) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('breeze', 0.06, 0.42, width * 0.4, 0.88);
  stage.cue('padSwell', 0.18, 0.38, width / 2, 0.749);
  stage.motif([
    [0.28, 1.335, 0.42],
    [0.64, 1.414, 0.44],
    [1.02, 1.782, 0.48],
    [1.42, 2.0, 0.5],
    [1.84, 2.119, 0.48],
    [2.28, 2.67, 0.46],
  ]);
  stage.haptic('flutter', 0.22, 0.18, 0.55, 0.4);
  stage.haptic('pulse', 1.42, 0.18, 0.16, 0.48);
}

function coralReef(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🐠', '🐟'];
  stage.script.backdrop = 0.52;
  stage.script.backdropColor = rgb(0.02, 0.12, 0.22);
  const reef = [rgb(0.16, 0.88, 0.92), rgb(0.44, 0.96, 0.88), rgb(1, 0.6, 0.32), WHITE] as const;
  stage.vignette(0.1, reef[0], 0.24, 3.3);

  stage.back(
    makeParticle({
      kind: 'beam',
      color: reef[0],
      origin: { x: width * 0.35, y: -15 * scale },
      velocity: ZERO,
      delay: 0.05,
      life: 3.3,
      size: height * 0.94,
      trail: 0.32,
      spin: 0.04,
      phase: 1.48,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: reef[1],
      origin: { x: width * 0.68, y: -15 * scale },
      velocity: ZERO,
      delay: 0.12,
      life: 3.2,
      size: height * 0.94,
      trail: 0.28,
      spin: -0.04,
      phase: 1.66,
    }),
  );
  const bokehCount = stage.count(10);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(reef),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.18, 0.85) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(8, 18) * scale },
        delay: stage.range(0.1, 1.0),
        life: stage.range(2.2, 3.0),
        size: stage.range(15, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const fishCount = Math.max(8, stage.count(14));
  for (let index = 0; index < fishCount; index++) {
    const fromLeft = index % 2 === 0;
    const startX = fromLeft ? -40 * scale : width + 40 * scale;
    const vx = (fromLeft ? 1 : -1) * width * stage.range(0.36, 0.56);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: startX, y: height * stage.range(0.18, 0.8) },
        velocity: { dx: vx, dy: stage.range(-16, 16) * scale },
        delay: stage.range(0, 1.3),
        life: stage.range(2.0, 2.8),
        size: stage.range(36, 56) * scale,
        trail: fromLeft ? 0 : 1,
        flip: fromLeft ? -1 : 0,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(12, 24) * scale,
          frequency: stage.range(2.5, 4.0),
        },
      }),
    );
  }
  const bubbleCount = stage.count(52);
  for (let i = 0; i < bubbleCount; i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(reef),
        origin: { x: width * stage.range(0.08, 0.92), y: height + stage.range(0, 60) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(95, 220) * scale },
        delay: stage.range(0, 1.8),
        life: stage.range(1.5, 2.4),
        size: stage.range(6, 16) * scale,
        sway: stage.range(6, 16) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('splash', 0.06, 0.45, width / 2, 0.92);
  stage.cue('fizz', 0.34, 0.48, width / 2, 1.04);
  stage.motif([
    [0.44, 1.189, 0.44],
    [0.72, 1.498, 0.46],
    [1.0, 1.782, 0.48],
    [1.3, 2.245, 0.5],
    [1.64, 2.67, 0.48],
    [2.0, 1.782, 0.44],
  ]);
  stage.haptic('pulse', 0.25, 0.22, 0.16, 0.48);
  stage.haptic('pulse', 1.35, 0.2, 0.16, 0.48);
}

function alpineGust(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.05, 0.1, 0.2);
  const alpine = [rgb(0.78, 0.92, 1), rgb(0.56, 0.8, 0.98), WHITE] as const;
  stage.vignette(0.08, alpine[1], 0.38, 3.1);

  for (let index = 0; index < 3; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: alpine[index % 2]!,
        origin: { x: width / 2, y: height * (0.24 + index * 0.22) },
        velocity: ZERO,
        delay: index * 0.14,
        life: 3.0,
        size: 56 * scale,
        sway: 24 * scale,
        swayRate: 3.4,
        phase: index * 1.2,
      }),
    );
  }
  for (let idx = 0; idx < 3; idx++) {
    const pts: Point[] = [];
    const baseY = height * (0.22 + idx * 0.26);
    for (let step = 0; step <= 14; step++) {
      const u = step / 14;
      pts.push({
        x: -25 + (width + 50) * u,
        y: baseY + u * height * 0.18 + Math.sin(u * 7.0 + idx) * 22 * scale,
      });
    }
    stage.stroke(pts, WHITE, 0.06 + idx * 0.38, 1.3, 3.2 * scale, 0.36, true, true);
  }
  const flakeCount = stage.count(92);
  for (let i = 0; i < flakeCount; i++) {
    stage.front(
      makeParticle({
        kind: 'flake',
        color: stage.pick(alpine),
        origin: { x: width * stage.range(-0.15, 0.95), y: -20 * scale },
        velocity: { dx: width * stage.range(0.32, 0.62), dy: height * stage.range(0.32, 0.58) },
        delay: stage.range(0, 1.5),
        life: stage.range(1.5, 2.4),
        size: stage.range(3.5, 9.0) * scale,
        twinkle: true,
        spin: stage.range(-3, 3),
        sway: stage.range(8, 20) * scale,
        swayRate: stage.range(2.5, 4.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0.05, 0.78, width * 0.28, 1.24);
  stage.cue('ice', 0.46, 0.62, width * 0.55, 1.35);
  stage.cue('breeze', 1.05, 0.64, width * 0.78, 1.34);
  stage.cue('windChime', 1.35, 0.44, width * 0.62, 1.36);
  stage.haptic('swell', 0.06, 0.46, 0.35, 0.72);
  stage.haptic('swell', 1.02, 0.38, 0.42, 0.62);
}

// MARK: - Magic (4)

function dragonFlight(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🐉'];
  stage.script.backdrop = 0.64;
  stage.script.backdropColor = rgb(0.02, 0.08, 0.06);
  const jade = [rgb(0.18, 0.92, 0.56), rgb(1, 0.84, 0.24), rgb(0.32, 1, 0.78), WHITE] as const;
  const strike = 0.68;
  stage.vignette(0.08, jade[0], 0.3, 3.0);

  const start: Point = { x: -55 * scale, y: height * 0.6 };
  const c1: Point = { x: width * 0.34, y: height * 0.22 };
  const c2: Point = { x: width * 0.66, y: height * 0.7 };
  const end: Point = { x: width + 60 * scale, y: height * 0.32 };

  const dragonPts: Point[] = [];
  for (let step = 0; step <= 22; step++) {
    const t = step / 22;
    const mt = 1 - t;
    dragonPts.push({
      x: mt * mt * mt * start.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * end.x,
      y: mt * mt * mt * start.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * end.y,
    });
  }
  stage.stroke(dragonPts, jade[0], 0.05, 2.45, 7.5 * scale, 0.44, true, true);

  stage.back(
    makeParticle({
      kind: 'ribbon',
      color: jade[0],
      origin: { x: width / 2, y: height * 0.48 },
      velocity: ZERO,
      delay: 0.05,
      life: 2.85,
      size: 70 * scale,
      sway: 36 * scale,
      swayRate: 3.4,
      phase: 0,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: start,
      velocity: ZERO,
      delay: 0.05,
      life: 2.35,
      size: 112 * scale,
      trail: 0,
      flip: -1,
      motion: { kind: 'bezier', control1: c1, control2: c2, target: end },
    }),
  );

  const pts: Point[] = [{ x: width * 0.68, y: 0 }];
  for (let step = 1; step <= 6; step++) {
    pts.push({ x: width * 0.55 + stage.range(-45, 45) * scale, y: (height * step) / 6 * 0.7 });
  }
  stage.light(
    makeParticle({
      kind: 'bolt',
      color: jade[1],
      origin: { x: 0, y: 0 },
      velocity: ZERO,
      delay: strike,
      life: 0.45,
      size: 2.8 * scale,
      phase: stage.range(0, 6.28),
      points: pts,
    }),
  );
  stage.flash(strike, jade[0], 0.34, 0.24);
  stage.shake(strike, 13, 0.44, 28);
  const flameCount = stage.count(16);
  for (let i = 0; i < flameCount; i++) {
    stage.light(
      makeParticle({
        kind: 'flame',
        color: stage.pick([jade[0], jade[1]]),
        origin: { x: width * stage.range(0.25, 0.75), y: height * stage.range(0.36, 0.58) },
        velocity: { dx: stage.range(70, 170) * scale, dy: stage.range(-40, 20) * scale },
        drag: 1.4,
        delay: strike - 0.1 + stage.range(0, 0.6),
        life: stage.range(0.6, 1.1),
        size: stage.range(15, 26) * scale,
        sway: 5 * scale,
        swayRate: 5,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(60);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(jade),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.25, 0.72) },
        velocity: { dx: stage.range(40, 140) * scale, dy: stage.range(-60, 60) * scale },
        drag: 1.2,
        delay: stage.range(0.1, 1.8),
        life: stage.range(0.7, 1.4),
        size: stage.range(2, 4.2) * scale,
        trail: 0.07,
        twinkle: true,
      }),
    );
  }
  stage.cue('swoosh', 0.08, 0.78, width * 0.22, 0.84);
  stage.cue('roar', strike - 0.06, 0.94, width * 0.55, 0.88);
  stage.cue('gong', strike, 0.9, width * 0.55, 0.78);
  stage.cue('thunder', strike + 0.08, 0.8, width * 0.62, 0.95);
  stage.haptic('swell', 0.1, 0.54, 0.35, strike - 0.12);
  stage.haptic('thud', strike, 0.96, 0.52, 0.28);
}

function prismBeam(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['💎'];
  stage.script.backdrop = 0.6;
  stage.script.backdropColor = rgb(0.03, 0.04, 0.12);
  const center: Point = { x: width / 2, y: height * 0.44 };
  const spectrum = [
    rgb(1, 0.26, 0.42),
    rgb(1, 0.62, 0.18),
    rgb(1, 0.86, 0.22),
    rgb(0.22, 0.92, 0.64),
    rgb(0.28, 0.76, 1),
    rgb(0.72, 0.42, 1),
  ] as const;
  const refract = 0.38;

  stage.stroke(
    [{ x: -10, y: center.y - 30 * scale }, center],
    WHITE,
    0.02,
    2.6,
    4.5 * scale,
    0,
    true,
    true,
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: WHITE,
      origin: { x: 0, y: center.y - 30 * scale },
      velocity: ZERO,
      delay: 0.04,
      life: 2.7,
      size: width * 0.58,
      trail: 0.16,
      spin: 0,
      phase: 0.08,
    }),
  );
  for (let index = 0; index < spectrum.length; index++) {
    const color = spectrum[index]!;
    const fanAngle = -0.5 + index * 0.2;
    stage.back(
      makeParticle({
        kind: 'beam',
        color,
        origin: center,
        velocity: ZERO,
        delay: refract + index * 0.045,
        life: 2.55,
        size: width * 0.72,
        trail: 0.12,
        spin: 0.04 * (index % 2 === 0 ? 1 : -1),
        phase: fanAngle,
      }),
    );
    const endPt: Point = {
      x: center.x + Math.cos(fanAngle) * width * 0.68,
      y: center.y + Math.sin(fanAngle) * width * 0.68,
    };
    stage.stroke([center, endPt], color, refract + index * 0.045, 2.35, 3.2 * scale, 0, true, true);
  }
  stage.light(
    makeParticle({
      kind: 'hex',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.06,
      life: 2.8,
      size: 56 * scale,
      spin: 0.55,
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
      size: 108 * scale,
      trail: 0,
      beats: [refract, refract + 0.6],
    }),
  );
  stage.flash(refract, WHITE, 0.34, 0.22);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: refract,
      life: 0.38,
      size: 185 * scale,
    }),
  );
  const specWhite: readonly RGBA[] = [...spectrum, WHITE];
  const shardCount = stage.count(22);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(120, 320) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(specWhite),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.7,
        delay: refract + stage.range(0, 0.22),
        life: stage.range(0.85, 1.45),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const starCount = stage.count(42);
  for (let i = 0; i < starCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(specWhite),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.6,
        delay: refract + stage.range(0, 0.3),
        life: stage.range(0.8, 1.5),
        size: stage.range(4, 10) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('sparklePing', refract, 0.9, center.x, 1.44);
  stage.cue('ice', refract + 0.06, 0.68, center.x, 1.35);
  stage.cue('crystalChoir', refract + 0.16, 0.56, center.x, 1.24);
  stage.motif(
    [
      [refract + 0.1, 1.189, 0.44],
      [refract + 0.2, 1.335, 0.46],
      [refract + 0.3, 1.498, 0.48],
      [refract + 0.4, 1.782, 0.52],
      [refract + 0.52, 2.378, 0.56],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('tap', refract, 0.72, 0.98, 0.04);
  stage.haptic('flutter', refract + 0.16, 0.28, 0.92, 0.38);
}

function spellbook(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['📖'];
  stage.script.backdrop = 0.64;
  stage.script.backdropColor = rgb(0.05, 0.02, 0.14);
  const center: Point = { x: width / 2, y: height * 0.56 };
  const arcane = [rgb(0.66, 0.36, 1), rgb(0.28, 0.86, 1), rgb(1, 0.84, 0.36), WHITE] as const;
  stage.vignette(0.1, arcane[0], 0.3, 3.1);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: arcane[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 3.0,
      size: 195 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 2.9,
      size: 112 * scale,
      trail: 0,
      beats: [0.35, 0.95, 1.55],
    }),
  );
  const hexCount = stage.count(10);
  for (let idx = 0; idx < hexCount; idx++) {
    const a = (idx / 10) * 2 * Math.PI;
    stage.light(
      makeParticle({
        kind: 'hex',
        color: arcane[idx % 3]!,
        origin: { x: center.x, y: center.y - 34 * scale },
        velocity: { dx: 0, dy: -36 * scale },
        delay: 0.22 + idx * 0.08,
        life: stage.range(1.5, 2.2),
        size: stage.range(10, 16) * scale,
        spin: idx % 2 === 0 ? 1.5 : -1.5,
        phase: a,
        motion: {
          kind: 'orbital',
          center: { x: center.x, y: center.y - 52 * scale },
          startRadius: stage.range(65, 128) * scale,
          radialVelocity: 8 * scale,
          angularVelocity: 1.6,
        },
      }),
    );
  }
  const sigilPts: Point[] = [];
  for (let step = 0; step <= 20; step++) {
    const u = step / 20;
    const a = u * 3.5 * Math.PI;
    sigilPts.push({
      x: center.x + Math.cos(a) * (24 + u * 64) * scale,
      y: center.y - 20 * scale - u * height * 0.34,
    });
  }
  stage.stroke(sigilPts, arcane[2], 0.25, 2.1, 3.4 * scale, 0.44, true, true);

  for (let index = 0; index < 4; index++) {
    stage.light(
      makeParticle({
        kind: 'ring',
        color: arcane[index % 3]!,
        origin: { x: center.x, y: center.y - 10 * scale },
        velocity: { dx: 0, dy: -65 * scale },
        delay: 0.2 + index * 0.32,
        life: 1.1,
        size: 175 * scale,
        flip: 0.4,
      }),
    );
  }
  const shardCount = stage.count(16);
  for (let i = 0; i < shardCount; i++) {
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(arcane),
        origin: { x: center.x + stage.range(-45, 45) * scale, y: center.y - 12 * scale },
        velocity: { dx: stage.range(-20, 20) * scale, dy: -stage.range(95, 220) * scale },
        drag: 0.8,
        delay: stage.range(0.2, 1.6),
        life: stage.range(0.9, 1.5),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(18, 36) * scale,
          frequency: stage.range(2.8, 4.4),
        },
      }),
    );
  }
  const sparkCount = stage.count(50);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(arcane),
        origin: { x: center.x + stage.range(-55, 55) * scale, y: center.y - 10 * scale },
        velocity: { dx: stage.range(-24, 24) * scale, dy: -stage.range(110, 280) * scale },
        drag: 0.9,
        delay: stage.range(0.15, 1.8),
        life: stage.range(0.8, 1.5),
        size: stage.range(2, 4) * scale,
        trail: 0.07,
        twinkle: true,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(20, 44) * scale,
          frequency: stage.range(3.0, 5.0),
        },
      }),
    );
  }
  stage.cue('flutter', 0.08, 0.62, center.x, 0.95);
  stage.cue('vortex', 0.42, 0.68, center.x, 1.18);
  stage.motif(
    [
      [0.3, 1.0, 0.44],
      [0.56, 1.189, 0.46],
      [0.82, 1.498, 0.5],
      [1.08, 1.587, 0.52],
      [1.36, 1.888, 0.54],
      [1.66, 2.0, 0.58],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('flutter', 0.08, 0.3, 0.72, 0.24);
  stage.haptic('swell', 0.42, 0.44, 0.45, 0.65);
  stage.haptic('tap', 1.66, 0.45, 0.88, 0.04);
}

function blackHole(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.82;
  stage.script.backdropColor = rgb(0.02, 0.01, 0.08);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const voidColors = [rgb(0.58, 0.24, 1), rgb(0.24, 0.78, 1), rgb(1, 0.46, 0.74), WHITE] as const;
  const collapse = 1.08;
  stage.vignette(0.05, voidColors[0], 0.42, 3.1);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: voidColors[0],
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.0,
      size: 205 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'orb',
      color: voidColors[0],
      origin: center,
      velocity: ZERO,
      delay: 0.04,
      life: 2.75,
      size: 54 * scale,
      trail: 2,
      spin: 3.2,
      beats: [collapse],
    }),
  );
  const shardCount = stage.count(18);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(100, 225) * scale;
    const life = stage.range(0.68, 1.02);
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(voidColors),
        origin: { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius },
        velocity: ZERO,
        delay: stage.range(0, collapse - 0.18),
        life,
        size: stage.range(6, 11) * scale,
        spin: stage.range(-8, 8),
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: radius,
          radialVelocity: -radius / life,
          angularVelocity: stage.range(4.6, 7.2),
        },
      }),
    );
  }
  const sparkCount = stage.count(68);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(110, 240) * scale;
    const life = stage.range(0.65, 1.02);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(voidColors),
        origin: { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius },
        velocity: ZERO,
        delay: stage.range(0, collapse - 0.14),
        life,
        size: stage.range(2, 3.8) * scale,
        trail: 0.08,
        twinkle: true,
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: radius,
          radialVelocity: -radius / life,
          angularVelocity: stage.range(4.2, 6.8),
        },
      }),
    );
  }
  stage.flash(collapse, voidColors[1], 0.42, 0.28);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: voidColors[1],
      origin: center,
      velocity: ZERO,
      delay: collapse,
      life: 0.42,
      size: 225 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: voidColors[0],
      origin: center,
      velocity: ZERO,
      delay: collapse,
      life: 0.88,
      size: 290 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: voidColors[1],
      origin: center,
      velocity: ZERO,
      delay: collapse + 0.12,
      life: 0.88,
      size: 335 * scale,
    }),
  );
  stage.shake(collapse, 15, 0.48, 30);

  stage.cue('vortex', 0.06, 0.84, center.x, 0.72);
  stage.haptic('swell', 0.08, 0.72, 0.25, collapse - 0.18);
  stage.cue('bassDrop', collapse, 1.0, center.x, 0.64);
  stage.cue('crystalChoir', collapse + 0.28, 0.56, center.x, 0.96);
  stage.haptic('thud', collapse, 1.0, 0.35, 0.32);
}

// MARK: - Support (4)

function shieldUp(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🛡️'];
  stage.script.backdrop = 0.48;
  stage.script.backdropColor = rgb(0.02, 0.07, 0.16);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const aegis = [rgb(0.22, 0.76, 1), rgb(0.48, 0.92, 1), WHITE] as const;
  const lock = 0.36;
  stage.vignette(lock, aegis[0], 0.32, 2.4);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: aegis[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 2.75,
      size: 195 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'arc',
      color: aegis[1],
      origin: { x: center.x, y: center.y + 18 * scale },
      velocity: ZERO,
      delay: lock,
      life: 2.35,
      size: 195 * scale,
      trail: 0.16,
    }),
  );
  for (let idx = 0; idx < 12; idx++) {
    const a = (idx / 12) * 2 * Math.PI;
    const r = (idx % 2 === 0 ? 96.0 : 138.0) * scale;
    stage.light(
      makeParticle({
        kind: 'hex',
        color: aegis[idx % 2]!,
        origin: { x: center.x + Math.cos(a) * r, y: center.y + Math.sin(a) * r },
        velocity: ZERO,
        delay: lock + idx * 0.025,
        life: 2.0,
        size: 26 * scale,
        phase: a,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 2.65,
      size: 116 * scale,
      trail: 0,
      beats: [lock, lock + 0.55],
    }),
  );
  stage.flash(lock, aegis[1], 0.28, 0.2);
  for (let index = 0; index < 3; index++) {
    stage.light(
      makeParticle({
        kind: 'ring',
        color: aegis[index % 2]!,
        origin: center,
        velocity: ZERO,
        delay: lock + index * 0.16,
        life: 0.85,
        size: (185 + index * 45) * scale,
      }),
    );
  }
  const shardCount = stage.count(16);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(120, 290) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(aegis),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.9,
        delay: lock + stage.range(0, 0.12),
        life: stage.range(0.7, 1.2),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(42);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(100, 320) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(aegis),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: lock + stage.range(0, 0.15),
        life: stage.range(0.7, 1.3),
        size: stage.range(2, 3.8) * scale,
        trail: 0.05,
        twinkle: true,
      }),
    );
  }
  stage.cue('lockClick', lock, 0.94, center.x, 0.92);
  stage.cue('bell', lock + 0.04, 0.8, center.x, 1.18);
  stage.cue('bassDrop', lock + 0.06, 0.72, center.x, 0.95);
  stage.cue('crystalChoir', lock + 0.36, 0.46, center.x, 1.15);
  stage.haptic('thud', lock, 0.94, 0.9, 0.14);
  stage.haptic('pulse', lock + 0.34, 0.38, 0.45, 0.38);
}

function housewarming(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🏡'];
  const center: Point = { x: width / 2, y: height * 0.52 };
  const hearth = [rgb(1, 0.8, 0.36), rgb(1, 0.54, 0.68), rgb(0.42, 0.86, 0.58), WHITE] as const;
  stage.vignette(0.12, hearth[0], 0.24, 3.3);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: hearth[0],
      origin: center,
      velocity: ZERO,
      delay: 0.12,
      life: 3.2,
      size: 210 * scale,
    }),
  );
  const bokehCount = stage.count(10);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(hearth),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.18, 0.84) },
        velocity: { dx: stage.range(-5, 5) * scale, dy: -stage.range(8, 18) * scale },
        delay: stage.range(0.15, 1.0),
        life: stage.range(2.1, 2.9),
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
      origin: { x: center.x, y: center.y + 28 * scale },
      velocity: ZERO,
      delay: 0.05,
      life: 3.1,
      size: 114 * scale,
      trail: 0,
      beats: [0.42, 1.25],
      motion: { kind: 'spring', target: center, stiffness: 5.0, damping: 3.6 },
    }),
  );
  const smokeCount = stage.count(18);
  for (let i = 0; i < smokeCount; i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(0.75),
        origin: { x: center.x + 28 * scale, y: center.y - 44 * scale },
        velocity: { dx: stage.range(10, 35) * scale, dy: -stage.range(55, 115) * scale },
        drag: 0.6,
        delay: stage.range(0.15, 1.7),
        life: stage.range(1.3, 2.0),
        size: stage.range(24, 46) * scale,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(10, 20) * scale,
          frequency: stage.range(1.8, 2.8),
        },
      }),
    );
  }
  const petalCount = stage.count(48);
  for (let i = 0; i < petalCount; i++) {
    stage.petal(
      { x: width * stage.range(0.15, 0.85), y: center.y + stage.range(-40, 40) * scale },
      { dx: stage.range(-40, 40) * scale, dy: -stage.range(85, 195) * scale },
      stage.range(0.2, 1.2),
      hearth,
      height * 0.24,
      1.25,
    );
  }
  stage.cue('bell', 0.18, 0.54, center.x, 1.18);
  stage.motif(
    [
      [0.42, 0.794, 0.44],
      [0.72, 1.0, 0.48],
      [1.02, 1.189, 0.52],
      [1.34, 1.335, 0.54],
      [1.7, 1.189, 0.5],
    ],
    'notePluck',
    center.x,
  );
  stage.cue('windChime', 1.25, 0.46, center.x, 1.08);
  stage.haptic('tap', 0.18, 0.3, 0.8, 0.04);
  stage.haptic('pulse', 0.42, 0.26, 0.16, 0.48);
  stage.haptic('pulse', 1.34, 0.24, 0.16, 0.48);
}

function firstPlace(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🥇'];
  stage.script.backdrop = 0.46;
  stage.script.backdropColor = rgb(0.06, 0.04, 0.14);
  const center: Point = { x: width / 2, y: height * 0.44 };
  const gold = [rgb(1, 0.86, 0.22), rgb(1, 0.94, 0.62), rgb(0.28, 0.76, 1), WHITE] as const;
  const land = 0.44;
  stage.vignette(land, gold[0], 0.24, 2.6);

  stage.back(
    makeParticle({
      kind: 'ray',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: land,
      life: 2.65,
      size: 265 * scale,
      trail: 12,
      spin: 0.3,
      phase: stage.range(0, 6.28),
    }),
  );
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(gold),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.14, 0.82) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(10, 22) * scale },
        delay: land + stage.range(0, 0.5),
        life: stage.range(1.8, 2.5),
        size: stage.range(14, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: -40 * scale },
      velocity: ZERO,
      delay: 0,
      life: 2.85,
      size: 120 * scale,
      trail: 0,
      sway: 10 * scale,
      swayRate: 2.8,
      beats: [land, land + 0.52],
      motion: { kind: 'spring', target: center, stiffness: 7.0, damping: 3.6 },
    }),
  );
  stage.flash(land, WHITE, 0.34, 0.2);
  stage.flash(land + 0.42, gold[1], 0.22, 0.16);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: land,
      life: 0.35,
      size: 185 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: land,
      life: 0.82,
      size: 235 * scale,
    }),
  );
  const shardCount = stage.count(18);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(130, 320) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(gold),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: land + stage.range(0, 0.2),
        life: stage.range(0.8, 1.4),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const starCount = stage.count(44);
  for (let i = 0; i < starCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(100, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(gold),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.7,
        delay: land + stage.range(0, 0.25),
        life: stage.range(0.8, 1.5),
        size: stage.range(5, 10) * scale,
        spin: stage.range(-4, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('cameraSnap', land, 0.72, width * 0.32, 1.15);
  stage.cue('bell', land + 0.04, 0.82, center.x, 1.25);
  stage.cue('cameraSnap', land + 0.42, 0.62, width * 0.72, 1.28);
  stage.motif(
    [
      [land + 0.14, 1.782, 0.56],
      [land + 0.28, 1.782, 0.56],
      [land + 0.44, 2.0, 0.6],
      [land + 0.62, 2.245, 0.64],
      [land + 0.82, 2.67, 0.7],
    ],
    'notePluck',
    center.x,
  );
  stage.cue('applause', land + 0.48, 0.84, center.x, 1.04);
  stage.haptic('thud', land, 0.88, 0.78, 0.14);
  stage.haptic('tap', land + 0.42, 0.46, 0.94, 0.03);
}

function newJourney(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🧭'];
  stage.script.backdrop = 0.48;
  stage.script.backdropColor = rgb(0.03, 0.07, 0.16);
  const center: Point = { x: width / 2, y: height * 0.48 };
  const lockNorth = 0.95;
  const voyage = [rgb(1, 0.84, 0.34), rgb(0.26, 0.84, 0.96), rgb(0.42, 0.92, 0.72), WHITE] as const;
  stage.vignette(0.1, voyage[1], 0.22, 3.1);

  stage.back(
    makeParticle({
      kind: 'arc',
      color: voyage[0],
      origin: { x: center.x, y: center.y + 38 * scale },
      velocity: ZERO,
      delay: 0.2,
      life: 2.8,
      size: 205 * scale,
      trail: 0.14,
    }),
  );
  for (let index = 0; index < 3; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: voyage[(index % 2) + 1]!,
        origin: { x: width / 2, y: height * (0.28 + index * 0.18) },
        velocity: ZERO,
        delay: index * 0.15,
        life: 3.0,
        size: 50 * scale,
        sway: 22 * scale,
        swayRate: 2.2,
        phase: index * 1.4,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.04,
      life: lockNorth,
      size: 112 * scale,
      trail: 0,
      spin: 5.5,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: lockNorth,
      life: 2.05,
      size: 116 * scale,
      trail: 0,
      beats: [0.02, 0.55],
    }),
  );

  const pathPts: Point[] = [];
  for (let step = 0; step <= 16; step++) {
    const u = step / 16;
    pathPts.push({
      x: center.x + u * width * 0.54,
      y: center.y - u * height * 0.44 - Math.sin(u * Math.PI) * 28 * scale,
    });
  }
  stage.stroke(pathPts, voyage[0], lockNorth, 1.85, 4.0 * scale, 0.46, true, true);

  stage.flash(lockNorth, voyage[0], 0.28, 0.22);
  stage.light(
    makeParticle({
      kind: 'ring',
      color: voyage[0],
      origin: center,
      velocity: ZERO,
      delay: lockNorth,
      life: 0.95,
      size: 235 * scale,
    }),
  );
  const starCount = stage.count(52);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(voyage),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.14, 0.82) },
        velocity: { dx: stage.range(28, 82) * scale, dy: -stage.range(18, 58) * scale },
        delay: stage.range(0.1, 1.9),
        life: stage.range(0.8, 1.5),
        size: stage.range(4, 9.5) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('swoosh', 0.08, 0.62, width * 0.35, 1.05);
  stage.cue('lockClick', lockNorth, 0.88, center.x, 1.15);
  stage.motif(
    [
      [lockNorth + 0.08, 1.189, 0.48],
      [lockNorth + 0.28, 1.782, 0.54],
      [lockNorth + 0.48, 2.0, 0.56],
      [lockNorth + 0.7, 2.245, 0.58],
      [lockNorth + 0.94, 2.378, 0.62],
    ],
    'notePluck',
    width * 0.62,
  );
  stage.cue('breeze', lockNorth + 0.2, 0.44, width * 0.68, 1.15);
  stage.haptic('flutter', 0.14, 0.22, 0.78, 0.65);
  stage.haptic('tap', lockNorth, 0.82, 0.94, 0.04);
  stage.haptic('swell', lockNorth + 0.12, 0.42, 0.4, 0.68);
}

export const EXPANDED_F_CHOREOGRAPHIES: Record<string, EffectChoreography> = {
  solar_eclipse: solarEclipse,
  sakura_night: sakuraNight,
  coral_reef: coralReef,
  alpine_gust: alpineGust,
  dragon_flight: dragonFlight,
  prism_beam: prismBeam,
  spellbook,
  black_hole: blackHole,
  shield_up: shieldUp,
  housewarming,
  first_place: firstPlace,
  new_journey: newJourney,
};
