import { discoverHomeserver } from './client';
import { extractTermsPolicies, type TermsPolicy } from '@/domain/registrationTerms';
import type { StoredSession } from '@/storage/haloDb';

export type RegisterResult =
  | { kind: 'complete'; session: StoredSession }
  | { kind: 'terms'; session: string; policies: TermsPolicy[] }
  | { kind: 'email'; session: string; sid: string; clientSecret: string; email: string };

interface RegisterAuthPayload {
  type: string;
  session: string;
  token?: string;
  threepid_creds?: { sid: string; client_secret: string };
}

interface RegisterChallenge {
  session?: string;
  completed?: string[];
  flows?: Array<{ stages: string[] }>;
  params?: Record<string, unknown>;
}

const SUPPORTED_STAGES = new Set([
  'm.login.dummy',
  'm.login.registration_token',
  'm.login.terms',
  'm.login.email.identity',
]);

export async function checkUsernameAvailable(homeserverUrl: string, username: string): Promise<boolean> {
  const { baseUrl } = await discoverHomeserver(homeserverUrl);
  const resp = await fetch(
    `${baseUrl}/_matrix/client/v3/register/available?username=${encodeURIComponent(username.trim())}`,
  );
  if (!resp.ok) return false;
  const json = (await resp.json()) as { available?: boolean };
  return json.available === true;
}

export async function requestRegistrationEmailToken(
  baseUrl: string,
  email: string,
  clientSecret: string,
  sendAttempt = 1,
): Promise<{ sid: string }> {
  const cleanBase = baseUrl.replace(/\/+$/, '');
  const resp = await fetch(`${cleanBase}/_matrix/client/v3/register/email/requestToken`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      client_secret: clientSecret,
      email: email.trim(),
      send_attempt: sendAttempt,
    }),
  });
  if (!resp.ok) {
    const err = (await resp.json().catch(() => ({}))) as { error?: string };
    throw new Error(err.error || `Could not send verification email (${resp.status}).`);
  }
  const json = (await resp.json()) as { sid?: string };
  if (!json.sid) throw new Error('Homeserver did not return an email verification session ID.');
  return { sid: json.sid };
}

function makeClientSecret(): string {
  const bytes = new Uint8Array(18);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

async function parseCompleteSession(resp: Response, baseUrl: string): Promise<StoredSession> {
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

export async function registerAccount(params: {
  homeserverUrl: string;
  username: string;
  password: string;
  registrationToken?: string;
  email?: string;
  auth?: RegisterAuthPayload;
}): Promise<RegisterResult> {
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
    body: JSON.stringify(params.auth ? { ...body, auth: params.auth } : body),
  });

  // Drive any non-interactive stages (dummy, token) in a bounded loop until done or interactive stage needed.
  for (let attempt = 0; attempt < 6; attempt++) {
    if (resp.ok) {
      return { kind: 'complete', session: await parseCompleteSession(resp, baseUrl) };
    }
    if (resp.status !== 401) {
      const err = (await resp.json().catch(() => ({}))) as { error?: string };
      throw new Error(err.error || `Registration failed (${resp.status}).`);
    }

    const challenge = (await resp.json()) as RegisterChallenge;
    const session = challenge.session;
    const flows = challenge.flows ?? [];
    const completed = new Set(challenge.completed ?? []);
    if (!session) throw new Error('Registration challenge missing session.');

    const supportedFlow = flows.find((f) =>
      f.stages.every((s) => {
        if (completed.has(s)) return true;
        if (!SUPPORTED_STAGES.has(s)) return false;
        if (s === 'm.login.registration_token') return Boolean(params.registrationToken?.trim());
        if (s === 'm.login.email.identity') return Boolean(params.email?.trim());
        return true;
      }),
    );

    if (!supportedFlow) {
      const needsEmail = flows.some((f) => f.stages.includes('m.login.email.identity'));
      const needsToken = flows.some((f) => f.stages.includes('m.login.registration_token'));
      if (needsEmail && !params.email?.trim()) {
        throw new Error('This homeserver requires an email address to register.');
      }
      if (needsToken && !params.registrationToken?.trim()) {
        throw new Error('This homeserver requires a registration token.');
      }
      throw new Error('This homeserver requires registration steps not supported in-app (e.g. CAPTCHA).');
    }

    const nextStage = supportedFlow.stages.find((s) => !completed.has(s));
    if (!nextStage) {
      throw new Error('Registration challenge did not advance.');
    }

    if (nextStage === 'm.login.terms') {
      const policies = extractTermsPolicies(challenge.params);
      if (!policies) {
        throw new Error('Homeserver terms of service are missing or contain an insecure (non-HTTPS) link.');
      }
      return { kind: 'terms', session, policies };
    }

    if (nextStage === 'm.login.email.identity') {
      const email = params.email?.trim();
      if (!email) throw new Error('This homeserver requires an email address to register.');
      const clientSecret = makeClientSecret();
      const { sid } = await requestRegistrationEmailToken(baseUrl, email, clientSecret);
      return { kind: 'email', session, sid, clientSecret, email };
    }

    const auth: RegisterAuthPayload =
      nextStage === 'm.login.registration_token'
        ? { type: nextStage, token: params.registrationToken!.trim(), session }
        : { type: nextStage, session };

    resp = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ...body, auth }),
    });
  }

  throw new Error('Registration exceeded maximum verification steps.');
}
