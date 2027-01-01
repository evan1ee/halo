import { createEffectHaptics, type EffectHapticsHandle } from './effectHaptics';
import type { EffectPlayerIntensity } from './effectScript';
import { recipeAsset } from './haloEmojiStage';
import { compileSchema5Recipe, type Schema5Recipe } from './schema5Compiler';

/**
 * Vibration for a show, where the browser has it (Chrome on Android). The engine has no touch output on the web, so the
 * recipe's own beats are read here; null when there is nothing to feel.
 */
export async function createRecipeHaptics(
  effect: string,
  recipe: string | undefined,
  show: { seed: bigint; variation: number; intensity: EffectPlayerIntensity },
): Promise<EffectHapticsHandle | null> {
  if (typeof navigator === 'undefined' || typeof navigator.vibrate !== 'function') return null;
  try {
    const parsed = (recipe ? JSON.parse(recipe) : await recipeAsset(effect)) as Schema5Recipe;
    return createEffectHaptics(compileSchema5Recipe({ recipe: parsed, ...show, width: 390, height: 844 }));
  } catch {
    // Touch is optional: the show goes on without it.
    return null;
  }
}
