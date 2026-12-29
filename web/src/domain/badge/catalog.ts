/**
 * Built-in Halo Badge template catalog & symbol mapping (matching iOS `HaloBadgeCatalog.swift`).
 */
import type { BadgeMaterial, BadgeShape, BadgeTemplateArtwork } from './protocol';

export interface BadgeCatalogEntry {
  id: string;
  template: BadgeTemplateArtwork;
  suggestedName: string;
}

export const BADGE_SYMBOL_GLYPHS: Readonly<Record<string, string>> = {
  'star.fill': '★',
  'heart.fill': '♥',
  'bolt.fill': '⚡',
  'flame.fill': '🔥',
  'leaf.fill': '🍃',
  'crown.fill': '♛',
  'trophy.fill': '🏆',
  'moon.stars.fill': '🌙',
  'sun.max.fill': '☀',
  sparkles: '✨',
  'lightbulb.fill': '💡',
  'book.closed.fill': '📖',
  'music.note': '♪',
  'paintbrush.pointed.fill': '🖌',
  'camera.fill': '📷',
  'gamecontroller.fill': '🎮',
  'mountain.2.fill': '⛰',
  'hands.sparkles.fill': '🙌',
  'hand.wave.fill': '👋',
  'hand.thumbsup.fill': '👍',
  'person.2.fill': '👥',
  'globe.europe.africa.fill': '🌍',
  'graduationcap.fill': '🎓',
  'figure.run': '🏃',
  'cup.and.saucer.fill': '☕',
  'fork.knife': '🍴',
  'gift.fill': '🎁',
  rosette: '✿',
  'medal.fill': '🏅',
  'checkmark.seal.fill': '✓',
};

export const BADGE_SYMBOLS: readonly string[] = Object.keys(BADGE_SYMBOL_GLYPHS);

export function badgeSymbolGlyph(symbol: string, fallbackName = ''): string {
  return BADGE_SYMBOL_GLYPHS[symbol] ?? (fallbackName.trim().slice(0, 2).toUpperCase() || '★');
}

function entry(shape: BadgeShape, material: BadgeMaterial, symbol: string, suggestedName: string): BadgeCatalogEntry {
  return {
    id: `${shape}-${material}-${symbol}`,
    template: { shape, material, symbol },
    suggestedName,
  };
}

export const BADGE_CATALOG_ENTRIES: readonly BadgeCatalogEntry[] = [
  entry('medal', 'gold', 'moon.stars.fill', 'Night Owl'),
  entry('shield', 'silver', 'hands.sparkles.fill', 'Helping Hand'),
  entry('hexagon', 'enamel_sapphire', 'bolt.fill', 'Spark'),
  entry('rosette', 'enamel_ruby', 'heart.fill', 'Kindness'),
  entry('medal', 'silver', 'star.fill', 'Star'),
  entry('shield', 'gold', 'trophy.fill', 'Champion'),
  entry('medal', 'enamel_emerald', 'leaf.fill', 'Growth'),
  entry('rosette', 'gold', 'crown.fill', 'Founder'),
  entry('hexagon', 'bronze', 'flame.fill', 'On Fire'),
  entry('medal', 'bronze', 'book.closed.fill', 'Storyteller'),
  entry('hexagon', 'gold', 'lightbulb.fill', 'Bright Idea'),
  entry('medal', 'rose_gold', 'music.note', 'Good Vibes'),
  entry('rosette', 'enamel_amethyst', 'paintbrush.pointed.fill', 'Creator'),
  entry('shield', 'graphite', 'mountain.2.fill', 'Summit'),
  entry('medal', 'rose_gold', 'hand.wave.fill', 'Welcome'),
  entry('hexagon', 'enamel_amethyst', 'sparkles', 'Magic Moment'),
];

export const BADGE_PROBLEM_LABELS: Readonly<Record<string, string>> = {
  missing: 'Missing event',
  removed: 'Removed / redacted',
  waitingForKeys: 'Waiting for keys',
  unproven: 'Sender cannot be verified',
  changed: 'Anchor hash mismatch',
  malformed: 'Malformed record',
  unknownBadge: 'Unknown badge definition',
  archivedBadge: 'Badge is archived',
};
