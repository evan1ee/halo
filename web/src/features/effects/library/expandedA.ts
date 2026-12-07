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

const COLOR_ORANGE = rgb(1, 0.58, 0);
const COLOR_RED = rgb(1, 0.23, 0.19);
const COLOR_PINK = rgb(1, 0.18, 0.33);
const COLOR_YELLOW = rgb(1, 0.8, 0);
const COLOR_GREEN = rgb(0.2, 0.78, 0.35);
const COLOR_CYAN = rgb(0.2, 0.68, 0.9);

function withAlpha(color: RGBA, a: number): RGBA {
  return { ...color, a };
}

// MARK: - Celebrate (4)

/** `birthday_cake`: a warm glowing cake rises into view with flickering candle sparks, then blows out in a celebratory burst. */
function birthdayCake(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🎂', '🕯️'];
  stage.script.backdrop = 0.34;
  stage.script.backdropColor = rgb(0.08, 0.04, 0.14);
  const center: Point = { x: width / 2, y: height * 0.48 };
  const warm = [
    rgb(1, 0.85, 0.35),
    rgb(1, 0.52, 0.28),
    rgb(1, 0.45, 0.68),
    rgb(0.42, 0.86, 1),
  ] as const;
  const blowOut = 1.65;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: warm[0],
      origin: { x: center.x, y: center.y - 26 * scale },
      velocity: ZERO,
      delay: 0.1,
      life: 2.0,
      size: 150 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: { x: center.x, y: center.y + 80 * scale },
      velocity: { dx: 0, dy: -80 * scale * 3.5 },
      drag: 3.5,
      delay: 0,
      life: 3.1,
      size: 112 * scale,
      trail: 0,
      beats: [0.35, blowOut],
    }),
  );

  // Flickering candle embers above the cake.
  const emberPalette = [warm[0], warm[1], white()] as const;
  for (let i = 0; i < stage.count(38); i++) {
    const x = center.x + stage.range(-36, 36) * scale;
    const y = center.y - stage.range(38, 62) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(emberPalette),
        origin: { x, y },
        velocity: { dx: stage.range(-18, 18) * scale, dy: -stage.range(30, 85) * scale },
        drag: 1.4,
        delay: stage.range(0.2, blowOut - 0.15),
        life: stage.range(0.4, 0.85),
        size: stage.range(1.6, 3.0) * scale,
        twinkle: true,
      }),
    );
  }

  // Blow-out puff of smoke + celebratory sparkles & confetti.
  stage.light(
    makeParticle({
      kind: 'flash',
      color: warm[0],
      origin: center,
      velocity: ZERO,
      delay: blowOut,
      life: 0.35,
      size: 140 * scale,
    }),
  );
  for (let i = 0; i < stage.count(18); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(1, 0.65),
        origin: { x: center.x + stage.range(-30, 30) * scale, y: center.y - 44 * scale },
        velocity: { dx: stage.range(-45, 45) * scale, dy: -stage.range(40, 100) * scale },
        drag: 1.5,
        delay: blowOut + stage.range(0, 0.2),
        life: stage.range(0.9, 1.4),
        size: stage.range(22, 44) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(72); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(110, 340) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 90 * scale },
      blowOut + stage.range(0, 0.16),
      warm,
      height * 0.45,
      1.7,
    );
  }
  for (let i = 0; i < stage.count(20); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.15, 0.7) },
        velocity: ZERO,
        delay: blowOut + stage.range(0, 1.0),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('shimmer', 0.2, 0.45, center.x);
  stage.cue('pop', blowOut, 0.9, center.x);
  stage.cue('chime', blowOut + 0.15, 0.65, center.x);
}

