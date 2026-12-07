import { makeParticle, rgb, white, type EffectStage } from '../effectScript';
import type { EffectChoreography } from './registry';

const WHITE = white(1);

function cheers(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🍻', '🍺'];
  const center = { x: width / 2, y: height * 0.46 };
  const clink = 0.42;
  const gold = [rgb(1, 0.84, 0.28), rgb(1, 0.94, 0.68), WHITE];

  stage.cue('swoosh', 0.05, 0.65, width * 0.25);
  stage.cue('swoosh', 0.08, 0.65, width * 0.75);
  for (const side of [-1, 1]) {
    const startX = center.x + side * width * 0.65;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: startX, y: center.y + 40 * scale },
        velocity: { dx: -side * width * 0.65 * 5.2, dy: -40 * scale * 5.2 },
        drag: 5.2,
        delay: 0,
        life: clink + 0.06,
        size: 84 * scale,
        trail: 1,
        spin: -side * 0.6,
        phase: side * 0.3,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: clink,
      life: 2.2,
      size: 112 * scale,
      trail: 0,
      beats: [0.02, 0.35],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: clink,
      life: 0.32,
      size: 150 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: clink,
      life: 0.65,
      size: 185 * scale,
    }),
  );
  for (let i = 0; i < stage.count(42); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 320) * scale;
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
  for (let i = 0; i < stage.count(30); i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(gold),
        origin: { x: center.x + stage.range(-90, 90) * scale, y: center.y + stage.range(0, 80) * scale },
        velocity: { dx: stage.range(-20, 20) * scale, dy: -stage.range(90, 210) * scale },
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
  stage.cue('clink', clink, 1.0, center.x);
  stage.cue('fizz', clink + 0.1, 0.65, center.x);
}

function pinata(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🪅', '🍬', '🍭'];
  const center = { x: width / 2, y: height * 0.38 };
  const smash = 0.62;
  const fiesta = [
    rgb(1, 0.25, 0.55),
    rgb(1, 0.78, 0.12),
    rgb(0.16, 0.84, 0.72),
    rgb(0.58, 0.36, 1),
  ];

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 30 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: smash + 0.08,
      size: 108 * scale,
      trail: 0,
      sway: 26 * scale,
      swayRate: 6.5,
      phase: 0.4,
      beats: [0.35],
    }),
  );
  stage.front(
    makeParticle({
      kind: 'burst',
      color: fiesta[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: smash,
      life: 0.7,
      size: 165 * scale,
      spin: 0.4,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: fiesta[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: smash,
      life: 0.6,
      size: 210 * scale,
    }),
  );
  stage.flash(smash, WHITE, 0.28, 0.2);
  stage.shake(smash, 11, 0.38, 30);

  for (let i = 0; i < stage.count(18); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(120, 320) * scale;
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
        motion: { kind: 'bounce', floorY: height * 0.88, restitution: 0.5 },
      }),
    );
  }
  for (let i = 0; i < stage.count(80); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(140, 420) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 110 * scale },
      smash + stage.range(0, 0.14),
      fiesta,
      height * 0.48,
      1.8,
    );
  }
  stage.cue('bang', smash, 0.95, center.x);
  stage.cue('cannon', smash + 0.08, 0.85, center.x);
  stage.cue('pop', smash + 0.28, 0.6, width * 0.35);
  stage.cue('pop', smash + 0.42, 0.6, width * 0.65);
}

