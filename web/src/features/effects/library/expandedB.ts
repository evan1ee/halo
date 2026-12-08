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

const COLOR_BROWN = rgb(0.64, 0.52, 0.37);
const COLOR_RED = rgb(1, 0.23, 0.19);
const COLOR_GREEN = rgb(0.2, 0.78, 0.35);
const COLOR_ORANGE = rgb(1, 0.58, 0);
const COLOR_PURPLE = rgb(0.69, 0.32, 0.87);
const COLOR_YELLOW = rgb(1, 0.8, 0);
const COLOR_PINK = rgb(1, 0.18, 0.33);
const COLOR_MINT = rgb(0, 0.78, 0.75);
const COLOR_INDIGO = rgb(0.35, 0.34, 0.84);

function withAlpha(color: RGBA, a: number): RGBA {
  return { ...color, a };
}

// MARK: - Mood (4)

/** `rainbow`: six glowing spectral prism bands draw smoothly left-to-right across sunlit sky bokeh, scored by an
 *  ascending 6-note major scale, glass choir shimmer, and a gentle sweeping prism swell haptic. */
function rainbow(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  const prism = [
    rgb(1, 0.3, 0.34),
    rgb(1, 0.62, 0.18),
    rgb(1, 0.88, 0.24),
    rgb(0.24, 0.84, 0.48),
    rgb(0.22, 0.72, 1),
    rgb(0.6, 0.42, 1),
  ] as const;
  const archCenter: Point = { x: width / 2, y: height * 0.64 };

  for (let index = 0; index < prism.length; index++) {
    const color = prism[index]!;
    const radius = width * 0.74 - index * 15 * scale;
    const pts: Point[] = [];
    for (let step = 0; step <= 20; step++) {
      const u = step / 20;
      const angle = -Math.PI * 0.94 + u * (Math.PI * 0.88);
      pts.push({
        x: archCenter.x + Math.cos(angle) * radius,
        y: archCenter.y + Math.sin(angle) * radius,
      });
    }
    stage.stroke(pts, color, 0.05 + index * 0.085, 3.4, 11 * scale, 0, true, true);
  }
  const prismWhite: readonly RGBA[] = [...prism, white()];
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(prismWhite),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.14, 0.68) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(6, 16) * scale },
        delay: stage.range(0.2, 1.2),
        life: stage.range(2.2, 3.0),
        size: stage.range(16, 30) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(65);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(prismWhite),
        origin: { x: width * stage.unit(), y: height * stage.range(0.15, 0.72) },
        velocity: { dx: stage.range(-18, 18) * scale, dy: -stage.range(8, 30) * scale },
        delay: stage.range(0.2, 2.2),
        life: stage.range(1.1, 1.8),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }
  const starCount = stage.count(22);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: white(),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.16, 0.65) },
        velocity: ZERO,
        delay: stage.range(0.35, 2.6),
        life: stage.range(0.6, 1.0),
        size: stage.range(4, 8.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.motif([
    [0.08, 1.189, 0.44],
    [0.2, 1.335, 0.46],
    [0.32, 1.498, 0.48],
    [0.44, 1.587, 0.5],
    [0.56, 1.782, 0.54],
    [0.7, 2.0, 0.56],
    [0.88, 2.378, 0.6],
  ]);
  stage.cue('crystalChoir', 0.78, 0.52, width / 2, 1.12);
  stage.haptic('swell', 0.12, 0.28, 0.32, 0.78);
  stage.haptic('tap', 0.88, 0.24, 0.88, 0.03);
}

/** `cozy_steam`: intimate morning café — ceramic cup clink, gentle kettle hiss, curling calligraphic latte-steam
 *  wisps rising over warm espresso bokeh, acoustic morning-jazz chord motif, and cozy warm-mug pulse haptics. */
function cozySteam(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['☕️'];
  const center: Point = { x: width / 2, y: height * 0.62 };
  const warm = [rgb(1, 0.8, 0.5), rgb(0.86, 0.54, 0.28), rgb(1, 0.94, 0.84)] as const;
  stage.vignette(0.12, warm[1], 0.26, 3.4);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: warm[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 3.5,
      size: 215 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_BROWN,
      origin: { x: center.x, y: center.y + 44 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.35,
      size: 96 * scale,
      trail: 0,
      beats: [0.22],
      motion: { kind: 'spring', target: center, stiffness: 5.5, damping: 3.8 },
    }),
  );

  for (let idx = -1; idx <= 1; idx++) {
    const pts: Point[] = [];
    const bx = center.x + idx * 24 * scale;
    for (let step = 0; step <= 14; step++) {
      const u = step / 14;
      pts.push({
        x: bx + Math.sin(u * 8.5 + idx * 1.4) * 18 * scale,
        y: center.y - 42 * scale - u * height * 0.38,
      });
    }
    stage.stroke(pts, warm[2], 0.26 + (idx + 1) * 0.22, 2.3, 3.2 * scale, 0.45, false, false);
  }
  const bokehCount = stage.count(10);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.12, 0.88), y: height * stage.range(0.22, 0.82) },
        velocity: { dx: stage.range(-5, 5) * scale, dy: -stage.range(8, 18) * scale },
        delay: stage.range(0.1, 1.0),
        life: stage.range(2.2, 3.0),
        size: stage.range(14, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const smokeCount = stage.count(44);
  for (let i = 0; i < smokeCount; i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: stage.pick([warm[2], white()]),
        origin: { x: center.x + stage.range(-32, 32) * scale, y: center.y - 26 * scale },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -height * stage.range(0.16, 0.28) },
        delay: stage.range(0.12, 2.1),
        life: stage.range(1.6, 2.4),
        size: stage.range(20, 44) * scale,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(14, 28) * scale,
          frequency: stage.range(1.5, 2.8),
        },
      }),
    );
  }
  const sparkCount = stage.count(30);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(warm),
        origin: { x: width * stage.range(0.15, 0.85), y: height * stage.range(0.25, 0.8) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(15, 42) * scale },
        delay: stage.range(0.2, 2.2),
        life: stage.range(1.2, 2.0),
        size: stage.range(1.2, 2.4) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('clink', 0.22, 0.56, center.x, 0.86);
  stage.cue('steamHiss', 0.34, 0.34, center.x, 0.78);
  stage.motif(
    [
      [0.52, 1.189, 0.42],
      [0.82, 1.498, 0.44],
      [1.12, 1.782, 0.46],
      [1.46, 2.245, 0.48],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('tap', 0.22, 0.32, 0.86, 0.03);
  stage.haptic('pulse', 0.55, 0.22, 0.12, 0.52);
}

/** `sleepy_zzz`: drowsy cloud-bed drift — pillowy lavender twilight bokeh, slow floating Zzz waves,
 *  unique descending drowsy kalimba motif (distinct from `good_night`), and slow rocking sleep haptics. */
function sleepyZzz(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['😴', '💤'];
  stage.script.backdrop = 0.58;
  stage.script.backdropColor = rgb(0.06, 0.04, 0.16);
  const dream = [rgb(0.72, 0.78, 1), rgb(0.86, 0.72, 1), rgb(1, 0.94, 0.7)] as const;
  stage.vignette(0.1, dream[1], 0.24, 3.6);

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: { x: width * 0.48, y: height * 0.58 },
      velocity: ZERO,
      delay: 0.05,
      life: 3.45,
      size: 90 * scale,
      trail: 0,
      beats: [0.5, 1.65],
    }),
  );
  const zCount = Math.max(6, stage.count(12));
  for (let index = 0; index < zCount; index++) {
    const delay = 0.2 + index * 0.24;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: white(),
        origin: { x: width * stage.range(0.45, 0.62), y: height * 0.52 },
        velocity: { dx: stage.range(12, 40) * scale, dy: -height * stage.range(0.14, 0.22) },
        delay,
        life: stage.range(1.8, 2.4),
        size: stage.range(26, 48) * scale,
        trail: 1,
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(12, 24) * scale,
          frequency: stage.range(1.2, 2.2),
        },
      }),
    );
  }
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(dream),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.18, 0.85) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(6, 14) * scale },
        delay: stage.range(0.1, 1.2),
        life: stage.range(2.2, 3.1),
        size: stage.range(18, 36) * scale,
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
        color: stage.pick(dream),
        origin: { x: width * stage.unit(), y: height * stage.range(0.05, 0.82) },
        velocity: ZERO,
        delay: stage.range(0, 1.4),
        life: stage.range(2.2, 3.2),
        size: stage.range(0.9, 2.0) * scale,
        twinkle: true,
      }),
    );
  }
  const cloudCount = stage.count(18);
  for (let i = 0; i < cloudCount; i++) {
    stage.back(
      makeParticle({
        kind: 'smoke',
        color: dream[0],
        origin: { x: width * stage.unit(), y: height * stage.range(0.65, 0.96) },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -stage.range(4, 14) * scale },
        delay: stage.range(0, 1.0),
        life: stage.range(2.6, 3.4),
        size: stage.range(55, 105) * scale,
      }),
    );
  }

  stage.cue('breeze', 0.1, 0.34, width * 0.45, 0.72);
  stage.cue('padSwell', 0.2, 0.34, width / 2, 0.66);
  stage.motif([
    [0.24, 1.122, 0.42],
    [0.72, 1.0, 0.4],
    [1.22, 0.841, 0.38],
    [1.76, 0.749, 0.36],
    [2.34, 0.667, 0.34],
  ]);
  stage.haptic('pulse', 0.48, 0.18, 0.08, 0.52);
  stage.haptic('pulse', 1.65, 0.16, 0.08, 0.56);
}

