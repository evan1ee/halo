/** Ports of the Apple apps' three full-window drawings (`RoomBackdropGraphicArt.swift`), sized in parts of the window. */

type Context = CanvasRenderingContext2D;
type Point = readonly [number, number];
type Stops = ReadonlyArray<readonly [number, string]>;

function rgb(hex: number, alpha = 1): string {
  return `rgba(${(hex >> 16) & 0xff}, ${(hex >> 8) & 0xff}, ${hex & 0xff}, ${alpha})`;
}

function evenly(colors: string[]): Stops {
  return colors.map((color, i) => [i / (colors.length - 1), color] as const);
}

function paint(gradient: CanvasGradient, stops: Stops): CanvasGradient {
  for (const [at, color] of stops) gradient.addColorStop(at, color);
  return gradient;
}

function fillEllipse(c: Context, x: number, y: number, rx: number, ry: number, fill: string | CanvasGradient) {
  c.beginPath();
  c.ellipse(x, y, rx, ry, 0, 0, Math.PI * 2);
  c.fillStyle = fill;
  c.fill();
}

function fillPath(c: Context, fill: string | CanvasGradient, trace: () => void) {
  c.beginPath();
  trace();
  c.closePath();
  c.fillStyle = fill;
  c.fill();
}

export function drawScenic(name: string, c: Context, w: number, h: number, dark: boolean, boost: number): void {
  if (name === 'peaks') drawPeaks(c, w, h, dark, boost);
  else if (name === 'lanterns') drawLanterns(c, w, h, dark, boost);
  else if (name === 'editorial') drawEditorial(c, w, h, dark, boost);
}

function drawStars(c: Context, w: number, h: number, color: string, count: number) {
  c.fillStyle = color;
  for (let i = 0; i < count; i++) {
    const x = ((((i * 67 + 29) % 332) + 12) / 360) * w;
    const y = ((((i * 43 + 17) % 270) + 14) / 720) * h;
    c.beginPath();
    c.arc(x, y, i % 7 === 0 ? 1.85 : i % 3 === 0 ? 1.25 : 0.85, 0, Math.PI * 2);
    c.fill();
  }
}

