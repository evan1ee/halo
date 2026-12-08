import {
  assignMaterial,
  isWarmEmber,
  type EffectStage,
  type Point,
  type Vector,
  makeParticle,
  rgb,
  white,
} from '../effectScript';
import type { EffectChoreography } from './registry';

const ZERO: Vector = { dx: 0, dy: 0 };
const WHITE = white(1);

// MARK: - Celebrate (4)

function weddingBells(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🔔'];
  const center: Point = { x: width / 2, y: height * 0.34 };
  const pearl = [rgb(1, 0.9, 0.54), rgb(1, 0.96, 0.88), rgb(1, 0.78, 0.86), WHITE] as const;
  stage.vignette(0.1, pearl[0], 0.2, 3.3);

  for (const side of [-1.0, 1.0]) {
    const bellPos: Point = { x: center.x + side * 48 * scale, y: center.y };
    stage.back(
      makeParticle({
        kind: 'glow',
        color: pearl[0],
        origin: bellPos,
        velocity: ZERO,
        delay: 0.08,
        life: 2.9,
        size: 120 * scale,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: bellPos,
        velocity: ZERO,
        delay: 0.05,
        life: 2.8,
        size: 86 * scale,
        trail: 0,
        sway: side * 12 * scale,
        swayRate: 5.5,
        phase: side * 0.4,
        beats: [0.28, 0.62, 1.28],
      }),
    );
  }
  const petalPalette = [rgb(0.94, 0.72, 0.42), rgb(0.94, 0.56, 0.68), rgb(0.88, 0.64, 0.34)] as const;
  const petalCount = stage.count(60);
  for (let i = 0; i < petalCount; i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(petalPalette),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.04, 0.36) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: stage.range(40, 115) * scale },
        gravity: height * 0.15,
        drag: 0.85,
        delay: stage.range(0.15, 1.6),
        life: stage.range(2.0, 2.7),
        size: stage.range(8.5, 13.5) * scale,
        trail: 14,
        spin: stage.range(-2.6, 2.6),
        flip: stage.range(0.7, 1.6),
        sway: stage.range(10, 22) * scale,
        swayRate: stage.range(1.6, 3.0),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const starCount = stage.count(28);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(pearl),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.15, 0.75) },
        velocity: ZERO,
        delay: stage.range(0.2, 2.0),
        life: stage.range(0.7, 1.2),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('bell', 0.28, 0.85, width * 0.32, 1.0);
  stage.cue('bell', 0.62, 0.82, width * 0.68, 1.22);
  stage.motif(
    [
      [0.92, 1.189, 0.48],
      [1.18, 1.587, 0.54],
      [1.44, 1.587, 0.5],
      [1.72, 1.782, 0.56],
      [2.02, 2.0, 0.58],
    ],
    'bell',
    center.x,
  );
  stage.cue('bell', 1.28, 0.65, width * 0.36, 1.0);
  stage.haptic('pulse', 0.28, 0.52, 0.45, 0.26);
  stage.haptic('pulse', 0.62, 0.48, 0.52, 0.26);
  stage.haptic('pulse', 1.28, 0.38, 0.42, 0.28);
}

function ribbonCut(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🎀', '✂️'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const snip = 0.58;
  const gala = [rgb(0.94, 0.16, 0.3), rgb(1, 0.82, 0.24), rgb(1, 0.48, 0.62), WHITE] as const;

  stage.stroke(
    [
      { x: -8 * scale, y: center.y },
      { x: width + 8 * scale, y: center.y },
    ],
    gala[0],
    0,
    snip + 0.04,
    11 * scale,
    0,
    false,
    false,
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y + 96 * scale },
      velocity: ZERO,
      delay: 0.04,
      life: snip + 0.06,
      size: 80 * scale,
      trail: 1,
      beats: [snip - 0.04],
      motion: { kind: 'spring', target: center, stiffness: 7.5, damping: 3.8 },
    }),
  );

  for (const side of [-1.0, 1.0]) {
    const halfPts: Point[] = [];
    for (let step = 0; step <= 10; step++) {
      const u = step / 10;
      halfPts.push({
        x: center.x + side * (16 * scale + u * width * 0.52),
        y: center.y + u * u * 120 * scale + Math.sin(u * 6.0) * 14 * scale,
      });
    }
    stage.stroke(halfPts, gala[0], snip, 1.5, 10 * scale, 0, false, false);
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: snip,
      life: 2.15,
      size: 108 * scale,
      trail: 0,
      beats: [0.04, 0.42],
    }),
  );
  stage.flash(snip, gala[1], 0.3, 0.22);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gala[1],
      origin: center,
      velocity: ZERO,
      delay: snip,
      life: 0.38,
      size: 180 * scale,
    }),
  );
  const confettiCount = stage.count(78);
  for (let i = 0; i < confettiCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(130, 405) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 100 * scale },
      snip + stage.range(0, 0.12),
      gala,
      height * 0.46,
      1.7,
    );
  }
  stage.cue('swoosh', 0.06, 0.58, center.x, 1.12);
  stage.cue('snip', snip, 0.96, center.x, 1.05);
  stage.cue('cannon', snip + 0.08, 0.85, center.x, 1.06);
  stage.cue('applause', snip + 0.34, 0.78, center.x, 1.04);
  stage.haptic('tap', snip, 0.85, 0.98, 0.04);
  stage.haptic('thud', snip + 0.09, 0.72, 0.62, 0.12);
  stage.haptic('flutter', snip + 0.3, 0.32, 0.8, 0.36);
}

