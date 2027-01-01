/**
 * Schema 5 recipe structural validator & fail-closed Web capability gate (ADR-0034).
 *
 * Enforces the same structural contract as `halo-emoji` `spec/recipe/v5/recipe.schema.json`
 * (proven by `conformance/schema_v5_validation_v1.json`) and checks `requires.capabilities`
 * against the canonical `halo-emoji` Web platform capability snapshot (`conformance/web_capabilities.json`)
 * so unsupported schema versions or capabilities never silently degrade or half-play.
 */
import webCapabilitiesSnapshot from './conformance/web_capabilities.json';

export const EFFECT_RECIPE_FORMAT = 'halo-emoji.recipe';
export const EFFECT_RECIPE_SUPPORTED_SCHEMA = 5;
export const EFFECT_MAX_RECIPE_BYTES = 32 * 1024;
export const EFFECT_MAX_TEMPLATES = 16;

export type CapabilityStatus = 'engine' | 'recipe' | 'planned' | 'unsupported';

export interface CapabilityEntry {
  status: CapabilityStatus;
}

export type CapabilityMap = Readonly<Record<string, CapabilityEntry>>;

/** Canonical Web platform capability map from `evan1ee/halo-emoji` `spec/capabilities/platforms/web.json`. */
export const WEB_CAPABILITIES: CapabilityMap =
  webCapabilitiesSnapshot.capabilities as Record<string, CapabilityEntry>;

const ALLOWED_ROOT_KEYS: ReadonlySet<string> = new Set([
  '$schema',
  'format',
  'schema',
  'id',
  'meta',
  'requires',
  'stage',
  'timeline',
  'characters',
  'expressions',
  'actions',
  'fx',
  'templates',
  'instances',
  'visual',
  'audio',
  'haptics',
  'interaction',
  'variation',
  'quality',
  'assets',
  'signature',
  'extensions',
]);

export interface RecipeSummary {
  id: string;
  name: string;
  emoji: string;
  fallback: string;
}

export type RecipeRejectionReason =
  | 'empty'
  | 'too_large'
  | 'invalid_json'
  | 'invalid_format'
  | 'unsupported_schema'
  | 'schema_violation'
  | 'unsupported_capabilities';

export type RecipeValidationResult =
  | { ok: true; summary: RecipeSummary; capabilities: string[] }
  | {
      ok: false;
      reason: RecipeRejectionReason;
      errors: string[];
      unsupportedCapabilities?: string[];
      fallback?: string;
    };

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function isPrimitiveParam(value: unknown): boolean {
  return typeof value === 'number' || typeof value === 'string' || typeof value === 'boolean';
}

function validateParamMap(params: unknown, path: string, errors: string[]): void {
  if (params === undefined) return;
  if (!isPlainObject(params)) {
    errors.push(`${path} must be an object`);
    return;
  }
  for (const [k, v] of Object.entries(params)) {
    if (!isPrimitiveParam(v)) {
      errors.push(`${path}.${k} must be a number, string, or boolean`);
    }
  }
}

/**
 * Validates the structural Schema 5 contract on a parsed recipe object.
 * Does not check platform capability support; call `evaluateWebRecipeCapabilities` or
 * `validateWebRecipeJSON` to apply the fail-closed Web capability gate.
 */