function diwaliLamps(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🪔'];
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.09, 0.03, 0.12);
  const warm = [rgb(1, 0.82, 0.25), rgb(1, 0.52, 0.16), rgb(1, 0.94, 0.62)];

  const lampCount = Math.max(7, stage.count(14));
  for (let index = 0; index < lampCount; index++) {
    const x = width * (0.12 + 0.76 * ((index % 5) / 4)) + stage.range(-22, 22) * scale;
    const y = height * stage.range(0.24, 0.78);
    const delay = stage.range(0, 0.9);
    const life = stage.range(2.3, 3.1);
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(warm),
        origin: { x, y: y - 10 * scale },
        velocity: { dx: 0, dy: 0 },
        delay,
        life,
        size: stage.range(65, 110) * scale,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x, y: y + 24 * scale },
        velocity: { dx: 0, dy: -24 * scale * 2.5 },
        drag: 2.5,
        delay,
        life,
        size: stage.range(42, 62) * scale,
        trail: 0,
        sway: stage.range(4, 10) * scale,
        swayRate: stage.range(1.4, 2.2),
        phase: stage.range(0, 6.28),
      }),
    );
    stage.front(
      makeParticle({
        kind: 'ring',
        color: warm[0]!,
        origin: { x, y: y - 12 * scale },
        velocity: { dx: 0, dy: 0 },
        delay: delay + 0.2,
        life: 1.0,
        size: stage.range(45, 75) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(64); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.2, 0.85) },
        velocity: { dx: stage.range(-16, 16) * scale, dy: -stage.range(35, 95) * scale },
        drag: 1.1,
        delay: stage.range(0.1, 2.0),
        life: stage.range(0.8, 1.5),
        size: stage.range(1.8, 3.4) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('shimmer', 0.1, 0.65, width * 0.5);
  stage.cue('chime', 0.55, 0.6, width * 0.35);
  stage.cue('chime', 1.15, 0.55, width * 0.65);
}

function fullMoon(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌕'];
  stage.script.backdrop = 0.66;
  stage.script.backdropColor = rgb(0.03, 0.05, 0.14);
  const center = { x: width / 2, y: height * 0.34 };
  const lunar = [rgb(1, 0.93, 0.68), rgb(0.85, 0.9, 1), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: lunar[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 3.4,
      size: 190 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: lunar[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.2,
      life: 3.2,
      size: 240 * scale,
      trail: 10,
      spin: 0.08,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y + 90 * scale },
      velocity: { dx: 0, dy: -90 * scale * 2.2 },
      drag: 2.2,
      delay: 0,
      life: 3.5,
      size: 118 * scale,
      trail: 0,
    }),
  );
  for (let i = 0; i < stage.count(14); i++) {
    const y = center.y + stage.range(-40, 120) * scale;
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(0.76, 0.82, 0.96),
        origin: { x: -60 * scale, y },
        velocity: { dx: stage.range(70, 140) * scale, dy: stage.range(-6, 6) * scale },
        delay: stage.range(0, 1.2),
        life: stage.range(2.4, 3.2),
        size: stage.range(65, 110) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(48); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(lunar),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.08, 0.82) },
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.15, 2.2),
        life: stage.range(0.8, 1.4),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0.05, 0.45, width * 0.5);
  stage.cue('lullaby', 0.3, 0.6, width * 0.5);
  stage.cue('shimmer', 1.4, 0.45, width * 0.5);
}

