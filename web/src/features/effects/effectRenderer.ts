import {
  beamIllumination,
  drawBillowSmoke,
  drawCombustionFlame,
  drawDefocusFlake,
  emberColor,
  emberHeat,
  flipShade,
} from './effectAdvanced';
import {
  glideTilt,
  particlePosition,
  rgbaCss,
  textParticleState,
  white,
  type CharacterActor,
  type EffectScript,
  type Particle,
  type Point,
  type RGBA,
  type TextParticle,
  type LightCone,
} from './effectScript';

const WHITE = white(1);

function traceHeartPath(ctx: CanvasRenderingContext2D, size: number): void {
  const s = size / 2;
  ctx.beginPath();
  ctx.moveTo(0, s * 0.95);
  ctx.bezierCurveTo(-s * 0.25, s * 0.65, -s, s * 0.3, -s, -s * 0.15);
  ctx.bezierCurveTo(-s, -s * 0.85, -s * 0.15, -s * 0.95, 0, -s * 0.55);
  ctx.bezierCurveTo(s * 0.15, -s * 0.95, s, -s * 0.85, s, -s * 0.15);
  ctx.bezierCurveTo(s, s * 0.3, s * 0.25, s * 0.65, 0, s * 0.95);
  ctx.closePath();
}

// Per-frame context for opt-in materials. Drawing is synchronous, so this is set once at the top of drawEffectScript.
const frame: { lightMode: boolean; lights: readonly LightCone[]; time: number } = { lightMode: false, lights: [], time: 0 };

function dustLight(p: Particle, point: { x: number; y: number }): number {
  return p.material === 'dust' ? beamIllumination(frame.lights, point.x, point.y, frame.time) : 1;
}

function drawBack(
  p: Particle,
  time: number,
  ctx: CanvasRenderingContext2D,
  width: number,
): void {
  const age = time - p.delay;
  if (age < 0 || age > p.life) return;
  const progress = age / p.life;
  const center = particlePosition(p, age);

  if (p.kind === 'ray') {
    const alpha = 0.28 * Math.pow(Math.sin(progress * Math.PI), 0.7);
    const count = Math.max(Math.trunc(p.trail), 1);
    ctx.beginPath();
    for (let index = 0; index < count; index++) {
      const angle = (index / count) * 2 * Math.PI + p.spin * age + p.phase;
      const w = 0.07 + 0.04 * Math.sin(index * 1.7);
      ctx.moveTo(center.x, center.y);
      ctx.lineTo(center.x + Math.cos(angle - w) * p.size, center.y + Math.sin(angle - w) * p.size);
      ctx.lineTo(center.x + Math.cos(angle + w) * p.size, center.y + Math.sin(angle + w) * p.size);
      ctx.closePath();
    }
    const grad = ctx.createRadialGradient(center.x, center.y, 0, center.x, center.y, p.size);
    grad.addColorStop(0, rgbaCss(p.color, alpha));
    grad.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = grad;
    ctx.fill();
    return;
  }

  if (p.kind === 'beam') {
    const alpha = 0.42 * Math.pow(Math.sin(progress * Math.PI), 0.65);
    if (alpha <= 0.01) return;
    const baseAngle =
      p.velocity.dx === 0 && p.velocity.dy === 0
        ? p.sway === 0
          ? p.phase
          : Math.PI / 2
        : Math.atan2(p.velocity.dy, p.velocity.dx);
    const angle =
      baseAngle + p.spin * age + (p.sway !== 0 ? p.sway * Math.sin(p.swayRate * age + p.phase) : 0);
    const spread = p.trail > 0 ? p.trail : 0.22;
    const len = p.size;
    const tip = { x: center.x + Math.cos(angle) * len, y: center.y + Math.sin(angle) * len };
    for (const [spreadMul, alphaMul] of [
      [1.48, 0.18],
      [1.0, 0.46],
      [0.52, 0.38],
    ] as const) {
      const s = spread * spreadMul;
      const a = alpha * alphaMul;
      const p1 = { x: center.x + Math.cos(angle - s) * len, y: center.y + Math.sin(angle - s) * len };
      const p2 = { x: center.x + Math.cos(angle + s) * len, y: center.y + Math.sin(angle + s) * len };
      ctx.beginPath();
      ctx.moveTo(center.x, center.y);
      ctx.lineTo(p1.x, p1.y);
      ctx.lineTo(p2.x, p2.y);
      ctx.closePath();
      const grad = ctx.createLinearGradient(center.x, center.y, tip.x, tip.y);
      grad.addColorStop(0, rgbaCss(p.color, a));
      grad.addColorStop(0.55, rgbaCss(p.color, a * 0.45));
      grad.addColorStop(1, rgbaCss(p.color, 0));
      ctx.fillStyle = grad;
      ctx.fill();
    }
    return;
  }

  if (p.kind === 'arc') {
    const alpha = 0.72 * Math.pow(Math.sin(progress * Math.PI), 0.75);
    if (alpha <= 0.01) return;
    const radius = p.size * (0.9 + 0.1 * Math.sin(progress * Math.PI));
    const isThicknessRatio = p.trail > 0 && p.trail < 0.5;
    const span = isThicknessRatio ? Math.PI * 0.85 : p.trail > 0 ? p.trail : Math.PI;
    const centerAngle = (isThicknessRatio ? -Math.PI / 2 : 0) + p.phase + p.spin * age;
    const startAngle = centerAngle - span / 2;
    const endAngle = startAngle + span;
    const thickness = Math.max(
      2,
      p.sway > 0 ? p.sway : isThicknessRatio ? radius * p.trail * 0.35 : radius * 0.08,
    );
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.arc(center.x, center.y, radius, startAngle, endAngle, false);
    ctx.strokeStyle = rgbaCss(p.color, alpha * 0.35);
    ctx.lineWidth = thickness * 2.2;
    ctx.stroke();
    ctx.strokeStyle = rgbaCss(p.color, alpha);
    ctx.lineWidth = thickness;
    ctx.stroke();
    return;
  }

  if (p.kind === 'ribbon') {
    const alpha = 0.6 * Math.pow(Math.sin(progress * Math.PI), 1.2);
    if (alpha <= 0.01) return;
    const base = center;
    const wave = p.sway;
    const rate = p.swayRate;
    const depth = p.size;
    const top: Point[] = [];
    const step = Math.max(width / 24, 1);
    for (let x = -width * 0.1; x <= width * 1.1; x += step) {
      const y =
        base.y +
        wave * Math.sin((x / width) * 5.5 + age * rate + p.phase) +
        wave * 0.4 * Math.sin((x / width) * 13 - age * rate * 1.6);
      top.push({ x, y });
    }
    if (top.length === 0) return;
    ctx.beginPath();
    ctx.moveTo(top[0]!.x, top[0]!.y);
    for (let i = 1; i < top.length; i++) ctx.lineTo(top[i]!.x, top[i]!.y);
    for (let i = top.length - 1; i >= 0; i--) ctx.lineTo(top[i]!.x, top[i]!.y + depth);
    ctx.closePath();
    const minimum = base.y - wave * 1.4;
    if (p.twinkle) {
      // Vertical shimmering polar aurora curtain rays (only when twinkle is set, leaving ocean_wave & sunset_glow intact).
      const wash = ctx.createLinearGradient(0, minimum, 0, minimum + depth + wave * 2.8);
      wash.addColorStop(0, rgbaCss(p.color, 0));
      wash.addColorStop(0.33, rgbaCss(p.color, alpha * 0.24));
      wash.addColorStop(0.66, rgbaCss(p.color, alpha * 0.08));
      wash.addColorStop(1, rgbaCss(p.color, 0));
      ctx.fillStyle = wash;
      ctx.fill();

      const rayCols = 44;
      const colW = (width * 1.12) / rayCols;
      const upperViolet: RGBA = { r: 0.42, g: 0.14, b: 0.88, a: 1 };
      for (let idx = 0; idx < rayCols; idx++) {
        const rx = -width * 0.06 + idx * colW;
        const w1 = Math.sin((rx / width) * 5.5 + age * rate + p.phase);
        const w2 = Math.sin((rx / width) * 13 - age * rate * 1.6);
        const fold = 0.5 + 0.5 * Math.sin(idx * 0.58 + age * rate * 1.25 + p.phase * 1.7);
        const fine = 0.65 + 0.35 * Math.sin(idx * 1.85 - age * rate * 2.1 + p.phase);
        const env = Math.sin(((idx + 0.5) / rayCols) * Math.PI);
        const rayA = alpha * (0.2 + 0.72 * fold * fine) * (0.35 + 0.65 * env);
        if (rayA <= 0.015) continue;
        const ryBase = base.y + wave * w1 + wave * 0.4 * w2 + depth * 0.52;
        const rayH = depth * (1.15 + 0.55 * fold);
        const rGrad = ctx.createLinearGradient(0, ryBase + depth * 0.1, 0, ryBase - rayH);
        rGrad.addColorStop(0, rgbaCss(p.color, 0));
        rGrad.addColorStop(0.1, `rgba(255,255,255,${(rayA * 0.42).toFixed(3)})`);
        rGrad.addColorStop(0.28, rgbaCss(p.color, rayA * 0.72));
        rGrad.addColorStop(0.72, rgbaCss(upperViolet, rayA * 0.28));
        rGrad.addColorStop(1, rgbaCss(upperViolet, 0));
        ctx.fillStyle = rGrad;
        ctx.fillRect(rx - colW * 0.26, ryBase - rayH, colW * 1.54, rayH + depth * 0.1);
      }
      return;
    }
    const grad = ctx.createLinearGradient(0, minimum, 0, minimum + depth + wave * 2.8);
    grad.addColorStop(0, rgbaCss(p.color, 0));
    grad.addColorStop(0.33, rgbaCss(p.color, alpha));
    grad.addColorStop(0.66, rgbaCss(p.color, alpha * 0.35));
    grad.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = grad;
    ctx.fill();
    return;
  }

  if (p.kind === 'bokeh') {
    drawBokeh(p, age, progress, center, ctx);
    return;
  }

  if (p.kind === 'orb') {
    ctx.save();
    ctx.translate(center.x, center.y);
    drawOrb(p, age, progress, ctx);
    ctx.restore();
    return;
  }

  if (p.kind === 'stroke') {
    drawStroke(p, age, progress, ctx);
    return;
  }

  if (p.kind === 'glow') {
    drawGlow(p, progress, center, ctx);
    return;
  }

  if (p.kind === 'smoke') {
    if (p.material === 'billow') drawBillowSmoke(ctx, p, age, progress, center, frame.lightMode);
    else drawSmokePuff(p, age, progress, center, ctx);
  }
}

function drawGlow(
  p: Particle,
  progress: number,
  center: Point,
  ctx: CanvasRenderingContext2D,
): void {
  const radius = p.size * (0.8 + 0.2 * progress);
  const alpha = 0.55 * Math.pow(Math.sin(progress * Math.PI), 0.8);
  if (radius <= 0.01 || alpha <= 0.001) return;
  const grad = ctx.createRadialGradient(center.x, center.y, 0, center.x, center.y, radius);
  grad.addColorStop(0, rgbaCss(p.color, alpha));
  grad.addColorStop(0.5, rgbaCss(p.color, alpha * 0.35));
  grad.addColorStop(1, rgbaCss(p.color, 0));
  ctx.fillStyle = grad;
  ctx.beginPath();
  ctx.arc(center.x, center.y, radius, 0, Math.PI * 2);
  ctx.fill();
}

