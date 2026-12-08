import {
  assignMaterial,
  isWarmEmber,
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

function jellyfish(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🪼'];
  stage.script.backdrop = 0.68;
  stage.script.backdropColor = rgb(0.02, 0.05, 0.16);
  const bio = [rgb(0.22, 0.9, 1), rgb(0.66, 0.46, 1), rgb(1, 0.44, 0.82)] as const;
  stage.vignette(0.1, bio[0], 0.26, 3.6);

  const planktonCount = stage.count(26);
  for (let i = 0; i < planktonCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(bio),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.12, 0.94) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(12, 34) * scale },
        delay: stage.range(0.05, 1.8),
        life: stage.range(1.4, 2.4),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }
  const jellyCount = Math.max(6, stage.count(12));
  for (let i = 0; i < jellyCount; i++) {
    const x = width * stage.range(0.1, 0.9);
    const startY = height + stage.range(20, 140) * scale;
    const speed = height * stage.range(0.22, 0.34);
    const delay = stage.range(0, 1.2);
    const life = stage.range(2.6, 3.4);
    const size = stage.range(42, 68) * scale;
    const phase = stage.range(0, 6.28);
    const motion = {
      kind: 'wave' as const,
      amplitude: stage.range(14, 28) * scale,
      frequency: stage.range(1.2, 2.0),
    };
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(bio),
        origin: { x, y: startY },
        velocity: { dx: 0, dy: -speed },
        delay,
        life,
        size: size * 1.5,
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
  const bioWhite: readonly RGBA[] = [...bio, WHITE];
  const bubbleCount = stage.count(44);
  for (let i = 0; i < bubbleCount; i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(bioWhite),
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
  stage.cue('splash', 0.08, 0.42, width / 2, 0.74);
  stage.cue('padSwell', 0.18, 0.44, width / 2, 0.78);
  stage.cue('crystalChoir', 0.65, 0.48, width * 0.42, 1.05);
  stage.cue('crystalChoir', 1.55, 0.42, width * 0.62, 1.25);
  stage.haptic('pulse', 0.42, 0.22, 0.14, 0.36);
  stage.haptic('pulse', 1.22, 0.22, 0.14, 0.36);
  stage.haptic('pulse', 2.02, 0.2, 0.14, 0.36);
}

function tropicalBloom(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🌺'];
  const island = [
    rgb(0.98, 0.24, 0.48),
    rgb(1, 0.58, 0.18),
    rgb(1, 0.78, 0.2),
    rgb(0.16, 0.72, 0.38),
  ] as const;
  stage.vignette(0.1, island[1], 0.14, 3.1);
  stage.back(
    makeParticle({
      kind: 'glow',
      color: island[2],
      origin: { x: width * 0.86, y: height * 0.1 },
      velocity: ZERO,
      delay: 0.04,
      life: 3.2,
      size: 220 * scale,
    }),
  );
  for (let idx = 0; idx < 4; idx++) {
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: -44 * scale, y: height * (0.2 + idx * 0.18) + stage.range(-12, 12) * scale },
        velocity: { dx: width * stage.range(0.36, 0.52), dy: stage.range(-28, 28) * scale },
        delay: idx * 0.26,
        life: stage.range(2.2, 2.75),
        size: stage.range(42, 56) * scale,
        trail: 0,
        spin: stage.range(-1.6, 1.6),
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(16, 28) * scale,
          frequency: stage.range(1.8, 2.8),
        },
      }),
    );
  }
  const petalCount = stage.count(68);
  for (let idx = 0; idx < petalCount; idx++) {
    const isLeaf = idx % 3 === 0;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: isLeaf ? island[3] : stage.pick([island[0], island[1], island[2]]),
        origin: { x: -24 * scale, y: height * stage.range(0.06, 0.88) },
        velocity: { dx: width * stage.range(0.34, 0.62), dy: stage.range(-48, 48) * scale },
        gravity: 44 * scale,
        drag: 0.68,
        delay: stage.range(0, 1.35),
        life: stage.range(2.1, 2.95),
        size: (isLeaf ? stage.range(10, 15.5) : stage.range(9.5, 15.0)) * scale,
        trail: isLeaf ? 4 : 14,
        spin: stage.range(-3.4, 3.4),
        flip: stage.range(0.9, 2.2),
        sway: stage.range(10, 22) * scale,
        swayRate: stage.range(1.8, 3.2),
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(12, 26) * scale,
          frequency: stage.range(1.8, 3.2),
        },
      }),
    );
  }
  const pollenCount = stage.count(18);
  for (let i = 0; i < pollenCount; i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: island[2],
        origin: { x: width * stage.range(0.1, 0.92), y: height * stage.range(0.12, 0.84) },
        velocity: { dx: stage.range(16, 42) * scale, dy: -stage.range(10, 28) * scale },
        delay: stage.range(0.15, 2.1),
        life: stage.range(0.65, 1.1),
        size: stage.range(3.5, 6.2) * scale,
        spin: stage.range(-1.5, 1.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('breeze', 0.04, 0.48, width * 0.25, 1.12);
  stage.cue('flutter', 0.24, 0.36, width * 0.5, 1.06);
  stage.motif(
    [
      [0.24, 1.782, 0.4],
      [0.58, 2.245, 0.44],
      [0.94, 2.67, 0.46],
      [1.36, 2.245, 0.4],
    ],
    'windChime',
  );
  stage.haptic('flutter', 0.18, 0.16, 0.42, 0.32);
}

function springSprout(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🌱', '🌷'];
  const spring = [
    rgb(0.24, 0.84, 0.42),
    rgb(0.62, 0.94, 0.44),
    rgb(1, 0.58, 0.74),
    rgb(1, 0.88, 0.36),
  ] as const;
  const bloom = 0.75;

  const dropCount = stage.count(48);
  for (let i = 0; i < dropCount; i++) {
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
      color: spring[3],
      origin: { x: width / 2, y: -12 * scale },
      velocity: ZERO,
      delay: bloom,
      life: 2.6,
      size: height * 0.92,
      trail: 0.45,
      spin: 0.03,
      phase: Math.PI / 2,
    }),
  );
  stage.vignette(bloom, spring[0], 0.18, 2.5);
  const sproutCount = Math.max(7, stage.count(13));
  for (let index = 0; index < sproutCount; index++) {
    const x =
      width * (0.1 + 0.8 * (index / Math.max(6, sproutCount - 1))) + stage.range(-14, 14) * scale;
    const targetY = height * stage.range(0.58, 0.84);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x, y: height + 36 * scale },
        velocity: ZERO,
        delay: bloom + stage.range(0, 0.55),
        life: stage.range(2.0, 2.7),
        size: stage.range(40, 62) * scale,
        trail: stage.chance(0.6) ? 0 : 1,
        sway: stage.range(5, 12) * scale,
        swayRate: 2.0,
        phase: stage.range(0, 6.28),
        motion: { kind: 'spring', target: { x, y: targetY }, stiffness: 6.2, damping: 3.4 },
      }),
    );
  }
  const starCount = stage.count(18);
  for (let i = 0; i < starCount; i++) {
    stage.light(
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
  const dewCount = stage.count(14);
  for (let i = 0; i < dewCount; i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick([spring[0], spring[3]]),
        origin: { x: width * stage.range(0.12, 0.88), y: height * stage.range(0.42, 0.86) },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -stage.range(18, 46) * scale },
        delay: bloom + stage.range(0.15, 1.5),
        life: stage.range(0.75, 1.2),
        size: stage.range(4, 7.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('rain', 0.04, 0.5, width / 2, 1.08);
  stage.cue('splash', 0.52, 0.42, width / 2, 1.25);
  stage.motif(
    [
      [bloom, 1.189, 0.46],
      [bloom + 0.18, 1.498, 0.5],
      [bloom + 0.36, 1.782, 0.54],
      [bloom + 0.56, 2.378, 0.58],
    ],
    'harp',
    width / 2,
  );
  stage.cue('windChime', bloom + 0.45, 0.5, width / 2, 1.24);
  stage.haptic('flutter', 0.08, 0.2, 0.78, 0.48);
  stage.haptic('pulse', bloom, 0.42, 0.45, 0.34);
}

function volcano(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🌋'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.12, 0.03, 0.02);
  const vent: Point = { x: width / 2, y: height * 0.76 };
  const lava = [rgb(1, 0.24, 0.08), rgb(1, 0.56, 0.1), rgb(1, 0.88, 0.28)] as const;
  const erupt = 0.4;

  stage.vignette(0.05, lava[0], 0.38, 3.0);
  stage.shake(0.05, 3.5, erupt - 0.05, 22);
  stage.haptic('swell', 0.05, 0.62, 0.2, erupt - 0.06);

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: vent.x, y: vent.y + 10 * scale },
      velocity: ZERO,
      delay: 0,
      life: 2.9,
      size: 112 * scale,
      trail: 0,
      beats: [erupt, erupt + 0.52],
    }),
  );
  stage.flash(erupt, lava[1], 0.4, 0.32);
  stage.shake(erupt, 16, 0.6, 28);
  stage.shake(erupt + 0.62, 9, 0.4, 24);
  const flameCount = stage.count(20);
  for (let i = 0; i < flameCount; i++) {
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
        size: stage.range(18, 32) * scale,
        sway: stage.range(4, 10) * scale,
        swayRate: 5,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const smokeCount = stage.count(28);
  for (let i = 0; i < smokeCount; i++) {
    const ash = stage.range(0.28, 0.48);
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(ash, ash, ash),
        origin: { x: vent.x + stage.range(-30, 30) * scale, y: vent.y - 30 * scale },
        velocity: { dx: stage.range(-90, 90) * scale, dy: -stage.range(130, 290) * scale },
        drag: 1.1,
        delay: erupt + stage.range(0, 0.6),
        life: stage.range(1.5, 2.4),
        size: stage.range(48, 92) * scale,
      }),
    );
  }
  const sparkCount = stage.count(78);
  for (let i = 0; i < sparkCount; i++) {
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
  const bombCount = stage.count(18);
  const bombColors = [lava[0], lava[1], rgb(0.24, 0.14, 0.12)] as const;
  for (let i = 0; i < bombCount; i++) {
    const angle = stage.range(-2.18, -0.96);
    const speed = stage.range(240, 560) * scale;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(bombColors),
        origin: { x: vent.x + stage.range(-16, 16) * scale, y: vent.y - 28 * scale },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.78,
        drag: 0.55,
        delay: erupt + stage.range(0, 0.48),
        life: stage.range(1.1, 1.85),
        size: stage.range(5.5, 9.5) * scale,
        trail: 1,
        spin: stage.range(-6, 6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('roar', erupt - 0.04, 0.92, vent.x, 0.72);
  stage.cue('bassDrop', erupt, 1.0, vent.x, 0.68);
  stage.cue('fire', erupt + 0.1, 0.85, vent.x, 0.9);
  stage.cue('thunder', erupt + 0.32, 0.78, vent.x, 0.88);
  stage.haptic('thud', erupt, 1.0, 0.35, 0.32);
  stage.haptic('thud', erupt + 0.62, 0.68, 0.28, 0.24);
  // Phase 2 materials: layered combustion tongues and black-body cooling embers. (Billowing ash was rejected here: the
  // eruption's huge puffs are fill-rate bound and five lobes doubled p95 frame time for a marginal visual gain.)
  assignMaterial(stage.script, ['flame'], 'combustion');
  assignMaterial(stage.script, ['spark'], 'ember', (p) => isWarmEmber(p.color));
  // The aftershock (shake + thud at erupt + 0.62) needs its own low rumble, or the hand feels a hit the ear never hears.
  stage.cue('bassDrop', erupt + 0.62, 0.52, vent.x, 0.78);
}

// MARK: - Magic (4)

function portal(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.66;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.14);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const rift = [rgb(0.56, 0.28, 1), rgb(0.2, 0.86, 1), rgb(0.96, 0.36, 0.88), WHITE] as const;
  const open = 0.95;
  stage.vignette(0.08, rift[0], 0.32, 3.1);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: rift[0],
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.0,
      size: 195 * scale,
    }),
  );
  for (let ring = 0; ring < 4; ring++) {
    stage.light(
      makeParticle({
        kind: 'hex',
        color: rift[ring % 3]!,
        origin: center,
        velocity: ZERO,
        delay: 0.06 + ring * 0.12,
        life: 2.7,
        size: (46 + ring * 26) * scale,
        spin: ring % 2 === 0 ? 1.8 : -1.6,
        phase: ring * 0.5,
      }),
    );
  }
  for (let arm = 0; arm < 2; arm++) {
    const pts: Point[] = [];
    for (let step = 0; step <= 22; step++) {
      const u = step / 22;
      const a = arm * Math.PI + u * 4.5 * Math.PI;
      const r = (1 - u) * 145 * scale + 12 * scale;
      pts.push({ x: center.x + Math.cos(a) * r, y: center.y + Math.sin(a) * r });
    }
    stage.stroke(pts, rift[arm]!, 0.05, 1.8, 3.6 * scale, 0.42, true, true);
  }
  const shardCount = stage.count(18);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(80, 195) * scale;
    const life = stage.range(0.6, 1.0);
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(rift),
        origin: { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius },
        velocity: ZERO,
        delay: stage.range(0, open * 0.85),
        life,
        size: stage.range(6, 11) * scale,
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
  const sparkCount = stage.count(56);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(90, 210) * scale;
    const life = stage.range(0.55, 0.95);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(rift),
        origin: { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius },
        velocity: ZERO,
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
  stage.flash(open, rift[1], 0.36, 0.24);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: rift[1],
      origin: center,
      velocity: ZERO,
      delay: open,
      life: 0.38,
      size: 195 * scale,
    }),
  );

  stage.cue('vortex', 0.06, 0.82, center.x, 1.08);
  stage.cue('zap', open, 0.88, center.x, 1.24);
  stage.cue('crystalChoir', open + 0.1, 0.56, center.x, 1.32);
  stage.haptic('swell', 0.08, 0.56, 0.45, open - 0.1);
  stage.haptic('thud', open, 0.9, 0.86, 0.16);
}