function cupidArrow(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💘'];
  const center = { x: width / 2, y: height * 0.44 };
  const strike = 0.52;
  const rose = [rgb(1, 0.22, 0.46), rgb(1, 0.48, 0.66), rgb(1, 0.84, 0.36), WHITE];

  stage.light(
    makeParticle({
      kind: 'comet',
      color: rose[2]!,
      origin: { x: -40 * scale, y: height * 0.72 },
      velocity: { dx: (center.x + 40 * scale) / strike, dy: (center.y - height * 0.72) / strike },
      delay: 0,
      life: strike + 0.12,
      size: 5.5 * scale,
      trail: 0.14,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: strike - 0.05,
      life: 2.3,
      size: 112 * scale,
      trail: 0,
      beats: [0.05, 0.42, 0.8],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: rose[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: strike,
      life: 0.35,
      size: 150 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: rose[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: strike,
      life: 0.75,
      size: 210 * scale,
    }),
  );
  for (let i = 0; i < stage.count(34); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 310) * scale;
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
        sway: stage.range(6, 14) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(38); i++) {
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
  stage.cue('swoosh', 0.04, 0.8, width * 0.2);
  stage.cue('pop', strike, 0.9, center.x);
  stage.cue('heartbeat', strike + 0.35, 0.7, center.x);
}

function blush(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['😊'];
  const center = { x: width / 2, y: height * 0.45 };
  const pink = [rgb(1, 0.44, 0.62), rgb(1, 0.62, 0.76), rgb(1, 0.8, 0.86)];

  for (const side of [-1, 1]) {
    stage.back(
      makeParticle({
        kind: 'glow',
        color: pink[0]!,
        origin: { x: center.x + side * width * 0.28, y: center.y + 30 * scale },
        velocity: { dx: 0, dy: 0 },
        delay: 0.1,
        life: 3.0,
        size: 155 * scale,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 2.8,
      size: 108 * scale,
      trail: 0,
      sway: 6 * scale,
      swayRate: 2.2,
      phase: 0,
      beats: [0.4, 1.2],
    }),
  );
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(pink),
        origin: { x: width * stage.range(0.15, 0.85), y: height * stage.range(0.35, 0.78) },
        velocity: { dx: stage.range(-15, 15) * scale, dy: -stage.range(45, 110) * scale },
        drag: 0.7,
        delay: stage.range(0.1, 1.5),
        life: stage.range(1.4, 2.2),
        size: stage.range(12, 24) * scale,
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const starColors = [...pink, WHITE];
  for (let i = 0; i < stage.count(36); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(starColors),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.18, 0.75) },
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.15, 2.0),
        life: stage.range(0.7, 1.2),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('shimmer', 0.12, 0.55, center.x);
  stage.cue('chime', 0.6, 0.5, width * 0.38);
  stage.cue('chime', 1.1, 0.45, width * 0.62);
}

function redThread(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🪢'];
  stage.script.backdrop = 0.36;
  stage.script.backdropColor = rgb(0.1, 0.02, 0.05);
  const center = { x: width / 2, y: height * 0.48 };
  const crimson = [rgb(0.96, 0.16, 0.28), rgb(1, 0.42, 0.52), rgb(1, 0.84, 0.46)];
  const meet = 0.78;

  for (let index = 0; index < 4; index++) {
    const yOffset = (index - 1.5) * 32 * scale;
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: crimson[index % 2]!,
        origin: { x: center.x, y: center.y + yOffset },
        velocity: { dx: 0, dy: -20 * scale },
        delay: index * 0.12,
        life: 2.9,
        size: 46 * scale,
        sway: 28 * scale,
        swayRate: 2.6 + index * 0.4,
        phase: index * 1.4,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: meet,
      life: 2.2,
      size: 96 * scale,
      trail: 0,
      beats: [0.05, 0.5],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: crimson[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: meet,
      life: 0.4,
      size: 150 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: crimson[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: meet,
      life: 0.9,
      size: 220 * scale,
    }),
  );
  for (let i = 0; i < stage.count(44); i++) {
    const fromLeft = stage.chance(0.5);
    const start = {
      x: fromLeft ? -stage.range(10, 45) * scale : width + stage.range(10, 45) * scale,
      y: center.y + stage.range(-95, 95) * scale,
    };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(crimson),
        origin: start,
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.05, meet - 0.12),
        life: stage.range(0.75, 1.25),
        size: stage.range(2, 3.6) * scale,
        trail: 0.08,
        twinkle: true,
        motion: { kind: 'homing', target: center, arcHeight: stage.range(-55, 55) * scale },
      }),
    );
  }
  stage.cue('swoosh', 0.08, 0.65, width * 0.25);
  stage.cue('squeeze', meet, 0.8, center.x);
  stage.cue('shimmer', meet + 0.3, 0.55, center.x);
}

