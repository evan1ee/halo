import { describe, expect, it } from 'vitest';
import { latLonToOsmTile, offsetLatLonByPixels } from '../location';

describe('Milestone 8 parity domain helpers', () => {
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
