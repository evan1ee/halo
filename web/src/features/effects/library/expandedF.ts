import { makeParticle, rgb, white, type EffectStage } from '../effectScript';
import type { EffectChoreography } from './registry';

const WHITE = white(1);

function solarEclipse(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌑'];
  stage.script.backdrop = 0.74;
  stage.script.backdropColor = rgb(0.02, 0.02, 0.08);
  const center = { x: width / 2, y: height * 0.42 };
  const corona = [rgb(1, 0.84, 0.34), rgb(1, 0.56, 0.18), WHITE];
  const totality = 0.72;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: corona[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 3.3,
      size: 185 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: corona[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: totality,
      life: 2.6,
      size: 270 * scale,
      trail: 14,
      spin: 0.12,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 3.2,
      size: 118 * scale,
      trail: 0,
      beats: [totality],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: corona[0]!,
      origin: { x: center.x + 42 * scale, y: center.y - 34 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: totality,
      life: 0.45,
      size: 140 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: corona[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: totality,
      life: 1.2,
      size: 230 * scale,
    }),
  );
  for (let i = 0; i < stage.count(48); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(corona),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.08, 0.85) },
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.2, 2.2),
        life: stage.range(0.9, 1.5),
        size: stage.range(4, 8.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('swoosh', 0.1, 0.65, center.x);
  stage.cue('shimmer', totality, 0.7, center.x);
  stage.cue('chime', totality + 0.3, 0.6, center.x);
}

function sakuraNight(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎋', '🌸'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.03, 0.04, 0.14);
  const night = [rgb(1, 0.68, 0.84), rgb(0.46, 0.88, 0.62), rgb(1, 0.88, 0.94), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: night[0]!,
      origin: { x: width * 0.78, y: height * 0.22 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 3.3,
      size: 170 * scale,
    }),
  );
  const n = Math.max(6, stage.count(10));
  for (let index = 0; index < n; index++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: -30 * scale, y: height * stage.range(0.12, 0.8) },
        velocity: { dx: width * stage.range(0.32, 0.5), dy: stage.range(20, 75) * scale },
        delay: stage.range(0, 1.3),
        life: stage.range(2.2, 3.0),
        size: stage.range(30, 52) * scale,
        trail: index % 4 === 0 ? 0 : 1,
        spin: stage.range(-2.5, 2.5),
        sway: stage.range(10, 20) * scale,
        swayRate: stage.range(1.8, 3.0),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(50); i++) {
    stage.confetti(
      { x: -20 * scale, y: height * stage.range(0.08, 0.78) },
      { dx: width * stage.range(0.28, 0.48), dy: stage.range(15, 65) * scale },
      stage.range(0, 1.6),
      night,
      45 * scale,
      0.6,
    );
  }
  stage.cue('breeze', 0.06, 0.5, width * 0.4);
  stage.cue('lullaby', 0.35, 0.55, width * 0.5);
  stage.cue('shimmer', 1.4, 0.45, width * 0.6);
}