/** `sky_lanterns`: dusk settles as warm glowing lanterns float lazily up through amber embers. */
function skyLanterns(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🏮'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.04, 0.04, 0.12);
  const amber = [
    rgb(1, 0.72, 0.25),
    rgb(1, 0.54, 0.18),
    rgb(1, 0.88, 0.52),
  ] as const;

  const lanternCount = Math.max(8, stage.count(18));
  for (let index = 0; index < lanternCount; index++) {
    const x = width * stage.range(0.08, 0.92);
    const startY = height + stage.range(20, 140) * scale;
    const speed = height * stage.range(0.22, 0.34);
    const delay = stage.range(0, 1.35);
    const life = stage.range(2.8, 3.5);
    const size = stage.range(34, 62) * scale;
    const sway = stage.range(10, 24) * scale;
    const swayRate = stage.range(1.0, 2.0);
    const phase = stage.range(0, 6.28);
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(amber),
        origin: { x, y: startY },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -speed },
        delay,
        life,
        size: size * 1.5,
        sway,
        swayRate,
        phase,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_ORANGE,
        origin: { x, y: startY },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -speed },
        delay,
        life,
        size,
        trail: 0,
        sway,
        swayRate,
        phase,
      }),
    );
    if (index % 2 === 0) {
      stage.light(
        makeParticle({
          kind: 'spark',
          color: amber[2],
          origin: { x, y: startY + size * 0.4 },
          velocity: { dx: stage.range(-14, 14) * scale, dy: -speed * 0.85 },
          delay: delay + 0.1,
          life: life * 0.85,
          size: stage.range(1.2, 2.2) * scale,
          twinkle: true,
        }),
      );
    }
  }
  for (let i = 0; i < stage.count(55); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(amber),
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 1.0) },
        velocity: { dx: stage.range(-8, 8) * scale, dy: -stage.range(20, 60) * scale },
        delay: stage.range(0, 1.8),
        life: stage.range(1.6, 2.6),
        size: stage.range(1.0, 2.2) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('breeze', 0.05, 0.4, width / 2);
  stage.cue('lullaby', 0.3, 0.48, width * 0.4);
  stage.cue('shimmer', 1.5, 0.42, width * 0.65);
}