function slowDance(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💃', '🕺'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.12);
  const center = { x: width / 2, y: height * 0.46 };
  const warm = [rgb(1, 0.78, 0.42), rgb(1, 0.52, 0.72), rgb(0.74, 0.66, 1)];

  stage.back(
    makeParticle({
      kind: 'ray',
      color: warm[0]!,
      origin: { x: width * 0.25, y: 0 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.4,
      size: height * 0.85,
      trail: 5,
      spin: 0.14,
      phase: 0.5,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: warm[1]!,
      origin: { x: width * 0.75, y: 0 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.15,
      life: 3.3,
      size: height * 0.85,
      trail: 5,
      spin: -0.14,
      phase: 1.1,
    }),
  );
  for (let index = 0; index < 2; index++) {
    const phase = index * Math.PI;
    stage.back(
      makeParticle({
        kind: 'glow',
        color: warm[index]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: 0.1,
        life: 3.2,
        size: 85 * scale,
        sway: 56 * scale,
        swayRate: 2.2,
        phase,
        bob: 24 * scale,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: 0.1,
        life: 3.2,
        size: 74 * scale,
        trail: index,
        sway: 56 * scale,
        swayRate: 2.2,
        phase,
        bob: 24 * scale,
      }),
    );
  }
  const starPalette = [...warm, WHITE];
  for (let i = 0; i < stage.count(48); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(starPalette),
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
  stage.cue('lullaby', 0.1, 0.65, center.x);
  stage.cue('shimmer', 1.2, 0.5, center.x);
}

function micDrop(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎤'];
  stage.script.backdrop = 0.42;
  stage.script.backdropColor = rgb(0.04, 0.04, 0.09);
  const center = { x: width / 2, y: height * 0.45 };
  const floorY = height * 0.72;
  const impact = 0.52;
  const stageColors = [rgb(0.36, 0.84, 1), rgb(0.82, 0.44, 1), WHITE];

  stage.back(
    makeParticle({
      kind: 'ray',
      color: stageColors[0]!,
      origin: { x: center.x, y: 0 },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.6,
      size: height * 0.85,
      trail: 4,
      spin: 0.05,
      phase: 0.3,
    }),
  );
  const dropDist = floorY - height * 0.22;
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: height * 0.22 },
      velocity: { dx: 0, dy: 0 },
      gravity: (2 * dropDist) / (impact * impact),
      delay: 0,
      life: impact + 0.02,
      size: 96 * scale,
      trail: 0,
      spin: 3.2,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: floorY },
      velocity: { dx: 28 * scale, dy: -220 * scale },
      gravity: 640 * scale,
      drag: 1.2,
      delay: impact,
      life: 1.9,
      size: 96 * scale,
      trail: 0,
      spin: 4.5,
      phase: 1.4,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: stageColors[0]!,
      origin: { x: center.x, y: floorY },
      velocity: { dx: 0, dy: 0 },
      delay: impact,
      life: 0.7,
      size: 220 * scale,
      flip: 0.35,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: stageColors[1]!,
      origin: { x: center.x, y: floorY },
      velocity: { dx: 0, dy: 0 },
      delay: impact + 0.12,
      life: 0.7,
      size: 280 * scale,
      flip: 0.35,
    }),
  );
  stage.flash(impact, stageColors[0]!, 0.26, 0.22);
  stage.shake(impact, 14, 0.42, 32);
  for (let i = 0; i < stage.count(52); i++) {
    const angle = stage.range(-Math.PI, 0);
    const speed = stage.range(120, 380) * scale;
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
  stage.cue('boom', impact, 1.0, center.x);
  stage.cue('boing', impact + 0.14, 0.55, center.x);
  stage.cue('clap', impact + 0.55, 0.75, center.x);
}

