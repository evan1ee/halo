import {
  EffectStage,
  makeParticle,
  particlePosition,
  rgb,
  white,
  type Particle,
  type Point,
  type RGBA,
} from '../effectScript';

const WHITE = white(1);

const SHELL_COLORS: readonly (readonly [RGBA, RGBA])[] = [
  [rgb(1, 0.25, 0.3), rgb(1, 0.6, 0.2)],
  [rgb(0.3, 0.6, 1), rgb(0.6, 0.95, 1)],
  [rgb(0.3, 1, 0.5), rgb(0.9, 1, 0.4)],
  [rgb(0.85, 0.4, 1), rgb(1, 0.55, 0.85)],
  [rgb(1, 0.85, 0.35), rgb(1, 0.97, 0.8)],
  [rgb(0.2, 0.95, 0.95), rgb(0.4, 0.5, 1)],
  [rgb(1, 0.4, 0.7), rgb(1, 0.85, 0.9)],
];
const GOLD = rgb(1, 0.78, 0.4);
type Shell = 'peony' | 'chrysanthemum' | 'willow' | 'ring' | 'palm' | 'heart' | 'glitter';
const SHELLS: readonly Shell[] = ['peony', 'chrysanthemum', 'willow', 'ring', 'palm', 'heart', 'glitter'];

function sphere(
  s: EffectStage,
  center: Point,
  time: number,
  count: number,
  speed: number,
  color: RGBA,
  life: number,
  trail: number,
  drag: number,
  gravity: number,
  twinkle: boolean,
): void {
  for (let index = 0; index < count; index++) {
    const angle = (index / count) * 2 * Math.PI + s.range(-0.08, 0.08);
    const reach = speed * (0.55 + 0.45 * Math.sqrt(s.unit()));
    s.light(
      makeParticle({
        kind: 'spark',
        color,
        origin: center,
        velocity: { dx: Math.cos(angle) * reach, dy: Math.sin(angle) * reach },
        gravity,
        drag,
        delay: time + s.range(0, 0.03),
        life: life * s.range(0.85, 1.1),
        size: s.range(1.3, 2) * s.scale,
        trail,
        twinkle: twinkle && s.chance(0.7),
      }),
    );
  }
}

function burstShell(
  s: EffectStage,
  shell: Shell,
  center: Point,
  time: number,
  colors: readonly [RGBA, RGBA],
  power: number,
): void {
  const speed = 178 * s.scale * power;
  switch (shell) {
    case 'peony':
    case 'glitter':
      sphere(s, center, time, s.count(64), speed, colors[0], 1.35, 0.1, 1.7, 70 * s.scale, shell === 'glitter');
      if (s.chance(0.55)) {
        sphere(s, center, time, s.count(28), speed * 0.5, colors[1], 1.1, 0.06, 1.7, 70 * s.scale, false);
      }
      break;
    case 'chrysanthemum':
      sphere(s, center, time, s.count(80), speed * 1.05, colors[0], 1.6, 0.34, 1.9, 60 * s.scale, true);
      break;
    case 'willow':
      sphere(s, center, time, s.count(72), speed * 0.95, GOLD, 2.4, 0.52, 2.6, 95 * s.scale, true);
      break;
    case 'ring': {
      const tilt = s.range(0.35, 1);
      const turn = s.range(0, Math.PI);
      const sparks = s.count(52);
      for (let index = 0; index < sparks; index++) {
        const angle = (index / sparks) * 2 * Math.PI;
        const x = Math.cos(angle);
        const y = Math.sin(angle) * tilt;
        const dx = x * Math.cos(turn) - y * Math.sin(turn);
        const dy = x * Math.sin(turn) + y * Math.cos(turn);
        s.light(
          makeParticle({
            kind: 'spark',
            color: colors[0],
            origin: center,
            velocity: { dx: dx * speed, dy: dy * speed },
            gravity: 60 * s.scale,
            drag: 1.7,
            delay: time,
            life: 1.3,
            size: 1.6 * s.scale,
            trail: 0.12,
          }),
        );
      }
      sphere(s, center, time, s.count(18), speed * 0.35, colors[1], 1, 0.05, 1.7, 60 * s.scale, true);
      break;
    }
    case 'palm': {
      const arms = 7 + s.random.nextMod(3);
      for (let index = 0; index < arms; index++) {
        const angle = (index / arms) * 2 * Math.PI + s.range(-0.15, 0.15);
        s.light(
          makeParticle({
            kind: 'comet',
            color: GOLD,
            origin: center,
            velocity: {
              dx: Math.cos(angle) * speed * 0.9,
              dy: Math.sin(angle) * speed * 0.9 - 30 * s.scale,
            },
            gravity: 120 * s.scale,
            drag: 1.4,
            delay: time,
            life: 1.7,
            size: 2.4 * s.scale,
            trail: 0.45,
          }),
        );
      }
      sphere(s, center, time, s.count(30), speed * 0.6, colors[0], 1.2, 0.08, 1.7, 70 * s.scale, true);
      break;
    }
    case 'heart': {
      const sparks = s.count(56);
      const tilt = s.range(-0.3, 0.3);
      for (let index = 0; index < sparks; index++) {
        const t = (index / sparks) * 2 * Math.PI;
        const x = (16 * Math.pow(Math.sin(t), 3)) / 17;
        const y = -(13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t)) / 17;
        const dx = x * Math.cos(tilt) - y * Math.sin(tilt);
        const dy = x * Math.sin(tilt) + y * Math.cos(tilt);
        s.light(
          makeParticle({
            kind: 'spark',
            color: colors[0],
            origin: center,
            velocity: { dx: dx * speed, dy: dy * speed },
            gravity: 45 * s.scale,
            drag: 1.7,
            delay: time,
            life: 1.5,
            size: 1.7 * s.scale,
            trail: 0.1,
            twinkle: true,
          }),
        );
      }
      break;
    }
  }
}

