import type { MatrixClient } from 'matrix-js-sdk';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '../authStore';

describe('authStore', () => {
  const userId = '@boot:halo.test';

  afterEach(async () => {
    vi.restoreAllMocks();
    await HaloStorage.deleteSession(userId);
    useAuthStore.setState({ initialized: false, session: null, sessions: [] });
  });

  it('starts one client even when it is asked twice at once', async () => {
    await HaloStorage.saveSession({ userId, homeserverUrl: 'https://halo.test', accessToken: 'token', deviceId: 'DEVICE', createdAt: 1 });
    const startSession = vi.spyOn(haloMatrix, 'startSession').mockResolvedValue({} as MatrixClient);
    const { bootstrap } = useAuthStore.getState();
    await Promise.all([bootstrap(), bootstrap()]);
    await bootstrap();
    expect(startSession).toHaveBeenCalledTimes(1);
    expect(useAuthStore.getState().initialized).toBe(true);
  });
});
