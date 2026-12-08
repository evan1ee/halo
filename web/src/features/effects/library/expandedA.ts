import {
  type EffectStage,
  type Point,
  type RGBA,
  type Vector,
  makeParticle,
  particlePosition,
  rgb,
  white,
} from '../effectScript';

const ZERO: Vector = { dx: 0, dy: 0 };

const COLOR_RED = rgb(1, 0.23, 0.19);
const COLOR_PINK = rgb(1, 0.18, 0.33);
const COLOR_YELLOW = rgb(1, 0.8, 0);
const COLOR_GREEN = rgb(0.2, 0.78, 0.35);

function withAlpha(color: RGBA, a: number): RGBA {
  return { ...color, a };
}

// MARK: - Celebrate (4)

/** `birthday_cake`: room dims for flickering candle glow + birthday chime motif -> breath blows candles out into
 *  swirling smoke as the lights snap bright in a joyous burst of confetti, stars, and applause. */
function birthdayCake(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🎂'];
  const blowOut = 1.72;
  stage.script.backdrop = 0.42;
  stage.script.backdropColor = rgb(0.08, 0.04, 0.14);
  stage.script.backdropHoldEnd = blowOut + 0.12;
  const center: Point = { x: width / 2, y: height * 0.48 };
  const warm = [
    rgb(1, 0.85, 0.35),
    rgb(1, 0.52, 0.28),
    rgb(1, 0.45, 0.68),
    rgb(0.42, 0.86, 1),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'glow',
      color: warm[0],
      origin: { x: center.x, y: center.y - 26 * scale },
      velocity: ZERO,
      delay: 0.08,
      life: blowOut + 0.2,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: { x: center.x, y: center.y + 88 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.3,
      size: 112 * scale,
      trail: 0,
      beats: [0.35, blowOut],
      motion: { kind: 'spring', target: center, stiffness: 7.0, damping: 3.8 },
    }),
  );

  // Three glowing additive candle flames flickering softly until blowOut.
  for (const offset of [-24.0, 0.0, 24.0]) {
    stage.light(
      makeParticle({
        kind: 'flame',
        color: warm[1],
        origin: { x: center.x + offset * scale, y: center.y - 54 * scale },
        velocity: ZERO,
        delay: 0.16,
        life: blowOut - 0.16,
        size: 14 * scale,
        phase: offset,
      }),
    );
  }
  const sparkCount = stage.count(34);
  for (let i = 0; i < sparkCount; i++) {
    const x = center.x + stage.range(-36, 36) * scale;
    const y = center.y - stage.range(40, 64) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick([warm[0], warm[1], white()]),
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

  // Act 2: Blow-out puff of smoke, bright wish flash, celebratory confetti & stars.
  stage.flash(blowOut, warm[0], 0.28, 0.32);
  stage.light(
    makeParticle({
      kind: 'flash',
      color: warm[0],
      origin: center,
      velocity: ZERO,
      delay: blowOut,
      life: 0.38,
      size: 165 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: warm[2],
      origin: center,
      velocity: ZERO,
      delay: blowOut,
      life: 0.72,
      size: 195 * scale,
    }),
  );
  const smokeCount = stage.count(20);
  for (let i = 0; i < smokeCount; i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: white(0.68),
        origin: { x: center.x + stage.range(-30, 30) * scale, y: center.y - 44 * scale },
        velocity: { dx: stage.range(-45, 45) * scale, dy: -stage.range(45, 105) * scale },
        drag: 1.5,
        delay: blowOut + stage.range(0, 0.2),
        life: stage.range(0.9, 1.4),
        size: stage.range(22, 44) * scale,
      }),
    );
  }
  const confettiCount = stage.count(78);
  for (let i = 0; i < confettiCount; i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(115, 350) * scale;
    stage.confetti(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 90 * scale },
      blowOut + stage.range(0, 0.16),
      warm,
      height * 0.45,
      1.7,
    );
  }
  const starCount = stage.count(22);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.15, 0.7) },
        velocity: ZERO,
        delay: blowOut + stage.range(0, 1.0),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 9.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.motif(
    [
      [0.16, 0.891, 0.46],
      [0.34, 0.891, 0.48],
      [0.54, 1.0, 0.54],
      [0.8, 0.891, 0.52],
      [1.06, 1.189, 0.6],
      [1.32, 1.122, 0.56],
    ],
    'notePluck',
    center.x,
  );
  stage.cue('breeze', blowOut - 0.22, 0.58, center.x, 1.15);
  stage.haptic('swell', blowOut - 0.22, 0.34, 0.35, 0.22);
  stage.cue('pop', blowOut, 0.92, center.x, 1.12);
  stage.haptic('thud', blowOut, 0.82, 0.75, 0.14);
  stage.cue('applause', blowOut + 0.12, 0.68, center.x, 1.05);
  stage.haptic('flutter', blowOut + 0.22, 0.32, 0.82, 0.34);
}

/** `sky_lanterns`: purely drawn glowing golden Kongming paper sky lanterns rising in three parallax depth layers
 *  through amber twilight bokeh and embers, set to a soulful pentatonic motif and gentle rising pulse haptics. */
