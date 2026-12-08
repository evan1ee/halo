import { buildInteractiveRootContent, type DecodedInteractiveEvent } from './envelope';

export const DICE_KIND = 'play.dice';

export interface DiceState {
  sides: number;
  values: number[];
  total: number;
}

export function decodeDice(root: DecodedInteractiveEvent): DiceState | null {
  if (root.envelope.kind !== DICE_KIND || root.envelope.version !== 1) return null;
  const { sides, values } = root.envelope.data;
  if (typeof sides !== 'number' || !Number.isInteger(sides) || sides < 4 || sides > 100) {
    return null;
  }
  if (!Array.isArray(values) || values.length < 1 || values.length > 5) {
    return null;
  }
  const parsed: number[] = [];
  for (const v of values) {
    if (typeof v !== 'number' || !Number.isInteger(v) || v < 1 || v > sides) {
      return null;
    }
    parsed.push(v);
  }
  return {
    sides,
    values: parsed,
    total: parsed.reduce((a, b) => a + b, 0),
  };
}

export function formatDiceFallbackBody(sides: number, values: number[]): string {
  const total = values.reduce((a, b) => a + b, 0);
  const sidesSuffix = sides !== 6 ? `, d${sides}` : '';
  if (values.length === 1) {
    return `🎲 rolled ${values[0]} (1 die${sidesSuffix})`;
  }
  return `🎲 rolled ${values.join(' + ')} = ${total} (${values.length} dice${sidesSuffix})`;
}

export function rollDice(count: number, sides: number): number[] {
  const clampedCount = Math.max(1, Math.min(5, Math.floor(count)));
  const clampedSides = Math.max(4, Math.min(100, Math.floor(sides)));
  const bytes = new Uint32Array(clampedCount);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (n) => (n % clampedSides) + 1);
}

export function buildDiceRootContent(sides: number, values: number[]): Record<string, unknown> {
  return buildInteractiveRootContent({
    kind: DICE_KIND,
    data: { sides, values },
    body: formatDiceFallbackBody(sides, values),
  });
}