function pizzaParty(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🍕'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const party = [rgb(1, 0.76, 0.16), rgb(0.96, 0.28, 0.2), rgb(0.24, 0.8, 0.42), WHITE] as const;
  stage.vignette(0.12, party[0], 0.2, 2.5);

  const sliceCount = 8;
  for (let idx = 0; idx < sliceCount; idx++) {
    const angle = (idx / sliceCount) * 2 * Math.PI;
    const speed = stage.range(155, 290) * scale;
    const startPt: Point = {
      x: center.x + Math.cos(angle) * 24 * scale,
      y: center.y + Math.sin(angle) * 24 * scale,
    };
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: startPt,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 115 * scale },
        gravity: height * 0.68,
        delay: 0.12 + idx * 0.025,
        life: stage.range(1.75, 2.35),
        size: stage.range(46, 62) * scale,
        trail: 0,
        spin: stage.range(-4.5, 4.5),
        phase: angle,
        motion: { kind: 'bounce', floorY: height * 0.88, restitution: 0.52 },
      }),
    );
  }
  const confettiCount = stage.count(64);
  for (let i = 0; i < confettiCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 360) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 90 * scale },
      stage.range(0.12, 0.45),
      party,
      height * 0.44,
      1.7,
    );
  }
  stage.cue('pop', 0.12, 0.84, center.x, 1.08);
  stage.cue('discoBeat', 0.24, 0.64, center.x, 1.08);
  stage.motif(
    [
      [0.24, 1.335, 0.48],
      [0.38, 1.587, 0.5],
      [0.52, 1.782, 0.54],
      [0.66, 2.0, 0.56],
      [0.82, 1.782, 0.5],
      [0.98, 2.245, 0.58],
    ],
    'harp',
    center.x,
  );
  stage.cue('laughChime', 1.12, 0.56, width * 0.55, 1.12);
  stage.haptic('thud', 0.14, 0.78, 0.72, 0.12);
  stage.haptic('flutter', 0.45, 0.34, 0.8, 0.38);
}

function crownRoyalty(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['👑'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.08, 0.02, 0.16);
  const center: Point = { x: width / 2, y: height * 0.44 };
  const royal = [rgb(1, 0.84, 0.2), rgb(0.72, 0.42, 1), rgb(1, 0.95, 0.68), WHITE] as const;
  const land = 0.52;
  stage.vignette(0.08, royal[1], 0.34, 3.1);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: royal[1],
      origin: center,
      velocity: ZERO,
      delay: 0.06,
      life: 3.1,
      size: 245 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: royal[0],
      origin: center,
      velocity: ZERO,
      delay: land,
      life: 2.6,
      size: 265 * scale,
      trail: 12,
      spin: 0.22,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 125 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.0,
      size: 124 * scale,
      trail: 0,
      beats: [land, land + 0.62],
      motion: { kind: 'spring', target: center, stiffness: 5.8, damping: 3.4 },
    }),
  );
  stage.flash(land, royal[0], 0.32, 0.28);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: royal[0],
      origin: center,
      velocity: ZERO,
      delay: land,
      life: 0.38,
      size: 185 * scale,
    }),
  );
  const shardCount = stage.count(24);
  for (let idx = 0; idx < shardCount; idx++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 290) * scale;
    const shardP = makeParticle({
      kind: 'shard',
      color: stage.pick(royal),
      origin: center,
      velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
      drag: 1.8,
      delay: land + stage.range(0, 0.25),
      life: stage.range(0.85, 1.4),
      size: stage.range(6, 11) * scale,
      spin: stage.range(-5, 5),
      phase: stage.range(0, 6.28),
    });
    if (idx % 2 === 0) stage.front(shardP);
    else stage.light(shardP);
  }
  const starCount = stage.count(44);
  for (let i = 0; i < starCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 310) * scale;
    stage.light(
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
  stage.cue('bell', land, 0.86, center.x, 0.86);
  stage.motif(
    [
      [land + 0.14, 0.667, 0.56],
      [land + 0.36, 1.0, 0.6],
      [land + 0.6, 1.335, 0.64],
      [land + 0.86, 1.682, 0.66],
      [land + 1.14, 2.0, 0.7],
    ],
    'bell',
    center.x,
  );
  stage.cue('crystalChoir', land + 0.42, 0.56, center.x, 1.0);
  stage.haptic('swell', 0.08, 0.36, 0.25, land - 0.1);
  stage.haptic('thud', land, 0.88, 0.55, 0.22);
}

// MARK: - Love & Romance (4)

