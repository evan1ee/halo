/**
 * The chat backgrounds of the Apple apps (`RoomBackdrop.swift`, `RoomBackdropGraphics.swift`), same ids, names and colours.
 * `backdropCatalogue.test.ts` compares the two. Ids are what a person's choice is stored as: never rename one.
 */

type FourColors = readonly [string, string, string, string];

export type SceneCategory = 'atmosphere' | 'textured' | 'illustrated';

export interface Scene {
  id: string;
  label: string;
  category: SceneCategory;
  /** The message colours that suit it. */
  pairsWith: string;
  /** Where the middle of the colour mesh sits, in parts of the width and height. */
  center: readonly [number, number];
  light: { colors: FourColors; ink: string };
  dark: { colors: FourColors; ink: string };
}

export interface Palette {
  id: string;
  label: string;
  /** The line colour in light mode. */
  ink: string;
  light: FourColors;
  dark: FourColors;
  /** The line colours on black, for the luminous dark style. */
  glow: FourColors;
}

export interface Graphic {
  id: string;
  label: string;
  family: 'doodle' | 'scenic';
  /** A repeating drawing, which can take any palette; the others are one picture with colours of its own. */
  tiled: boolean;
  palette: string;
  pairsWith: string;
}

export const SCENES: readonly Scene[] = [
  { id: 'dawn', label: 'Dawn', category: 'atmosphere', pairsWith: 'rose', center: [0.64, 0.36],
    light: { colors: ['#ffe6d8', '#ffe2ec', '#e4e8ff', '#fff2df'], ink: '#8a4e3b' },
    dark: { colors: ['#341f2b', '#251d3a', '#151b34', '#382324'], ink: '#f5d1c4' } },
  { id: 'lagoon', label: 'Lagoon', category: 'atmosphere', pairsWith: 'ocean', center: [0.42, 0.56],
    light: { colors: ['#d6f3f6', '#d5ecfc', '#e0e9ff', '#d9f5ee'], ink: '#1f6a78' },
    dark: { colors: ['#0b2b33', '#0e243b', '#121c36', '#0d2e2e'], ink: '#a8e2ea' } },
  { id: 'meadow', label: 'Meadow', category: 'textured', pairsWith: 'mint', center: [0.44, 0.54],
    light: { colors: ['#e7f4d8', '#d9f1e0', '#d6efea', '#eef6e1'], ink: '#3d6e48' },
    dark: { colors: ['#1e2b17', '#142b20', '#0f2729', '#222e1e'], ink: '#b8e0c0' } },
  { id: 'lavender', label: 'Lavender', category: 'textured', pairsWith: 'dusk', center: [0.58, 0.42],
    light: { colors: ['#efe5ff', '#e6e4ff', '#dfeaff', '#f6ebff'], ink: '#5e4b9a' },
    dark: { colors: ['#2a1e40', '#212040', '#17213b', '#301e3d'], ink: '#d0c2f7' } },
  { id: 'sand', label: 'Sand', category: 'textured', pairsWith: 'honey', center: [0.56, 0.48],
    light: { colors: ['#faf0dd', '#f7e9d3', '#f6e4d8', '#fcf5e8'], ink: '#87633e' },
    dark: { colors: ['#2e2518', '#302219', '#2c1e1b', '#272118'], ink: '#e3caa6' } },
  { id: 'blossom', label: 'Blossom', category: 'illustrated', pairsWith: 'sorbet', center: [0.60, 0.38],
    light: { colors: ['#ffe7f0', '#fde2ef', '#f3e4fa', '#fff0f5'], ink: '#9e4b6e' },
    dark: { colors: ['#361c2b', '#301b33', '#241c38', '#382028'], ink: '#f4c2d7' } },
  { id: 'graphite', label: 'Graphite', category: 'textured', pairsWith: 'slate', center: [0.38, 0.44],
    light: { colors: ['#eceef2', '#e4e7ee', '#e3e7ee', '#f1f3f6'], ink: '#4e586b' },
    dark: { colors: ['#24272e', '#1c1f26', '#16181e', '#282c34'], ink: '#c7cedb' } },
  { id: 'starlight', label: 'Starlight', category: 'illustrated', pairsWith: 'halo', center: [0.62, 0.34],
    light: { colors: ['#e1e8fc', '#e2e3fa', '#ece5f9', '#dae8fa'], ink: '#44559a' },
    dark: { colors: ['#0d132b', '#131433', '#1f1638', '#0b172e'], ink: '#c3d1f7' } },
  { id: 'paper', label: 'Warm paper', category: 'textured', pairsWith: 'slate', center: [0.46, 0.42],
    light: { colors: ['#f7f4ed', '#f2eee4', '#f5f1e9', '#faf7f1'], ink: '#7a705c' },
    dark: { colors: ['#1e1d1b', '#191816', '#1c1b19', '#22201d'], ink: '#d8d1c2' } },
  { id: 'aurora', label: 'Aurora', category: 'atmosphere', pairsWith: 'mint', center: [0.36, 0.38],
    light: { colors: ['#daf5ec', '#dcf0fd', '#eae6ff', '#e2f7e9'], ink: '#296e67' },
    dark: { colors: ['#0c292a', '#102038', '#22183b', '#0d2b22'], ink: '#ade5d8' } },
  { id: 'doodle', label: 'Halo doodles', category: 'illustrated', pairsWith: 'halo', center: [0.46, 0.52],
    light: { colors: ['#ecf0f6', '#e7ecf5', '#eef0f7', '#e9eef4'], ink: '#4f607a' },
    dark: { colors: ['#161a24', '#141926', '#191826', '#151d26'], ink: '#bfc9dc' } },
  { id: 'terracotta', label: 'Terracotta', category: 'atmosphere', pairsWith: 'honey', center: [0.60, 0.44],
    light: { colors: ['#fce5d8', '#fadfd8', '#f8e6df', '#fdece0'], ink: '#96503c' },
    dark: { colors: ['#331e18', '#361c20', '#2b1b1b', '#2e2017'], ink: '#ebc1b2' } },
];

