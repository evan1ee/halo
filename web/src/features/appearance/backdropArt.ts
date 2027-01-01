import type { Mesh } from '@/domain/appearance';

const files = import.meta.glob<string>('./art/*.svg', { eager: true, query: '?url', import: 'default' });

export function artUrl(name: string): string | undefined {
  return files[`./art/${name}.svg`];
}

/** How far each drawing goes before it repeats; the doodles of the wallpapers are 240 points square. */
const TILE_SIZES: Record<string, readonly [number, number]> = {
  'scene-dawn': [220, 220],
  'scene-lagoon': [240, 140],
  'scene-meadow': [180, 180],
  'scene-lavender': [220, 220],
  'scene-sand': [260, 150],
  'scene-blossom': [180, 360],
  'scene-graphite': [64, 64],
  'scene-starlight': [200, 400],
  'scene-paper': [96, 96],
  'scene-aurora': [260, 200],
  'scene-doodle': [192, 192],
  'scene-terracotta': [200, 160],
};

export function tileSize(name: string): readonly [number, number] {
  return TILE_SIZES[name] ?? [240, 240];
}

/** The mesh is this many pixels square and stretched by the browser, which smooths it. */
export const MESH_PIXELS = 64;

function channels(hex: string): [number, number, number] {
  const value = Number.parseInt(hex.slice(1), 16);
  return [(value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff];
}

/** RGBA pixels of a 3×3 colour mesh with a movable middle, laid out as in the Apple apps. */
export function meshPixels({ colors, center }: Mesh): Uint8ClampedArray<ArrayBuffer> {
  const [c0, c1, c2, c3] = colors.map(channels) as [number, number, number][] as [
    [number, number, number],
    [number, number, number],
    [number, number, number],
    [number, number, number],
  ];
  const grid = [
    [c0, c3, c3],
    [c2, c1, c1],
    [c2, c2, c1],
  ] as const;
  const at = (position: number, middle: number): [0 | 1, number] => {
    const cell = position < middle ? 0 : 1;
    const t = cell === 0 ? position / middle : (position - middle) / (1 - middle);
    return [cell, t * t * (3 - 2 * t)];
  };
  const pixels = new Uint8ClampedArray(MESH_PIXELS * MESH_PIXELS * 4);
  for (let y = 0; y < MESH_PIXELS; y++) {
    const [row, v] = at(y / (MESH_PIXELS - 1), center[1]);
    for (let x = 0; x < MESH_PIXELS; x++) {
      const [column, u] = at(x / (MESH_PIXELS - 1), center[0]);
      const offset = (y * MESH_PIXELS + x) * 4;
      for (let channel = 0; channel < 3; channel++) {
        const top = grid[row]![column]![channel]! * (1 - u) + grid[row]![column + 1]![channel]! * u;
        const bottom = grid[row + 1]![column]![channel]! * (1 - u) + grid[row + 1]![column + 1]![channel]! * u;
        pixels[offset + channel] = top * (1 - v) + bottom * v;
      }
      pixels[offset + 3] = 255;
    }
  }
  return pixels;
}