function loveLock(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🔓', '🔒'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const lock = 0.44;
  const rose = [rgb(1, 0.24, 0.48), rgb(1, 0.82, 0.3), rgb(1, 0.56, 0.72), WHITE] as const;
  stage.vignette(lock, rose[0], 0.24, 2.6);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: rose[0],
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
      origin: { x: center.x, y: center.y - 34 * scale },
      velocity: ZERO,
      delay: 0,
      life: lock + 0.02,
      size: 112 * scale,
      trail: 0,
      motion: { kind: 'spring', target: center, stiffness: 7.5, damping: 3.8 },
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: lock,
      life: 2.45,
      size: 116 * scale,
      trail: 1,
      beats: [0.02, 0.46],
    }),
  );
  stage.flash(lock, rose[1], 0.3, 0.2);
  stage.shake(lock, 5.5, 0.18, 38);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: rose[1],
      origin: center,
      velocity: ZERO,
      delay: lock,
      life: 0.32,
      size: 165 * scale,
    }),
  );
  const lockShardCount = stage.count(14);
  for (let i = 0; i < lockShardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 260) * scale;
    stage.front(
      makeParticle({
        kind: 'shard',
        color: rose[1],
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.1,
        delay: lock + stage.range(0, 0.06),
        life: stage.range(0.55, 0.95),
        size: stage.range(5.5, 9.5) * scale,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const heartCount = stage.count(34);
  for (let i = 0; i < heartCount; i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(rose),
        origin: {
          x: center.x + stage.range(-80, 80) * scale,
          y: center.y + stage.range(-20, 60) * scale,
        },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(65, 160) * scale },
        drag: 0.8,
        delay: lock + stage.range(0, 0.9),
        life: stage.range(1.3, 2.0),
        size: stage.range(13, 25) * scale,
        twinkle: true,
        sway: stage.range(6, 15) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(34);
  for (let i = 0; i < sparkCount; i++) {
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
  stage.cue('lockClick', lock, 0.96, center.x, 1.02);
  stage.cue('sparklePing', lock + 0.08, 0.65, center.x, 1.38);
  stage.cue('heartbeat', lock + 0.36, 0.74, center.x, 0.96);
  stage.haptic('thud', lock, 0.9, 0.96, 0.08);
  stage.haptic('pulse', lock + 0.36, 0.42, 0.22, 0.16);
  stage.haptic('pulse', lock + 0.54, 0.3, 0.18, 0.14);
}

function cuddleBear(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🧸'];
  const center: Point = { x: width / 2, y: height * 0.48 };
  const plush = [rgb(0.94, 0.58, 0.3), rgb(0.94, 0.36, 0.54), rgb(0.94, 0.68, 0.46)] as const;
  stage.vignette(0.1, plush[0], 0.22, 3.3);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: plush[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 3.2,
      size: 215 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: plush[1],
      origin: center,
      velocity: ZERO,
      delay: 0.35,
      life: 2.8,
      size: 145 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.1,
      size: 118 * scale,
      trail: 0,
      sway: 6 * scale,
      swayRate: 1.7,
      beats: [0.38, 1.25, 2.1],
    }),
  );
  const heartCount = stage.count(30);
  for (let i = 0; i < heartCount; i++) {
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
        motion: {
          kind: 'wave',
          amplitude: stage.range(8, 18) * scale,
          frequency: stage.range(2.0, 3.4),
        },
      }),
    );
  }
  const sparkCount = stage.count(18);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(plush),
        origin: { x: width * stage.range(0.14, 0.86), y: height * stage.range(0.24, 0.78) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(14, 34) * scale },
        delay: stage.range(0.18, 2.0),
        life: stage.range(0.9, 1.5),
        size: stage.range(1.6, 3.0) * scale,
        twinkle: true,
      }),
    );
  }
  stage.cue('squeeze', 0.16, 0.7, center.x, 0.94);
  stage.motif(
    [
      [0.34, 1.189, 0.4],
      [0.64, 1.498, 0.42],
      [0.94, 1.782, 0.46],
      [1.26, 1.498, 0.42],
      [1.58, 1.587, 0.4],
      [1.92, 1.335, 0.38],
      [2.28, 1.189, 0.36],
    ],
    'harp',
    center.x,
  );
  stage.haptic('pulse', 0.38, 0.24, 0.1, 0.46);
  stage.haptic('pulse', 1.25, 0.22, 0.1, 0.48);
}