function skyLanterns(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.66;
  stage.script.backdropColor = rgb(0.04, 0.04, 0.12);
  const amber = [rgb(1, 0.72, 0.24), rgb(1, 0.52, 0.16), rgb(1, 0.88, 0.5)] as const;
  stage.vignette(0.15, amber[1], 0.2, 3.9);

  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(amber),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.18, 0.95) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(16, 32) * scale },
        delay: stage.range(0, 1.0),
        life: stage.range(2.5, 3.5),
        size: stage.range(14, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const lanternCount = Math.max(9, stage.count(20));
  for (let index = 0; index < lanternCount; index++) {
    const layer = index % 3;
    const x = width * stage.range(0.08, 0.92);
    const startY = height + stage.range(20, 140) * scale;
    const speed =
      height *
      (layer === 0
        ? stage.range(0.17, 0.23)
        : layer === 1
          ? stage.range(0.23, 0.29)
          : stage.range(0.29, 0.36));
    const delay = stage.range(0, 1.35);
    const life = stage.range(2.9, 3.6);
    const radius =
      (layer === 0
        ? stage.range(13, 18)
        : layer === 1
          ? stage.range(20, 26)
          : stage.range(28, 36)) * scale;
    const phase = stage.range(0, 6.28);
    const drift = {
      kind: 'wave' as const,
      amplitude: stage.range(12, 26) * scale,
      frequency: stage.range(0.9, 1.7),
    };
    const color = stage.pick(amber);
    stage.back(
      makeParticle({
        kind: 'glow',
        color,
        origin: { x, y: startY },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -speed },
        delay,
        life,
        size: radius * 2.8,
        phase,
        motion: drift,
      }),
    );
    stage.front(
      makeParticle({
        kind: 'orb',
        color,
        origin: { x, y: startY },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -speed },
        delay,
        life,
        size: radius,
        trail: 5,
        phase,
        motion: drift,
      }),
    );
    if (index % 2 === 0) {
      stage.light(
        makeParticle({
          kind: 'spark',
          color: amber[2],
          origin: { x, y: startY + radius },
          velocity: { dx: stage.range(-14, 14) * scale, dy: -speed * 0.85 },
          delay: delay + 0.1,
          life: life * 0.85,
          size: stage.range(1.2, 2.2) * scale,
          twinkle: true,
        }),
      );
    }
  }
  const sparkCount = stage.count(55);
  for (let i = 0; i < sparkCount; i++) {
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

  stage.cue('breeze', 0.05, 0.34, width / 2, 0.88);
  stage.cue('padSwell', 0.18, 0.42, width / 2, 0.82);
  stage.motif([
    [0.24, 1.189, 0.44],
    [0.64, 1.335, 0.46],
    [1.06, 1.782, 0.5],
    [1.52, 2.0, 0.52],
    [2.0, 2.378, 0.54],
    [2.52, 1.782, 0.46],
  ]);
  stage.haptic('pulse', 0.35, 0.2, 0.12, 0.42);
  stage.haptic('pulse', 1.52, 0.22, 0.14, 0.46);
}

/** `red_envelopes`: a hero lucky red packet springs to center and bursts open in a radiant golden shockwave,
 *  unleashing cascading coins, festive envelopes, Chinese pentatonic gong + chimes, and lucky-coin haptics. */