function drawSmokePuff(
  p: Particle,
  age: number,
  progress: number,
  center: Point,
  ctx: CanvasRenderingContext2D,
): void {
  const radius = p.size * (0.42 + 1.18 * progress);
  const alpha = 0.28 * (1 - progress) * Math.min(1, age / 0.1);
  if (radius <= 0.01 || alpha <= 0.001) return;
  const drift = radius * 0.24;
  const a = p.phase + age * 0.6;
  const lobes: Point[] = [
    center,
    { x: center.x + Math.cos(a) * drift, y: center.y + Math.sin(a) * drift * 0.7 },
    { x: center.x - Math.cos(a + 1.1) * drift * 0.85, y: center.y - Math.sin(a + 1.1) * drift * 0.6 },
  ];
  for (let idx = 0; idx < lobes.length; idx++) {
    const lobe = lobes[idx]!;
    const r = radius * (idx === 0 ? 1.0 : 0.76);
    const la = alpha * (idx === 0 ? 0.75 : 0.45);
    const grad = ctx.createRadialGradient(lobe.x, lobe.y, 0, lobe.x, lobe.y, r);
    grad.addColorStop(0, rgbaCss(p.color, la));
    grad.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(lobe.x, lobe.y, r, 0, Math.PI * 2);
    ctx.fill();
  }
}

function drawLight(
  p: Particle,
  index: number,
  time: number,
  ctx: CanvasRenderingContext2D,
  width: number,
): void {
  const age = time - p.delay;
  if (age < 0 || age > p.life) return;
  const progress = age / p.life;
  const head = particlePosition(p, age);

  if (
    p.kind === 'stroke' ||
    p.kind === 'ray' ||
    p.kind === 'beam' ||
    p.kind === 'arc' ||
    p.kind === 'ribbon' ||
    p.kind === 'bokeh'
  ) {
    drawBack(p, time, ctx, width);
    return;
  }
  if (
    p.kind === 'flame' ||
    p.kind === 'shard' ||
    p.kind === 'note' ||
    p.kind === 'star' ||
    p.kind === 'heart' ||
    p.kind === 'ring' ||
    p.kind === 'orb' ||
    p.kind === 'pixel' ||
    p.kind === 'hex'
  ) {
    drawFront(p, [], time, ctx);
    return;
  }

  if (p.kind === 'bolt' && p.points.length > 1) {
    const flicker =
      progress < 0.2
        ? 1
        : Math.sin(age * 70 + p.phase) > -0.2
          ? 1 - progress
          : 0.15 * (1 - progress);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.beginPath();
    ctx.moveTo(p.points[0]!.x, p.points[0]!.y);
    for (let i = 1; i < p.points.length; i++) ctx.lineTo(p.points[i]!.x, p.points[i]!.y);
    ctx.strokeStyle = rgbaCss(p.color, 0.35 * flicker);
    ctx.lineWidth = p.size * 5;
    ctx.stroke();
    ctx.strokeStyle = rgbaCss(p.color, 0.8 * flicker);
    ctx.lineWidth = p.size * 1.8;
    ctx.stroke();
    ctx.strokeStyle = rgbaCss(WHITE, flicker);
    ctx.lineWidth = p.size * 0.7;
    ctx.stroke();
    return;
  }

  if (p.kind === 'flash') {
    const radius = p.size * (0.35 + 0.9 * progress);
    const alpha = 1 - progress;
    if (radius <= 0.01) return;
    const grad = ctx.createRadialGradient(head.x, head.y, 0, head.x, head.y, radius);
    grad.addColorStop(0, rgbaCss(WHITE, alpha));
    grad.addColorStop(0.5, rgbaCss(p.color, alpha * 0.6));
    grad.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(head.x, head.y, radius, 0, Math.PI * 2);
    ctx.fill();
    return;
  }

  let alpha = progress < 0.6 ? 1 : (1 - progress) / 0.4;
  let color = p.color;
  let sizeScale = 1;
  if (p.material === 'ember') {
    // Black-body cooling over the whole life: white-hot → yellow → orange → dull red, shrinking as it burns out.
    const heat = emberHeat(progress);
    color = emberColor(heat);
    sizeScale = 0.5 + 0.5 * heat;
    alpha = Math.min(alpha, 0.35 + 0.65 * Math.sqrt(heat));
  } else if (p.material === 'dust') {
    const lit = dustLight(p, head);
    alpha *= 0.08 + 0.92 * lit;
    sizeScale = 0.75 + 0.45 * lit;
  }
  if (p.twinkle && progress > 0.4) {
    const tick = Math.trunc(time * 22) >>> 0;
    const hash = (Math.imul(index >>> 0, 0x9e3779b1) ^ Math.imul(tick, 0x85ebca77)) >>> 0;
    if (((hash >>> 7) & 3) === 0) alpha *= 0.12;
  }
  // Smooth incandescent cooling ramp over the first 18% of spark life instead of a hard 0.07s snap.
  const heat = Math.max(0, 1 - progress / 0.18);
  const cool = p.material === 'ember' ? 0 : heat * heat;

  if (p.trail > 0) {
    const tail = particlePosition(p, Math.max(0, age - p.trail));
    const middle = particlePosition(p, Math.max(0, age - p.trail * 0.4));
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(tail.x, tail.y);
    ctx.lineTo(middle.x, middle.y);
    ctx.strokeStyle = rgbaCss(color, alpha * 0.28);
    ctx.lineWidth = p.size * sizeScale * 1.1;
    ctx.stroke();

    ctx.beginPath();
    ctx.moveTo(middle.x, middle.y);
    ctx.lineTo(head.x, head.y);
    ctx.strokeStyle = rgbaCss(color, alpha * 0.65);
    ctx.lineWidth = p.size * sizeScale * 1.5;
    ctx.stroke();
  }

  const headRadius = p.size * sizeScale * (1 + 0.7 * cool);
  ctx.fillStyle = rgbaCss(color, alpha);
  ctx.beginPath();
  ctx.arc(head.x, head.y, headRadius, 0, Math.PI * 2);
  ctx.fill();
  if (cool > 0.02) {
    ctx.fillStyle = `rgba(255,255,255,${(alpha * cool).toFixed(3)})`;
    ctx.beginPath();
    ctx.arc(head.x, head.y, headRadius * (0.65 + 0.35 * cool), 0, Math.PI * 2);
    ctx.fill();
  }

  if (p.kind === 'comet') {
    ctx.fillStyle = rgbaCss(color, alpha * 0.22);
    ctx.beginPath();
    ctx.arc(head.x, head.y, p.size * 3.4, 0, Math.PI * 2);
    ctx.fill();
  }
}

