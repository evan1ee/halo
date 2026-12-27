import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { ValidatedAuthMetadata } from 'matrix-js-sdk';

const { whoamiMock, exchangeMock } = vi.hoisted(() => ({
  whoamiMock: vi.fn(),
  exchangeMock: vi.fn(),
}));

vi.mock('matrix-js-sdk', async (importOriginal) => {
  const actual = await importOriginal<typeof import('matrix-js-sdk')>();
  return {
    ...actual,
    createClient: () => ({ whoami: whoamiMock }),
    OAuth2: class MockOAuth2 {
      completeAuthorizationCodeGrant = exchangeMock;
    },
  };
});

import { completeOidcCallback, PENDING_OIDC_KEY, type PendingOidcAuth } from '../oidc';

const metadata: ValidatedAuthMetadata = {
  issuer: 'https://auth.example.org/',
  authorization_endpoint: 'https://auth.example.org/authorize',
  token_endpoint: 'https://auth.example.org/token',
  revocation_endpoint: 'https://auth.example.org/revoke',
  registration_endpoint: 'https://auth.example.org/register',
  code_challenge_methods_supported: ['S256'],
  grant_types_supported: ['authorization_code', 'refresh_token'],
  response_modes_supported: ['query', 'fragment'],
  response_types_supported: ['code'],
  account_management_uri: 'https://auth.example.org/account',
};

const pending: PendingOidcAuth = {
  state: 'expected-state',
  homeserverUrl: 'https://hs.example.org',
  clientId: 'client-123',
  codeVerifier: 'verifier-xyz',
  deviceId: 'DEV1',
  redirectUri: 'https://app.example.org/auth/callback',
  metadata,
};

beforeEach(() => {
  sessionStorage.clear();
  whoamiMock.mockReset();
  exchangeMock.mockReset();
});

describe('completeOidcCallback', () => {
  it('throws and clears pending state when OAuth returns an error', async () => {
    sessionStorage.setItem(PENDING_OIDC_KEY, JSON.stringify(pending));
    await expect(
      completeOidcCallback(new URLSearchParams('error=access_denied&error_description=Cancelled')),
    ).rejects.toThrow('Cancelled');
    expect(sessionStorage.getItem(PENDING_OIDC_KEY)).toBeNull();
  });

  it('rejects mismatched state and clears pending state to prevent replay', async () => {
    sessionStorage.setItem(PENDING_OIDC_KEY, JSON.stringify(pending));
    await expect(
      completeOidcCallback(new URLSearchParams('code=abc&state=wrong-state')),
    ).rejects.toThrow(/mismatched/i);
    expect(sessionStorage.getItem(PENDING_OIDC_KEY)).toBeNull();
  });

  it('exchanges the code and resolves user identity via whoami', async () => {
    sessionStorage.setItem(PENDING_OIDC_KEY, JSON.stringify(pending));
    exchangeMock.mockResolvedValue({
      token_type: 'Bearer',
      access_token: 'access-1',
      refresh_token: 'refresh-1',
    });
    whoamiMock.mockResolvedValue({ user_id: '@ann:example.org', device_id: 'DEV-SERVER' });

    const session = await completeOidcCallback(new URLSearchParams('code=auth-code&state=expected-state'));
    expect(exchangeMock).toHaveBeenCalledWith('auth-code', 'https://app.example.org/auth/callback');
    expect(session).toMatchObject({
      userId: '@ann:example.org',
      homeserverUrl: 'https://hs.example.org',
      accessToken: 'access-1',
      refreshToken: 'refresh-1',
      deviceId: 'DEV-SERVER',
      oidc: {
        clientId: 'client-123',
        issuer: 'https://auth.example.org/',
        accountManagementUri: 'https://auth.example.org/account',
      },
    });
    expect(sessionStorage.getItem(PENDING_OIDC_KEY)).toBeNull();
  });
});
