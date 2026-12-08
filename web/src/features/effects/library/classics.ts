import {
  assignSheetMaterials,
  EffectStage,
  fallingPlate,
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
  s.script.backdrop = 0.2;
  s.script.backdropColor = rgb(0.08, 0.03, 0.02);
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
    const origin: Point = { x: side < 0 ? s.width * 0.08 : s.width * 0.92, y: s.height * 0.92 };
    for (let i = 0; i < s.count(10); i++) {
      const angle = (side < 0 ? -Math.PI * 0.32 : -Math.PI * 0.68) + s.range(-0.24, 0.24);
      const speed = s.range(920, 1_480) * s.scale;
      s.front(
        makeParticle({
          kind: 'confetti',
          color: s.pick(palette),
          origin,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          gravity: 220 * s.scale,
          drag: 2.6,
          delay: (side < 0 ? 0.02 : 0.12) + s.range(0, 0.08),
          life: s.range(2.3, 3.0),
          size: s.range(6.5, 9.5) * s.scale,
          trail: 2,
          spin: s.range(-6, 6),
          flip: s.range(1.4, 3.2),
          sway: s.range(10, 22) * s.scale,
          swayRate: s.range(2.2, 4.4),
          phase: s.range(0, 6.28),
        }),
      );
    }
  }
  const apex: Point = { x: s.width / 2, y: s.height * 0.34 };
  s.back(makeParticle({ kind: 'glow', color: s.pick(palette), origin: apex, velocity: { dx: 0, dy: 0 }, delay: 0.25, life: 1.9, size: 175 * s.scale }));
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
  s.cue('fanfare', 0.22, 0.72, s.width / 2, 1.06);
  s.cue('applause', 0.56, 0.62, s.width / 2, 1.05);
  s.cue('shimmer', 1.05, 0.46, s.width * s.range(0.3, 0.7), 1.18);
  s.haptic('flutter', 0.55, 0.36, 0.82, 0.32);
  // Phase 2 materials: gold/silver sheets flash like foil as they flip; coloured sheets shade like paper.
  assignSheetMaterials(s.script);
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
  [rgb(0.95, 0.68, 0.12), rgb(1, 0.84, 0.32)],
  [rgb(0.92, 0.34, 0.66), rgb(0.72, 0.44, 0.96)],
  [rgb(0.14, 0.68, 0.96), rgb(0.42, 0.84, 1)],
];

function sparkles(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const palette = s.pick(SPARKLE_PALETTES);
  const sweepPts: Point[] = [];
  for (let step = 0; step <= 24; step++) {
    const u = step / 24;
    sweepPts.push({
      x: s.width * (0.04 + 0.92 * u),
      y: s.height * (0.76 - 0.52 * u + 0.12 * Math.sin(u * Math.PI * 2)),
    });
  }
  s.stroke(sweepPts, palette[0], 0.02, 1.1, 2.0, 0.36, true, false);
  s.stroke(sweepPts, palette[1], 0.04, 1.05, 1.6, 0.32, false, true);

  const stars = s.count(24);
  for (let index = 0; index < stars; index++) {
    const frac = index / Math.max(stars - 1, 1);
    const x = s.width * (0.04 + 0.92 * frac + s.range(-0.06, 0.06));
    const y = s.height * s.range(0.1, 0.9);
    const delay = frac * 0.82 + s.range(0, 0.2);
    s.front(
      makeParticle({
        kind: 'star',
        color: s.pick(palette),
        origin: { x, y },
        velocity: { dx: s.range(-6, 6), dy: -s.range(6, 16) },
        delay,
        life: s.range(0.55, 0.95),
        size: s.range(6.0, 14.0),
        spin: s.range(-2.0, 2.0),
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
        delay: s.range(0.12, 0.98),
        life: s.range(0.5, 0.85),
        size: s.range(3.8, 7.2),
        twinkle: true,
        spin: s.range(-1.8, 1.8),
        phase: s.range(0, 6.28),
      }),
    );
  }
  for (let i = 0; i < s.count(12); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: palette[1],
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.1, 0.9) },
        velocity: { dx: s.range(-12, 12), dy: -s.range(8, 22) },
        delay: s.range(0.05, 1.1),
        life: s.range(0.45, 0.75),
        size: s.range(1.3, 2.3),
        twinkle: true,
      }),
    );
  }
  s.cue('shimmer', 0.02, 0.44, s.width * 0.35, 1.28);
  s.cue('sparklePing', 0.28, 0.46, s.width * 0.65, 1.48);
  s.cue('crystalChoir', 0.16, 0.36, s.width / 2, 1.52);
  s.haptic('tap', 0.12, 0.14, 0.94, 0.03);
  s.haptic('tap', 0.44, 0.16, 0.94, 0.03);
}

