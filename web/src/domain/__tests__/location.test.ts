import { describe, expect, it } from 'vitest';
import { formatCoordinates, mapLink, parseLocation } from '../location';

describe('parseLocation', () => {
  it('reads what iOS sends, and names it as iOS does', () => {
    expect(parseLocation('geo:48.137154,11.576124;u=12', 'Location: 48.137154, 11.576124')).toEqual({ latitude: 48.137154, longitude: 11.576124, title: 'Current Location' });
    expect(parseLocation('geo:-33.8,151.2', 'Pinned location: -33.8, 151.2')!.title).toBe('Pinned Location');
    expect(parseLocation('geo:1,2,30', ' Harbour ')!.title).toBe('Harbour');
    expect(parseLocation('geo:1,2', '')!.title).toBe('Shared Location');
  });

  it.each([
    undefined, null, 7, {}, '', 'geo:', 'geo:,', 'geo:1', 'geo:1,', 'geo:,1', 'geo:91,0', 'geo:0,181', 'geo:NaN,0', 'geo:1e9,0', 'geo:0x1,0', 'geo: 1,2',
    'https://evil.example/geo:1,2', 'geo:1,2&q=x', 'geo:1,2/../x', 'javascript:alert(1)',
  ])('refuses %j', (geoUri) => expect(parseLocation(geoUri, 'x')).toBeNull());

  it('links to a map with the numbers alone', () => {
    const place = parseLocation('geo:-0.0000001,-11.5;u=1&evil=1', '"><script>')!;
    expect(mapLink(place)).toMatch(/^https:\/\/www\.openstreetmap\.org\/\?mlat=-?0\.000000&mlon=-11\.500000#map=15\/-?0\.000000\/-11\.500000$/);
    expect(formatCoordinates({ latitude: -33.86, longitude: 151.2, title: '' })).toBe('33.8600° S, 151.2000° E');
  });
});
