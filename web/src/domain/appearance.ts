/**
 * Global & per-room chat backgrounds and message bubble color themes
 * (matching iOS `HaloBubbleTheme` & `RoomBackground`).
 */

import { GRAPHICS, PALETTES, SCENES, type Graphic, type Palette, type Scene } from './backdropCatalogue';

export const GLOBAL_APPEARANCE_ROOM_ID = '__default__';

export interface BubbleThemePreset {
  id: string;
  label: string;
  ownLight: string;
  ownDark: string;
  otherLight: string;
  otherDark: string;
  /** Own messages are a solid colour that needs white text, not a tint under the normal ink. */
  solid?: boolean;
}

export const BUBBLE_THEMES: readonly BubbleThemePreset[] = [
  { id: 'halo', label: 'Paper Blue', ownLight: 'var(--halo-paper-own)', ownDark: 'var(--halo-paper-own)', otherLight: 'var(--halo-paper-over)', otherDark: 'var(--halo-paper-over)', solid: true },
  { id: 'ocean', label: 'Ocean', ownLight: '#d3e6ff', ownDark: '#1e3a60', otherLight: '#f0f4f9', otherDark: '#171d26' },
  { id: 'mint', label: 'Mint', ownLight: '#cfeedd', ownDark: '#18402f', otherLight: '#f0f5f2', otherDark: '#171f1b' },
  { id: 'rose', label: 'Rose', ownLight: '#ffdce5', ownDark: '#54283a', otherLight: '#f8f2f4', otherDark: '#221a1d' },
  { id: 'honey', label: 'Honey', ownLight: '#ffe8ba', ownDark: '#4a3814', otherLight: '#f7f4ec', otherDark: '#211d16' },
  { id: 'slate', label: 'Slate', ownLight: '#dae1eb', ownDark: '#333c4a', otherLight: '#f3f4f6', otherDark: '#191c21' },
  { id: 'dusk', label: 'Dusk', ownLight: '#e2dbff', ownDark: '#3a3066', otherLight: '#ffeedf', otherDark: '#35261b' },
  { id: 'garden', label: 'Garden', ownLight: '#d5efd3', ownDark: '#1f4026', otherLight: '#fff3d3', otherDark: '#352c16' },
  { id: 'sorbet', label: 'Sorbet', ownLight: '#ffdbe7', ownDark: '#552a3e', otherLight: '#e1efff', otherDark: '#1b2a40' },
];

/** What the web offered before it had the Apple apps' backgrounds and message colours, and the nearest one to each. */
const FORMER_SCENES: Record<string, string> = {
  mist: 'graphite',
  sunset: 'terracotta',
  peach: 'dawn',
  arctic: 'lagoon',
  sakura: 'blossom',
  cosmos: 'starlight',
};
const FORMER_BUBBLE_THEMES: Record<string, string> = { emerald: 'mint', amber: 'honey' };

export type Intensity = 'subtle' | 'balanced' | 'vivid';
export type DarkStyle = 'oledInk' | 'tintedCanvas';

export interface BackgroundConfig {
  kind: 'plain' | 'scene' | 'graphic' | 'photo';
  name?: string;
  /** A scene's drawing over its colours; on unless it was turned off. */
  showsPattern?: boolean;
  palette?: string;
  intensity?: Intensity;
  darkStyle?: DarkStyle;
  photoDataUrl?: string;
  blur?: number;
  dim?: number;
  autoDimInDarkMode?: boolean;
}

export const PHOTO_BLUR_MAX = 24;
export const PHOTO_DIM_MAX = 0.65;
export const PHOTO_DIM_DEFAULT = 0.12;
const PHOTO_DARK_DIM = 0.34;

const SCENE_INK_OPACITY = { light: 0.06, dark: 0.08 };
const INK_OPACITY: Record<Intensity, { light: number; tinted: number; glow: number; boost: number }> = {
  subtle: { light: 0.16, tinted: 0.2, glow: 0.28, boost: 0.78 },
  balanced: { light: 0.27, tinted: 0.32, glow: 0.44, boost: 1 },
  vivid: { light: 0.4, tinted: 0.46, glow: 0.62, boost: 1.12 },
};
/** What the luminous dark style is drawn on. */
const GLOW_CANVAS = '#0b0e14';