function drawFront(
  p: Particle,
  glyphs: readonly string[],
  time: number,
  ctx: CanvasRenderingContext2D,
): void {
  const age = time - p.delay;
  if (age < 0 || age > p.life) return;
  const progress = age / p.life;
  const point = particlePosition(p, age);
  if (p.kind === 'stroke') {
    drawStroke(p, age, progress, ctx);
    return;
  }
  if (p.kind === 'bokeh') {
    drawBokeh(p, age, progress, point, ctx);
    return;
  }
  if (p.kind === 'smoke') {
    if (p.material === 'billow') drawBillowSmoke(ctx, p, age, progress, point, frame.lightMode);
    else drawSmokePuff(p, age, progress, point, ctx);
    return;
  }
  if (p.kind === 'glow') {
    drawGlow(p, progress, point, ctx);
    return;
  }
  const side = p.size;

  ctx.save();
  ctx.translate(point.x, point.y);
  if (p.orientToPath) {
    const nextPt = particlePosition(p, Math.min(p.life, age + 0.012));
    const prevPt = particlePosition(p, Math.max(0, age - 0.012));
    const dx = nextPt.x - prevPt.x;
    const dy = nextPt.y - prevPt.y;
    if (dx * dx + dy * dy > 0.0001) {
      ctx.rotate(Math.atan2(dy, dx) + p.phase);
    }
  }

  switch (p.kind) {
    case 'glyph': {
      if (glyphs.length === 0) break;
      const late = Math.min(1, age / 0.25) - 1;
      const eased = 1 + 2.2 * late * late * late + 1.2 * late * late;
      let scale = (p.size / 64) * eased;
      for (const beat of p.beats) {
        const since = age - beat;
        if (since >= 0 && since < 0.2) scale *= 1 + 0.2 * Math.sin((since / 0.2) * Math.PI);
      }
      ctx.globalAlpha = progress < 0.7 ? 1 : (1 - progress) / 0.3;
      if (!p.orientToPath && p.spin !== 0) ctx.rotate(p.spin * age + p.phase);
      ctx.scale(p.flip < 0 ? -scale : scale, scale);
      ctx.font = '64px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      const glyph = glyphs[Math.min(Math.max(0, Math.trunc(p.trail)), glyphs.length - 1)]!;
      ctx.fillText(glyph, 0, 0);
      break;
    }

    case 'balloon': {
      ctx.rotate(0.12 * Math.sin(p.swayRate * age + p.phase));
      ctx.globalAlpha = Math.min(1, age / 0.15);
      const height = side * 1.2;
      ctx.beginPath();
      ctx.moveTo(0, height / 2);
      ctx.bezierCurveTo(
        side * 0.18,
        height / 2 + side * 0.35,
        -side * 0.18,
        height / 2 + side * 0.75,
        0,
        height / 2 + side * 1.1,
      );
      ctx.strokeStyle = 'rgba(140,140,140,0.65)';
      ctx.lineWidth = 1;
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(0, height / 2 - 1);
      ctx.lineTo(-side * 0.07, height / 2 + side * 0.08);
      ctx.lineTo(side * 0.07, height / 2 + side * 0.08);
      ctx.closePath();
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();

      ctx.beginPath();
      ctx.ellipse(0, 0, side / 2, height / 2, 0, 0, Math.PI * 2);
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();

      const shade = ctx.createRadialGradient(
        -side * 0.18,
        -height * 0.22,
        0,
        -side * 0.18,
        -height * 0.22,
        height * 0.68,
      );
      shade.addColorStop(0, 'rgba(255,255,255,0.42)');
      shade.addColorStop(0.35, 'rgba(255,255,255,0.10)');
      shade.addColorStop(0.65, 'rgba(0,0,0,0)');
      shade.addColorStop(1, 'rgba(0,0,0,0.24)');
      ctx.fillStyle = shade;
      ctx.fill();

      ctx.beginPath();
      ctx.ellipse(-side * 0.21, -height * 0.22, side * 0.10, height * 0.14, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.48)';
      ctx.fill();
      ctx.beginPath();
      ctx.ellipse(side * 0.21, height * 0.24, side * 0.09, height * 0.06, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.16)';
      ctx.fill();
      break;
    }

    case 'flake': {
      ctx.globalAlpha = Math.min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25);
      if (p.material === 'defocus') {
        drawDefocusFlake(ctx, p, frame.lightMode);
        break;
      }
      if (p.twinkle) {
        ctx.rotate(p.spin * age + p.phase);
        if (p.flip !== 0) {
          // 3D tumble: the crystal plate turns about an in-plane axis, so it foreshortens instead of only spinning flat.
          ctx.scale(1, Math.max(0.28, Math.abs(Math.cos(p.flip * age * 2 * Math.PI + p.phase))));
        }
        const haloR = side * 1.25;
        const halo = ctx.createRadialGradient(0, 0, 0, 0, 0, haloR);
        halo.addColorStop(0, 'rgba(92,133,189,0.38)');
        halo.addColorStop(1, 'rgba(92,133,189,0)');
        ctx.fillStyle = halo;
        ctx.beginPath();
        ctx.arc(0, 0, haloR, 0, Math.PI * 2);
        ctx.fill();

        const variant = ((Math.trunc(p.trail) % 3) + 3) % 3;
        ctx.beginPath();
        if (variant === 1) {
          for (let arm = 0; arm < 6; arm++) {
            const a0 = (arm * Math.PI) / 3;
            const a1 = ((arm + 1) * Math.PI) / 3;
            const hexR = side * 0.42;
            ctx.moveTo(Math.cos(a0) * hexR, Math.sin(a0) * hexR);
            ctx.lineTo(Math.cos(a1) * hexR, Math.sin(a1) * hexR);
            ctx.moveTo(0, 0);
            ctx.lineTo(Math.cos(a0) * side, Math.sin(a0) * side);
            const tx = Math.cos(a0) * side * 0.74;
            const ty = Math.sin(a0) * side * 0.74;
            const tLen = side * 0.22;
            for (const bSide of [-1, 1]) {
              const bAngle = a0 + bSide * 0.58;
              ctx.moveTo(tx, ty);
              ctx.lineTo(tx + Math.cos(bAngle) * tLen, ty + Math.sin(bAngle) * tLen);
            }
          }
        } else if (variant === 2) {
          for (let arm = 0; arm < 6; arm++) {
            const angle = (arm * Math.PI) / 3;
            ctx.moveTo(0, 0);
            ctx.lineTo(Math.cos(angle) * side, Math.sin(angle) * side);
            for (const [frac, bScale] of [
              [0.44, 0.28],
              [0.74, 0.21],
            ] as const) {
              const bx = Math.cos(angle) * side * frac;
              const by = Math.sin(angle) * side * frac;
              const bLen = side * bScale;
              for (const bSide of [-1, 1]) {
                const bAngle = angle + bSide * 0.62;
                ctx.moveTo(bx, by);
                ctx.lineTo(bx + Math.cos(bAngle) * bLen, by + Math.sin(bAngle) * bLen);
              }
            }
          }
        } else {
          for (let arm = 0; arm < 6; arm++) {
            const angle = (arm * Math.PI) / 3;
            ctx.moveTo(0, 0);
            ctx.lineTo(Math.cos(angle) * side, Math.sin(angle) * side);
            const mx = Math.cos(angle) * side * 0.58;
            const my = Math.sin(angle) * side * 0.58;
            const bLen = side * 0.34;
            for (const bSide of [-1, 1]) {
              const bAngle = angle + bSide * 0.62;
              ctx.moveTo(mx, my);
              ctx.lineTo(mx + Math.cos(bAngle) * bLen, my + Math.sin(bAngle) * bLen);
            }
          }
        }
        ctx.strokeStyle = rgbaCss(p.color, 0.96);
        ctx.lineWidth = Math.max(0.85, side * 0.12);
        ctx.lineCap = 'round';
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(0, 0, side * 0.16, 0, Math.PI * 2);
        ctx.fillStyle = 'rgba(255,255,255,0.92)';
        ctx.fill();
      } else {
        const shadowR = side * 1.45;
        const shadow = ctx.createRadialGradient(0, 0, 0, 0, 0, shadowR);
        shadow.addColorStop(0, 'rgba(97,138,194,0.34)');
        shadow.addColorStop(1, 'rgba(97,138,194,0)');
        ctx.fillStyle = shadow;
        ctx.beginPath();
        ctx.arc(0, 0, shadowR, 0, Math.PI * 2);
        ctx.fill();

        const puffR = side * 1.12;
        const puff = ctx.createRadialGradient(0, 0, 0, 0, 0, puffR);
        puff.addColorStop(0, rgbaCss(p.color, 0.95));
        puff.addColorStop(0.55, rgbaCss(p.color, 0.58));
        puff.addColorStop(1, rgbaCss(p.color, 0));
        ctx.fillStyle = puff;
        ctx.beginPath();
        ctx.arc(0, 0, puffR, 0, Math.PI * 2);
        ctx.fill();

        if (side > 3.5) {
          const a = p.phase;
          for (const sign of [-1, 1]) {
            const lx = Math.cos(a) * side * 0.26 * sign;
            const ly = Math.sin(a) * side * 0.22 * sign;
            const lobeR = side * 0.74;
            const lobe = ctx.createRadialGradient(lx, ly, 0, lx, ly, lobeR);
            lobe.addColorStop(0, rgbaCss(p.color, 0.55));
            lobe.addColorStop(1, rgbaCss(p.color, 0));
            ctx.fillStyle = lobe;
            ctx.beginPath();
            ctx.arc(lx, ly, lobeR, 0, Math.PI * 2);
            ctx.fill();
          }
        }
      }
      break;
    }

    case 'star': {
      const swell = Math.sin(progress * Math.PI);
      ctx.globalAlpha = Math.max(0, swell) * (p.material === 'dust' ? 0.08 + 0.92 * dustLight(p, point) : 1);
      ctx.rotate(p.spin * age + p.phase);
      const s = 0.4 + 0.6 * swell;
      ctx.scale(s, s);
      const halo = ctx.createRadialGradient(0, 0, 0, 0, 0, side * 1.15);
      halo.addColorStop(0, rgbaCss(p.color, 0.35));
      halo.addColorStop(1, rgbaCss(p.color, 0));
      ctx.fillStyle = halo;
      ctx.beginPath();
      ctx.arc(0, 0, side * 1.15, 0, Math.PI * 2);
      ctx.fill();
      ctx.beginPath();
      for (let corner = 0; corner < 8; corner++) {
        const angle = (corner * Math.PI) / 4 - Math.PI / 2;
        const reach = corner % 2 === 0 ? side : side * 0.24;
        const vx = Math.cos(angle) * reach;
        const vy = Math.sin(angle) * reach;
        if (corner === 0) ctx.moveTo(vx, vy);
        else ctx.lineTo(vx, vy);
      }
      ctx.closePath();
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.beginPath();
      ctx.arc(0, 0, side * 0.2, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.95)';
      ctx.fill();
      break;
    }

    case 'heart': {
      const late = Math.min(1, age / 0.3) - 1;
      let scale = Math.max(0.01, 1 + 2 * late * late * late + 1.1 * late * late);
      for (const beat of p.beats) {
        const since = age - beat;
        if (since >= 0 && since < 0.24) scale *= 1 + 0.28 * Math.sin((since / 0.24) * Math.PI);
      }
      ctx.globalAlpha = progress < 0.72 ? 1 : (1 - progress) / 0.28;
      ctx.rotate(p.spin * Math.sin(p.swayRate * age + p.phase));
      ctx.scale(scale, scale);
      if (p.twinkle) {
        const grad = ctx.createRadialGradient(0, 0, side * 0.2, 0, 0, side * 1.1);
        grad.addColorStop(0, rgbaCss(p.color, 0.45));
        grad.addColorStop(1, rgbaCss(p.color, 0));
        ctx.fillStyle = grad;
        ctx.beginPath();
        ctx.arc(0, 0, side * 1.1, 0, Math.PI * 2);
        ctx.fill();
      }
      traceHeartPath(ctx, side);
      const grad = ctx.createLinearGradient(0, -side / 2, 0, side / 2);
      grad.addColorStop(0, rgbaCss(p.color, 0.85));
      grad.addColorStop(1, rgbaCss(p.color, 1));
      ctx.fillStyle = grad;
      ctx.fill();
      ctx.beginPath();
      ctx.ellipse(-side * 0.24, -side * 0.235, side * 0.1, side * 0.065, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.45)';
      ctx.fill();
      break;
    }

    case 'bubble': {
      const popping = Math.max(0, progress - 0.88) / 0.12;
      ctx.globalAlpha = Math.min(1, progress / 0.08) * (1 - popping * 0.92);
      const s = 1 + popping * 0.45;
      ctx.scale(s, s);
      const bGrad = ctx.createRadialGradient(-side * 0.2, -side * 0.2, 0, 0, 0, side);
      bGrad.addColorStop(0, rgbaCss(p.color, 0.04));
      bGrad.addColorStop(0.65, rgbaCss(p.color, 0.14));
      bGrad.addColorStop(1, rgbaCss(p.color, 0.32));
      ctx.beginPath();
      ctx.arc(0, 0, side, 0, Math.PI * 2);
      ctx.fillStyle = bGrad;
      ctx.fill();
      ctx.strokeStyle = rgbaCss(p.color, 0.75);
      ctx.lineWidth = Math.max(1, side * 0.075);
      ctx.stroke();
      ctx.beginPath();
      ctx.ellipse(-side * 0.35, -side * 0.49, side * 0.21, side * 0.13, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.82)';
      ctx.fill();
      ctx.beginPath();
      ctx.arc(side * 0.36, side * 0.36, side * 0.11, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.5)';
      ctx.fill();
      if (popping > 0.08) {
        for (let dot = 0; dot < 6; dot++) {
          const a = (dot * Math.PI) / 3 + p.phase;
          const dist = side * (1.05 + popping * 0.65);
          ctx.beginPath();
          ctx.arc(Math.cos(a) * dist, Math.sin(a) * dist, Math.max(0.9, side * 0.11 * (1 - popping)), 0, Math.PI * 2);
          ctx.fillStyle = `rgba(255,255,255,${(0.75 * (1 - popping)).toFixed(3)})`;
          ctx.fill();
        }
      }
      break;
    }

    case 'butterfly': {
      ctx.globalAlpha = Math.min(1, age / 0.25) * (progress < 0.8 ? 1 : (1 - progress) / 0.2);
      if (!p.orientToPath) ctx.rotate(p.spin * Math.sin(p.swayRate * age + p.phase));
      const style = Math.trunc(p.trail);
      if (style === 1) {
        // Gothic flapping bat
        const flap = Math.sin(p.flip * Math.PI * age + p.phase) * side * 0.55;
        ctx.beginPath();
        ctx.moveTo(0, -side * 0.22);
        ctx.lineTo(-side * 0.18, -side * 0.48);
        ctx.lineTo(-side * 0.28, -side * 0.18);
        ctx.quadraticCurveTo(-side * 0.75, -side * 0.65 + flap * 0.6, -side * 1.35, -side * 0.35 + flap);
        ctx.quadraticCurveTo(-side * 0.95, side * 0.15 + flap * 0.5, -side * 0.65, side * 0.22 + flap * 0.3);
        ctx.quadraticCurveTo(-side * 0.3, side * 0.08, 0, side * 0.32);
        ctx.quadraticCurveTo(side * 0.3, side * 0.08, side * 0.65, side * 0.22 + flap * 0.3);
        ctx.quadraticCurveTo(side * 0.95, side * 0.15 + flap * 0.5, side * 1.35, -side * 0.35 + flap);
        ctx.quadraticCurveTo(side * 0.75, -side * 0.65 + flap * 0.6, side * 0.28, -side * 0.18);
        ctx.lineTo(side * 0.18, -side * 0.48);
        ctx.closePath();
        ctx.fillStyle = rgbaCss(p.color);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,158,51,0.45)';
        ctx.lineWidth = 0.9;
        ctx.stroke();
      } else if (style === 2) {
        // Fiery phoenix feather plume
        const sway = Math.sin(age * 6 + p.phase) * side * 0.16;
        ctx.beginPath();
        ctx.moveTo(0, -side * 1.35);
        ctx.quadraticCurveTo(side * 0.72, -side * 0.1, sway, side * 1.25);
        ctx.quadraticCurveTo(-side * 0.52, side * 0.2, 0, -side * 1.35);
        const fGrad = ctx.createLinearGradient(0, -side * 1.3, 0, side * 1.2);
        fGrad.addColorStop(0, 'rgba(255,255,255,0.95)');
        fGrad.addColorStop(0.5, rgbaCss(p.color, 1));
        fGrad.addColorStop(1, 'rgba(255,56,20,0.8)');
        ctx.fillStyle = fGrad;
        ctx.fill();
        ctx.beginPath();
        ctx.moveTo(0, -side * 1.15);
        ctx.quadraticCurveTo(side * 0.1, 0, sway, side * 1.35);
        ctx.strokeStyle = 'rgba(255,255,255,0.7)';
        ctx.lineWidth = Math.max(0.9, side * 0.08);
        ctx.stroke();
      } else if (style === 3) {
        // Dandelion parachute seed pappus
        ctx.beginPath();
        for (let f = 0; f < 7; f++) {
          const angle = -Math.PI * 0.85 + (f / 6) * (Math.PI * 0.7);
          ctx.moveTo(0, -side * 0.25);
          ctx.lineTo(Math.cos(angle) * side * 0.95, -side * 0.25 + Math.sin(angle) * side * 0.85);
        }
        ctx.moveTo(0, -side * 0.25);
        ctx.lineTo(0, side * 0.82);
        ctx.strokeStyle = rgbaCss(p.color, 0.88);
        ctx.lineWidth = Math.max(0.8, side * 0.08);
        ctx.lineCap = 'round';
        ctx.stroke();
        ctx.beginPath();
        ctx.ellipse(0, side * 0.88, side * 0.12, side * 0.18, 0, 0, Math.PI * 2);
        ctx.fillStyle = 'rgb(245,219,158)';
        ctx.fill();
        const puff = ctx.createRadialGradient(0, -side * 0.55, 0, 0, -side * 0.55, side * 0.42);
        puff.addColorStop(0, 'rgba(255,255,255,0.45)');
        puff.addColorStop(1, 'rgba(255,255,255,0)');
        ctx.fillStyle = puff;
        ctx.beginPath();
        ctx.arc(0, -side * 0.55, side * 0.42, 0, Math.PI * 2);
        ctx.fill();
      } else {
        const flap = 0.2 + 0.8 * Math.abs(Math.sin(p.flip * Math.PI * age + p.phase));
        ctx.save();
        ctx.scale(flap, 1);
        for (const dir of [-1, 1]) {
          ctx.beginPath();
          ctx.moveTo(dir * side * 0.06, -side * 0.14);
          ctx.bezierCurveTo(
            dir * side * 0.36,
            -side * 0.88,
            dir * side * 0.92,
            -side * 1.02,
            dir * side * 1.15,
            -side * 0.76,
          );
          ctx.bezierCurveTo(
            dir * side * 1.18,
            -side * 0.24,
            dir * side * 0.62,
            side * 0.14,
            dir * side * 0.08,
            side * 0.12,
          );
          ctx.closePath();
          const fGrad = ctx.createLinearGradient(0, 0, dir * side * 1.1, -side * 0.72);
          fGrad.addColorStop(0, rgbaCss(p.color, 1));
          fGrad.addColorStop(1, rgbaCss(p.color, 0.76));
          ctx.fillStyle = fGrad;
          ctx.fill();

          ctx.beginPath();
          ctx.moveTo(dir * side * 0.08, side * 0.04);
          ctx.bezierCurveTo(
            dir * side * 0.74,
            side * 0.06,
            dir * side * 0.92,
            side * 0.44,
            dir * side * 0.72,
            side * 0.66,
          );
          ctx.bezierCurveTo(
            dir * side * 0.48,
            side * 0.84,
            dir * side * 0.18,
            side * 0.7,
            dir * side * 0.06,
            side * 0.42,
          );
          ctx.closePath();
          ctx.fillStyle = rgbaCss(p.color, 0.84);
          ctx.fill();

          ctx.beginPath();
          ctx.moveTo(dir * side * 0.1, -side * 0.1);
          ctx.quadraticCurveTo(dir * side * 0.54, -side * 0.56, dir * side * 0.92, -side * 0.62);
          ctx.moveTo(dir * side * 0.1, side * 0.08);
          ctx.quadraticCurveTo(dir * side * 0.42, side * 0.22, dir * side * 0.56, side * 0.48);
          ctx.strokeStyle = 'rgba(255,255,255,0.32)';
          ctx.lineWidth = Math.max(0.6, side * 0.045);
          ctx.stroke();

          ctx.beginPath();
          ctx.arc(dir * side * 0.78, -side * 0.52, side * 0.11, 0, Math.PI * 2);
          ctx.fillStyle = 'rgba(255,255,255,0.68)';
          ctx.fill();
          ctx.beginPath();
          ctx.arc(dir * side * 0.46, side * 0.44, side * 0.08, 0, Math.PI * 2);
          ctx.fillStyle = 'rgba(255,255,255,0.45)';
          ctx.fill();
        }
        ctx.restore();
        ctx.fillStyle = 'rgb(46,36,31)';
        ctx.beginPath();
        ctx.roundRect(-side * 0.06, -side * 0.58, side * 0.12, side * 1.12, side * 0.06);
        ctx.fill();
        ctx.strokeStyle = 'rgba(51,41,36,0.75)';
        ctx.lineWidth = Math.max(0.6, side * 0.04);
        ctx.lineCap = 'round';
        ctx.beginPath();
        for (const dir of [-1, 1]) {
          ctx.moveTo(0, -side * 0.54);
          ctx.quadraticCurveTo(dir * side * 0.06, -side * 0.78, dir * side * 0.22, -side * 0.92);
        }
        ctx.stroke();
      }
      break;
    }

    case 'orb': {
      drawOrb(p, age, progress, ctx);
      break;
    }

    case 'pixel': {
      ctx.globalAlpha = Math.min(1, age / 0.12) * (progress < 0.78 ? 1 : (1 - progress) / 0.22);
      if (Math.trunc(p.trail) === 1) {
        ctx.beginPath();
        ctx.moveTo(-side, side * 0.45);
        ctx.lineTo(0, -side * 0.55);
        ctx.lineTo(side, side * 0.45);
        ctx.strokeStyle = rgbaCss(p.color);
        ctx.lineWidth = Math.max(2, side * 0.32);
        ctx.lineCap = 'square';
        ctx.lineJoin = 'miter';
        ctx.stroke();
        ctx.strokeStyle = 'rgba(255,255,255,0.65)';
        ctx.lineWidth = Math.max(1, side * 0.12);
        ctx.stroke();
      } else {
        ctx.fillStyle = rgbaCss(p.color);
        ctx.fillRect(-side * 0.5, -side * 0.5, side, side);
        ctx.fillStyle = 'rgba(255,255,255,0.55)';
        ctx.fillRect(-side * 0.3, -side * 0.35, side * 0.6, side * 0.22);
      }
      break;
    }

    case 'hex': {
      const alpha = Math.min(1, age / 0.16) * (progress < 0.74 ? 1 : (1 - progress) / 0.26);
      if (alpha <= 0.004) break;
      ctx.globalAlpha = alpha;
      ctx.rotate(p.spin * age + p.phase);
      ctx.beginPath();
      for (let corner = 0; corner < 6; corner++) {
        const a = (corner * Math.PI) / 3 - Math.PI / 6;
        const hx = Math.cos(a) * side;
        const hy = Math.sin(a) * side;
        if (corner === 0) ctx.moveTo(hx, hy);
        else ctx.lineTo(hx, hy);
      }
      ctx.closePath();
      ctx.fillStyle = rgbaCss(p.color, 0.24);
      ctx.fill();
      ctx.strokeStyle = rgbaCss(p.color, 0.92);
      ctx.lineWidth = Math.max(1.2, side * 0.09);
      ctx.stroke();
      ctx.strokeStyle = 'rgba(255,255,255,0.55)';
      ctx.lineWidth = Math.max(0.6, side * 0.035);
      ctx.stroke();
      break;
    }

    case 'ring': {
      const eased = 1 - Math.pow(1 - progress, 3);
      const radius = side * (0.15 + 0.85 * eased);
      if (p.flip > 0) ctx.scale(1, p.flip);
      const lineW = Math.max(1, side * 0.048 * (1 - progress) + 1);
      ctx.beginPath();
      ctx.arc(0, 0, radius, 0, Math.PI * 2);
      ctx.strokeStyle = rgbaCss(p.color, 0.32 * (1 - progress));
      ctx.lineWidth = lineW * 2.6;
      ctx.stroke();
      ctx.strokeStyle = rgbaCss(p.color, 0.9 * (1 - progress));
      ctx.lineWidth = lineW;
      ctx.stroke();
      ctx.strokeStyle = `rgba(255,255,255,${(0.45 * (1 - progress)).toFixed(3)})`;
      ctx.lineWidth = Math.max(0.6, lineW * 0.35);
      ctx.stroke();
      break;
    }

    case 'drop': {
      const tail = particlePosition(p, Math.max(0, age - p.trail));
      ctx.globalAlpha = Math.min(1, age / 0.1) * (progress < 0.85 ? 1 : (1 - progress) / 0.15);
      ctx.beginPath();
      ctx.moveTo(tail.x - point.x, tail.y - point.y);
      ctx.lineTo(0, 0);
      ctx.strokeStyle = rgbaCss(p.color);
      ctx.lineWidth = side;
      ctx.lineCap = 'round';
      ctx.stroke();
      break;
    }

    case 'burst': {
      const late = Math.min(1, age / 0.18) - 1;
      const pop = Math.max(0.01, 1 + 2.4 * late * late * late + 1.4 * late * late);
      ctx.globalAlpha = progress < 0.75 ? 1 : (1 - progress) / 0.25;
      ctx.rotate(p.spin * age + p.phase);
      ctx.scale(pop, pop);
      const spikes = 12;
      ctx.beginPath();
      for (let corner = 0; corner < spikes * 2; corner++) {
        const angle = (corner * Math.PI) / spikes;
        const jag = 0.82 + 0.18 * Math.sin(corner * 2.3 + p.phase * 3);
        const reach = corner % 2 === 0 ? side * jag : side * 0.56;
        const vx = Math.cos(angle) * reach;
        const vy = Math.sin(angle) * reach;
        if (corner === 0) ctx.moveTo(vx, vy);
        else ctx.lineTo(vx, vy);
      }
      ctx.closePath();
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.strokeStyle = 'rgba(0,0,0,0.55)';
      ctx.lineWidth = Math.max(1.5, side * 0.03);
      ctx.lineJoin = 'round';
      ctx.stroke();
      break;
    }

    case 'shard': {
      const glint = p.twinkle ? 0.65 + 0.35 * Math.sin(age * 14 + p.phase) : 1.0;
      ctx.globalAlpha = Math.min(1, age / 0.16) * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * glint;
      ctx.rotate(p.spin * age + p.phase);
      ctx.beginPath();
      ctx.moveTo(0, -side);
      ctx.lineTo(side * 0.56, 0);
      ctx.lineTo(0, side);
      ctx.lineTo(-side * 0.56, 0);
      ctx.closePath();
      const grad = ctx.createLinearGradient(0, -side, 0, side);
      grad.addColorStop(0, 'rgba(255,255,255,0.9)');
      grad.addColorStop(0.5, rgbaCss(p.color, 1));
      grad.addColorStop(1, rgbaCss(p.color, 0.65));
      ctx.fillStyle = grad;
      ctx.fill();
      ctx.strokeStyle = 'rgba(255,255,255,0.75)';
      ctx.lineWidth = Math.max(0.7, side * 0.08);
      ctx.stroke();
      break;
    }

    case 'flame': {
      if (p.material === 'combustion') {
        drawCombustionFlame(ctx, p, age, progress);
        break;
      }
      const flicker = 0.86 + 0.18 * Math.sin(age * 19 + p.phase);
      const swell = Math.min(1, age / 0.12) * (1 - progress * 0.42);
      ctx.globalAlpha = Math.min(1, age / 0.1) * (progress < 0.65 ? 1 : (1 - progress) / 0.35);
      ctx.scale(swell * (1.88 - 0.88 * flicker), swell * flicker);
      const auraR = side * 1.25;
      const aura = ctx.createRadialGradient(0, side * 0.22, 0, 0, side * 0.22, auraR);
      aura.addColorStop(0, rgbaCss(p.color, 0.32));
      aura.addColorStop(1, rgbaCss(p.color, 0));
      ctx.fillStyle = aura;
      ctx.beginPath();
      ctx.arc(0, side * 0.22, auraR, 0, Math.PI * 2);
      ctx.fill();

      const tipX = Math.sin(age * 13 + p.phase) * side * 0.36;
      const midLean = Math.cos(age * 9.5 + p.phase * 1.3) * side * 0.22;
      ctx.beginPath();
      ctx.moveTo(0, side * 0.72);
      ctx.bezierCurveTo(
        side * 0.82,
        side * 0.42,
        side * 0.48 + midLean,
        -side * 0.45,
        tipX,
        -side * 1.32,
      );
      ctx.bezierCurveTo(
        -side * 0.36 + midLean,
        -side * 0.48,
        -side * 0.82,
        side * 0.42,
        0,
        side * 0.72,
      );
      ctx.closePath();
      const grad = ctx.createLinearGradient(tipX, -side * 1.25, 0, side * 0.7);
      grad.addColorStop(0, rgbaCss(p.color, 0.92));
      grad.addColorStop(0.52, 'rgba(255,168,36,0.95)');
      grad.addColorStop(1, 'rgba(255,240,133,1)');
      ctx.fillStyle = grad;
      ctx.fill();

      ctx.beginPath();
      ctx.moveTo(0, side * 0.54);
      ctx.bezierCurveTo(
        side * 0.36,
        side * 0.34,
        side * 0.22 + midLean * 0.5,
        -side * 0.14,
        tipX * 0.45,
        -side * 0.56,
      );
      ctx.bezierCurveTo(
        -side * 0.18 + midLean * 0.5,
        -side * 0.14,
        -side * 0.36,
        side * 0.34,
        0,
        side * 0.54,
      );
      ctx.closePath();
      const coreGrad = ctx.createLinearGradient(0, -side * 0.5, 0, side * 0.52);
      coreGrad.addColorStop(0, 'rgba(255,245,184,0.75)');
      coreGrad.addColorStop(1, 'rgba(255,255,255,0.92)');
      ctx.fillStyle = coreGrad;
      ctx.fill();
      break;
    }

    case 'note': {
      ctx.globalAlpha = Math.min(1, age / 0.18) * (progress < 0.75 ? 1 : (1 - progress) / 0.25);
      ctx.rotate(0.18 * Math.sin(p.swayRate * age + p.phase));
      ctx.fillStyle = rgbaCss(p.color);
      ctx.beginPath();
      ctx.ellipse(-side * 0.14, side * 0.32, side * 0.31, side * 0.22, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = rgbaCss(p.color);
      ctx.lineWidth = Math.max(1.4, side * 0.13);
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(side * 0.12, side * 0.28);
      ctx.lineTo(side * 0.12, -side * 0.78);
      ctx.quadraticCurveTo(side * 0.62, -side * 0.62, side * 0.56, -side * 0.22);
      ctx.stroke();
      break;
    }

    default: {
      // confetti / petal / leaf
      const glide = p.motion?.kind === 'glide' ? p.motion : undefined;
      // A gliding leaf banks into its swing and foreshortens at each end, where it pitches up and stalls.
      const turn = glide
        ? Math.sin(glide.rate * age + p.phase)
        : Math.cos(p.flip * age * 2 * Math.PI + p.phase);
      ctx.rotate(p.spin * age + p.phase + (glide ? glideTilt(p, age) : 0));
      ctx.scale(1, Math.max(Math.abs(turn), glide ? 0.3 : 0.12));
      const shapeId = Math.trunc(p.trail);
      const fadeIn = shapeId >= 3 ? Math.min(1, age / 0.4) : 1;
      ctx.globalAlpha =
        fadeIn * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1);
      ctx.fillStyle =
        p.material === 'paper' || p.material === 'foil'
          ? rgbaCss(flipShade(p.color, turn, p.material))
          : rgbaCss(p.color);
      if (shapeId === 1) {
        ctx.beginPath();
        ctx.arc(0, 0, side / 2, 0, Math.PI * 2);
        ctx.fill();
      } else if (shapeId === 2) {
        ctx.beginPath();
        ctx.roundRect(-side * 0.2, -side * 1.6, side * 0.4, side * 3.2, side * 0.2);
        ctx.fill();
      } else if (shapeId === 3) {
        ctx.beginPath();
        ctx.moveTo(0, -side * 0.7);
        ctx.quadraticCurveTo(side * 0.75, -side * 0.1, 0, side * 0.7);
        ctx.quadraticCurveTo(-side * 0.75, -side * 0.1, 0, -side * 0.7);
        ctx.fill();
      } else if (shapeId === 4) {
        // Three deterministic botanical leaf species (maple, veined broadleaf, pointed birch) keyed by phase.
        const species = Math.floor(Math.abs(p.phase * 100)) % 3;
        if (species === 0) {
          ctx.beginPath();
          ctx.moveTo(0, -side * 1.12);
          ctx.lineTo(side * 0.24, -side * 0.52);
          ctx.lineTo(side * 0.88, -side * 0.56);
          ctx.lineTo(side * 0.54, -side * 0.06);
          ctx.lineTo(side * 0.96, side * 0.22);
          ctx.lineTo(side * 0.46, side * 0.44);
          ctx.lineTo(side * 0.52, side * 0.72);
          ctx.lineTo(0, side * 0.56);
          ctx.lineTo(-side * 0.52, side * 0.72);
          ctx.lineTo(-side * 0.46, side * 0.44);
          ctx.lineTo(-side * 0.96, side * 0.22);
          ctx.lineTo(-side * 0.54, -side * 0.06);
          ctx.lineTo(-side * 0.88, -side * 0.56);
          ctx.lineTo(-side * 0.24, -side * 0.52);
          ctx.closePath();
          ctx.fill();
          ctx.strokeStyle = 'rgba(0,0,0,0.22)';
          ctx.lineWidth = Math.max(0.55, side * 0.065);
          ctx.beginPath();
          ctx.moveTo(0, side * 1.18);
          ctx.lineTo(0, -side * 0.82);
          ctx.moveTo(0, side * 0.22);
          ctx.lineTo(side * 0.62, -side * 0.34);
          ctx.moveTo(0, side * 0.22);
          ctx.lineTo(-side * 0.62, -side * 0.34);
          ctx.moveTo(0, side * 0.42);
          ctx.lineTo(side * 0.66, side * 0.18);
          ctx.moveTo(0, side * 0.42);
          ctx.lineTo(-side * 0.66, side * 0.18);
          ctx.stroke();
        } else if (species === 1) {
          ctx.beginPath();
          ctx.moveTo(0, -side);
          ctx.bezierCurveTo(side * 0.85, -side * 0.45, side * 0.75, side * 0.5, 0, side);
          ctx.bezierCurveTo(-side * 0.75, side * 0.5, -side * 0.85, -side * 0.45, 0, -side);
          ctx.fill();
          ctx.strokeStyle = 'rgba(0,0,0,0.20)';
          ctx.lineWidth = Math.max(0.55, side * 0.065);
          ctx.beginPath();
          ctx.moveTo(0, -side * 0.8);
          ctx.lineTo(0, side * 1.2);
          for (const off of [-0.32, 0.02, 0.34]) {
            const py = side * off;
            ctx.moveTo(0, py);
            ctx.quadraticCurveTo(side * 0.32, py - side * 0.12, side * 0.48, py - side * 0.22);
            ctx.moveTo(0, py);
            ctx.quadraticCurveTo(-side * 0.32, py - side * 0.12, -side * 0.48, py - side * 0.22);
          }
          ctx.stroke();
        } else {
          ctx.beginPath();
          ctx.moveTo(0, -side * 1.08);
          ctx.quadraticCurveTo(side * 0.72, -side * 0.12, 0, side * 1.02);
          ctx.quadraticCurveTo(-side * 0.72, -side * 0.12, 0, -side * 1.08);
          ctx.fill();
          ctx.strokeStyle = 'rgba(0,0,0,0.20)';
          ctx.lineWidth = Math.max(0.55, side * 0.065);
          ctx.beginPath();
          ctx.moveTo(0, -side * 0.82);
          ctx.lineTo(0, side * 1.22);
          ctx.stroke();
        }
      } else if (shapeId === 5) {
        // Four-leaf clover
        for (let lobe = 0; lobe < 4; lobe++) {
          const angle = (lobe * Math.PI) / 2 + Math.PI / 4;
          ctx.beginPath();
          ctx.arc(Math.cos(angle) * side * 0.42, Math.sin(angle) * side * 0.42, side * 0.44, 0, Math.PI * 2);
          ctx.fill();
        }
        ctx.beginPath();
        ctx.moveTo(0, 0);
        ctx.quadraticCurveTo(-side * 0.15, side * 0.7, side * 0.2, side * 1.15);
        ctx.strokeStyle = rgbaCss(p.color, 0.85);
        ctx.lineWidth = Math.max(1, side * 0.14);
        ctx.lineCap = 'round';
        ctx.stroke();
      } else if (shapeId === 6) {
        // Metallic coin disc
        ctx.beginPath();
        ctx.arc(0, 0, side * 0.78, 0, Math.PI * 2);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,255,255,0.65)';
        ctx.lineWidth = Math.max(0.8, side * 0.12);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(-side * 0.2, -side * 0.2, side * 0.22, 0, Math.PI * 2);
        ctx.fillStyle = 'rgba(255,255,255,0.55)';
        ctx.fill();
      } else if (shapeId === 7) {
        // Fluttering banknote / envelope
        ctx.beginPath();
        ctx.roundRect(-side * 1.1, -side * 0.62, side * 2.2, side * 1.24, side * 0.14);
        ctx.fill();
        ctx.beginPath();
        ctx.roundRect(-side * 0.92, -side * 0.46, side * 1.84, side * 0.92, side * 0.06);
        ctx.strokeStyle = 'rgba(255,255,255,0.55)';
        ctx.lineWidth = Math.max(0.7, side * 0.08);
        ctx.stroke();
      } else if (shapeId === 8) {
        // Wrapped candy
        ctx.fillStyle = rgbaCss(p.color, 0.82);
        ctx.beginPath();
        ctx.moveTo(-side * 0.65, 0);
        ctx.lineTo(-side * 1.25, -side * 0.48);
        ctx.lineTo(-side * 1.25, side * 0.48);
        ctx.closePath();
        ctx.fill();
        ctx.beginPath();
        ctx.moveTo(side * 0.65, 0);
        ctx.lineTo(side * 1.25, -side * 0.48);
        ctx.lineTo(side * 1.25, side * 0.48);
        ctx.closePath();
        ctx.fill();
        ctx.fillStyle = rgbaCss(p.color);
        ctx.beginPath();
        ctx.ellipse(0, 0, side * 0.72, side * 0.52, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = 'rgba(255,255,255,0.55)';
        ctx.beginPath();
        ctx.ellipse(-side * 0.14, -side * 0.23, side * 0.26, side * 0.11, 0, 0, Math.PI * 2);
        ctx.fill();
      } else if (shapeId === 9) {
        // Mini heart confetti
        traceHeartPath(ctx, side * 1.4);
        ctx.fill();
      } else if (shapeId === 10) {
        // Diamond confetti glint
        ctx.beginPath();
        ctx.moveTo(0, -side);
        ctx.lineTo(side * 0.7, 0);
        ctx.lineTo(0, side);
        ctx.lineTo(-side * 0.7, 0);
        ctx.closePath();
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,255,255,0.65)';
        ctx.lineWidth = 0.7;
        ctx.stroke();
      } else if (shapeId === 11) {
        // Notched sakura petal
        ctx.beginPath();
        ctx.moveTo(0, side * 0.78);
        ctx.bezierCurveTo(side * 0.78, side * 0.35, side * 0.76, -side * 0.52, side * 0.24, -side * 0.72);
        ctx.lineTo(0, -side * 0.44);
        ctx.lineTo(-side * 0.24, -side * 0.72);
        ctx.bezierCurveTo(-side * 0.76, -side * 0.52, -side * 0.78, side * 0.35, 0, side * 0.78);
        ctx.closePath();
        const sGrad = ctx.createLinearGradient(0, side * 0.75, 0, -side * 0.7);
        sGrad.addColorStop(0, rgbaCss(p.color, 0.95));
        sGrad.addColorStop(1, 'rgba(255,255,255,0.92)');
        ctx.fillStyle = sGrad;
        ctx.fill();
      } else if (shapeId === 12) {
        // Puffy buttered popcorn kernel
        ctx.fillStyle = 'rgb(199,133,41)';
        ctx.beginPath();
        ctx.arc(0, side * 0.24, side * 0.36, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = rgbaCss(p.color);
        ctx.strokeStyle = 'rgba(189,122,31,0.48)';
        ctx.lineWidth = Math.max(0.85, side * 0.065);
        for (const [lx, ly, lr] of [
          [-0.42, -0.18, 0.46],
          [0.42, -0.14, 0.44],
          [0, -0.44, 0.48],
          [-0.18, 0.26, 0.38],
          [0.26, 0.22, 0.36],
        ] as const) {
          ctx.beginPath();
          ctx.arc(lx * side, ly * side, lr * side, 0, Math.PI * 2);
          ctx.fill();
          ctx.stroke();
        }
        ctx.fillStyle = 'rgba(250,204,66,0.75)';
        ctx.beginPath();
        ctx.arc(0, -side * 0.05, side * 0.28, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = 'rgba(255,255,255,0.55)';
        ctx.beginPath();
        ctx.arc(-side * 0.2, -side * 0.36, side * 0.18, 0, Math.PI * 2);
        ctx.fill();
      } else if (shapeId === 13) {
        // Beveled 5-point gold star
        ctx.beginPath();
        for (let corner = 0; corner < 10; corner++) {
          const angle = (corner * Math.PI) / 5 - Math.PI / 2;
          const reach = corner % 2 === 0 ? side : side * 0.44;
          const vx = Math.cos(angle) * reach;
          const vy = Math.sin(angle) * reach;
          if (corner === 0) ctx.moveTo(vx, vy);
          else ctx.lineTo(vx, vy);
        }
        ctx.closePath();
        const starGrad = ctx.createLinearGradient(-side * 0.5, -side, side * 0.5, side);
        starGrad.addColorStop(0, 'rgba(255,255,255,0.95)');
        starGrad.addColorStop(0.45, rgbaCss(p.color, 1));
        starGrad.addColorStop(1, 'rgb(209,133,20)');
        ctx.fillStyle = starGrad;
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,255,255,0.55)';
        ctx.lineWidth = Math.max(0.8, side * 0.06);
        ctx.stroke();
      } else if (shapeId === 14) {
        // Broad tropical hibiscus/floral petal
        ctx.beginPath();
        ctx.moveTo(0, side * 0.85);
        ctx.bezierCurveTo(side * 0.95, side * 0.25, side * 0.82, -side * 0.72, 0, -side * 0.85);
        ctx.bezierCurveTo(-side * 0.82, -side * 0.72, -side * 0.95, side * 0.25, 0, side * 0.85);
        ctx.closePath();
        const bGrad = ctx.createLinearGradient(0, -side * 0.8, 0, side * 0.8);
        bGrad.addColorStop(0, rgbaCss(p.color, 1));
        bGrad.addColorStop(1, rgbaCss(p.color, 0.75));
        ctx.fillStyle = bGrad;
        ctx.fill();
        ctx.beginPath();
        ctx.moveTo(0, side * 0.7);
        ctx.lineTo(0, -side * 0.35);
        ctx.strokeStyle = 'rgba(255,235,140,0.55)';
        ctx.lineWidth = Math.max(0.7, side * 0.08);
        ctx.stroke();
      } else {
        ctx.fillRect(-side / 2, -side * 0.75, side, side * 1.5);
      }
      break;
    }
  }

  ctx.restore();
}

