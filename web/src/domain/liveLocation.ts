/**
 * Live Location (MSC3488 / MSC3672) pure helpers & throttling policy (matching iOS `LiveLocation.swift`).
 */

export const BEACON_INFO_TYPE = 'org.matrix.msc3672.beacon_info';
export const BEACON_TYPE = 'org.matrix.msc3672.beacon';

export const LIVE_LOCATION_DURATIONS_MS = [
  { label: '15 min', ms: 15 * 60_000 },
  { label: '1 hour', ms: 60 * 60_000 },
  { label: '8 hours', ms: 8 * 60 * 60_000 },
] as const;

export const LIVE_MIN_INTERVAL_MS = 15_000;
export const LIVE_MIN_DISTANCE_M = 15;
export const LIVE_HEARTBEAT_MS = 60_000;

export interface LiveBeaconFix {
  latitude: number;
  longitude: number;
  accuracyM?: number;
  timestampMs: number;
}

export function haversineMeters(a: { latitude: number; longitude: number }, b: { latitude: number; longitude: number }): number {
  const R = 6_371_000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(b.latitude - a.latitude);
  const dLon = toRad(b.longitude - a.longitude);
  const lat1 = toRad(a.latitude);
  const lat2 = toRad(b.latitude);
  const sinDLat = Math.sin(dLat / 2);
  const sinDLon = Math.sin(dLon / 2);
  const h = sinDLat * sinDLat + Math.cos(lat1) * Math.cos(lat2) * sinDLon * sinDLon;
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(h)));
}

export function shouldSendBeaconFix(last: LiveBeaconFix | null, next: LiveBeaconFix): boolean {
  if (!last) return true;
  const elapsed = next.timestampMs - last.timestampMs;
  if (elapsed >= LIVE_HEARTBEAT_MS) return true;
  if (elapsed < LIVE_MIN_INTERVAL_MS) return false;
  return haversineMeters(last, next) >= LIVE_MIN_DISTANCE_M;
}

export function buildBeaconInfoContent(params: {
  live: boolean;
  timeoutMs: number;
  tsMs: number;
  description?: string;
}): Record<string, unknown> {
  return {
    description: params.description?.trim() || 'Live location',
    timeout: params.timeoutMs,
    live: params.live,
    'org.matrix.msc3488.ts': params.tsMs,
    'org.matrix.msc3488.asset': { type: 'm.self' },
  };
}

export function buildBeaconContent(params: {
  beaconInfoEventId: string;
  latitude: number;
  longitude: number;
  tsMs: number;
}): Record<string, unknown> {
  return {
    'm.relates_to': {
      rel_type: 'm.reference',
      event_id: params.beaconInfoEventId,
    },
    'org.matrix.msc3488.location': {
      uri: `geo:${params.latitude},${params.longitude}`,
      description: 'Live location update',
    },
    'org.matrix.msc3488.ts': params.tsMs,
  };
}