export interface Mesh {
  colors: readonly [string, string, string, string];
  center: readonly [number, number];
}

/** A repeating drawing: `art` names the file, and it is painted in `ink`, which can be a mesh of its own. */
export interface Tile {
  art: string;
  ink: string | Mesh;
  opacity: number;
}

export type BackgroundStyleSpec =
  | { kind: 'plain' }
  | { kind: 'scene' | 'graphic'; canvas: string | Mesh; tile: Tile | null }
  | { kind: 'graphic'; picture: string; dark: boolean; boost: number }
  | { kind: 'photo'; dataUrl: string; blurPx: number; veil: number };

export type BackdropKind = BackgroundStyleSpec['kind'];

export function resolveBubbleTheme(id: string | undefined): BubbleThemePreset {
  const current = (id && FORMER_BUBBLE_THEMES[id]) ?? id;
  return BUBBLE_THEMES.find((t) => t.id === current) ?? BUBBLE_THEMES[0]!;
}

export function findScene(id: string | undefined): Scene | undefined {
  const current = (id && FORMER_SCENES[id]) ?? id;
  return SCENES.find((s) => s.id === current);
}

export function findGraphic(id: string | undefined): Graphic | undefined {
  return GRAPHICS.find((g) => g.id === id);
}

export function findPalette(id: string | undefined, graphic: Graphic): Palette {
  return PALETTES.find((p) => p.id === id) ?? PALETTES.find((p) => p.id === graphic.palette)!;
}

/** The background's name as its picker shows it. */
export function backgroundLabel(background: BackgroundConfig): string {
  if (background.kind === 'photo') return 'Your photo';
  const drawn = background.kind === 'scene' ? findScene(background.name) : background.kind === 'graphic' ? findGraphic(background.name) : undefined;
  return drawn?.label ?? 'Plain';
}

function clamp(value: number, min: number, max: number): number {
  if (!Number.isFinite(value)) return min;
  return Math.max(min, Math.min(max, value));
}

export function resolveBackgroundStyle(background: BackgroundConfig | undefined, isDark: boolean): BackgroundStyleSpec {
  if (background?.kind === 'scene') {
    const scene = findScene(background.name);
    if (!scene) return { kind: 'plain' };
    const { colors, ink } = isDark ? scene.dark : scene.light;
    const opacity = isDark ? SCENE_INK_OPACITY.dark : SCENE_INK_OPACITY.light;
    return {
      kind: 'scene',
      canvas: { colors, center: scene.center },
      tile: background.showsPattern === false ? null : { art: `scene-${scene.id}`, ink, opacity },
    };
  }
  if (background?.kind === 'graphic') {
    const graphic = findGraphic(background.name);
    if (!graphic) return { kind: 'plain' };
    const strength = INK_OPACITY[background.intensity ?? 'balanced'] ?? INK_OPACITY.balanced;
    if (!graphic.tiled) return { kind: 'graphic', picture: graphic.id, dark: isDark, boost: strength.boost };
    const palette = findPalette(background.palette, graphic);
    const mesh = (colors: Mesh['colors']): Mesh => ({ colors, center: [0.5, 0.5] });
    if (!isDark) return { kind: 'graphic', canvas: mesh(palette.light), tile: { art: graphic.id, ink: palette.ink, opacity: strength.light } };
    if (background.darkStyle === 'tintedCanvas') {
      return { kind: 'graphic', canvas: mesh(palette.dark), tile: { art: graphic.id, ink: palette.glow[0], opacity: strength.tinted } };
    }
    return { kind: 'graphic', canvas: GLOW_CANVAS, tile: { art: `${graphic.id}-dark`, ink: mesh(palette.glow), opacity: strength.glow } };
  }
  if (background?.kind === 'photo' && background.photoDataUrl?.startsWith('data:image/')) {
    const dim = clamp(background.dim ?? PHOTO_DIM_DEFAULT, 0, PHOTO_DIM_MAX);
    return {
      kind: 'photo',
      dataUrl: background.photoDataUrl,
      blurPx: clamp(background.blur ?? 0, 0, PHOTO_BLUR_MAX),
      veil: isDark && (background.autoDimInDarkMode ?? true) ? Math.max(dim, PHOTO_DARK_DIM) : dim,
    };
  }
  return { kind: 'plain' };
}
