import {
  particlePosition,
  rgbaCss,
  textParticleState,
  white,
  type EffectScript,
  type Particle,
  type Point,
  type TextParticle,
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
    const p1 = { x: center.x + Math.cos(angle - spread) * len, y: center.y + Math.sin(angle - spread) * len };
    const p2 = { x: center.x + Math.cos(angle + spread) * len, y: center.y + Math.sin(angle + spread) * len };
    const tip = { x: center.x + Math.cos(angle) * len, y: center.y + Math.sin(angle) * len };
    ctx.beginPath();
    ctx.moveTo(center.x, center.y);
    ctx.lineTo(p1.x, p1.y);
    ctx.lineTo(p2.x, p2.y);
    ctx.closePath();
    const grad = ctx.createLinearGradient(center.x, center.y, tip.x, tip.y);
    grad.addColorStop(0, rgbaCss(p.color, alpha));
    grad.addColorStop(0.55, rgbaCss(p.color, alpha * 0.45));
    grad.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = grad;
    ctx.fill();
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
    const grad = ctx.createLinearGradient(0, minimum, 0, minimum + depth + wave * 2.8);
    grad.addColorStop(0, rgbaCss(p.color, 0));
    grad.addColorStop(0.33, rgbaCss(p.color, alpha));
    grad.addColorStop(0.66, rgbaCss(p.color, alpha * 0.35));
    grad.addColorStop(1, rgbaCss(p.color, 0));
    ctx.fillStyle = grad;
    ctx.fill();
    return;
  }

  const radius = p.kind === 'glow' ? p.size * (0.8 + 0.2 * progress) : p.size * (0.4 + 1.2 * progress);
  const alpha =
    p.kind === 'glow'
      ? 0.55 * Math.pow(Math.sin(progress * Math.PI), 0.8)
      : 0.3 * (1 - progress) * Math.min(1, age / 0.1);
  if (radius <= 0.01 || alpha <= 0.001) return;
  const grad = ctx.createRadialGradient(center.x, center.y, 0, center.x, center.y, radius);
  grad.addColorStop(0, rgbaCss(p.color, alpha));
  grad.addColorStop(1, rgbaCss(p.color, 0));
  ctx.fillStyle = grad;
  ctx.beginPath();
  ctx.arc(center.x, center.y, radius, 0, Math.PI * 2);
  ctx.fill();
}

