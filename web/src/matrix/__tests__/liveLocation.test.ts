import type { MatrixClient } from 'matrix-js-sdk';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  getActiveLiveShare,
  startLiveLocationShare,
  stopAllLiveLocationShares,
  stopLiveLocationShare,
  subscribeActiveLiveShares,
} from '../liveLocation';

describe('liveLocation lifecycle tracking', () => {
  let watchSeq = 0;
  const clearWatch = vi.fn();
  const watchPosition = vi.fn();

  beforeEach(() => {
    watchSeq = 0;
    clearWatch.mockReset();
    watchPosition.mockReset().mockImplementation(() => ++watchSeq);
    Object.defineProperty(globalThis.navigator, 'geolocation', {
      configurable: true,
      value: { watchPosition, clearWatch },
    });
  });

  afterEach(async () => {
    await stopAllLiveLocationShares();
  });

  function makeClient() {
    return {
      getUserId: () => '@me:h',
      sendStateEvent: vi.fn().mockResolvedValue({ event_id: `$beacon-${Math.random()}` }),
      sendEvent: vi.fn().mockResolvedValue({ event_id: '$fix' }),
    } as unknown as MatrixClient;
  }

  it('tracks active shares, notifies subscribers, clears watch, and sends live:false on stop', async () => {
    const client = makeClient();
    const onChange = vi.fn();
    const unsub = subscribeActiveLiveShares(onChange);

    const share = await startLiveLocationShare(client, '!r1:h', 60_000);
    expect(getActiveLiveShare('!r1:h')).toBe(share);
    expect(onChange).toHaveBeenCalledTimes(1);

    await stopLiveLocationShare('!r1:h');
    expect(getActiveLiveShare('!r1:h')).toBeNull();
    expect(clearWatch).toHaveBeenCalledWith(1);
    expect(client.sendStateEvent).toHaveBeenLastCalledWith(
      '!r1:h',
      expect.any(String),
      expect.objectContaining({ live: false }),
      '@me:h',
    );
    unsub();
  });

  it('replaces an existing share in the same room and stops all shares cleanly', async () => {
    const client = makeClient();
    await startLiveLocationShare(client, '!r1:h', 60_000);
    await startLiveLocationShare(client, '!r1:h', 120_000);
    expect(clearWatch).toHaveBeenCalledWith(1);

    await startLiveLocationShare(client, '!r2:h', 60_000);
    await stopAllLiveLocationShares();
    expect(getActiveLiveShare('!r1:h')).toBeNull();
    expect(getActiveLiveShare('!r2:h')).toBeNull();
    expect(clearWatch).toHaveBeenCalledTimes(3);
  });
});
