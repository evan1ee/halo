import { makeParticle, rgb, white, type EffectStage } from '../effectScript';
import type { EffectChoreography } from './registry';

const WHITE = white(1);

function jellyfish(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🪼'];
  stage.script.backdrop = 0.64;
  stage.script.backdropColor = rgb(0.02, 0.05, 0.16);
  const bio = [rgb(0.22, 0.9, 1), rgb(0.66, 0.46, 1), rgb(1, 0.44, 0.82)];

  const jellyCount = Math.max(6, stage.count(12));
  for (let i = 0; i < jellyCount; i++) {
    const x = width * stage.range(0.1, 0.9);
    const startY = height + stage.range(20, 140) * scale;
    const speed = height * stage.range(0.22, 0.34);
    const delay = stage.range(0, 1.2);
    const life = stage.range(2.6, 3.4);
    const size = stage.range(42, 68) * scale;
    const waveAmp = stage.range(14, 28) * scale;
    const waveFreq = stage.range(1.2, 2.0);
    const phase = stage.range(0, 6.28);
    const motion = { kind: 'wave' as const, amplitude: waveAmp, frequency: waveFreq };
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(bio),
        origin: { x, y: startY },
        velocity: { dx: 0, dy: -speed },
        delay,
        life,
        size: size * 1.45,
        phase,
        motion,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x, y: startY },
        velocity: { dx: 0, dy: -speed },
        delay,
        life,
        size,
        trail: 0,
        phase,
        beats: [0.4, 1.2, 2.0],
        motion,
      }),
    );
  }
  const bubblePalette = [...bio, WHITE];
  for (let i = 0; i < stage.count(42); i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(bubblePalette),
        origin: { x: width * stage.range(0.08, 0.92), y: height + stage.range(0, 60) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(90, 210) * scale },
        delay: stage.range(0, 1.8),
        life: stage.range(1.6, 2.5),
        size: stage.range(6, 16) * scale,
        sway: stage.range(6, 16) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('splash', 0.08, 0.45, width * 0.5, 0.78);
  stage.cue('harp', 0.55, 0.5, width * 0.4, 0.86);
  stage.cue('windChime', 1.35, 0.45, width * 0.6, 1.1);
  stage.cue('shimmer', 1.9, 0.4, width * 0.5);
}

function tropicalBloom(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌺', '🌴'];
  const island = [
    rgb(1, 0.28, 0.52),
    rgb(1, 0.76, 0.2),
    rgb(0.14, 0.84, 0.78),
    rgb(0.22, 0.8, 0.42),
  ];

  stage.back(
    makeParticle({
      kind: 'beam',
      color: island[1]!,
      origin: { x: width * 0.88, y: -10 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.9,
      size: height * 0.9,
      trail: 0.34,
      spin: 0.04,
      phase: 2.18,
    }),
  );
  const bloomCount = Math.max(8, stage.count(15));
  for (let i = 0; i < bloomCount; i++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: -40 * scale, y: height * stage.range(0.14, 0.82) },
        velocity: { dx: width * stage.range(0.38, 0.58), dy: stage.range(-36, 36) * scale },
        delay: stage.range(0, 1.1),
        life: stage.range(2.0, 2.8),
        size: stage.range(36, 58) * scale,
        trail: stage.chance(0.75) ? 0 : 1,
        spin: stage.range(-2.5, 2.5),
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(14, 28) * scale, frequency: stage.range(2.0, 3.4) },
      }),
    );
  }
  for (let i = 0; i < stage.count(38); i++) {
    stage.confetti(
      { x: -20 * scale, y: height * stage.range(0.1, 0.85) },
      { dx: width * stage.range(0.32, 0.55), dy: stage.range(-60, 60) * scale },
      stage.range(0, 1.3),
      island,
      70 * scale,
      0.7,
    );
  }
  for (let i = 0; i < stage.count(20); i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: island[2]!,
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.5, 0.95) },
        velocity: { dx: stage.range(20, 60) * scale, dy: -stage.range(80, 160) * scale },
        delay: stage.range(0.2, 1.5),
        life: stage.range(1.2, 1.9),
        size: stage.range(8, 16) * scale,
        sway: stage.range(6, 12) * scale,
        swayRate: 2.5,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0.05, 0.55, width * 0.3, 1.1);
  stage.cue('bubblePop', 0.55, 0.55, width * 0.5, 1.2);
  stage.cue('windChime', 1.05, 0.55, width * 0.7, 1.15);
}