function starryKiss(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['😘'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.14);
  const origin: Point = { x: width * 0.26, y: height * 0.56 };
  const dest: Point = { x: width * 0.8, y: height * 0.28 };
  const galaxy = [rgb(1, 0.3, 0.58), rgb(1, 0.84, 0.36), rgb(0.72, 0.52, 1), WHITE] as const;
  stage.vignette(0.1, galaxy[2], 0.26, 3.0);

  const c1: Point = { x: width * 0.44, y: height * 0.22 };
  const c2: Point = { x: width * 0.66, y: height * 0.52 };
  const arcPts: Point[] = [];
  for (let step = 0; step <= 18; step++) {
    const t = step / 18;
    const mt = 1 - t;
    arcPts.push({
      x: mt * mt * mt * origin.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * dest.x,
      y: mt * mt * mt * origin.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * dest.y,
    });
  }
  stage.stroke(arcPts, galaxy[1], 0.3, 1.85, 3.6 * scale, 0.46, true, true);

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin,
      velocity: ZERO,
      delay: 0.05,
      life: 2.6,
      size: 108 * scale,
      trail: 0,
      beats: [0.32, 0.88],
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: galaxy[0],
      origin: dest,
      velocity: ZERO,
      delay: 1.05,
      life: 0.45,
      size: 145 * scale,
    }),
  );
  for (let idx = 0; idx < 7; idx++) {
    const a = (idx / 7) * 2 * Math.PI;
    const r = (idx === 0 ? 0 : stage.range(22, 46)) * scale;
    stage.light(
      makeParticle({
        kind: 'star',
        color: galaxy[idx % galaxy.length]!,
        origin: { x: dest.x + Math.cos(a) * r, y: dest.y + Math.sin(a) * r },
        velocity: ZERO,
        delay: 1.05 + idx * 0.04,
        life: 1.1,
        size: (idx === 0 ? 15 : stage.range(7, 11)) * scale,
        spin: 0.8,
        phase: a,
      }),
    );
  }
  const heartCount = stage.count(32);
  for (let i = 0; i < heartCount; i++) {
    const target: Point = {
      x: dest.x + stage.range(-45, 45) * scale,
      y: dest.y + stage.range(-45, 55) * scale,
    };
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(galaxy),
        origin: { x: origin.x + 30 * scale, y: origin.y - 10 * scale },
        velocity: ZERO,
        delay: 0.3 + stage.range(0, 0.65),
        life: stage.range(1.15, 1.85),
        size: stage.range(14, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'bezier',
          control1: { x: width * stage.range(0.38, 0.52), y: height * stage.range(0.16, 0.42) },
          control2: { x: width * stage.range(0.58, 0.78), y: height * stage.range(0.42, 0.68) },
          target,
        },
      }),
    );
  }
  const starCount = stage.count(50);
  for (let i = 0; i < starCount; i++) {
    stage.light(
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
  stage.cue('kissPop', 0.32, 0.86, origin.x, 1.15);
  stage.cue('swoosh', 0.42, 0.66, width * 0.55, 1.25);
  stage.cue('sparklePing', 1.05, 0.72, dest.x, 1.42);
  stage.cue('crystalChoir', 1.12, 0.52, dest.x, 1.24);
  stage.haptic('tap', 0.32, 0.48, 0.86, 0.04);
  stage.haptic('pulse', 1.05, 0.44, 0.55, 0.28);
}

function foreverInfinity(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.6;
  stage.script.backdropColor = rgb(0.06, 0.02, 0.12);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const loop = [rgb(1, 0.36, 0.64), rgb(1, 0.84, 0.34), rgb(0.7, 0.54, 1), WHITE] as const;
  stage.vignette(0.1, loop[0], 0.26, 3.4);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: loop[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.3,
      size: 195 * scale,
    }),
  );
  for (let pass = 0; pass < 2; pass++) {
    const pts: Point[] = [];
    const rx = (108.0 + pass * 6.0) * scale;
    const ry = (50.0 + pass * 4.0) * scale;
    for (let step = 0; step <= 40; step++) {
      const theta = (step / 40) * 2 * Math.PI + pass * Math.PI;
      pts.push({
        x: center.x + rx * Math.sin(theta),
        y: center.y + ry * Math.sin(2 * theta) * 0.5,
      });
    }
    stage.stroke(pts, loop[pass]!, 0.06 + pass * 0.16, 3.25, (pass === 0 ? 5.2 : 3.2) * scale, 0, true, true);
  }
  for (let index = 0; index < 2; index++) {
    const phase = index * Math.PI;
    stage.back(
      makeParticle({
        kind: 'glow',
        color: loop[index]!,
        origin: center,
        velocity: ZERO,
        delay: 0.1,
        life: 3.2,
        size: 74 * scale,
        phase,
        motion: { kind: 'figureEight', center, radiusX: 108 * scale, radiusY: 50 * scale, rate: 2.5 },
      }),
    );
  }
  const sparkCount = stage.count(62);
  for (let i = 0; i < sparkCount; i++) {
    const phase = stage.range(0, 6.28);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(loop),
        origin: center,
        velocity: ZERO,
        delay: stage.range(0.1, 1.8),
        life: stage.range(1.1, 1.8),
        size: stage.range(2, 3.8) * scale,
        trail: 0.08,
        twinkle: true,
        phase,
        motion: {
          kind: 'figureEight',
          center,
          radiusX: stage.range(76, 134) * scale,
          radiusY: stage.range(32, 60) * scale,
          rate: stage.range(2.2, 3.4),
        },
      }),
    );
  }
  stage.cue('padSwell', 0.1, 0.44, center.x, 0.841);
  stage.motif([
    [0.22, 1.498, 0.44],
    [0.56, 1.888, 0.46],
    [0.9, 2.245, 0.48],
    [1.24, 2.996, 0.52],
    [1.6, 2.245, 0.46],
    [1.96, 1.888, 0.44],
    [2.34, 1.498, 0.42],
  ]);
  stage.haptic('pulse', 0.28, 0.24, 0.16, 0.52);
  stage.haptic('pulse', 1.48, 0.24, 0.16, 0.52);
}

// MARK: - Fun (4)

