import * as sdk from 'matrix-js-sdk';
import type { ValidatedAuthMetadata } from 'matrix-js-sdk';
import type { StoredSession } from '@/storage/haloDb';
import { discoverHomeserver } from './client';

export const PENDING_OIDC_KEY = 'halo.web.oidc.pending';

export interface AuthCapabilities {
  baseUrl: string;
  serverName: string;
  passwordSupported: boolean;
  oidcMetadata: ValidatedAuthMetadata | null;
}

export interface PendingOidcAuth {
  state: string;
  homeserverUrl: string;
  clientId: string;
  codeVerifier: string;
  deviceId: string;
  redirectUri: string;
  metadata: ValidatedAuthMetadata;
}

export async function discoverAuthCapabilities(homeserverInput: string): Promise<AuthCapabilities> {
  const { baseUrl, serverName } = await discoverHomeserver(homeserverInput);
  const tempClient = sdk.createClient({ baseUrl });

  const [oidcMetadata, passwordSupported] = await Promise.all([
    tempClient
      .getAuthMetadata()
      .then((meta) => (sdk.isValidAuthMetadata(meta) ? meta : null))
      .catch(() => null),
    tempClient
      .loginFlows()
      .then((res) => res.flows.some((flow) => flow.type === 'm.login.password'))
      .catch(() => true),
  ]);

  return { baseUrl, serverName, passwordSupported, oidcMetadata };
}

export async function beginOidcLogin(
  homeserverInput: string,
  redirectUri: string,
  prompt?: string,
): Promise<{ authorizationUrl: string }> {
  const { baseUrl } = await discoverHomeserver(homeserverInput);
  const tempClient = sdk.createClient({ baseUrl });

  let metadata: ValidatedAuthMetadata;
  try {
    const raw = await tempClient.getAuthMetadata();
    if (!sdk.isValidAuthMetadata(raw)) {
      throw new Error('Homeserver returned invalid OAuth 2.0 metadata.');
    }
    metadata = raw;
  } catch (err) {
    const detail = err instanceof Error ? err.message : '';
    throw new Error(
      detail && detail !== 'Homeserver returned invalid OAuth 2.0 metadata.'
        ? `This homeserver does not advertise OIDC / SSO login (${detail}).`
        : 'This homeserver does not advertise OIDC / SSO login.',
      { cause: err },
    );
  }

  const origin = new URL(redirectUri).origin;
  const clientId = await sdk.OAuth2.registerClient(metadata, {
    client_name: 'Halo Web',
    client_uri: origin,
    redirect_uris: [redirectUri],
    application_type: 'web',
    grant_types: [sdk.OAuthGrantType.AuthorizationCode, sdk.OAuthGrantType.RefreshToken],
    response_types: ['code'],
    token_endpoint_auth_method: 'none',
  });

  const oauth = new sdk.OAuth2(metadata, { clientId });
  const state = crypto.randomUUID();
  const authorizationUrl = await oauth.generateAuthorizationCodeGrantUrl(state, redirectUri, 'query', prompt);

  const pending: PendingOidcAuth = {
    state,
    homeserverUrl: baseUrl,
    clientId,
    codeVerifier: oauth.context.codeVerifier,
    deviceId: oauth.context.deviceId,
    redirectUri,
    metadata,
  };
  sessionStorage.setItem(PENDING_OIDC_KEY, JSON.stringify(pending));

  return { authorizationUrl };
}

function paramOf(primary: URLSearchParams, secondary: URLSearchParams | undefined, key: string): string | null {
  return primary.get(key) ?? secondary?.get(key) ?? null;
}

export async function completeOidcCallback(
  searchParams: URLSearchParams,
  hashParams?: URLSearchParams,
): Promise<StoredSession> {
  const oauthError = paramOf(searchParams, hashParams, 'error');
  if (oauthError) {
    sessionStorage.removeItem(PENDING_OIDC_KEY);
    const description = paramOf(searchParams, hashParams, 'error_description');
    throw new Error(description ? `Sign-in was cancelled or denied: ${description}` : `Sign-in failed: ${oauthError}`);
  }

  const rawPending = sessionStorage.getItem(PENDING_OIDC_KEY);
  sessionStorage.removeItem(PENDING_OIDC_KEY);
  if (!rawPending) {
    throw new Error('No pending OIDC sign-in was found. Please try signing in again.');
  }

  let pending: PendingOidcAuth;
  try {
    pending = JSON.parse(rawPending) as PendingOidcAuth;
  } catch {
    throw new Error('Stored OIDC sign-in state was corrupted. Please try signing in again.');
  }

  const code = paramOf(searchParams, hashParams, 'code');
  const returnedState = paramOf(searchParams, hashParams, 'state');
  if (!code || !returnedState || returnedState !== pending.state) {
    throw new Error('Invalid or mismatched OIDC sign-in state. Please try signing in again.');
  }

  const oauth = new sdk.OAuth2(pending.metadata, {
    clientId: pending.clientId,
    codeVerifier: pending.codeVerifier,
    deviceId: pending.deviceId,
  });

  const tokens = await oauth.completeAuthorizationCodeGrant(code, pending.redirectUri);

  const probeClient = sdk.createClient({
    baseUrl: pending.homeserverUrl,
    accessToken: tokens.access_token,
  });
  const whoami = await probeClient.whoami();
  if (!whoami.user_id) {
    throw new Error('Homeserver did not return a valid Matrix user ID.');
  }

  return {
    userId: whoami.user_id,
    homeserverUrl: pending.homeserverUrl,
    accessToken: tokens.access_token,
    refreshToken: tokens.refresh_token,
    deviceId: whoami.device_id || pending.deviceId,
    createdAt: Date.now(),
    oidc: {
      clientId: pending.clientId,
      issuer: pending.metadata.issuer,
      tokenEndpoint: pending.metadata.token_endpoint,
      revocationEndpoint: pending.metadata.revocation_endpoint,
      accountManagementUri: pending.metadata.account_management_uri,
    },
  };
}