function phoenix(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.64;
  stage.script.backdropColor = rgb(0.12, 0.03, 0.03);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const flame = [rgb(1, 0.3, 0.1), rgb(1, 0.62, 0.12), rgb(1, 0.9, 0.36), WHITE] as const;
  const rise = 0.55;
  stage.vignette(0.1, flame[0], 0.34, 3.0);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: flame[1],
      origin: center,
      velocity: ZERO,
      delay: 0.12,
      life: 2.9,
      size: 220 * scale,
    }),
  );
  for (const side of [-1.0, 1.0]) {
    for (let tier = 0; tier < 3; tier++) {
      const wingPts: Point[] = [];
      const spanX = (135.0 + tier * 28.0) * scale;
      const liftY = (78.0 - tier * 24.0) * scale;
      for (let step = 0; step <= 14; step++) {
        const u = step / 14;
        wingPts.push({
          x: center.x + side * spanX * u,
          y: center.y + 18 * scale - Math.sin(u * Math.PI * 0.78) * liftY + tier * 14 * scale * u,
        });
      }
      const c = flame[tier]!;
      stage.stroke(wingPts, c, rise - 0.12 + tier * 0.08, 2.35, (5.2 - tier * 0.9) * scale, 0, true, true);
      stage.stroke(wingPts, { ...c, a: 0.85 }, rise - 0.12 + tier * 0.08, 2.35, (4.2 - tier * 0.7) * scale, 0, false, false);
    }
  }
  const spinePts: Point[] = [];
  for (let step = 0; step <= 12; step++) {
    const u = step / 12;
    spinePts.push({
      x: center.x + Math.sin(u * Math.PI * 2) * 10 * scale,
      y: height * 0.84 - u * height * 0.52,
    });
  }
  stage.stroke(spinePts, flame[2], 0.04, 1.85, 4.5 * scale, 0.48, true, true);
  stage.flash(rise, flame[1], 0.36, 0.28);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: flame[1],
      origin: center,
      velocity: ZERO,
      delay: rise,
      life: 0.42,
      size: 205 * scale,
    }),
  );
  stage.shake(rise, 10, 0.38, 28);

  const featherCount = stage.count(28);
  for (let i = 0; i < featherCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(95, 250) * scale;
    stage.front(
      makeParticle({
        kind: 'butterfly',
        color: stage.pick([flame[0], flame[1], flame[2]]),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 65 * scale },
        drag: 1.2,
        delay: rise + stage.range(0, 0.45),
        life: stage.range(1.4, 2.2),
        size: stage.range(16, 26) * scale,
        trail: 2,
        spin: stage.range(-0.4, 0.4),
        flip: stage.range(4.5, 7.5),
        swayRate: 2.4,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const flameCount = stage.count(18);
  for (let i = 0; i < flameCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(90, 250) * scale;
    stage.light(
      makeParticle({
        kind: 'flame',
        color: stage.pick(flame),
        origin: {
          x: center.x + stage.range(-35, 35) * scale,
          y: center.y + stage.range(-10, 45) * scale,
        },
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 75 * scale },
        drag: 1.4,
        delay: rise + stage.range(0, 0.4),
        life: stage.range(0.75, 1.3),
        size: stage.range(16, 28) * scale,
        sway: stage.range(4, 10) * scale,
        swayRate: 5,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(64);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(100, 360) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(flame),
        origin: {
          x: center.x + stage.range(-40, 40) * scale,
          y: center.y + stage.range(-20, 60) * scale,
        },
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
  stage.cue('launch', 0.05, 0.72, center.x, 0.92);
  stage.cue('roar', rise - 0.04, 0.88, center.x, 1.08);
  stage.cue('fire', rise + 0.04, 0.8, center.x, 1.12);
  stage.cue('gong', rise + 0.06, 0.88, center.x, 0.92);
  stage.cue('crystalChoir', rise + 0.45, 0.5, center.x, 1.18);
  stage.haptic('swell', 0.06, 0.54, 0.4, rise - 0.06);
  stage.haptic('thud', rise, 0.94, 0.55, 0.24);
}

function timeWarp(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['⏳'];
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.04, 0.05, 0.14);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const chrono = [rgb(1, 0.84, 0.36), rgb(0.72, 0.88, 1), WHITE] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: chrono[0],
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.1,
      size: 165 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.05,
      size: 108 * scale,
      trail: 0,
      spin: 1.05,
      beats: [0.4, 1.2, 2.0],
    }),
  );
  for (const dir of [-1.0, 1.0]) {
    const pts: Point[] = [];
    const rad = (dir < 0 ? 112.0 : 148.0) * scale;
    for (let step = 0; step <= 20; step++) {
      const u = step / 20;
      const a = -Math.PI / 2 + dir * u * 2.0 * Math.PI;
      pts.push({ x: center.x + Math.cos(a) * rad, y: center.y + Math.sin(a) * rad });
    }
    stage.stroke(
      pts,
      dir < 0 ? chrono[1] : chrono[0],
      dir < 0 ? 0.22 : 1.05,
      1.45,
      3.2 * scale,
      0.45,
      true,
      true,
    );
  }
  const handAngles = [-0.95, 0.42, -2.25, 1.85];
  for (let idx = 0; idx < handAngles.length; idx++) {
    const handAngle = handAngles[idx]!;
    const len = (idx % 2 === 0 ? 78.0 : 114.0) * scale;
    stage.stroke(
      [center, { x: center.x + Math.cos(handAngle) * len, y: center.y + Math.sin(handAngle) * len }],
      idx % 2 === 0 ? chrono[0] : chrono[1],
      0.16 + idx * 0.42,
      1.05,
      (idx % 2 === 0 ? 3.8 : 2.6) * scale,
      0,
      true,
      true,
    );
  }
  const orbitCount = stage.count(30);
  for (let i = 0; i < orbitCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const radius = stage.range(70, 155) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: chrono[1],
        origin: { x: center.x + Math.cos(angle) * radius, y: center.y + Math.sin(angle) * radius },
        velocity: ZERO,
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
  const sandCount = stage.count(44);
  for (let i = 0; i < sandCount; i++) {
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
  stage.cue('bell', 0.35, 0.72, center.x, 1.22);
  stage.cue('vortex', 0.92, 0.68, center.x, 1.28);
  stage.cue('bell', 1.75, 0.64, center.x, 0.84);
  stage.cue('crystalChoir', 1.98, 0.42, center.x, 1.1);
  for (const tick of [0.16, 0.46, 0.76]) {
    stage.haptic('tap', tick, 0.32, 0.94, 0.025);
  }
  stage.haptic('swell', 0.92, 0.48, 0.35, 0.78);
  stage.haptic('tap', 1.75, 0.46, 0.8, 0.05);
}

function glitchRain(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['👾'];
  stage.script.backdrop = 0.7;
  stage.script.backdropColor = rgb(0.01, 0.06, 0.04);
  const center: Point = { x: width / 2, y: height * 0.45 };
  const matrix = [rgb(0.14, 0.96, 0.46), rgb(0.42, 1, 0.68), rgb(0.22, 0.92, 1)] as const;
  stage.vignette(0.08, matrix[0], 0.28, 2.9);

  const dropCount = stage.count(74);
  for (let i = 0; i < dropCount; i++) {
    const col = Math.floor(stage.range(0, 12)) / 12;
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
  const pixelCount = stage.count(30);
  for (let i = 0; i < pixelCount; i++) {
    const col = Math.floor(stage.range(0, 12)) / 12;
    const x = width * (0.06 + col * 0.88);
    stage.light(
      makeParticle({
        kind: 'pixel',
        color: stage.pick(matrix),
        origin: { x, y: height * stage.range(0.08, 0.9) },
        velocity: { dx: 0, dy: 45 * scale },
        delay: stage.range(0.05, 2.1),
        life: stage.range(0.35, 0.75),
        size: stage.range(6, 12) * scale,
        trail: 0,
        twinkle: true,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: 0.25,
      life: 2.35,
      size: 98 * scale,
      trail: 0,
      sway: 14 * scale,
      swayRate: 20,
      beats: [0.5, 1.3],
    }),
  );
  const tearTimes = [0.45, 0.85, 1.25];
  for (let idx = 0; idx < tearTimes.length; idx++) {
    const y = height * (0.28 + idx * 0.2);
    stage.stroke(
      [
        { x: 0, y },
        { x: width, y },
      ],
      matrix[idx % matrix.length]!,
      tearTimes[idx]!,
      0.18,
      2.8 * scale,
      0,
      true,
      true,
    );
  }
  stage.flash(0.45, matrix[2], 0.22, 0.12);
  stage.flash(1.25, matrix[0], 0.22, 0.12);
  stage.shake(0.45, 5.5, 0.16, 40);
  stage.shake(1.25, 5.5, 0.16, 40);
  stage.cue('glitch', 0.12, 0.78, width * 0.35, 1.0);
  // The zap is the accent of the 0.45 s glitch hit (flash, shake, tap); at 0.55 it trailed the picture by 100 ms.
  stage.cue('zap', 0.45, 0.66, width / 2, 0.88);
  stage.cue('glitch', 1.25, 0.74, width * 0.65, 1.35);
  stage.haptic('flutter', 0.12, 0.45, 0.98, 0.28);
  stage.haptic('tap', 0.45, 0.65, 0.98, 0.03);
  stage.haptic('flutter', 1.25, 0.48, 0.98, 0.32);
}

// MARK: - Support (4)

function fistBump(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🤜', '🤛', '👊'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const hit = 0.44;
  const energy = [rgb(1, 0.76, 0.18), rgb(1, 0.46, 0.2), rgb(0.28, 0.82, 1), WHITE] as const;
  stage.vignette(hit - 0.04, energy[1], 0.28, 1.9);

  stage.cue('swoosh', 0.04, 0.72, width * 0.2, 1.05);
  stage.cue('swoosh', 0.06, 0.72, width * 0.8, 1.15);
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: -50 * scale, y: center.y },
      velocity: ZERO,
      delay: 0,
      life: hit + 0.08,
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
      velocity: ZERO,
      delay: 0,
      life: hit + 0.08,
      size: 92 * scale,
      trail: 1,
      motion: { kind: 'homing', target: { x: center.x + 24 * scale, y: center.y }, arcHeight: 16 * scale },
    }),
  );
  stage.front(
    makeParticle({
      kind: 'burst',
      color: energy[0],
      origin: center,
      velocity: ZERO,
      delay: hit,
      life: 0.68,
      size: 180 * scale,
      spin: 0.3,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: energy[0],
      origin: center,
      velocity: ZERO,
      delay: hit,
      life: 0.72,
      size: 245 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: energy[2],
      origin: center,
      velocity: ZERO,
      delay: hit + 0.1,
      life: 0.72,
      size: 295 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: center,
      velocity: ZERO,
      delay: hit + 0.04,
      life: 1.95,
      size: 112 * scale,
      trail: 2,
      beats: [0.04],
    }),
  );
  stage.flash(hit, energy[0], 0.36, 0.22);
  stage.shake(hit, 14, 0.38, 32);
  const sparkCount = stage.count(52);
  for (let i = 0; i < sparkCount; i++) {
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
  const shardCount = stage.count(16);
  for (let i = 0; i < shardCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(150, 360) * scale;
    stage.front(
      makeParticle({
        kind: 'shard',
        color: stage.pick([energy[0], energy[1]]),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 2.2,
        delay: hit + stage.range(0, 0.06),
        life: stage.range(0.55, 0.95),
        size: stage.range(6, 11) * scale,
        spin: stage.range(-6, 6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('bassDrop', hit, 0.96, center.x, 0.98);
  stage.cue('clap', hit + 0.03, 0.88, center.x, 0.92);
  stage.haptic('swell', 0.06, 0.35, 0.5, hit - 0.08);
  stage.haptic('thud', hit, 0.98, 0.72, 0.2);
}

function rocketLaunch(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🚀'];
  stage.script.backdrop = 0.6;
  stage.script.backdropColor = rgb(0.03, 0.04, 0.14);
  const pad: Point = { x: width * 0.22, y: height * 0.84 };
  const apex: Point = { x: width * 0.78, y: height * 0.2 };
  const liftoff = 0.2;
  const flight = 1.25;
  const exhaust = [rgb(1, 0.64, 0.16), rgb(1, 0.32, 0.18), rgb(0.38, 0.86, 1), WHITE] as const;

  stage.shake(0.05, 9.5, 0.62, 26);
  stage.haptic('swell', 0.04, 0.76, 0.32, 0.65);
  const flameCount = stage.count(16);
  for (let i = 0; i < flameCount; i++) {
    stage.light(
      makeParticle({
        kind: 'flame',
        color: stage.pick([exhaust[0], exhaust[1]]),
        origin: { x: pad.x + stage.range(-22, 22) * scale, y: pad.y + stage.range(-8, 18) * scale },
        velocity: { dx: stage.range(-60, 40) * scale, dy: stage.range(20, 80) * scale },
        drag: 1.8,
        delay: stage.range(0, 0.52),
        life: stage.range(0.45, 0.85),
        size: stage.range(16, 28) * scale,
        sway: 4 * scale,
        swayRate: 6,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const smokeCount = stage.count(24);
  for (let i = 0; i < smokeCount; i++) {
    const shade = stage.range(0.65, 0.9);
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(shade, shade, shade),
        origin: { x: pad.x + stage.range(-35, 35) * scale, y: pad.y + stage.range(-10, 25) * scale },
        velocity: { dx: stage.range(-70, 70) * scale, dy: stage.range(-20, 40) * scale },
        drag: 1.4,
        delay: stage.range(0, 0.62),
        life: stage.range(1.3, 2.1),
        size: stage.range(42, 80) * scale,
      }),
    );
  }
  const padCloudCount = stage.count(12);
  for (let i = 0; i < padCloudCount; i++) {
    stage.front(
      makeParticle({
        kind: 'smoke',
        color: rgb(0.88, 0.88, 0.88, 0.62),
        origin: { x: pad.x + stage.range(-28, 28) * scale, y: pad.y + stage.range(0, 22) * scale },
        velocity: { dx: stage.range(-85, 85) * scale, dy: stage.range(-15, 25) * scale },
        drag: 1.5,
        delay: stage.range(0.02, 0.45),
        life: stage.range(1.1, 1.7),
        size: stage.range(36, 68) * scale,
      }),
    );
  }
  const c1: Point = { x: width * 0.26, y: height * 0.48 };
  const c2: Point = { x: width * 0.54, y: height * 0.28 };
  const trajectory = { kind: 'bezier' as const, control1: c1, control2: c2, target: apex };
  const exhaustPts: Point[] = [];
  for (let step = 0; step <= 18; step++) {
    const t = step / 18;
    const mt = 1 - t;
    exhaustPts.push({
      x: mt * mt * mt * pad.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * apex.x,
      y: mt * mt * mt * pad.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * apex.y,
    });
  }
  stage.stroke(exhaustPts, exhaust[0], liftoff, flight + 0.5, 5.0 * scale, 0.42, true, true);
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: pad,
      velocity: ZERO,
      delay: liftoff,
      life: flight,
      size: 84 * scale,
      trail: 0,
      phase: Math.PI * 0.25,
      motion: trajectory,
      orientToPath: true,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'comet',
      color: exhaust[0],
      origin: pad,
      velocity: ZERO,
      delay: liftoff + 0.03,
      life: flight,
      size: 6 * scale,
      trail: 0.22,
      motion: trajectory,
    }),
  );

  const burstAt = liftoff + flight;
  stage.flash(burstAt, exhaust[2], 0.34, 0.28);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: exhaust[2],
      origin: apex,
      velocity: ZERO,
      delay: burstAt,
      life: 0.42,
      size: 185 * scale,
    }),
  );
  const sparkCount = stage.count(60);
  for (let i = 0; i < sparkCount; i++) {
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
        delay: burstAt + stage.range(0, 0.1),
        life: stage.range(0.9, 1.6),
        size: stage.range(2, 4) * scale,
        trail: 0.06,
        twinkle: true,
      }),
    );
  }
  stage.cue('roar', 0.04, 0.74, pad.x, 0.82);
  stage.cue('launch', liftoff, 0.9, pad.x, 1.0);
  stage.cue('whistle', liftoff + 0.32, 0.62, width * 0.5, 1.08);
  stage.cue('boom', burstAt, 0.9, apex.x, 1.02);
  stage.cue('crystalChoir', burstAt + 0.14, 0.52, apex.x, 1.24);
  stage.haptic('thud', burstAt, 0.88, 0.65, 0.18);
}