function drawTextParticle(p: TextParticle, time: number, ctx: CanvasRenderingContext2D): void {
  const current = textParticleState(p, time);
  if (!current || current.alpha <= 0.01) return;
  const { position: pos, previous: prev, alpha, scale } = current;
  const side = p.size * scale;
  const age = time - p.delay;

  switch (p.shape) {
    case 'spark':
    case 'firefly': {
      const dx = pos.x - prev.x;
      const dy = pos.y - prev.y;
      if (dx * dx + dy * dy > 1.2) {
        ctx.beginPath();
        ctx.moveTo(prev.x, prev.y);
        ctx.lineTo(pos.x, pos.y);
        ctx.strokeStyle = rgbaCss(p.color, alpha * 0.6);
        ctx.lineWidth = side * 0.72;
        ctx.lineCap = 'round';
        ctx.stroke();
      }
      const glowRadius = side * 1.65;
      const coreColor = age < 0.22 ? WHITE : p.color;
      const grad = ctx.createRadialGradient(pos.x, pos.y, 0, pos.x, pos.y, glowRadius);
      grad.addColorStop(0, rgbaCss(coreColor, alpha));
      grad.addColorStop(0.5, rgbaCss(p.color, alpha * 0.4));
      grad.addColorStop(1, rgbaCss(p.color, 0));
      ctx.fillStyle = grad;
      ctx.beginPath();
      ctx.arc(pos.x, pos.y, glowRadius, 0, Math.PI * 2);
      ctx.fill();

      ctx.fillStyle = rgbaCss(WHITE, alpha * 0.85);
      ctx.beginPath();
      ctx.arc(pos.x, pos.y, side * 0.55, 0, Math.PI * 2);
      ctx.fill();
      break;
    }

    case 'balloon': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.rotate(0.1 * Math.sin(time * 3 + p.phase));
      ctx.globalAlpha = alpha;
      const height = side * 1.22;
      ctx.beginPath();
      ctx.moveTo(0, height / 2);
      ctx.quadraticCurveTo(side * 0.22, height / 2 + side * 0.48, 0, height / 2 + side * 0.95);
      ctx.strokeStyle = 'rgba(255,255,255,0.35)';
      ctx.lineWidth = 0.75;
      ctx.stroke();
      ctx.beginPath();
      ctx.ellipse(0, 0, side / 2, height / 2, 0, 0, Math.PI * 2);
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.beginPath();
      ctx.ellipse(-side * 0.17, -height * 0.19, side * 0.11, height * 0.15, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.45)';
      ctx.fill();
      ctx.restore();
      break;
    }

    case 'heart': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      const beat = 1 + 0.07 * Math.sin(time * 5 + p.phase);
      ctx.scale(beat, beat);
      traceHeartPath(ctx, side * 1.15);
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.beginPath();
      ctx.ellipse(-side * 0.22, -side * 0.215, side * 0.1, side * 0.065, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.42)';
      ctx.fill();
      ctx.restore();
      break;
    }

    case 'confetti': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      ctx.rotate(p.spin * age + p.phase);
      const flip = Math.max(0.22, Math.abs(Math.cos(time * 6 + p.phase)));
      ctx.scale(1, flip);
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fillRect(-side * 0.6, -side * 0.4, side * 1.2, side * 0.8);
      ctx.restore();
      break;
    }

    case 'petal': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      ctx.rotate(p.spin * 0.35 * age + p.phase);
      ctx.beginPath();
      ctx.moveTo(0, -side * 0.72);
      ctx.quadraticCurveTo(side * 0.75, -side * 0.1, 0, side * 0.72);
      ctx.quadraticCurveTo(-side * 0.75, -side * 0.1, 0, -side * 0.72);
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.restore();
      break;
    }

    case 'leaf': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      ctx.rotate(p.spin * 0.4 * age + p.phase);
      ctx.beginPath();
      ctx.moveTo(0, -side * 0.95);
      ctx.quadraticCurveTo(side * 0.75, -side * 0.1, 0, side * 0.95);
      ctx.quadraticCurveTo(-side * 0.75, side * 0.1, 0, -side * 0.95);
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.restore();
      break;
    }

    case 'flake': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      ctx.rotate(time * 0.8 + p.phase);
      const radius = side * 0.78;
      ctx.strokeStyle = rgbaCss(p.color);
      ctx.lineWidth = 1.2;
      ctx.lineCap = 'round';
      for (let arm = 0; arm < 3; arm++) {
        ctx.save();
        ctx.rotate((arm * Math.PI) / 3);
        ctx.beginPath();
        ctx.moveTo(-radius, 0);
        ctx.lineTo(radius, 0);
        ctx.stroke();
        ctx.restore();
      }
      ctx.fillStyle = '#ffffff';
      ctx.beginPath();
      ctx.arc(0, 0, radius * 0.28, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
      break;
    }

    case 'star': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha * (0.65 + 0.35 * Math.sin(time * p.twinkleRate + p.phase));
      ctx.rotate(p.spin * 0.25 * age + p.phase);
      ctx.beginPath();
      for (let corner = 0; corner < 8; corner++) {
        const angle = (corner * Math.PI) / 4 - Math.PI / 2;
        const reach = corner % 2 === 0 ? side : side * 0.3;
        const vx = Math.cos(angle) * reach;
        const vy = Math.sin(angle) * reach;
        if (corner === 0) ctx.moveTo(vx, vy);
        else ctx.lineTo(vx, vy);
      }
      ctx.closePath();
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.fillStyle = 'rgba(255,255,255,0.9)';
      ctx.beginPath();
      ctx.arc(0, 0, side * 0.2, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
      break;
    }

    case 'bubble': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      const radius = side * 0.85;
      ctx.beginPath();
      ctx.arc(0, 0, radius, 0, Math.PI * 2);
      ctx.fillStyle = rgbaCss(p.color, 0.16);
      ctx.fill();
      ctx.strokeStyle = rgbaCss(p.color, 0.75);
      ctx.lineWidth = 1;
      ctx.stroke();
      ctx.beginPath();
      ctx.ellipse(-radius * 0.35, -radius * 0.45, radius * 0.2, radius * 0.13, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.8)';
      ctx.fill();
      ctx.restore();
      break;
    }

    case 'butterfly': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      const flap = 0.28 + 0.72 * Math.abs(Math.sin(time * 9 + p.phase));
      ctx.scale(flap, 1);
      ctx.fillStyle = rgbaCss(p.color);
      for (const dir of [-1, 1]) {
        ctx.beginPath();
        ctx.ellipse(dir < 0 ? -side * 0.5 : side * 0.5, -side * 0.145, side * 0.5, side * 0.575, 0, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.restore();
      break;
    }

    case 'drop': {
      ctx.beginPath();
      ctx.moveTo(pos.x, pos.y - side * 1.5);
      ctx.lineTo(pos.x, pos.y + side * 1.5);
      ctx.strokeStyle = rgbaCss(p.color, alpha);
      ctx.lineWidth = side * 0.85;
      ctx.lineCap = 'round';
      ctx.stroke();
      break;
    }

    case 'crystal': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      ctx.rotate(p.spin * 0.18 * age + p.phase * 0.35);
      ctx.beginPath();
      ctx.moveTo(0, -side * 1.15);
      ctx.lineTo(side * 0.68, 0);
      ctx.lineTo(0, side * 1.15);
      ctx.lineTo(-side * 0.68, 0);
      ctx.closePath();
      ctx.fillStyle = rgbaCss(p.color, 0.88);
      ctx.fill();
      ctx.strokeStyle = 'rgba(255,255,255,0.75)';
      ctx.lineWidth = 0.8;
      ctx.stroke();
      ctx.restore();
      break;
    }

    case 'pixel': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fillRect(-side * 0.62, -side * 0.62, side * 1.24, side * 1.24);
      ctx.fillStyle = 'rgba(255,255,255,0.45)';
      ctx.fillRect(-side * 0.3, -side * 0.3, side * 0.6, side * 0.32);
      ctx.restore();
      break;
    }

    case 'ember': {
      const glowRadius = side * 1.8;
      const grad = ctx.createRadialGradient(pos.x, pos.y, 0, pos.x, pos.y, glowRadius);
      grad.addColorStop(0, rgbaCss(WHITE, alpha * 0.9));
      grad.addColorStop(0.5, rgbaCss(p.color, alpha * 0.55));
      grad.addColorStop(1, rgbaCss(p.color, 0));
      ctx.fillStyle = grad;
      ctx.beginPath();
      ctx.arc(pos.x, pos.y, glowRadius, 0, Math.PI * 2);
      ctx.fill();

      ctx.beginPath();
      ctx.moveTo(pos.x, pos.y - side * 1.15);
      ctx.quadraticCurveTo(pos.x + side * 0.72, pos.y + side * 0.15, pos.x, pos.y + side * 0.85);
      ctx.quadraticCurveTo(pos.x - side * 0.72, pos.y + side * 0.15, pos.x, pos.y - side * 1.15);
      ctx.fillStyle = rgbaCss(p.color, alpha);
      ctx.fill();
      break;
    }

    case 'wisp': {
      const radius = side * 1.55;
      const grad = ctx.createRadialGradient(pos.x, pos.y, 0, pos.x, pos.y, radius);
      grad.addColorStop(0, rgbaCss(p.color, alpha * 0.78));
      grad.addColorStop(0.5, rgbaCss(p.color, alpha * 0.28));
      grad.addColorStop(1, rgbaCss(p.color, 0));
      ctx.fillStyle = grad;
      ctx.beginPath();
      ctx.arc(pos.x, pos.y, radius, 0, Math.PI * 2);
      ctx.fill();
      break;
    }

    case 'coin': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      const flip = Math.max(0.22, Math.abs(Math.cos(time * 5.5 + p.phase)));
      ctx.scale(flip, 1);
      ctx.beginPath();
      ctx.arc(0, 0, side * 0.82, 0, Math.PI * 2);
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.strokeStyle = 'rgba(255,255,255,0.75)';
      ctx.lineWidth = 0.9;
      ctx.stroke();
      ctx.restore();
      break;
    }

    case 'wing': {
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.globalAlpha = alpha;
      const flap = Math.sin(time * 10 + p.phase) * side * 0.55;
      ctx.beginPath();
      ctx.moveTo(-side * 1.05, -flap);
      ctx.quadraticCurveTo(-side * 0.45, -side * 0.65 - flap * 0.4, 0, 0);
      ctx.quadraticCurveTo(side * 0.45, -side * 0.65 - flap * 0.4, side * 1.05, -flap);
      ctx.strokeStyle = rgbaCss(p.color);
      ctx.lineWidth = Math.max(1.3, side * 0.34);
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.stroke();
      ctx.restore();
      break;
    }
  }
}

