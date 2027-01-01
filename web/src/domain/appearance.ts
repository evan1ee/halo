/**
 * Global & per-room chat backgrounds and message bubble color themes
 * (matching iOS `HaloBubbleTheme` & `RoomBackground`).
 */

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
  { id: 'ocean', label: 'Ocean', ownLight: 'rgba(0, 122, 255, 0.14)', ownDark: 'rgba(10, 132, 255, 0.28)', otherLight: '#f0f5fa', otherDark: '#131b24' },
  { id: 'emerald', label: 'Emerald', ownLight: 'rgba(35, 122, 53, 0.15)', ownDark: 'rgba(81, 207, 102, 0.24)', otherLight: '#f1f6f2', otherDark: '#141c16' },
  { id: 'rose', label: 'Rose', ownLight: 'rgba(214, 51, 108, 0.14)', ownDark: 'rgba(240, 101, 149, 0.26)', otherLight: '#f8f1f4', otherDark: '#1f161b' },
  { id: 'amber', label: 'Amber', ownLight: 'rgba(217, 119, 6, 0.15)', ownDark: 'rgba(251, 191, 36, 0.24)', otherLight: '#f8f4ed', otherDark: '#1e1a12' },
  { id: 'slate', label: 'Graphite', ownLight: 'rgba(71, 85, 105, 0.15)', ownDark: 'rgba(148, 163, 184, 0.24)', otherLight: '#f1f5f9', otherDark: '#181c22' },
];

export const SCENE_BACKGROUNDS: ReadonlyArray<{ id: string; label: string; lightCss: string; darkCss: string }> = [
  { id: 'dawn', label: 'Dawn', lightCss: 'linear-gradient(160deg, #fff1eb 0%, #ace0f9 100%)', darkCss: 'linear-gradient(160deg, #2b1d2e 0%, #102536 100%)' },
  { id: 'aurora', label: 'Aurora', lightCss: 'linear-gradient(160deg, #d4fc79 0%, #96e6a1 50%, #a8edea 100%)', darkCss: 'linear-gradient(160deg, #0d2b2b 0%, #12213d 60%, #2a1842 100%)' },
  { id: 'mist', label: 'Mist', lightCss: 'linear-gradient(180deg, #f3f4f6 0%, #e5e7eb 100%)', darkCss: 'linear-gradient(180deg, #111318 0%, #1c1f26 100%)' },
  { id: 'sunset', label: 'Sunset', lightCss: 'linear-gradient(160deg, #fde68a 0%, #fca5a5 50%, #ddd6fe 100%)', darkCss: 'linear-gradient(160deg, #3b1d14 0%, #3a1728 50%, #1d1438 100%)' },
  { id: 'lagoon', label: 'Lagoon', lightCss: 'linear-gradient(160deg, #e0f2fe 0%, #bae6fd 50%, #ccfbf1 100%)', darkCss: 'linear-gradient(160deg, #082f49 0%, #115e59 100%)' },
  { id: 'meadow', label: 'Meadow', lightCss: 'linear-gradient(160deg, #ecfccb 0%, #d1fae5 100%)', darkCss: 'linear-gradient(160deg, #1a2e05 0%, #064e3b 100%)' },
  { id: 'lavender', label: 'Lavender', lightCss: 'linear-gradient(160deg, #f3e8ff 0%, #e0e7ff 100%)', darkCss: 'linear-gradient(160deg, #2e1065 0%, #1e1b4b 100%)' },
  { id: 'peach', label: 'Peach', lightCss: 'linear-gradient(160deg, #ffedd5 0%, #ffe4e6 100%)', darkCss: 'linear-gradient(160deg, #431407 0%, #4c0519 100%)' },
  { id: 'arctic', label: 'Arctic', lightCss: 'linear-gradient(160deg, #f8fafc 0%, #dbeafe 100%)', darkCss: 'linear-gradient(160deg, #0f172a 0%, #1e3a5f 100%)' },
  { id: 'sand', label: 'Sand', lightCss: 'linear-gradient(160deg, #fef9c3 0%, #fde68a 100%)', darkCss: 'linear-gradient(160deg, #292524 0%, #422006 100%)' },
  { id: 'sakura', label: 'Sakura', lightCss: 'linear-gradient(160deg, #fce7f3 0%, #fff1f2 100%)', darkCss: 'linear-gradient(160deg, #3b0764 0%, #500724 100%)' },
  { id: 'cosmos', label: 'Cosmos', lightCss: 'linear-gradient(160deg, #e0e7ff 0%, #f5d0fe 100%)', darkCss: 'linear-gradient(160deg, #090d24 0%, #2b0f4c 100%)' },
];

export interface BackgroundConfig {
  kind: 'plain' | 'scene' | 'graphic' | 'photo';
  name?: string;
  photoDataUrl?: string;
  blur?: number;
  dim?: number;
  autoDimInDarkMode?: boolean;
}

export type BackgroundStyleSpec =
  | { kind: 'plain' }
  | { kind: 'scene'; css: string }
  | { kind: 'photo'; dataUrl: string; blurPx: number; dimOpacity: number };

export function resolveBubbleTheme(id: string | undefined): BubbleThemePreset {
  return BUBBLE_THEMES.find((t) => t.id === id) ?? BUBBLE_THEMES[0]!;
}

export function resolveSceneCss(id: string | undefined, isDark: boolean): string | undefined {
  const scene = SCENE_BACKGROUNDS.find((s) => s.id === id);
  return scene ? (isDark ? scene.darkCss : scene.lightCss) : undefined;
}

function clamp(value: number, min: number, max: number): number {
  if (!Number.isFinite(value)) return min;
  return Math.max(min, Math.min(max, value));
}

export function resolveBackgroundStyle(
  background: BackgroundConfig | undefined,
  isDark: boolean,
): BackgroundStyleSpec {
  if (!background || background.kind === 'plain') return { kind: 'plain' };
  if (background.kind === 'scene') {
    const css = resolveSceneCss(background.name, isDark);
    return css ? { kind: 'scene', css } : { kind: 'plain' };
  }
  if (background.kind === 'photo' && background.photoDataUrl?.startsWith('data:image/')) {
    const blurPx = clamp(background.blur ?? 0, 0, 16);
    const baseDim = clamp(background.dim ?? 0, 0, 0.8);
    const dimOpacity = clamp(baseDim + (background.autoDimInDarkMode && isDark ? 0.2 : 0), 0, 0.8);
    return { kind: 'photo', dataUrl: background.photoDataUrl, blurPx, dimOpacity };
  }
  return { kind: 'plain' };
}