function springSprout(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌱', '🌷'];
  const spring = [
    rgb(0.24, 0.84, 0.42),
    rgb(0.62, 0.94, 0.44),
    rgb(1, 0.58, 0.74),
    rgb(1, 0.88, 0.36),
  ];
  const bloom = 0.75;

  for (let i = 0; i < stage.count(44); i++) {
    stage.front(
      makeParticle({
        kind: 'drop',
        color: rgb(0.56, 0.82, 1, 0.75),
        origin: { x: width * stage.range(0.05, 0.95), y: -20 * scale },
        velocity: { dx: 25 * scale, dy: height * stage.range(0.95, 1.3) },
        delay: stage.range(0, 0.7),
        life: stage.range(0.55, 0.85),
        size: stage.range(1.5, 2.6) * scale,
        trail: 0.06,
      }),
    );
  }
  stage.back(
    makeParticle({
      kind: 'beam',
      color: spring[3]!,
      origin: { x: width / 2, y: -12 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: bloom,
      life: 2.6,
      size: height * 0.9,
      trail: 0.45,
      spin: 0.03,
      phase: Math.PI / 2,
    }),
  );
  const sproutCount = Math.max(7, stage.count(13));
  const denom = Math.max(6, stage.count(13) - 1);
  for (let index = 0; index < sproutCount; index++) {
    const x = width * (0.1 + 0.8 * (index / denom)) + stage.range(-14, 14) * scale;
    const targetY = height * stage.range(0.58, 0.84);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x, y: height + 36 * scale },
        velocity: { dx: 0, dy: 0 },
        delay: bloom + stage.range(0, 0.55),
        life: stage.range(2.0, 2.7),
        size: stage.range(40, 62) * scale,
        trail: stage.chance(0.6) ? 0 : 1,
        sway: stage.range(5, 12) * scale,
        swayRate: 2.0,
        phase: stage.range(0, 6.28),
        motion: { kind: 'spring', target: { x, y: targetY }, stiffness: 46, damping: 9 },
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(spring),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.3, 0.88) },
        velocity: { dx: 0, dy: -stage.range(20, 60) * scale },
        delay: bloom + stage.range(0.1, 1.4),
        life: stage.range(0.8, 1.3),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('rain', 0.04, 0.5, width * 0.5);
  stage.cue('splash', 0.52, 0.42, width * 0.5, 1.25);
  stage.cue('harp', bloom, 0.6, width * 0.5, 1.14);
  stage.cue('windChime', bloom + 0.4, 0.55, width * 0.5, 1.22);
}

function volcano(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌋'];
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.12, 0.03, 0.02);
  const vent = { x: width / 2, y: height * 0.76 };
  const lava = [rgb(1, 0.24, 0.08), rgb(1, 0.56, 0.1), rgb(1, 0.88, 0.28)];
  const erupt = 0.32;

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: vent.x, y: vent.y + 10 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.8,
      size: 112 * scale,
      trail: 0,
      beats: [erupt, erupt + 0.5],
    }),
  );
  stage.flash(erupt, lava[1]!, 0.36, 0.3);
  stage.shake(erupt, 16, 0.58, 28);
  stage.shake(erupt + 0.6, 9, 0.4, 24);
  for (let i = 0; i < stage.count(18); i++) {
    const angle = stage.range(-2.1, -1.04);
    const speed = stage.range(150, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'flame',
        color: stage.pick(lava),
        origin: { x: vent.x + stage.range(-22, 22) * scale, y: vent.y - 26 * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.22,
        drag: 1.2,
        delay: erupt + stage.range(0, 0.45),
        life: stage.range(0.75, 1.35),
        size: stage.range(26, 48) * scale,
        sway: stage.range(4, 10) * scale,
        swayRate: 5,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(stage.range(0.28, 0.48)),
        origin: { x: vent.x + stage.range(-30, 30) * scale, y: vent.y - 30 * scale },
        velocity: { dx: stage.range(-90, 90) * scale, dy: -stage.range(130, 290) * scale },
        drag: 1.1,
        delay: erupt + stage.range(0, 0.6),
        life: stage.range(1.5, 2.4),
        size: stage.range(48, 92) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(74); i++) {
    const angle = stage.range(-2.25, -0.89);
    const speed = stage.range(260, 660) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(lava),
        origin: { x: vent.x + stage.range(-18, 18) * scale, y: vent.y - 25 * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.62,
        drag: 0.9,
        delay: erupt + stage.range(0, 0.55),
        life: stage.range(1.0, 1.9),
        size: stage.range(2.4, 4.8) * scale,
        trail: 0.08,
        twinkle: true,
      }),
    );
  }
  stage.cue('bassDrop', erupt, 1.0, vent.x, 0.72);
  stage.cue('fire', erupt + 0.08, 0.85, vent.x, 0.9);
  stage.cue('thunder', erupt + 0.3, 0.75, vent.x);
}