function redEnvelopes(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🧧', '🪙'];
  stage.script.backdrop = 0.32;
  stage.script.backdropColor = rgb(0.16, 0.02, 0.02);
  const center: Point = { x: width / 2, y: height * 0.42 };
  const burstAt = 0.52;
  const festive = [
    rgb(0.94, 0.14, 0.14),
    rgb(1, 0.82, 0.22),
    rgb(1, 0.46, 0.14),
    rgb(1, 0.94, 0.58),
  ] as const;
  stage.vignette(0.08, festive[0], 0.28, 3.1);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: festive[1],
      origin: center,
      velocity: ZERO,
      delay: burstAt - 0.1,
      life: 2.3,
      size: 195 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_RED,
      origin: { x: center.x, y: height * 0.78 },
      velocity: ZERO,
      delay: 0,
      life: 1.75,
      size: 112 * scale,
      trail: 0,
      beats: [burstAt],
      motion: { kind: 'spring', target: center, stiffness: 7.5, damping: 3.8 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: festive[3],
      origin: center,
      velocity: ZERO,
      delay: burstAt,
      life: 0.36,
      size: 165 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: festive[1],
      origin: center,
      velocity: ZERO,
      delay: burstAt,
      life: 0.72,
      size: 210 * scale,
    }),
  );
  stage.shake(burstAt, 5.5, 0.25, 30);

  const glyphCount = Math.max(8, stage.count(16));
  for (let i = 0; i < glyphCount; i++) {
    const isPacket = stage.chance(0.7);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_RED,
        origin: { x: width * stage.range(0.06, 0.94), y: -stage.range(20, 120) * scale },
        velocity: { dx: stage.range(-30, 30) * scale, dy: height * stage.range(0.28, 0.46) },
        gravity: height * 0.12,
        delay: burstAt + stage.range(0, 1.3),
        life: stage.range(2.1, 2.8),
        size: stage.range(isPacket ? 40 : 28, isPacket ? 60 : 40) * scale,
        trail: isPacket ? 0 : 1,
        spin: stage.range(-2.2, 2.2),
        sway: stage.range(12, 28) * scale,
        swayRate: stage.range(2.0, 4.0),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const confettiCount = stage.count(88);
  const burstCutoff = stage.count(48);
  for (let index = 0; index < confettiCount; index++) {
    const isCoin = index % 2 === 0;
    const angle = -Math.PI / 2 + stage.range(-1.35, 1.35);
    const speed = stage.range(150, 420) * scale;
    const fromHero = index < burstCutoff;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: isCoin ? festive[1] : festive[0],
        origin: fromHero ? center : { x: width * stage.range(0.08, 0.92), y: -20 * scale },
        velocity: fromHero
          ? { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed }
          : { dx: stage.range(-55, 55) * scale, dy: stage.range(45, 165) * scale },
        gravity: height * 0.38,
        drag: 1.4,
        delay: burstAt + stage.range(0, 1.05),
        life: stage.range(2.0, 2.7),
        size: stage.range(6, 10) * scale,
        trail: isCoin ? 6 : 7,
        spin: stage.range(-5, 5),
        flip: stage.range(1.2, 3.2),
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(38);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: festive[1],
        origin: { x: width * stage.unit(), y: height * stage.range(0.05, 0.85) },
        velocity: { dx: stage.range(-25, 25) * scale, dy: stage.range(20, 80) * scale },
        delay: stage.range(0.2, 2.2),
        life: stage.range(0.8, 1.4),
        size: stage.range(1.5, 3.0) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('gong', 0.06, 0.7, center.x, 1.12);
  stage.cue('cannon', burstAt, 0.84, center.x, 1.06);
  stage.haptic('thud', burstAt, 0.88, 0.65, 0.16);
  stage.motif(
    [
      [burstAt + 0.14, 1.189, 0.56],
      [burstAt + 0.26, 1.335, 0.58],
      [burstAt + 0.38, 1.498, 0.62],
      [burstAt + 0.5, 1.782, 0.66],
      [burstAt + 0.64, 2.378, 0.72],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('flutter', burstAt + 0.32, 0.36, 0.9, 0.42);
}

/** `disco_ball`: room lights dim as a handcrafted rotating faceted mirror ball drops on a cord, sweeping neon
 *  beams, dancing floor dots, a real 4-on-the-floor disco groove beat, and pulsing club-kick haptics. */
function discoBall(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.backdrop = 0.68;
  stage.script.backdropColor = rgb(0.04, 0.02, 0.12);
  stage.script.backdropDelay = 0.06;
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
      life: 3.5,
      size: Math.max(width, height) * 0.95,
      trail: 12,
      spin: 0.95,
      phase: stage.range(0, 6.28),
    }),
  );
  for (let idx = 0; idx < 4; idx++) {
    stage.light(
      makeParticle({
        kind: 'beam',
        color: disco[idx]!,
        origin: center,
        velocity: { dx: Math.cos(idx * 1.5), dy: Math.sin(idx * 1.5) },
        delay: 0.18,
        life: 3.4,
        size: Math.max(width, height) * 0.95,
        trail: 0.14,
        spin: idx % 2 === 0 ? 1.15 : -0.95,
        phase: idx * 1.2,
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'orb',
      color: disco[1],
      origin: { x: center.x, y: -56 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.65,
      size: 46 * scale,
      trail: 4,
      spin: 2.2,
      beats: [0.24, 0.73, 1.22, 1.71, 2.2],
      motion: { kind: 'spring', target: center, stiffness: 6.2, damping: 3.2 },
    }),
  );

  const sparkCount = stage.count(92);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(disco),
        origin: { x: width * stage.unit(), y: height * stage.range(0.08, 0.95) },
        velocity: { dx: stage.range(-65, 65) * scale, dy: stage.range(-18, 18) * scale },
        delay: stage.range(0.15, 2.3),
        life: stage.range(0.8, 1.5),
        size: stage.range(2.2, 4.8) * scale,
        twinkle: true,
      }),
    );
  }
  const shardCount = stage.count(30);
  for (let i = 0; i < shardCount; i++) {
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(disco),
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.9) },
        velocity: ZERO,
        delay: stage.range(0.25, 2.7),
        life: stage.range(0.5, 0.9),
        size: stage.range(4, 9) * scale,
        twinkle: true,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('discoBeat', 0.24, 0.88, center.x, 1.0);
  stage.cue('discoBeat', 2.2, 0.72, center.x, 1.0);
  stage.cue('sparklePing', 0.73, 0.55, width * 0.28, 1.18);
  stage.cue('sparklePing', 1.71, 0.55, width * 0.72, 1.38);
  const beatDur = 60.0 / 122.0;
  for (let step = 0; step < 6; step++) {
    stage.haptic('tap', 0.24 + step * beatDur, step % 2 === 0 ? 0.62 : 0.44, 0.45, 0.05);
  }
}

// MARK: - Love & Romance (3)

/** `flying_kisses`: lipstick kisses swoop across on graceful Bezier curves, emitting synchronized ruby hearts
 *  and rose sparks directly from each kiss's path with playful pitched kiss-pop audio and cheek-kiss haptics. */
