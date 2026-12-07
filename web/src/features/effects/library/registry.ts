import type { EffectStage } from '../effectScript';
import { CLASSICS_CHOREOGRAPHIES } from './classics';
import { EXPANDED_A_CHOREOGRAPHIES } from './expandedA';
import { EXPANDED_B_CHOREOGRAPHIES } from './expandedB';
import { EXPANDED_C_CHOREOGRAPHIES } from './expandedC';
import { EXPANDED_D_CHOREOGRAPHIES } from './expandedD';
import { EXPANDED_E_CHOREOGRAPHIES } from './expandedE';
import { EXPANDED_F_CHOREOGRAPHIES } from './expandedF';
import { EXPRESS_CHOREOGRAPHIES } from './express';

export type EffectChoreography = (stage: EffectStage) => void;

const REGISTRY: Record<string, EffectChoreography> = {
  ...CLASSICS_CHOREOGRAPHIES,
  ...EXPRESS_CHOREOGRAPHIES,
  ...EXPANDED_A_CHOREOGRAPHIES,
  ...EXPANDED_B_CHOREOGRAPHIES,
  ...EXPANDED_C_CHOREOGRAPHIES,
  ...EXPANDED_D_CHOREOGRAPHIES,
  ...EXPANDED_E_CHOREOGRAPHIES,
  ...EXPANDED_F_CHOREOGRAPHIES,
};

export const EFFECT_REGISTRY_IDS: readonly string[] = Object.keys(REGISTRY);

export function getEffectChoreography(id: string): EffectChoreography | undefined {
  return REGISTRY[id];
}