function coralReef(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🐠', '🐟'];
  stage.script.backdrop = 0.48;
  stage.script.backdropColor = rgb(0.02, 0.12, 0.22);
  const reef = [rgb(0.16, 0.88, 0.92), rgb(0.44, 0.96, 0.88), rgb(1, 0.6, 0.32), WHITE];

  stage.back(
    makeParticle({
      kind: 'ray',
      color: reef[0]!,
      origin: { x: width * 0.5, y: -20 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.2,
      size: height * 0.88,
      trail: 8,
      spin: 0.04,
      phase: 0.6,
    }),
  );
  const fishCount = Math.max(7, stage.count(13));
  for (let index = 0; index < fishCount; index++) {
    const fromLeft = index % 2 === 0;
    const startX = fromLeft ? -40 * scale : width + 40 * scale;
    const vx = (fromLeft ? 1 : -1) * width * stage.range(0.36, 0.56);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: startX, y: height * stage.range(0.18, 0.8) },
        velocity: { dx: vx, dy: stage.range(-20, 20) * scale },
        delay: stage.range(0, 1.3),
        life: stage.range(2.0, 2.8),
        size: stage.range(36, 56) * scale,
        trail: fromLeft ? 0 : 1,
        swayRate: stage.range(2.5, 4.0),
        phase: stage.range(0, 6.28),
        bob: stage.range(10, 22) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(48); i++) {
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
  stage.cue('breeze', 0.06, 0.45, width * 0.5);
  stage.cue('fizz', 0.35, 0.55, width * 0.5);
  stage.cue('chime', 1.2, 0.5, width * 0.5);
}

function alpineGust(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🏔️'];
  stage.script.backdrop = 0.52;
  stage.script.backdropColor = rgb(0.05, 0.1, 0.2);
  const alpine = [rgb(0.78, 0.92, 1), rgb(0.56, 0.8, 0.98), WHITE];

  for (let index = 0; index < 3; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: alpine[index % 2]!,
        origin: { x: width / 2, y: height * (0.24 + index * 0.22) },
        velocity: { dx: 0, dy: 0 },
        delay: index * 0.14,
        life: 2.9,
        size: 54 * scale,
        sway: 24 * scale,
        swayRate: 3.4,
        phase: index * 1.2,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: width / 2, y: height * 0.68 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 2.9,
      size: 112 * scale,
      trail: 0,
    }),
  );
  for (let i = 0; i < stage.count(76); i++) {
    stage.front(
      makeParticle({
        kind: 'flake',
        color: stage.pick(alpine),
        origin: { x: width * stage.range(-0.15, 0.95), y: -20 * scale },
        velocity: { dx: width * stage.range(0.28, 0.52), dy: height * stage.range(0.32, 0.58) },
        delay: stage.range(0, 1.5),
        life: stage.range(1.5, 2.4),
        size: stage.range(2.5, 6.5) * scale,
        sway: stage.range(8, 20) * scale,
        swayRate: stage.range(2.5, 4.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0.05, 0.65, width * 0.35);
  stage.cue('shimmer', 0.85, 0.5, width * 0.65);
}

function dragonFlight(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🐉'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.02, 0.08, 0.06);
  const jade = [rgb(0.18, 0.92, 0.56), rgb(1, 0.84, 0.24), rgb(0.32, 1, 0.78), WHITE];
  const strike = 0.68;

  stage.back(
    makeParticle({
      kind: 'ribbon',
      color: jade[0]!,
      origin: { x: width / 2, y: height * 0.48 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.8,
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
      origin: { x: -50 * scale, y: height * 0.54 },
      velocity: { dx: width * 0.58, dy: -height * 0.08 },
      delay: 0.05,
      life: 2.4,
      size: 108 * scale,
      trail: 0,
      swayRate: 3.8,
      phase: 0,
      bob: 48 * scale,
    }),
  );
  const pts = [{ x: width * 0.68, y: 0 }];
  for (let step = 1; step <= 6; step++) {
    pts.push({
      x: width * 0.55 + stage.range(-45, 45) * scale,
      y: (height * step) / 6 * 0.7,
    });
  }
  stage.light(
    makeParticle({
      kind: 'bolt',
      color: jade[1]!,
      origin: { x: 0, y: 0 },
      velocity: { dx: 0, dy: 0 },
      delay: strike,
      life: 0.45,
      size: 2.8 * scale,
      phase: stage.range(0, 6.28),
      points: pts,
    }),
  );
  stage.flash(strike, jade[0]!, 0.28, 0.22);
  stage.shake(strike, 11, 0.4, 28);
  for (let i = 0; i < stage.count(64); i++) {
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
  stage.cue('swoosh', 0.08, 0.75, width * 0.25);
  stage.cue('thunder', strike, 0.85, width * 0.55);
  stage.cue('boom', strike + 0.06, 0.85, width * 0.6);
}

function prismBeam(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💎'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.03, 0.04, 0.12);
  const center = { x: width / 2, y: height * 0.44 };
  const spectrum = [
    rgb(1, 0.26, 0.42),
    rgb(1, 0.8, 0.2),
    rgb(0.22, 0.92, 0.64),
    rgb(0.28, 0.76, 1),
    rgb(0.72, 0.42, 1),
  ];
  const refract = 0.38;

  spectrum.forEach((color, index) => {
    stage.back(
      makeParticle({
        kind: 'ray',
        color,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: refract + index * 0.06,
        life: 2.5,
        size: height * 0.72,
        trail: 3,
        spin: 0.22 * (index % 2 === 0 ? 1 : -1),
        phase: index * 0.65,
      }),
    );
  });
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.8,
      size: 112 * scale,
      trail: 0,
      beats: [refract, refract + 0.6],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: refract,
      life: 0.35,
      size: 170 * scale,
    }),
  );
  const starPalette = [...spectrum, WHITE];
  for (let i = 0; i < stage.count(52); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 340) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(starPalette),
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
  stage.cue('clink', refract, 0.9, center.x);
  stage.cue('shimmer', refract + 0.15, 0.65, center.x);
  stage.cue('chime', refract + 0.55, 0.6, center.x);
}

function spellbook(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['📖'];
  stage.script.backdrop = 0.6;
  stage.script.backdropColor = rgb(0.05, 0.02, 0.14);
  const center = { x: width / 2, y: height * 0.54 };
  const arcane = [rgb(0.66, 0.36, 1), rgb(0.28, 0.86, 1), rgb(1, 0.84, 0.36), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: arcane[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 2.9,
      size: 175 * scale,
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
      size: 112 * scale,
      trail: 0,
      beats: [0.35, 0.95, 1.55],
    }),
  );
  for (let index = 0; index < 4; index++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: arcane[index % 3]!,
        origin: { x: center.x, y: center.y - 10 * scale },
        velocity: { dx: 0, dy: -65 * scale },
        delay: 0.2 + index * 0.32,
        life: 1.1,
        size: 170 * scale,
        flip: 0.4,
      }),
    );
  }
  for (let i = 0; i < stage.count(58); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(arcane),
        origin: { x: center.x + stage.range(-55, 55) * scale, y: center.y - 10 * scale },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(110, 280) * scale },
        drag: 0.9,
        delay: stage.range(0.15, 1.8),
        life: stage.range(0.8, 1.5),
        size: stage.range(2, 4) * scale,
        trail: 0.07,
        twinkle: true,
        sway: stage.range(18, 42) * scale,
        swayRate: stage.range(3, 5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('swoosh', 0.12, 0.7, center.x);
  stage.cue('zap', 0.55, 0.75, center.x);
  stage.cue('shimmer', 1.0, 0.65, center.x);
}