export function validateSchema5Recipe(recipe: unknown): RecipeValidationResult {
  if (!isPlainObject(recipe)) {
    return { ok: false, reason: 'schema_violation', errors: ['recipe root must be an object'] };
  }

  if (recipe.format !== EFFECT_RECIPE_FORMAT) {
    return {
      ok: false,
      reason: 'invalid_format',
      errors: [`format must be "${EFFECT_RECIPE_FORMAT}"`],
    };
  }

  if (recipe.schema !== EFFECT_RECIPE_SUPPORTED_SCHEMA) {
    return {
      ok: false,
      reason: 'unsupported_schema',
      errors: [`schema ${String(recipe.schema)} is unsupported; expected ${EFFECT_RECIPE_SUPPORTED_SCHEMA}`],
    };
  }

  const errors: string[] = [];

  for (const key of Object.keys(recipe)) {
    if (!ALLOWED_ROOT_KEYS.has(key)) {
      errors.push(`unknown top-level property "${key}"`);
    }
  }

  const id = recipe.id;
  if (typeof id !== 'string' || id.trim().length === 0) {
    errors.push('id must be a non-empty string');
  }

  const meta = recipe.meta;
  let name = '';
  if (!isPlainObject(meta)) {
    errors.push('meta must be an object');
  } else {
    if (typeof meta.name !== 'string' || meta.name.trim().length === 0) {
      errors.push('meta.name must be a non-empty string');
    } else {
      name = meta.name.trim();
    }
    const isCustomId = typeof id === 'string' && id.startsWith('custom.');
    if (meta.summary !== undefined || !isCustomId) {
      if (typeof meta.summary !== 'string' || meta.summary.trim().length === 0) {
        errors.push('meta.summary must be a non-empty string');
      }
    }
    if (typeof meta.category !== 'string' || meta.category.trim().length === 0) {
      errors.push('meta.category must be a non-empty string');
    }
    if (typeof meta.revision !== 'number' || !Number.isInteger(meta.revision) || meta.revision < 1) {
      errors.push('meta.revision must be a positive integer');
    }
  }

  let capabilities: string[] = [];
  let fallback = 'none';
  if (recipe.requires !== undefined) {
    if (!isPlainObject(recipe.requires)) {
      errors.push('requires must be an object');
    } else {
      if (
        recipe.requires.registry !== undefined &&
        (typeof recipe.requires.registry !== 'number' ||
          !Number.isInteger(recipe.requires.registry) ||
          recipe.requires.registry < 1)
      ) {
        errors.push('requires.registry must be a positive integer');
      }
      if (recipe.requires.capabilities !== undefined) {
        if (
          !Array.isArray(recipe.requires.capabilities) ||
          !recipe.requires.capabilities.every((c) => typeof c === 'string' && c.length > 0)
        ) {
          errors.push('requires.capabilities must be an array of non-empty strings');
        } else {
          capabilities = recipe.requires.capabilities;
        }
      }
      if (recipe.requires.fallback !== undefined) {
        if (typeof recipe.requires.fallback !== 'string' || recipe.requires.fallback.length === 0) {
          errors.push('requires.fallback must be a non-empty string');
        } else {
          fallback = recipe.requires.fallback;
        }
      }
    }
  }

  if (recipe.fx !== undefined) {
    if (!Array.isArray(recipe.fx)) {
      errors.push('fx must be an array');
    } else {
      recipe.fx.forEach((cue, i) => {
        if (!isPlainObject(cue)) {
          errors.push(`fx[${i}] must be an object`);
        } else {
          validateParamMap(cue.params, `fx[${i}].params`, errors);
        }
      });
    }
  }

  if (recipe.actions !== undefined) {
    if (!Array.isArray(recipe.actions)) {
      errors.push('actions must be an array');
    } else {
      recipe.actions.forEach((cue, i) => {
        if (!isPlainObject(cue)) {
          errors.push(`actions[${i}] must be an object`);
        } else {
          validateParamMap(cue.params, `actions[${i}].params`, errors);
        }
      });
    }
  }

  if (recipe.visual !== undefined) {
    if (!isPlainObject(recipe.visual)) {
      errors.push('visual must be an object');
    } else if (recipe.visual.text !== undefined) {
      if (!isPlainObject(recipe.visual.text) || Object.keys(recipe.visual.text).length < 1) {
        errors.push('visual.text must be an object with at least 1 property');
      }
    }
  }

  if (recipe.templates !== undefined) {
    if (!isPlainObject(recipe.templates)) {
      errors.push('templates must be an object');
    } else if (Object.keys(recipe.templates).length > EFFECT_MAX_TEMPLATES) {
      errors.push(`templates exceeds maximum of ${EFFECT_MAX_TEMPLATES} entries`);
    }
  }

  if (errors.length > 0) {
    return { ok: false, reason: 'schema_violation', errors, fallback };
  }

  let emoji = '✨';
  if (Array.isArray(recipe.characters)) {
    const first = recipe.characters.find((c) => isPlainObject(c) && typeof c.emoji === 'string' && c.emoji.length > 0);
    if (isPlainObject(first) && typeof first.emoji === 'string') {
      emoji = first.emoji;
    }
  }

  return {
    ok: true,
    summary: { id: id as string, name, emoji, fallback },
    capabilities,
  };
}

/**
 * Checks whether all required capabilities play on Web (`recipe`, measured against iOS by halo-emoji, or `engine`).
 * Any capability marked `unsupported`, `planned`, or absent from the registry fails closed. Touch alone never does: no
 * browser has the iPhone's, and a recipe may only prefer it (halo-emoji AGENTS.md #3).
 */
export function findUnsupportedCapabilities(
  required: readonly string[],
  capabilityMap: CapabilityMap = WEB_CAPABILITIES,
): string[] {
  return required.filter((cap) => {
    const status = capabilityMap[cap]?.status;
    if (status === 'engine' || status === 'recipe') return false;
    return status === undefined || !/^haptics?\./.test(cap);
  });
}

/**
 * Full wire-level validation for an ADR-0013 `express.effect` `recipe` JSON string:
 * 1. Non-empty and <= 32 KB UTF-8 bytes
 * 2. Valid JSON object
 * 3. Valid Schema 5 structure
 * 4. Every capability in `requires.capabilities` supported on Web (fail-closed)
 */
export function validateWebRecipeJSON(
  recipeJson: string,
  capabilityMap: CapabilityMap = WEB_CAPABILITIES,
): RecipeValidationResult {
  if (recipeJson.length === 0) {
    return { ok: false, reason: 'empty', errors: ['recipe JSON is empty'] };
  }
  const byteLength = new TextEncoder().encode(recipeJson).length;
  if (byteLength > EFFECT_MAX_RECIPE_BYTES) {
    return {
      ok: false,
      reason: 'too_large',
      errors: [`recipe exceeds ${EFFECT_MAX_RECIPE_BYTES} bytes (${byteLength} bytes)`],
    };
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(recipeJson);
  } catch {
    return { ok: false, reason: 'invalid_json', errors: ['recipe is not valid JSON'] };
  }

  const structural = validateSchema5Recipe(parsed);
  if (!structural.ok) return structural;

  const unsupported = findUnsupportedCapabilities(structural.capabilities, capabilityMap);
  if (unsupported.length > 0) {
    return {
      ok: false,
      reason: 'unsupported_capabilities',
      errors: [`unsupported Web capabilities: ${unsupported.join(', ')}`],
      unsupportedCapabilities: unsupported,
      fallback: structural.summary.fallback,
    };
  }

  return structural;
}