function launchShell(s: EffectStage, shell: Shell, launch: number, big: boolean, finale: boolean): void {
  const startX = s.width * s.range(0.15, 0.85);
  const burst: Point = {
    x: Math.min(Math.max(startX + s.width * s.range(-0.12, 0.12), s.width * 0.12), s.width * 0.88),
    y: s.height * s.range(finale ? 0.14 : 0.16, finale ? 0.3 : 0.42),
  };
  const flight = finale ? s.range(0.48, 0.62) : s.range(0.6, 0.88);
  const start: Point = { x: startX, y: s.height + 12 };
  const rocketGravity = 160 * s.scale;
  const rocket = makeParticle({
    kind: 'comet',
    color: GOLD,
    origin: start,
    velocity: {
      dx: (burst.x - start.x) / flight,
      dy: (burst.y - start.y - 0.5 * rocketGravity * flight * flight) / flight,
    },
    gravity: rocketGravity,
    delay: launch,
    life: flight,
    size: 2.3 * s.scale,
    trail: 0.18,
  });
  s.light(rocket);
  for (let drip = 0; drip < s.count(6); drip++) {
    const at = s.range(0.05, 0.9) * flight;
    const pt = particlePosition(rocket, at);
    s.light(
      makeParticle({
        kind: 'spark',
        color: { ...GOLD, a: 0.8 },
        origin: pt,
        velocity: { dx: s.range(-14, 14) * s.scale, dy: s.range(10, 40) * s.scale },
        gravity: 120 * s.scale,
        delay: launch + at,
        life: s.range(0.25, 0.45),
        size: s.scale,
        twinkle: drip % 2 === 0,
      }),
    );
  }
  if (!finale) {
    s.cue(s.chance(0.4) ? 'whistle' : 'launch', launch, s.range(0.5, 0.8), startX, s.range(0.88, 1.24));
  } else {
    s.cue('whistle', launch, 0.58, startX, s.range(1.05, 1.35));
  }

  const time = launch + flight;
  const colors = s.pick(SHELL_COLORS);
  const power = (big ? 1.32 : 1) * s.range(0.9, 1.1);
  burstShell(s, shell, burst, time, colors, power);
  s.light(
    makeParticle({
      kind: 'flash',
      color: colors[1],
      origin: burst,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: 0.36,
      size: 82 * s.scale * power,
    }),
  );
  s.back(
    makeParticle({
      kind: 'glow',
      color: colors[0],
      origin: burst,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: 0.95,
      size: 122 * s.scale * power,
    }),
  );
  s.back(
    makeParticle({
      kind: 'smoke',
      color: { ...colors[0], a: 0.42 },
      origin: burst,
      velocity: { dx: s.range(-8, 8) * s.scale, dy: -s.range(6, 16) * s.scale },
      delay: time + 0.06,
      life: 1.55,
      size: 54 * s.scale * power,
      phase: s.range(0, 6.28),
    }),
  );
  s.flash(time, colors[0], big ? 0.14 : 0.055, 0.42);
  if (finale) {
    s.shake(time + 0.02, 4.5, 0.32, 24);
    s.haptic('thud', time + 0.02, 0.95, 0.25, 0.24);
  }
  s.cue(
    'boom',
    time + 0.03,
    big ? 1 : s.range(0.62, 0.85),
    burst.x,
    finale ? 0.74 : big ? 0.86 : s.range(0.98, 1.22),
  );
  if (shell === 'glitter' || shell === 'chrysanthemum' || shell === 'willow') {
    s.cue('crackle', time + s.range(0.4, 0.62), 0.75, burst.x, s.range(0.92, 1.18));
    if (finale) s.haptic('flutter', time + 0.45, 0.32, 0.88, 0.3);
  }
}

function fireworks(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  s.script.backdrop = 0.48;
  s.script.backdropColor = rgb(0.02, 0.03, 0.11);
  const base = 4 + s.random.nextMod(3);
  const shells = s.intensity === 'subtle' ? Math.max(2, base - 2) : s.intensity === 'epic' ? base + 1 : base;
  const spacing = s.intensity === 'epic' ? 0.84 : 1;
  const times: number[] = [];
  let clock = 0;
  for (let i = 0; i < shells; i++) {
    times.push(clock);
    clock += s.range(0.28, 0.44) * spacing;
  }
  const finale = clock + 0.26;
  s.haptic('swell', Math.max(0, finale - 0.18), 0.45, 0.28, 0.55);
  const finaleShells = s.intensity === 'subtle' ? 2 : s.intensity === 'epic' ? 4 : 3;
  for (let i = 0; i < finaleShells; i++) times.push(finale + i * 0.075);
  let lastShell: Shell | null = null;
  for (let i = 0; i < times.length; i++) {
    let shell = s.pick(SHELLS);
    if (shell === lastShell) shell = s.pick(SHELLS);
    lastShell = shell;
    const isFinale = i >= shells;
    launchShell(s, isFinale && i === times.length - 1 ? 'willow' : shell, times[i]!, isFinale || s.chance(0.28), isFinale);
  }
  s.vignette(finale + 0.52, GOLD, 0.22, 1.55);
}

const CRACKER_RED: readonly RGBA[] = [
  rgb(0.88, 0.1, 0.12),
  rgb(0.72, 0.05, 0.08),
  rgb(0.98, 0.28, 0.15),
  rgb(1, 0.82, 0.25),
];

function popParticles(s: EffectStage, point: Point, time: number, big: boolean): void {
  const power = big ? 1.65 : s.range(0.85, 1.15);
  s.light(
    makeParticle({
      kind: 'flash',
      color: rgb(1, 0.92, 0.6),
      origin: point,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: big ? 0.24 : 0.13,
      size: 40 * s.scale * power,
    }),
  );
  if (big) {
    s.light(
      makeParticle({
        kind: 'flame',
        color: rgb(1, 0.44, 0.14),
        origin: point,
        velocity: { dx: 0, dy: -35 * s.scale },
        delay: time,
        life: 0.42,
        size: 24 * s.scale,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(big ? 22 : 12); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(120, 260) * s.scale * power;
    s.light(
      makeParticle({
        kind: 'spark',
        color: s.chance(0.5) ? rgb(1, 0.78, 0.25) : rgb(1, 0.48, 0.14),
        origin: point,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 200 * s.scale,
        drag: 4.5,
        delay: time,
        life: s.range(0.25, 0.45),
        size: 1.3 * s.scale,
        trail: 0.05,
      }),
    );
  }
  for (let i = 0; i < s.count(big ? 8 : 4); i++) {
    const angle = s.range(-Math.PI, 0);
    const speed = s.range(60, 160) * s.scale * power;
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(CRACKER_RED),
        origin: point,
        velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
        gravity: 260 * s.scale,
        drag: 2.2,
        delay: time,
        life: s.range(1.1, 1.8),
        size: s.range(4, 7) * s.scale,
        trail: 0,
        spin: s.range(-9, 9),
        flip: s.range(2, 5),
        phase: s.range(0, 6),
      }),
    );
  }
  s.back(
    makeParticle({
      kind: 'smoke',
      color: white(0.78),
      origin: point,
      velocity: { dx: s.range(-12, 12) * s.scale, dy: -s.range(14, 30) * s.scale },
      drag: 0.6,
      delay: time + 0.02,
      life: s.range(1.2, 1.8),
      size: s.range(26, 40) * s.scale * power,
    }),
  );
}