export const PALETTES: readonly Palette[] = [
  { id: 'meadow', label: 'Meadow sage', ink: '#285e45',
    light: ['#c6e4b4', '#94cfb1', '#e7e9ae', '#8dc6b8'],
    dark: ['#112822', '#17362c', '#1d3320', '#0f2629'],
    glow: ['#5ee6a0', '#7ee081', '#c8ec72', '#42d4c0'] },
  { id: 'iris', label: 'Twilight iris', ink: '#363278',
    light: ['#b7c8f5', '#c7b8f0', '#9ec4ec', '#dbc2f5'],
    dark: ['#13183a', '#231a44', '#10243c', '#2e1b47'],
    glow: ['#7aa8ff', '#b28cff', '#5fd0ff', '#e28bff'] },
  { id: 'cafe', label: 'Warm café', ink: '#6b4223',
    light: ['#f5deb8', '#efc6aa', '#e5cba5', '#f7e2c6'],
    dark: ['#2d2016', '#3a2319', '#2a1d16', '#33261a'],
    glow: ['#f7b977', '#f28b6d', '#e8d08b', '#fca280'] },
  { id: 'eucalyptus', label: 'Botanical mist', ink: '#27523a',
    light: ['#cbe4be', '#a8d8c2', '#d8e7bc', '#98cebe'],
    dark: ['#11241b', '#183327', '#1e3021', '#0e2925'],
    glow: ['#7ce08a', '#56d6b0', '#c4e878', '#48c9c0'] },
  { id: 'azure', label: 'Coastal azure', ink: '#174e78',
    light: ['#a8dcf2', '#8fc4ee', '#bce6e0', '#cfe1f7'],
    dark: ['#0b2235', '#0e2e47', '#0d2d31', '#14203c'],
    glow: ['#4ad2ff', '#5b9eff', '#4de5ce', '#85b6ff'] },
  { id: 'sakura', label: 'Sakura blush', ink: '#7a3050',
    light: ['#f8cbd9', '#fad4c3', '#e6c5f2', '#fde0e6'],
    dark: ['#331624', '#3d1d24', '#261838', '#30172c'],
    glow: ['#ff8eb4', '#ffb394', '#d19cff', '#ff99ce'] },
  { id: 'sunset', label: 'Sunset coral', ink: '#7d352b',
    light: ['#fbc8ae', '#f5b5c8', '#fde0b2', '#e5bcf0'],
    dark: ['#361b1a', '#3b192b', '#332215', '#271936'],
    glow: ['#ff9466', '#ff78a8', '#ffcf6e', '#c48cff'] },
  { id: 'slate', label: 'Nordic slate', ink: '#36455e',
    light: ['#ccd5e3', '#bfcbd9', '#d6dce6', '#c2d1dc'],
    dark: ['#141821', '#1b2230', '#161c24', '#1e2433'],
    glow: ['#89a9d9', '#6bc2d9', '#b2a8e8', '#98c4ba'] },
];

export const GRAPHICS: readonly Graphic[] = [
  { id: 'everyday', label: 'Everyday chat', family: 'doodle', tiled: true, palette: 'meadow', pairsWith: 'mint' },
  { id: 'cosmos', label: 'Cosmos', family: 'doodle', tiled: true, palette: 'iris', pairsWith: 'halo' },
  { id: 'cafe', label: 'Cozy café', family: 'doodle', tiled: true, palette: 'cafe', pairsWith: 'honey' },
  { id: 'botanical', label: 'Botanical garden', family: 'doodle', tiled: true, palette: 'eucalyptus', pairsWith: 'garden' },
  { id: 'voyage', label: 'Coastal voyage', family: 'doodle', tiled: true, palette: 'azure', pairsWith: 'ocean' },
  { id: 'pets', label: 'Cats & paws', family: 'doodle', tiled: true, palette: 'sakura', pairsWith: 'rose' },
  { id: 'seigaiha', label: 'Artisan waves', family: 'scenic', tiled: true, palette: 'azure', pairsWith: 'ocean' },
  { id: 'peaks', label: 'Misty peaks', family: 'scenic', tiled: false, palette: 'sunset', pairsWith: 'slate' },
  { id: 'lanterns', label: 'Lantern dusk', family: 'scenic', tiled: false, palette: 'iris', pairsWith: 'dusk' },
  { id: 'editorial', label: 'Editorial arches', family: 'scenic', tiled: false, palette: 'cafe', pairsWith: 'honey' },
];