function drumroll(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🥁'];
  const center: Point = { x: width / 2, y: height * 0.48 };
  const crash = 1.18;
  const stageColors = [rgb(1, 0.82, 0.22), rgb(1, 0.34, 0.42), rgb(0.26, 0.82, 1), WHITE] as const;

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
      sway: 8 * scale,
      swayRate: 26,
      beats: [0.22, 0.52, 0.82, crash],
    }),
  );
  const beats = [0.22, 0.44, 0.64, 0.8, 0.94, 1.06];
  for (let i = 0; i < beats.length; i++) {
    const side = i % 2 === 0 ? -1.0 : 1.0;
    for (let s = 0; s < 4; s++) {
      stage.light(
        makeParticle({
          kind: 'spark',
          color: stageColors[0],
          origin: { x: center.x + side * stage.range(10, 28) * scale, y: center.y - 24 * scale },
          velocity: { dx: side * stage.range(35, 110) * scale, dy: -stage.range(65, 155) * scale },
          gravity: 280 * scale,
          delay: beats[i]!,
          life: 0.35,
          size: stage.range(2.2, 3.8) * scale,
          twinkle: true,
        }),
      );
    }
  }
  stage.shake(0.2, 2.5, crash - 0.22, 34);
  stage.haptic('swell', 0.08, 0.72, 0.65, crash - 0.1);

  stage.light(
    makeParticle({
      kind: 'flash',
      color: stageColors[0],
      origin: center,
      velocity: ZERO,
      delay: crash,
      life: 0.42,
      size: 225 * scale,
    }),
  );
  stage.flash(crash, WHITE, 0.36, 0.24);
  stage.shake(crash, 13, 0.4, 32);
  const confettiCount = stage.count(74);
  for (let i = 0; i < confettiCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(140, 415) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 110 * scale },
      crash + stage.range(0, 0.1),
      stageColors,
      height * 0.48,
      1.7,
    );
  }
  stage.cue('drumroll', 0.08, 0.92, center.x, 1.0);
  stage.cue('gong', crash, 0.96, center.x, 1.48);
  stage.cue('applause', crash + 0.16, 0.84, center.x, 1.04);
  stage.haptic('thud', crash, 1.0, 0.82, 0.2);
}

function levelUp(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🎮'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.14);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const neon = [
    rgb(0.18, 0.96, 0.62),
    rgb(0.32, 0.78, 1),
    rgb(1, 0.84, 0.24),
    rgb(0.98, 0.34, 0.82),
  ] as const;
  stage.vignette(0.08, neon[0], 0.26, 2.7);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: neon[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 2.7,
      size: 180 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y + 78 * scale },
      velocity: ZERO,
      delay: 0.04,
      life: 2.65,
      size: 112 * scale,
      trail: 0,
      beats: [0.32, 0.62, 0.92],
      motion: { kind: 'spring', target: center, stiffness: 8.2, damping: 4.0 },
    }),
  );
  for (let step = 0; step < 12; step++) {
    const angle = (step / 12) * 2 * Math.PI;
    const speed = stage.range(120, 260) * scale;
    stage.light(
      makeParticle({
        kind: 'pixel',
        color: neon[step % neon.length]!,
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.5,
        delay: 0.16 + (step % 3) * 0.24,
        life: 0.85,
        size: stage.range(10, 16) * scale,
        trail: 0,
        twinkle: true,
      }),
    );
  }
  const pixelCount = stage.count(44);
  for (let idx = 0; idx < pixelCount; idx++) {
    stage.light(
      makeParticle({
        kind: 'pixel',
        color: stage.pick(neon),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.55, 0.98) },
        velocity: { dx: 0, dy: -stage.range(210, 420) * scale },
        drag: 0.9,
        delay: stage.range(0, 1.4),
        life: stage.range(0.75, 1.35),
        size: stage.range(8, 15) * scale,
        trail: idx % 2 === 0 ? 1 : 0,
        twinkle: true,
      }),
    );
  }
  const sparkCount = stage.count(42);
  for (let i = 0; i < sparkCount; i++) {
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
  stage.cue('arcade', 0.48, 0.78, center.x, 1.26);
  stage.cue('sparklePing', 0.88, 0.78, center.x, 1.48);
  for (let step = 0; step < 4; step++) {
    stage.haptic('tap', 0.1 + step * 0.16, 0.36 + step * 0.12, 0.92, 0.03);
  }
  stage.haptic('thud', 0.88, 0.74, 0.86, 0.12);
}