function warmBowl(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🍜'];
  const center: Point = { x: width / 2, y: height * 0.54 };
  const cozy = [rgb(1, 0.72, 0.32), rgb(0.24, 0.68, 0.32), rgb(0.96, 0.76, 0.44)] as const;
  stage.vignette(0.1, cozy[0], 0.22, 3.3);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: cozy[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 3.2,
      size: 195 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: WHITE,
      origin: { x: center.x, y: center.y + 34 * scale },
      velocity: ZERO,
      delay: 0.04,
      life: 3.15,
      size: 112 * scale,
      trail: 0,
      beats: [0.45, 1.4],
      motion: { kind: 'spring', target: center, stiffness: 5.2, damping: 3.6 },
    }),
  );
  for (const side of [-1.0, 1.0]) {
    const pts: Point[] = [];
    for (let step = 0; step <= 16; step++) {
      const u = step / 16;
      pts.push({
        x: center.x + side * (22 + u * 64) * scale + Math.sin(u * 6.5) * 14 * scale,
        y: center.y - 34 * scale - u * height * 0.28,
      });
    }
    stage.stroke(pts, cozy[2], 0.18 + (side > 0 ? 0.26 : 0), 2.35, 2.4 * scale, 0.48, false, false);
  }
  const steamCount = stage.count(30);
  for (let i = 0; i < steamCount; i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: rgb(1, 0.97, 0.9),
        origin: { x: center.x + stage.range(-36, 36) * scale, y: center.y - 34 * scale },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(65, 135) * scale },
        drag: 0.5,
        delay: stage.range(0.1, 1.6),
        life: stage.range(1.3, 2.0),
        size: stage.range(24, 48) * scale,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(12, 24) * scale,
          frequency: stage.range(1.8, 3.0),
        },
      }),
    );
  }
  const herbCount = stage.count(18);
  for (let i = 0; i < herbCount; i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick([cozy[0], cozy[1]]),
        origin: {
          x: center.x + stage.range(-58, 58) * scale,
          y: center.y - stage.range(24, 58) * scale,
        },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(42, 95) * scale },
        drag: 0.85,
        delay: stage.range(0.22, 1.85),
        life: stage.range(1.1, 1.8),
        size: stage.range(5, 8.5) * scale,
        trail: 4,
        spin: stage.range(-2.5, 2.5),
        sway: stage.range(6, 14) * scale,
        swayRate: stage.range(1.8, 3.0),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('steamHiss', 0.14, 0.36, center.x, 0.76);
  stage.cue('squeeze', 0.22, 0.52, center.x, 0.92);
  stage.motif(
    [
      [0.34, 0.667, 0.44],
      [0.64, 0.749, 0.46],
      [0.94, 0.891, 0.48],
      [1.26, 1.0, 0.5],
      [1.6, 1.122, 0.52],
      [1.98, 1.335, 0.5],
    ],
    'harp',
    center.x,
  );
  stage.haptic('pulse', 0.45, 0.28, 0.14, 0.48);
  stage.haptic('pulse', 1.4, 0.24, 0.14, 0.48);
}