function chefsKiss(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🤌'];
  const center = { x: width / 2, y: height * 0.5 };
  const kiss = 0.45;
  const gold = [rgb(1, 0.86, 0.32), rgb(1, 0.46, 0.66), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 2.3,
      size: 135 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.4,
      size: 110 * scale,
      trail: 0,
      beats: [kiss, kiss + 0.4],
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: kiss,
      life: 0.65,
      size: 185 * scale,
    }),
  );
  for (let i = 0; i < stage.count(34); i++) {
    const angle = stage.range(-2.6, -0.5);
    const speed = stage.range(140, 360) * scale;
    stage.front(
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
  for (let i = 0; i < stage.count(18); i++) {
    const angle = stage.range(-2.4, -0.7);
    const speed = stage.range(110, 260) * scale;
    stage.front(
      makeParticle({
        kind: 'heart',
        color: gold[1]!,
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
  stage.cue('pop', kiss, 0.85, center.x);
  stage.cue('clink', kiss + 0.12, 0.75, center.x);
  stage.cue('shimmer', kiss + 0.35, 0.55, center.x);
}

function ninjaVanish(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🥷'];
  stage.script.backdrop = 0.35;
  stage.script.backdropColor = rgb(0.05, 0.06, 0.1);
  const center = { x: width / 2, y: height * 0.46 };
  const poof = 0.42;
  const silver = [white(0.88), rgb(0.65, 0.78, 0.96), WHITE];

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: poof + 0.06,
      size: 108 * scale,
      trail: 0,
    }),
  );
  stage.flash(poof, WHITE, 0.35, 0.18);
  stage.shake(poof, 9, 0.3, 34);
  for (let i = 0; i < stage.count(34); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(70, 260) * scale;
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(stage.range(0.55, 0.85)),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 35 * scale },
        drag: 1.3,
        delay: poof + stage.range(0, 0.14),
        life: stage.range(1.4, 2.2),
        size: stage.range(52, 96) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(32); i++) {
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
  stage.cue('bang', poof, 0.9, center.x);
  stage.cue('swoosh', poof + 0.12, 0.75, width * 0.65);
  stage.cue('breeze', poof + 0.3, 0.5, center.x);
}

function redAlert(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🚨'];
  stage.script.backdrop = 0.52;
  stage.script.backdropColor = rgb(0.14, 0.02, 0.03);
  const center = { x: width / 2, y: height * 0.44 };
  const crimson = rgb(1, 0.14, 0.2);
  const amber = rgb(1, 0.62, 0.12);

  stage.back(
    makeParticle({
      kind: 'ray',
      color: crimson,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.8,
      size: height * 0.75,
      trail: 6,
      spin: 2.6,
      phase: 0,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: amber,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 2.7,
      size: height * 0.65,
      trail: 4,
      spin: -2.2,
      phase: 1.0,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.7,
      size: 112 * scale,
      trail: 0,
      beats: [0.2, 0.85, 1.5, 2.15],
    }),
  );
  for (const beat of [0.15, 0.85, 1.55]) {
    stage.flash(beat, crimson, 0.32, 0.28);
    stage.front(
      makeParticle({
        kind: 'ring',
        color: crimson,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: beat,
        life: 0.65,
        size: 240 * scale,
      }),
    );
  }
  stage.shake(0.15, 8, 0.32, 30);
  stage.shake(0.85, 7, 0.28, 30);
  const sparkPalette = [crimson, amber, WHITE];
  for (let i = 0; i < stage.count(44); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(120, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(sparkPalette),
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
  stage.cue('siren', 0.05, 0.85, center.x);
  stage.cue('zap', 0.15, 0.7, center.x);
  stage.cue('bang', 0.85, 0.65, center.x);
  stage.cue('siren', 1.3, 0.75, center.x);
}

function musicVibe(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎵', '🎶'];
  stage.script.backdrop = 0.44;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.14);
  const center = { x: width / 2, y: height * 0.5 };
  const neon = [
    rgb(0.22, 0.86, 1),
    rgb(0.98, 0.34, 0.78),
    rgb(0.64, 0.42, 1),
    rgb(0.32, 0.96, 0.68),
  ];

  for (const beat of [0.15, 0.65, 1.15, 1.65]) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: stage.pick(neon),
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: beat,
        life: 0.75,
        size: 220 * scale,
      }),
    );
  }
  const noteCount = Math.max(10, stage.count(18));
  for (let i = 0; i < noteCount; i++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: width * stage.range(0.1, 0.9), y: height + stage.range(10, 80) * scale },
        velocity: { dx: stage.range(-20, 20) * scale, dy: -height * stage.range(0.28, 0.42) },
        delay: stage.range(0, 1.3),
        life: stage.range(2.0, 2.9),
        size: stage.range(34, 58) * scale,
        trail: stage.chance(0.5) ? 0 : 1,
        sway: stage.range(14, 30) * scale,
        swayRate: stage.range(2.4, 4.2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(48); i++) {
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
  stage.cue('pop', 0.15, 0.65, width * 0.35);
  stage.cue('chime', 0.45, 0.65, width * 0.65);
  stage.cue('pop', 0.95, 0.6, width * 0.45);
  stage.cue('shimmer', 1.4, 0.5, center.x);
}

