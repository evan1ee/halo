import { describe, expect, it } from 'vitest';
import {
  canonicalStatusEmoji,
  formatStatusExpiryText,
  parseEmojiStatus,
  parseStatusExpiryText,
  shownStatusEmoji,
  STATUS_EMOJI_CATEGORIES,
  statusExpiryForPreset,
} from '../emojiStatus';
import { BUBBLE_THEMES, resolveBubbleTheme, resolveSceneCss, SCENE_BACKGROUNDS } from '../appearance';

describe('Milestone 6 MSC4426 mood status & appearance helpers', () => {
  it('contains exact 48 curated emoji across 6 categories and ignores U+FE0F variation selector', () => {
    expect(STATUS_EMOJI_CATEGORIES).toHaveLength(6);
    const total = STATUS_EMOJI_CATEGORIES.reduce((s, c) => s + c.emoji.length, 0);
    expect(total).toBe(48);
    expect(canonicalStatusEmoji('🏋')).toBe('🏋️');
    expect(canonicalStatusEmoji('🦄')).toBeNull();
  });

  it('round-trips UTC expiry text and hides expired statuses', () => {
    const baseMs = Date.UTC(2026, 11, 29, 12, 0, 10);
    const text = formatStatusExpiryText(baseMs);
    expect(text).toBe('Until 2026-12-29 12:01 UTC');
    expect(parseStatusExpiryText(text)).toBe(Date.UTC(2026, 11, 29, 12, 1, 0));
    expect(parseStatusExpiryText('garbage text')).toBeNull();

    const status = parseEmojiStatus('💻', text)!;
    expect(shownStatusEmoji(status, Date.UTC(2026, 11, 29, 12, 0, 0))).toBe('💻');
    expect(shownStatusEmoji(status, Date.UTC(2026, 11, 29, 12, 2, 0))).toBeNull();

    const presetEnd = statusExpiryForPreset('30m', new Date(Date.UTC(2026, 11, 29, 12, 0, 0)));
    expect(presetEnd).toBe(Date.UTC(2026, 11, 29, 12, 30, 0));
  });

  it('resolves bubble color themes and 12 scene backgrounds safely', () => {
    expect(BUBBLE_THEMES.length).toBeGreaterThanOrEqual(6);
    expect(SCENE_BACKGROUNDS).toHaveLength(12);
    expect(resolveBubbleTheme('unknown').id).toBe('halo');
    expect(resolveSceneCss('dawn', false)).toContain('linear-gradient');
    expect(resolveSceneCss('missing', true)).toBeUndefined();
  });
});