/** `steam_puff`: boiling cartoon frustration — crimson heat vignette, three escalating pressurized ear-steam jets
 *  with authentic `steamHiss` audio, additive forehead flame bursts, and synced 3-beat shakes + thud haptics. */
function steamPuff(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'studio';
  stage.script.glyphs = ['😤'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const heat = [rgb(1, 0.26, 0.16), rgb(1, 0.58, 0.16)] as const;
  stage.vignette(0.1, heat[0], 0.32, 2.8);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: heat[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 2.9,
      size: 185 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_RED,
      origin: center,
      velocity: ZERO,
      delay: 0,
      life: 2.95,
      size: 110 * scale,
      trail: 0,
      beats: [0.35, 1.05, 1.75],
    }),
  );

  const puffs = [0.35, 1.05, 1.75];
  for (let idx = 0; idx < puffs.length; idx++) {
    const puffTime = puffs[idx]!;
    const power = 1.0 + idx * 0.22;
    stage.shake(puffTime, 5.0 * power, 0.24, 34);
    stage.haptic('thud', puffTime, 0.65 + idx * 0.14, 0.52, 0.24);
    stage.cue('steamHiss', puffTime, 0.78 + idx * 0.08, center.x, 0.92 + idx * 0.16);
    stage.light(
      makeParticle({
        kind: 'flame',
        color: heat[0],
        origin: { x: center.x, y: center.y - 46 * scale },
        velocity: { dx: 0, dy: -58 * scale },
        delay: puffTime,
        life: 0.48,
        size: 22 * scale * power,
        phase: puffTime * 5,
      }),
    );
    for (const dir of [-1.0, 1.0]) {
      const smokeCount = stage.count(14);
      for (let i = 0; i < smokeCount; i++) {
        stage.back(
          makeParticle({
            kind: 'smoke',
            color: white(0.86),
            origin: { x: center.x + dir * 28 * scale, y: center.y + 8 * scale },
            velocity: { dx: dir * stage.range(140, 295) * scale, dy: stage.range(-65, 25) * scale },
            drag: 1.8,
            delay: puffTime + stage.range(0, 0.16),
            life: stage.range(0.8, 1.3),
            size: stage.range(22, 48) * scale,
          }),
        );
      }
      const sparkCount = stage.count(10);
      for (let i = 0; i < sparkCount; i++) {
        stage.light(
          makeParticle({
            kind: 'spark',
            color: stage.pick(heat),
            origin: { x: center.x + dir * 28 * scale, y: center.y + 6 * scale },
            velocity: { dx: dir * stage.range(140, 270) * scale, dy: stage.range(-80, 40) * scale },
            drag: 2.0,
            delay: puffTime + stage.range(0, 0.12),
            life: stage.range(0.45, 0.8),
            size: stage.range(1.6, 3.0) * scale,
            twinkle: true,
          }),
        );
      }
    }
  }
  stage.cue('fire', 0.3, 0.52, center.x, 0.95);
  stage.cue('bassDrop', 1.75, 0.62, center.x, 1.05);
}

// MARK: - Nature & Seasons (5)

/** `ocean_wave`: purely drawn coastal surf — rolling turquoise wave ribbons, cresting sea spray, bubbly surf wash,
 *  stereo ocean splashes, and rising-and-crashing physical ocean-swell haptics! */
