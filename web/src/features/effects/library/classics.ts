import {
  makeParticle,
  particlePosition,
  rgb,
  white,
  type EffectStage,
  type Particle,
  type Point,
  type RGBA,
} from '../effectScript';

const WHITE = white(1);
const RED = rgb(1, 0.23, 0.19);
const ORANGE = rgb(1, 0.58, 0);
const YELLOW = rgb(1, 0.8, 0);
const GREEN = rgb(0.2, 0.78, 0.35);
const BLUE = rgb(0, 0.48, 1);
const PURPLE = rgb(0.69, 0.32, 0.87);
const PINK = rgb(1, 0.18, 0.33);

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
const SHELLS = ['peony', 'chrysanthemum', 'willow', 'ring', 'palm', 'heart', 'glitter'] as const;
type Shell = (typeof SHELLS)[number];

const CRACKER_RED: readonly RGBA[] = [
  rgb(0.86, 0.1, 0.12),
  rgb(0.7, 0.05, 0.08),
  rgb(0.95, 0.25, 0.15),
];

const CONFETTI_PALETTES: readonly (readonly RGBA[])[] = [
  [RED, ORANGE, YELLOW, GREEN, BLUE, PURPLE, PINK],
  [rgb(1, 0.84, 0.3), rgb(1, 0.95, 0.75), rgb(0.95, 0.6, 0.2), WHITE],
  [
    rgb(1, 0.45, 0.65),
    rgb(0.6, 0.85, 1),
    rgb(0.75, 1, 0.8),
    rgb(1, 0.95, 0.6),
    rgb(0.85, 0.7, 1),
  ],
  [rgb(0.1, 0.8, 0.9), rgb(1, 0.3, 0.5), rgb(1, 0.85, 0.2), WHITE],
];

const BALLOON_COLORS: readonly RGBA[] = [
  rgb(0.95, 0.25, 0.3),
  rgb(1, 0.62, 0.2),
  rgb(1, 0.84, 0.25),
  rgb(0.3, 0.75, 0.45),
  rgb(0.3, 0.55, 1),
  rgb(0.7, 0.4, 0.95),
  rgb(1, 0.45, 0.7),
];

const BLOSSOM_COLORS: readonly RGBA[] = [
  rgb(1, 0.66, 0.77),
  rgb(1, 0.8, 0.86),
  rgb(0.95, 0.52, 0.68),
  rgb(1, 0.88, 0.92),
];

const HEART_SETS: readonly (readonly string[])[] = [
  ['❤️'],
  ['💖', '💗', '💕'],
  ['❤️', '🩷', '🤍'],
  ['💘', '💝', '❤️'],
];

const LOVE_REDS: readonly RGBA[] = [
  rgb(1, 0.23, 0.4),
  rgb(0.95, 0.15, 0.3),
  rgb(1, 0.42, 0.6),
  rgb(1, 0.6, 0.75),
];

const HUG_WARMTH: readonly (readonly [RGBA, RGBA])[] = [
  [rgb(1, 0.55, 0.45), rgb(1, 0.75, 0.5)],
  [rgb(1, 0.5, 0.7), rgb(1, 0.7, 0.6)],
  [rgb(0.95, 0.6, 1), rgb(1, 0.65, 0.75)],
];

const SPARKLE_PALETTES: readonly (readonly RGBA[])[] = [
  [rgb(1, 0.8, 0.3), rgb(1, 0.93, 0.6)],
  [rgb(1, 0.5, 0.75), rgb(0.8, 0.6, 1)],
  [rgb(0.3, 0.85, 1), rgb(0.75, 0.95, 1)],
];

const METEOR_COLORS: readonly RGBA[] = [WHITE, rgb(0.7, 0.85, 1), rgb(1, 0.9, 0.7)];