function portal(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🌀'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.14);
  const center = { x: width / 2, y: height * 0.46 };
  const rift = [rgb(0.56, 0.28, 1), rgb(0.2, 0.86, 1), rgb(0.96, 0.36, 0.88), WHITE];
  const open = 0.95;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: rift[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.9,
      size: 178 * scale,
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
      size: 108 * scale,
      trail: 0,
      spin: 4.5,
      beats: [open],
    }),
  );
  for (let index = 0; index < 6; index++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: rift[index % 3]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: 0.1 + index * 0.22,
        life: 0.95,
        size: (140 + index * 24) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(18); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(80, 195) * scale;
    const life = stage.range(0.6, 1.0);
    const start = { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius };
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(rift),
        origin: start,
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0, open * 0.85),
        life,
        size: stage.range(8, 15) * scale,
        spin: stage.range(-7, 7),
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: radius,
          radialVelocity: (-radius * 0.85) / life,
          angularVelocity: stage.range(4.0, 6.5),
        },
      }),
    );
  }
  for (let i = 0; i < stage.count(54); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(90, 210) * scale;
    const life = stage.range(0.55, 0.95);
    const start = { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(rift),
        origin: start,
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0, open),
        life,
        size: stage.range(2, 3.8) * scale,
        trail: 0.08,
        twinkle: true,
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: radius,
          radialVelocity: (-radius * 0.9) / life,
          angularVelocity: stage.range(3.8, 6.2),
        },
      }),
    );
  }
  stage.light(
    makeParticle({
      kind: 'flash',
      color: rift[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: open,
      life: 0.35,
      size: 190 * scale,
    }),
  );
  stage.cue('vortex', 0.06, 0.8, center.x, 0.95);
  stage.cue('zap', open, 0.85, center.x, 1.2);
  stage.cue('sparklePing', open + 0.12, 0.65, center.x, 1.3);
}

function phoenix(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🐦‍🔥'];
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.12, 0.03, 0.03);
  const center = { x: width / 2, y: height * 0.45 };
  const flame = [rgb(1, 0.3, 0.1), rgb(1, 0.62, 0.12), rgb(1, 0.9, 0.36), WHITE];
  const rise = 0.55;

  for (let index = 0; index < 3; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: flame[index]!,
        origin: { x: center.x, y: height * 0.72 },
        velocity: { dx: 0, dy: -height * 0.22 },
        delay: index * 0.1,
        life: 2.7,
        size: 62 * scale,
        sway: 32 * scale,
        swayRate: 3.2,
        phase: index * 1.5,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: height * 0.84 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.9,
      size: 118 * scale,
      trail: 0,
      beats: [rise, rise + 0.55],
      motion: { kind: 'spring', target: center, stiffness: 42, damping: 8.5 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: flame[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: rise,
      life: 0.4,
      size: 195 * scale,
    }),
  );
  stage.shake(rise, 10, 0.38, 28);
  for (let i = 0; i < stage.count(18); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 250) * scale;
    stage.light(
      makeParticle({
        kind: 'flame',
        color: stage.pick(flame),
        origin: { x: center.x + stage.range(-35, 35) * scale, y: center.y + stage.range(-10, 45) * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 75 * scale },
        drag: 1.4,
        delay: rise + stage.range(0, 0.4),
        life: stage.range(0.75, 1.3),
        size: stage.range(22, 42) * scale,
        sway: stage.range(4, 10) * scale,
        swayRate: 5,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(62); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(100, 360) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(flame),
        origin: { x: center.x + stage.range(-40, 40) * scale, y: center.y + stage.range(-20, 60) * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 80 * scale },
        drag: 1.5,
        delay: rise + stage.range(0, 0.6),
        life: stage.range(0.8, 1.5),
        size: stage.range(2, 4.2) * scale,
        trail: 0.07,
        twinkle: true,
      }),
    );
  }
  stage.cue('launch', 0.05, 0.75, center.x);
  stage.cue('fire', rise - 0.05, 0.8, center.x, 1.1);
  stage.cue('gong', rise, 0.9, center.x, 0.92);
  stage.cue('shimmer', rise + 0.35, 0.65, center.x);
}

