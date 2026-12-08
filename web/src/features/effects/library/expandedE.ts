import { makeParticle, rgb, white, type EffectStage } from '../effectScript';
import type { EffectChoreography } from './registry';

const WHITE = white(1);

function weddingBells(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🔔'];
  const center = { x: width / 2, y: height * 0.34 };
  const pearl = [rgb(1, 0.9, 0.54), rgb(1, 0.96, 0.88), rgb(1, 0.78, 0.86), WHITE];

  stage.back(
    makeParticle({
      kind: 'arc',
      color: pearl[0]!,
      origin: { x: center.x, y: center.y + 36 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 2.9,
      size: 170 * scale,
      trail: 0.14,
    }),
  );
  for (const side of [-1, 1]) {
    const bellPos = { x: center.x + side * 48 * scale, y: center.y };
    stage.back(
      makeParticle({
        kind: 'glow',
        color: pearl[0]!,
        origin: bellPos,
        velocity: { dx: 0, dy: 0 },
        delay: 0.08,
        life: 2.8,
        size: 115 * scale,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: bellPos,
        velocity: { dx: 0, dy: 0 },
        delay: 0.05,
        life: 2.7,
        size: 86 * scale,
        trail: 0,
        sway: side * 12 * scale,
        swayRate: 5.5,
        phase: side * 0.4,
        beats: [0.3, 0.95, 1.6],
      }),
    );
    stage.front(
      makeParticle({
        kind: 'ring',
        color: pearl[0]!,
        origin: bellPos,
        velocity: { dx: 0, dy: 0 },
        delay: side < 0 ? 0.3 : 0.62,
        life: 0.9,
        size: 175 * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(54); i++) {
    stage.confetti(
      { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.05, 0.4) },
      { dx: stage.range(-30, 30) * scale, dy: stage.range(40, 120) * scale },
      stage.range(0.15, 1.6),
      pearl,
      height * 0.16,
      0.8,
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(pearl),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.15, 0.75) },
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.2, 2.0),
        life: stage.range(0.7, 1.2),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('bell', 0.28, 0.85, width * 0.35, 1.0);
  stage.cue('bell', 0.62, 0.8, width * 0.65, 1.22);
  stage.cue('harp', 0.95, 0.6, center.x, 1.1);
  stage.cue('bell', 1.28, 0.65, width * 0.38, 1.0);
}

function ribbonCut(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎀', '✂️'];
  const center = { x: width / 2, y: height * 0.46 };
  const snip = 0.58;
  const gala = [rgb(0.94, 0.16, 0.3), rgb(1, 0.82, 0.24), rgb(1, 0.48, 0.62), WHITE];

  stage.back(
    makeParticle({
      kind: 'ribbon',
      color: gala[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: snip + 0.16,
      size: 56 * scale,
      sway: 12 * scale,
      swayRate: 2.2,
      phase: 0,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y + 92 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: snip + 0.08,
      size: 80 * scale,
      trail: 1,
      beats: [snip - 0.05],
      motion: { kind: 'spring', target: center, stiffness: 68, damping: 10 },
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: snip,
      life: 2.1,
      size: 108 * scale,
      trail: 0,
      beats: [0.04, 0.4],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gala[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: snip,
      life: 0.35,
      size: 175 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: gala[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: snip,
      life: 0.75,
      size: 225 * scale,
    }),
  );
  for (let i = 0; i < stage.count(74); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(130, 400) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 100 * scale },
      snip + stage.range(0, 0.12),
      gala,
      height * 0.46,
      1.7,
    );
  }
  stage.cue('swoosh', 0.08, 0.6, center.x, 1.1);
  stage.cue('clink', snip, 0.85, center.x, 1.55);
  stage.cue('cannon', snip + 0.08, 0.85, center.x);
  stage.cue('applause', snip + 0.35, 0.75, center.x);
}

function pizzaParty(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🍕'];
  const center = { x: width / 2, y: height * 0.46 };
  const party = [rgb(1, 0.76, 0.16), rgb(0.96, 0.28, 0.2), rgb(0.24, 0.8, 0.42), WHITE];

  stage.front(
    makeParticle({
      kind: 'burst',
      color: party[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.15,
      life: 0.8,
      size: 165 * scale,
      spin: 0.3,
      phase: stage.range(0, 6.28),
    }),
  );
  const slices = Math.max(8, stage.count(14));
  for (let i = 0; i < slices; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(120, 320) * scale;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 130 * scale },
        gravity: height * 0.68,
        delay: stage.range(0.05, 0.5),
        life: stage.range(1.7, 2.4),
        size: stage.range(42, 66) * scale,
        trail: 0,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
        motion: { kind: 'bounce', floorY: height * 0.88, restitution: 0.48 },
      }),
    );
  }
  for (let i = 0; i < stage.count(60); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 360) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 90 * scale },
      stage.range(0.1, 0.45),
      party,
      height * 0.44,
      1.7,
    );
  }
  stage.cue('pop', 0.12, 0.8, width * 0.4, 1.05);
  stage.cue('honk', 0.34, 0.65, width * 0.62, 1.3);
  stage.cue('boing', 0.58, 0.65, width * 0.42, 1.15);
  stage.cue('clap', 0.82, 0.75, center.x);
}

