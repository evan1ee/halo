import { discoverHomeserver } from './client';
import type { StoredSession } from '@/storage/haloDb';

export async function checkUsernameAvailable(homeserverUrl: string, username: string): Promise<boolean> {
  const { baseUrl } = await discoverHomeserver(homeserverUrl);
  const resp = await fetch(
    `${baseUrl}/_matrix/client/v3/register/available?username=${encodeURIComponent(username.trim())}`,
  );
  if (!resp.ok) return false;
  const json = (await resp.json()) as { available?: boolean };
  return json.available === true;
}

export async function registerAccount(params: {
  homeserverUrl: string;
  username: string;
  password: string;
  registrationToken?: string;
}): Promise<StoredSession> {
  const { baseUrl } = await discoverHomeserver(params.homeserverUrl);
  const url = `${baseUrl}/_matrix/client/v3/register?kind=user`;

  const body: Record<string, unknown> = {
    username: params.username.trim(),
    password: params.password,
    initial_device_display_name: 'Halo Web',
  };

  let resp = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });

  if (resp.status === 401) {
    const challenge = (await resp.json()) as {
      session?: string;
      flows?: Array<{ stages: string[] }>;
    };
    const session = challenge.session;
    const flows = challenge.flows ?? [];
    if (!session) throw new Error('Registration challenge missing session.');

    const supported = flows.find((f) =>
      f.stages.every((s) => s === 'm.login.dummy' || (s === 'm.login.registration_token' && params.registrationToken?.trim())),
    );
    if (!supported) {
      throw new Error('This homeserver requires registration steps not supported in-app (e.g. CAPTCHA or email verification).');
    }

    for (const stage of supported.stages) {
      const auth: Record<string, unknown> =
        stage === 'm.login.registration_token'
          ? { type: stage, token: params.registrationToken!.trim(), session }
          : { type: stage, session };
      resp = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ ...body, auth }),
      });
    }
  }

  if (!resp.ok) {
    const err = (await resp.json().catch(() => ({}))) as { error?: string };
    throw new Error(err.error || `Registration failed (${resp.status}).`);
  }
  const data = (await resp.json()) as { user_id?: string; access_token?: string; device_id?: string };
  if (!data.user_id || !data.access_token || !data.device_id) {
    throw new Error('Homeserver did not return a valid Matrix session.');
  }
  return {
    userId: data.user_id,
    homeserverUrl: baseUrl,
    accessToken: data.access_token,
    deviceId: data.device_id,
    createdAt: Date.now(),
  };
}