function timeWarp(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['⏳'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.04, 0.05, 0.14);
  const center = { x: width / 2, y: height * 0.46 };
  const chrono = [rgb(1, 0.84, 0.36), rgb(0.72, 0.88, 1), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: chrono[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 3.1,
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
      life: 3.0,
      size: 108 * scale,
      trail: 0,
      spin: 1.05,
      beats: [0.4, 1.2, 2.0],
    }),
  );
  for (const beat of [0.35, 1.05, 1.75]) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: chrono[1]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: beat,
        life: 1.1,
        size: 255 * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(70, 155) * scale;
    const start = { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: chrono[1]!,
        origin: start,
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.05, 1.6),
        life: stage.range(0.9, 1.5),
        size: stage.range(2, 3.6) * scale,
        trail: 0.07,
        twinkle: true,
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: radius,
          radialVelocity: 0,
          angularVelocity: stage.chance(0.5) ? 3.2 : -3.2,
        },
      }),
    );
  }
  for (let i = 0; i < stage.count(44); i++) {
    const x = center.x + stage.range(-24, 24) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(chrono),
        origin: { x, y: center.y - 60 * scale },
        velocity: { dx: stage.range(-35, 35) * scale, dy: stage.range(80, 210) * scale },
        drag: 0.7,
        delay: stage.range(0.1, 2.1),
        life: stage.range(0.8, 1.4),
        size: stage.range(1.8, 3.4) * scale,
        trail: 0.05,
        twinkle: true,
      }),
    );
  }
  stage.cue('bell', 0.35, 0.7, center.x, 1.15);
  stage.cue('vortex', 0.95, 0.65, center.x, 1.25);
  stage.cue('bell', 1.75, 0.6, center.x, 0.88);
  stage.cue('shimmer', 1.95, 0.5, center.x);
}

function glitchRain(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['👾'];
  stage.script.backdrop = 0.68;
  stage.script.backdropColor = rgb(0.01, 0.06, 0.04);
  const center = { x: width / 2, y: height * 0.45 };
  const matrix = [rgb(0.14, 0.96, 0.46), rgb(0.42, 1, 0.68), rgb(0.22, 0.92, 1)];

  for (let i = 0; i < stage.count(74); i++) {
    const col = Math.trunc(stage.range(0, 12)) / 12;
    const x = width * (0.06 + col * 0.88);
    stage.front(
      makeParticle({
        kind: 'drop',
        color: stage.pick(matrix),
        origin: { x, y: -30 * scale },
        velocity: { dx: 0, dy: height * stage.range(0.55, 1.05) },
        delay: stage.range(0, 1.8),
        life: stage.range(1.0, 1.6),
        size: stage.range(2.2, 4.2) * scale,
        trail: 0.12,
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(matrix),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.1, 0.88) },
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.1, 2.2),
        life: stage.range(0.35, 0.7),
        size: stage.range(2.2, 4.0) * scale,
        twinkle: true,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.25,
      life: 2.3,
      size: 98 * scale,
      trail: 0,
      sway: 14 * scale,
      swayRate: 20,
      beats: [0.5, 1.3],
    }),
  );
  stage.flash(0.45, matrix[2]!, 0.2, 0.12);
  stage.flash(1.25, matrix[0]!, 0.2, 0.12);
  stage.shake(0.45, 5, 0.16, 40);
  stage.shake(1.25, 5, 0.16, 40);
  stage.cue('glitch', 0.12, 0.75, width * 0.35, 1.0);
  stage.cue('arcade', 0.55, 0.65, width * 0.5, 0.88);
  stage.cue('glitch', 1.25, 0.7, width * 0.65, 1.35);
}

