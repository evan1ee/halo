import { describe, expect, it } from 'vitest';
import { formatDueDayLabel, isDueDayOverdue, parseDueDay } from '../interactive/dueDay';
import {
  CARD_ARTWORKS,
  CARD_TEMPLATES,
  cardCollectionGroup,
  countWaitingCards,
  resolveCardArtwork,
} from '../interactive/cardCatalog';
import {
  CUSTOM_EFFECT_STARTER_RECIPE,
  normalizeCustomEffectRecipe,
  randomCreatorId,
  randomHex32,
} from '../interactive/customEffect';
import { BADGE_CATALOG_ENTRIES, badgeSymbolGlyph } from '../badge/catalog';

describe('Milestone 2 interactive domain helpers', () => {
  it('validates Gregorian DueDay dates and formats relative labels', () => {
    expect(parseDueDay('2027-02-31')).toBeNull();
    expect(parseDueDay('2026-12-29')).toEqual({ year: 2026, month: 12, day: 29 });

    const now = new Date(2026, 11, 29, 12, 0, 0);
    expect(formatDueDayLabel('2026-12-29', { now })).toBe('Today');
    expect(formatDueDayLabel('2026-12-30', { now })).toBe('Tomorrow');
    expect(formatDueDayLabel('2026-12-28', { now, isDone: true })).toBe('Yesterday');
    expect(formatDueDayLabel('2026-12-28', { now, isDone: false })).toBe('Overdue: Yesterday');
    expect(isDueDayOverdue('2026-12-28', false, now)).toBe(true);
    expect(isDueDayOverdue('2026-12-28', true, now)).toBe(false);
  });

  it('provides 13 card templates (custom + 12 presets) and 10 artworks with safe fallback', () => {
    expect(CARD_TEMPLATES).toHaveLength(13);
    expect(CARD_ARTWORKS).toHaveLength(10);
    expect(resolveCardArtwork('unknown_art', 'service').id).toBe('ocean');
    expect(resolveCardArtwork('paper', 'gift').usesDarkText).toBe(true);
  });

  it('groups Halo Cards identically to iOS CardCollection', () => {
    const issued = { phase: 'issued' as const, issuer: '@a:s', recipient: '@b:s', expiresAt: 2000 };
    expect(cardCollectionGroup(issued, '@b:s', 1000)).toBe('waitingForMe');
    expect(cardCollectionGroup(issued, '@a:s', 1000)).toBe('waitingForOther');
    expect(cardCollectionGroup(issued, '@b:s', 3000)).toBe('expired');

    const accepted = { phase: 'accepted' as const, issuer: '@a:s', recipient: '@b:s' };
    expect(cardCollectionGroup(accepted, '@b:s', 1000)).toBe('ready');
    expect(countWaitingCards([issued, accepted], '@b:s', 1000)).toBe(1);
  });

  it('normalizes the iOS-compatible custom effect starter recipe', () => {
    const id = `custom.${randomHex32()}`;
    const res = normalizeCustomEffectRecipe({
      json: CUSTOM_EFFECT_STARTER_RECIPE,
      id,
      revision: 1,
      creatorId: randomCreatorId(),
    });
    expect(res.ok).toBe(true);
    if (res.ok) {
      expect(res.value.emoji).toBe('🤩');
      expect(res.value.name).toBe('My Halo Emoji');
      const parsed = JSON.parse(res.value.recipe) as Record<string, unknown>;
      expect(parsed.id).toBe(id);
    }
  });

  it('maps badge catalog entries and symbols to glyphs', () => {
    expect(BADGE_CATALOG_ENTRIES.length).toBeGreaterThanOrEqual(16);
    expect(badgeSymbolGlyph('trophy.fill')).toBe('🏆');
    expect(badgeSymbolGlyph('unknown.sym', 'Hero')).toBe('HE');
  });
});