/** `red_envelopes`: lucky red packets tumble down amid golden coins and festive sparks. */
function redEnvelopes(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🧧', '🪙'];
  stage.script.backdrop = 0.28;
  stage.script.backdropColor = rgb(0.14, 0.02, 0.02);
  const festive = [
    rgb(0.92, 0.15, 0.15),
    rgb(1, 0.8, 0.22),
    rgb(1, 0.45, 0.16),
    rgb(1, 0.92, 0.55),
  ] as const;

  const packetCount = Math.max(8, stage.count(18));
  for (let i = 0; i < packetCount; i++) {
    const isPacket = stage.chance(0.7);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_RED,
        origin: { x: width * stage.range(0.06, 0.94), y: -stage.range(20, 120) * scale },
        velocity: { dx: stage.range(-30, 30) * scale, dy: height * stage.range(0.28, 0.46) },
        gravity: height * 0.12,
        delay: stage.range(0, 1.5),
        life: stage.range(2.2, 2.9),
        size: stage.range(isPacket ? 42 : 28, isPacket ? 64 : 40) * scale,
        trail: isPacket ? 0 : 1,
        spin: stage.range(-2.2, 2.2),
        sway: stage.range(12, 28) * scale,
        swayRate: stage.range(2.0, 4.0),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(85); i++) {
    const origin: Point = {
      x: width * stage.range(0.1, 0.9),
      y: height * stage.range(-0.05, 0.25),
    };
    stage.confetti(
      origin,
      { dx: stage.range(-70, 70) * scale, dy: stage.range(40, 160) * scale },
      stage.range(0, 1.2),
      festive,
      height * 0.38,
      1.5,
    );
  }
  for (let i = 0; i < stage.count(35); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: festive[1],
        origin: { x: width * stage.unit(), y: height * stage.range(0.05, 0.85) },
        velocity: { dx: stage.range(-25, 25) * scale, dy: stage.range(20, 80) * scale },
        delay: stage.range(0.1, 2.2),
        life: stage.range(0.8, 1.4),
        size: stage.range(1.5, 3.0) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('cannon', 0.1, 0.8, width * 0.35);
  stage.cue('pop', 0.45, 0.7, width * 0.7);
  stage.cue('chime', 0.8, 0.65, width / 2);
  stage.cue('shimmer', 1.6, 0.5, width / 2);
}

/** `disco_ball`: a spinning mirror ball drops in from the top, casting rainbow rays and dancing light dots everywhere. */
function discoBall(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🪩'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.12);
  const center: Point = { x: width / 2, y: height * 0.26 };
  const disco = [
    rgb(1, 0.25, 0.72),
    rgb(0.22, 0.88, 1),
    rgb(1, 0.86, 0.22),
    rgb(0.64, 0.36, 1),
    white(),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'ray',
      color: disco[0],
      origin: center,
      velocity: ZERO,
      delay: 0.15,
      life: 3.4,
      size: Math.max(width, height) * 0.95,
      trail: 12,
      spin: 0.9,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.back(
    makeParticle({
      kind: 'ray',
      color: disco[1],
      origin: center,
      velocity: ZERO,
      delay: 0.2,
      life: 3.3,
      size: Math.max(width, height) * 0.95,
      trail: 10,
      spin: -0.75,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: { x: center.x, y: -40 * scale },
      velocity: { dx: 0, dy: (center.y + 40 * scale) * 3.5 },
      drag: 3.5,
      delay: 0,
      life: 3.6,
      size: 92 * scale,
      trail: 0,
      spin: 1.8,
    }),
  );

  for (let i = 0; i < stage.count(95); i++) {
    const x = width * stage.unit();
    const y = height * stage.range(0.08, 0.95);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(disco),
        origin: { x, y },
        velocity: { dx: stage.range(-60, 60) * scale, dy: stage.range(-18, 18) * scale },
        delay: stage.range(0.15, 2.2),
        life: stage.range(0.8, 1.5),
        size: stage.range(2.2, 4.6) * scale,
        twinkle: true,
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(disco),
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.9) },
        velocity: ZERO,
        delay: stage.range(0.25, 2.6),
        life: stage.range(0.5, 0.9),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('pop', 0.2, 0.75, center.x);
  stage.cue('shimmer', 0.4, 0.6, width * 0.3);
  stage.cue('chime', 1.3, 0.55, width * 0.7);
  stage.cue('shimmer', 2.3, 0.5, center.x);
}

// MARK: - Love & Romance (3)

/** `flying_kisses`: lipstick kisses drift across the screen trailing tiny rose hearts and pink sparkles. */
function flyingKisses(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💋'];
  const rose = [
    rgb(1, 0.22, 0.45),
    rgb(1, 0.48, 0.68),
    rgb(1, 0.74, 0.84),
  ] as const;

  const kissCount = Math.max(6, stage.count(14));
  for (let i = 0; i < kissCount; i++) {
    const fromLeft = stage.chance(0.5);
    const startX = fromLeft ? -30 * scale : width + 30 * scale;
    const vx = (fromLeft ? 1 : -1) * width * stage.range(0.32, 0.52);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_PINK,
        origin: { x: startX, y: height * stage.range(0.18, 0.8) },
        velocity: { dx: vx, dy: -stage.range(20, 65) * scale },
        delay: stage.range(0, 1.5),
        life: stage.range(2.0, 2.7),
        size: stage.range(40, 66) * scale,
        trail: 0,
        spin: stage.range(-0.4, 0.4),
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(2.5, 4.5),
        phase: stage.range(0, 6.28),
        bob: stage.range(10, 22) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(30); i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(rose),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.25, 0.9) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -height * stage.range(0.15, 0.3) },
        delay: stage.range(0.1, 2.0),
        life: stage.range(1.4, 2.2),
        size: stage.range(12, 22) * scale,
        twinkle: true,
        spin: stage.range(-0.3, 0.3),
        sway: stage.range(8, 16) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(45); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(rose),
        origin: { x: width * stage.unit(), y: height * stage.range(0.15, 0.85) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(20, 60) * scale },
        delay: stage.range(0.1, 2.2),
        life: stage.range(0.8, 1.4),
        size: stage.range(1.5, 2.8) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('pop', 0.2, 0.65, width * 0.35);
  stage.cue('pop', 0.85, 0.6, width * 0.68);
  stage.cue('shimmer', 0.5, 0.5, width / 2);
  stage.cue('chime', 1.7, 0.45, width / 2);
}