function hearts(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const center: Point = { x: s.width / 2, y: s.height * 0.42 };
  const beats = [0.22, 0.42, 0.98, 1.18];
  const ruby = rgb(0.92, 0.14, 0.34);
  const rose = rgb(1, 0.32, 0.52);
  const blush = rgb(1, 0.64, 0.78);
  const gold = rgb(0.98, 0.76, 0.36);

  s.vignette(0.05, ruby, 0.22, 2.8);
  s.back(makeParticle({ kind: 'glow', color: rose, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.04, life: 2.5, size: 215 * s.scale }));
  s.light(makeParticle({ kind: 'heart', color: { ...blush, a: 0.55 }, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0.02, life: 2.0, size: 162 * s.scale, twinkle: true, spin: 0.03, swayRate: 2.2, beats }));
  s.front(makeParticle({ kind: 'heart', color: ruby, origin: center, velocity: { dx: 0, dy: 0 }, delay: 0, life: 2.05, size: 142 * s.scale, twinkle: true, spin: 0.04, swayRate: 2.2, beats }));
  for (let index = 0; index < beats.length; index++) {
    const beat = beats[index]!;
    const strong = index % 2 === 0;
    s.cue('heartbeat', beat, strong ? 0.92 : 0.64, center.x, strong ? 0.88 : 1.18);
    s.haptic('tap', beat, strong ? 0.86 : 0.56, strong ? 0.12 : 0.26, 0.05);
    if (!strong) continue;
    s.back(makeParticle({ kind: 'glow', color: blush, origin: center, velocity: { dx: 0, dy: 0 }, delay: beat, life: 0.68, size: 235 * s.scale }));
    const sparks = s.count(16);
    for (let spark = 0; spark < sparks; spark++) {
      const angle = (spark / sparks) * 2 * Math.PI;
      const speed = s.range(115, 190) * s.scale;
      s.front(
        makeParticle({
          kind: 'star',
          color: spark % 3 === 0 ? gold : rose,
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed },
          drag: 2.5,
          delay: beat,
          life: 0.78,
          size: s.range(4.0, 7.2) * s.scale,
          spin: s.range(-2, 2),
          phase: s.range(0, 6.28),
        }),
      );
    }
  }
  const heartPalette = [ruby, rose, blush, rgb(0.96, 0.18, 0.36)];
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
      [1.32, 0.794, 0.42],
      [1.52, 1.0, 0.46],
      [1.72, 1.189, 0.5],
      [1.96, 1.498, 0.54],
    ],
    'harp',
    center.x,
  );
}

