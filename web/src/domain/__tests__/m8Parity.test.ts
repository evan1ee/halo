import { describe, expect, it } from 'vitest';
import { resolveBackgroundStyle } from '../appearance';
import { latLonToOsmTile, offsetLatLonByPixels } from '../location';

describe('Milestone 8 parity domain helpers', () => {
  describe('resolveBackgroundStyle', () => {
    it('resolves plain, scene, and photo backgrounds with clamping and dark-mode auto-dim', () => {
      expect(resolveBackgroundStyle(undefined, false)).toEqual({ kind: 'plain' });
      expect(resolveBackgroundStyle({ kind: 'plain' }, true)).toEqual({ kind: 'plain' });

      const sceneLight = resolveBackgroundStyle({ kind: 'scene', name: 'dawn' }, false);
      const sceneDark = resolveBackgroundStyle({ kind: 'scene', name: 'dawn' }, true);
      expect(sceneLight.kind).toBe('scene');
      expect(sceneDark.kind).toBe('scene');
      if (sceneLight.kind === 'scene' && sceneDark.kind === 'scene') {
        expect(sceneLight.css).not.toBe(sceneDark.css);
      }

      // Photo rejects non-data:image URLs.
      expect(resolveBackgroundStyle({ kind: 'photo', photoDataUrl: 'https://evil.example/bg.png' }, false)).toEqual({
        kind: 'plain',
      });

      // Photo clamps blur (0..16) and dim (0..0.8), and adds +0.2 when autoDimInDarkMode is true.
      expect(
        resolveBackgroundStyle(
          { kind: 'photo', photoDataUrl: 'data:image/png;base64,AAA', blur: 99, dim: 0.3, autoDimInDarkMode: true },
          true,
        ),
      ).toEqual({
        kind: 'photo',
        dataUrl: 'data:image/png;base64,AAA',
        blurPx: 16,
        dimOpacity: 0.5,
      });

      expect(
        resolveBackgroundStyle(
          { kind: 'photo', photoDataUrl: 'data:image/png;base64,AAA', blur: -5, dim: 0.75, autoDimInDarkMode: true },
          true,
        ),
      ).toEqual({
        kind: 'photo',
        dataUrl: 'data:image/png;base64,AAA',
        blurPx: 0,
        dimOpacity: 0.8,
      });
    });
  });

  describe('OSM Web Mercator helpers', () => {
    it('clamps zoom and latitude and offsets coordinates predictably', () => {
      expect(latLonToOsmTile(0, 0, 1).z).toBe(3);
      expect(latLonToOsmTile(0, 0, 99).z).toBe(18);
      const center = latLonToOsmTile(37.7749, -122.4194, 14);
      expect(center.z).toBe(14);
      expect(center.x).toBeGreaterThan(0);
      expect(center.y).toBeGreaterThan(0);

      const east = offsetLatLonByPixels(37.7749, -122.4194, 14, 128, 0);
      expect(east.longitude).toBeGreaterThan(-122.4194);
      expect(east.latitude).toBeCloseTo(37.7749, 4);

      const northPole = offsetLatLonByPixels(85, 0, 10, 0, -10000);
      expect(northPole.latitude).toBeLessThanOrEqual(85.05112878);
    });
  });
});