function facepalm(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🤦', '💧'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const drop = 0.38;
  const cool = [rgb(0.42, 0.78, 1), rgb(1, 0.86, 0.28), WHITE] as const;

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y - 74 * scale },
      velocity: ZERO,
      delay: 0,
      life: 2.55,
      size: 116 * scale,
      trail: 0,
      beats: [drop],
      motion: { kind: 'spring', target: center, stiffness: 4.2, damping: 3.6 },
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x + 48 * scale, y: center.y - 44 * scale },
      velocity: { dx: 4 * scale, dy: 65 * scale },
      gravity: 110 * scale,
      delay: drop + 0.14,
      life: 1.35,
      size: 36 * scale,
      trail: 1,
    }),
  );
  stage.shake(drop, 7, 0.35, 20);
  const dropCount = stage.count(28);
  for (let i = 0; i < dropCount; i++) {
    stage.front(
      makeParticle({
        kind: 'drop',
        color: cool[0],
        origin: {
          x: center.x + stage.range(-95, 95) * scale,
          y: center.y - stage.range(20, 70) * scale,
        },
        velocity: { dx: stage.range(-15, 15) * scale, dy: stage.range(90, 210) * scale },
        gravity: 160 * scale,
        delay: drop + stage.range(0, 0.9),
        life: stage.range(0.7, 1.3),
        size: stage.range(2, 3.6) * scale,
        trail: 0.06,
      }),
    );
  }
  const gloom = rgb(0.44, 0.54, 0.74);
  for (let idx = 0; idx < 4; idx++) {
    const gx = center.x + (38 + idx * 14) * scale;
    const topY = center.y - 84 * scale + (idx % 2) * 10 * scale;
    stage.stroke(
      [
        { x: gx, y: topY },
        { x: gx, y: topY + 62 * scale },
      ],
      gloom,
      drop + 0.08 + idx * 0.06,
      1.65,
      2.6 * scale,
      0,
      false,
      false,
    );
  }
  stage.cue('swoosh', 0.05, 0.56, center.x, 0.82);
  stage.cue('honk', drop, 0.72, center.x, 0.72);
  stage.cue('honk', drop + 0.28, 0.65, center.x, 0.56);
  stage.haptic('thud', drop, 0.74, 0.22, 0.24);
  stage.haptic('pulse', drop + 0.28, 0.38, 0.14, 0.3);
}

function duckParade(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🦆'];
  const pond = [rgb(0.36, 0.86, 1), rgb(1, 0.88, 0.24), WHITE] as const;
  const ducks = Math.max(5, stage.count(8));

  for (let index = 0; index < ducks; index++) {
    const delay = index * 0.2;
    const y = height * (0.66 + (index % 3) * 0.06);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: -50 * scale, y },
        velocity: { dx: width * 0.52, dy: 0 },
        delay,
        life: 2.35,
        size: stage.range(48, 66) * scale,
        trail: 0,
        flip: -1,
        phase: index * 0.9,
        motion: { kind: 'wave', amplitude: 14 * scale, frequency: 6.5 },
      }),
    );
    stage.front(
      makeParticle({
        kind: 'ring',
        color: { ...pond[0], a: 0.68 },
        origin: { x: width * (0.14 + index * 0.11), y: y + 18 * scale },
        velocity: ZERO,
        delay: delay + 0.35,
        life: 0.95,
        size: 78 * scale,
        flip: 0.32,
      }),
    );
  }
  const bubbleCount = stage.count(44);
  for (let i = 0; i < bubbleCount; i++) {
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
  stage.cue('honk', 0.14, 0.66, width * 0.25, 1.52);
  stage.cue('bubblePop', 0.56, 0.6, width * 0.5, 1.24);
  stage.cue('honk', 0.96, 0.66, width * 0.72, 1.62);
  stage.cue('splash', 1.3, 0.52, width * 0.55, 1.18);
  for (const step of [0.14, 0.54, 0.96, 1.36]) {
    stage.haptic('tap', step, 0.36, 0.72, 0.04);
  }
}

// MARK: - Mood (4)

