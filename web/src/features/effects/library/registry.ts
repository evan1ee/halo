import type { EffectStage } from '../effectScript';
import { CLASSICS_CHOREOGRAPHIES } from './classics';
import { EXPANDED_A_CHOREOGRAPHIES } from './expandedA';
import { EXPANDED_B_CHOREOGRAPHIES } from './expandedB';
import { EXPRESS_CHOREOGRAPHIES } from './express';

export type EffectChoreography = (stage: EffectStage) => void;

const REGISTRY: Record<string, EffectChoreography> = {
  ...CLASSICS_CHOREOGRAPHIES,
  ...EXPRESS_CHOREOGRAPHIES,
  ...EXPANDED_A_CHOREOGRAPHIES,
  ...EXPANDED_B_CHOREOGRAPHIES,
};

export const EFFECT_REGISTRY_IDS: readonly string[] = Object.keys(REGISTRY);

export function getEffectChoreography(id: string): EffectChoreography | undefined {
  return REGISTRY[id];
}