function oceanWave(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  const sea = [rgb(0.06, 0.54, 0.84), rgb(0.14, 0.78, 0.84), rgb(0.66, 0.95, 0.99), white()] as const;
  stage.vignette(0.12, sea[0], 0.24, 3.4);

  for (let index = 0; index < 5; index++) {
    stage.back(
      makeParticle({
        kind: 'ribbon',
        color: sea[index % 3]!,
        origin: { x: 0, y: height * (0.38 + index * 0.105) },
        velocity: { dx: 0, dy: -height * stage.range(0.05, 0.095) },
        delay: index * 0.18,
        life: stage.range(2.8, 3.4),
        size: height * stage.range(0.16, 0.25),
        sway: stage.range(16, 32) * scale,
        swayRate: stage.range(1.6, 2.6),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let idx = 0; idx < 2; idx++) {
    const pts: Point[] = [];
    const baseY = height * (0.48 + idx * 0.14);
    for (let step = 0; step <= 14; step++) {
      const u = step / 14;
      pts.push({ x: -10 + (width + 20) * u, y: baseY + Math.sin(u * 7.5 + idx) * 22 * scale });
    }
    stage.stroke(pts, white(), 0.2 + idx * 0.78, 1.45, 3.8 * scale, 0.42, true, true);
  }
  const bubbleCount = stage.count(58);
  for (let i = 0; i < bubbleCount; i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick([sea[2], white()]),
        origin: { x: width * stage.unit(), y: height * stage.range(0.45, 1.02) },
        velocity: { dx: stage.range(-25, 35) * scale, dy: -height * stage.range(0.14, 0.3) },
        delay: stage.range(0.15, 2.0),
        life: stage.range(1.4, 2.2),
        size: stage.range(4, 12) * scale,
        sway: stage.range(6, 16) * scale,
        swayRate: stage.range(2, 4),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sprayCount = stage.count(68);
  for (let i = 0; i < sprayCount; i++) {
    stage.front(
      makeParticle({
        kind: 'drop',
        color: withAlpha(stage.pick([sea[2], white()]), 0.78),
        origin: { x: width * stage.unit(), y: height * stage.range(0.32, 0.68) },
        velocity: { dx: stage.range(40, 145) * scale, dy: -stage.range(65, 170) * scale },
        gravity: height * 0.46,
        delay: stage.range(0.2, 2.0),
        life: stage.range(0.8, 1.4),
        size: stage.range(1.4, 2.6) * scale,
        trail: 0.05,
      }),
    );
  }

  stage.cue('splash', 0.12, 0.86, width * 0.28, 0.92);
  stage.cue('breeze', 0.24, 0.46, width / 2, 0.96);
  stage.cue('splash', 1.02, 0.74, width * 0.72, 1.08);
  stage.cue('fizz', 1.35, 0.5, width * 0.62, 1.05);
  stage.haptic('swell', 0.06, 0.48, 0.14, 0.72);
  stage.haptic('swell', 0.96, 0.42, 0.18, 0.68);
  stage.haptic('flutter', 1.55, 0.2, 0.72, 0.35);
}

/** `dandelion_wishes`: purely drawn sunlit meadow — handcrafted parachute pappus dandelion seeds lifting off on
 *  gentle Bezier breeze currents from bottom-left, wistful wish melody, papery air rustle, and whisper flutter haptics. */
function dandelionWishes(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  const wish = [white(), rgb(1, 0.97, 0.84), rgb(0.9, 0.96, 1)] as const;
  const origin: Point = { x: width * 0.15, y: height * 0.76 };

  stage.back(
    makeParticle({
      kind: 'glow',
      color: wish[1],
      origin,
      velocity: ZERO,
      delay: 0,
      life: 3.1,
      size: 165 * scale,
    }),
  );
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(wish),
        origin: { x: width * stage.range(0.1, 0.92), y: height * stage.range(0.12, 0.84) },
        velocity: { dx: stage.range(10, 26) * scale, dy: -stage.range(6, 16) * scale },
        delay: stage.range(0.1, 1.1),
        life: stage.range(2.3, 3.2),
        size: stage.range(16, 32) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const seedCount = stage.count(48);
  for (let i = 0; i < seedCount; i++) {
    const startPt: Point = {
      x: origin.x + stage.range(-22, 32) * scale,
      y: origin.y + stage.range(-32, 22) * scale,
    };
    const c1: Point = { x: width * stage.range(0.32, 0.56), y: height * stage.range(0.32, 0.66) };
    const c2: Point = { x: width * stage.range(0.62, 0.88), y: height * stage.range(0.12, 0.48) };
    const endPt: Point = {
      x: width * stage.range(0.95, 1.15),
      y: height * stage.range(-0.08, 0.42),
    };
    stage.front(
      makeParticle({
        kind: 'butterfly',
        color: stage.pick(wish),
        origin: startPt,
        velocity: ZERO,
        delay: stage.range(0, 1.55),
        life: stage.range(2.3, 3.2),
        size: stage.range(9.5, 16.5) * scale,
        trail: 3,
        spin: stage.range(-0.4, 0.4),
        swayRate: stage.range(1.2, 2.2),
        phase: stage.range(0, 6.28),
        motion: { kind: 'bezier', control1: c1, control2: c2, target: endPt },
      }),
    );
  }
  const starCount = stage.count(28);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: wish[1],
        origin: { x: width * stage.range(0.15, 0.95), y: height * stage.range(0.12, 0.78) },
        velocity: ZERO,
        delay: stage.range(0.4, 2.8),
        life: stage.range(0.6, 1.0),
        size: stage.range(4, 8) * scale,
        spin: stage.range(-1.5, 1.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('breeze', 0.04, 0.5, width * 0.22, 1.15);
  stage.cue('flutter', 0.16, 0.34, width * 0.32, 1.35);
  stage.motif([
    [0.24, 2.0, 0.38],
    [0.56, 2.245, 0.4],
    [0.9, 2.52, 0.44],
    [1.3, 2.996, 0.46],
    [1.76, 3.364, 0.44],
  ]);
  stage.haptic('flutter', 0.14, 0.18, 0.65, 0.34);
  stage.haptic('pulse', 1.3, 0.16, 0.32, 0.36);
}

/** `lucky_clovers`: purely drawn Irish charm — swirling 4-leaf clovers and gleaming gold coins spiral into a
 *  radiant golden luck bloom, scored by a jaunty Celtic pentatonic jig motif and lucky sparkle haptics. */
function luckyClovers(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  const emerald = [
    rgb(0.12, 0.78, 0.36),
    rgb(0.34, 0.9, 0.46),
    rgb(0.08, 0.58, 0.26),
    rgb(1, 0.86, 0.3),
  ] as const;
  const center: Point = { x: width / 2, y: height * 0.45 };
  stage.vignette(0.12, emerald[0], 0.2, 3.1);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: emerald[3],
      origin: center,
      velocity: ZERO,
      delay: 0.45,
      life: 2.4,
      size: 175 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: emerald[3],
      origin: center,
      velocity: ZERO,
      delay: 0.72,
      life: 0.85,
      size: 175 * scale,
    }),
  );
  const cloverCount = stage.count(86);
  for (let index = 0; index < cloverCount; index++) {
    const isCoin = index % 4 === 0;
    stage.front(
      makeParticle({
        kind: 'confetti',
        color: isCoin ? emerald[3] : stage.pick(emerald),
        origin: { x: width * stage.range(-0.08, 0.9), y: height * stage.range(-0.05, 0.88) },
        velocity: { dx: width * stage.range(0.2, 0.42), dy: stage.range(-22, 58) * scale },
        delay: stage.range(0, 1.7),
        life: stage.range(2.0, 2.9),
        size: stage.range(7.5, 13.5) * scale,
        trail: isCoin ? 6 : 5,
        spin: stage.range(-4, 4),
        flip: stage.range(1.0, 2.4),
        phase: stage.range(0, 6.28),
        motion: {
          kind: 'wave',
          amplitude: stage.range(12, 24) * scale,
          frequency: stage.range(1.8, 3.2),
        },
      }),
    );
  }
  const starCount = stage.count(30);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: emerald[3],
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.88) },
        velocity: ZERO,
        delay: stage.range(0.25, 2.7),
        life: stage.range(0.55, 0.95),
        size: stage.range(4.5, 9.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('breeze', 0.05, 0.4, width * 0.25, 1.1);
  stage.motif([
    [0.16, 1.335, 0.46],
    [0.32, 1.682, 0.5],
    [0.48, 2.0, 0.52],
    [0.64, 2.245, 0.54],
    [0.8, 2.0, 0.5],
    [1.0, 2.67, 0.62],
  ]);
  stage.cue('sparklePing', 0.72, 0.56, center.x, 1.32);
  stage.haptic('flutter', 0.2, 0.22, 0.8, 0.32);
  stage.haptic('tap', 0.72, 0.36, 0.92, 0.04);
}

/** `spooky_bats`: gothic Halloween cinema — luminous harvest moon orb, purely drawn flapping gothic bats swooping
 *  past on Bezier arcs, eerie violet lightning flicker, papery wing flutters, distant thunder, and eerie startle haptics. */
function spookyBats(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🎃'];
  stage.script.backdrop = 0.68;
  stage.script.backdropColor = rgb(0.06, 0.02, 0.12);
  const moon: Point = { x: width * 0.72, y: height * 0.22 };
  const halloween = [rgb(1, 0.52, 0.1), rgb(0.66, 0.28, 0.94), rgb(1, 0.82, 0.34)] as const;

  stage.back(
    makeParticle({
      kind: 'orb',
      color: halloween[2],
      origin: moon,
      velocity: ZERO,
      delay: 0.04,
      life: 3.5,
      size: 54 * scale,
      trail: 0,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_ORANGE,
      origin: { x: width / 2, y: height * 0.76 },
      velocity: ZERO,
      delay: 0.1,
      life: 3.25,
      size: 84 * scale,
      trail: 0,
      beats: [0.55, 1.55],
    }),
  );
  const batCount = Math.max(10, stage.count(22));
  for (let i = 0; i < batCount; i++) {
    const fromLeft = stage.chance(0.5);
    const y0 = height * stage.range(0.12, 0.64);
    const startPt: Point = { x: fromLeft ? -35 * scale : width + 35 * scale, y: y0 };
    const endPt: Point = {
      x: fromLeft ? width + 40 * scale : -40 * scale,
      y: y0 - stage.range(20, 90) * scale,
    };
    const c1: Point = { x: width * stage.range(0.25, 0.45), y: y0 + stage.range(-80, 60) * scale };
    const c2: Point = { x: width * stage.range(0.55, 0.78), y: y0 + stage.range(-90, 50) * scale };
    stage.front(
      makeParticle({
        kind: 'butterfly',
        color: rgb(0.08, 0.04, 0.14),
        origin: startPt,
        velocity: ZERO,
        delay: stage.range(0.05, 1.65),
        life: stage.range(1.5, 2.3),
        size: stage.range(16, 28) * scale,
        trail: 1,
        spin: stage.range(-0.25, 0.25),
        flip: stage.range(6.5, 9.5),
        swayRate: 2.4,
        phase: stage.range(0, 6.28),
        motion: { kind: 'bezier', control1: c1, control2: c2, target: endPt },
      }),
    );
  }
  stage.flash(0.56, halloween[1], 0.24, 0.16);
  stage.vignette(0.1, halloween[1], 0.3, 3.2);
  const sparkCount = stage.count(50);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(halloween),
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.9) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(20, 65) * scale },
        delay: stage.range(0.1, 2.3),
        life: stage.range(0.8, 1.5),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('flutter', 0.12, 0.65, width * 0.25, 0.82);
  stage.cue('thunder', 0.56, 0.78, width * 0.7, 0.92);
  stage.cue('vortex', 1.25, 0.44, width * 0.5, 0.8);
  stage.haptic('flutter', 0.14, 0.32, 0.7, 0.36);
  stage.haptic('thud', 0.56, 0.72, 0.24, 0.38);
}