function crownRoyalty(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['👑'];
  stage.script.backdrop = 0.54;
  stage.script.backdropColor = rgb(0.08, 0.02, 0.16);
  const center = { x: width / 2, y: height * 0.44 };
  const royal = [rgb(1, 0.84, 0.2), rgb(0.72, 0.42, 1), rgb(1, 0.95, 0.68), WHITE];
  const land = 0.48;

  stage.back(
    makeParticle({
      kind: 'ray',
      color: royal[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: land,
      life: 2.6,
      size: 265 * scale,
      trail: 12,
      spin: 0.28,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 125 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.9,
      size: 122 * scale,
      trail: 0,
      beats: [land, land + 0.55],
      motion: { kind: 'spring', target: center, stiffness: 52, damping: 9 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: royal[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: land,
      life: 0.35,
      size: 180 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: royal[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: land,
      life: 0.8,
      size: 230 * scale,
    }),
  );
  for (let i = 0; i < stage.count(16); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 290) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(royal),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: land + stage.range(0, 0.25),
        life: stage.range(0.85, 1.4),
        size: stage.range(8, 15) * scale,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(42); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 310) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(royal),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.7,
        delay: land + stage.range(0, 0.35),
        life: stage.range(0.9, 1.5),
        size: stage.range(5, 11) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('bell', land, 0.85, center.x, 0.95);
  stage.cue('fanfare', land + 0.12, 0.85, center.x, 0.92);
  stage.cue('sparklePing', land + 0.55, 0.6, center.x, 1.25);
}

function loveLock(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🔒'];
  const center = { x: width / 2, y: height * 0.46 };
  const lock = 0.42;
  const rose = [rgb(1, 0.24, 0.48), rgb(1, 0.82, 0.3), rgb(1, 0.56, 0.72), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: rose[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
      life: 2.7,
      size: 155 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 26 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.6,
      size: 112 * scale,
      trail: 0,
      beats: [lock, lock + 0.45],
      motion: { kind: 'spring', target: center, stiffness: 80, damping: 10 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: rose[1]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: lock,
      life: 0.3,
      size: 155 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: rose[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: lock,
      life: 0.8,
      size: 225 * scale,
    }),
  );
  for (let i = 0; i < stage.count(32); i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(rose),
        origin: { x: center.x + stage.range(-80, 80) * scale, y: center.y + stage.range(-20, 60) * scale },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(65, 160) * scale },
        drag: 0.8,
        delay: lock + stage.range(0, 0.9),
        life: stage.range(1.3, 2.0),
        size: stage.range(13, 25) * scale,
        sway: stage.range(6, 15) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(34); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 290) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(rose),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: lock + stage.range(0, 0.15),
        life: stage.range(0.6, 1.1),
        size: stage.range(2, 3.6) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('clink', lock, 0.9, center.x, 1.28);
  stage.cue('sparklePing', lock + 0.08, 0.65, center.x, 1.35);
  stage.cue('heartbeat', lock + 0.35, 0.7, center.x);
}

function cuddleBear(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🧸'];
  const center = { x: width / 2, y: height * 0.48 };
  const plush = [rgb(1, 0.78, 0.52), rgb(1, 0.52, 0.68), rgb(1, 0.9, 0.78)];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: plush[0]!,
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
      size: 118 * scale,
      trail: 0,
      sway: 6 * scale,
      swayRate: 1.8,
      beats: [0.35, 1.15],
    }),
  );
  for (let i = 0; i < stage.count(18); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: plush[2]!,
        origin: { x: width * stage.range(0.12, 0.88), y: height * stage.range(0.35, 0.78) },
        velocity: { dx: stage.range(-16, 16) * scale, dy: -stage.range(20, 55) * scale },
        drag: 0.6,
        delay: stage.range(0.1, 1.4),
        life: stage.range(1.5, 2.3),
        size: stage.range(42, 74) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(30); i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(plush),
        origin: { x: width * stage.range(0.14, 0.86), y: height * stage.range(0.32, 0.8) },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -stage.range(45, 105) * scale },
        drag: 0.7,
        delay: stage.range(0.15, 1.6),
        life: stage.range(1.3, 2.0),
        size: stage.range(13, 24) * scale,
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(8, 18) * scale, frequency: stage.range(2.0, 3.4) },
      }),
    );
  }
  stage.cue('squeeze', 0.2, 0.75, center.x);
  stage.cue('lullaby', 0.45, 0.5, center.x, 0.95);
  stage.cue('harp', 1.15, 0.45, center.x, 1.05);
}

