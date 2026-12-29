import {
  createEmptyScript,
  EFFECT_MAX_DURATION,
  type EffectPlayerIntensity,
  type EffectScript,
  type Particle,
  type ParticleKind,
} from './effectScript';
import { buildTextFormation } from './effectTextFormation';
import { getSchema5Recipe } from './recipes';
import { compileSchema5Recipe, type Schema5Recipe } from './schema5Compiler';

const THINNABLE_KINDS = new Set<ParticleKind>([
  'spark',
  'confetti',
  'smoke',
  'flake',
  'star',
  'drop',
  'bubble',
  'bokeh',
  'pixel',
]);

const THIN_MULT = 0x9e37_79b9_7f4a_7c15n;
const MASK64 = 0xffff_ffff_ffff_ffffn;

function fitParticles(particles: Particle[], limit: number): void {
  for (const p of particles) {
    p.life = Math.min(p.life, Math.max(limit - p.delay, 0.05));
  }
}

function thinParticles(particles: Particle[], density: number): Particle[] {
  return particles.filter((p, index) => {
    if (!THINNABLE_KINDS.has(p.kind)) return true;
    const hash = ((BigInt(index) * THIN_MULT) & MASK64) >> 54n;
    return Number(hash) / 1024 < density;
  });
}

function parseCustomRecipe(recipeJson: string | undefined): Schema5Recipe | undefined {
  if (!recipeJson) return undefined;
  try {
    const parsed = JSON.parse(recipeJson) as Schema5Recipe;
    if (parsed && parsed.format === 'halo-emoji.recipe' && parsed.schema === 5) {
      return parsed;
    }
  } catch {
    return undefined;
  }
  return undefined;
}

export function buildEffectScript(params: {
  effect: string;
  seed: bigint;
  width: number;
  height: number;
  intensity?: EffectPlayerIntensity;
  density?: number;
  message?: string;
  recipe?: string;
  variation?: number;
}): EffectScript {
  const {
    effect,
    seed,
    width,
    height,
    intensity = 'normal',
    density = 1,
    message,
    recipe: recipeJson,
    variation = 1,
  } = params;

  const recipe = parseCustomRecipe(recipeJson) ?? getSchema5Recipe(effect);
  if (!recipe) return createEmptyScript();

  const script = compileSchema5Recipe({
    recipe,
    seed,
    width,
    height,
    intensity,
    variation,
  });

  script.cues.sort((a, b) => a.time - b.time);
  script.haptics.sort((a, b) => a.time - b.time);

  const limit = EFFECT_MAX_DURATION - 0.05;
  fitParticles(script.back, limit);
  fitParticles(script.light, limit);
  fitParticles(script.front, limit);

  if (density < 1) {
    script.back = thinParticles(script.back, density);
    script.light = thinParticles(script.light, density);
    script.front = thinParticles(script.front, density);
  }

  const trimmedMessage = message?.trim();
  if (trimmedMessage && trimmedMessage.length > 0) {
    const formation = buildTextFormation({
      message: trimmedMessage,
      effect,
      seed,
      width,
      height,
      intensity,
      density,
    });
    script.textParticles = formation.particles;
    script.textAdditive = formation.additive;
    if (script.textParticles.length > 0) {
      if (script.backdrop === 0) script.backdropColor = formation.backdropColor;
      script.backdrop = Math.max(script.backdrop, formation.minBackdrop);
    }
  }

  let maxEnd = 0;
  for (const p of script.back) maxEnd = Math.max(maxEnd, p.delay + p.life);
  for (const p of script.light) maxEnd = Math.max(maxEnd, p.delay + p.life);
  for (const p of script.front) maxEnd = Math.max(maxEnd, p.delay + p.life);
  for (const c of script.characters) maxEnd = Math.max(maxEnd, c.start + c.duration);
  for (const tp of script.textParticles) maxEnd = Math.max(maxEnd, tp.delay + tp.life);
  for (const f of script.flashes) maxEnd = Math.max(maxEnd, f.time + f.life);
  for (const s of script.shakes) maxEnd = Math.max(maxEnd, s.time + s.life);
  for (const v of script.vignettes) maxEnd = Math.max(maxEnd, v.time + v.life);
  for (const c of script.cues) maxEnd = Math.max(maxEnd, c.time + 0.6);
  for (const h of script.haptics) maxEnd = Math.max(maxEnd, h.time + h.duration);

  script.duration = Math.min(maxEnd, EFFECT_MAX_DURATION);
  return script;
}