/** `love_letter`: a sealed envelope swoops to the center and bursts open into hearts, petals, and warm shimmer. */
function loveLetter(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💌'];
  const center: Point = { x: width / 2, y: height * 0.45 };
  const burstTime = 0.65;
  const rose = [
    rgb(1, 0.24, 0.44),
    rgb(1, 0.52, 0.68),
    rgb(1, 0.82, 0.88),
    rgb(1, 0.88, 0.55),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: rose[0],
      origin: center,
      velocity: ZERO,
      delay: burstTime - 0.1,
      life: 2.6,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_PINK,
      origin: { x: -50 * scale, y: center.y + 80 * scale },
      velocity: { dx: (center.x + 50 * scale) * 3.8, dy: -80 * scale * 3.8 },
      drag: 3.8,
      delay: 0,
      life: 3.1,
      size: 108 * scale,
      trail: 0,
      beats: [burstTime],
    }),
  );
  stage.front(
    makeParticle({
      kind: 'ring',
      color: rose[1],
      origin: center,
      velocity: ZERO,
      delay: burstTime,
      life: 0.9,
      size: 165 * scale,
    }),
  );

  for (let i = 0; i < stage.count(38); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(90, 290) * scale;
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick(rose),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 60 * scale },
        drag: 1.5,
        delay: burstTime + stage.range(0, 0.22),
        life: stage.range(1.6, 2.4),
        size: stage.range(12, 24) * scale,
        twinkle: true,
        spin: stage.range(-0.35, 0.35),
        sway: stage.range(6, 16) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(55); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(70, 240) * scale;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(rose),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 30 * scale },
        gravity: height * 0.22,
        drag: 1.8,
        delay: burstTime + stage.range(0, 0.25),
        life: stage.range(1.8, 2.6),
        size: stage.range(5, 9) * scale,
        trail: 3,
        spin: stage.range(-4, 4),
        flip: stage.range(1, 2.5),
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: rose[3],
        origin: center,
        velocity: { dx: stage.range(-180, 180) * scale, dy: stage.range(-180, 180) * scale },
        drag: 2.2,
        delay: burstTime + stage.range(0, 0.2),
        life: stage.range(0.9, 1.5),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('swoosh', 0.08, 0.65, width * 0.25);
  stage.cue('pop', burstTime, 0.8, center.x);
  stage.cue('shimmer', burstTime + 0.1, 0.6, center.x);
  stage.cue('chime', burstTime + 0.35, 0.55, center.x);
}