function drawPeaks(c: Context, w: number, h: number, dark: boolean, boost: number) {
  const move = (x: number, y: number) => c.moveTo(x * w, y * h);
  const line = (x: number, y: number) => c.lineTo(x * w, y * h);
  /** To a point, by way of a control point. */
  const curve = (x: number, y: number, cx: number, cy: number) => c.quadraticCurveTo(cx * w, cy * h, x * w, y * h);
  const facet = (color: number, points: Point[]) =>
    fillPath(c, rgb(color), () => points.forEach(([x, y], i) => (i === 0 ? move(x, y) : line(x, y))));
  const vertical = (from: number, to: number, stops: Stops) => paint(c.createLinearGradient(0, from * h, 0, to * h), stops);

  c.fillStyle = vertical(0, 1, evenly((dark ? [0x060b1e, 0x112446, 0x1e425d, 0x0d1f30] : [0x6ea8de, 0xd7c8d8, 0xfad4b8, 0xb9c7db]).map((hex) => rgb(hex))));
  c.fillRect(0, 0, w, h);

  if (dark) {
    drawStars(c, w, h, rgb(0xf0f6ff, 0.78), 34);
    const far = [rgb(0x3ae8c2, 0), rgb(0x48f2ce, Math.min(0.45, 0.34 * boost)), rgb(0x8b7aff, Math.min(0.38, 0.28 * boost)), rgb(0x8b7aff, 0)];
    fillPath(c, paint(c.createLinearGradient(0, 0, w, h * 0.34), evenly(far)), () => {
      move(-0.06, 0.31);
      curve(0.54, 0.23, 0.25, 0.14);
      curve(1.08, 0.16, 0.79, 0.31);
      line(1.08, 0.33);
      curve(0.44, 0.32, 0.75, 0.4);
      curve(-0.06, 0.38, 0.17, 0.26);
    });
    fillPath(c, vertical(0.3, 0.12, evenly([rgb(0x3ae8c2, 0), rgb(0x3ae8c2, Math.min(0.36, 0.26 * boost)), rgb(0x3ae8c2, 0)])), () => {
      move(-0.06, 0.26);
      curve(0.61, 0.22, 0.28, 0.11);
      curve(1.08, 0.14, 0.83, 0.27);
      line(1.08, 0.2);
      curve(0.45, 0.24, 0.77, 0.31);
      curve(-0.06, 0.3, 0.2, 0.18);
    });
  }

  const x = w * (dark ? 0.7 : 0.53);
  const y = h * (dark ? 0.28 : 0.31);
  const r = Math.min(w, h) * 0.1;
  const halo: Stops = [
    [0, dark ? rgb(0xd8ebff, 0.5) : rgb(0xfff6dc, 0.72)],
    [0.45, dark ? rgb(0x87bfff, 0.22) : rgb(0xffd39e, 0.34)],
    [1, dark ? rgb(0x87bfff, 0) : rgb(0xffd39e, 0)],
  ];
  fillEllipse(c, x, y, r * 3.4, r * 3.4, paint(c.createRadialGradient(x, y, 0, x, y, r * 3.4), halo));
  c.beginPath();
  c.arc(x, y, r * 1.88, 0, Math.PI * 2);
  c.strokeStyle = dark ? rgb(0xddf0ff, 0.22) : rgb(0xffffff, 0.28);
  c.lineWidth = 0.9;
  c.stroke();
  fillEllipse(c, x, y, r, r, dark ? rgb(0xf5faff, 0.96) : rgb(0xfffbf0, 0.96));

  const cloud = (strength: number) => (dark ? rgb(0x8abce0, 0.08 * strength) : rgb(0xffffff, 0.34 * strength));
  fillPath(c, cloud(1), () => {
    move(-0.04, 0.38);
    curve(0.3, 0.37, 0.13, 0.35);
    curve(0.48, 0.375, 0.41, 0.38);
    line(0.48, 0.39);
    line(-0.04, 0.39);
  });
  fillPath(c, cloud(0.82), () => {
    move(0.61, 0.4);
    curve(0.92, 0.39, 0.77, 0.375);
    line(1.04, 0.39);
    line(1.04, 0.41);
    line(0.61, 0.41);
  });

  const mist = dark ? 0x1e4660 : 0xfbe6d5;
  const range = (shade: number, lit: number, left: [Point[], Point[]], right: [Point[], Point[]]) => {
    for (const [shaded, sunlit] of [left, right]) {
      facet(shade, shaded);
      facet(lit, sunlit);
    }
  };

  range(
    dark ? 0x152a44 : 0xaca8c8,
    dark ? 0x27486b : 0xdfd2e3,
    [[[0, 0.58], [0.23, 0.45], [0.35, 0.54], [0, 0.65]], [[0.23, 0.45], [0.46, 0.56], [0.35, 0.54]]],
    [[[0.35, 0.54], [0.66, 0.4], [0.77, 0.53], [0.48, 0.62]], [[0.66, 0.4], [1, 0.5], [1, 0.62], [0.77, 0.53]]],
  );
  c.fillStyle = vertical(0.48, 0.62, [[0, rgb(mist, 0)], [0.6, rgb(mist, dark ? 0.24 : 0.45)], [1, rgb(mist, dark ? 0.05 : 0.14)]]);
  c.fillRect(0, h * 0.48, w, h * 0.14);

  range(
    dark ? 0x102236 : 0x7f8cae,
    dark ? 0x1f3f5e : 0xbac1d9,
    [[[0, 0.65], [0.19, 0.54], [0.31, 0.65], [0, 0.73]], [[0.19, 0.54], [0.46, 0.64], [0.31, 0.65]]],
    [[[0.36, 0.65], [0.69, 0.52], [0.78, 0.63], [0.46, 0.72]], [[0.69, 0.52], [1, 0.61], [1, 0.73], [0.78, 0.63]]],
  );
  fillPath(c, vertical(0.6, 0.72, [[0, rgb(mist, 0)], [1, rgb(mist, dark ? 0.22 : 0.38)]]), () => {
    move(-0.02, 0.64);
    curve(0.54, 0.63, 0.26, 0.6);
    curve(1.04, 0.62, 0.78, 0.66);
    line(1.04, 0.72);
    line(-0.02, 0.72);
  });

  range(
    dark ? 0x0c1a2a : 0x566a8b,
    dark ? 0x18334d : 0x8ea2c2,
    [[[0, 0.75], [0.27, 0.64], [0.37, 0.77], [0, 0.84]], [[0.27, 0.64], [0.55, 0.75], [0.37, 0.77]]],
    [[[0.45, 0.77], [0.8, 0.63], [0.91, 0.78], [0.5, 0.86]], [[0.8, 0.63], [1, 0.7], [1, 0.83], [0.91, 0.78]]],
  );

  facet(dark ? 0x070f1b : 0x344763, [[0, 0.83], [0.34, 0.75], [0.44, 1], [0, 1]]);
  facet(dark ? 0x11253a : 0x637898, [[0.34, 0.75], [0.69, 0.83], [0.62, 1], [0.44, 1]]);
  facet(dark ? 0x070f1b : 0x344763, [[0.57, 0.85], [1, 0.76], [1, 1], [0.62, 1]]);
  c.beginPath();
  move(0, 0.83);
  line(0.34, 0.75);
  line(0.69, 0.83);
  c.strokeStyle = dark ? rgb(0x6ca2c9, 0.16) : rgb(0xffffff, 0.25);
  c.lineWidth = 1;
  c.stroke();
}