function starryKiss(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['😘'];
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.14);
  const origin = { x: width * 0.28, y: height * 0.54 };
  const galaxy = [rgb(1, 0.3, 0.58), rgb(1, 0.84, 0.36), rgb(0.72, 0.52, 1), WHITE];

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.5,
      size: 108 * scale,
      trail: 0,
      beats: [0.35, 0.85],
    }),
  );
  for (let i = 0; i < stage.count(30); i++) {
    const target = { x: width * stage.range(0.68, 0.96), y: height * stage.range(0.14, 0.58) };
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(galaxy),
        origin: { x: origin.x + 30 * scale, y: origin.y - 10 * scale },
        velocity: { dx: 0, dy: 0 },
        delay: 0.3 + stage.range(0, 0.65),
        life: stage.range(1.2, 1.9),
        size: stage.range(14, 28) * scale,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'bezier',
          control1: { x: width * stage.range(0.38, 0.52), y: height * stage.range(0.16, 0.42) },
          control2: { x: width * stage.range(0.58, 0.78), y: height * stage.range(0.45, 0.72) },
          target,
        },
      }),
    );
  }
  for (let i = 0; i < stage.count(48); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(galaxy),
        origin: { x: width * stage.range(0.1, 0.95), y: height * stage.range(0.12, 0.82) },
        velocity: { dx: stage.range(15, 45) * scale, dy: -stage.range(10, 35) * scale },
        delay: stage.range(0.15, 1.9),
        life: stage.range(0.8, 1.4),
        size: stage.range(4, 9.5) * scale,
        spin: stage.range(-2.5, 2.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('pop', 0.32, 0.8, origin.x, 1.3);
  stage.cue('swoosh', 0.42, 0.7, width * 0.55, 1.2);
  stage.cue('sparklePing', 0.72, 0.6, width * 0.68, 1.32);
  stage.cue('harp', 1.0, 0.5, width * 0.72, 1.15);
}

function foreverInfinity(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['♾️'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.06, 0.02, 0.12);
  const center = { x: width / 2, y: height * 0.46 };
  const loop = [rgb(1, 0.36, 0.64), rgb(1, 0.84, 0.34), rgb(0.7, 0.54, 1), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: loop[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.1,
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
      delay: 0.08,
      life: 3.0,
      size: 112 * scale,
      trail: 0,
      beats: [0.5, 1.5],
    }),
  );
  for (let index = 0; index < 2; index++) {
    stage.back(
      makeParticle({
        kind: 'glow',
        color: loop[index]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: 0.1,
        life: 3.0,
        size: 68 * scale,
        phase: index * Math.PI,
        motion: { kind: 'figureEight', center, radiusX: 96 * scale, radiusY: 42 * scale, rate: 2.6 },
      }),
    );
  }
  for (let i = 0; i < stage.count(56); i++) {
    const phase = stage.range(0, 6.28);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(loop),
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.1, 1.8),
        life: stage.range(1.1, 1.7),
        size: stage.range(2, 3.8) * scale,
        trail: 0.08,
        twinkle: true,
        phase,
        motion: {
          kind: 'figureEight',
          center,
          radiusX: stage.range(70, 128) * scale,
          radiusY: stage.range(28, 56) * scale,
          rate: stage.range(2.2, 3.4),
        },
      }),
    );
  }
  stage.cue('harp', 0.12, 0.55, width * 0.38, 0.92);
  stage.cue('windChime', 0.85, 0.5, center.x, 1.05);
  stage.cue('harp', 1.5, 0.5, width * 0.62, 1.12);
  stage.cue('shimmer', 1.9, 0.45, center.x);
}