// MARK: Fireworks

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
  const speed = 175 * s.scale * power;
  switch (shell) {
    case 'peony':
    case 'glitter':
      sphere(
        s,
        center,
        time,
        s.count(64),
        speed,
        colors[0],
        1.35,
        0.1,
        1.7,
        70 * s.scale,
        shell === 'glitter',
      );
      if (s.chance(0.5)) {
        sphere(
          s,
          center,
          time,
          s.count(28),
          speed * 0.5,
          colors[1],
          1.1,
          0.06,
          1.7,
          70 * s.scale,
          false,
        );
      }
      break;
    case 'chrysanthemum':
      sphere(s, center, time, s.count(80), speed * 1.05, colors[0], 1.6, 0.32, 1.9, 60 * s.scale, true);
      break;
    case 'willow':
      sphere(s, center, time, s.count(70), speed * 0.95, GOLD, 2.4, 0.5, 2.6, 95 * s.scale, true);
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
  const flight = finale ? s.range(0.5, 0.65) : s.range(0.62, 0.9);
  const start: Point = { x: startX, y: s.height + 12 };
  const rocketGravity = 160 * s.scale;
  const rocketVelocity = {
    dx: (burst.x - start.x) / flight,
    dy: (burst.y - start.y - 0.5 * rocketGravity * flight * flight) / flight,
  };
  const rocket = makeParticle({
    kind: 'comet',
    color: GOLD,
    origin: start,
    velocity: rocketVelocity,
    gravity: rocketGravity,
    delay: launch,
    life: flight,
    size: 2.2 * s.scale,
    trail: 0.16,
  });
  s.light(rocket);

  for (let drip = 0; drip < s.count(6); drip++) {
    const at = s.range(0.05, 0.9) * flight;
    const point = particlePosition(rocket, at);
    s.light(
      makeParticle({
        kind: 'spark',
        color: { ...GOLD, a: 0.8 },
        origin: point,
        velocity: { dx: s.range(-14, 14) * s.scale, dy: s.range(10, 40) * s.scale },
        gravity: 120 * s.scale,
        delay: launch + at,
        life: s.range(0.25, 0.45),
        size: 1 * s.scale,
        twinkle: drip % 2 === 0,
      }),
    );
  }
  if (!finale) {
    s.cue(s.chance(0.35) ? 'whistle' : 'launch', launch, s.range(0.5, 0.8), startX);
  }

  const time = launch + flight;
  const colors = s.pick(SHELL_COLORS);
  const power = (big ? 1.3 : 1) * s.range(0.9, 1.1);
  burstShell(s, shell, burst, time, colors, power);
  s.light(
    makeParticle({
      kind: 'flash',
      color: colors[1],
      origin: burst,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: 0.34,
      size: 76 * s.scale * power,
    }),
  );
  s.back(
    makeParticle({
      kind: 'glow',
      color: colors[0],
      origin: burst,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: 0.9,
      size: 115 * s.scale * power,
    }),
  );
  s.flash(time, colors[0], big ? 0.12 : 0.05, 0.4);
  if (finale) s.shake(time + 0.03, 3.5, 0.28, 24);
  s.cue('boom', time + 0.04, big ? 1 : s.range(0.62, 0.85), burst.x, big ? 0.88 : s.range(0.95, 1.15));
  if (shell === 'glitter' || shell === 'chrysanthemum' || shell === 'willow') {
    s.cue('crackle', time + s.range(0.42, 0.65), 0.72, burst.x);
  }
}

function fireworks(s: EffectStage): void {
  s.script.backdrop = 0.42;
  s.script.backdropColor = rgb(0.02, 0.03, 0.11);
  const base = 4 + s.random.nextMod(3);
  const shells =
    s.intensity === 'subtle' ? Math.max(2, base - 2) : s.intensity === 'epic' ? base + 1 : base;
  const spacing = s.intensity === 'epic' ? 0.85 : 1;
  const times: number[] = [];
  let clock = 0;
  for (let i = 0; i < shells; i++) {
    times.push(clock);
    clock += s.range(0.3, 0.48) * spacing;
  }
  const finale = clock + 0.18;
  const finaleShells = s.intensity === 'subtle' ? 2 : s.intensity === 'epic' ? 4 : 3;
  for (let index = 0; index < finaleShells; index++) {
    times.push(finale + index * 0.08);
  }
  let lastShell: Shell | undefined;
  for (let index = 0; index < times.length; index++) {
    let shell = s.pick(SHELLS);
    if (shell === lastShell) shell = s.pick(SHELLS);
    lastShell = shell;
    const isFinale = index >= shells;
    launchShell(
      s,
      isFinale && index === times.length - 1 ? 'willow' : shell,
      times[index]!,
      isFinale || s.chance(0.28),
      isFinale,
    );
  }
}

// MARK: Firecrackers

