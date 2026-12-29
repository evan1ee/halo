import { describe, expect, it } from 'vitest';
import { formatMinorAmount, minorUnitsDigits, parseMinorAmount } from '../interactive/ledger';
import { validateSchema5Recipe } from '../interactive/recipeValidator';
import {
  decodeLifeShare,
  decodeLifeShareResult,
  findSupersededLifeShareEventIds,
  LIFESHARE_CONTENT_KEY,
  LIFESHARE_MAX_CONTENT_BYTES,
  LIFESHARE_MSGTYPES,
} from '../lifeshare/codec';
import { buildEffectScript } from '@/features/effects/buildScript';

describe('Milestone 1 P0 parity fixes', () => {
  describe('P0.1 Ledger ISO-4217 minor units', () => {
    it('maps 0, 2, and 3 decimal currencies accurately', () => {
      expect(minorUnitsDigits('JPY')).toBe(0);
      expect(minorUnitsDigits('KRW')).toBe(0);
      expect(minorUnitsDigits('USD')).toBe(2);
      expect(minorUnitsDigits('EUR')).toBe(2);
      expect(minorUnitsDigits('KWD')).toBe(3);
      expect(minorUnitsDigits('BHD')).toBe(3);
    });

    it('parses decimal amounts without floating-point errors', () => {
      expect(parseMinorAmount('19.99', 'USD')).toBe(1999);
      expect(parseMinorAmount('500', 'JPY')).toBe(500);
      expect(parseMinorAmount('500.5', 'JPY')).toBeNull();
      expect(parseMinorAmount('1.234', 'KWD')).toBe(1234);
      expect(parseMinorAmount('1.2345', 'KWD')).toBeNull();
      expect(parseMinorAmount('0', 'USD')).toBeNull();
      expect(parseMinorAmount('-5', 'USD')).toBeNull();
    });

    it('formats amounts using the currency minor-unit digits', () => {
      expect(formatMinorAmount(1500, 'JPY')).toBe('1,500 JPY');
      expect(formatMinorAmount(1999, 'USD')).toBe('19.99 USD');
      expect(formatMinorAmount(1234, 'KWD')).toBe('1.234 KWD');
    });
  });

  describe('P0.5 Custom effect meta.summary interop & variation propagation', () => {
    it('accepts custom.* Schema 5 recipes without meta.summary (iOS starter compatibility)', () => {
      const result = validateSchema5Recipe({
        format: 'halo-emoji.recipe',
        schema: 5,
        id: 'custom.0123456789abcdef0123456789abcdef',
        meta: { name: 'My Halo Emoji', category: 'custom', revision: 1 },
        characters: [{ id: 'hero', emoji: '🤩', at: [0.5, 0.5] }],
      });
      expect(result.ok).toBe(true);
    });

    it('still rejects non-custom Schema 5 recipes missing meta.summary', () => {
      const result = validateSchema5Recipe({
        format: 'halo-emoji.recipe',
        schema: 5,
        id: 'official_demo',
        meta: { name: 'Demo', category: 'fun', revision: 1 },
      });
      expect(result.ok).toBe(false);
    });

    it('produces distinct deterministic scripts for variation 1 vs variation 2', () => {
      const a = buildEffectScript({ effect: 'firework_burst', seed: 42n, width: 320, height: 480, variation: 1 });
      const b = buildEffectScript({ effect: 'firework_burst', seed: 42n, width: 320, height: 480, variation: 2 });
      const bAgain = buildEffectScript({ effect: 'firework_burst', seed: 42n, width: 320, height: 480, variation: 2 });
      const allA = [...a.back, ...a.light, ...a.front];
      const allB = [...b.back, ...b.light, ...b.front];
      const allBAgain = [...bAgain.back, ...bAgain.light, ...bAgain.front];
      expect(allB.length).toBeGreaterThan(0);
      expect(allB.map((p) => p.origin.x)).toEqual(allBAgain.map((p) => p.origin.x));
      expect(allA.map((p) => p.velocity.dx)).not.toEqual(allB.map((p) => p.velocity.dx));
    });
  });

  describe('P0.6 LifeShare codec validation, full fields & revision superseding', () => {
    const baseSleep = {
      msgtype: LIFESHARE_MSGTYPES.sleep,
      body: 'Sleep 7h 0m',
      [LIFESHARE_CONTENT_KEY]: {
        v: 1,
        snapshot_id: 'sleep_2026-12-28',
        revision: 1,
        created_at: '2026-12-28T07:30:00Z',
        timezone: 'UTC',
        day: '2026-12-28',
        sleep: {
          start: '2026-12-28T00:00:00Z',
          end: '2026-12-28T07:30:00Z',
          asleep_min: 420,
          deep_min: 90,
          rem_min: 110,
          core_min: 200,
          unspecified_min: 20,
          stages: [
            { stage: 'core', offset_min: 0, duration_min: 100 },
            { stage: 'deep', offset_min: 100, duration_min: 90 },
          ],
          score: {
            value: 85,
            source: 'halo',
            duration_pts: 45,
            bedtime_pts: 25,
            interruptions_pts: 15,
          },
        },
      },
    };

    it('decodes sleep stages, unspecified_min, and Halo score breakdown', () => {
      const snap = decodeLifeShare(baseSleep);
      expect(snap).not.toBeNull();
      expect(snap!.sleep!.unspecifiedMin).toBe(20);
      expect(snap!.sleep!.stages).toHaveLength(2);
      expect(snap!.sleep!.score).toEqual({
        value: 85,
        source: 'halo',
        durationPts: 45,
        bedtimePts: 25,
        interruptionsPts: 15,
      });
    });

    it('decodes activity goals', () => {
      const snap = decodeLifeShare({
        msgtype: LIFESHARE_MSGTYPES.activity,
        body: 'Activity',
        [LIFESHARE_CONTENT_KEY]: {
          v: 1,
          snapshot_id: 'activity_2026-12-28',
          revision: 1,
          created_at: '2026-12-28T18:00:00Z',
          timezone: 'UTC',
          day: '2026-12-28',
          activity: {
            start: '2026-12-28T00:00:00Z',
            end: '2026-12-28T18:00:00Z',
            steps: 8500,
            active_kcal: 420,
            exercise_min: 32,
            stand_h: 10,
            goals: { active_kcal: 500, exercise_min: 30, stand_h: 12 },
          },
        },
      });
      expect(snap!.activity!.goals).toEqual({ activeKcal: 500, exerciseMin: 30, standH: 12 });
    });

    it('returns newerVersion for future major schema versions', () => {
      const res = decodeLifeShareResult({
        msgtype: LIFESHARE_MSGTYPES.sleep,
        body: 'Future sleep',
        [LIFESHARE_CONTENT_KEY]: { v: 2, snapshot_id: 'sleep_1' },
      });
      expect(res).toEqual({ kind: 'newerVersion', version: 2 });
    });

    it('rejects oversized payloads, mismatched signal prefixes, and out-of-range metrics', () => {
      expect(
        decodeLifeShare({
          ...baseSleep,
          body: 'x'.repeat(LIFESHARE_MAX_CONTENT_BYTES),
        }),
      ).toBeNull();

      expect(
        decodeLifeShare({
          ...baseSleep,
          [LIFESHARE_CONTENT_KEY]: {
            ...baseSleep[LIFESHARE_CONTENT_KEY],
            snapshot_id: 'activity_wrong',
          },
        }),
      ).toBeNull();

      expect(
        decodeLifeShare({
          ...baseSleep,
          [LIFESHARE_CONTENT_KEY]: {
            ...baseSleep[LIFESHARE_CONTENT_KEY],
            sleep: {
              ...baseSleep[LIFESHARE_CONTENT_KEY].sleep,
              score: { value: 99, source: 'halo', duration_pts: 45, bedtime_pts: 25, interruptions_pts: 15 },
            },
          },
        }),
      ).toBeNull();
    });

    it('marks older revisions from the same sender and snapshotId as superseded', () => {
      const superseded = findSupersededLifeShareEventIds([
        { eventId: '$e1', sender: '@a:s', snapshot: { snapshotId: 'sleep_1', revision: 1 } },
        { eventId: '$e2', sender: '@a:s', snapshot: { snapshotId: 'sleep_1', revision: 2 } },
        { eventId: '$e3', sender: '@b:s', snapshot: { snapshotId: 'sleep_1', revision: 1 } },
      ]);
      expect(superseded.has('$e1')).toBe(true);
      expect(superseded.has('$e2')).toBe(false);
      expect(superseded.has('$e3')).toBe(false);
    });
  });
});
