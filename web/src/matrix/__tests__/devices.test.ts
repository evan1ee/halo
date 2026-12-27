import { MatrixError, type MatrixClient } from 'matrix-js-sdk';
import { describe, expect, it, vi } from 'vitest';
import { listManagedDevices, renameDevice, signOutDevice } from '../devices';

function makeClient(overrides: Record<string, unknown> = {}): MatrixClient {
  return {
    getUserId: () => '@me:example.org',
    getSafeUserId: () => '@me:example.org',
    getDeviceId: () => 'CUR',
    getDevices: vi.fn(),
    getCrypto: () => null,
    setDeviceDetails: vi.fn(),
    deleteDevice: vi.fn(),
    ...overrides,
  } as unknown as MatrixClient;
}

describe('listManagedDevices', () => {
  it('marks trust honestly (never guesses verified) and sorts current device first', async () => {
    const crypto = {
      getDeviceVerificationStatus: vi.fn(async (_u: string, id: string) => {
        if (id === 'VER') return { isVerified: () => true };
        if (id === 'UNV') return { isVerified: () => false };
        return null;
      }),
    };
    const client = makeClient({
      getCrypto: () => crypto,
      getDevices: vi.fn().mockResolvedValue({
        devices: [
          { device_id: 'UNV', display_name: 'Old Phone', last_seen_ts: 100 },
          { device_id: 'CUR', display_name: 'This Browser', last_seen_ts: 50 },
          { device_id: 'VER', display_name: 'iPhone', last_seen_ts: 200 },
          { device_id: 'UNK', last_seen_ts: 150 },
        ],
      }),
    });

    const list = await listManagedDevices(client);
    expect(list.map((d) => [d.deviceId, d.trust, d.isCurrent])).toEqual([
      ['CUR', 'unknown', true],
      ['VER', 'verified', false],
      ['UNK', 'unknown', false],
      ['UNV', 'unverified', false],
    ]);
    expect(list.find((d) => d.deviceId === 'UNK')?.displayName).toBe('UNK');
  });
});

describe('renameDevice', () => {
  it('validates input and trims display name before calling setDeviceDetails', async () => {
    const setDeviceDetails = vi.fn().mockResolvedValue({});
    const client = makeClient({ setDeviceDetails });

    await expect(renameDevice(client, 'CUR', '   ')).rejects.toThrow(/empty/i);
    await expect(renameDevice(client, 'CUR', 'a'.repeat(256))).rejects.toThrow(/255/);
    expect(setDeviceDetails).not.toHaveBeenCalled();

    await renameDevice(client, 'CUR', '  Work Laptop  ');
    expect(setDeviceDetails).toHaveBeenCalledWith('CUR', { display_name: 'Work Laptop' });
  });
});

describe('signOutDevice', () => {
  it('refuses signing out the current device', async () => {
    const client = makeClient();
    await expect(signOutDevice(client, 'CUR')).rejects.toThrow(/this browser/i);
  });

  it('requests password on UIAA challenge and retries with password auth', async () => {
    const challenge = new MatrixError(
      { flows: [{ stages: ['m.login.password'] }], session: 'sess-1' },
      401,
    );
    const deleteDevice = vi
      .fn()
      .mockRejectedValueOnce(challenge)
      .mockRejectedValueOnce(challenge)
      .mockResolvedValueOnce({});
    const client = makeClient({ deleteDevice });

    const first = await signOutDevice(client, 'OTHER');
    expect(first).toEqual({ needsPassword: true });

    const second = await signOutDevice(client, 'OTHER', 'secret');
    expect(second).toEqual({ needsPassword: false });
    expect(deleteDevice).toHaveBeenLastCalledWith('OTHER', {
      type: 'm.login.password',
      session: 'sess-1',
      identifier: { type: 'm.id.user', user: '@me:example.org' },
      password: 'secret',
    });
  });

  it('reports unsupported UIAA auth flows honestly', async () => {
    const ssoChallenge = new MatrixError({ flows: [{ stages: ['m.login.sso'] }], session: 'sess-2' }, 401);
    const client = makeClient({ deleteDevice: vi.fn().mockRejectedValueOnce(ssoChallenge) });
    await expect(signOutDevice(client, 'OTHER')).rejects.toThrow(/account page/i);
  });
});
