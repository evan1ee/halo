import { readdirSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { BUBBLE_THEMES, findScene, resolveBackgroundStyle, resolveBubbleTheme } from '../appearance';
import { GRAPHICS, PALETTES, SCENES } from '../backdropCatalogue';

const APPLE = resolve(process.cwd(), '../ios/Packages/HaloApple/Sources/HaloDesignSystem');
const source = (path: string) => readFileSync(resolve(APPLE, path), 'utf8');
const hexes = (text: string) => [...text.matchAll(/0x([0-9A-F]{6})/g)].map((m) => `#${m[1]!.toLowerCase()}`);

/** `case (.name, dark): …` lines of a Swift switch, as `name dark|light` → colours. */
function pairs(text: string): Map<string, string[]> {
  return new Map([...text.matchAll(/case \(\.(\w+), (true|false)\): (.+)/g)].map((m) => [`${m[1]} ${m[2] === 'true' ? 'dark' : 'light'}`, hexes(m[3]!)]));
}

/** `case .name: …` lines of one Swift function. */
function byName(text: string, start: string): Map<string, string[]> {
  const body = text.slice(text.indexOf(start), text.indexOf('\n    }\n', text.indexOf(start)));
  return new Map([...body.matchAll(/case \.(\w+): (.+)/g)].map((m) => [m[1]!, hexes(m[2]!)]));
}

describe('the backgrounds are the Apple apps’ own', () => {
  it('has the same scenes in the same colors', () => {
    const swift = source('Components/RoomBackdrop.swift');
    const [colors, inks] = swift.split('public func patternInk') as [string, string];
    expect(new Map(SCENES.flatMap((s) => [[`${s.id} light`, [...s.light.colors]], [`${s.id} dark`, [...s.dark.colors]]]))).toEqual(pairs(colors));
    expect(new Map(SCENES.flatMap((s) => [[`${s.id} light`, [s.light.ink]], [`${s.id} dark`, [s.dark.ink]]]))).toEqual(pairs(inks));
  });

  it('has the same wallpapers and palettes', () => {
    const swift = source('Components/RoomBackdropGraphics.swift');
    const ids = swift.match(/case (everyday, .+)/)![1]!.split(', ');
    expect(GRAPHICS.map((g) => g.id)).toEqual(ids);
    expect(new Map(PALETTES.map((p) => [p.id, [...p.light]]))).toEqual(byName(swift, 'func lightColors'));
    expect(new Map(PALETTES.map((p) => [p.id, [...p.dark]]))).toEqual(byName(swift, 'func darkCanvasColors'));
    expect(new Map(PALETTES.map((p) => [p.id, [...p.glow]]))).toEqual(byName(swift, 'func oledInkColors'));
    expect(new Map(PALETTES.map((p) => [p.id, [p.ink]]))).toEqual(byName(swift, 'func lightInk'));
  });

  it('has the same message colors', () => {
    const ours = BUBBLE_THEMES.filter((t) => t.id !== 'halo').flatMap((t) => [
      [`${t.id} light`, [t.ownLight, t.otherLight]] as const,
      [`${t.id} dark`, [t.ownDark, t.otherDark]] as const,
    ]);
    expect(new Map(ours)).toEqual(pairs(source('Tokens/HaloBubbleTheme.swift')));
  });

  it('has a drawing for every pattern', () => {
    const files = readdirSync(resolve(process.cwd(), 'src/features/appearance/art'));
    for (const isDark of [false, true]) {
      const specs = [
        ...SCENES.map((s) => resolveBackgroundStyle({ kind: 'scene', name: s.id }, isDark)),
        ...GRAPHICS.filter((g) => g.tiled).map((g) => resolveBackgroundStyle({ kind: 'graphic', name: g.id }, isDark)),
      ];
      for (const spec of specs) expect(files).toContain(`${'tile' in spec ? spec.tile?.art : ''}.svg`);
    }
  });
});

describe('text on a scene', () => {
  const channels = (hex: string) => [1, 3, 5].map((i) => Number.parseInt(hex.slice(i, i + 2), 16));
  const luminance = (rgb: number[]) => {
    const [r, g, b] = rgb.map((c) => (c / 255 <= 0.04045 ? c / 255 / 12.92 : ((c / 255 + 0.055) / 1.055) ** 2.4)) as [number, number, number];
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const contrast = (a: number[], b: number[]) => {
    const [light, dark] = [luminance(a), luminance(b)].sort((x, y) => y - x) as [number, number];
    return (light + 0.05) / (dark + 0.05);
  };
  const secondary = [...readFileSync(resolve(process.cwd(), 'src/styles/tokens.css'), 'utf8').matchAll(/--halo-text-secondary: (#\w{6})/g)].map((m) => m[1]!);

  it.each([
    ['light', false, secondary[0]!],
    ['dark', true, secondary[1]!],
  ])('times and names stay readable without a surface of their own (%s)', (_, isDark, text) => {
    for (const scene of SCENES) {
      const spec = resolveBackgroundStyle({ kind: 'scene', name: scene.id }, isDark);
      if (!('tile' in spec) || !spec.tile || typeof spec.tile.ink !== 'string' || typeof spec.canvas === 'string') throw new Error(scene.id);
      const { opacity } = spec.tile;
      const ink = channels(spec.tile.ink);
      for (const color of spec.canvas.colors) {
        const inked = channels(color).map((c, i) => c * (1 - opacity) + ink[i]! * opacity);
        expect(contrast(channels(text), inked), `${scene.id} ${color}`).toBeGreaterThanOrEqual(4.5);
      }
    }
  });
});

describe('resolveBackgroundStyle', () => {
  const photo = { kind: 'photo', photoDataUrl: 'data:image/png;base64,AAA' } as const;

  it('is plain without a choice, or with one it can’t draw', () => {
    expect(resolveBackgroundStyle(undefined, false)).toEqual({ kind: 'plain' });
    expect(resolveBackgroundStyle({ kind: 'plain' }, true)).toEqual({ kind: 'plain' });
    expect(resolveBackgroundStyle({ kind: 'graphic', name: 'gone' }, false)).toEqual({ kind: 'plain' });
    expect(resolveBackgroundStyle({ kind: 'photo', photoDataUrl: 'https://evil.example/bg.png' }, false)).toEqual({ kind: 'plain' });
  });

  it('keeps a background and message color chosen before the catalogue was shared', () => {
    for (const id of ['mist', 'sunset', 'peach', 'arctic', 'sakura', 'cosmos']) {
      expect(findScene(id), id).toBeDefined();
      expect(resolveBackgroundStyle({ kind: 'scene', name: id }, false).kind).toBe('scene');
    }
    expect(resolveBubbleTheme('emerald').id).toBe('mint');
    expect(resolveBubbleTheme('amber').id).toBe('honey');
  });

  it('leaves the drawing out when a scene’s pattern is off', () => {
    expect(resolveBackgroundStyle({ kind: 'scene', name: 'dawn', showsPattern: false }, false)).toMatchObject({ kind: 'scene', tile: null });
  });

  it('draws a wallpaper in the chosen palette and strength', () => {
    const azure = PALETTES.find((p) => p.id === 'azure')!;
    expect(resolveBackgroundStyle({ kind: 'graphic', name: 'pets', palette: 'azure', intensity: 'vivid' }, false)).toMatchObject({
      canvas: { colors: azure.light },
      tile: { art: 'pets', ink: azure.ink, opacity: 0.4 },
    });
    expect(resolveBackgroundStyle({ kind: 'graphic', name: 'pets', palette: 'azure' }, true)).toMatchObject({
      canvas: '#0b0e14',
      tile: { art: 'pets-dark', ink: { colors: azure.glow }, opacity: 0.44 },
    });
    expect(resolveBackgroundStyle({ kind: 'graphic', name: 'pets', palette: 'azure', darkStyle: 'tintedCanvas' }, true)).toMatchObject({
      canvas: { colors: azure.dark },
      tile: { art: 'pets', ink: azure.glow[0], opacity: 0.32 },
    });
  });

  it('limits a photo’s blur and veil, and veils it more in dark mode unless told not to', () => {
    expect(resolveBackgroundStyle({ ...photo, blur: 99, dim: 0.9 }, false)).toMatchObject({ blurPx: 24, veil: 0.65 });
    expect(resolveBackgroundStyle(photo, false)).toMatchObject({ blurPx: 0, veil: 0.12 });
    expect(resolveBackgroundStyle(photo, true)).toMatchObject({ veil: 0.34 });
    expect(resolveBackgroundStyle({ ...photo, dim: 0.5 }, true)).toMatchObject({ veil: 0.5 });
    expect(resolveBackgroundStyle({ ...photo, autoDimInDarkMode: false }, true)).toMatchObject({ veil: 0.12 });
  });
});