function flyingKisses(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['💋'];
  const rose = [rgb(1, 0.22, 0.45), rgb(1, 0.48, 0.68), rgb(1, 0.74, 0.84)] as const;
  stage.vignette(0.1, rose[0], 0.2, 3.1);

  const kisses = Math.max(6, stage.count(12));
  for (let idx = 0; idx < kisses; idx++) {
    const fromLeft = idx % 2 === 0;
    const startX = fromLeft ? -35 * scale : width + 35 * scale;
    const endX = fromLeft ? width + 45 * scale : -45 * scale;
    const y0 = height * stage.range(0.22, 0.78);
    const c1: Point = { x: width * stage.range(0.25, 0.45), y: y0 - stage.range(40, 115) * scale };
    const c2: Point = { x: width * stage.range(0.55, 0.75), y: y0 + stage.range(-55, 55) * scale };
    const delay = idx * 0.14 + stage.range(0, 0.08);
    const life = stage.range(1.9, 2.5);
    const kiss = makeParticle({
      kind: 'glyph',
      color: COLOR_PINK,
      origin: { x: startX, y: y0 },
      velocity: ZERO,
      delay,
      life,
      size: stage.range(40, 64) * scale,
      trail: 0,
      spin: stage.range(-0.35, 0.35),
      phase: stage.range(0, 6.28),
      motion: {
        kind: 'bezier',
        control1: c1,
        control2: c2,
        target: { x: endX, y: y0 - stage.range(30, 85) * scale },
      },
    });
    stage.front(kiss);
    for (const sample of [0.22, 0.48, 0.72]) {
      const pt = particlePosition(kiss, life * sample);
      stage.front(
        makeParticle({
          kind: 'heart',
          color: stage.pick(rose),
          origin: pt,
          velocity: { dx: stage.range(-18, 18) * scale, dy: -stage.range(30, 72) * scale },
          delay: delay + life * sample,
          life: stage.range(0.9, 1.4),
          size: stage.range(11, 20) * scale,
          twinkle: true,
          spin: stage.range(-0.3, 0.3),
          sway: stage.range(6, 14) * scale,
          swayRate: stage.range(2, 3.8),
          phase: stage.range(0, 6.28),
        }),
      );
      stage.light(
        makeParticle({
          kind: 'spark',
          color: stage.pick(rose),
          origin: pt,
          velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(15, 50) * scale },
          delay: delay + life * sample,
          life: stage.range(0.65, 1.1),
          size: stage.range(1.6, 2.8) * scale,
          twinkle: true,
        }),
      );
    }
  }

  stage.cue('kissPop', 0.16, 0.85, width * 0.28, 0.96);
  stage.cue('kissPop', 0.62, 0.82, width * 0.72, 1.14);
  stage.cue('kissPop', 1.18, 0.78, width * 0.48, 1.28);
  stage.haptic('tap', 0.16, 0.42, 0.82, 0.04);
  stage.haptic('tap', 0.62, 0.46, 0.86, 0.04);
  stage.haptic('tap', 1.18, 0.4, 0.88, 0.04);
  stage.motif([
    [0.34, 1.498, 0.42],
    [0.58, 1.782, 0.46],
    [0.92, 2.0, 0.48],
    [1.36, 2.378, 0.52],
  ]);
}

/** `love_letter`: a sealed envelope swoops in with papery flutter, unseals in a warm golden-rose ribbon swirl,
 *  and blooms into hearts, silk petals, a romantic motif, and an intimate unseal haptic pulse. */
