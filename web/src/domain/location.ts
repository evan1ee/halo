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