function fistBump(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🤜', '🤛', '👊'];
  const center = { x: width / 2, y: height * 0.46 };
  const hit = 0.44;
  const energy = [rgb(1, 0.76, 0.18), rgb(1, 0.46, 0.2), rgb(0.28, 0.82, 1), WHITE];

  stage.cue('swoosh', 0.04, 0.7, width * 0.2, 1.1);
  stage.cue('swoosh', 0.06, 0.7, width * 0.8, 1.15);
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: -50 * scale, y: center.y },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: hit + 0.1,
      size: 92 * scale,
      trail: 0,
      motion: { kind: 'homing', target: { x: center.x - 24 * scale, y: center.y }, arcHeight: 16 * scale },
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: width + 50 * scale, y: center.y },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: hit + 0.1,
      size: 92 * scale,
      trail: 1,
      motion: { kind: 'homing', target: { x: center.x + 24 * scale, y: center.y }, arcHeight: 16 * scale },
    }),
  );
  stage.front(
    makeParticle({
      kind: 'burst',
      color: energy[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: hit,
      life: 0.65,
      size: 170 * scale,
      spin: 0.3,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: energy[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: hit,
      life: 0.7,
      size: 235 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: hit + 0.04,
      life: 1.9,
      size: 108 * scale,
      trail: 2,
      beats: [0.04],
    }),
  );
  stage.flash(hit, energy[0]!, 0.32, 0.22);
  stage.shake(hit, 13, 0.38, 32);
  for (let i = 0; i < stage.count(48); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(140, 420) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(energy),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.0,
        delay: hit + stage.range(0, 0.08),
        life: stage.range(0.6, 1.1),
        size: stage.range(2, 4.2) * scale,
        trail: 0.06,
        twinkle: true,
      }),
    );
  }
  stage.cue('bassDrop', hit, 0.95, center.x, 1.05);
  stage.cue('clap', hit + 0.04, 0.85, center.x);
}

function rocketLaunch(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🚀'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.03, 0.04, 0.14);
  const pad = { x: width * 0.22, y: height * 0.84 };
  const apex = { x: width * 0.78, y: height * 0.2 };
  const flight = 1.25;
  const exhaust = [rgb(1, 0.64, 0.16), rgb(1, 0.32, 0.18), rgb(0.38, 0.86, 1), WHITE];

  stage.shake(0.08, 9, 0.58, 26);
  const flamePalette = [exhaust[0]!, exhaust[1]!];
  for (let i = 0; i < stage.count(14); i++) {
    stage.light(
      makeParticle({
        kind: 'flame',
        color: stage.pick(flamePalette),
        origin: { x: pad.x + stage.range(-22, 22) * scale, y: pad.y + stage.range(-8, 18) * scale },
        velocity: { dx: stage.range(-60, 40) * scale, dy: stage.range(20, 80) * scale },
        drag: 1.8,
        delay: stage.range(0, 0.45),
        life: stage.range(0.45, 0.85),
        size: stage.range(20, 38) * scale,
        sway: 4 * scale,
        swayRate: 6,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(24); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(stage.range(0.65, 0.9)),
        origin: { x: pad.x + stage.range(-35, 35) * scale, y: pad.y + stage.range(-10, 25) * scale },
        velocity: { dx: stage.range(-70, 70) * scale, dy: stage.range(-20, 40) * scale },
        drag: 1.4,
        delay: stage.range(0, 0.55),
        life: stage.range(1.3, 2.1),
        size: stage.range(42, 80) * scale,
      }),
    );
  }
  const trajectory = {
    kind: 'bezier' as const,
    control1: { x: width * 0.26, y: height * 0.48 },
    control2: { x: width * 0.54, y: height * 0.28 },
    target: apex,
  };
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: pad,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: flight,
      size: 84 * scale,
      trail: 0,
      motion: trajectory,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'comet',
      color: exhaust[0]!,
      origin: pad,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: flight,
      size: 6 * scale,
      trail: 0.22,
      motion: trajectory,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: exhaust[2]!,
      origin: apex,
      velocity: { dx: 0, dy: 0 },
      delay: flight + 0.05,
      life: 0.4,
      size: 175 * scale,
    }),
  );
  for (let i = 0; i < stage.count(56); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(exhaust),
        origin: apex,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 160 * scale,
        drag: 1.6,
        delay: flight + 0.05 + stage.range(0, 0.1),
        life: stage.range(0.9, 1.6),
        size: stage.range(2, 4) * scale,
        trail: 0.06,
        twinkle: true,
      }),
    );
  }
  stage.cue('launch', 0.05, 0.9, pad.x);
  stage.cue('fire', 0.1, 0.7, pad.x, 0.85);
  stage.cue('whistle', 0.35, 0.65, width * 0.5);
  stage.cue('boom', flight + 0.05, 0.9, apex.x);
  stage.cue('sparklePing', flight + 0.14, 0.6, apex.x, 1.25);
}