function drumroll(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🥁'];
  const center = { x: width / 2, y: height * 0.48 };
  const crash = 1.18;
  const stageColors = [rgb(1, 0.82, 0.22), rgb(1, 0.34, 0.42), rgb(0.26, 0.82, 1), WHITE];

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
      sway: 8 * scale,
      swayRate: 24,
      beats: [0.25, 0.55, 0.85, crash],
    }),
  );
  for (const beat of [0.22, 0.52, 0.82]) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: stageColors[0]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: beat,
        life: 0.45,
        size: 155 * scale,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'burst',
      color: stageColors[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: crash,
      life: 0.75,
      size: 190 * scale,
      spin: 0.4,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.flash(crash, WHITE, 0.34, 0.22);
  stage.shake(crash, 12, 0.38, 32);
  for (let i = 0; i < stage.count(68); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(140, 410) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 110 * scale },
      crash + stage.range(0, 0.1),
      stageColors,
      height * 0.48,
      1.7,
    );
  }
  stage.cue('drumroll', 0.08, 0.9, center.x);
  stage.cue('gong', crash, 0.95, center.x, 1.45);
  stage.cue('applause', crash + 0.18, 0.8, center.x);
}

function levelUp(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎮'];
  stage.script.backdrop = 0.54;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.14);
  const center = { x: width / 2, y: height * 0.46 };
  const neon = [
    rgb(0.18, 0.96, 0.62),
    rgb(0.32, 0.78, 1),
    rgb(1, 0.84, 0.24),
    rgb(0.98, 0.34, 0.82),
  ];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: neon[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.08,
      life: 2.6,
      size: 168 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y + 78 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.04,
      life: 2.6,
      size: 112 * scale,
      trail: 0,
      beats: [0.32, 0.62, 0.92],
      motion: { kind: 'spring', target: center, stiffness: 74, damping: 9.5 },
    }),
  );
  for (let index = 0; index < 4; index++) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: neon[index % neon.length]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: 0.12 + index * 0.22,
        life: 0.75,
        size: (150 + index * 32) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(62); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(neon),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.55, 0.98) },
        velocity: { dx: 0, dy: -stage.range(220, 480) * scale },
        drag: 1.0,
        delay: stage.range(0, 1.4),
        life: stage.range(0.65, 1.25),
        size: stage.range(2.4, 4.4) * scale,
        trail: 0.07,
        twinkle: true,
      }),
    );
  }
  stage.cue('arcade', 0.08, 0.9, center.x, 1.0);
  stage.cue('arcade', 0.48, 0.75, center.x, 1.25);
  stage.cue('sparklePing', 0.86, 0.75, center.x, 1.45);
}