/** `holiday_lights`: purely drawn festive winter magic — three draped catenary cord garlands with sequential
 *  glowing multi-color bulbs, warm holiday bokeh, 6-arm snow crystals, festive glockenspiel motif, and twinkle taps. */
function holidayLights(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.6;
  stage.script.backdropColor = rgb(0.03, 0.06, 0.11);
  const bulbs = [
    rgb(1, 0.24, 0.24),
    rgb(0.18, 0.88, 0.42),
    rgb(1, 0.82, 0.24),
    rgb(0.36, 0.78, 1),
  ] as const;

  const perRow = Math.max(6, stage.count(14));
  for (let row = 0; row < 3; row++) {
    const baseY = height * (0.14 + row * 0.16);
    const cordPts: Point[] = [];
    for (let idx = 0; idx < perRow; idx++) {
      const u = idx / Math.max(1, perRow - 1);
      const x = width * (0.04 + u * 0.92);
      const drape = Math.sin(u * Math.PI) * 34 * scale;
      const color = bulbs[(idx + row) % bulbs.length]!;
      const pt: Point = { x, y: baseY + drape };
      cordPts.push(pt);
      const delay = row * 0.16 + u * 0.35;
      stage.back(
        makeParticle({
          kind: 'glow',
          color,
          origin: pt,
          velocity: ZERO,
          delay,
          life: 3.2,
          size: 32 * scale,
        }),
      );
      stage.light(
        makeParticle({
          kind: 'spark',
          color,
          origin: pt,
          velocity: ZERO,
          delay,
          life: 3.2,
          size: stage.range(3.4, 5.0) * scale,
          twinkle: true,
        }),
      );
    }
    stage.stroke(cordPts, rgb(0.75, 0.66, 0.46), row * 0.15, 3.3, 1.6 * scale, 0, false, false);
  }
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(bulbs),
        origin: { x: width * stage.range(0.06, 0.94), y: height * stage.range(0.1, 0.72) },
        velocity: { dx: 0, dy: stage.range(4, 12) * scale },
        delay: stage.range(0.2, 1.0),
        life: stage.range(2.4, 3.2),
        size: stage.range(14, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const flakeCount = stage.count(58);
  for (let index = 0; index < flakeCount; index++) {
    const crystal = index % 4 === 0;
    stage.front(
      makeParticle({
        kind: 'flake',
        color: white(),
        origin: { x: width * stage.unit(), y: -stage.range(10, 120) * scale },
        velocity: { dx: stage.range(-14, 14) * scale, dy: height * stage.range(0.16, 0.28) },
        delay: stage.range(0, 1.8),
        life: stage.range(2.2, 3.0),
        size: (crystal ? stage.range(5.5, 9) : stage.range(2.2, 4.4)) * scale,
        twinkle: crystal,
        spin: crystal ? stage.range(-1.2, 1.2) : 0,
        sway: stage.range(8, 18) * scale,
        swayRate: stage.range(1.4, 2.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.motif([
    [0.12, 1.498, 0.48],
    [0.28, 1.498, 0.48],
    [0.44, 1.498, 0.54],
    [0.76, 1.498, 0.5],
    [0.94, 1.782, 0.56],
    [1.14, 1.189, 0.52],
    [1.32, 1.335, 0.52],
    [1.52, 1.498, 0.6],
  ]);
  stage.cue('crystalChoir', 1.5, 0.36, width / 2, 1.2);
  stage.haptic('tap', 0.12, 0.22, 0.92, 0.03);
  stage.haptic('tap', 0.44, 0.24, 0.94, 0.03);
  stage.haptic('tap', 1.52, 0.26, 0.94, 0.03);
}

// MARK: - Magic (4)

/** `crystal_aura`: mystic divination — orbiting translucent hexagonal arcane rune tiles, expanding violet-cyan
 *  energy rings, resonant crystal choir + temple gong, and pulsing mystical energy haptics. */
function crystalAura(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🔮'];
  stage.script.backdrop = 0.66;
  stage.script.backdropColor = rgb(0.05, 0.02, 0.15);
  const center: Point = { x: width / 2, y: height * 0.46 };
  const mystic = [rgb(0.68, 0.36, 1), rgb(0.32, 0.84, 1), rgb(1, 0.48, 0.9), white()] as const;
  stage.vignette(0.1, mystic[0], 0.28, 3.4);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: mystic[0],
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.5,
      size: 205 * scale,
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_PURPLE,
      origin: center,
      velocity: ZERO,
      delay: 0.05,
      life: 3.45,
      size: 102 * scale,
      trail: 0,
      beats: [0.5, 1.4, 2.3],
    }),
  );
  const ringTimes = [0.4, 1.0, 1.6, 2.2];
  for (let i = 0; i < ringTimes.length; i++) {
    const t = ringTimes[i]!;
    stage.light(
      makeParticle({
        kind: 'ring',
        color: mystic[i % mystic.length]!,
        origin: center,
        velocity: ZERO,
        delay: t,
        life: 1.2,
        size: 205 * scale,
      }),
    );
    stage.haptic('pulse', t, 0.28 + (i % 2) * 0.08, 0.45, 0.28);
  }
  const hexCount = stage.count(12);
  for (let idx = 0; idx < hexCount; idx++) {
    const angle = (idx / 12) * 2 * Math.PI;
    stage.light(
      makeParticle({
        kind: 'hex',
        color: mystic[idx % 3]!,
        origin: center,
        velocity: ZERO,
        delay: 0.15 + idx * 0.06,
        life: 2.7,
        size: stage.range(10, 16) * scale,
        spin: idx % 2 === 0 ? 1.2 : -1.2,
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: stage.range(72, 132) * scale,
          radialVelocity: 4 * scale,
          angularVelocity: idx % 2 === 0 ? 1.0 : -0.85,
        },
      }),
    );
  }
  const sparkCount = stage.count(72);
  for (let i = 0; i < sparkCount; i++) {
    const angle = stage.range(0, Math.PI * 2);
    const reach = stage.range(42, 168) * scale;
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(mystic),
        origin: center,
        velocity: ZERO,
        delay: stage.range(0.1, 1.9),
        life: stage.range(1.4, 2.3),
        size: stage.range(1.5, 3.0) * scale,
        twinkle: true,
        phase: angle,
        motion: {
          kind: 'orbital',
          center,
          startRadius: reach,
          radialVelocity: stage.range(-12, 18) * scale,
          angularVelocity: stage.range(1.4, 2.8),
        },
      }),
    );
  }
  const shardCount = stage.count(24);
  for (let i = 0; i < shardCount; i++) {
    stage.light(
      makeParticle({
        kind: 'shard',
        color: stage.pick(mystic),
        origin: { x: width * stage.unit(), y: height * stage.range(0.12, 0.85) },
        velocity: ZERO,
        delay: stage.range(0.2, 2.7),
        life: stage.range(0.6, 1.0),
        size: stage.range(4.5, 9.5) * scale,
        twinkle: true,
        spin: stage.range(-2.5, 2.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('gong', 0.1, 0.42, center.x, 1.18);
  stage.cue('padSwell', 0.22, 0.46, center.x, 0.88);
  stage.cue('crystalChoir', 0.72, 0.56, center.x, 1.04);
  stage.cue('sparklePing', 1.6, 0.5, center.x, 1.38);
}

/** `magic_wand`: wand sweeps along an S-curve leaving a glowing calligraphic ribbon & stardust locked to its EXACT
 *  Bezier trajectory, culminating in a dazzling tip supernova, ascending Lydian magic motif, and wand-flick haptics. */
function magicWand(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🪄'];
  stage.script.backdrop = 0.5;
  stage.script.backdropColor = rgb(0.04, 0.03, 0.14);
  const magic = [rgb(1, 0.88, 0.36), rgb(0.72, 0.5, 1), rgb(0.42, 0.88, 1), white()] as const;

  const sweepStart: Point = { x: width * 0.12, y: height * 0.68 };
  const sweepEnd: Point = { x: width * 0.82, y: height * 0.28 };
  const burstAt = 0.76;
  const c1: Point = { x: width * 0.32, y: height * 0.24 };
  const c2: Point = { x: width * 0.62, y: height * 0.52 };

  const cubicPt = (t: number): Point => {
    const mt = 1 - t;
    return {
      x:
        mt * mt * mt * sweepStart.x +
        3 * mt * mt * t * c1.x +
        3 * mt * t * t * c2.x +
        t * t * t * sweepEnd.x,
      y:
        mt * mt * mt * sweepStart.y +
        3 * mt * mt * t * c1.y +
        3 * mt * t * t * c2.y +
        t * t * t * sweepEnd.y,
    };
  };
  const ribbonPts: Point[] = [];
  for (let step = 0; step <= 22; step++) {
    ribbonPts.push(cubicPt(step / 22));
  }
  stage.stroke(ribbonPts, magic[0], 0.05, 1.7, 4.2 * scale, 0.48, true, true);

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: white(),
      origin: sweepStart,
      velocity: ZERO,
      delay: 0.05,
      life: burstAt + 0.38,
      size: 78 * scale,
      trail: 0,
      spin: -0.5,
      motion: { kind: 'bezier', control1: c1, control2: c2, target: sweepEnd },
    }),
  );

  const trailCount = stage.count(95);
  for (let i = 0; i < trailCount; i++) {
    const u = stage.unit();
    const base = cubicPt(u);
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(magic),
        origin: { x: base.x + stage.range(-12, 12) * scale, y: base.y + stage.range(-12, 12) * scale },
        velocity: { dx: stage.range(-35, 35) * scale, dy: stage.range(-20, 60) * scale },
        gravity: 40 * scale,
        drag: 1.2,
        delay: 0.06 + u * burstAt,
        life: stage.range(1.1, 2.0),
        size: stage.range(1.6, 3.4) * scale,
        twinkle: true,
      }),
    );
  }
  stage.light(
    makeParticle({
      kind: 'flash',
      color: magic[0],
      origin: sweepEnd,
      velocity: ZERO,
      delay: burstAt,
      life: 0.45,
      size: 170 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: magic[1],
      origin: sweepEnd,
      velocity: ZERO,
      delay: burstAt,
      life: 0.85,
      size: 195 * scale,
    }),
  );
  const burstCount = stage.count(38);
  for (let index = 0; index < burstCount; index++) {
    const angle = stage.range(0, Math.PI * 2);
    const speed = stage.range(70, 250) * scale;
    stage.light(
      makeParticle({
        kind: index % 2 === 0 ? 'shard' : 'star',
        color: stage.pick(magic),
        origin: sweepEnd,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        drag: 1.8,
        delay: burstAt + stage.range(0, 0.18),
        life: stage.range(0.9, 1.65),
        size: stage.range(5, 11.5) * scale,
        twinkle: true,
        spin: stage.range(-3, 3),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('swoosh', 0.08, 0.72, width * 0.25, 1.25);
  stage.haptic('swell', 0.08, 0.32, 0.7, 0.62);
  stage.cue('sparklePing', burstAt, 0.86, sweepEnd.x, 1.38);
  stage.haptic('thud', burstAt, 0.68, 0.92, 0.12);
  stage.motif(
    [
      [burstAt + 0.06, 1.189, 0.48],
      [burstAt + 0.16, 1.498, 0.52],
      [burstAt + 0.26, 1.682, 0.56],
      [burstAt + 0.36, 1.782, 0.58],
      [burstAt + 0.48, 2.245, 0.62],
      [burstAt + 0.62, 2.378, 0.66],
    ],
    'notePluck',
    sweepEnd.x,
  );
}

/** `ufo_beam`: complete 3-act sci-fi encounter — saucer zooms in & hovers -> neon tractor beam snaps on levitating
 *  alien orbs & humming vortex -> Act 3 saucer zips away into hyperspace! */
function ufoBeam(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.glyphs = ['🛸'];
  stage.script.backdrop = 0.62;
  stage.script.backdropColor = rgb(0.02, 0.06, 0.1);
  const hover: Point = { x: width * 0.5, y: height * 0.24 };
  const alien = [rgb(0.22, 1, 0.62), rgb(0.26, 0.9, 1), rgb(0.72, 1, 0.44)] as const;
  const beamStart = 0.52;
  const zipOut = 2.65;
  stage.vignette(beamStart, alien[0], 0.26, 2.2);

  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_GREEN,
      origin: { x: -55 * scale, y: hover.y },
      velocity: ZERO,
      delay: 0,
      life: zipOut,
      size: 96 * scale,
      trail: 0,
      sway: 10 * scale,
      swayRate: 3.2,
      bob: 6 * scale,
      motion: { kind: 'spring', target: hover, stiffness: 6.0, damping: 3.4 },
    }),
  );
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_GREEN,
      origin: hover,
      velocity: { dx: width * 1.4, dy: -height * 0.55 },
      delay: zipOut,
      life: 0.65,
      size: 96 * scale,
      trail: 0,
      spin: -0.5,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'comet',
      color: alien[1],
      origin: hover,
      velocity: { dx: width * 1.5, dy: -height * 0.6 },
      delay: zipOut,
      life: 0.55,
      size: 4.5 * scale,
      trail: 0.22,
    }),
  );

  stage.light(
    makeParticle({
      kind: 'beam',
      color: alien[0],
      origin: { x: hover.x, y: hover.y + 18 * scale },
      velocity: { dx: 0, dy: 1 },
      delay: beamStart,
      life: zipOut - beamStart,
      size: height * 0.78,
      trail: 0.24,
      sway: 0.04,
      swayRate: 2.2,
      phase: 0,
    }),
  );
  stage.back(
    makeParticle({
      kind: 'glow',
      color: alien[0],
      origin: { x: hover.x, y: height * 0.52 },
      velocity: ZERO,
      delay: beamStart,
      life: zipOut - beamStart,
      size: 185 * scale,
    }),
  );

  for (let i = 0; i < 5; i++) {
    stage.light(
      makeParticle({
        kind: 'ring',
        color: alien[i % 2]!,
        origin: { x: hover.x, y: hover.y + 40 * scale },
        velocity: { dx: 0, dy: height * 0.22 },
        delay: beamStart + i * 0.32,
        life: 1.35,
        size: 118 * scale,
        flip: 0.35,
      }),
    );
  }
  const sparkCount = stage.count(68);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(alien),
        origin: { x: hover.x + stage.range(-75, 75) * scale, y: height * stage.range(0.55, 0.96) },
        velocity: { dx: stage.range(-18, 18) * scale, dy: -height * stage.range(0.26, 0.44) },
        delay: beamStart + stage.range(0, 1.5),
        life: stage.range(1.1, 1.8),
        size: stage.range(1.8, 3.8) * scale,
        twinkle: true,
      }),
    );
  }
  const bubbleCount = stage.count(20);
  for (let i = 0; i < bubbleCount; i++) {
    stage.front(
      makeParticle({
        kind: 'bubble',
        color: stage.pick(alien),
        origin: { x: hover.x + stage.range(-55, 55) * scale, y: height * stage.range(0.6, 0.92) },
        velocity: { dx: stage.range(-14, 14) * scale, dy: -height * stage.range(0.22, 0.36) },
        delay: beamStart + stage.range(0.1, 1.3),
        life: stage.range(1.2, 1.9),
        size: stage.range(5, 11) * scale,
      }),
    );
  }

  stage.cue('swoosh', 0.06, 0.72, width * 0.2, 1.25);
  stage.cue('vortex', beamStart, 0.78, hover.x, 1.22);
  stage.haptic('swell', beamStart, 0.5, 0.25, 1.2);
  stage.cue('glitch', beamStart + 0.45, 0.56, hover.x, 1.12);
  stage.cue('swoosh', zipOut, 0.8, width * 0.78, 1.65);
  stage.haptic('tap', zipOut, 0.52, 0.92, 0.04);
}