function warmBowl(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🍜'];
  const center = { x: width / 2, y: height * 0.54 };
  const cozy = [rgb(1, 0.72, 0.32), rgb(1, 0.5, 0.56), rgb(1, 0.92, 0.76)];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: cozy[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 3.1,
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
      life: 3.0,
      size: 112 * scale,
      trail: 0,
      beats: [0.4, 1.3],
    }),
  );
  for (let i = 0; i < stage.count(24); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: cozy[2]!,
        origin: { x: center.x + stage.range(-36, 36) * scale, y: center.y - 34 * scale },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(65, 135) * scale },
        drag: 0.5,
        delay: stage.range(0.1, 1.6),
        life: stage.range(1.3, 2.0),
        size: stage.range(24, 48) * scale,
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(12, 24) * scale, frequency: stage.range(1.8, 3.0) },
      }),
    );
  }
  for (let i = 0; i < stage.count(22); i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(cozy),
        origin: { x: center.x + stage.range(-70, 70) * scale, y: center.y - stage.range(20, 60) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(55, 120) * scale },
        drag: 0.7,
        delay: stage.range(0.25, 1.8),
        life: stage.range(1.2, 1.9),
        size: stage.range(12, 22) * scale,
        sway: stage.range(6, 14) * scale,
        swayRate: stage.range(2, 3.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('squeeze', 0.15, 0.7, center.x);
  stage.cue('harp', 0.45, 0.55, center.x, 0.96);
  stage.cue('shimmer', 0.95, 0.5, center.x);
}

function goldStar(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['⭐'];
  stage.script.backdrop = 0.38;
  stage.script.backdropColor = rgb(0.06, 0.05, 0.14);
  const center = { x: width / 2, y: height * 0.45 };
  const stamp = 0.34;
  const gold = [rgb(1, 0.86, 0.22), rgb(1, 0.95, 0.62), WHITE];

  stage.back(
    makeParticle({
      kind: 'ray',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: stamp,
      life: 2.5,
      size: 255 * scale,
      trail: 12,
      spin: 0.35,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 72 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.04,
      life: 2.8,
      size: 124 * scale,
      trail: 0,
      spin: 0.25,
      beats: [stamp, stamp + 0.5],
      motion: { kind: 'spring', target: center, stiffness: 86, damping: 10 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: stamp,
      life: 0.35,
      size: 180 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: gold[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: stamp,
      life: 0.75,
      size: 225 * scale,
    }),
  );
  for (let i = 0; i < stage.count(16); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(150, 340) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(gold),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.0,
        delay: stamp + stage.range(0, 0.12),
        life: stage.range(0.7, 1.3),
        size: stage.range(8, 15) * scale,
        spin: stage.range(-6, 6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(38); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 350) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(gold),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: stamp + stage.range(0, 0.2),
        life: stage.range(0.8, 1.5),
        size: stage.range(5, 11) * scale,
        spin: stage.range(-4, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('sparklePing', stamp, 0.85, center.x, 1.35);
  stage.cue('clink', stamp + 0.08, 0.85, center.x, 1.25);
  stage.cue('fanfare', stamp + 0.2, 0.8, center.x, 1.05);
}

export const EXPANDED_D_CHOREOGRAPHIES: Record<string, EffectChoreography> = {
  jellyfish,
  tropical_bloom: tropicalBloom,
  spring_sprout: springSprout,
  volcano,
  portal,
  phoenix,
  time_warp: timeWarp,
  glitch_rain: glitchRain,
  fist_bump: fistBump,
  rocket_launch: rocketLaunch,
  warm_bowl: warmBowl,
  gold_star: goldStar,
};