function brainFreeze(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🥶'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.03, 0.1, 0.2);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const ice = [rgb(0.48, 0.92, 1), rgb(0.78, 0.96, 1), WHITE] as const;
  stage.vignette(0.14, ice[0], 0.44, 2.7);

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 2.75,
      size: 112 * scale,
      trail: 0,
      sway: 7 * scale,
      swayRate: 30,
      beats: [0.24, 1.0],
    }),
  );
  stage.flash(0.24, ice[0], 0.38, 0.2);
  stage.shake(0.24, 8.5, 0.48, 36);
  for (let b = 0; b < 3; b++) {
    const start: Point = { x: width * stage.range(0.15, 0.85), y: 0 };
    const pts: Point[] = [start];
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
        color: ice[0],
        origin: { x: 0, y: 0 },
        velocity: ZERO,
        delay: stage.range(0.15, 0.75),
        life: 0.45,
        size: 2.2 * scale,
        phase: stage.range(0, 6.28),
        points: pts,
      }),
    );
  }
  const shardCount = stage.count(20);
  for (let idx = 0; idx < shardCount; idx++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 290) * scale;
    const shardP = makeParticle({
      kind: 'shard',
      color: stage.pick(ice),
      origin: center,
      velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
      drag: 1.8,
      delay: 0.24 + stage.range(0, 0.3),
      life: stage.range(0.75, 1.35),
      size: stage.range(6, 11) * scale,
      spin: stage.range(-6, 6),
      phase: stage.range(0, 6.28),
    });
    if (idx % 2 === 0) stage.front(shardP);
    else stage.light(shardP);
  }
  const flakeCount = stage.count(58);
  for (let idx = 0; idx < flakeCount; idx++) {
    stage.front(
      makeParticle({
        kind: 'flake',
        color: stage.pick(ice),
        origin: { x: width * stage.range(0.05, 0.95), y: -20 * scale },
        velocity: { dx: stage.range(-30, 30) * scale, dy: height * stage.range(0.28, 0.5) },
        delay: stage.range(0, 1.5),
        life: stage.range(1.6, 2.5),
        size: stage.range(4, 9) * scale,
        trail: idx % 3,
        twinkle: true,
        spin: stage.range(-2.5, 2.5),
        sway: stage.range(10, 24) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('ice', 0.22, 0.86, center.x, 1.18);
  stage.cue('zap', 0.28, 0.76, center.x, 1.38);
  stage.cue('breeze', 0.48, 0.52, center.x, 1.28);
  stage.haptic('tap', 0.24, 0.88, 0.98, 0.04);
  stage.haptic('flutter', 0.34, 0.56, 0.96, 0.55);
}

function spotlight(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🎭'];
  stage.script.backdrop = 0.72;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.08);
  const center: Point = { x: width / 2, y: height * 0.48 };
  const snap = 0.42;
  const beam = [rgb(1, 0.9, 0.58), rgb(1, 0.68, 0.34), WHITE] as const;

  stage.back(
    makeParticle({
      kind: 'beam',
      color: beam[0],
      origin: { x: width * 0.14, y: -12 * scale },
      velocity: ZERO,
      delay: 0.05,
      life: 3.15,
      size: height * 0.95,
      trail: 0.28,
      spin: 0.1,
      phase: 1.18,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'beam',
      color: beam[1],
      origin: { x: width * 0.86, y: -12 * scale },
      velocity: ZERO,
      delay: 0.12,
      life: 3.05,
      size: height * 0.95,
      trail: 0.28,
      spin: -0.1,
      phase: 1.96,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: beam[0],
      origin: center,
      velocity: ZERO,
      delay: snap,
      life: 2.65,
      size: 195 * scale,
    }),
  );
  stage.flash(snap, beam[0], 0.26, 0.22);
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: snap - 0.04,
      life: 2.65,
      size: 114 * scale,
      trail: 0,
      beats: [0.05, 0.85],
    }),
  );
  const sparkCount = stage.count(44);
  for (let i = 0; i < sparkCount; i++) {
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
  stage.cue('swoosh', 0.06, 0.56, width * 0.3, 0.85);
  stage.cue('cameraSnap', snap, 0.92, center.x, 0.95);
  stage.cue('applause', snap + 0.18, 0.84, center.x, 1.02);
  stage.motif(
    [
      [snap + 0.3, 1.189, 0.44],
      [snap + 0.46, 1.498, 0.48],
      [snap + 0.62, 1.782, 0.52],
      [snap + 0.8, 2.378, 0.56],
    ],
    'bell',
    center.x,
  );
  stage.haptic('tap', snap, 0.78, 0.95, 0.04);
  stage.haptic('flutter', snap + 0.22, 0.28, 0.75, 0.38);
  // Volumetric light: the motes are dust in the air, so they only show where a beam passes through them.
  const beamOrigins = [
    { origin: { x: width * 0.14, y: -12 * scale }, angle: 1.18, spin: 0.1, start: 0.05, life: 3.15 },
    { origin: { x: width * 0.86, y: -12 * scale }, angle: 1.96, spin: -0.1, start: 0.12, life: 3.05 },
  ];
  for (const b of beamOrigins) stage.script.lights.push({ ...b, spread: 0.28, reach: height * 0.95 });
  assignMaterial(stage.script, ['spark'], 'dust');
}

function bubbleTea(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🧋'];
  const center: Point = { x: width / 2, y: height * 0.5 };
  const boba = [rgb(0.84, 0.62, 0.38), rgb(0.96, 0.82, 0.62), rgb(0.24, 0.15, 0.1), WHITE] as const;
  stage.vignette(0.08, boba[0], 0.22, 2.9);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: boba[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 2.95,
      size: 190 * scale,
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
      size: 116 * scale,
      trail: 0,
      beats: [0.22, 0.72, 1.12],
    }),
  );
  const pearlCount = stage.count(28);
  for (let i = 0; i < pearlCount; i++) {
    stage.front(
      makeParticle({
        kind: 'orb',
        color: boba[2],
        origin: { x: width * stage.range(0.14, 0.86), y: height + stage.range(0, 70) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(115, 240) * scale },
        delay: stage.range(0.05, 1.6),
        life: stage.range(1.4, 2.2),
        size: stage.range(8, 15) * scale,
        trail: 1,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(8, 18) * scale,
          frequency: stage.range(2.2, 3.8),
        },
      }),
    );
  }
  const bubbleCount = stage.count(26);
  for (let i = 0; i < bubbleCount; i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick([boba[0], boba[1]]),
        origin: { x: width * stage.range(0.12, 0.88), y: height + stage.range(0, 70) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(100, 220) * scale },
        delay: stage.range(0, 1.6),
        life: stage.range(1.4, 2.2),
        size: stage.range(7, 16) * scale,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(8, 16) * scale,
          frequency: stage.range(2.2, 3.8),
        },
      }),
    );
  }
  stage.cue('corkPop', 0.12, 0.78, center.x, 1.18);
  stage.cue('bubblePop', 0.34, 0.72, width * 0.4, 0.96);
  stage.cue('fizz', 0.42, 0.5, center.x, 1.05);
  stage.cue('bubblePop', 0.74, 0.68, width * 0.58, 1.24);
  stage.cue('bubblePop', 1.12, 0.64, width * 0.48, 1.48);
  stage.haptic('tap', 0.12, 0.62, 0.88, 0.04);
  stage.haptic('tap', 0.34, 0.38, 0.8, 0.03);
  stage.haptic('tap', 0.74, 0.36, 0.85, 0.03);
  stage.haptic('tap', 1.12, 0.34, 0.9, 0.03);
}

