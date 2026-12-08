// Halo Effects Lab — dev-only render harness (never part of the production build).
// Renders frozen-baseline vs current engine frames side by side, isolated prototypes, and frame-time benchmarks.
//   ?mode=sheet&effects=campfire,snow&times=0.5,1.2,2&theme=dark|light&impls=baseline,current&scale=0.5
//   ?mode=perf&effects=...&impls=...&frames=240
//   ?mode=proto&name=fire&times=...&theme=...
import * as current from '../src/features/effects/buildScript';
import * as currentRenderer from '../src/features/effects/effectRenderer';
import { PROTOTYPES } from './prototypes';

type Impl = 'baseline' | 'current';
const W = 390;
const H = 844;
const params = new URLSearchParams(location.search);
const mode = params.get('mode') ?? 'sheet';
const theme = params.get('theme') ?? 'dark';
const light = theme === 'light';
const scale = Number(params.get('scale') ?? '0.5');
const times = (params.get('times') ?? '0.4,1.0,1.8,2.8').split(',').map(Number);
const seed = BigInt(params.get('seed') ?? '42');
const root = document.getElementById('root')!;
document.body.style.background = light ? '#f2f2f7' : '#000';
document.body.style.color = light ? '#111' : '#eee';

async function loadImpl(impl: Impl) {
  if (impl === 'current') return { build: current.buildEffectScript, draw: currentRenderer.drawEffectScript };
  const b = await import('./.baseline/src/features/effects/buildScript');
  const r = await import('./.baseline/src/features/effects/effectRenderer');
  return { build: b.buildEffectScript, draw: r.drawEffectScript };
}

function makeCanvas(): { canvas: HTMLCanvasElement; ctx: CanvasRenderingContext2D } {
  const canvas = document.createElement('canvas');
  canvas.width = W;
  canvas.height = H;
  canvas.style.width = `${W * scale}px`;
  canvas.style.height = `${H * scale}px`;
  canvas.style.background = light ? '#ffffff' : '#000000';
  return { canvas, ctx: canvas.getContext('2d')! };
}

function figure(canvas: HTMLCanvasElement, caption: string): HTMLElement {
  const f = document.createElement('figure');
  f.appendChild(canvas);
  const c = document.createElement('figcaption');
  c.textContent = caption;
  f.appendChild(c);
  return f;
}

async function sheet() {
  const effects = (params.get('effects') ?? 'campfire').split(',');
  const impls = (params.get('impls') ?? 'baseline,current').split(',') as Impl[];
  for (const effect of effects) {
    for (const impl of impls) {
      const { build, draw } = await loadImpl(impl);
      const script = build({ effect, seed, width: W, height: H });
      const row = document.createElement('div');
      row.className = 'row';
      const label = document.createElement('div');
      label.className = 'label';
      label.textContent = `${effect} · ${impl}`;
      row.appendChild(label);
      for (const t of times) {
        const { canvas, ctx } = makeCanvas();
        draw(script, t, ctx, W, H, light);
        row.appendChild(figure(canvas, `t=${t.toFixed(2)}s`));
      }
      root.appendChild(row);
    }
  }
}

function percentile(sorted: number[], p: number): number {
  return sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * p))] ?? 0;
}

async function perf() {
  const effects = (params.get('effects') ?? 'campfire').split(',');
  const impls = (params.get('impls') ?? 'baseline,current').split(',') as Impl[];
  const frames = Number(params.get('frames') ?? '240');
  const results: Record<string, unknown>[] = [];
  const { ctx } = makeCanvas();
  for (const effect of effects) {
    for (const impl of impls) {
      const { build, draw } = await loadImpl(impl);
      const script = build({ effect, seed, width: W, height: H });
      // Warm-up pass so JIT tiers do not bias whichever implementation runs first.
      for (let i = 0; i < 30; i++) draw(script, (i / 30) * script.duration, ctx, W, H, light);
      const samples: number[] = [];
      for (let i = 0; i < frames; i++) {
        const t = (i / frames) * script.duration;
        const start = performance.now();
        draw(script, t, ctx, W, H, light);
        ctx.getImageData(0, 0, 1, 1); // flush the canvas pipeline so GPU-backed draws are counted
        samples.push(performance.now() - start);
      }
      samples.sort((a, b) => a - b);
      results.push({
        effect, impl,
        particles: script.back.length + script.light.length + script.front.length,
        p50: +percentile(samples, 0.5).toFixed(3),
        p95: +percentile(samples, 0.95).toFixed(3),
        max: +samples[samples.length - 1]!.toFixed(3),
      });
    }
  }
  (window as unknown as { __perf: unknown }).__perf = results;
  root.textContent = JSON.stringify(results, null, 1);
}

function proto() {
  const name = params.get('name') ?? 'fire';
  const p = PROTOTYPES[name];
  if (!p) { root.textContent = `unknown prototype ${name}`; return; }
  for (const variant of p.variants) {
    const row = document.createElement('div');
    row.className = 'row';
    const label = document.createElement('div');
    label.className = 'label';
    label.textContent = `${name} · ${variant}`;
    row.appendChild(label);
    for (const t of times) {
      const { canvas, ctx } = makeCanvas();
      p.draw(ctx, { variant, t, seed: Number(seed), light, width: W, height: H });
      row.appendChild(figure(canvas, `t=${t.toFixed(2)}s`));
    }
    root.appendChild(row);
  }
  if (params.get('bench') === '1') {
    const { ctx } = makeCanvas();
    const out: Record<string, number> = {};
    for (const variant of p.variants) {
      const samples: number[] = [];
      for (let i = 0; i < 180; i++) {
        const s = performance.now();
        p.draw(ctx, { variant, t: (i / 180) * 3, seed: Number(seed), light, width: W, height: H });
        ctx.getImageData(0, 0, 1, 1);
        samples.push(performance.now() - s);
      }
      samples.sort((a, b) => a - b);
      out[`${variant}_p50`] = +percentile(samples, 0.5).toFixed(3);
      out[`${variant}_p95`] = +percentile(samples, 0.95).toFixed(3);
    }
    (window as unknown as { __perf: unknown }).__perf = out;
  }
}