function firecrackers(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  const strings = s.chance(0.35) ? 2 : 1;
  for (let str = 0; str < strings; str++) {
    const pops = (strings === 1 ? 20 : 12) + s.random.nextMod(7);
    let px = s.width * s.range(0.15, 0.85);
    let py = s.height * s.range(0.5, 0.82);
    let heading = s.range(0, 2 * Math.PI);
    const startClock = str * s.range(0.08, 0.18);
    let clock = startClock;
    const fusePoints: Point[] = [{ x: px, y: py }];
    for (let idx = 0; idx < pops; idx++) {
      popParticles(s, { x: px, y: py }, clock, false);
      s.cue('pop', clock, s.range(0.58, 0.95), px, s.range(0.78, 1.42));
      clock += s.range(0.058, 0.118);
      heading += s.range(-0.9, 0.9);
      px += Math.cos(heading) * s.range(22, 44) * s.scale;
      py += Math.sin(heading) * s.range(16, 34) * s.scale;
      if (px < s.width * 0.08 || px > s.width * 0.92) {
        heading = Math.PI - heading;
        px = Math.min(Math.max(px, s.width * 0.08), s.width * 0.92);
      }
      if (py < s.height * 0.38 || py > s.height * 0.9) {
        heading = -heading;
        py = Math.min(Math.max(py, s.height * 0.38), s.height * 0.9);
      }
      fusePoints.push({ x: px, y: py });
      if (idx === pops - 1 && str === strings - 1) {
        const finale = clock + 0.15;
        for (let offset = 0; offset < 3; offset++) {
          const spot: Point = {
            x: px + s.range(-32, 32) * s.scale,
            y: py + s.range(-24, 24) * s.scale,
          };
          popParticles(s, spot, finale + offset * 0.045, true);
        }
        s.light(
          makeParticle({
            kind: 'ring',
            color: rgb(1, 0.78, 0.22),
            origin: { x: px, y: py },
            velocity: { dx: 0, dy: 0 },
            delay: finale,
            life: 0.58,
            size: 155 * s.scale,
          }),
        );
        s.vignette(finale, rgb(1, 0.35, 0.12), 0.24, 0.7);
        s.flash(finale, rgb(1, 0.92, 0.76), 0.2, 0.32);
        s.shake(finale, 7.5, 0.36, 34);
        s.haptic('thud', finale, 1.0, 0.55, 0.26);
        s.cue('bang', finale, 1, px, 0.92);
        s.cue('bassDrop', finale + 0.02, 0.72, px, 0.95);
        s.cue('crackle', finale + 0.2, 0.7, px, 1.12);
      }
    }
    s.stroke(fusePoints, rgb(1, 0.72, 0.2), Math.max(0, startClock - 0.04), Math.max(0.3, clock - startClock + 0.15), 2.6 * s.scale, 0.22, true, true);
  }
}

const CONFETTI_PALETTES: readonly (readonly RGBA[])[] = [
  [rgb(1, 0.23, 0.19), rgb(1, 0.58, 0), rgb(1, 0.8, 0), rgb(0.2, 0.78, 0.35), rgb(0, 0.48, 1), rgb(0.69, 0.32, 0.87), rgb(1, 0.18, 0.33)],
  [rgb(1, 0.84, 0.3), rgb(1, 0.95, 0.75), rgb(0.95, 0.6, 0.2), WHITE],
  [rgb(1, 0.45, 0.65), rgb(0.6, 0.85, 1), rgb(0.75, 1, 0.8), rgb(1, 0.95, 0.6), rgb(0.85, 0.7, 1)],
  [rgb(0.1, 0.8, 0.9), rgb(1, 0.3, 0.5), rgb(1, 0.85, 0.2), WHITE],
];

function cannon(
  s: EffectStage,
  origin: Point,
  aim: number,
  time: number,
  pieces: number,
  palette: readonly RGBA[],
  spread = 0.32,
): void {
  s.light(
    makeParticle({
      kind: 'flash',
      color: s.pick(palette),
      origin,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: 0.22,
      size: 62 * s.scale,
    }),
  );
  for (let idx = 0; idx < pieces; idx++) {
    const angle = aim + s.range(-spread, spread);
    const speed = s.range(1_250, 2_050) * s.scale;
    if (idx % 9 === 0) {
      s.front(
        makeParticle({
          kind: 'confetti',
          color: s.pick(palette),
          origin,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          gravity: 260 * s.scale,
          drag: 3.2,
          delay: time + s.range(0, 0.06),
          life: s.range(2.4, 3.1),
          size: s.range(6, 9) * s.scale,
          trail: 10,
          spin: s.range(-7, 7),
          flip: s.range(1.2, 3.5),
          sway: s.range(6, 18) * s.scale,
          swayRate: s.range(2, 5),
          phase: s.range(0, 6.28),
        }),
      );
    } else {
      s.confetti(origin, { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed }, time + s.range(0, 0.06), palette, 260 * s.scale, 3.2);
    }
  }
  s.cue('cannon', time, 0.92, origin.x, s.range(0.94, 1.12));
  s.haptic('thud', time, 0.82, 0.62, 0.11);
}