function facepalm(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🤦', '💧'];
  const center = { x: width / 2, y: height * 0.46 };
  const drop = 0.36;
  const cool = [rgb(0.42, 0.78, 1), rgb(1, 0.86, 0.28), WHITE];

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 74 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 2.5,
      size: 116 * scale,
      trail: 0,
      beats: [drop],
      motion: { kind: 'spring', target: center, stiffness: 58, damping: 8 },
    }),
  );
  stage.shake(drop, 7, 0.35, 22);
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'drop',
        color: cool[0]!,
        origin: { x: center.x + stage.range(-95, 95) * scale, y: center.y - stage.range(20, 70) * scale },
        velocity: { dx: stage.range(-15, 15) * scale, dy: stage.range(90, 210) * scale },
        gravity: 160 * scale,
        delay: drop + stage.range(0, 0.9),
        life: stage.range(0.7, 1.3),
        size: stage.range(2, 3.6) * scale,
        trail: 0.06,
      }),
    );
  }
  const haloCenter = { x: center.x, y: center.y - 78 * scale };
  for (let i = 0; i < stage.count(18); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(52, 88) * scale;
    const start = { x: haloCenter.x + Math.cos(angle) * radius, y: haloCenter.y + Math.sin(angle) * radius };
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(cool),
        origin: start,
        velocity: { dx: 0, dy: 0 },
        delay: drop + stage.range(0.05, 0.45),
        life: stage.range(1.1, 1.6),
        size: stage.range(5, 10) * scale,
        spin: stage.range(-3, 3),
        phase: angle,
        motion: {
          kind: 'orbital',
          center: haloCenter,
          startRadius: radius,
          radialVelocity: 0,
          angularVelocity: 4.0,
        },
      }),
    );
  }
  stage.cue('swoosh', 0.05, 0.6, center.x, 0.85);
  stage.cue('boing', drop, 0.75, center.x, 0.78);
  stage.cue('honk', drop + 0.18, 0.65, center.x, 0.72);
}

function duckParade(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🦆'];
  const pond = [rgb(0.36, 0.86, 1), rgb(1, 0.88, 0.24), WHITE];
  const ducks = Math.max(5, stage.count(8));

  for (let index = 0; index < ducks; index++) {
    const delay = index * 0.2;
    const y = height * (0.68 + (index % 3) * 0.06);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: -50 * scale, y },
        velocity: { dx: width * 0.52, dy: 0 },
        delay,
        life: 2.3,
        size: stage.range(48, 66) * scale,
        trail: 0,
        phase: index * 0.9,
        motion: { kind: 'wave', amplitude: 16 * scale, frequency: 6.5 },
      }),
    );
  }
  for (let i = 0; i < stage.count(44); i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(pond),
        origin: { x: width * stage.range(0.05, 0.95), y: height * stage.range(0.62, 0.92) },
        velocity: { dx: stage.range(15, 55) * scale, dy: -stage.range(80, 190) * scale },
        delay: stage.range(0.1, 1.9),
        life: stage.range(1.1, 1.8),
        size: stage.range(8, 18) * scale,
        sway: stage.range(6, 14) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('honk', 0.14, 0.65, width * 0.25, 1.45);
  stage.cue('bubblePop', 0.56, 0.6, width * 0.5, 1.2);
  stage.cue('honk', 0.96, 0.65, width * 0.72, 1.55);
  stage.cue('splash', 1.3, 0.5, width * 0.55, 1.15);
}