/** `ring_sparkle`: a diamond ring shimmers over velvet dusk with concentric golden rings and prismatic star glints. */
function ringSparkle(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💍'];
  stage.script.backdrop = 0.56;
  stage.script.backdropColor = rgb(0.04, 0.04, 0.12);
  const center: Point = { x: width / 2, y: height * 0.44 };
  const diamond = [white(), rgb(0.78, 0.92, 1), rgb(1, 0.88, 0.5)] as const;

  stage.back(
    makeParticle({
      kind: 'ray',
      color: diamond[2],
      origin: center,
      velocity: ZERO,
      delay: 0.2,
      life: 3.2,
      size: 260 * scale,
      trail: 10,
      spin: 0.22,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: diamond[1],
      origin: center,
      velocity: ZERO,
      delay: 0.15,
      life: 3.2,
      size: 155 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: center,
      velocity: ZERO,
      delay: 0.1,
      life: 3.3,
      size: 112 * scale,
      trail: 0,
      beats: [0.55, 1.45, 2.35],
    }),
  );

  for (const beat of [0.55, 1.45, 2.35]) {
    stage.front(
      makeParticle({
        kind: 'ring',
        color: diamond[2],
        origin: center,
        velocity: ZERO,
        delay: beat,
        life: 0.9,
        size: 170 * scale,
      }),
    );
    stage.light(
      makeParticle({
        kind: 'flash',
        color: white(),
        origin: { x: center.x, y: center.y - 26 * scale },
        velocity: ZERO,
        delay: beat,
        life: 0.35,
        size: 95 * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(38); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const reach = stage.range(32, 165) * scale;
    stage.front(
      makeParticle({
        kind: 'star',
        color: stage.pick(diamond),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: ZERO,
        delay: stage.range(0.25, 2.7),
        life: stage.range(0.55, 1.0),
        size: stage.range(4, 10) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(48); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(25, 95) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(diamond),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.2,
        delay: stage.range(0.2, 2.2),
        life: stage.range(1.1, 1.8),
        size: stage.range(1.2, 2.4) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('shimmer', 0.2, 0.55, center.x);
  stage.cue('chime', 0.6, 0.65, center.x);
  stage.cue('shimmer', 1.5, 0.55, center.x);
  stage.cue('chime', 2.35, 0.5, center.x);
}

// MARK: - Fun (6)

/** `ghost_boo`: playful translucent ghosts swoop across a spooky misty veil with bouncy boings. */
function ghostBoo(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['👻'];
  stage.script.backdrop = 0.42;
  stage.script.backdropColor = rgb(0.06, 0.04, 0.14);
  const mist = [rgb(0.72, 0.62, 1), rgb(0.58, 0.92, 0.96), white()] as const;

  const ghostCount = Math.max(6, stage.count(14));
  for (let i = 0; i < ghostCount; i++) {
    const fromLeft = stage.chance(0.5);
    const startX = fromLeft ? -45 * scale : width + 45 * scale;
    const vx = (fromLeft ? 1 : -1) * width * stage.range(0.45, 0.72);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: white(),
        origin: { x: startX, y: height * stage.range(0.16, 0.78) },
        velocity: { dx: vx, dy: stage.range(-35, 35) * scale },
        delay: stage.range(0, 1.6),
        life: stage.range(1.7, 2.4),
        size: stage.range(48, 84) * scale,
        trail: 0,
        sway: stage.range(10, 22) * scale,
        swayRate: stage.range(4, 7),
        phase: stage.range(0, 6.28),
        bob: stage.range(14, 28) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: stage.pick(mist),
        origin: { x: width * stage.unit(), y: height * stage.range(0.2, 0.9) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(15, 45) * scale },
        delay: stage.range(0, 1.4),
        life: stage.range(1.8, 2.8),
        size: stage.range(40, 85) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(40); i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(mist),
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.9) },
        velocity: { dx: stage.range(-40, 40) * scale, dy: -stage.range(20, 60) * scale },
        delay: stage.range(0.1, 2.2),
        life: stage.range(0.7, 1.3),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('swoosh', 0.15, 0.75, width * 0.25);
  stage.cue('boing', 0.65, 0.7, width * 0.75);
  stage.cue('swoosh', 1.25, 0.65, width * 0.4);
  stage.cue('shimmer', 1.8, 0.45, width / 2);
}

/** `popcorn_pop`: kernels burst rapidly upward from the bottom into tumbling popcorn and buttery crumbs. */
function popcornPop(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🍿'];
  const butter = [
    rgb(1, 0.92, 0.64),
    rgb(1, 0.8, 0.3),
    rgb(1, 0.97, 0.86),
    rgb(0.92, 0.24, 0.22),
  ] as const;

  const kernelCount = Math.max(10, stage.count(24));
  for (let i = 0; i < kernelCount; i++) {
    const x = width * stage.range(0.15, 0.85);
    const popTime = stage.range(0.05, 1.8);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_YELLOW,
        origin: { x, y: height * 0.89 },
        velocity: { dx: stage.range(-110, 110) * scale, dy: -height * stage.range(0.72, 1.12) },
        gravity: height * 1.18,
        delay: popTime,
        life: stage.range(1.6, 2.3),
        size: stage.range(34, 58) * scale,
        trail: 0,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
        motion: { kind: 'bounce', floorY: height * 0.9, restitution: 0.54 },
      }),
    );
  }
  for (let i = 0; i < stage.count(80); i++) {
    const x = width * stage.range(0.15, 0.85);
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(butter),
        origin: { x, y: height * 0.96 },
        velocity: { dx: stage.range(-130, 130) * scale, dy: -height * stage.range(0.55, 0.95) },
        gravity: height * 1.1,
        drag: 0.7,
        delay: stage.range(0.05, 1.9),
        life: stage.range(1.4, 2.0),
        size: stage.range(4, 8) * scale,
        trail: 1,
        spin: stage.range(-6, 6),
        flip: stage.range(1, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  for (let step = 0; step < 7; step++) {
    const t = 0.12 + step * 0.24;
    stage.cue('pop', t, stage.range(0.55, 0.9), width * stage.range(0.2, 0.8));
  }
  stage.cue('boing', 1.95, 0.6, width / 2);
}

/** `make_it_rain`: banknotes flutter down in a playful wind gust with green & gold sparkles. */
function makeItRain(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['💸', '💵'];
  const cash = [
    rgb(0.18, 0.74, 0.36),
    rgb(0.45, 0.88, 0.52),
    rgb(1, 0.84, 0.3),
  ] as const;

  const billCount = Math.max(10, stage.count(22));
  for (let i = 0; i < billCount; i++) {
    const idx = stage.chance(0.65) ? 0 : 1;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_GREEN,
        origin: { x: width * stage.range(0.05, 0.95), y: -stage.range(20, 120) * scale },
        velocity: { dx: stage.range(-35, 55) * scale, dy: height * stage.range(0.26, 0.44) },
        delay: stage.range(0, 1.5),
        life: stage.range(2.3, 3.0),
        size: stage.range(38, 60) * scale,
        trail: idx,
        spin: stage.range(-2.4, 2.4),
        sway: stage.range(16, 36) * scale,
        swayRate: stage.range(2.0, 3.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(75); i++) {
    stage.confetti(
      { x: width * stage.range(0, 1), y: -stage.range(10, 80) * scale },
      { dx: stage.range(-50, 70) * scale, dy: height * stage.range(0.18, 0.32) },
      stage.range(0, 1.6),
      cash,
      height * 0.16,
      1.6,
    );
  }
  for (let i = 0; i < stage.count(30); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: cash[2],
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.9) },
        velocity: ZERO,
        delay: stage.range(0.2, 2.5),
        life: stage.range(0.5, 0.9),
        size: stage.range(4, 8) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('cannon', 0.1, 0.75, width * 0.3);
  stage.cue('swoosh', 0.45, 0.7, width * 0.7);
  stage.cue('swoosh', 1.15, 0.65, width * 0.4);
  stage.cue('shimmer', 1.8, 0.5, width / 2);
}

/** `silly_honk`: goofy comic bursts, bouncy clown/star icons, and wild rainbow streamers pop everywhere. */
function sillyHonk(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🤡', '🤪'];
  const circus = [
    rgb(1, 0.24, 0.34),
    rgb(1, 0.8, 0.12),
    rgb(0.16, 0.76, 1),
    rgb(0.62, 0.36, 1),
    rgb(0.22, 0.84, 0.48),
  ] as const;
  const center: Point = { x: width / 2, y: height * 0.44 };

  stage.front(
    makeParticle({
      kind: 'burst',
      color: circus[1],
      origin: center,
      velocity: ZERO,
      delay: 0.18,
      life: 1.8,
      size: 135 * scale,
      spin: 0.9,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: center,
      velocity: ZERO,
      delay: 0.15,
      life: 2.3,
      size: 98 * scale,
      trail: 0,
      spin: 0.35,
      beats: [0.22, 0.78, 1.35],
    }),
  );
  const faceCount = Math.max(4, stage.count(8));
  for (let i = 0; i < faceCount; i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(120, 260) * scale;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: white(),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.35,
        drag: 1.1,
        delay: 0.25 + stage.range(0, 0.6),
        life: stage.range(1.5, 2.2),
        size: stage.range(34, 52) * scale,
        trail: 1,
        spin: stage.range(-5, 5),
      }),
    );
  }
  for (let i = 0; i < stage.count(95); i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(110, 380) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 60 * scale },
      0.2 + stage.range(0, 0.35),
      circus,
      height * 0.5,
      1.6,
    );
  }

  stage.cue('boing', 0.15, 0.85, center.x);
  stage.cue('cannon', 0.3, 0.75, center.x);
  stage.cue('boing', 0.78, 0.75, width * 0.35);
  stage.cue('pop', 1.35, 0.7, width * 0.65);
}