async function census() {
  const { EFFECT_IDS } = await import('./effectIds');
  const impl = (params.get('impl') ?? 'current') as Impl;
  const { build } = await loadImpl(impl);
  const out: Record<string, unknown> = {};
  for (const effect of EFFECT_IDS) {
    const s = build({ effect, seed, width: W, height: H });
    const kinds: Record<string, number> = {};
    for (const p of [...s.back, ...s.light, ...s.front]) kinds[p.kind] = (kinds[p.kind] ?? 0) + 1;
    out[effect] = {
      duration: +s.duration.toFixed(2), particles: s.back.length + s.light.length + s.front.length, kinds,
      // Per-particle fingerprint of everything the seeded stream decides (origin, velocity, timing, size, phase).
      sig: [...s.back, ...s.light, ...s.front].map((p) =>
        [p.origin.x, p.origin.y, p.velocity.dx, p.velocity.dy, p.delay, p.life, p.size, p.phase].map((v) => v.toFixed(4)).join(',')),
      variations: s.cues.map((c) => String(c.variation)),
      flashes: s.flashes.map((f) => +f.time.toFixed(3)), shakes: s.shakes.map((f) => +f.time.toFixed(3)),
      cues: s.cues.map((c) => [c.kind, +c.time.toFixed(3), +c.intensity.toFixed(2)]),
      haptics: s.haptics.map((h) => [h.kind, +h.time.toFixed(3), +h.intensity.toFixed(2)]),
    };
  }
  (window as unknown as { __perf: unknown }).__perf = out;
}

async function diff() {
  const { EFFECT_IDS } = await import('./effectIds');
  const base = await loadImpl('baseline');
  const cur = await loadImpl('current');
  const a = makeCanvas();
  const b = makeCanvas();
  const out: Record<string, number[]> = {};
  for (const effect of EFFECT_IDS) {
    const sa = base.build({ effect, seed, width: W, height: H });
    const sb = cur.build({ effect, seed, width: W, height: H });
    out[effect] = times.map((t) => {
      base.draw(sa, t, a.ctx, W, H, light);
      cur.draw(sb, t, b.ctx, W, H, light);
      const da = a.ctx.getImageData(0, 0, W, H).data;
      const db = b.ctx.getImageData(0, 0, W, H).data;
      let sum = 0;
      for (let i = 0; i < da.length; i++) sum += Math.abs(da[i]! - db[i]!);
      return +(sum / da.length).toFixed(4); // mean absolute channel difference, 0–255
    });
  }
  (window as unknown as { __perf: unknown }).__perf = out;
}

// Similarity fingerprint: the show averaged over 8 timestamps, downsampled to 26×56 RGB. Cosine similarity between two
// effects' fingerprints says how alike they look; used to check that changes never make distinct effects converge.
async function sim() {
  const effects = (params.get('effects') ?? '').split(',');
  const out: Record<string, Record<string, number[]>> = {};
  const small = document.createElement('canvas');
  small.width = 26;
  small.height = 56;
  const sctx = small.getContext('2d', { willReadFrequently: true })!;
  const { ctx, canvas } = makeCanvas();
  for (const impl of ['baseline', 'current'] as Impl[]) {
    const { build, draw } = await loadImpl(impl);
    out[impl] = {};
    for (const effect of effects) {
      const script = build({ effect, seed, width: W, height: H });
      const acc = new Array(26 * 56 * 3).fill(0) as number[];
      for (let k = 0; k < 8; k++) {
        draw(script, ((k + 0.5) / 8) * script.duration, ctx, W, H, light);
        sctx.clearRect(0, 0, 26, 56);
        sctx.fillStyle = light ? '#fff' : '#000';
        sctx.fillRect(0, 0, 26, 56);
        sctx.drawImage(canvas, 0, 0, 26, 56);
        const d = sctx.getImageData(0, 0, 26, 56).data;
        for (let i = 0, j = 0; i < d.length; i += 4, j += 3) {
          acc[j] += d[i]!; acc[j + 1] += d[i + 1]!; acc[j + 2] += d[i + 2]!;
        }
      }
      out[impl]![effect] = acc.map((v) => v / 8);
    }
  }
  (window as unknown as { __perf: unknown }).__perf = out;
}

if (mode === 'sim') void sim().then(() => document.body.setAttribute('data-ready', '1'));
else if (mode === 'diff') void diff().then(() => document.body.setAttribute('data-ready', '1'));
else if (mode === 'census') void census().then(() => document.body.setAttribute('data-ready', '1'));
else if (mode === 'sheet') void sheet().then(() => document.body.setAttribute('data-ready', '1'));
else if (mode === 'perf') void perf().then(() => document.body.setAttribute('data-ready', '1'));
else { proto(); document.body.setAttribute('data-ready', '1'); }