function loveLetter(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['💌'];
  const center: Point = { x: width / 2, y: height * 0.45 };
  const burstTime = 0.65;
  const rose = [
    rgb(1, 0.24, 0.44),
    rgb(1, 0.52, 0.68),
    rgb(1, 0.82, 0.88),
    rgb(1, 0.88, 0.55),
  ] as const;
  stage.vignette(burstTime - 0.1, rose[0], 0.24, 2.7);

  const glidePts: Point[] = [];
  for (let step = 0; step <= 12; step++) {
    const u = step / 12;
    glidePts.push({
      x: -40 * scale + (center.x + 40 * scale) * u,
      y: center.y + 95 * scale * (1 - u) - Math.sin(u * Math.PI) * 32 * scale,
    });
  }
  stage.stroke(glidePts, rose[3], 0.02, 1.25, 3.2 * scale, 0.45, true, true);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: rose[0],
      origin: center,
      velocity: ZERO,
      delay: burstTime - 0.1,
      life: 2.7,
      size: 195 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_PINK,
      origin: { x: -55 * scale, y: center.y + 95 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.15,
      size: 108 * scale,
      trail: 0,
      beats: [burstTime],
      motion: { kind: 'spring', target: center, stiffness: 6.8, damping: 3.8 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'flash',
      color: rose[3],
      origin: center,
      velocity: ZERO,
      delay: burstTime,
      life: 0.36,
      size: 135 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: rose[1],
      origin: center,
      velocity: ZERO,
      delay: burstTime,
      life: 0.92,
      size: 185 * scale,
    }),
  );

  const heartCount = stage.count(38);
  for (let i = 0; i < heartCount; i++) {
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
  const petalCount = stage.count(58);
  for (let i = 0; i < petalCount; i++) {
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
        size: stage.range(5.5, 9.5) * scale,
        trail: 3,
        spin: stage.range(-4, 4),
        flip: stage.range(1, 2.5),
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(30);
  for (let i = 0; i < sparkCount; i++) {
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

  stage.cue('flutter', 0.06, 0.56, width * 0.25, 1.15);
  stage.cue('pop', burstTime, 0.58, center.x, 1.24);
  stage.haptic('tap', burstTime, 0.58, 0.78, 0.05);
  stage.haptic('pulse', burstTime + 0.16, 0.34, 0.18, 0.42);
  stage.motif(
    [
      [burstTime + 0.06, 0.891, 0.48],
      [burstTime + 0.24, 1.122, 0.52],
      [burstTime + 0.44, 1.335, 0.56],
      [burstTime + 0.66, 1.682, 0.54],
      [burstTime + 0.92, 1.782, 0.6],
    ],
    'notePluck',
    center.x,
  );
}

/** `ring_sparkle`: luxury diamond showcase — velvet night, prismatic hexagonal crystal facets, three dazzling
 *  diamond-glint camera snaps synchronized with razor-sharp micro-taps and glass-harmonica crystal choir. */
function ringSparkle(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['💍'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.04, 0.04, 0.12);
  const center: Point = { x: width / 2, y: height * 0.44 };
  const diamond = [
    white(),
    rgb(0.76, 0.92, 1),
    rgb(1, 0.88, 0.52),
    rgb(0.95, 0.72, 1),
  ] as const;

  stage.back(
    makeParticle({
      kind: 'ray',
      color: diamond[2],
      origin: center,
      velocity: ZERO,
      delay: 0.18,
      life: 3.3,
      size: 280 * scale,
      trail: 12,
      spin: 0.24,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: diamond[1],
      origin: center,
      velocity: ZERO,
      delay: 0.12,
      life: 3.3,
      size: 170 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 3.4,
      size: 112 * scale,
      trail: 0,
      beats: [0.55, 1.45, 2.35],
    }),
  );

  const beats = [0.55, 1.45, 2.35];
  for (let idx = 0; idx < beats.length; idx++) {
    const beat = beats[idx]!;
    stage.light(
      makeParticle({
        kind: 'ring',
        color: diamond[idx % diamond.length]!,
        origin: center,
        velocity: ZERO,
        delay: beat,
        life: 0.92,
        size: 185 * scale,
      }),
    );
    stage.light(
      makeParticle({
        kind: 'flash',
        color: white(),
        origin: { x: center.x, y: center.y - 26 * scale },
        velocity: ZERO,
        delay: beat,
        life: 0.36,
        size: 115 * scale,
      }),
    );
    stage.light(
      makeParticle({
        kind: 'star',
        color: white(),
        origin: { x: center.x + (idx - 1) * 14 * scale, y: center.y - 34 * scale },
        velocity: ZERO,
        delay: beat,
        life: 0.65,
        size: 32 * scale,
        spin: 0.8,
        phase: idx,
      }),
    );
    stage.cue('sparklePing', beat, 0.72, center.x, 1.25 + idx * 0.18);
    stage.haptic('tap', beat, 0.42, 0.98, 0.03);
  }
  const hexCount = stage.count(14);
  for (let idx = 0; idx < hexCount; idx++) {
    const a = (idx / 14) * 2 * Math.PI;
    stage.light(
      makeParticle({
        kind: 'hex',
        color: stage.pick(diamond),
        origin: center,
        velocity: ZERO,
        delay: 0.25 + idx * 0.08,
        life: stage.range(1.4, 2.2),
        size: stage.range(8, 15) * scale,
        spin: stage.range(-1.4, 1.4),
        phase: a,
        motion: {
          kind: 'orbital',
          center,
          startRadius: stage.range(68, 145) * scale,
          radialVelocity: 6 * scale,
          angularVelocity: 0.7,
        },
      }),
    );
  }
  const shardCount = stage.count(38);
  for (let index = 0; index < shardCount; index++) {
    const angle = stage.range(0, Math.PI * 2);
    const reach = stage.range(36, 170) * scale;
    stage.light(
      makeParticle({
        kind: index % 2 === 0 ? 'shard' : 'star',
        color: stage.pick(diamond),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: ZERO,
        delay: stage.range(0.25, 2.7),
        life: stage.range(0.6, 1.05),
        size: stage.range(4.5, 10) * scale,
        twinkle: true,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(48);
  for (let i = 0; i < sparkCount; i++) {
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

  stage.cue('cameraSnap', 0.54, 0.45, center.x, 1.3);
  stage.cue('crystalChoir', 0.6, 0.56, center.x, 1.32);
  stage.cue('crystalChoir', 1.5, 0.48, center.x, 1.58);
}

// MARK: - Fun (6)

/** `ghost_boo`: genuine peek-a-boo comedy — eerie quiet mist & drifting whispers build suspense -> giant cheeky
 *  ghost leaps straight out at center with a flash, shake, jump-scare honk-boing, and cheeky giggle tail! */
function ghostBoo(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['👻'];
  stage.script.backdrop = 0.52;
  stage.script.backdropColor = rgb(0.05, 0.03, 0.14);
  const mist = [rgb(0.72, 0.62, 1), rgb(0.58, 0.92, 0.96), white()] as const;
  const center: Point = { x: width / 2, y: height * 0.44 };
  const booAt = 0.88;

  stage.vignette(0.05, mist[0], 0.3, 2.9);
  const smokeCount = stage.count(28);
  for (let i = 0; i < smokeCount; i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: stage.pick(mist),
        origin: { x: width * stage.unit(), y: height * stage.range(0.2, 0.9) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(15, 45) * scale },
        delay: stage.range(0, 1.4),
        life: stage.range(1.8, 2.8),
        size: stage.range(42, 86) * scale,
      }),
    );
  }
  stage.cue('vortex', 0.08, 0.46, width * 0.4, 1.38);
  stage.haptic('swell', 0.15, 0.34, 0.25, 0.68);

  // Act 2: BOO!!
  stage.flash(booAt, mist[1], 0.38, 0.24);
  stage.shake(booAt, 9.5, 0.32, 34);
  stage.haptic('thud', booAt, 0.92, 0.78, 0.16);
  stage.light(
    makeParticle({
      kind: 'ring',
      color: mist[1],
      origin: center,
      velocity: ZERO,
      delay: booAt,
      life: 0.72,
      size: 220 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: { x: center.x, y: center.y + 110 * scale },
      velocity: ZERO,
      delay: booAt - 0.04,
      life: 1.9,
      size: 138 * scale,
      trail: 0,
      beats: [0.06, 0.58],
      motion: { kind: 'spring', target: center, stiffness: 9.5, damping: 4.0 },
    }),
  );
  stage.cue('honk', booAt, 0.78, center.x, 0.82);
  stage.cue('boing', booAt + 0.08, 0.68, center.x, 0.95);

  // Act 3: Playful mini-ghosts swoop away giggling.
  const ghostCount = Math.max(5, stage.count(10));
  for (let i = 0; i < ghostCount; i++) {
    const fromLeft = stage.chance(0.5);
    const startX = fromLeft ? -48 * scale : width + 48 * scale;
    const endX = fromLeft ? width + 55 * scale : -55 * scale;
    const y0 = height * stage.range(0.18, 0.78);
    const c1: Point = { x: width * stage.range(0.2, 0.45), y: y0 + stage.range(-95, 95) * scale };
    const c2: Point = { x: width * stage.range(0.55, 0.8), y: y0 + stage.range(-95, 95) * scale };
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: white(),
        origin: { x: startX, y: y0 },
        velocity: ZERO,
        delay: booAt + stage.range(0.15, 1.0),
        life: stage.range(1.5, 2.2),
        size: stage.range(42, 70) * scale,
        trail: 0,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'bezier',
          control1: c1,
          control2: c2,
          target: { x: endX, y: y0 + stage.range(-50, 50) * scale },
        },
      }),
    );
  }
  const sparkCount = stage.count(40);
  for (let i = 0; i < sparkCount; i++) {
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
  stage.cue('laughChime', booAt + 0.48, 0.56, width * 0.62, 1.22);
}

/** `popcorn_pop`: cinema kernel popper — accelerating pitch-ramping pops with crisp staccato tactile ticks,
 *  buttery golden aroma glow, bouncy popcorn kernels, and warm tumbling flakes. */
function popcornPop(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['🍿'];
  const butter = [
    rgb(1, 0.92, 0.64),
    rgb(1, 0.8, 0.3),
    rgb(1, 0.97, 0.86),
    rgb(0.92, 0.24, 0.22),
  ] as const;
  stage.back(
    makeParticle({
      kind: 'glow',
      color: butter[1],
      origin: { x: width / 2, y: height * 0.92 },
      velocity: ZERO,
      delay: 0.05,
      life: 2.8,
      size: 220 * scale,
    }),
  );

  const kernelCount = Math.max(10, stage.count(22));
  for (let i = 0; i < kernelCount; i++) {
    const x = width * stage.range(0.15, 0.85);
    const popTime = stage.range(0.05, 1.75);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_YELLOW,
        origin: { x, y: height * 0.89 },
        velocity: { dx: stage.range(-115, 115) * scale, dy: -height * stage.range(0.72, 1.12) },
        gravity: height * 1.18,
        delay: popTime,
        life: stage.range(1.6, 2.3),
        size: stage.range(32, 54) * scale,
        trail: 0,
        spin: stage.range(-5, 5),
        phase: stage.range(0, 6.28),
        motion: { kind: 'bounce', floorY: height * 0.9, restitution: 0.56 },
      }),
    );
  }
  const flakeCount = stage.count(92);
  for (let i = 0; i < flakeCount; i++) {
    const x = width * stage.range(0.15, 0.85);
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(butter),
        origin: { x, y: height * 0.95 },
        velocity: { dx: stage.range(-135, 135) * scale, dy: -height * stage.range(0.58, 0.98) },
        gravity: height * 1.1,
        drag: 0.68,
        delay: stage.range(0.05, 1.85),
        life: stage.range(1.4, 2.1),
        size: stage.range(4.5, 9) * scale,
        trail: 1,
        spin: stage.range(-6, 6),
        flip: stage.range(1, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  const popTimes = [0.1, 0.36, 0.58, 0.76, 0.92, 1.06, 1.18, 1.32, 1.48, 1.66];
  for (let step = 0; step < popTimes.length; step++) {
    const t = popTimes[step]!;
    const px = width * stage.range(0.2, 0.8);
    stage.cue('pop', t, stage.range(0.62, 0.95), px, 0.78 + step * 0.075);
    stage.haptic('tap', t, 0.36 + step * 0.04, 0.9, 0.03);
    stage.light(
      makeParticle({
        kind: 'flash',
        color: butter[0],
        origin: { x: px, y: height * 0.86 },
        velocity: ZERO,
        delay: t,
        life: 0.14,
        size: 36 * scale,
      }),
    );
  }
  stage.cue('boing', 1.82, 0.56, width / 2, 1.24);
}

/** `make_it_rain`: bottom-center cash-flick fan launch with rapid papery flutter snaps, soaring banknotes,
 *  fluttering green-and-gold bills, punchy swagger bass drop, and crisp bill-flick flutter haptics. */
function makeItRain(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['💸', '💵'];
  const cash = [rgb(0.16, 0.76, 0.36), rgb(0.44, 0.9, 0.52), rgb(1, 0.84, 0.28)] as const;
  const flickOrigin: Point = { x: width / 2, y: height * 0.94 };
  stage.vignette(0.1, cash[0], 0.2, 2.9);

  const billGlyphs = Math.max(10, stage.count(22));
  for (let idx = 0; idx < billGlyphs; idx++) {
    const isWinged = idx % 2 === 0;
    const angle = -Math.PI / 2 + stage.range(-0.58, 0.58);
    const speed = height * stage.range(0.75, 1.15);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_GREEN,
        origin: flickOrigin,
        velocity: { dx: Math.cos(angle) * speed * 0.55, dy: Math.sin(angle) * speed },
        gravity: height * 0.48,
        drag: 1.2,
        delay: idx * 0.055,
        life: stage.range(2.2, 2.9),
        size: stage.range(38, 58) * scale,
        trail: isWinged ? 0 : 1,
        spin: stage.range(-2.6, 2.6),
        sway: stage.range(14, 32) * scale,
        swayRate: stage.range(2.0, 3.6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const billCount = stage.count(82);
  for (let i = 0; i < billCount; i++) {
    const angle = -Math.PI / 2 + stage.range(-0.72, 0.72);
    const speed = height * stage.range(0.65, 1.05);
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: stage.pick(cash),
        origin: flickOrigin,
        velocity: { dx: Math.cos(angle) * speed * 0.65, dy: Math.sin(angle) * speed },
        gravity: height * 0.34,
        drag: 1.65,
        delay: stage.range(0, 1.25),
        life: stage.range(2.2, 3.0),
        size: stage.range(6.5, 10.5) * scale,
        trail: 7,
        spin: stage.range(-4, 4),
        flip: stage.range(1.4, 3.4),
        sway: stage.range(14, 28) * scale,
        swayRate: stage.range(2.2, 4.0),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const starCount = stage.count(32);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: cash[2],
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.9) },
        velocity: ZERO,
        delay: stage.range(0.2, 2.5),
        life: stage.range(0.5, 0.9),
        size: stage.range(4, 8.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('flutter', 0.04, 0.82, width * 0.45, 1.1);
  stage.cue('bassDrop', 0.14, 0.72, width / 2, 0.94);
  stage.cue('flutter', 0.62, 0.74, width * 0.58, 1.25);
  stage.cue('clink', 1.35, 0.52, width / 2, 1.35);
  stage.haptic('flutter', 0.04, 0.48, 0.78, 0.42);
  stage.haptic('thud', 0.14, 0.72, 0.35, 0.16);
  stage.haptic('flutter', 0.62, 0.42, 0.82, 0.38);
}

/** `silly_honk`: comedic circus timing — deadpan pause -> double pitch-stepped clown honk -> wild rainbow
 *  streamers, bouncy goofy faces, bubbly giggle cascade, and playful slapstick haptics. */
function sillyHonk(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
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
      delay: 0.16,
      life: 1.85,
      size: 145 * scale,
      spin: 0.9,
      phase: stage.range(0, 6.28),
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: { x: center.x, y: center.y + 85 * scale },
      velocity: ZERO,
      delay: 0.12,
      life: 2.4,
      size: 102 * scale,
      trail: 0,
      spin: 0.35,
      beats: [0.22, 0.78, 1.32],
      motion: { kind: 'spring', target: center, stiffness: 9.0, damping: 3.6 },
    }),
  );
  const bouncyCount = Math.max(4, stage.count(8));
  for (let i = 0; i < bouncyCount; i++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(120, 260) * scale;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: white(),
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 90 * scale },
        gravity: height * 0.7,
        delay: 0.25 + stage.range(0, 0.6),
        life: stage.range(1.6, 2.2),
        size: stage.range(34, 52) * scale,
        trail: 1,
        spin: stage.range(-5, 5),
        motion: { kind: 'bounce', floorY: height * 0.88, restitution: 0.68 },
      }),
    );
  }
  const confettiCount = stage.count(95);
  for (let i = 0; i < confettiCount; i++) {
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

  stage.cue('honk', 0.16, 0.86, center.x, 0.88);
  stage.haptic('tap', 0.16, 0.68, 0.5, 0.06);
  stage.cue('cannon', 0.32, 0.74, center.x, 1.15);
  stage.cue('honk', 0.78, 0.82, width * 0.35, 1.26);
  stage.haptic('tap', 0.78, 0.72, 0.65, 0.06);
  stage.cue('boing', 1.28, 0.7, width * 0.65, 1.12);
  stage.cue('laughChime', 1.48, 0.6, center.x, 1.15);
}