/** `comet`: blazing cosmic visitor — dual cyan/gold comets + calligraphic ion-tail ribbon streak across deep space,
 *  triggering a mid-sky sonic-boom flash, cyan vignette, heavy bass drop, and sweeping cosmic haptics. */
function comet(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'cathedral';
  stage.script.backdrop = 0.7;
  stage.script.backdropColor = rgb(0.02, 0.03, 0.11);
  const palette = [rgb(0.45, 0.92, 1), rgb(1, 0.86, 0.42), white()] as const;
  const start: Point = { x: -width * 0.08, y: height * 0.18 };
  const vx = width * 1.15;
  const vy = height * 0.48;
  stage.vignette(0.35, palette[0], 0.28, 1.6);

  const tailPts: Point[] = [];
  for (let step = 0; step <= 14; step++) {
    const u = step / 14;
    tailPts.push({ x: start.x + vx * u * 1.12, y: start.y + vy * u * 1.12 });
  }
  stage.stroke(tailPts, palette[0], 0.18, 1.5, 6.5 * scale, 0.38, true, true);

  stage.light(
    makeParticle({
      kind: 'comet',
      color: palette[0],
      origin: start,
      velocity: { dx: vx, dy: vy },
      delay: 0.18,
      life: 1.15,
      size: 7.8 * scale,
      trail: 0.26,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'comet',
      color: palette[1],
      origin: { x: start.x - 10 * scale, y: start.y + 8 * scale },
      velocity: { dx: vx * 0.96, dy: vy * 0.96 },
      delay: 0.22,
      life: 1.15,
      size: 5.5 * scale,
      trail: 0.2,
    }),
  );
  stage.flash(0.55, palette[0], 0.34, 0.36);
  stage.shake(0.55, 6.5, 0.3, 24);
  stage.haptic('swell', 0.14, 0.46, 0.4, 0.4);
  stage.haptic('thud', 0.55, 0.88, 0.32, 0.26);

  const sparkCount = stage.count(120);
  for (let i = 0; i < sparkCount; i++) {
    const u = stage.unit();
    const t = 0.22 + u * 0.95;
    const pos: Point = {
      x: start.x + vx * u + stage.range(-14, 14) * scale,
      y: start.y + vy * u + stage.range(-14, 14) * scale,
    };
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(palette),
        origin: pos,
        velocity: {
          dx: -vx * stage.range(0.06, 0.18) + stage.range(-30, 30) * scale,
          dy: -vy * stage.range(0.06, 0.18) + stage.range(-20, 45) * scale,
        },
        drag: 1.2,
        delay: t,
        life: stage.range(1.2, 2.2),
        size: stage.range(1.4, 3.2) * scale,
        trail: 0.04,
        twinkle: true,
      }),
    );
  }
  const starCount = stage.count(28);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(palette),
        origin: { x: width * stage.unit(), y: height * stage.range(0.08, 0.85) },
        velocity: ZERO,
        delay: stage.range(0.3, 2.7),
        life: stage.range(0.6, 1.0),
        size: stage.range(4, 9) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('swoosh', 0.14, 0.88, width * 0.2, 0.86);
  stage.cue('bassDrop', 0.55, 0.86, width * 0.55, 1.02);
  stage.cue('crystalChoir', 0.78, 0.44, width * 0.75, 1.2);
}

