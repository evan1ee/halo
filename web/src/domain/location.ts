/** A place someone shared (`m.location`), read as iOS reads it. */
export interface SharedLocation {
  latitude: number;
  longitude: number;
  title: string;
}

const GEO_URI = /^geo:(-?\d{1,3}(?:\.\d+)?),(-?\d{1,3}(?:\.\d+)?)(?:[,;]|$)/i;

/** The place in a `geo:` URI, or null when it isn't one on this planet. */
export function parseLocation(geoUri: unknown, body: string): SharedLocation | null {
  const match = typeof geoUri === 'string' ? GEO_URI.exec(geoUri) : null;
  if (!match) return null;
  const [latitude, longitude] = [Number(match[1]), Number(match[2])];
  if (Math.abs(latitude) > 90 || Math.abs(longitude) > 180) return null;
  return { latitude, longitude, title: titleOf(body.trim()) };
}

/** iOS writes the coordinates after these words; the card shows them on their own. */
function titleOf(body: string): string {
  if (!body) return 'Shared Location';
  if (body.startsWith('Pinned location:')) return 'Pinned Location';
  if (body.startsWith('Location:')) return 'Current Location';
  return body;
}

export function formatCoordinates({ latitude, longitude }: SharedLocation): string {
  return `${Math.abs(latitude).toFixed(4)}° ${latitude >= 0 ? 'N' : 'S'}, ${Math.abs(longitude).toFixed(4)}° ${longitude >= 0 ? 'E' : 'W'}`;
}

/** OpenStreetMap, which needs no account and works in every browser. Built from the parsed numbers only. */
export function mapLink({ latitude, longitude }: SharedLocation): string {
  const [lat, lon] = [latitude.toFixed(6), longitude.toFixed(6)];
  return `https://www.openstreetmap.org/?mlat=${lat}&mlon=${lon}#map=15/${lat}/${lon}`;
}

const MAX_MERCATOR_LAT = 85.05112878;

function clampLat(lat: number): number {
  return Math.max(-MAX_MERCATOR_LAT, Math.min(MAX_MERCATOR_LAT, lat));
}

function clampLon(lon: number): number {
  if (!Number.isFinite(lon)) return 0;
  return Math.max(-180, Math.min(180, lon));
}

/** Converts latitude/longitude to fractional OSM Web Mercator tile coordinates at the given zoom (3..18). */
export function latLonToOsmTile(lat: number, lon: number, zoom: number): { x: number; y: number; z: number } {
  const z = Math.max(3, Math.min(18, Math.round(zoom)));
  const n = 2 ** z;
  const clampedLat = clampLat(lat);
  const clampedLon = clampLon(lon);
  const latRad = (clampedLat * Math.PI) / 180;
  const x = ((clampedLon + 180) / 360) * n;
  const y = ((1 - Math.log(Math.tan(latRad) + 1 / Math.cos(latRad)) / Math.PI) / 2) * n;
  return { x, y, z };
}

/** Shifts a lat/lon coordinate by pixel deltas (assuming 256px Web Mercator tiles) at `zoom`. */
export function offsetLatLonByPixels(
  lat: number,
  lon: number,
  zoom: number,
  dx: number,
  dy: number,
): { latitude: number; longitude: number } {
  const { x, y, z } = latLonToOsmTile(lat, lon, zoom);
  const n = 2 ** z;
  const nextX = Math.max(0, Math.min(n - 1e-6, x + dx / 256));
  const nextY = Math.max(0, Math.min(n - 1e-6, y + dy / 256));
  const longitude = clampLon((nextX / n) * 360 - 180);
  const mercN = Math.PI - (2 * Math.PI * nextY) / n;
  const latitude = clampLat((180 / Math.PI) * Math.atan(0.5 * (Math.exp(mercN) - Math.exp(-mercN))));
  return { latitude, longitude };
}