function heartRain(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const palette = [rgb(0.92, 0.16, 0.36), rgb(1, 0.36, 0.56), rgb(1, 0.62, 0.76), rgb(0.98, 0.76, 0.48)];
  s.vignette(0.1, palette[1]!, 0.16, 3.4);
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
  for (let index = 0; index < s.count(54); index++) {
    const layer = index % 3;
    const size = (layer === 0 ? s.range(11, 17) : layer === 1 ? s.range(20, 30) : s.range(32, 46)) * s.scale;
    const speed = s.height * (layer === 0 ? s.range(0.2, 0.28) : layer === 1 ? s.range(0.28, 0.38) : s.range(0.36, 0.46));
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
  for (let i = 0; i < s.count(18); i++) {
    s.front(
      makeParticle({
        kind: 'star',
        color: palette[3]!,
        origin: { x: s.width * s.range(0.05, 0.95), y: s.height * s.range(0.05, 0.85) },
        velocity: { dx: 8 * s.scale, dy: s.range(12, 32) * s.scale },
        delay: s.range(0.2, 2.5),
        life: s.range(0.6, 1.0),
        size: s.range(3.5, 7.2) * s.scale,
        spin: s.range(-1.8, 1.8),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('padSwell', 0.06, 0.44, s.width / 2, 1.0);
  s.motif(
    [
      [0.16, 1.498, 0.42],
      [0.48, 1.335, 0.44],
      [0.82, 1.122, 0.44],
      [1.2, 1.498, 0.48],
    ],
    'harp',
  );
  s.haptic('pulse', 0.55, 0.14, 0.1, 0.36);
}

const HUG_WARMTH: readonly (readonly [RGBA, RGBA])[] = [
  [rgb(0.94, 0.36, 0.34), rgb(0.94, 0.58, 0.24)],
  [rgb(0.92, 0.32, 0.56), rgb(0.94, 0.52, 0.36)],
  [rgb(0.82, 0.36, 0.88), rgb(0.94, 0.44, 0.58)],
];

function hug(s: EffectStage): void {
  s.script.acousticSpace = 'intimate';
  const warmth = s.pick(HUG_WARMTH);
  const center: Point = { x: s.width / 2, y: s.height * 0.45 };
  const squeezes = [0.55, 1.32];

  s.vignette(0.1, warmth[0], 0.34, 2.9);
  for (let index = 0; index < 2; index++) {
    const side = index === 0 ? -1 : 1;
    const startPoint: Point = { x: center.x + side * s.width * 0.68, y: center.y + s.range(-14, 14) * s.scale };
    const meetPoint: Point = { x: center.x + side * 18 * s.scale, y: center.y };
    s.back(
      makeParticle({
        kind: 'glow',
        color: warmth[index]!,
        origin: startPoint,
        velocity: { dx: 0, dy: 0 },
        delay: 0,
        life: 2.8,
        size: 245 * s.scale,
        motion: { kind: 'spring', target: meetPoint, stiffness: 4.8, damping: 3.3 },
      }),
    );
    s.back(
      makeParticle({
        kind: 'arc',
        color: warmth[index]!,
        origin: startPoint,
        velocity: { dx: 0, dy: 0 },
        delay: 0.05,
        life: 2.5,
        size: 118 * s.scale,
        trail: Math.PI * 0.85,
        sway: 14 * s.scale,
        phase: side < 0 ? 0 : Math.PI,
        motion: { kind: 'spring', target: center, stiffness: 5.0, damping: 3.4 },
      }),
    );
    for (let strand = 0; strand < 2; strand++) {
      const armPts: Point[] = [];
      const verticalSign = (side < 0 ? -1 : 1) * (strand === 0 ? 1 : -0.75);
      for (let step = 0; step <= 20; step++) {
        const u = step / 20;
        armPts.push({
          x: (side < 0 ? -16 : s.width + 16) - side * (s.width * 0.78) * u,
          y: center.y + Math.sin(u * Math.PI * 1.12) * 62 * s.scale * verticalSign + (strand - 0.5) * 18 * s.scale,
        });
      }
      s.stroke(armPts, warmth[index]!, 0.02 + strand * 0.08, 2.45, (strand === 0 ? 7.5 : 4.2) * s.scale, 0, true, false);
    }
  }
  for (let index = 0; index < squeezes.length; index++) {
    const time = squeezes[index]!;
    s.cue('squeeze', time, index === 0 ? 0.9 : 0.76, center.x, index === 0 ? 0.96 : 1.08);
    s.haptic('swell', time, index === 0 ? 0.68 : 0.56, 0.08, index === 0 ? 0.64 : 0.72);
    s.back(makeParticle({ kind: 'glow', color: warmth[index]!, origin: center, velocity: { dx: 0, dy: 0 }, delay: time, life: 1.05, size: 265 * s.scale }));
    for (let h = 0; h < s.count(7); h++) {
      const spreadX = s.range(-44, 44) * s.scale;
      s.front(
        makeParticle({
          kind: 'heart',
          color: s.pick(warmth),
          origin: { x: center.x + spreadX, y: center.y + s.range(-18, 22) * s.scale },
          velocity: { dx: spreadX * 0.65, dy: -s.range(65, 130) * s.scale },
          drag: 1.15,
          delay: time + s.range(0.02, 0.22),
          life: s.range(1.1, 1.55),
          size: s.range(10, 16) * s.scale,
          phase: s.range(0, 6.28),
          motion: { kind: 'wave', amplitude: s.range(6, 14) * s.scale, frequency: s.range(2.2, 3.6) },
        }),
      );
    }
    for (let j = 0; j < s.count(12); j++) {
      const angle = s.range(0, 2 * Math.PI);
      const speed = s.range(70, 155) * s.scale;
      s.front(
        makeParticle({
          kind: 'star',
          color: s.pick(warmth),
          origin: center,
          velocity: { dx: Math.cos(angle) * speed, dy: Math.sin(angle) * speed - 24 * s.scale },
          drag: 1.8,
          delay: time + 0.04,
          life: s.range(1.0, 1.55),
          size: s.range(4.5, 8.5) * s.scale,
          spin: s.range(-1.4, 1.4),
          phase: s.range(0, 6.28),
        }),
      );
    }
  }
  for (let i = 0; i < s.count(24); i++) {
    const angle = s.range(0, 2 * Math.PI);
    const reach = s.range(55, 165) * s.scale;
    s.light(
      makeParticle({
        kind: 'spark',
        color: s.pick(warmth),
        origin: { x: center.x + Math.cos(angle) * reach, y: center.y + Math.sin(angle) * reach },
        velocity: { dx: Math.cos(angle) * 10 * s.scale, dy: -s.range(10, 28) * s.scale },
        delay: s.range(0.35, 2.0),
        life: s.range(0.85, 1.35),
        size: s.range(1.6, 3.0) * s.scale,
        twinkle: true,
      }),
    );
  }
  s.cue('padSwell', 0.42, 0.54, center.x, 0.88);
  s.motif(
    [
      [1.78, 1.0, 0.38],
      [2.04, 1.189, 0.42],
      [2.32, 1.498, 0.46],
    ],
    'harp',
    center.x,
  );
}

const METEOR_COLORS: readonly RGBA[] = [WHITE, rgb(0.72, 0.88, 1), rgb(1, 0.9, 0.66)];

function starShower(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  s.script.backdrop = 0.78;
  s.script.backdropColor = rgb(0.015, 0.025, 0.1);
  for (let step = 0; step < 4; step++) {
    const u = step / 3;
    s.back(
      makeParticle({
        kind: 'glow',
        color: rgb(0.22, 0.32, 0.68),
        origin: { x: s.width * (0.85 - 0.68 * u), y: s.height * (0.12 + 0.46 * u) },
        velocity: { dx: 0, dy: 0 },
        delay: 0.05 + u * 0.12,
        life: 4.0,
        size: 155 * s.scale,
      }),
    );
  }
  for (let i = 0; i < s.count(64); i++) {
    s.light(
      makeParticle({
        kind: 'spark',
        color: s.pick(METEOR_COLORS),
        origin: { x: s.width * s.unit(), y: s.height * s.range(0, 0.78) },
        velocity: { dx: 0, dy: 0 },
        delay: s.range(0, 0.45),
        life: s.range(3.5, 4.2),
        size: s.range(0.65, 1.9) * s.scale,
        twinkle: true,
      }),
    );
  }
  const meteors = Math.max(5, s.count(13));
  const heading = Math.PI * s.range(0.63, 0.71);
  let wishTime = 2.85;
  let wishPoint: Point = { x: s.width * 0.42, y: s.height * 0.36 };
  for (let index = 0; index < meteors; index++) {
    const isWish = index === meteors - 1;
    const time = 0.18 + (index / Math.max(meteors, 1)) * 2.55 + s.range(-0.07, 0.07);
    const start: Point = {
      x: s.width * (isWish ? 0.9 : s.range(0.3, 1.15)),
      y: s.height * (isWish ? 0.1 : s.range(-0.04, 0.36)),
    };
    const speed = s.range(680, 980) * s.scale;
    const angle = heading + s.range(-0.04, 0.04);
    const vx = Math.cos(angle) * speed;
    const vy = Math.sin(angle) * speed;
    const big = isWish || s.chance(0.35);
    const life = isWish ? 0.74 : s.range(0.5, 0.78);
    const color = isWish ? rgb(1, 0.94, 0.7) : s.pick(METEOR_COLORS);
    s.light(
      makeParticle({
        kind: 'comet',
        color,
        origin: start,
        velocity: { dx: vx, dy: vy },
        delay: time,
        life,
        size: (big ? 2.9 : 1.6) * s.scale,
        trail: big ? 0.4 : 0.24,
      }),
    );
    s.cue('swoosh', time, big ? 0.68 : s.range(0.3, 0.5), start.x, isWish ? 0.84 : s.range(0.95, 1.38));
    if (!big) continue;
    for (let d = 0; d < s.count(12); d++) {
      const age = s.range(0.08, 0.68) * life;
      s.light(
        makeParticle({
          kind: 'spark',
          color: rgb(1, 0.95, 0.78),
          origin: { x: start.x + vx * age, y: start.y + vy * age },
          velocity: { dx: s.range(-14, 14) * s.scale, dy: s.range(10, 30) * s.scale },
          gravity: 34 * s.scale,
          delay: time + age,
          life: s.range(0.42, 0.75),
          size: 1.2 * s.scale,
          twinkle: true,
        }),
      );
    }
    if (isWish) {
      wishTime = time + life * 0.5;
      wishPoint = {
        x: Math.max(s.width * 0.22, Math.min(s.width * 0.78, start.x + vx * life * 0.5)),
        y: Math.max(s.height * 0.2, Math.min(s.height * 0.58, start.y + vy * life * 0.5)),
      };
    }
  }
  s.light(makeParticle({ kind: 'flash', color: rgb(1, 0.94, 0.75), origin: wishPoint, velocity: { dx: 0, dy: 0 }, delay: wishTime, life: 0.52, size: 120 * s.scale }));
  s.light(makeParticle({ kind: 'star', color: WHITE, origin: wishPoint, velocity: { dx: 0, dy: 0 }, delay: wishTime, life: 1.05, size: 32 * s.scale, spin: 0.45, phase: 0 }));
  s.light(makeParticle({ kind: 'star', color: rgb(0.76, 0.9, 1), origin: wishPoint, velocity: { dx: 0, dy: 0 }, delay: wishTime + 0.04, life: 0.95, size: 20 * s.scale, spin: -0.45, phase: Math.PI / 4 }));
  s.cue('crystalChoir', wishTime, 0.52, wishPoint.x, 1.12);
  s.cue('shimmer', wishTime + 0.05, 0.58, wishPoint.x, 1.24);
  s.haptic('swell', wishTime, 0.22, 0.35, 0.38);
  s.cue('padSwell', 0.14, 0.34, s.width / 2, 0.76);
}

const BLOSSOM_COLORS: readonly RGBA[] = [
  rgb(0.96, 0.4, 0.6),
  rgb(0.98, 0.56, 0.72),
  rgb(0.88, 0.28, 0.5),
  rgb(0.99, 0.68, 0.8),
];

function cherryBlossom(s: EffectStage): void {
  s.script.acousticSpace = 'outdoor';
  const dir = s.chance(0.5) ? 1 : -1;
  const wind = s.range(78, 132) * s.scale * dir;
  s.vignette(0.15, rgb(1, 0.74, 0.84), 0.14, 3.4);
  s.back(
    makeParticle({
      kind: 'glow',
      color: rgb(1, 0.84, 0.9),
      origin: { x: dir > 0 ? s.width * 0.18 : s.width * 0.82, y: s.height * 0.14 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.05,
      life: 3.6,
      size: 210 * s.scale,
    }),
  );
  for (let g = 0; g < 2; g++) {
    const pts: Point[] = [];
    const yBase = s.height * (0.26 + g * 0.28);
    for (let step = 0; step <= 18; step++) {
      const u = step / 18;
      const x = dir > 0 ? s.width * (-0.08 + 1.16 * u) : s.width * (1.08 - 1.16 * u);
      const y = yBase + s.height * 0.18 * u + Math.sin(u * Math.PI * 2.2 + g) * 24 * s.scale;
      pts.push({ x, y });
    }
    s.stroke(pts, rgb(0.92, 0.56, 0.72, 0.58), 0.18 + g * 1.05, 1.45, 1.7 * s.scale, 0.34, false, false);
  }
  const split = s.count(48);
  for (let index = 0; index < s.count(96); index++) {
    const layer = index % 3;
    const gust2 = index >= split;
    const size = (layer === 0 ? s.range(5.2, 7.6) : layer === 1 ? s.range(8.2, 11.4) : s.range(11.8, 15.2)) * s.scale;
    const fall = s.height * (layer === 0 ? s.range(0.11, 0.17) : layer === 1 ? s.range(0.16, 0.23) : s.range(0.21, 0.29));
    s.front(
      fallingPlate(makeParticle({
        kind: 'confetti',
        color: s.pick(BLOSSOM_COLORS),
        origin: { x: s.width * s.range(-0.18, 1.18) - wind * (gust2 ? 1.1 : 0.78), y: s.height * s.range(-0.14, 0.36) },
        velocity: { dx: wind * (gust2 ? 1.28 : 0.92) + s.range(-18, 18) * s.scale, dy: fall },
        delay: gust2 ? s.range(1.05, 1.85) : s.range(0, 1.05),
        life: s.range(2.5, 3.1),
        size,
        trail: 11,
        spin: s.range(-3.2, 3.2),
        flip: s.range(0.8, 1.9),
        sway: s.range(8, 20) * s.scale,
        swayRate: s.range(1.3, 2.7),
        phase: s.range(0, 6.28),
        motion: { kind: 'wave', amplitude: s.range(14, 30) * s.scale, frequency: s.range(1.8, 3.4) },
      }), index % 3 !== 0, 'petal'),
    );
  }
  s.cue('breeze', 0, 0.48, s.width * (dir > 0 ? 0.3 : 0.7), 1.08);
  s.cue('flutter', 1.15, 0.36, s.width / 2, 1.16);
  s.motif(
    [
      [0.22, 1.335, 0.36],
      [0.64, 1.587, 0.4],
      [1.18, 2.0, 0.42],
      [1.76, 2.67, 0.44],
    ],
    'windChime',
  );
  s.haptic('swell', 1.15, 0.1, 0.14, 0.48);
}

function snow(s: EffectStage): void {
  s.script.acousticSpace = 'cathedral';
  s.script.backdrop = 0.16;
  s.script.backdropColor = rgb(0.1, 0.16, 0.28);
  const frostBlue = rgb(0.62, 0.8, 0.98);
  s.vignette(0.08, frostBlue, 0.18, 3.7);
  s.back(
    makeParticle({
      kind: 'glow',
      color: frostBlue,
      origin: { x: s.width / 2, y: s.height * 0.06 },
      velocity: { dx: 0, dy: 0 },
      delay: 0.04,
      life: 3.6,
      size: 220 * s.scale,
    }),
  );
  const gust = s.range(-26, 26) * s.scale;
  const earlyCap = s.count(28);
  for (let index = 0; index < s.count(118); index++) {
    const layer = index % 3;
    const isCrystal = layer === 2;
    const size = isCrystal ? s.range(6.8, 11.8) : layer === 0 ? s.range(1.8, 3.0) : s.range(3.6, 5.4);
    const fall = s.height * (layer === 0 ? s.range(0.12, 0.17) : layer === 1 ? s.range(0.17, 0.24) : s.range(0.22, 0.31));
    const earlyEntry = index < earlyCap;
    const spawnY = earlyEntry ? s.height * s.range(-0.02, 0.42) : s.height * s.range(-0.14, 0.04);
    const delay = earlyEntry ? s.range(0, 0.22) : s.range(0.08, 1.35);
    // Far flakes are fainter (aerial perspective); the near crystal layer stays crisp.
    const tint = isCrystal ? rgb(0.76, 0.88, 0.99) : rgb(0.8, 0.9, 0.99, layer === 0 ? 0.62 : 1);
    const flake = makeParticle({
      kind: 'flake',
      color: tint,
      origin: { x: s.width * s.range(-0.1, 1.1), y: spawnY },
      velocity: { dx: gust * (0.65 + 0.35 * layer) + s.range(-10, 10) * s.scale, dy: fall },
      delay,
      life: s.range(2.4, 2.85),
      size: size * s.scale,
      trail: index % 3,
      twinkle: isCrystal,
      spin: isCrystal ? s.range(-0.95, 0.95) : 0,
      sway: s.range(9, 24) * s.scale,
      swayRate: s.range(0.55, 1.65),
      phase: s.range(0, 6.28),
    });
    // One shared gust front sweeps the whole field (near layers ride it harder: parallax), replacing most of the
    // per-flake sway, and crystal plates tumble in 3D. Derived from values already drawn, so the stream is unchanged.
    flake.motion = { kind: 'gust', strength: Math.sign(gust || 1) * 46 * (0.45 + 0.4 * layer) * s.scale, rate: 1.25, lag: 0.006 / s.scale };
    flake.sway *= 0.45;
    if (isCrystal) flake.flip = 0.25 + 0.05 * (index % 7);
    s.front(flake);
  }
  for (let i = 0; i < s.count(10); i++) {
    s.front(
      makeParticle({
        kind: 'star',
        color: rgb(0.66, 0.82, 0.98),
        origin: { x: s.width * s.range(0.08, 0.92), y: s.height * s.range(0.12, 0.82) },
        velocity: { dx: gust * 0.25, dy: s.range(12, 24) * s.scale },
        delay: s.range(0.35, 2.6),
        life: s.range(0.5, 0.85),
        size: s.range(3.2, 6.0) * s.scale,
        spin: s.range(-1.0, 1.0),
        phase: s.range(0, 6.28),
      }),
    );
  }
  s.cue('breeze', 0, 0.36, s.width / 2, 1.12);
  s.cue('crystalChoir', 0.55, 0.26, s.width / 2, 1.32);
  s.motif(
    [
      [0.24, 1.498, 0.28],
      [0.88, 2.0, 0.32],
      [1.58, 1.782, 0.3],
      [2.34, 1.335, 0.28],
    ],
    'windChime',
  );
  s.haptic('swell', 0.45, 0.08, 0.06, 0.65);
  // Near-lens flakes: a few large defocused blurs crossing fast in front of everything give the scene depth.
  // Drawn last from the seeded stream so every earlier particle, cue and haptic is unchanged.
  for (let i = 0; i < s.count(8); i++) {
    s.front(
      makeParticle({
        kind: 'flake',
        color: rgb(0.9, 0.95, 1),
        origin: { x: s.width * s.range(0, 1), y: s.height * s.range(-0.3, 0.35) },
        velocity: { dx: gust * 1.4, dy: s.height * s.range(0.36, 0.48) },
        delay: s.range(0, 1.7),
        life: s.range(1.8, 2.4),
        size: s.range(15, 24) * s.scale,
        phase: s.range(0, 6.28),
        material: 'defocus',
        motion: { kind: 'gust', strength: Math.sign(gust || 1) * 80 * s.scale, rate: 1.25, lag: 0.006 / s.scale },
      }),
    );
  }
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