function brainFreeze(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🥶'];
  stage.script.backdrop = 0.52;
  stage.script.backdropColor = rgb(0.03, 0.1, 0.2);
  const center = { x: width / 2, y: height * 0.46 };
  const ice = [rgb(0.48, 0.92, 1), rgb(0.78, 0.96, 1), WHITE];

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 2.7,
      size: 112 * scale,
      trail: 0,
      sway: 7 * scale,
      swayRate: 28,
      beats: [0.3, 1.0],
    }),
  );
  stage.shake(0.25, 8, 0.45, 34);
  for (let b = 0; b < 3; b++) {
    const start = { x: width * stage.range(0.15, 0.85), y: 0 };
    const pts = [start];
    for (let step = 1; step <= 5; step++) {
      const frac = step / 5;
      pts.push({
        x: start.x + (center.x - start.x) * frac + stage.range(-22, 22) * scale,
        y: start.y + (center.y - start.y) * frac,
      });
    }
    stage.light(
      makeParticle({
        kind: 'bolt',
        color: ice[0]!,
        origin: { x: 0, y: 0 },
        velocity: { dx: 0, dy: 0 },
        delay: stage.range(0.15, 0.75),
        life: 0.45,
        size: 2.2 * scale,
        phase: stage.range(0, 6.28),
        points: pts,
      }),
    );
  }
  for (let i = 0; i < stage.count(18); i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 290) * scale;
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(ice),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: 0.24 + stage.range(0, 0.3),
        life: stage.range(0.75, 1.35),
        size: stage.range(8, 16) * scale,
        spin: stage.range(-6, 6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(56); i++) {
    stage.front(
      makeParticle({
        kind: 'flake',
        color: stage.pick(ice),
        origin: { x: width * stage.range(0.05, 0.95), y: -20 * scale },
        velocity: { dx: stage.range(-30, 30) * scale, dy: height * stage.range(0.28, 0.5) },
        delay: stage.range(0, 1.5),
        life: stage.range(1.6, 2.5),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2.5, 2.5),
        twinkle: true,
        sway: stage.range(10, 24) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('ice', 0.22, 0.8, center.x, 1.15);
  stage.cue('zap', 0.34, 0.7, center.x, 1.3);
  stage.cue('breeze', 0.45, 0.55, center.x, 1.25);
}

function spotlight(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎭'];
  stage.script.backdrop = 0.68;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.08);
  const center = { x: width / 2, y: height * 0.48 };
  const beam = [rgb(1, 0.9, 0.58), rgb(1, 0.68, 0.34), WHITE];

  stage.back(
    makeParticle({
      kind: 'beam',
      color: beam[0]!,
      origin: { x: width * 0.14, y: -12 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.1,
      size: height * 0.95,
      trail: 0.28,
      spin: 0.1,
      phase: 1.18,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: beam[1]!,
      origin: { x: width * 0.86, y: -12 * scale },
      velocity: { dx: 0, dy: 0 },
      delay: 0.12,
      life: 3.0,
      size: height * 0.95,
      trail: 0.28,
      spin: -0.1,
      phase: 1.96,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: beam[0]!,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.35,
      life: 2.6,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.3,
      life: 2.6,
      size: 112 * scale,
      trail: 0,
      beats: [0.35, 1.1],
    }),
  );
  for (let i = 0; i < stage.count(44); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(beam),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.15, 0.85) },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(15, 50) * scale },
        drag: 0.7,
        delay: stage.range(0.2, 2.0),
        life: stage.range(0.9, 1.6),
        size: stage.range(1.8, 3.6) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('swoosh', 0.08, 0.6, width * 0.3, 0.85);
  stage.cue('applause', 0.55, 0.8, center.x);
  stage.cue('harp', 1.25, 0.5, center.x, 1.08);
}