function blackHole(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🕳️'];
  stage.script.backdrop = 0.74;
  stage.script.backdropColor = rgb(0.02, 0.01, 0.08);
  const center = { x: width / 2, y: height * 0.46 };
  const voidColors = [rgb(0.58, 0.24, 1), rgb(0.24, 0.78, 1), rgb(1, 0.46, 0.74), WHITE];
  const collapse = 1.05;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: voidColors[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.9,
      size: 175 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.6,
      size: 112 * scale,
      trail: 0,
      spin: 3.6,
      beats: [collapse],
    }),
  );
  for (let i = 0; i < stage.count(64); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(110, 240) * scale;
    const life = stage.range(0.65, 1.05);
    const start = { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(voidColors),
        origin: start,
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0, collapse - 0.1),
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
  stage.light(
    makeParticle({
      kind: 'flash',
      color: voidColors[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: collapse,
      life: 0.4,
      size: 210 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: voidColors[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: collapse,
      life: 0.85,
      size: 280 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: voidColors[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: collapse + 0.12,
      life: 0.85,
      size: 320 * scale,
    }),
  );
  stage.shake(collapse, 13, 0.42, 30);
  stage.cue('swoosh', 0.08, 0.75, center.x);
  stage.cue('boom', collapse, 0.95, center.x);
  stage.cue('shimmer', collapse + 0.25, 0.65, center.x);
}

function shieldUp(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🛡️'];
  stage.script.backdrop = 0.44;
  stage.script.backdropColor = rgb(0.02, 0.07, 0.16);
  const center = { x: width / 2, y: height * 0.46 };
  const aegis = [rgb(0.22, 0.76, 1), rgb(0.48, 0.92, 1), WHITE];
  const lock = 0.36;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: aegis[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 2.7,
      size: 175 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.6,
      size: 116 * scale,
      trail: 0,
      beats: [lock, lock + 0.55],
    }),
  );
  for (let index = 0; index < 3; index++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: aegis[index % 2]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: lock + index * 0.16,
        life: 0.85,
        size: (185 + index * 45) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(48); i++) {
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
  stage.cue('clink', lock, 0.85, center.x);
  stage.cue('boom', lock + 0.06, 0.7, center.x);
  stage.cue('shimmer', lock + 0.35, 0.55, center.x);
}

function housewarming(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🏡'];
  const center = { x: width / 2, y: height * 0.52 };
  const hearth = [rgb(1, 0.8, 0.36), rgb(1, 0.54, 0.68), rgb(0.42, 0.86, 0.58), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: hearth[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 3.1,
      size: 185 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.0,
      size: 114 * scale,
      trail: 0,
      beats: [0.4, 1.2],
    }),
  );
  for (let i = 0; i < stage.count(18); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(1, 0.75),
        origin: { x: center.x + 28 * scale, y: center.y - 44 * scale },
        velocity: { dx: stage.range(10, 35) * scale, dy: -stage.range(55, 115) * scale },
        drag: 0.6,
        delay: stage.range(0.15, 1.7),
        life: stage.range(1.3, 2.0),
        size: stage.range(24, 46) * scale,
        sway: stage.range(8, 18) * scale,
        swayRate: 2.0,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(42); i++) {
    stage.confetti(
      { x: width * stage.range(0.15, 0.85), y: center.y + stage.range(-40, 40) * scale },
      { dx: stage.range(-40, 40) * scale, dy: -stage.range(90, 210) * scale },
      stage.range(0.2, 1.2),
      hearth,
      height * 0.25,
      1.2,
    );
  }
  stage.cue('squeeze', 0.15, 0.7, center.x);
  stage.cue('chime', 0.55, 0.65, center.x);
  stage.cue('shimmer', 1.1, 0.5, center.x);
}

function firstPlace(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🥇'];
  stage.script.backdrop = 0.42;
  stage.script.backdropColor = rgb(0.06, 0.04, 0.14);
  const center = { x: width / 2, y: height * 0.44 };
  const gold = [rgb(1, 0.86, 0.22), rgb(1, 0.94, 0.62), rgb(0.28, 0.76, 1), WHITE];
  const land = 0.42;

  stage.back(
    makeParticle({
      kind: 'ray',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: land,
      life: 2.6,
      size: 250 * scale,
      trail: 12,
      spin: 0.3,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: -40 * scale },
      velocity: { dx: 0, dy: (center.y + 40 * scale) * 4.5 },
      drag: 4.5,
      delay: 0,
      life: 2.8,
      size: 118 * scale,
      trail: 0,
      sway: 10 * scale,
      swayRate: 3.0,
      beats: [land, land + 0.5],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: land,
      life: 0.32,
      size: 170 * scale,
    }),
  );
  for (let i = 0; i < stage.count(54); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(100, 340) * scale;
    stage.front(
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
  stage.cue('clink', land, 0.85, center.x);
  stage.cue('fanfare', land + 0.1, 0.85, center.x);
  stage.cue('clap', land + 0.65, 0.75, center.x);
}

function newJourney(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🧭'];
  stage.script.backdrop = 0.44;
  stage.script.backdropColor = rgb(0.03, 0.07, 0.16);
  const center = { x: width / 2, y: height * 0.46 };
  const voyage = [rgb(1, 0.84, 0.34), rgb(0.26, 0.84, 0.96), rgb(0.42, 0.92, 0.72), WHITE];

  for (let index = 0; index < 3; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: voyage[(index % 2) + 1]!,
        origin: { x: width / 2, y: height * (0.28 + index * 0.18) },
        velocity: { dx: 0, dy: 0 },
        delay: index * 0.15,
        life: 2.9,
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
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.8,
      size: 112 * scale,
      trail: 0,
      spin: 1.8,
      beats: [0.45, 1.15],
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: voyage[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.45,
      life: 0.9,
      size: 220 * scale,
    }),
  );
  for (let i = 0; i < stage.count(48); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(voyage),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.14, 0.82) },
        velocity: { dx: stage.range(25, 75) * scale, dy: -stage.range(15, 55) * scale },
        delay: stage.range(0.1, 1.9),
        life: stage.range(0.8, 1.5),
        size: stage.range(4, 9.5) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('swoosh', 0.08, 0.7, width * 0.35);
  stage.cue('chime', 0.55, 0.7, center.x);
  stage.cue('shimmer', 1.15, 0.55, width * 0.65);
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