/** `freeze`: flash-freeze glacial snap — creeping icy perimeter vignette, hexagonal crystal frost tiles locking
 *  in from the screen edges, 6-arm snow crystals, glassy crackle audio, and razor-sharp frost-snap haptics. */
function freeze(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.48;
  stage.script.backdropColor = rgb(0.03, 0.12, 0.26);
  const ice = [white(), rgb(0.72, 0.92, 1), rgb(0.36, 0.78, 1)] as const;

  stage.flash(0.1, ice[1], 0.44, 0.26);
  stage.vignette(0.08, ice[2], 0.48, 3.1);
  stage.shake(0.1, 5.5, 0.24, 40);

  const edgeCount = stage.count(38);
  for (let edge = 0; edge < edgeCount; edge++) {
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
    const delay = 0.06 + edge * 0.022;
    stage.back(
      makeParticle({
        kind: 'glow',
        color: stage.pick(ice),
        origin: { x, y },
        velocity: ZERO,
        delay,
        life: stage.range(2.4, 3.2),
        size: stage.range(52, 105) * scale,
      }),
    );
    stage.light(
      makeParticle({
        kind: 'hex',
        color: stage.pick(ice),
        origin: { x, y },
        velocity: ZERO,
        delay,
        life: stage.range(2.0, 2.8),
        size: stage.range(14, 28) * scale,
        spin: stage.range(-0.4, 0.4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const flakeCount = stage.count(88);
  for (let index = 0; index < flakeCount; index++) {
    stage.front(
      makeParticle({
        kind: 'flake',
        color: stage.pick(ice),
        origin: { x: width * stage.unit(), y: height * stage.unit() },
        velocity: { dx: stage.range(-16, 16) * scale, dy: stage.range(-12, 24) * scale },
        delay: stage.range(0.08, 1.3),
        life: stage.range(2.0, 2.9),
        size: stage.range(4.0, 9.0) * scale,
        twinkle: index % 2 === 0,
        spin: stage.range(-1.4, 1.4),
        sway: stage.range(4, 12) * scale,
        swayRate: stage.range(1, 2.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const shardCount = stage.count(36);
  for (let i = 0; i < shardCount; i++) {
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(ice),
        origin: { x: width * stage.unit(), y: height * stage.unit() },
        velocity: ZERO,
        delay: stage.range(0.12, 2.2),
        life: stage.range(0.65, 1.15),
        size: stage.range(5, 12) * scale,
        twinkle: true,
        spin: stage.range(-1.5, 1.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('ice', 0.1, 0.92, width / 2, 1.05);
  stage.haptic('tap', 0.1, 0.85, 0.98, 0.04);
  stage.cue('zap', 0.16, 0.62, width * 0.35, 1.35);
  stage.haptic('flutter', 0.24, 0.42, 0.98, 0.38);
  stage.cue('ice', 0.86, 0.62, width * 0.7, 1.28);
  stage.cue('crystalChoir', 1.15, 0.38, width / 2, 1.45);
}

/** `wind_gust`: purely drawn kinetic gale — sweeping calligraphic silver vortex strokes, horizontal air streaks,
 *  tumbling spring leaves, stereo left-to-right wind rush, and sweeping physical gust-swell haptics. */
function windGust(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  const air = [rgb(0.82, 0.92, 0.98), rgb(0.66, 0.84, 0.96), white()] as const;

  for (let index = 0; index < 4; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: air[index % air.length]!,
        origin: { x: 0, y: height * (0.18 + 0.18 * index) + stage.range(-18, 18) * scale },
        velocity: { dx: 0, dy: stage.range(-10, 10) * scale },
        delay: 0.06 + index * 0.2,
        life: stage.range(2.5, 3.2),
        size: height * stage.range(0.08, 0.14),
        sway: stage.range(18, 36) * scale,
        swayRate: stage.range(2.8, 4.2),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let idx = 0; idx < 3; idx++) {
    const pts: Point[] = [];
    const baseY = height * (0.26 + idx * 0.24);
    for (let step = 0; step <= 16; step++) {
      const u = step / 16;
      const x = -20 + (width + 40) * u + (u > 0.72 ? Math.cos((u - 0.72) * 18) * 18 * scale : 0);
      const y =
        baseY +
        Math.sin(u * 8 + idx) * 32 * scale -
        (u > 0.72 ? Math.sin((u - 0.72) * 18) * 18 * scale : 0);
      pts.push({ x, y });
    }
    stage.stroke(pts, white(), 0.08 + idx * 0.34, 1.35, 3.0 * scale, 0.36, false, true);
  }
  const streakCount = stage.count(95);
  for (let i = 0; i < streakCount; i++) {
    const speed = width * stage.range(1.1, 1.85);
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withAlpha(stage.pick(air), 0.72),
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
  const leafCount = stage.count(32);
  for (let i = 0; i < leafCount; i++) {
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: rgb(0.54, 0.84, 0.5),
        origin: { x: -30 * scale, y: height * stage.range(0.1, 0.9) },
        velocity: { dx: width * stage.range(0.78, 1.28), dy: stage.range(-45, 45) * scale },
        delay: stage.range(0.1, 1.8),
        life: stage.range(1.4, 2.1),
        size: stage.range(6.5, 11) * scale,
        trail: 4,
        spin: stage.range(-7, 7),
        flip: stage.range(1.5, 3.5),
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(18, 36) * scale,
          frequency: stage.range(3.5, 6.5),
        },
      }),
    );
  }

  stage.cue('swoosh', 0.04, 0.72, width * 0.15, 0.92);
  stage.cue('breeze', 0.08, 0.85, width * 0.22, 1.12);
  stage.cue('breeze', 1.12, 0.72, width * 0.82, 1.26);
  stage.cue('windChime', 1.72, 0.44, width * 0.58, 1.22);
  stage.haptic('swell', 0.06, 0.42, 0.25, 0.65);
  stage.haptic('swell', 1.12, 0.34, 0.3, 0.55);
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