function drawLight(
  p: Particle,
  index: number,
  time: number,
  ctx: CanvasRenderingContext2D,
): void {
  const age = time - p.delay;
  if (age < 0 || age > p.life) return;
  const progress = age / p.life;
  const head = particlePosition(p, age);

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
  if (p.twinkle && progress > 0.4) {
    const tick = Math.trunc(time * 22) >>> 0;
    const hash = (Math.imul(index >>> 0, 0x9e3779b1) ^ Math.imul(tick, 0x85ebca77)) >>> 0;
    if (((hash >>> 7) & 3) === 0) alpha *= 0.12;
  }
  const hot = age < 0.07;
  const color = hot ? WHITE : p.color;

  if (p.trail > 0) {
    const tail = particlePosition(p, Math.max(0, age - p.trail));
    const middle = particlePosition(p, Math.max(0, age - p.trail * 0.4));
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(tail.x, tail.y);
    ctx.lineTo(middle.x, middle.y);
    ctx.strokeStyle = rgbaCss(p.color, alpha * 0.28);
    ctx.lineWidth = p.size * 1.1;
    ctx.stroke();

    ctx.beginPath();
    ctx.moveTo(middle.x, middle.y);
    ctx.lineTo(head.x, head.y);
    ctx.strokeStyle = rgbaCss(p.color, alpha * 0.65);
    ctx.lineWidth = p.size * 1.5;
    ctx.stroke();
  }

  ctx.fillStyle = rgbaCss(color, alpha);
  ctx.beginPath();
  ctx.arc(head.x, head.y, p.size * (hot ? 1.7 : 1), 0, Math.PI * 2);
  ctx.fill();

  if (p.kind === 'comet') {
    ctx.fillStyle = rgbaCss(p.color, alpha * 0.22);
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
  const side = p.size;

  ctx.save();
  ctx.translate(point.x, point.y);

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
      if (p.spin !== 0) ctx.rotate(p.spin * age + p.phase);
      ctx.scale(scale, scale);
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
      ctx.strokeStyle = 'rgba(140,140,140,0.7)';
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

      ctx.beginPath();
      ctx.ellipse(-side * 0.19, -height * 0.21, side * 0.11, height * 0.15, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.4)';
      ctx.fill();
      break;
    }

    case 'flake': {
      ctx.globalAlpha = Math.min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25);
      if (p.twinkle) {
        ctx.rotate(p.spin * age + p.phase);
        ctx.beginPath();
        for (let arm = 0; arm < 6; arm++) {
          const angle = (arm * Math.PI) / 3;
          ctx.moveTo(0, 0);
          ctx.lineTo(Math.cos(angle) * side, Math.sin(angle) * side);
          const mx = Math.cos(angle) * side * 0.58;
          const my = Math.sin(angle) * side * 0.58;
          const bLen = side * 0.32;
          for (const bSide of [-1, 1]) {
            const bAngle = angle + bSide * 0.62;
            ctx.moveTo(mx, my);
            ctx.lineTo(mx + Math.cos(bAngle) * bLen, my + Math.sin(bAngle) * bLen);
          }
        }
        ctx.strokeStyle = rgbaCss(p.color, 0.95);
        ctx.lineWidth = Math.max(0.9, side * 0.14);
        ctx.lineCap = 'round';
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(0, 0, side * 0.18, 0, Math.PI * 2);
        ctx.fillStyle = 'rgba(255,255,255,0.9)';
        ctx.fill();
      } else {
        ctx.beginPath();
        ctx.arc(0, 0, side, 0, Math.PI * 2);
        ctx.fillStyle = rgbaCss(p.color, 0.92);
        ctx.fill();
        ctx.strokeStyle = 'rgba(128,158,209,0.55)';
        ctx.lineWidth = 0.8;
        ctx.stroke();
      }
      break;
    }

    case 'star': {
      const swell = Math.sin(progress * Math.PI);
      ctx.globalAlpha = Math.max(0, swell);
      ctx.rotate(p.spin * age + p.phase);
      const s = 0.4 + 0.6 * swell;
      ctx.scale(s, s);
      ctx.beginPath();
      for (let corner = 0; corner < 8; corner++) {
        const angle = (corner * Math.PI) / 4 - Math.PI / 2;
        const reach = corner % 2 === 0 ? side : side * 0.28;
        const vx = Math.cos(angle) * reach;
        const vy = Math.sin(angle) * reach;
        if (corner === 0) ctx.moveTo(vx, vy);
        else ctx.lineTo(vx, vy);
      }
      ctx.closePath();
      ctx.fillStyle = rgbaCss(p.color);
      ctx.fill();
      ctx.beginPath();
      ctx.arc(0, 0, side * 0.16, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.9)';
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
      const popping = Math.max(0, progress - 0.9) / 0.1;
      ctx.globalAlpha = Math.min(1, progress / 0.08) * (1 - popping);
      const s = 1 + popping * 0.5;
      ctx.scale(s, s);
      ctx.beginPath();
      ctx.arc(0, 0, side, 0, Math.PI * 2);
      ctx.fillStyle = rgbaCss(p.color, 0.1);
      ctx.fill();
      ctx.strokeStyle = rgbaCss(p.color, 0.65);
      ctx.lineWidth = Math.max(1, side * 0.07);
      ctx.stroke();
      ctx.beginPath();
      ctx.ellipse(-side * 0.35, -side * 0.47, side * 0.2, side * 0.13, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.75)';
      ctx.fill();
      break;
    }

    case 'butterfly': {
      ctx.globalAlpha = Math.min(1, age / 0.3) * (progress < 0.8 ? 1 : (1 - progress) / 0.2);
      ctx.rotate(p.spin * Math.sin(p.swayRate * age + p.phase));
      const flap = 0.22 + 0.78 * Math.abs(Math.sin(p.flip * Math.PI * age + p.phase));
      ctx.save();
      ctx.scale(flap, 1);
      for (const dir of [-1, 1]) {
        const ux = dir < 0 ? -side * 0.55 : side * 0.55;
        ctx.beginPath();
        ctx.ellipse(ux, -side * 0.425, side * 0.5, side * 0.425, 0, 0, Math.PI * 2);
        ctx.fillStyle = rgbaCss(p.color);
        ctx.fill();
        ctx.strokeStyle = 'rgba(0,0,0,0.3)';
        ctx.lineWidth = 1;
        ctx.stroke();

        const lx = dir < 0 ? -side * 0.44 : side * 0.44;
        ctx.beginPath();
        ctx.ellipse(lx, side * 0.3, side * 0.36, side * 0.35, 0, 0, Math.PI * 2);
        ctx.fillStyle = rgbaCss(p.color, 0.85);
        ctx.fill();
        ctx.stroke();

        ctx.beginPath();
        ctx.arc(dir * side * 0.55, -side * 0.45, side * 0.14, 0, Math.PI * 2);
        ctx.fillStyle = 'rgba(255,255,255,0.6)';
        ctx.fill();
      }
      ctx.restore();
      ctx.fillStyle = 'rgb(38,38,38)';
      ctx.beginPath();
      ctx.roundRect(-side * 0.08, -side * 0.7, side * 0.16, side * 1.3, side * 0.08);
      ctx.fill();
      break;
    }

    case 'ring': {
      const eased = 1 - Math.pow(1 - progress, 3);
      const radius = side * (0.15 + 0.85 * eased);
      if (p.flip > 0) ctx.scale(1, p.flip);
      ctx.beginPath();
      ctx.arc(0, 0, radius, 0, Math.PI * 2);
      ctx.strokeStyle = rgbaCss(p.color, 0.85 * (1 - progress));
      ctx.lineWidth = Math.max(1, side * 0.05 * (1 - progress) + 1);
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
      const flicker = 0.88 + 0.16 * Math.sin(age * 19 + p.phase);
      const swell = Math.min(1, age / 0.12) * (1 - progress * 0.45);
      ctx.globalAlpha = Math.min(1, age / 0.1) * (progress < 0.65 ? 1 : (1 - progress) / 0.35);
      ctx.rotate(0.14 * Math.sin(age * 11 + p.phase));
      ctx.scale(swell * (2 - flicker), swell * flicker);
      ctx.beginPath();
      ctx.moveTo(0, -side * 1.2);
      ctx.quadraticCurveTo(side * 0.9, side * 0.25, 0, side * 0.75);
      ctx.quadraticCurveTo(-side * 0.9, side * 0.25, 0, -side * 1.2);
      ctx.closePath();
      const grad = ctx.createLinearGradient(0, -side, 0, side * 0.6);
      grad.addColorStop(0, rgbaCss(p.color, 0.95));
      grad.addColorStop(1, 'rgba(255,235,115,0.95)');
      ctx.fillStyle = grad;
      ctx.fill();
      ctx.beginPath();
      ctx.arc(0, side * 0.15, side * 0.28, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.75)';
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
      const turn = Math.cos(p.flip * age * 2 * Math.PI + p.phase);
      ctx.rotate(p.spin * age + p.phase);
      ctx.scale(1, Math.max(Math.abs(turn), 0.12));
      const shapeId = Math.trunc(p.trail);
      const fadeIn = shapeId >= 3 ? Math.min(1, age / 0.4) : 1;
      ctx.globalAlpha =
        fadeIn * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1);
      ctx.fillStyle = rgbaCss(p.color);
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
        ctx.beginPath();
        ctx.moveTo(0, -side);
        ctx.quadraticCurveTo(side * 0.8, -side * 0.1, 0, side);
        ctx.quadraticCurveTo(-side * 0.8, side * 0.1, 0, -side);
        ctx.fill();
        ctx.beginPath();
        ctx.moveTo(0, -side * 0.85);
        ctx.lineTo(0, side * 1.25);
        ctx.strokeStyle = 'rgba(0,0,0,0.22)';
        ctx.lineWidth = Math.max(0.6, side * 0.08);
        ctx.stroke();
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

export function drawEffectScript(
  script: EffectScript,
  time: number,
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
): void {
  ctx.clearRect(0, 0, width, height);

  if (script.backdrop > 0 && script.duration > 0) {
    const fadeIn = Math.min(1, time / 0.35);
    const fadeOut = Math.min(1, Math.max(0, script.duration - time) / 0.6);
    ctx.fillStyle = rgbaCss(script.backdropColor, script.backdrop * Math.min(fadeIn, fadeOut));
    ctx.fillRect(0, 0, width, height);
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
    drawLight(script.light[index]!, index, time, ctx);
  }
  ctx.restore();

  for (const particle of script.front) {
    drawFront(particle, script.glyphs, time, ctx);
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