function celebration(s: EffectStage): void {
  s.script.acousticSpace = 'studio';
  const palette = s.pick(CONFETTI_PALETTES);
  const variant = s.random.nextMod(3);
  const pieces = s.count(145);
  if (variant === 0) {
    const left: Point = { x: -4, y: s.height * 0.92 };
    const right: Point = { x: s.width + 4, y: s.height * 0.92 };
    const second = s.range(0.06, 0.18);
    cannon(s, left, -Math.PI * s.range(0.28, 0.36), 0, Math.trunc(pieces / 2), palette);
    cannon(s, right, -Math.PI * s.range(0.64, 0.72), second, pieces - Math.trunc(pieces / 2), palette);
  } else if (variant === 1) {
    cannon(s, { x: s.width * s.range(0.4, 0.6), y: s.height + 4 }, -Math.PI / 2, 0, pieces, palette, 0.55);
  } else {
    for (let i = 0; i < pieces; i++) {
      s.confetti(
        { x: s.width * s.unit(), y: -20 - 160 * s.unit() * s.scale },
        { dx: s.range(-40, 40) * s.scale, dy: s.range(60, 160) * s.scale },
        s.range(0, 0.7),
        palette,
        120 * s.scale,
        1.3,
      );
    }
    s.cue('cannon', 0, 0.65, s.width / 2, 1.08);
    s.haptic('thud', 0, 0.72, 0.65, 0.1);
  }
  for (const side of [-1, 1]) {
    const pts: Point[] = [];
    for (let step = 0; step <= 14; step++) {
      const u = step / 14;
      const x = (side < 0 ? s.width * 0.08 : s.width * 0.92) - side * s.width * 0.38 * u + Math.sin(u * 10) * 14 * s.scale;
      const y = s.height * (0.9 - 0.62 * Math.sin(u * Math.PI * 0.65));
      pts.push({ x, y });
    }
    s.stroke(pts, s.pick(palette), side < 0 ? 0.04 : 0.14, 1.45, 4 * s.scale, 0.45, true, false);
  }
  const apex: Point = { x: s.width / 2, y: s.height * 0.34 };
  s.back(makeParticle({ kind: 'glow', color: s.pick(palette), origin: apex, velocity: { dx: 0, dy: 0 }, delay: 0.25, life: 1.9, size: 175 * s.scale }));
  s.light(makeParticle({ kind: 'ring', color: s.pick(palette), origin: apex, velocity: { dx: 0, dy: 0 }, delay: 0.38, life: 0.72, size: 175 * s.scale }));
  for (let i = 0; i < s.count(28); i++) {
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick(palette),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.12, 0.65) },
        velocity: { dx: 0, dy: s.range(8, 28) * s.scale },
        delay: s.range(0.3, 1.9),
        life: s.range(0.55, 0.95),
        size: s.range(4.5, 9.5) * s.scale,
        spin: s.range(-2.5, 2.5),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.motif(
    [
      [0.2, 1.189, 0.62],
      [0.31, 1.498, 0.68],
      [0.42, 1.782, 0.74],
      [0.54, 2.245, 0.8],
      [0.68, 2.378, 0.86],
    ],
    'notePluck',
    s.width / 2,
  );
  s.cue('applause', 0.58, 0.62, s.width / 2, 1.05);
  s.cue('shimmer', 1.05, 0.46, s.width * s.range(0.3, 0.7), 1.18);
  s.haptic('flutter', 0.55, 0.36, 0.82, 0.32);
}

const BALLOON_COLORS: readonly RGBA[] = [
  rgb(0.95, 0.25, 0.32),
  rgb(1, 0.62, 0.2),
  rgb(1, 0.84, 0.25),
  rgb(0.28, 0.78, 0.48),
  rgb(0.28, 0.56, 1),
  rgb(0.72, 0.4, 0.96),
  rgb(1, 0.45, 0.72),
];

function popBalloon(s: EffectStage, balloon: Particle, age: number, layer: number): void {
  const pt = particlePosition(balloon, age);
  const time = balloon.delay + age;
  s.light(makeParticle({ kind: 'flash', color: balloon.color, origin: pt, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.16, size: 46 * s.scale }));
  s.light(makeParticle({ kind: 'ring', color: balloon.color, origin: pt, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.38, size: 74 * s.scale }));
  for (let i = 0; i < s.count(12); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(120, 260) * s.scale;
    s.confetti(pt, { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed }, time, [balloon.color, WHITE], 260 * s.scale, 2.6);
  }
  const pitch = layer === 0 ? s.range(1.22, 1.45) : layer === 1 ? s.range(0.98, 1.18) : s.range(0.76, 0.94);
  s.cue('pop', time, 0.88, pt.x, pitch);
  s.haptic('tap', time, layer === 2 ? 0.65 : 0.42, 0.9, 0.04);
}

function balloons(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(BALLOON_COLORS),
        origin: { x: s.width * s.range(0.06, 0.94), y: s.height * s.range(0.25, 0.95) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(16, 36) * s.scale },
        delay: s.range(0, 0.8),
        life: s.range(2.4, 3.4),
        size: s.range(18, 36) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  let popCount = 0;
  for (let index = 0; index < s.count(18); index++) {
    const layer = index % 3;
    const size = (layer === 0 ? s.range(26, 34) : layer === 1 ? s.range(36, 46) : s.range(48, 58)) * s.scale;
    const start = s.range(1.06, 1.16);
    const rise = layer === 0 ? s.range(0.22, 0.28) : layer === 1 ? s.range(0.28, 0.35) : s.range(0.34, 0.42);
    const balloon = makeParticle({
      kind: 'balloon',
      color: s.pick(BALLOON_COLORS),
      origin: { x: s.width * s.range(0.06, 0.94), y: s.height * start },
      velocity: { dx: s.range(-9, 9) * s.scale, dy: -s.height * rise },
      delay: s.range(0, 1.2),
      life: (start + 0.2) / rise,
      size,
      sway: s.range(7, 18) * s.scale,
      swayRate: s.range(1.2, 2.4),
      phase: s.range(0, 6.28),
    });
    if (s.chance(0.35) || (index === 4 && popCount === 0)) {
      const popAt = (start - s.range(0.16, 0.44)) / rise;
      if (balloon.delay + popAt < 4.0) {
        balloon.life = popAt;
        popBalloon(s, balloon, popAt, layer);
        popCount++;
      }
    }
    s.front(balloon);
  }
  for (let i = 0; i < s.count(22); i++) {
    s.confetti(
      { x: s.width * s.unit(), y: -20 - 120 * s.unit() * s.scale },
      { dx: s.range(-30, 30) * s.scale, dy: s.range(50, 120) * s.scale },
      s.range(0.2, 1.4),
      BALLOON_COLORS,
      110 * s.scale,
      1.3,
    );
  }
  s.cue('breeze', 0.04, 0.34, s.width / 2, 1.08);
  s.motif(
    [
      [0.14, 1.189, 0.46],
      [0.28, 1.498, 0.5],
      [0.42, 1.782, 0.54],
      [0.58, 2.378, 0.58],
    ],
    'notePluck',
    s.width / 2,
  );
  s.haptic('flutter', 0.12, 0.22, 0.65, 0.25);
}

const SPARKLE_PALETTES: readonly (readonly [RGBA, RGBA])[] = [
  [rgb(1, 0.82, 0.32), rgb(1, 0.95, 0.65)],
  [rgb(1, 0.52, 0.78), rgb(0.82, 0.62, 1)],
  [rgb(0.32, 0.88, 1), rgb(0.78, 0.96, 1)],
];