// MARK: - Support (4)

/** `standing_ovation`: theater crescendo — accelerating applause wave from solo claps into a roaring standing
 *  ovation, dual sweeping spotlights, golden bokeh, and escalating rhythmic clap haptics. */
function standingOvation(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['👏'];
  const gold = [rgb(1, 0.84, 0.34), rgb(1, 0.66, 0.24), white()] as const;
  stage.vignette(0.15, gold[0], 0.22, 2.9);

  for (const side of [-1.0, 1.0]) {
    stage.light(
      makeParticle({
        kind: 'beam',
        color: gold[0],
        origin: { x: side < 0 ? 0 : width, y: 0 },
        velocity: { dx: -side * 0.45, dy: 0.9 },
        delay: 0.08,
        life: 2.8,
        size: height * 1.1,
        trail: 0.16,
        sway: 0.08,
        swayRate: 1.2,
        phase: side,
      }),
    );
  }
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(gold),
        origin: { x: width * stage.range(0.08, 0.92), y: height * stage.range(0.18, 0.88) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(14, 30) * scale },
        delay: stage.range(0.15, 1.2),
        life: stage.range(1.8, 2.6),
        size: stage.range(16, 30) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const handCount = Math.max(8, stage.count(16));
  for (let i = 0; i < handCount; i++) {
    const x = width * stage.range(0.08, 0.92);
    const delay = stage.range(0, 1.45);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_YELLOW,
        origin: { x, y: height * stage.range(0.56, 0.92) },
        velocity: { dx: stage.range(-16, 16) * scale, dy: -height * stage.range(0.18, 0.3) },
        delay,
        life: stage.range(1.6, 2.3),
        size: stage.range(42, 60) * scale,
        trail: 0,
        beats: [0.25, 0.65, 1.05],
      }),
    );
  }
  const clapTimes = [0.16, 0.5, 0.78, 1.02, 1.22, 1.4, 1.56];
  for (let idx = 0; idx < clapTimes.length; idx++) {
    const clapTime = clapTimes[idx]!;
    const x = width * stage.range(0.22, 0.78);
    stage.light(
      makeParticle({
        kind: 'ring',
        color: gold[idx % 2]!,
        origin: { x, y: height * stage.range(0.45, 0.72) },
        velocity: ZERO,
        delay: clapTime,
        life: 0.72,
        size: (110 + idx * 12) * scale,
      }),
    );
    stage.cue('clap', clapTime, Math.min(1.0, 0.62 + idx * 0.06), x, 0.92 + idx * 0.05);
    stage.haptic('tap', clapTime, Math.min(0.9, 0.42 + idx * 0.07), 0.8, 0.04);
  }
  const sparkCount = stage.count(62);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(gold),
        origin: { x: width * stage.unit(), y: height * stage.range(0.35, 0.95) },
        velocity: { dx: stage.range(-30, 30) * scale, dy: -stage.range(60, 165) * scale },
        delay: stage.range(0.15, 2.0),
        life: stage.range(1.0, 1.7),
        size: stage.range(1.6, 3.2) * scale,
        twinkle: true,
      }),
    );
  }
  const starCount = stage.count(24);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: stage.pick(gold),
        origin: { x: width * stage.unit(), y: height * stage.range(0.12, 0.72) },
        velocity: ZERO,
        delay: stage.range(0.3, 2.5),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 9.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('applause', 0.35, 0.9, width / 2, 1.0);
  stage.cue('applause', 1.15, 0.76, width * 0.62, 1.12);
  stage.cue('shimmer', 1.65, 0.52, width / 2, 1.16);
}