function goldStar(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.backdrop = 0.4;
  stage.script.backdropColor = rgb(0.06, 0.05, 0.14);
  const center: Point = { x: width / 2, y: height * 0.45 };
  const stamp = 0.34;
  const gold = [rgb(1, 0.84, 0.18), rgb(1, 0.94, 0.58), WHITE] as const;
  stage.vignette(stamp, gold[0], 0.22, 2.6);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: stamp - 0.04,
      life: 2.6,
      size: 190 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'confetti',
      color: gold[0],
      origin: { x: center.x, y: center.y - 72 * scale },
      velocity: ZERO,
      delay: 0.04,
      life: 2.85,
      size: 62 * scale,
      trail: 13,
      spin: 0.14,
      beats: [stamp, stamp + 0.52],
      motion: { kind: 'spring', target: center, stiffness: 7.8, damping: 3.8 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: gold[0],
      origin: center,
      velocity: ZERO,
      delay: stamp,
      life: 0.36,
      size: 175 * scale,
    }),
  );
  const shardCount = stage.count(18);
  for (let i = 0; i < shardCount; i++) {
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
        size: stage.range(6, 11) * scale,
        spin: stage.range(-6, 6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const starCount = stage.count(28);
  for (let i = 0; i < starCount; i++) {
    const angle = stage.range(0, 2 * Math.PI);
    const speed = stage.range(110, 340) * scale;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick([gold[0], gold[1]]),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.85,
        delay: stamp + stage.range(0, 0.2),
        life: stage.range(0.9, 1.6),
        size: stage.range(8, 14) * scale,
        trail: 13,
        spin: stage.range(-4, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.cue('cameraSnap', stamp, 0.78, center.x, 1.15);
  stage.cue('sparklePing', stamp + 0.04, 0.85, center.x, 1.38);
  stage.motif(
    [
      [stamp + 0.12, 1.498, 0.54],
      [stamp + 0.24, 1.888, 0.58],
      [stamp + 0.36, 2.245, 0.62],
      [stamp + 0.5, 2.996, 0.68],
    ],
    'bell',
    center.x,
  );
  stage.haptic('thud', stamp, 0.84, 0.86, 0.1);
  stage.haptic('tap', stamp + 0.5, 0.42, 0.96, 0.03);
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