const BOKEH: ReadonlyArray<readonly [number, number, number, number]> = [
  [0.12, 0.53, 4.5, 0.22], [0.34, 0.58, 3.4, 0.2], [0.87, 0.54, 4.2, 0.22],
  [0.51, 0.62, 2.8, 0.18], [0.69, 0.6, 3.2, 0.19], [0.23, 0.64, 2.5, 0.18],
];
const LANTERNS: ReadonlyArray<readonly [number, number, number]> = [
  [0.21, 0.26, 1.1], [0.73, 0.21, 1.25], [0.47, 0.34, 0.9],
  [0.84, 0.4, 0.72], [0.3, 0.45, 0.68], [0.62, 0.51, 0.58], [0.15, 0.57, 0.48],
];
const REFLECTIONS: ReadonlyArray<readonly [number, number]> = [[0.21, 0.9], [0.3, 0.85], [0.47, 0.9], [0.62, 0.85], [0.73, 1.2], [0.84, 0.8]];

function drawLanterns(c: Context, w: number, h: number, dark: boolean, boost: number) {
  const sky = dark ? [0x070b20, 0x1e1740, 0x532544, 0x7b3946, 0x28162f, 0x0b091a] : [0x5d74b2, 0xa88dc4, 0xe7b3a4, 0xfadac0, 0xa891b8, 0x4b436e];
  c.fillStyle = paint(c.createLinearGradient(0, 0, 0, h), [0, 0.3, 0.56, 0.7, 0.72, 1].map((at, i) => [at, rgb(sky[i]!)] as const));
  c.fillRect(0, 0, w, h);
  drawStars(c, w, h, rgb(0xfff1ce, dark ? 0.68 : 0.42), 30);

  for (const [x, y, r, opacity] of BOKEH) {
    fillEllipse(c, x * w, y * h, r * 2.4, r * 2.4, rgb(dark ? 0xffb066 : 0xffe09e, opacity * 0.5));
    fillEllipse(c, x * w, y * h, r, r, rgb(0xffe8b5, Math.min(1, opacity * 1.8)));
  }

  const glow = dark ? 0xff9f4d : 0xffd080;
  const glowAlpha = Math.min(0.62, (dark ? 0.42 : 0.46) * boost);
  const paper = (dark ? [0xd9632b, 0xffa74a, 0xfff0b8] : [0xf28f4a, 0xffc46b, 0xfff3cc]).map((hex) => rgb(hex));
  for (const [lx, ly, size] of LANTERNS) {
    c.save();
    c.translate(lx * w, ly * h);
    c.scale(size, size);
    fillEllipse(c, 0, 0, 38, 38, paint(c.createRadialGradient(0, 0, 0, 0, 0, 38), [[0, rgb(glow, glowAlpha)], [1, rgb(glow, 0)]]));
    fillPath(c, paint(c.createLinearGradient(0, -17, 0, 14), evenly(paper)), () => {
      c.moveTo(-8, 14);
      c.bezierCurveTo(-13, 6, -16, -3, -13, -11);
      c.bezierCurveTo(-10, -18, 10, -18, 13, -11);
      c.bezierCurveTo(16, -3, 13, 6, 8, 14);
    });

    c.beginPath();
    c.moveTo(-12.5, -4);
    c.quadraticCurveTo(0, -1, 12.5, -4);
    c.moveTo(-10.5, 5);
    c.quadraticCurveTo(0, 8, 10.5, 5);
    for (const side of [-1, 1]) {
      c.moveTo(5.5 * side, 13.5);
      c.bezierCurveTo(7 * side, 5, 7 * side, -6, 3 * side, -14);
    }
    c.strokeStyle = rgb(0x9b3c14, 0.25);
    c.lineWidth = Math.max(0.6, 0.85 * size) / size;
    c.stroke();

    const ember: Stops = [[0, rgb(0xfffbe0, 0.98)], [0.5, rgb(0xffd478, 0.45)], [1, rgb(0xffd478, 0)]];
    fillEllipse(c, 0, 8.5, 6.5, 7.5, paint(c.createRadialGradient(0, 8.5, 0, 0, 8.5, 7.5), ember));
    fillEllipse(c, 0, 14, 8, 1.8, rgb(0x4a2112, 0.72));
    fillEllipse(c, 0, 12.5, 2.2, 2.2, rgb(0xfff8dc));
    c.restore();
  }

  fillPath(c, rgb(dark ? 0x1d142c : 0x766087, 0.88), () => {
    c.moveTo(0, h * 0.7);
    c.quadraticCurveTo(w * 0.26, h * 0.655, w * 0.53, h * 0.685);
    c.quadraticCurveTo(w * 0.79, h * 0.705, w, h * 0.665);
    c.lineTo(w, h * 0.72);
    c.lineTo(0, h * 0.72);
  });
  c.beginPath();
  c.moveTo(0, h * 0.72);
  c.lineTo(w, h * 0.72);
  c.strokeStyle = rgb(dark ? 0xffc385 : 0xfff2d1, 0.28);
  c.lineWidth = 1;
  c.stroke();

  REFLECTIONS.forEach(([x, width], i) => {
    for (let k = 0; k < 6; k++) {
      const y = h * 0.74 + k * h * 0.036 + (i % 2 === 0 ? 0 : h * 0.012);
      const rx = Math.max(6, (22 - k * 2) * width) * (w / 344);
      const ry = (1.8 + k * 0.22) * (w / 344);
      fillEllipse(c, x * w + Math.sin(k * 2 + i) * 4, y, rx, ry, rgb(dark ? 0xffad5b : 0xffe2a8, Math.max(0.06, 0.4 - k * 0.055)));
    }
  });
}