function campfire(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.backdrop = 0.7;
  stage.script.backdropColor = rgb(0.04, 0.025, 0.09);
  const fire: Point = { x: width / 2, y: height * 0.74 };
  const embers = [rgb(0.96, 0.34, 0.08), rgb(1, 0.64, 0.16), rgb(1, 0.88, 0.42)] as const;
  stage.vignette(0.06, embers[0], 0.34, 3.45);

  const starCount = stage.count(28);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: rgb(0.92, 0.95, 1),
        origin: { x: width * stage.unit(), y: height * stage.range(0.04, 0.44) },
        velocity: ZERO,
        delay: stage.range(0, 0.5),
        life: stage.range(2.8, 3.5),
        size: stage.range(0.7, 1.5) * scale,
        twinkle: true,
      }),
    );
  }
  stage.back(
    makeParticle({
      kind: 'glow',
      color: embers[0],
      origin: fire,
      velocity: ZERO,
      delay: 0.04,
      life: 3.45,
      size: 240 * scale,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: rgb(1, 0.22, 0.04),
      origin: { x: fire.x, y: fire.y + 12 * scale },
      velocity: ZERO,
      delay: 0.06,
      life: 3.35,
      size: 95 * scale,
    }),
  );
  const logDark = rgb(0.28, 0.15, 0.08);
  const logWarm = rgb(0.42, 0.22, 0.1);
  stage.stroke(
    [
      { x: fire.x - 56 * scale, y: fire.y + 28 * scale },
      { x: fire.x + 52 * scale, y: fire.y + 4 * scale },
    ],
    logDark,
    0.02,
    3.35,
    13 * scale,
    0,
    false,
    false,
  );
  stage.stroke(
    [
      { x: fire.x - 52 * scale, y: fire.y + 4 * scale },
      { x: fire.x + 56 * scale, y: fire.y + 28 * scale },
    ],
    logWarm,
    0.02,
    3.35,
    12 * scale,
    0,
    false,
    false,
  );
  const flameCount = stage.count(20);
  for (let idx = 0; idx < flameCount; idx++) {
    const isOuter = idx % 2 === 0;
    const flameP = makeParticle({
      kind: 'flame',
      color: isOuter ? embers[0] : embers[1],
      origin: { x: fire.x + stage.range(-32, 32) * scale, y: fire.y - stage.range(4, 18) * scale },
      velocity: { dx: stage.range(-8, 8) * scale, dy: -stage.range(18, 48) * scale },
      drag: 1.3,
      delay: stage.range(0.04, 2.0),
      life: stage.range(0.75, 1.3),
      size: stage.range(18, 34) * scale,
      sway: stage.range(3, 8) * scale,
      swayRate: 5.2,
      phase: stage.range(0, 6.28),
    });
    if (isOuter) stage.front(flameP);
    else stage.light(flameP);
  }
  const smokeCount = stage.count(14);
  for (let i = 0; i < smokeCount; i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(0.46, 0.46, 0.46),
        origin: { x: fire.x + stage.range(-22, 22) * scale, y: fire.y - 44 * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(62, 118) * scale },
        drag: 0.6,
        delay: stage.range(0.15, 1.9),
        life: stage.range(1.4, 2.2),
        size: stage.range(30, 56) * scale,
        sway: stage.range(10, 22) * scale,
        swayRate: 1.6,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(58);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(embers),
        origin: { x: fire.x + stage.range(-38, 38) * scale, y: fire.y - stage.range(4, 34) * scale },
        velocity: { dx: stage.range(-24, 24) * scale, dy: -stage.range(88, 225) * scale },
        drag: 0.9,
        delay: stage.range(0, 2.1),
        life: stage.range(0.95, 1.75),
        size: stage.range(1.6, 3.2) * scale,
        trail: 0.06,
        twinkle: true,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(12, 26) * scale,
          frequency: stage.range(1.8, 3.4),
        },
      }),
    );
  }
  stage.cue('fire', 0.05, 0.66, fire.x, 0.88);
  stage.cue('crackle', 0.14, 0.72, fire.x, 0.98);
  stage.cue('crackle', 1.12, 0.6, fire.x, 1.08);
  stage.cue('breeze', 0.4, 0.24, width / 2, 0.82);
  stage.haptic('flutter', 0.16, 0.18, 0.74, 0.36);
  stage.haptic('flutter', 1.18, 0.16, 0.7, 0.38);
  // Phase 2 materials: layered combustion tongues, black-body cooling embers, billowing smoke.
  assignMaterial(stage.script, ['flame'], 'combustion');
  assignMaterial(stage.script, ['spark'], 'ember', (p) => isWarmEmber(p.color));
  assignMaterial(stage.script, ['smoke'], 'billow');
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