function bubbleTea(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🧋'];
  const center = { x: width / 2, y: height * 0.5 };
  const boba = [rgb(0.84, 0.62, 0.38), rgb(0.96, 0.82, 0.62), rgb(0.3, 0.2, 0.14), WHITE];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: boba[0]!,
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
      size: 116 * scale,
      trail: 0,
      beats: [0.35, 0.95],
    }),
  );
  for (let i = 0; i < stage.count(48); i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(boba),
        origin: { x: width * stage.range(0.12, 0.88), y: height + stage.range(0, 70) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(110, 240) * scale },
        delay: stage.range(0, 1.6),
        life: stage.range(1.4, 2.2),
        size: stage.range(8, 19) * scale,
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(8, 18) * scale, frequency: stage.range(2.2, 3.8) },
      }),
    );
  }
  stage.cue('bubblePop', 0.2, 0.7, width * 0.4, 0.95);
  stage.cue('fizz', 0.35, 0.55, center.x);
  stage.cue('bubblePop', 0.72, 0.65, width * 0.58, 1.25);
  stage.cue('bubblePop', 1.12, 0.6, width * 0.48, 1.45);
}

function campfire(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🏕️'];
  stage.script.backdrop = 0.64;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.1);
  const fire = { x: width / 2, y: height * 0.72 };
  const embers = [rgb(1, 0.42, 0.12), rgb(1, 0.72, 0.22), rgb(1, 0.9, 0.48)];

  stage.back(
    makeParticle({
      kind: 'glow',
      color: embers[0]!,
      origin: fire,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.3,
      size: 205 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: fire,
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.2,
      size: 108 * scale,
      trail: 0,
    }),
  );
  const flamePalette = [embers[0]!, embers[1]!];
  for (let i = 0; i < stage.count(12); i++) {
    stage.light(
      makeParticle({
        kind: 'flame',
        color: stage.pick(flamePalette),
        origin: { x: fire.x + stage.range(-28, 28) * scale, y: fire.y - 16 * scale },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(24, 62) * scale },
        drag: 1.2,
        delay: stage.range(0.05, 1.9),
        life: stage.range(0.75, 1.3),
        size: stage.range(18, 34) * scale,
        sway: stage.range(4, 10) * scale,
        swayRate: 5.5,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(18); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(0.55),
        origin: { x: fire.x + stage.range(-26, 26) * scale, y: fire.y - 30 * scale },
        velocity: { dx: stage.range(-18, 18) * scale, dy: -stage.range(65, 130) * scale },
        drag: 0.6,
        delay: stage.range(0.1, 1.8),
        life: stage.range(1.5, 2.3),
        size: stage.range(34, 62) * scale,
        sway: stage.range(10, 22) * scale,
        swayRate: 1.8,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(60); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(embers),
        origin: { x: fire.x + stage.range(-45, 45) * scale, y: fire.y - stage.range(0, 30) * scale },
        velocity: { dx: stage.range(-28, 28) * scale, dy: -stage.range(95, 240) * scale },
        drag: 0.9,
        delay: stage.range(0, 2.1),
        life: stage.range(0.9, 1.7),
        size: stage.range(1.8, 3.8) * scale,
        trail: 0.06,
        twinkle: true,
        phase: stage.range(0, 6.28),
        motion: { kind: 'wave', amplitude: stage.range(10, 24) * scale, frequency: stage.range(2.0, 3.6) },
      }),
    );
  }
  stage.cue('crackle', 0.08, 0.7, fire.x, 0.95);
  stage.cue('breeze', 0.4, 0.4, fire.x, 0.85);
  stage.cue('shimmer', 1.3, 0.45, fire.x);
}

export const EXPANDED_E_CHOREOGRAPHIES: Record<string, EffectChoreography> = {
  wedding_bells: weddingBells,
  ribbon_cut: ribbonCut,
  pizza_party: pizzaParty,
  crown_royalty: crownRoyalty,
  love_lock: loveLock,
  cuddle_bear: cuddleBear,
  starry_kiss: starryKiss,
  forever_infinity: foreverInfinity,
  drumroll,
  level_up: levelUp,
  facepalm,
  duck_parade: duckParade,
  brain_freeze: brainFreeze,
  spotlight,
  bubble_tea: bubbleTea,
  campfire,
};