function drawEditorial(c: Context, w: number, h: number, dark: boolean, boost: number) {
  const arch = (color: string, x: number, top: number, width: number, height: number, hanging = false) => {
    const r = width / 2;
    fillPath(c, color, () => {
      if (hanging) {
        c.moveTo(x - r, top);
        c.arc(x, top + height - r, r, Math.PI, 0, true);
        c.lineTo(x + r, top);
      } else {
        c.moveTo(x - r, top + height);
        c.arc(x, top + r, r, Math.PI, 0);
        c.lineTo(x + r, top + height);
      }
    });
  };

  c.fillStyle = rgb(dark ? 0x1c1917 : 0xf6eee2);
  c.fillRect(0, 0, w, h);
  const side = Math.min(w, h);
  fillEllipse(c, w * 0.79, h * 0.19, side * 0.22, side * 0.22, rgb(dark ? 0xa65d43 : 0xf0b794, Math.min(0.85, (dark ? 0.42 : 0.68) * boost)));
  fillEllipse(c, w * 0.24, h * 0.35, side * 0.15, side * 0.15, rgb(dark ? 0xb5894a : 0xe9d196, Math.min(0.85, (dark ? 0.32 : 0.7) * boost)));

  arch(rgb(dark ? 0x282c26 : 0xc6d7c2, 0.84), w * 0.34, -20, w * 0.56, h * 0.29, true);
  arch(rgb(dark ? 0x332620 : 0xe5c1ad, 0.82), w * 0.43, h * 0.38, w * 0.72, h * 0.64);
  arch(rgb(dark ? 0x5e3b2e : 0xd98e73, 0.72), w * 0.46, h * 0.54, w * 0.42, h * 0.48);
  arch(rgb(dark ? 0x3f3728 : 0xa8c2ae, 0.8), w * 0.68, h * 0.56, w * 0.68, h * 0.46);

  const curve = (x: number, y: number, cx: number, cy: number) => c.quadraticCurveTo(cx * w, cy * h, x * w, y * h);
  c.beginPath();
  c.moveTo(w * 0.18, h * 0.7);
  curve(0.33, 0.35, 0.22, 0.5);
  c.moveTo(w * 0.2, h * 0.59);
  curve(0.12, 0.53, 0.12, 0.57);
  curve(0.2, 0.59, 0.19, 0.54);
  c.moveTo(w * 0.25, h * 0.5);
  curve(0.35, 0.46, 0.33, 0.49);
  curve(0.25, 0.5, 0.28, 0.46);
  c.strokeStyle = rgb(dark ? 0xe8c69b : 0x5a4234, 0.46);
  c.lineWidth = 1.8;
  c.lineCap = 'round';
  c.stroke();

  const flecks = dark ? [rgb(0xe3b488, 0.3)] : [rgb(0xc76f53, 0.45), rgb(0x70917a, 0.45), rgb(0xd9a84e, 0.45)];
  const spots: Point[] = [[0.14, 0.12], [0.86, 0.37], [0.72, 0.66], [0.52, 0.25], [0.18, 0.85], [0.85, 0.55]];
  spots.forEach(([x, y], i) => fillEllipse(c, x * w, y * h, 4, 4, flecks[i % flecks.length]!));
}