/** `flower_bouquet`: joyful floral presentation — papery tissue flutter as a vibrant bouquet blooms upward into
 *  lush drawn petals and sunlit garden bokeh, scored by a cheerful floral chime motif and gentle presentation pulse. */
function flowerBouquet(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['💐', '🌷', '🌼'];
  const center: Point = { x: width / 2, y: height * 0.48 };
  const floral = [
    rgb(1, 0.42, 0.66),
    rgb(1, 0.78, 0.24),
    rgb(0.72, 0.46, 1),
    rgb(0.26, 0.8, 0.52),
  ] as const;
  stage.vignette(0.15, floral[0], 0.18, 2.9);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: floral[0],
      origin: center,
      velocity: ZERO,
      delay: 0.12,
      life: 3.0,
      size: 185 * scale,
    }),
  );
  const bokehCount = stage.count(12);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(floral),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.16, 0.86) },
        velocity: { dx: stage.range(-6, 6) * scale, dy: -stage.range(10, 22) * scale },
        delay: stage.range(0.2, 1.0),
        life: stage.range(2.0, 2.9),
        size: stage.range(14, 28) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_PINK,
      origin: { x: center.x, y: height + 30 * scale },
      velocity: ZERO,
      delay: 0,
      life: 3.25,
      size: 118 * scale,
      trail: 0,
      beats: [0.42],
      motion: { kind: 'spring', target: center, stiffness: 6.5, damping: 3.6 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: floral[0],
      origin: center,
      velocity: ZERO,
      delay: 0.42,
      life: 0.85,
      size: 175 * scale,
    }),
  );
  const bloomCount = Math.max(6, stage.count(12));
  for (let i = 0; i < bloomCount; i++) {
    const angle = -Math.PI / 2 + stage.range(-0.85, 0.85);
    const speed = stage.range(180, 340) * scale;
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_PINK,
        origin: center,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: height * 0.42,
        drag: 1.4,
        delay: 0.35 + stage.range(0, 0.3),
        life: stage.range(1.9, 2.6),
        size: stage.range(32, 48) * scale,
        trail: stage.chance(0.5) ? 1 : 2,
        spin: stage.range(-3, 3),
      }),
    );
  }
  const petalCount = stage.count(92);
  for (let i = 0; i < petalCount; i++) {
    const angle = -Math.PI / 2 + stage.range(-1.15, 1.15);
    const speed = stage.range(120, 340) * scale;
    stage.petal(
      center,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
      0.35 + stage.range(0, 0.35),
      floral,
      height * 0.26,
      1.7,
    );
  }

  stage.cue('flutter', 0.12, 0.64, center.x, 1.18);
  stage.cue('pop', 0.42, 0.56, center.x, 1.28);
  stage.motif(
    [
      [0.44, 1.587, 0.48],
      [0.6, 2.0, 0.52],
      [0.78, 2.378, 0.56],
      [0.98, 2.67, 0.54],
      [1.22, 2.378, 0.58],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('pulse', 0.42, 0.45, 0.45, 0.26);
  stage.haptic('flutter', 0.65, 0.24, 0.68, 0.35);
}

/** `get_well_soon`: soothing mint-and-sunlight comfort — warm breathing radial aura, gentle healing rings,
 *  floating tender hearts and bokeh, warm restorative acoustic melody, and reassuring breathing-pace pulse haptics. */
function getWellSoon(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'intimate';
  stage.script.glyphs = ['🩹'];
  const center: Point = { x: width / 2, y: height * 0.46 };
  const calm = [
    rgb(0.32, 0.88, 0.74),
    rgb(0.62, 0.94, 0.84),
    rgb(1, 0.88, 0.56),
    rgb(1, 0.66, 0.76),
  ] as const;
  stage.vignette(0.1, calm[0], 0.24, 3.5);

  stage.back(
    makeParticle({
      kind: 'glow',
      color: calm[0],
      origin: center,
      velocity: ZERO,
      delay: 0.08,
      life: 3.5,
      size: 215 * scale,
    }),
  );
  const bokehCount = stage.count(14);
  for (let i = 0; i < bokehCount; i++) {
    stage.back(
      makeParticle({
        kind: 'bokeh',
        color: stage.pick(calm),
        origin: { x: width * stage.range(0.1, 0.9), y: height * stage.range(0.15, 0.88) },
        velocity: { dx: stage.range(-5, 5) * scale, dy: -stage.range(8, 18) * scale },
        delay: stage.range(0.1, 1.0),
        life: stage.range(2.3, 3.2),
        size: stage.range(15, 30) * scale,
        twinkle: true,
        phase: stage.range(0, 6.28),
      }),
    );
  }
  stage.front(
    makeParticle({
      kind: 'glyph',
      color: COLOR_MINT,
      origin: { x: center.x, y: center.y + 34 * scale },
      velocity: ZERO,
      delay: 0.08,
      life: 3.3,
      size: 92 * scale,
      trail: 0,
      beats: [0.6, 1.75],
      motion: { kind: 'spring', target: center, stiffness: 4.2, damping: 3.4 },
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: calm[0],
      origin: center,
      velocity: ZERO,
      delay: 0.6,
      life: 1.3,
      size: 190 * scale,
    }),
  );
  stage.light(
    makeParticle({
      kind: 'ring',
      color: calm[2],
      origin: center,
      velocity: ZERO,
      delay: 1.75,
      life: 1.3,
      size: 190 * scale,
    }),
  );

  const heartCount = stage.count(26);
  for (let i = 0; i < heartCount; i++) {
    stage.front(
      makeParticle({
        kind: 'heart',
        color: stage.pick([calm[0], calm[3]]),
        origin: { x: width * stage.range(0.14, 0.86), y: height * stage.range(0.45, 0.92) },
        velocity: { dx: stage.range(-12, 12) * scale, dy: -height * stage.range(0.12, 0.22) },
        delay: stage.range(0.15, 1.9),
        life: stage.range(1.8, 2.5),
        size: stage.range(12, 22) * scale,
        twinkle: stage.chance(0.35),
        sway: stage.range(8, 16) * scale,
        swayRate: stage.range(1.5, 2.8),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  const sparkCount = stage.count(55);
  for (let i = 0; i < sparkCount; i++) {
    stage.light(
      makeParticle({
        kind: 'spark',
        color: stage.pick(calm),
        origin: { x: width * stage.unit(), y: height * stage.range(0.15, 0.88) },
        velocity: { dx: stage.range(-10, 10) * scale, dy: -stage.range(15, 42) * scale },
        delay: stage.range(0.1, 2.2),
        life: stage.range(1.2, 2.0),
        size: stage.range(1.4, 2.8) * scale,
        twinkle: true,
      }),
    );
  }

  stage.cue('padSwell', 0.12, 0.44, center.x, 0.891);
  stage.motif(
    [
      [0.26, 0.794, 0.42],
      [0.62, 0.891, 0.44],
      [0.98, 1.0, 0.48],
      [1.4, 1.189, 0.5],
      [1.84, 1.0, 0.46],
      [2.28, 0.891, 0.42],
    ],
    'notePluck',
    center.x,
  );
  stage.haptic('pulse', 0.6, 0.26, 0.12, 0.52);
  stage.haptic('pulse', 1.75, 0.24, 0.12, 0.55);
}

/** `graduation_caps`: commencement climax — brief anticipation breath -> mortarboards soar skyward with golden
 *  tassel stroke arcs, dual confetti cannons, proud commencement bells & ascending chord motif, and stadium cheer. */
function graduationCaps(stage: EffectStage): void {
  const { width, height, scale } = stage;
  stage.script.acousticSpace = 'outdoor';
  stage.script.glyphs = ['🎓'];
  const grad = [rgb(1, 0.82, 0.26), rgb(0.22, 0.52, 0.96), rgb(1, 0.94, 0.62), white()] as const;
  const tossAt = 0.22;
  stage.haptic('swell', 0.02, 0.34, 0.45, 0.2);

  const capCount = Math.max(9, stage.count(18));
  for (let i = 0; i < capCount; i++) {
    const x = width * stage.range(0.1, 0.9);
    stage.front(
      makeParticle({
        kind: 'glyph',
        color: COLOR_INDIGO,
        origin: { x, y: height + 25 * scale },
        velocity: { dx: stage.range(-85, 85) * scale, dy: -height * stage.range(0.84, 1.18) },
        gravity: height * 0.95,
        drag: 0.45,
        delay: tossAt + stage.range(0, 0.85),
        life: stage.range(2.0, 2.8),
        size: stage.range(44, 68) * scale,
        trail: 0,
        spin: stage.range(-4.5, 4.5),
        phase: stage.range(0, 6.28),
      }),
    );
  }
  for (let idx = 0; idx < 3; idx++) {
    const pts: Point[] = [];
    const sx = width * (0.2 + idx * 0.3);
    for (let step = 0; step <= 12; step++) {
      const u = step / 12;
      pts.push({
        x: sx + (idx - 1) * 55 * scale * u,
        y: height * (0.94 - 0.65 * Math.sin(u * Math.PI * 0.72)),
      });
    }
    stage.stroke(pts, grad[0], tossAt + idx * 0.08, 1.4, 3.2 * scale, 0.42, true, true);
  }
  for (const corner of [0.0, 1.0]) {
    const origin: Point = { x: width * corner, y: height * 0.94 };
    stage.cue('cannon', tossAt + 0.14 + corner * 0.16, 0.82, origin.x, corner === 0 ? 0.95 : 1.08);
    stage.haptic('thud', tossAt + 0.14 + corner * 0.16, 0.78, 0.62, 0.12);
    const confettiCount = stage.count(50);
    for (let i = 0; i < confettiCount; i++) {
      const angle = -Math.PI / 2 + (corner === 0 ? 1 : -1) * stage.range(0.18, 0.65);
      const speed = stage.range(0.68, 1.02) * height;
      stage.confetti(
        origin,
        { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        tossAt + 0.14 + stage.range(0, 0.25),
        grad,
        height * 0.52,
        1.75,
      );
    }
  }
  const starCount = stage.count(24);
  for (let i = 0; i < starCount; i++) {
    stage.light(
      makeParticle({
        kind: 'star',
        color: grad[0],
        origin: { x: width * stage.unit(), y: height * stage.range(0.1, 0.65) },
        velocity: ZERO,
        delay: stage.range(0.4, 2.5),
        life: stage.range(0.6, 1.0),
        size: stage.range(5, 9.5) * scale,
        spin: stage.range(-2, 2),
        phase: stage.range(0, 6.28),
      }),
    );
  }

  stage.cue('flutter', tossAt, 0.6, width / 2, 0.92);
  stage.cue('bell', tossAt + 0.04, 0.72, width * 0.35, 1.0);
  stage.motif(
    [
      [0.34, 1.335, 0.54],
      [0.56, 1.498, 0.58],
      [0.78, 1.682, 0.62],
      [1.02, 2.0, 0.68],
    ],
    'notePluck',
    width / 2,
  );
  stage.cue('applause', 0.68, 0.74, width / 2, 1.04);
  stage.cue('bell', 1.35, 0.58, width * 0.68, 1.25);
}

export const EXPANDED_B_CHOREOGRAPHIES: Record<string, (stage: EffectStage) => void> = {
  rainbow,
  cozy_steam: cozySteam,
  sleepy_zzz: sleepyZzz,
  steam_puff: steamPuff,
  ocean_wave: oceanWave,
  dandelion_wishes: dandelionWishes,
  lucky_clovers: luckyClovers,
  spooky_bats: spookyBats,
  holiday_lights: holidayLights,
  crystal_aura: crystalAura,
  magic_wand: magicWand,
  ufo_beam: ufoBeam,
  comet,
  standing_ovation: standingOvation,
  flower_bouquet: flowerBouquet,
  get_well_soon: getWellSoon,
  graduation_caps: graduationCaps,
};