function drawStroke(p: Particle, age: number, progress: number, ctx: CanvasRenderingContext2D): void {
  const pts = p.points;
  if (pts.length < 2) return;
  const alpha = Math.min(1, age / 0.1) * (progress < 0.78 ? 1 : (1 - progress) / 0.22);
  if (alpha <= 0.005) return;
  const headFrac = p.trail > 0.01 ? Math.min(1, progress / (1 - p.trail * 0.45)) : Math.min(1, progress / 0.42);
  const tailFrac = p.trail > 0.01 ? Math.max(0, headFrac - p.trail) : 0;
  if (headFrac <= tailFrac + 0.002) return;
  const segs = pts.length - 1;
  const sample = (frac: number): Point => {
    const scaled = Math.max(0, Math.min(segs, frac * segs));
    const i0 = Math.min(pts.length - 2, Math.floor(scaled));
    const t = scaled - i0;
    const p0 = pts[i0]!;
    const p1 = pts[i0 + 1]!;
    return { x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t };
  };
  const startIdx = Math.ceil(tailFrac * segs);
  const endIdx = Math.floor(headFrac * segs);
  const startPt = sample(tailFrac);
  const endPt = sample(headFrac);
  ctx.save();
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.beginPath();
  ctx.moveTo(startPt.x, startPt.y);
  for (let idx = startIdx; idx <= endIdx; idx++) {
    if (idx >= 0 && idx < pts.length) ctx.lineTo(pts[idx]!.x, pts[idx]!.y);
  }
  ctx.lineTo(endPt.x, endPt.y);
  const w = Math.max(1, p.size);
  if (p.twinkle || w <= 8) {
    ctx.strokeStyle = rgbaCss(p.color, alpha * 0.28);
    ctx.lineWidth = w * 3.2;
    ctx.stroke();
  }
  ctx.strokeStyle = rgbaCss(p.color, alpha * 0.94);
  ctx.lineWidth = w;
  ctx.stroke();
  if (p.twinkle || w <= 8) {
    ctx.strokeStyle = `rgba(255,255,255,${(alpha * 0.65).toFixed(4)})`;
    ctx.lineWidth = Math.max(0.8, w * 0.35);
    ctx.stroke();
  }
  if (p.twinkle && headFrac < 0.995) {
    const grad = ctx.createRadialGradient(endPt.x, endPt.y, 0, endPt.x, endPt.y, w * 2.2);
    grad.addColorStop(0, `rgba(255,255,255,${alpha.toFixed(4)})`);
    grad.addColorStop(0.5, rgbaCss(p.color, alpha * 0.55));
    grad.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(endPt.x, endPt.y, w * 2.2, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.restore();
}

function drawBokeh(
  p: Particle,
  age: number,
  progress: number,
  center: Point,
  ctx: CanvasRenderingContext2D,
): void {
  const shimmer = p.twinkle ? 0.78 + 0.22 * Math.sin(age * 4.5 + p.phase) : 1.0;
  const alpha = 0.26 * Math.pow(Math.sin(progress * Math.PI), 0.7) * shimmer;
  if (alpha <= 0.004) return;
  const r = p.size * (0.97 + 0.03 * Math.sin(age * 2.2 + p.phase));
  const grad = ctx.createRadialGradient(center.x, center.y, 0, center.x, center.y, r);
  grad.addColorStop(0, rgbaCss(p.color, alpha * 0.65));
  grad.addColorStop(0.58, rgbaCss(p.color, alpha * 0.5));
  grad.addColorStop(0.84, rgbaCss(p.color, alpha * 0.16));
  grad.addColorStop(1, rgbaCss(p.color, 0));
  ctx.beginPath();
  ctx.arc(center.x, center.y, r, 0, Math.PI * 2);
  ctx.fillStyle = grad;
  ctx.fill();
}

function drawOrb(p: Particle, age: number, progress: number, ctx: CanvasRenderingContext2D): void {
  const r = p.size;
  const alpha = Math.min(1, age / 0.2) * (progress < 0.8 ? 1 : (1 - progress) / 0.2);
  if (alpha <= 0.005) return;
  ctx.globalAlpha = alpha;
  for (const beat of p.beats) {
    const since = age - beat;
    if (since >= 0 && since < 0.24) {
      const pulse = 1 + 0.14 * Math.sin((since / 0.24) * Math.PI);
      ctx.scale(pulse, pulse);
    }
  }
  const style = Math.trunc(p.trail);
  if (style === 1) {
    const grad = ctx.createRadialGradient(-r * 0.28, -r * 0.28, 0, 0, 0, r);
    grad.addColorStop(0, 'rgb(97,56,31)');
    grad.addColorStop(0.6, 'rgb(36,18,10)');
    grad.addColorStop(1, 'rgb(15,8,5)');
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(0, 0, r, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = 'rgba(255,255,255,0.62)';
    ctx.beginPath();
    ctx.ellipse(-r * 0.26, -r * 0.4, r * 0.19, r * 0.12, 0, 0, Math.PI * 2);
    ctx.fill();
  } else if (style === 2) {
    const halo = ctx.createRadialGradient(0, 0, r * 0.72, 0, 0, r * 2.1);
    halo.addColorStop(0, rgbaCss(p.color, 0.95));
    halo.addColorStop(0.45, rgbaCss(p.color, 0.35));
    halo.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = halo;
    ctx.beginPath();
    ctx.arc(0, 0, r * 2.1, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = '#000';
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.92, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = 'rgba(255,255,255,0.85)';
    ctx.lineWidth = Math.max(1.5, r * 0.07);
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.98, 0, Math.PI * 2);
    ctx.stroke();
    ctx.strokeStyle = rgbaCss(p.color, 0.75);
    ctx.lineWidth = Math.max(2, r * 0.1);
    ctx.beginPath();
    ctx.arc(0, 0, r * 1.15, 0, Math.PI * 2);
    ctx.stroke();
  } else if (style === 3) {
    const corona = ctx.createRadialGradient(0, 0, r * 0.85, 0, 0, r * 1.65);
    corona.addColorStop(0, rgbaCss(p.color, 0.9));
    corona.addColorStop(0.5, rgbaCss(p.color, 0.35));
    corona.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = corona;
    ctx.beginPath();
    ctx.arc(0, 0, r * 1.65, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = 'rgb(5,5,13)';
    ctx.beginPath();
    ctx.arc(0, 0, r, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = rgbaCss(p.color, 0.9);
    ctx.lineWidth = Math.max(1.4, r * 0.055);
    ctx.beginPath();
    ctx.arc(0, 0, r * 1.02, 0, Math.PI * 2);
    ctx.stroke();
  } else if (style === 4) {
    ctx.strokeStyle = 'rgba(255,255,255,0.45)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(0, -r * 6);
    ctx.lineTo(0, -r);
    ctx.stroke();
    const glow = ctx.createRadialGradient(0, 0, r * 0.4, 0, 0, r * 1.4);
    glow.addColorStop(0, rgbaCss(p.color, 0.35));
    glow.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = glow;
    ctx.beginPath();
    ctx.arc(0, 0, r * 1.4, 0, Math.PI * 2);
    ctx.fill();
    const ball = ctx.createRadialGradient(-r * 0.25, -r * 0.25, 0, 0, 0, r);
    ball.addColorStop(0, '#fff');
    ball.addColorStop(0.55, 'rgb(184,184,184)');
    ball.addColorStop(1, 'rgb(71,71,71)');
    ctx.fillStyle = ball;
    ctx.beginPath();
    ctx.arc(0, 0, r, 0, Math.PI * 2);
    ctx.fill();
    const rot = age * Math.max(0.8, Math.abs(p.spin));
    for (let row = -2; row <= 2; row++) {
      const y = row * r * 0.34;
      const rowW = Math.sqrt(Math.max(0, r * r - y * y)) * 0.88;
      for (let col = 0; col < 5; col++) {
        const phase = (col / 5) * Math.PI + rot;
        const x = Math.cos(phase) * rowW;
        const glint = Math.pow(Math.max(0, Math.sin(phase * 2 + row)), 3);
        const tileW = r * 0.22 * Math.max(0.25, Math.abs(Math.sin(phase)));
        ctx.fillStyle = `rgba(255,255,255,${(0.22 + 0.72 * glint).toFixed(3)})`;
        ctx.fillRect(x - tileW / 2, y - r * 0.12, tileW, r * 0.24);
      }
    }
  } else if (style === 5) {
    const flicker = 0.85 + 0.15 * Math.sin(age * 14 + p.phase);
    const h = r * 1.35;
    ctx.beginPath();
    ctx.moveTo(-r * 0.65, -h * 0.5);
    ctx.quadraticCurveTo(0, -h * 0.68, r * 0.65, -h * 0.5);
    ctx.quadraticCurveTo(r * 0.85, 0, r * 0.42, h * 0.45);
    ctx.lineTo(-r * 0.42, h * 0.45);
    ctx.quadraticCurveTo(-r * 0.85, 0, -r * 0.65, -h * 0.5);
    ctx.closePath();
    const lGrad = ctx.createRadialGradient(0, h * 0.22, 0, 0, h * 0.22, h * 0.82);
    lGrad.addColorStop(0, `rgba(255,255,255,${(0.95 * flicker).toFixed(3)})`);
    lGrad.addColorStop(0.5, 'rgb(255,214,89)');
    lGrad.addColorStop(1, rgbaCss(p.color, 1));
    ctx.fillStyle = lGrad;
    ctx.fill();
    ctx.strokeStyle = 'rgba(184,71,20,0.45)';
    ctx.lineWidth = 0.9;
    ctx.stroke();
    ctx.fillStyle = 'rgba(255,255,255,0.92)';
    ctx.beginPath();
    ctx.arc(0, h * 0.36, r * 0.16 * flicker, 0, Math.PI * 2);
    ctx.fill();
  } else if (style === 6) {
    const sun = ctx.createRadialGradient(0, 0, 0, 0, 0, r * 1.9);
    sun.addColorStop(0, '#fff');
    sun.addColorStop(0.35, rgbaCss(p.color, 0.9));
    sun.addColorStop(0.7, rgbaCss(p.color, 0.3));
    sun.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = sun;
    ctx.beginPath();
    ctx.arc(0, 0, r * 1.9, 0, Math.PI * 2);
    ctx.fill();
  } else {
    const aura = ctx.createRadialGradient(0, 0, r * 0.65, 0, 0, r * 1.6);
    aura.addColorStop(0, rgbaCss(p.color, 0.55));
    aura.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = aura;
    ctx.beginPath();
    ctx.arc(0, 0, r * 1.6, 0, Math.PI * 2);
    ctx.fill();
    const moon = ctx.createRadialGradient(-r * 0.22, -r * 0.22, 0, 0, 0, r);
    moon.addColorStop(0, '#fff');
    moon.addColorStop(0.6, rgbaCss(p.color, 1));
    moon.addColorStop(1, rgbaCss(p.color, 0.82));
    ctx.fillStyle = moon;
    ctx.beginPath();
    ctx.arc(0, 0, r, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = 'rgba(173,158,128,0.18)';
    for (const [cx, cy, cr] of [
      [-0.28, -0.15, 0.22],
      [0.24, 0.18, 0.26],
      [0.12, -0.34, 0.14],
      [-0.12, 0.32, 0.16],
    ] as const) {
      ctx.beginPath();
      ctx.arc(cx * r, cy * r, cr * r, 0, Math.PI * 2);
      ctx.fill();
    }
  }
}

function applyCharEase(t: number, ease?: string): number {
  const c = Math.max(0, Math.min(1, t));
  switch (ease) {
    case 'easeIn':
      return c * c;
    case 'easeOut':
      return 1 - (1 - c) * (1 - c);
    case 'easeInOut':
      return c < 0.5 ? 2 * c * c : 1 - Math.pow(-2 * c + 2, 2) / 2;
    case 'outBack': {
      const c1 = 1.70158;
      const c3 = c1 + 1;
      return 1 + c3 * Math.pow(c - 1, 3) + c1 * Math.pow(c - 1, 2);
    }
    default:
      return c;
  }
}

function drawCharacters(
  characters: readonly CharacterActor[],
  time: number,
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
): void {
  if (characters.length === 0) return;
  const basePx = Math.max(44, Math.min(width, height) * 0.14);

  for (const ch of characters) {
    const localT = time - ch.start;
    if (localT < 0 || localT > ch.duration) continue;

    let x = ch.at[0];
    let y = ch.at[1];
    let scale = ch.scale;
    let rotation = ch.rotation;
    let opacity = ch.opacity;
    let emoji = ch.emoji;
    let glow = 0;
    let glowColor: RGBA | undefined;
    let wobble = 0;

    if (ch.keyframes.length > 0) {
      let prevT = 0;
      let prevX = x;
      let prevY = y;
      let prevScale = scale;
      let prevRot = rotation;
      let prevOp = opacity;

      for (const kf of ch.keyframes) {
        if (time >= kf.t) {
          if (kf.at) { prevX = kf.at[0]; prevY = kf.at[1]; }
          if (kf.scale !== undefined) prevScale = kf.scale;
          if (kf.rotation !== undefined) prevRot = kf.rotation;
          if (kf.opacity !== undefined) prevOp = kf.opacity;
          if (kf.emoji) emoji = kf.emoji;
          if (kf.glow !== undefined) glow = kf.glow;
          if (kf.glowColor) glowColor = kf.glowColor;
          if (kf.wobble !== undefined) wobble = kf.wobble;
          prevT = kf.t;
          x = prevX; y = prevY; scale = prevScale; rotation = prevRot; opacity = prevOp;
        } else {
          const span = Math.max(0.001, kf.t - prevT);
          const u = applyCharEase((time - prevT) / span, kf.ease);
          x = kf.at ? prevX + (kf.at[0] - prevX) * u : prevX;
          y = kf.at ? prevY + (kf.at[1] - prevY) * u : prevY;
          scale = kf.scale !== undefined ? prevScale + (kf.scale - prevScale) * u : prevScale;
          rotation = kf.rotation !== undefined ? prevRot + (kf.rotation - prevRot) * u : prevRot;
          opacity = kf.opacity !== undefined ? prevOp + (kf.opacity - prevOp) * u : prevOp;
          break;
        }
      }
    }

    if (localT < ch.enterDuration) {
      const p = localT / ch.enterDuration;
      const e = ch.enterStyle === 'pop' ? applyCharEase(p, 'outBack') : applyCharEase(p, 'easeOut');
      if (ch.enterStyle === 'pop') scale *= Math.max(0.01, e);
      opacity *= Math.min(1, p * 1.4);
    }
    const rem = ch.duration - localT;
    if (rem < ch.exitDuration) {
      const p = Math.max(0, rem / ch.exitDuration);
      opacity *= p;
      if (ch.exitStyle === 'pop') scale *= 0.6 + 0.4 * p;
    }

    if (opacity <= 0.01 || scale <= 0.01) continue;

    const px = x * width;
    const py = y * height;
    const wobbleRot = wobble > 0 ? Math.sin(time * 24) * 0.12 * wobble : 0;

    ctx.save();
    ctx.translate(px, py);
    ctx.rotate(rotation + wobbleRot);
    ctx.globalAlpha = Math.max(0, Math.min(1, opacity));

    const fontSize = Math.max(12, basePx * scale);
    if (glow > 0.02) {
      const gc = glowColor ?? WHITE;
      const r = fontSize * 0.85;
      const grad = ctx.createRadialGradient(0, 0, fontSize * 0.1, 0, 0, r);
      grad.addColorStop(0, rgbaCss(gc, Math.min(0.65, glow * 0.55)));
      grad.addColorStop(1, rgbaCss(gc, 0));
      ctx.fillStyle = grad;
      ctx.beginPath();
      ctx.arc(0, 0, r, 0, Math.PI * 2);
      ctx.fill();
    }

    ctx.font = `${fontSize.toFixed(1)}px "Apple Color Emoji","Segoe UI Emoji","Noto Color Emoji",sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(emoji, 0, 0);
    ctx.restore();
  }
}

export function drawEffectScript(
  script: EffectScript,
  time: number,
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  lightMode = false,
): void {
  ctx.clearRect(0, 0, width, height);
  frame.lightMode = lightMode;
  frame.lights = script.lights ?? [];
  frame.time = time;

  if (script.backdrop > 0 && script.duration > 0) {
    const bAge = time - (script.backdropDelay ?? 0);
    if (bAge > 0) {
      const fadeIn = Math.min(1, bAge / Math.max(0.05, script.backdropFadeIn ?? 0.35));
      const holdEnd = script.backdropHoldEnd ?? script.duration;
      const fadeOut = Math.min(1, Math.max(0, holdEnd - time) / 0.6);
      const strength = script.backdrop * Math.min(fadeIn, fadeOut);
      if (strength > 0.002) {
        if (lightMode) {
          // Soft radial night window in Light Mode preserves glow contrast without darkening outer chat chrome.
          const cx = width * 0.5;
          const cy = height * 0.42;
          const radius = Math.hypot(width, height) * 0.62;
          const grad = ctx.createRadialGradient(cx, cy, radius * 0.08, cx, cy, radius);
          grad.addColorStop(0, rgbaCss(script.backdropColor, strength * 0.92));
          grad.addColorStop(0.55, rgbaCss(script.backdropColor, strength * 0.64));
          grad.addColorStop(0.88, rgbaCss(script.backdropColor, strength * 0.22));
          grad.addColorStop(1, rgbaCss(script.backdropColor, strength * 0.08));
          ctx.fillStyle = grad;
          ctx.fillRect(0, 0, width, height);
        } else {
          ctx.fillStyle = rgbaCss(script.backdropColor, strength);
          ctx.fillRect(0, 0, width, height);
        }
      }
    }
  }

  for (const flash of script.flashes) {
    const age = time - flash.time;
    if (age < 0 || age >= flash.life) continue;
    const strength = flash.strength * (1 - age / flash.life);
    ctx.fillStyle = rgbaCss(flash.color, strength);
    ctx.fillRect(0, 0, width, height);
  }

  let shakeX = 0;
  let shakeY = 0;
  for (const shake of script.shakes) {
    const age = time - shake.time;
    if (age < 0 || age >= shake.life) continue;
    const decay = Math.pow(1 - age / shake.life, 2);
    const amp = shake.amplitude * decay;
    const angle = age * shake.frequency * 2 * Math.PI + shake.phase;
    shakeX += Math.cos(angle) * amp;
    shakeY += Math.sin(angle * 1.37 + 1.1) * amp * 0.75;
  }

  const hasShake = shakeX !== 0 || shakeY !== 0;
  if (hasShake) {
    ctx.save();
    ctx.translate(shakeX, shakeY);
  }

  for (const particle of script.back) {
    drawBack(particle, time, ctx, width);
  }

  ctx.save();
  ctx.globalCompositeOperation = 'lighter';
  for (let index = 0; index < script.light.length; index++) {
    drawLight(script.light[index]!, index, time, ctx, width);
  }
  ctx.restore();

  drawCharacters(script.characters, time, ctx, width, height);

  for (const particle of script.front) {
    drawFront(particle, script.glyphs, time, ctx);
  }

  for (const vignette of script.vignettes) {
    const age = time - vignette.time;
    if (age < 0 || age >= vignette.life) continue;
    const progress = age / vignette.life;
    const alpha = vignette.strength * Math.pow(Math.sin(progress * Math.PI), 0.75);
    if (alpha <= 0.003) continue;
    const cx = width / 2;
    const cy = height / 2;
    const radius = Math.hypot(width, height) * 0.56;
    const grad = ctx.createRadialGradient(cx, cy, radius * 0.42, cx, cy, radius);
    grad.addColorStop(0, rgbaCss(vignette.color, 0));
    grad.addColorStop(0.65, rgbaCss(vignette.color, alpha * 0.32));
    grad.addColorStop(1, rgbaCss(vignette.color, alpha));
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, width, height);
  }

  if (script.textParticles.length > 0) {
    ctx.save();
    if (script.textAdditive) ctx.globalCompositeOperation = 'lighter';
    for (const tp of script.textParticles) {
      drawTextParticle(tp, time, ctx);
    }
    ctx.restore();
  }

  if (hasShake) {
    ctx.restore();
  }
}