function sparkles(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const palette = s.pick(SPARKLE_PALETTES);
  const sweepPts: Point[] = [];
  for (let step = 0; step <= 10; step++) {
    const u = step / 10;
    sweepPts.push({
      x: s.width * (0.04 + 0.92 * u),
      y: s.height * (0.78 - 0.56 * u + 0.14 * Math.sin(u * Math.PI * 2)),
    });
  }
  s.stroke(sweepPts, palette[0], 0.02, 1.05, 2.2, 0.38, true, true);

  const stars = s.count(24);
  for (let index = 0; index < stars; index++) {
    const frac = index / Math.max(stars - 1, 1);
    const x = s.width * (0.04 + 0.92 * frac + s.range(-0.06, 0.06));
    const y = s.height * s.range(0.1, 0.9);
    const delay = frac * 0.82 + s.range(0, 0.2);
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(palette),
        origin: { x, y },
        velocity: { dx: s.range(-6, 6), dy: -s.range(6, 16) },
        delay,
        life: s.range(0.55, 0.95),
        size: s.range(5.5, 13.5),
        spin: s.range(-2.2, 2.2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(10); i++) {
    s.light(
      makeParticle({
        kind: 'shard',
        color: s.pick(palette),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.15, 0.85) },
        velocity: { dx: s.range(-8, 8), dy: -s.range(4, 14) },
        delay: s.range(0.12, 0.98),
        life: s.range(0.5, 0.85),
        size: s.range(3.5, 7),
        twinkle: true,
        spin: s.range(-1.8, 1.8),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(14); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: WHITE,
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.1, 0.9) },
        velocity: { dx: s.range(-12, 12), dy: -s.range(8, 22) },
        delay: s.range(0.05, 1.1),
        life: s.range(0.45, 0.75),
        size: s.range(1.2, 2.2),
        twinkle: true,
      }),
    );
  }
  s.motif([
    [0.04, 2.996, 0.36],
    [0.22, 3.775, 0.4],
    [0.4, 4.0, 0.42],
  ]);
  s.cue('crystalChoir', 0.14, 0.42, s.width / 2, 1.5);
  s.haptic('tap', 0.08, 0.16, 0.96, 0.03);
  s.haptic('tap', 0.36, 0.2, 0.96, 0.03);
  s.haptic('tap', 0.66, 0.16, 0.96, 0.03);
}

