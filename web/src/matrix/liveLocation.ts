import type { MatrixClient } from 'matrix-js-sdk';
import {
  BEACON_INFO_TYPE,
  BEACON_TYPE,
  buildBeaconContent,
  buildBeaconInfoContent,
  shouldSendBeaconFix,
  type LiveBeaconFix,
} from '@/domain/liveLocation';

export interface ActiveLiveShare {
  roomId: string;
  beaconInfoEventId: string;
  expiresAtMs: number;
  stop: () => Promise<void>;
}

export async function startLiveLocationShare(
  client: MatrixClient,
  roomId: string,
  durationMs: number,
  options?: { description?: string; onUpdate?: (fix: LiveBeaconFix) => void; onError?: (msg: string) => void },
): Promise<ActiveLiveShare> {
  if (typeof navigator === 'undefined' || !navigator.geolocation) {
    throw new Error('Geolocation is not supported by this browser.');
  }
  const userId = client.getUserId();
  if (!userId) throw new Error('Not signed in.');

  const startedAt = Date.now();
  const expiresAtMs = startedAt + durationMs;
  const resp = await client.sendStateEvent(
    roomId,
    BEACON_INFO_TYPE as never,
    buildBeaconInfoContent({
      live: true,
      timeoutMs: durationMs,
      tsMs: startedAt,
      description: options?.description,
    }) as never,
    userId,
  );
  const beaconInfoEventId = resp.event_id;

  let stopped = false;
  let lastFix: LiveBeaconFix | null = null;
  let watchId: number | null = null;
  let expiryTimer: ReturnType<typeof setTimeout> | null = null;

  const stop = async () => {
    if (stopped) return;
    stopped = true;
    if (watchId !== null) navigator.geolocation.clearWatch(watchId);
    if (expiryTimer !== null) clearTimeout(expiryTimer);
    await client
      .sendStateEvent(
        roomId,
        BEACON_INFO_TYPE as never,
        buildBeaconInfoContent({
          live: false,
          timeoutMs: durationMs,
          tsMs: Date.now(),
          description: options?.description,
        }) as never,
        userId,
      )
      .catch(() => {});
  };

  watchId = navigator.geolocation.watchPosition(
    (pos) => {
      if (stopped) return;
      const next: LiveBeaconFix = {
        latitude: pos.coords.latitude,
        longitude: pos.coords.longitude,
        accuracyM: pos.coords.accuracy,
        timestampMs: Date.now(),
      };
      if (!shouldSendBeaconFix(lastFix, next)) return;
      lastFix = next;
      options?.onUpdate?.(next);
      void client
        .sendEvent(
          roomId,
          BEACON_TYPE as never,
          buildBeaconContent({
            beaconInfoEventId,
            latitude: next.latitude,
            longitude: next.longitude,
            tsMs: next.timestampMs,
          }) as never,
        )
        .catch(() => {});
    },
    (err) => {
      options?.onError?.(err.message || 'Could not read location.');
    },
    { enableHighAccuracy: false, maximumAge: 10_000, timeout: 15_000 },
  );

  expiryTimer = setTimeout(() => {
    void stop();
  }, durationMs);

  return { roomId, beaconInfoEventId, expiresAtMs, stop };
}
