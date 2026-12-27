import { ConnectionError, MatrixError, type MatrixClient } from 'matrix-js-sdk';
import { describe, expect, it, vi } from 'vitest';
import { canChangePassword, changePassword, PasswordError } from '../accountPassword';

function uiaaChallenge(flows: Array<{ stages: string[] }>, session = 'sess-1'): MatrixError {
  return new MatrixError({ flows, session }, 401);
}

function makeClient(authedRequest = vi.fn(), getCapabilities = vi.fn()) {
  return {
    getSafeUserId: () => '@alice:example.org',
    getCapabilities,
    http: { authedRequest },
  } as unknown as MatrixClient;
}

describe('canChangePassword', () => {
  it('returns true when enabled or capability is omitted', async () => {
    await expect(canChangePassword(makeClient(vi.fn(), vi.fn().mockResolvedValue({})))).resolves.toBe(true);
    await expect(
      canChangePassword(makeClient(vi.fn(), vi.fn().mockResolvedValue({ 'm.change_password': { enabled: true } }))),
    ).resolves.toBe(true);
  });

  it('returns false only when the server explicitly disables it', async () => {
    await expect(
      canChangePassword(makeClient(vi.fn(), vi.fn().mockResolvedValue({ 'm.change_password': { enabled: false } }))),
    ).resolves.toBe(false);
  });

  it('falls back to true when capability fetch fails', async () => {
    await expect(canChangePassword(makeClient(vi.fn(), vi.fn().mockRejectedValue(new Error('offline'))))).resolves.toBe(true);
  });
});

describe('changePassword', () => {
  it('completes two-step UIAA flow and keeps logout_devices false', async () => {
    const authedRequest = vi
      .fn()
      .mockRejectedValueOnce(uiaaChallenge([{ stages: ['m.login.password'] }], 'sess-42'))
      .mockResolvedValueOnce({});
    const client = makeClient(authedRequest);

    await changePassword(client, 'old-secret', 'new-secret-123');

    expect(authedRequest).toHaveBeenCalledTimes(2);
    expect(authedRequest).toHaveBeenNthCalledWith(
      1,
      'POST',
      '/account/password',
      undefined,
      { new_password: 'new-secret-123', logout_devices: false, auth: undefined },
      { prefix: '/_matrix/client/v3' },
    );
    expect(authedRequest).toHaveBeenNthCalledWith(
      2,
      'POST',
      '/account/password',
      undefined,
      {
        new_password: 'new-secret-123',
        logout_devices: false,
        auth: {
          type: 'm.login.password',
          identifier: { type: 'm.id.user', user: '@alice:example.org' },
          password: 'old-secret',
          session: 'sess-42',
        },
      },
      { prefix: '/_matrix/client/v3' },
    );
  });

  it('maps wrongCurrent on second UIAA 401 or M_FORBIDDEN', async () => {
    const c1 = makeClient(
      vi
        .fn()
        .mockRejectedValueOnce(uiaaChallenge([{ stages: ['m.login.password'] }]))
        .mockRejectedValueOnce(uiaaChallenge([{ stages: ['m.login.password'] }])),
    );
    await expect(changePassword(c1, 'wrong', 'new-secret-123')).rejects.toMatchObject({
      name: 'PasswordError',
      code: 'wrongCurrent',
    });

    const c2 = makeClient(
      vi
        .fn()
        .mockRejectedValueOnce(uiaaChallenge([{ stages: ['m.login.password'] }]))
        .mockRejectedValueOnce(new MatrixError({ errcode: 'M_FORBIDDEN' }, 403)),
    );
    await expect(changePassword(c2, 'wrong', 'new-secret-123')).rejects.toMatchObject({
      code: 'wrongCurrent',
    });
  });

  it('maps unsupported when server rejects password-only UIAA or returns 403/404 before proof', async () => {
    const c1 = makeClient(vi.fn().mockRejectedValueOnce(uiaaChallenge([{ stages: ['m.login.sso'] }])));
    await expect(changePassword(c1, 'old', 'new-secret-123')).rejects.toMatchObject({ code: 'unsupported' });

    const c2 = makeClient(vi.fn().mockRejectedValueOnce(new MatrixError({ errcode: 'M_FORBIDDEN' }, 403)));
    await expect(changePassword(c2, 'old', 'new-secret-123')).rejects.toMatchObject({ code: 'unsupported' });

    const c3 = makeClient(vi.fn().mockRejectedValueOnce(new MatrixError({ errcode: 'M_NOT_FOUND' }, 404)));
    await expect(changePassword(c3, 'old', 'new-secret-123')).rejects.toMatchObject({ code: 'unsupported' });
  });

  it('maps refusedNew, throttled, offline, unconfirmed, and failed', async () => {
    const weak = makeClient(
      vi
        .fn()
        .mockRejectedValueOnce(uiaaChallenge([{ stages: ['m.login.password'] }]))
        .mockRejectedValueOnce(new MatrixError({ errcode: 'M_WEAK_PASSWORD' }, 400)),
    );
    await expect(changePassword(weak, 'old', 'short')).rejects.toMatchObject({ code: 'refusedNew' });

    const throttled = makeClient(vi.fn().mockRejectedValueOnce(new MatrixError({ errcode: 'M_LIMIT_EXCEEDED' }, 429)));
    await expect(changePassword(throttled, 'old', 'new-secret-123')).rejects.toMatchObject({ code: 'throttled' });

    const offline = makeClient(vi.fn().mockRejectedValueOnce(new ConnectionError('network down')));
    await expect(changePassword(offline, 'old', 'new-secret-123')).rejects.toMatchObject({ code: 'offline' });

    const unconfirmed = makeClient(
      vi
        .fn()
        .mockRejectedValueOnce(uiaaChallenge([{ stages: ['m.login.password'] }]))
        .mockRejectedValueOnce(new ConnectionError('network down')),
    );
    await expect(changePassword(unconfirmed, 'old', 'new-secret-123')).rejects.toMatchObject({ code: 'unconfirmed' });

    const failed = makeClient(vi.fn().mockRejectedValueOnce(new MatrixError({ errcode: 'M_UNKNOWN' }, 400)));
    await expect(changePassword(failed, 'old', 'new-secret-123')).rejects.toBeInstanceOf(PasswordError);
    await expect(
      changePassword(makeClient(vi.fn().mockRejectedValueOnce(new MatrixError({ errcode: 'M_UNKNOWN' }, 400))), 'old', 'new-secret-123'),
    ).rejects.toMatchObject({ code: 'failed' });
  });
});