function hearts(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const beats = [0.22, 0.42, 0.98, 1.18];
  const rose = rgb(1, 0.28, 0.5);
  const blush = rgb(1, 0.66, 0.8);
  const gold = rgb(1, 0.86, 0.62);

  s.vignette(0.05, rose, 0.24, 2.8);
  s.back(makeParticle({ kind: 'glow', color: rose, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.04, life: 2.5, size: 215 * s.scale }));
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick([rose, blush, gold]),
        origin: { x: s.width * s.range(0.1, 0.9), y: s.height * s.range(0.15, 0.85) },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(10, 24) * s.scale },
        delay: s.range(0.1, 0.9),
        life: s.range(2.0, 2.9),
        size: s.range(14, 30) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.light(makeParticle({ kind: 'heart', color: { ...blush, a: 0.65 }, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.02, life: 2.0, size: 162 * s.scale, twinkle: true, spin: 0.03, swayRate: 2.2, beats }));
  s.front(makeParticle({ kind: 'heart', color: rose, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0, life: 2.05, size: 138 * s.scale, twinkle: true, spin: 0.04, swayRate: 2.2, beats }));
  for (let index = 0; index < beats.length; index++) {
    const beat = beats[index]!;
    const strong = index % 2 === 0;
    s.cue('heartbeat', beat, strong ? 0.92 : 0.64, center.x, strong ? 0.88 : 1.18);
    s.haptic('tap', beat, strong ? 0.86 : 0.56, strong ? 0.12 : 0.26, 0.05);
    if (!strong) continue;
    s.light(makeParticle({ kind: 'ring', color: blush, origin: center, velocity: { dx: 0, dy: 0 }, delay: beat, life: 0.78, size: 220 * s.scale }));
    const sparks = s.count(18);
    for (let spark = 0; spark < sparks; spark++) {
      const angle = (spark / sparks) * 2 * Math.PI;
      const speed = s.range(125, 200) * s.scale;
      s.light(
        makeParticle({
          kind: 'spark',
          color: spark % 3 === 0 ? gold : blush,
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          drag: 2.4,
          delay: beat,
          life: 0.8,
          size: 1.8 * s.scale,
          trail: 0.09,
          twinkle: true,
        }),
      );
    }
  }
  const heartPalette = [rose, blush, rgb(0.96, 0.18, 0.36), rgb(1, 0.45, 0.65)];
  for (let i = 0; i < s.count(28); i++) {
    s.front(
      makeParticle({
        kind: 'heart',
        color: s.pick(heartPalette),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.75, 1.08) },
        velocity: { dx: s.range(-14, 14) * s.scale, dy: -(s.height * s.range(0.32, 0.52)) },
        drag: 0.35,
        delay: s.range(0.55, 1.65),
        life: s.range(1.6, 2.3),
        size: s.range(14, 30) * s.scale,
        twinkle: s.chance(0.35),
        spin: 0.12,
        sway: s.range(10, 24) * s.scale,
        swayRate: s.range(1.8, 3.4),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('padSwell', 0.3, 0.42, center.x, 1.12);
  s.motif(
    [
      [1.32, 0.794, 0.44],
      [1.5, 1.0, 0.48],
      [1.68, 1.189, 0.52],
      [1.92, 1.498, 0.58],
    ],
    'notePluck',
    center.x,
  );
}

function heartRain(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const palette = [rgb(0.96, 0.2, 0.4), rgb(1, 0.4, 0.6), rgb(1, 0.68, 0.8), rgb(1, 0.82, 0.72)];
  s.vignette(0.1, palette[1]!, 0.18, 3.4);
  for (const xFrac of [0.22, 0.5, 0.78]) {
    s.back(
      makeParticle({
        kind: 'glow',
        color: palette[1]!,
        origin: { x: s.width * xFrac, y: s.height * 0.14 },
        velocity: { dx: 0, dy: 14 * s.scale },
        delay: s.range(0, 0.35),
        life: 3.2,
        size: 150 * s.scale,
      }),
    );
  }
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(palette),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.05, 0.9) },
        velocity: { dx: s.range(6, 16) * s.scale, dy: s.range(14, 34) * s.scale },
        delay: s.range(0, 0.8),
        life: s.range(2.4, 3.3),
        size: s.range(16, 34) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < s.count(48); index++) {
    const layer = index % 3;
    const size = (layer === 0 ? s.range(12, 18) : layer === 1 ? s.range(20, 30) : s.range(32, 46)) * s.scale;
    const speed = s.height * (layer === 0 ? s.range(0.22, 0.3) : layer === 1 ? s.range(0.3, 0.4) : s.range(0.38, 0.48));
    const isHero = layer === 2 && index % 4 === 0;
    s.front(
      makeParticle({
        kind: 'heart',
        color: s.pick(palette),
        origin: { x: s.width * s.range(-0.04, 0.96), y: -size - s.height * s.range(0, 0.16) },
        velocity: { dx: s.range(12, 32) * s.scale, dy: speed },
        delay: s.range(0, 1.75),
        life: s.range(2.5, 3.2),
        size,
        twinkle: isHero,
        spin: s.range(0.08, 0.22),
        sway: s.range(10, 26) * s.scale,
        swayRate: s.range(1.4, 3.0),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(28); i++) {
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(palette),
        origin: { x: s.width * s.range(0.04, 0.96), y: -20 * s.scale },
        velocity: { dx: s.range(8, 28) * s.scale, dy: s.height * s.range(0.25, 0.38) },
        delay: s.range(0.15, 1.8),
        life: s.range(2.2, 3.0),
        size: s.range(5, 8) * s.scale,
        trail: 9,
        spin: s.range(-4, 4),
        flip: s.range(1.2, 2.8),
        sway: s.range(10, 22) * s.scale,
        swayRate: s.range(1.8, 3.2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(20); i++) {
    s.light(
      makeParticle({
        kind: 'star',
        color: palette[3]!,
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.05, 0.85) },
        velocity: { dx: 8 * s.scale, dy: s.range(12, 32) * s.scale },
        delay: s.range(0.2, 2.6),
        life: s.range(0.6, 1.0),
        size: s.range(4, 8.5) * s.scale,
        spin: s.range(-1.8, 1.8),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('padSwell', 0.06, 0.45, s.width / 2, 1.0);
  s.motif([
    [0.12, 1.498, 0.45],
    [0.36, 1.335, 0.48],
    [0.6, 1.122, 0.46],
    [0.86, 1.0, 0.44],
    [1.16, 1.122, 0.5],
    [1.46, 1.498, 0.56],
  ]);
  s.cue('heartbeat', 0.55, 0.55, s.width / 2, 0.94);
  s.haptic('pulse', 0.55, 0.36, 0.16, 0.28);
  s.haptic('pulse', 1.45, 0.32, 0.2, 0.28);
  s.haptic('flutter', 2.1, 0.2, 0.55, 0.26);
}

const HUG_WARMTH: readonly (readonly [RGBA, RGBA])[] = [
  [rgb(1, 0.54, 0.42), rgb(1, 0.78, 0.48)],
  [rgb(1, 0.48, 0.68), rgb(1, 0.74, 0.58)],
  [rgb(0.95, 0.58, 0.98), rgb(1, 0.68, 0.74)],
];

function hug(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  s.script.glyphs = ['🤗', '💗', '💞'];
  const warmth = s.pick(HUG_WARMTH);
  const center: Point = { x: s.width / 2, y: s.height * 0.43 };
  const squeezes = [0.55, 1.32];

  s.vignette(0.12, warmth[0], 0.32, 2.8);
  for (let index = 0; index < 2; index++) {
    const side = index === 0 ? -1 : 1;
    const startPoint: Point = { x: center.x + side * s.width * 0.68, y: center.y + s.range(-18, 18) * s.scale };
    const meetPoint: Point = { x: center.x + side * 22 * s.scale, y: center.y };
    s.back(
      makeParticle({
        kind: 'glow',
        color: warmth[index]!,
        origin: startPoint,
        velocity: { dx: 0, dy: 0 },
        delay: 0,
        life: 2.7,
        size: 235 * s.scale,
        motion: { kind: 'spring', target: meetPoint, stiffness: 5.0, damping: 3.4 },
      }),
    );
    s.back(
      makeParticle({
        kind: 'arc',
        color: warmth[index]!,
        origin: startPoint,
        velocity: { dx: 0, dy: 0 },
        delay: 0.05,
        life: 2.35,
        size: 108 * s.scale,
        trail: Math.PI * 0.8,
        sway: 10 * s.scale,
        phase: side < 0 ? 0 : Math.PI,
        motion: { kind: 'spring', target: center, stiffness: 5.2, damping: 3.5 },
      }),
    );
    const armPts: Point[] = [];
    for (let step = 0; step <= 14; step++) {
      const u = step / 14;
      armPts.push({
        x: (side < 0 ? -12 : s.width + 12) - side * (s.width * 0.52) * u,
        y: center.y + Math.sin(u * Math.PI) * (side < 0 ? -48 : 48) * s.scale,
      });
    }
    s.stroke(armPts, warmth[index]!, 0.02, 2.15, 5.5 * s.scale, 0, true, true);
  }
  s.front(
    makeParticle({
      kind: 'heart',
      color: warmth[0],
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: squeezes[0]! - 0.12,
      life: 2.15,
      size: 184 * s.scale,
      twinkle: true,
      spin: 0.04,
      swayRate: 1.8,
      beats: squeezes.map((t) => t - (squeezes[0]! - 0.12)),
    }),
  );
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(warmth),
        origin: { x: center.x + s.range(-140, 140) * s.scale, y: center.y + s.range(-120, 120) * s.scale },
        velocity: { dx: s.range(-6, 6) * s.scale, dy: -s.range(6, 18) * s.scale },
        delay: s.range(0.35, 1.3),
        life: s.range(1.6, 2.4),
        size: s.range(14, 28) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < squeezes.length; index++) {
    const time = squeezes[index]!;
    s.cue('squeeze', time, index === 0 ? 0.92 : 0.78, center.x, index === 0 ? 0.96 : 1.08);
    s.haptic('swell', time, index === 0 ? 0.72 : 0.6, 0.08, index === 0 ? 0.62 : 0.72);
    s.light(makeParticle({ kind: 'ring', color: warmth[index]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: time, life: 0.9, size: 235 * s.scale }));
    const heartsCount = s.count(9);
    for (let h = 0; h < heartsCount; h++) {
      const angle = -Math.PI / 2 + (h / Math.max(heartsCount - 1, 1) - 0.5) * 2.4 + s.range(-0.1, 0.1);
      const speed = s.range(125, 210) * s.scale;
      s.front(
        makeParticle({
          kind: 'heart',
          color: s.pick(warmth),
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          gravity: 36 * s.scale,
          drag: 1.7,
          delay: time + 0.06,
          life: s.range(1.25, 1.75),
          size: s.range(14, 24) * s.scale,
          twinkle: s.chance(0.4),
          spin: 0.15,
          swayRate: 2.4,
          phase: s.range(0, 6.28),
        }),
      );
    }
  }
  for (let i = 0; i < s.count(22); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const reach = s.range(70, 160) * s.scale;
    s.light(
      makeParticle({
        kind: 'star',
        color: s.pick(warmth),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: { dx: Math.cos(angle) * 12 * s.scale, dy: Math.sin(angle) * 12 * s.scale },
        delay: s.range(0.45, 2.0),
        life: s.range(0.65, 1.1),
        size: s.range(5, 9.5) * s.scale,
        spin: s.range(-1.5, 1.5),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('padSwell', 0.45, 0.55, center.x, 0.88);
  s.motif(
    [
      [1.78, 1.0, 0.38],
      [2.02, 1.189, 0.42],
      [2.28, 1.498, 0.48],
    ],
    'notePluck',
    center.x,
  );
}

const METEOR_COLORS: readonly RGBA[] = [WHITE, rgb(0.7, 0.86, 1), rgb(1, 0.9, 0.68)];

function starShower(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  s.script.backdrop = 0.74;
  s.script.backdropColor = rgb(0.02, 0.03, 0.12);
  s.back(
    makeParticle({
      kind: 'ribbon',
      color: rgb(0.36, 0.52, 1),
      origin: { x: s.width / 2, y: s.height * 0.22 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.04,
      life: 4.2,
      size: 145 * s.scale,
      sway: 18 * s.scale,
      swayRate: 0.6,
      phase: s.range(0, 6.28),
    }),
  );
  s.back(
    makeParticle({
      kind: 'ribbon',
      color: rgb(0.62, 0.42, 0.95),
      origin: { x: s.width / 2, y: s.height * 0.32 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.14,
      life: 4.0,
      size: 110 * s.scale,
      sway: 14 * s.scale,
      swayRate: 0.8,
      phase: s.range(0, 6.28),
    }),
  );
  for (let i = 0; i < s.count(56); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: WHITE,
        origin: { x: s.width * s.unit(), y: s.height * s.range(0, 0.75) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0, 0.5),
        life: s.range(3.6, 4.3),
        size: s.range(0.7, 1.8) * s.scale,
        twinkle: true,
      }),
    );
  }
  const meteors = Math.max(4, s.count(11));
  const heading = Math.PI * s.range(0.62, 0.72);
  let wishTime = 3.0;
  let wishPoint: Point = { x: s.width * 0.42, y: s.height * 0.36 };
  for (let index = 0; index < meteors; index++) {
    const isWish = index === meteors - 1;
    const time = 0.22 + (index / Math.max(meteors, 1)) * 2.65 + s.range(-0.08, 0.08);
    const start: Point = {
      x: s.width * (isWish ? 0.88 : s.range(0.32, 1.15)),
      y: s.height * (isWish ? 0.12 : s.range(-0.05, 0.35)),
    };
    const speed = s.range(660, 960) * s.scale;
    const angle = heading + s.range(-0.05, 0.05);
    const vx = Math.cos(angle) * speed;
    const vy = Math.sin(angle) * speed;
    const big = isWish || s.chance(0.32);
    const life = isWish ? 0.72 : s.range(0.52, 0.8);
    const color = isWish ? rgb(1, 0.94, 0.72) : s.pick(METEOR_COLORS);
    s.light(
      makeParticle({
        kind: 'comet',
        color,
        origin: start,
        velocity: { dx: vx, dy: vy },
        delay: time,
        life,
        size: (big ? 2.8 : 1.6) * s.scale,
        trail: big ? 0.36 : 0.22,
      }),
    );
    s.cue('swoosh', time, big ? 0.74 : s.range(0.34, 0.54), start.x, isWish ? 0.82 : s.range(0.95, 1.38));
    if (big) {
      s.haptic('tap', time + 0.04, isWish ? 0.52 : 0.24, 0.82, 0.04);
    }
    if (!big) continue;
    for (let d = 0; d < s.count(10); d++) {
      const age = s.range(0.1, 0.65) * life;
      s.light(
        makeParticle({
          kind: 'spark',
          color: rgb(1, 0.95, 0.8),
          origin: { x: start.x + vx * age, y: start.y + vy * age },
          velocity: { dx: s.range(-14, 14) * s.scale, dy: s.range(10, 32) * s.scale },
          gravity: 38 * s.scale,
          delay: time + age,
          life: s.range(0.45, 0.78),
          size: 1.2 * s.scale,
          twinkle: true,
        }),
      );
    }
    if (isWish) {
      wishTime = time + life * 0.52;
      wishPoint = {
        x: Math.max(s.width * 0.2, Math.min(s.width * 0.8, start.x + vx * life * 0.52)),
        y: Math.max(s.height * 0.2, Math.min(s.height * 0.6, start.y + vy * life * 0.52)),
      };
    }
  }
  s.light(makeParticle({ kind: 'flash', color: rgb(1, 0.94, 0.75), origin: wishPoint, velocity: { dx: 0, dy: 0 }, delay: wishTime, life: 0.55, size: 135 * s.scale }));
  s.light(makeParticle({ kind: 'ring', color: rgb(0.78, 0.9, 1), origin: wishPoint, velocity: { dx: 0, dy: 0 }, delay: wishTime, life: 0.85, size: 165 * s.scale }));
  s.light(makeParticle({ kind: 'star', color: WHITE, origin: wishPoint, velocity: { dx: 0, dy: 0 }, delay: wishTime, life: 1.1, size: 28 * s.scale, spin: 0.6, phase: 0 }));
  s.cue('crystalChoir', wishTime, 0.55, wishPoint.x, 1.12);
  s.cue('sparklePing', wishTime + 0.06, 0.72, wishPoint.x, 1.24);
  s.haptic('swell', wishTime, 0.36, 0.55, 0.42);
  s.cue('padSwell', 0.15, 0.35, s.width / 2, 0.75);
}

const BLOSSOM_COLORS: readonly RGBA[] = [
  rgb(1, 0.66, 0.78),
  rgb(1, 0.82, 0.88),
  rgb(0.95, 0.5, 0.68),
  rgb(1, 0.92, 0.95),
];

function cherryBlossom(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  const dir = s.chance(0.5) ? 1 : -1;
  const wind = s.range(60, 118) * s.scale * dir;
  s.vignette(0.15, rgb(1, 0.76, 0.85), 0.18, 3.6);
  s.back(
    makeParticle({
      kind: 'glow',
      color: rgb(1, 0.84, 0.9),
      origin: { x: dir > 0 ? s.width * 0.2 : s.width * 0.8, y: s.height * 0.15 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.9,
      size: 230 * s.scale,
    }),
  );
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: s.pick(BLOSSOM_COLORS),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.1, 0.85) },
        velocity: { dx: wind * 0.25, dy: s.range(10, 24) * s.scale },
        delay: s.range(0, 0.9),
        life: s.range(2.5, 3.4),
        size: s.range(16, 36) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  const split = s.count(50);
  for (let index = 0; index < s.count(92); index++) {
    const layer = index % 3;
    const gust2 = index >= split;
    const size = (layer === 0 ? s.range(5, 7.5) : layer === 1 ? s.range(8, 11) : s.range(11.5, 15.5)) * s.scale;
    const fall = s.height * (layer === 0 ? s.range(0.13, 0.19) : layer === 1 ? s.range(0.19, 0.27) : s.range(0.25, 0.34));
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(BLOSSOM_COLORS),
        origin: { x: s.width * s.range(-0.15, 1.15) - wind * (gust2 ? 1.05 : 0.75), y: s.height * s.range(-0.14, 0.42) },
        velocity: { dx: wind * (gust2 ? 1.25 : 0.88) + s.range(-20, 20) * s.scale, dy: fall },
        delay: gust2 ? s.range(1.15, 2.0) : s.range(0, 1.15),
        life: s.range(2.8, 3.5),
        size,
        trail: 3,
        spin: s.range(-2.8, 2.8),
        flip: s.range(0.6, 1.6),
        sway: s.range(10, 24) * s.scale,
        swayRate: s.range(1.2, 2.5),
        phase: s.range(0, 6.28),
        motion: { kind: 'wave', amplitude: s.range(12, 28) * s.scale, frequency: s.range(1.6, 3.2) },
      }),
    );
  }
  s.cue('breeze', 0, 0.52, s.width * (dir > 0 ? 0.3 : 0.7), 1.06);
  s.cue('flutter', 1.25, 0.38, s.width / 2, 1.15);
  s.motif([
    [0.24, 1.335, 0.42],
    [0.52, 1.498, 0.46],
    [0.8, 1.587, 0.48],
    [1.14, 2.0, 0.52],
    [1.48, 2.119, 0.48],
    [1.88, 2.67, 0.56],
  ]);
  s.cue('windChime', 1.4, 0.38, s.width * (dir > 0 ? 0.7 : 0.3), 1.12);
  s.haptic('flutter', 0.25, 0.16, 0.45, 0.28);
  s.haptic('flutter', 1.35, 0.22, 0.52, 0.34);
}

function snow(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  const frostBlue = rgb(0.72, 0.88, 1);
  s.vignette(0.15, frostBlue, 0.22, 3.9);
  s.back(
    makeParticle({
      kind: 'glow',
      color: frostBlue,
      origin: { x: s.width / 2, y: s.height * 0.08 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 4.1,
      size: 250 * s.scale,
    }),
  );
  const gust = s.range(-20, 20) * s.scale;
  for (let i = 0; i < s.count(14); i++) {
    s.back(
      makeParticle({
        kind: 'bokeh',
        color: rgb(0.86, 0.94, 1),
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.05, 0.85) },
        velocity: { dx: gust * 0.3, dy: s.range(14, 28) * s.scale },
        delay: s.range(0, 0.9),
        life: s.range(2.8, 3.6),
        size: s.range(18, 36) * s.scale,
        twinkle: true,
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let index = 0; index < s.count(112); index++) {
    const layer = index % 3;
    const isCrystal = layer === 2 && index % 4 === 2;
    const size = isCrystal ? s.range(6.5, 11.5) : layer === 0 ? s.range(1.5, 2.7) : s.range(3.0, 4.8);
    const fall = s.height * (layer === 0 ? s.range(0.11, 0.16) : layer === 1 ? s.range(0.16, 0.22) : s.range(0.21, 0.29));
    s.front(
      makeParticle({
        kind: 'flake',
        color: rgb(0.94, 0.98, 1),
        origin: { x: s.width * s.range(-0.08, 1.08), y: s.height * s.range(-0.12, 0.45) },
        velocity: { dx: gust + s.range(-8, 8) * s.scale, dy: fall },
        delay: s.range(0, 1.35),
        life: s.range(3.1, 3.8),
        size: size * s.scale,
        twinkle: isCrystal,
        spin: isCrystal ? s.range(-1.1, 1.1) : 0,
        sway: s.range(8, 22) * s.scale,
        swayRate: s.range(0.7, 2.0),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(16); i++) {
    s.light(
      makeParticle({
        kind: 'star',
        color: WHITE,
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.1, 0.82) },
        velocity: { dx: gust * 0.2, dy: s.range(10, 22) * s.scale },
        delay: s.range(0.3, 2.8),
        life: s.range(0.55, 0.95),
        size: s.range(3.5, 7) * s.scale,
        spin: s.range(-1.2, 1.2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('breeze', 0, 0.38, s.width / 2, 1.18);
  s.motif([
    [0.22, 2.0, 0.36],
    [0.64, 2.996, 0.4],
    [1.06, 3.364, 0.38],
    [1.52, 2.67, 0.36],
    [2.04, 2.0, 0.42],
  ]);
  s.cue('crystalChoir', 1.35, 0.3, s.width / 2, 1.35);
  s.haptic('tap', 0.22, 0.15, 0.94, 0.03);
  s.haptic('tap', 1.06, 0.16, 0.95, 0.03);
  s.haptic('tap', 2.04, 0.14, 0.92, 0.03);
}

export const CLASSICS_CHOREOGRAPHIES: Record<string, (stage: EffectStage) => void> = {
  fireworks,
  firecrackers,
  celebration,
  balloons,
  sparkles,
  heart: hearts,
  heart_rain: heartRain,
  hug,
  star_shower: starShower,
  cherry_blossom: cherryBlossom,
  snow,
};