/** `freeze`: an icy blue frost creeps in from the edges with crackling frost sparks and crystalline flakes. */
function freeze(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.glyphs = ['🧊'];
  stage.script.backdrop = 0.44;
  stage.script.backdropColor = rgb(0.04, 0.12, 0.24);
  const ice = [white(), rgb(0.72, 0.92, 1), rgb(0.38, 0.78, 1)] as const;

  stage.flash(0.12, ice[1], 0.38, 0.25);
  for (let edge = 0; edge < stage.count(50); edge++) {
    const side = edge % 4;
    const x =
      side === 0
        ? stage.range(0, width * 0.22)
        : side === 1
          ? stage.range(width * 0.78, width)
          : width * stage.unit();
    const y =
      side === 2
        ? stage.range(0, height * 0.2)
        : side === 3
          ? stage.range(height * 0.8, height)
          : height * stage.unit();
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(ice),
        origin: { x, y },
        velocity: ZERO,
        delay: stage.range(0.05, 0.8),
        life: stage.range(2.4, 3.2),
        size: stage.range(50, 105) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(95); i++) {
    stage.front(
      makeParticle({
        kind: 'flake',
        color: stage.pick(ice),
        origin: { x: width * stage.unit(), y: height * stage.unit() },
        velocity: { dx: stage.range(-18, 18) * scale, dy: stage.range(-18, 28) * scale },
        delay: stage.range(0.08, 1.4),
        life: stage.range(2.0, 2.9),
        size: stage.range(2.5, 6.5) * scale,
        sway: stage.range(4, 12) * scale,
        swayRate: stage.range(1, 2.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(35); i++) {
    stage.front(
      makeParticle({
        kind: 'star',
        color: white(),
        origin: { x: width * stage.unit(), y: height * stage.unit() },
        velocity: ZERO,
        delay: stage.range(0.15, 2.4),
        life: stage.range(0.55, 1.0),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_CYAN,
      origin: { x: width / 2, y: height * 0.44 },
      velocity: ZERO,
      delay: 0.15,
      life: 2.8,
      size: 92 * scale,
      trail: 0,
      beats: [0.22],
    }),
  );

  stage.cue('zap', 0.12, 0.8, width / 2);
  stage.cue('shimmer', 0.35, 0.65, width * 0.3);
  stage.cue('chime', 0.9, 0.6, width * 0.7);
  stage.cue('shimmer', 1.9, 0.45, width / 2);
}

/** `wind_gust`: sweeping silver wind ribbons and swirling leaves/wisps rush across the screen. */
function windGust(stage: EffectStage): void {
  const { width, height, scale } = stage;
  const air = [rgb(0.82, 0.92, 0.98), rgb(0.66, 0.84, 0.96), white()] as const;

  for (let index = 0; index < 4; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: air[index % air.length]!,
        origin: { x: 0, y: height * (0.18 + 0.18 * index) + stage.range(-18, 18) * scale },
        velocity: { dx: 0, dy: stage.range(-10, 10) * scale },
        delay: 0.08 + index * 0.22,
        life: stage.range(2.5, 3.2),
        size: height * stage.range(0.08, 0.14),
        sway: stage.range(18, 36) * scale,
        swayRate: stage.range(2.8, 4.2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < stage.count(95); i++) {
    const speed = width * stage.range(1.1, 1.85);
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withAlpha(stage.pick(air), 0.7),
        origin: { x: -width * stage.range(0.05, 0.35), y: height * stage.unit() },
        velocity: { dx: speed, dy: stage.range(-35, 35) * scale },
        delay: stage.range(0, 2.2),
        life: stage.range(0.7, 1.2),
        size: stage.range(1.2, 2.4) * scale,
        trail: stage.range(0.08, 0.16),
        sway: 0,
        swayRate: stage.range(4, 7),
        phase: stage.range(0, 6.28),
        bob: stage.range(10, 26) * scale,
      }),
    );
  }
  for (let i = 0; i < stage.count(28); i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: rgb(0.56, 0.82, 0.52),
        origin: { x: -30 * scale, y: height * stage.range(0.1, 0.9) },
        velocity: { dx: width * stage.range(0.75, 1.25), dy: stage.range(-45, 45) * scale },
        delay: stage.range(0.1, 1.8),
        life: stage.range(1.4, 2.1),
        size: stage.range(6, 10) * scale,
        trail: 4,
        spin: stage.range(-7, 7),
        flip: stage.range(1.5, 3.5),
        swayRate: stage.range(3, 6),
        phase: stage.range(0, 6.28),
        bob: stage.range(14, 30) * scale,
      }),
    );
  }

  stage.cue('breeze', 0.05, 0.8, width * 0.2);
  stage.cue('breeze', 1.2, 0.65, width * 0.75);
  stage.cue('shimmer', 1.9, 0.4, width * 0.5);
}

export const EXPANDED_A_CHOREOGRAPHIES: Record<string, (stage: EffectStage) => void> = {
  birthday_cake: birthdayCake,
  sky_lanterns: skyLanterns,
  red_envelopes: redEnvelopes,
  disco_ball: discoBall,
  flying_kisses: flyingKisses,
  love_letter: loveLetter,
  ring_sparkle: ringSparkle,
  ghost_boo: ghostBoo,
  popcorn_pop: popcornPop,
  make_it_rain: makeItRain,
  silly_honk: sillyHonk,
  freeze,
  wind_gust: windGust,
};
