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

const activeShares = new Map<string, ActiveLiveShare>();
const listeners = new Set<() => void>();

function notifyListeners(): void {
  for (const listener of listeners) listener();
}

export function subscribeActiveLiveShares(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

export function getActiveLiveShare(roomId: string): ActiveLiveShare | null {
  return activeShares.get(roomId) ?? null;
}

export async function stopLiveLocationShare(roomId: string): Promise<void> {
  const share = activeShares.get(roomId);
  if (share) await share.stop();
}

export async function stopAllLiveLocationShares(): Promise<void> {
  const shares = [...activeShares.values()];
  await Promise.all(shares.map((s) => s.stop()));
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

  // Replace any existing share in this room cleanly so watches never leak.
  await stopLiveLocationShare(roomId);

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
    if (activeShares.get(roomId) === share) {
      activeShares.delete(roomId);
      notifyListeners();
    }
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

  const share: ActiveLiveShare = { roomId, beaconInfoEventId, expiresAtMs, stop };
  activeShares.set(roomId, share);
  notifyListeners();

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

  return share;
}