function popParticles(s: EffectStage, point: Point, time: number, big: boolean): void {
  const power = big ? 1.6 : s.range(0.85, 1.15);
  s.light(
    makeParticle({
      kind: 'flash',
      color: rgb(1, 0.92, 0.6),
      origin: point,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: big ? 0.22 : 0.13,
      size: 38 * s.scale * power,
    }),
  );
  if (big) {
    s.front(
      makeParticle({
        kind: 'flame',
        color: rgb(1, 0.42, 0.14),
        origin: point,
        velocity: { dx: 0, dy: -30 * s.scale },
        delay: time,
        life: 0.35,
        size: 20 * s.scale,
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
        color: s.chance(0.5) ? rgb(1, 0.75, 0.25) : rgb(1, 0.5, 0.15),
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
      color: white(0.75),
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
  const strings = s.chance(0.35) ? 2 : 1;
  for (let str = 0; str < strings; str++) {
    const pops = (strings === 1 ? 20 : 12) + s.random.nextMod(8);
    const point: Point = { x: s.width * s.range(0.15, 0.85), y: s.height * s.range(0.5, 0.82) };
    let heading = s.range(0, 2 * Math.PI);
    let clock = str * s.range(0.08, 0.2);
    for (let index = 0; index < pops; index++) {
      popParticles(s, { ...point }, clock, false);
      s.cue('pop', clock, s.range(0.55, 0.95), point.x, s.range(0.82, 1.32));
      clock += s.range(0.06, 0.13);
      heading += s.range(-0.9, 0.9);
      point.x += Math.cos(heading) * s.range(22, 44) * s.scale;
      point.y += Math.sin(heading) * s.range(16, 34) * s.scale;
      if (point.x < s.width * 0.08 || point.x > s.width * 0.92) {
        heading = Math.PI - heading;
        point.x = Math.min(Math.max(point.x, s.width * 0.08), s.width * 0.92);
      }
      if (point.y < s.height * 0.38 || point.y > s.height * 0.9) {
        heading = -heading;
        point.y = Math.min(Math.max(point.y, s.height * 0.38), s.height * 0.9);
      }
      if (index === pops - 1 && str === strings - 1) {
        const finale = clock + 0.12;
        for (let offset = 0; offset < 3; offset++) {
          const spot: Point = {
            x: point.x + s.range(-32, 32) * s.scale,
            y: point.y + s.range(-24, 24) * s.scale,
          };
          popParticles(s, spot, finale + offset * 0.05, true);
        }
        s.front(
          makeParticle({
            kind: 'ring',
            color: rgb(1, 0.75, 0.2),
            origin: { ...point },
            velocity: { dx: 0, dy: 0 },
            delay: finale,
            life: 0.55,
            size: 140 * s.scale,
          }),
        );
        s.flash(finale, rgb(1, 0.9, 0.75), 0.16, 0.3);
        s.shake(finale, 6.0, 0.32, 32);
        s.cue('bang', finale, 1, point.x);
        s.cue('crackle', finale + 0.22, 0.65, point.x);
      }
    }
  }
}

// MARK: Celebration

function cannon(
  s: EffectStage,
  origin: Point,
  aim: number,
  time: number,
  pieces: number,
  palette: readonly RGBA[],
  spread = 0.32,
): void {
  for (let i = 0; i < pieces; i++) {
    const angle = aim + s.range(-spread, spread);
    const speed = s.range(1_250, 2_050) * s.scale;
    s.confetti(
      origin,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
      time + s.range(0, 0.06),
      palette,
      260 * s.scale,
      3.2,
    );
  }
  s.cue('cannon', time, 0.9, origin.x);
}

function celebration(s: EffectStage): void {
  const palette = s.pick(CONFETTI_PALETTES);
  const variant = s.random.nextMod(3);
  const pieces = s.count(150);
  if (variant === 0) {
    const left: Point = { x: -4, y: s.height * 0.92 };
    const right: Point = { x: s.width + 4, y: s.height * 0.92 };
    const second = s.range(0.05, 0.2);
    const half = Math.trunc(pieces / 2);
    cannon(s, left, -Math.PI * s.range(0.28, 0.36), 0, half, palette);
    cannon(s, right, -Math.PI * s.range(0.64, 0.72), second, pieces - half, palette);
  } else if (variant === 1) {
    cannon(
      s,
      { x: s.width * s.range(0.4, 0.6), y: s.height + 4 },
      -Math.PI / 2,
      0,
      pieces,
      palette,
      0.55,
    );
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
    s.cue('cannon', 0, 0.5, s.width / 2);
  }
  const apex: Point = { x: s.width / 2, y: s.height * 0.34 };
  s.front(
    makeParticle({
      kind: 'ring',
      color: s.pick(palette),
      origin: apex,
      velocity: { dx: 0, dy: 0 },
      delay: 0.42,
      life: 0.7,
      size: 170 * s.scale,
    }),
  );
  for (let i = 0; i < s.count(26); i++) {
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick(palette),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.12, 0.65) },
        velocity: { dx: 0, dy: s.range(8, 28) * s.scale },
        delay: s.range(0.32, 1.9),
        life: s.range(0.55, 0.95),
        size: s.range(4.5, 9) * s.scale,
        spin: s.range(-2.5, 2.5),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('fanfare', 0.22, 0.68, s.width / 2, 1.12);
  s.cue('applause', 0.72, 0.55, s.width / 2);
  s.cue('shimmer', 1.15, 0.48, s.width * s.range(0.3, 0.7));
}

// MARK: Balloons

function popBalloon(s: EffectStage, balloon: Particle, age: number): void {
  const point = particlePosition(balloon, age);
  const time = balloon.delay + age;
  s.light(
    makeParticle({
      kind: 'flash',
      color: balloon.color,
      origin: point,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: 0.16,
      size: 42 * s.scale,
    }),
  );
  s.front(
    makeParticle({
      kind: 'ring',
      color: balloon.color,
      origin: point,
      velocity: { dx: 0, dy: 0 },
      delay: time,
      life: 0.38,
      size: 68 * s.scale,
    }),
  );
  for (let i = 0; i < s.count(12); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const speed = s.range(120, 260) * s.scale;
    s.confetti(
      point,
      { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
      time,
      [balloon.color, WHITE],
      260 * s.scale,
      2.6,
    );
  }
  s.cue('pop', time, 0.85, point.x, s.range(0.85, 1.3));
}

function balloons(s: EffectStage): void {
  for (let i = 0; i < s.count(18); i++) {
    const layer = i % 3;
    const size = (layer === 0 ? s.range(26, 34) : layer === 1 ? s.range(36, 46) : s.range(48, 58)) * s.scale;
    const start = s.range(1.06, 1.16);
    const rise = layer === 0 ? s.range(0.22, 0.28) : layer === 1 ? s.range(0.28, 0.35) : s.range(0.34, 0.42);
    const origin: Point = { x: s.width * s.range(0.06, 0.94), y: s.height * start };
    const color = s.pick(BALLOON_COLORS);
    const balloon = makeParticle({
      kind: 'balloon',
      color,
      origin,
      velocity: { dx: s.range(-9, 9) * s.scale, dy: -s.height * rise },
      delay: s.range(0, 1.25),
      life: (start + 0.2) / rise,
      size,
      sway: s.range(7, 18) * s.scale,
      swayRate: s.range(1.2, 2.4),
      phase: s.range(0, 6.28),
    });
    if (s.chance(0.32)) {
      const popAt = (start - s.range(0.14, 0.42)) / rise;
      if (balloon.delay + popAt < 4.1) {
        balloon.life = popAt;
        popBalloon(s, balloon, popAt);
      }
    }
    s.front(balloon);
  }
  for (let i = 0; i < s.count(24); i++) {
    s.confetti(
      { x: s.width * s.unit(), y: -20 - 120 * s.unit() * s.scale },
      { dx: s.range(-30, 30) * s.scale, dy: s.range(50, 120) * s.scale },
      s.range(0.2, 1.4),
      BALLOON_COLORS,
      110 * s.scale,
      1.3,
    );
  }
  s.cue('breeze', 0.05, 0.35, s.width / 2);
  s.cue('chime', 0.2, 0.5, s.width / 2, 1.15);
}

// MARK: Sparkles (inline)

function sparkles(s: EffectStage): void {
  const palette = s.pick(SPARKLE_PALETTES);
  const stars = s.count(24);
  for (let i = 0; i < stars; i++) {
    const frac = i / Math.max(stars - 1, 1);
    const x = s.width * (0.04 + 0.92 * frac + s.range(-0.06, 0.06));
    const y = s.height * s.range(0.1, 0.9);
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick(palette),
        origin: { x, y },
        velocity: { dx: s.range(-6, 6), dy: -s.range(6, 16) },
        delay: frac * 0.85 + s.range(0, 0.22),
        life: s.range(0.55, 0.95),
        size: s.range(5, 13),
        spin: s.range(-2.2, 2.2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(10); i++) {
    s.front(
      makeParticle({
        kind: 'shard',
        color: s.pick(palette),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.15, 0.85) },
        velocity: { dx: s.range(-8, 8), dy: -s.range(4, 14) },
        delay: s.range(0.12, 1.0),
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
        delay: s.range(0.05, 1.15),
        life: s.range(0.45, 0.75),
        size: s.range(1.2, 2.2),
        twinkle: true,
      }),
    );
  }
  s.cue('shimmer', 0, 0.45, s.width * 0.25);
  s.cue('chime', 0.28, 0.38, s.width * 0.5, 1.2);
  s.cue('windChime', 0.58, 0.35, s.width * 0.78, 1.35);
}

// MARK: Hearts

function hearts(s: EffectStage): void {
  s.script.glyphs = [...s.pick(HEART_SETS)];
  const glyphCount = s.script.glyphs.length;
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const beats = [0.22, 0.42, 0.98, 1.18];
  const rose = rgb(1, 0.34, 0.54);
  const blush = rgb(1, 0.65, 0.78);

  s.back(
    makeParticle({
      kind: 'glow',
      color: rose,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.04,
      life: 2.3,
      size: 195 * s.scale,
    }),
  );
  s.front(
    makeParticle({
      kind: 'heart',
      color: rose,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0,
      life: 1.85,
      size: 138 * s.scale,
      twinkle: true,
      spin: 0.04,
      swayRate: 2.2,
      beats,
    }),
  );
  for (let index = 0; index < beats.length; index++) {
    const beat = beats[index]!;
    const strong = index % 2 === 0;
    s.cue('heartbeat', beat, strong ? 0.92 : 0.62, center.x, strong ? 1.0 : 1.12);
    if (!strong) continue;
    s.front(
      makeParticle({
        kind: 'ring',
        color: blush,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: beat,
        life: 0.72,
        size: 205 * s.scale,
      }),
    );
    const sparks = s.count(18);
    for (let spark = 0; spark < sparks; spark++) {
      const angle = (spark / sparks) * 2 * Math.PI;
      const speed = s.range(125, 195) * s.scale;
      s.light(
        makeParticle({
          kind: 'spark',
          color: rgb(1, 0.52, 0.68),
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          drag: 2.4,
          delay: beat,
          life: 0.75,
          size: 1.7 * s.scale,
          trail: 0.08,
          twinkle: true,
        }),
      );
    }
  }
  for (let i = 0; i < s.count(28); i++) {
    s.front(
      makeParticle({
        kind: 'glyph',
        color: RED,
        origin: { x: s.width * s.range(0.06, 0.94), y: s.height + 30 },
        velocity: { dx: s.range(-14, 14) * s.scale, dy: -(s.height * s.range(0.38, 0.58)) },
        gravity: 0,
        drag: 0.35,
        delay: s.range(0.55, 1.65),
        life: s.range(1.6, 2.2),
        size: s.range(22, 42) * s.scale,
        trail: s.random.nextMod(glyphCount),
        sway: s.range(10, 24) * s.scale,
        swayRate: s.range(1.8, 3.6),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('harp', 1.28, 0.42, center.x, 0.92);
}

// MARK: Heart Rain

function heartRain(s: EffectStage): void {
  s.script.glyphs = [...s.pick(HEART_SETS)];
  const kinds = s.script.glyphs.length;
  const mist = rgb(1, 0.48, 0.68);
  for (const xFrac of [0.22, 0.5, 0.78]) {
    s.back(
      makeParticle({
        kind: 'glow',
        color: mist,
        origin: { x: s.width * xFrac, y: s.height * 0.16 },
        velocity: { dx: 0, dy: 14 * s.scale },
        delay: s.range(0, 0.4),
        life: 3.1,
        size: 145 * s.scale,
      }),
    );
  }
  for (let i = 0; i < s.count(26); i++) {
    const layer = i % 3;
    const size = (layer === 0 ? s.range(16, 24) : layer === 1 ? s.range(26, 36) : s.range(38, 48)) * s.scale;
    const speed =
      s.height * (layer === 0 ? s.range(0.24, 0.32) : layer === 1 ? s.range(0.32, 0.42) : s.range(0.4, 0.5));
    s.front(
      makeParticle({
        kind: 'glyph',
        color: RED,
        origin: { x: s.width * s.range(0.04, 0.96), y: -size - s.height * s.range(0, 0.14) },
        velocity: { dx: s.range(8, 26) * s.scale, dy: speed },
        delay: s.range(0, 1.7),
        life: s.range(2.6, 3.2),
        size,
        trail: s.random.nextMod(kinds),
        sway: s.range(10, 26) * s.scale,
        swayRate: s.range(1.4, 3.2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(26); i++) {
    const size = s.range(12, 34) * s.scale;
    s.front(
      makeParticle({
        kind: 'heart',
        color: s.pick(LOVE_REDS),
        origin: { x: s.width * s.range(0.03, 0.97), y: -size - s.height * s.range(0, 0.15) },
        velocity: { dx: s.range(-10, 10) * s.scale, dy: s.height * s.range(0.28, 0.42) },
        delay: s.range(0, 1.8),
        life: s.range(2.6, 3.1),
        size,
        twinkle: s.chance(0.35),
        spin: 0.25,
        sway: s.range(8, 20) * s.scale,
        swayRate: s.range(1.5, 3.2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(24); i++) {
    s.front(
      makeParticle({
        kind: 'star',
        color: rgb(1, 0.65, 0.8),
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
  s.cue('harp', 0.08, 0.52, s.width * 0.35, 1.15);
  s.cue('heartbeat', 0.48, 0.65, s.width / 2, 1.05);
  s.cue('windChime', 1.25, 0.48, s.width * 0.65, 1.1);
}

// MARK: Hug

function hug(s: EffectStage): void {
  s.script.glyphs = ['🤗', '💗', '💞'];
  const warmth = s.pick(HUG_WARMTH);
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const sides = [-1.0, 1.0] as const;
  for (let index = 0; index < sides.length; index++) {
    const side = sides[index]!;
    const startPoint: Point = {
      x: center.x + side * s.width * 0.68,
      y: center.y + s.range(-22, 22) * s.scale,
    };
    const meetPoint: Point = { x: center.x + side * 24 * s.scale, y: center.y };
    s.back(
      makeParticle({
        kind: 'glow',
        color: warmth[index]!,
        origin: startPoint,
        velocity: { dx: 0, dy: 0 },
        delay: 0,
        life: 2.5,
        size: 225 * s.scale,
        motion: { kind: 'spring', target: meetPoint, stiffness: 5.2, damping: 3.4 },
      }),
    );
    s.back(
      makeParticle({
        kind: 'arc',
        color: warmth[index]!,
        origin: startPoint,
        velocity: { dx: 0, dy: 0 },
        delay: 0.06,
        life: 2.2,
        size: 96 * s.scale,
        trail: Math.PI * 0.75,
        sway: 9 * s.scale,
        phase: side < 0 ? 0 : Math.PI,
        motion: { kind: 'spring', target: center, stiffness: 5.5, damping: 3.6 },
      }),
    );
  }
  const squeezes = [0.55, 1.25] as const;
  s.front(
    makeParticle({
      kind: 'heart',
      color: warmth[0],
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: squeezes[0] - 0.06,
      life: 1.85,
      size: 196 * s.scale,
      twinkle: true,
      spin: 0.05,
      swayRate: 2,
      beats: squeezes.map((t) => t - squeezes[0] + 0.06),
    }),
  );
  s.front(
    makeParticle({
      kind: 'glyph',
      color: ORANGE,
      origin: center,
      velocity: { dx: 0, dy: 0 },
      delay: 0.14,
      life: 2.0,
      size: 126 * s.scale,
      trail: 0,
      beats: squeezes.map((t) => t - 0.14),
    }),
  );
  for (let index = 0; index < squeezes.length; index++) {
    const time = squeezes[index]!;
    s.cue('squeeze', time, index === 0 ? 0.92 : 0.76, center.x, index === 0 ? 1.0 : 1.08);
    s.front(
      makeParticle({
        kind: 'ring',
        color: warmth[index]!,
        origin: center,
        velocity: { dx: 0, dy: 0 },
        delay: time,
        life: 0.85,
        size: 225 * s.scale,
      }),
    );
    const heartCount = s.count(7);
    for (let h = 0; h < heartCount; h++) {
      const angle =
        -Math.PI / 2 + (h / Math.max(heartCount - 1, 1) - 0.5) * 2.2 + s.range(-0.1, 0.1);
      const speed = s.range(145, 225) * s.scale;
      s.front(
        makeParticle({
          kind: 'glyph',
          color: PINK,
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          gravity: 55 * s.scale,
          drag: 1.6,
          delay: time + 0.05,
          life: s.range(1.15, 1.55),
          size: s.range(18, 30) * s.scale,
          trail: 1 + s.random.nextMod(2),
        }),
      );
    }
  }
  for (let i = 0; i < s.count(22); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const reach = s.range(70, 155) * s.scale;
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick(warmth),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: { dx: Math.cos(angle) * 12 * s.scale, dy: Math.sin(angle) * 12 * s.scale },
        delay: s.range(0.45, 1.9),
        life: s.range(0.65, 1.05),
        size: s.range(5, 9.5) * s.scale,
        spin: s.range(-1.5, 1.5),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('gong', 1.65, 0.38, center.x, 0.85);
}

// MARK: Star Shower

function starShower(s: EffectStage): void {
  s.script.backdrop = 0.72;
  s.script.backdropColor = rgb(0.02, 0.03, 0.12);
  s.back(
    makeParticle({
      kind: 'ribbon',
      color: rgb(0.42, 0.58, 1),
      origin: { x: s.width / 2, y: s.height * 0.24 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 4.1,
      size: 135 * s.scale,
      sway: 18 * s.scale,
      swayRate: 0.65,
      phase: s.range(0, 6.28),
    }),
  );
  for (let i = 0; i < s.count(52); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: WHITE,
        origin: { x: s.width * s.unit(), y: s.height * s.range(0, 0.72) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0, 0.5),
        life: s.range(3.6, 4.3),
        size: s.range(0.7, 1.7) * s.scale,
        twinkle: true,
      }),
    );
  }
  const meteors = s.count(11);
  const heading = Math.PI * s.range(0.62, 0.72);
  for (let index = 0; index < meteors; index++) {
    const time = 0.25 + (index / Math.max(meteors, 1)) * 2.85 + s.range(-0.1, 0.1);
    const start: Point = { x: s.width * s.range(0.3, 1.15), y: s.height * s.range(-0.05, 0.35) };
    const speed = s.range(650, 960) * s.scale;
    const angle = heading + s.range(-0.06, 0.06);
    const velocity = { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed };
    const big = index === meteors - 1 || s.chance(0.32);
    const life = s.range(0.55, 0.85);
    s.light(
      makeParticle({
        kind: 'comet',
        color: s.pick(METEOR_COLORS),
        origin: start,
        velocity,
        delay: time,
        life,
        size: (big ? 2.6 : 1.6) * s.scale,
        trail: big ? 0.34 : 0.2,
      }),
    );
    s.cue('swoosh', time, big ? 0.75 : s.range(0.35, 0.55), start.x, big ? 0.9 : s.range(1.0, 1.25));
    if (!big) continue;
    if (index === meteors - 1) {
      s.cue('sparklePing', time + 0.18, 0.65, s.width * 0.45, 1.15);
    }
    for (let j = 0; j < s.count(10); j++) {
      const age = s.range(0.1, 0.65) * life;
      s.light(
        makeParticle({
          kind: 'spark',
          color: rgb(1, 0.95, 0.8),
          origin: { x: start.x + velocity.dx * age, y: start.y + velocity.dy * age },
          velocity: { dx: s.range(-14, 14) * s.scale, dy: s.range(10, 32) * s.scale },
          gravity: 38 * s.scale,
          delay: time + age,
          life: s.range(0.45, 0.75),
          size: 1.2 * s.scale,
          twinkle: true,
        }),
      );
    }
  }
  s.cue('harp', 3.15, 0.5, s.width / 2, 1.1);
}

// MARK: Cherry Blossom

function cherryBlossom(s: EffectStage): void {
  s.script.glyphs = ['🌸'];
  const wind = s.range(55, 115) * s.scale * (s.chance(0.5) ? 1 : -1);
  s.back(
    makeParticle({
      kind: 'glow',
      color: rgb(1, 0.82, 0.88),
      origin: { x: wind > 0 ? s.width * 0.22 : s.width * 0.78, y: s.height * 0.16 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.8,
      size: 210 * s.scale,
    }),
  );
  for (let i = 0; i < s.count(78); i++) {
    const layer = i % 3;
    const size = (layer === 0 ? s.range(5, 7) : layer === 1 ? s.range(7.5, 10) : s.range(10.5, 13.5)) * s.scale;
    const fall =
      s.height * (layer === 0 ? s.range(0.14, 0.2) : layer === 1 ? s.range(0.2, 0.28) : s.range(0.26, 0.34));
    const origin: Point = {
      x: s.width * s.range(-0.15, 1.15) - wind * 0.85,
      y: s.height * s.range(-0.12, 0.42),
    };
    s.front(
      makeParticle({
        kind: 'confetti',
        color: s.pick(BLOSSOM_COLORS),
        origin,
        velocity: { dx: wind + s.range(-22, 22) * s.scale, dy: fall },
        delay: s.range(0, 1.45),
        life: s.range(3.0, 3.6),
        size,
        trail: 3,
        spin: s.range(-2.6, 2.6),
        flip: s.range(0.6, 1.5),
        sway: s.range(10, 22) * s.scale,
        swayRate: s.range(1.2, 2.4),
        phase: s.range(0, 6.28),
        motion: { kind: 'wave', amplitude: s.range(12, 26) * s.scale, frequency: s.range(1.6, 3.2) },
      }),
    );
  }
  for (let i = 0; i < s.count(7); i++) {
    s.front(
      makeParticle({
        kind: 'glyph',
        color: PINK,
        origin: { x: s.width * s.range(0, 1) - wind * 0.8, y: -40 * s.scale },
        velocity: { dx: wind, dy: s.height * s.range(0.22, 0.3) },
        delay: s.range(0.2, 1.4),
        life: s.range(3.0, 3.4),
        size: s.range(24, 36) * s.scale,
        trail: 0,
        sway: s.range(10, 24) * s.scale,
        swayRate: s.range(1, 2),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('breeze', 0, 0.58, s.width / 2);
  s.cue('windChime', 0.45, 0.52, s.width * s.range(0.3, 0.7), 1.05);
  s.cue('harp', 1.75, 0.34, s.width * s.range(0.3, 0.7), 1.18);
}

// MARK: Snow

function snow(s: EffectStage): void {
  s.script.glyphs = ['❄️'];
  s.back(
    makeParticle({
      kind: 'glow',
      color: rgb(0.68, 0.84, 1),
      origin: { x: s.width / 2, y: s.height * 0.08 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 4.0,
      size: 240 * s.scale,
    }),
  );
  const gust = s.range(-18, 18) * s.scale;
  for (let i = 0; i < s.count(102); i++) {
    const layer = i % 3;
    const isCrystal = layer === 2 && i % 6 === 2;
    const size = isCrystal ? s.range(5.5, 9.5) : layer === 0 ? s.range(1.4, 2.6) : s.range(2.8, 4.6);
    const fall =
      s.height * (layer === 0 ? s.range(0.11, 0.16) : layer === 1 ? s.range(0.16, 0.22) : s.range(0.21, 0.28));
    s.front(
      makeParticle({
        kind: 'flake',
        color: rgb(0.94, 0.98, 1),
        origin: { x: s.width * s.range(-0.08, 1.08), y: s.height * s.range(-0.12, 0.45) },
        velocity: { dx: gust + s.range(-8, 8) * s.scale, dy: fall },
        delay: s.range(0, 1.3),
        life: s.range(3.2, 3.8),
        size: size * s.scale,
        twinkle: isCrystal,
        spin: isCrystal ? s.range(-1.1, 1.1) : 0,
        sway: s.range(8, 22) * s.scale,
        swayRate: s.range(0.7, 2.0),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(5); i++) {
    s.front(
      makeParticle({
        kind: 'glyph',
        color: WHITE,
        origin: { x: s.width * s.range(0.08, 0.92), y: -30 * s.scale },
        velocity: { dx: gust * 0.6, dy: s.height * s.range(0.17, 0.23) },
        delay: s.range(0.15, 1.2),
        life: s.range(3.2, 3.6),
        size: s.range(22, 32) * s.scale,
        trail: 0,
        sway: s.range(10, 22) * s.scale,
        swayRate: s.range(0.8, 1.6),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('breeze', 0, 0.42, s.width / 2);
  s.cue('windChime', 0.35, 0.42, s.width * s.range(0.3, 0.7), 1.38);
  s.cue('shimmer', 1.75, 0.32, s.width * s.range(0.3, 0.7), 1.25);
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