function zenLotus(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🪷'];
  stage.script.backdrop = 0.46;
  stage.script.backdropColor = rgb(0.03, 0.1, 0.12);
  const center = { x: width / 2, y: height * 0.48 };
  const zen = [rgb(0.42, 0.88, 0.84), rgb(1, 0.66, 0.82), rgb(0.78, 0.74, 1)];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: zen[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 3.3,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 3.2,
      size: 108 * scale,
      trail: 0,
      swayRate: 1.6,
      bob: 8 * scale,
    }),
  );
  for (let index = 0; index < 5; index++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: zen[index % zen.length]!,
        origin: { x: center.x, y: center.y + 30 * scale },
        velocity: { dx: 0, dy: 0 },
        delay: 0.2 + index * 0.48,
        life: 1.5,
        size: 260 * scale,
        flip: 0.38,
      }),
    );
  }
  const sparkPalette = [...zen, WHITE];
  for (let i = 0; i < stage.count(38); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(sparkPalette),
        origin: { x: width * stage.range(0.12, 0.88), y: height * stage.range(0.22, 0.8) },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -stage.range(18, 52) * scale },
        drag: 0.6,
        delay: stage.range(0.15, 2.2),
        life: stage.range(1.0, 1.7),
        size: stage.range(1.8, 3.2) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('chime', 0.18, 0.55, center.x);
  stage.cue('breeze', 0.5, 0.4, center.x);
  stage.cue('shimmer', 1.4, 0.45, center.x);
}

function recharge(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🔋'];
  stage.script.backdrop = 0.44;
  stage.script.backdropColor = rgb(0.02, 0.09, 0.06);
  const center = { x: width / 2, y: height * 0.46 };
  const full = 1.45;
  const volt = [rgb(0.18, 0.94, 0.48), rgb(0.48, 1, 0.72), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: volt[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 2.8,
      size: 155 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.8,
      size: 110 * scale,
      trail: 0,
      beats: [0.45, 0.95, full],
    }),
  );
  for (let i = 0; i < stage.count(56); i++) {
    const x = center.x + stage.range(-80, 80) * scale;
    const startY = height * stage.range(0.65, 0.98);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(volt),
        origin: { x, y: startY },
        velocity: { dx: (center.x - x) * 1.1, dy: -stage.range(220, 420) * scale },
        drag: 1.2,
        delay: stage.range(0, full - 0.15),
        life: stage.range(0.5, 0.9),
        size: stage.range(2, 3.8) * scale,
        trail: 0.07,
        twinkle: true,
      }),
    );
  }
  stage.light(
    makeParticle({
      kind: 'flash',
      color: volt[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: full,
      life: 0.35,
      size: 165 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: volt[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: full,
      life: 0.75,
      size: 230 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: volt[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: full + 0.14,
      life: 0.75,
      size: 280 * scale,
    }),
  );
  stage.cue('zap', 0.25, 0.55, center.x);
  stage.cue('shimmer', 0.75, 0.55, center.x);
  stage.cue('clink', full, 0.9, center.x);
}

function sunsetGlow(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌅'];
  stage.script.backdrop = 0.54;
  stage.script.backdropColor = rgb(0.18, 0.05, 0.14);
  const horizon = { x: width / 2, y: height * 0.62 };
  const dusk = [
    rgb(1, 0.48, 0.24),
    rgb(1, 0.32, 0.52),
    rgb(1, 0.8, 0.34),
    rgb(0.62, 0.36, 0.88),
  ];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: dusk[0]!,
      origin: horizon,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.4,
      size: 240 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: dusk[2]!,
      origin: horizon,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 3.3,
      size: height * 0.78,
      trail: 12,
      spin: 0.07,
      phase: stage.range(0, 6.28),
    }),
  );
  for (let index = 0; index < 3; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: dusk[index]!,
        origin: { x: width / 2, y: height * (0.28 + index * 0.14) },
        velocity: { dx: 0, dy: 0 },
        delay: index * 0.15,
        life: 3.1,
        size: 75 * scale,
        sway: 20 * scale,
        swayRate: 1.4,
        phase: index * 1.6,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: horizon.x, y: height * 0.48 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.15,
      life: 3.0,
      size: 96 * scale,
      trail: 0,
    }),
  );
  for (let i = 0; i < stage.count(44); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(dusk),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.25, 0.85) },
        velocity: { dx: stage.range(15, 45) * scale, dy: -stage.range(15, 48) * scale },
        drag: 0.6,
        delay: stage.range(0.1, 2.2),
        life: stage.range(1.0, 1.8),
        size: stage.range(1.8, 3.4) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('breeze', 0.08, 0.45, width * 0.5);
  stage.cue('shimmer', 0.6, 0.55, width * 0.5);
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
