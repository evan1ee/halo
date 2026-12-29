import { useState, type FormEvent } from 'react';
import { ExternalLink } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { beginOidcLogin } from '@/matrix/oidc';
import { checkUsernameAvailable, registerAccount, type RegisterResult } from '@/matrix/registration';
import { useAuthStore } from '@/stores/authStore';

interface RegisterViewProps {
  onBackToLogin: () => void;
}

export function RegisterView({ onBackToLogin }: RegisterViewProps) {
  const { completeSession } = useAuthStore();
  const [homeserverUrl, setHomeserverUrl] = useState('https://matrix.org');
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [email, setEmail] = useState('');
  const [token, setToken] = useState('');
  const [available, setAvailable] = useState<boolean | null>(null);
  const [pendingStep, setPendingStep] = useState<Exclude<RegisterResult, { kind: 'complete' }> | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleCheck() {
    if (!username.trim()) return;
    setAvailable(await checkUsernameAvailable(homeserverUrl, username));
  }

  async function handleResult(result: RegisterResult) {
    if (result.kind === 'complete') {
      setPendingStep(null);
      await completeSession(result.session);
      return;
    }
    setPendingStep(result);
  }

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    if (password.length < 8) {
      setError('Password must be at least 8 characters.');
      return;
    }
    setBusy(true);
    try {
      const result = await registerAccount({
        homeserverUrl,
        username,
        password,
        email: email || undefined,
        registrationToken: token || undefined,
      });
      await handleResult(result);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Registration failed.');
    } finally {
      setBusy(false);
    }
  }

  async function handleAcceptTerms() {
    if (pendingStep?.kind !== 'terms') return;
    setBusy(true);
    setError(null);
    try {
      const result = await registerAccount({
        homeserverUrl,
        username,
        password,
        email: email || undefined,
        registrationToken: token || undefined,
        auth: { type: 'm.login.terms', session: pendingStep.session },
      });
      await handleResult(result);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not accept terms.');
    } finally {
      setBusy(false);
    }
  }

  async function handleConfirmEmail() {
    if (pendingStep?.kind !== 'email') return;
    setBusy(true);
    setError(null);
    try {
      const result = await registerAccount({
        homeserverUrl,
        username,
        password,
        email: email || undefined,
        registrationToken: token || undefined,
        auth: {
          type: 'm.login.email.identity',
          session: pendingStep.session,
          threepid_creds: { sid: pendingStep.sid, client_secret: pendingStep.clientSecret },
        },
      });
      await handleResult(result);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Email not yet verified. Click the link in your inbox first.');
    } finally {
      setBusy(false);
    }
  }

  async function handleOidcCreate() {
    setError(null);
    if (!homeserverUrl.trim()) {
      setError('Please enter your homeserver URL first.');
      return;
    }
    setBusy(true);
    try {
      const redirectUri = `${window.location.origin}/auth/callback`;
      const { authorizationUrl } = await beginOidcLogin(homeserverUrl.trim(), redirectUri, 'create');
      window.location.assign(authorizationUrl);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to start SSO / OIDC registration.');
      setBusy(false);
    }
  }

  return (
    <div className="h-full overflow-y-auto flex flex-col items-center justify-center bg-[var(--halo-bg-primary)] px-4 py-10">
      <div className="w-full max-w-[420px] rounded-[var(--halo-radius-sheet)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-7 shadow-xl space-y-5">
        <div className="text-center">
          <h1 className="text-xl font-semibold">Create Account</h1>
          <p className="text-xs text-[var(--halo-text-secondary)] mt-1">
            Register a new Matrix account on your homeserver.
          </p>
        </div>

        {pendingStep?.kind === 'terms' ? (
          <div className="space-y-3 text-xs">
            <p className="font-medium">Review and accept the homeserver terms to continue:</p>
            <ul className="space-y-1.5 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3">
              {pendingStep.policies.map((p) => (
                <li key={p.key}>
                  <a
                    href={p.url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="inline-flex items-center gap-1 text-[var(--halo-accent)] hover:underline"
                  >
                    {p.name} <ExternalLink className="h-3 w-3" />
                  </a>
                </li>
              ))}
            </ul>
            {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
            <Button variant="accent" className="w-full" disabled={busy} onClick={() => void handleAcceptTerms()}>
              {busy ? 'Submitting…' : 'Accept & Continue'}
            </Button>
            <Button variant="ghost" className="w-full" onClick={() => setPendingStep(null)}>
              Cancel
            </Button>
          </div>
        ) : pendingStep?.kind === 'email' ? (
          <div className="space-y-3 text-xs">
            <p className="text-[var(--halo-text-secondary)]">
              We sent a verification link to <strong className="text-[var(--halo-text-primary)]">{pendingStep.email}</strong>.
              Open the email, click the link, then continue below.
            </p>
            {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
            <Button variant="accent" className="w-full" disabled={busy} onClick={() => void handleConfirmEmail()}>
              {busy ? 'Checking verification…' : "I've verified my email, Continue"}
            </Button>
            <Button variant="ghost" className="w-full" onClick={() => setPendingStep(null)}>
              Cancel
            </Button>
          </div>
        ) : (
          <form onSubmit={handleSubmit} className="space-y-3.5 text-xs">
            <Input value={homeserverUrl} onChange={(e) => setHomeserverUrl(e.target.value)} placeholder="Homeserver URL" />
            <div className="flex gap-2">
              <Input
                value={username}
                onChange={(e) => {
                  setUsername(e.target.value);
                  setAvailable(null);
                }}
                placeholder="Username (localpart)"
                className="flex-1"
              />
              <Button type="button" variant="secondary" size="compact" onClick={() => void handleCheck()}>
                Check
              </Button>
            </div>
            {available === true && <p className="text-[var(--halo-success)]">Username is available.</p>}
            {available === false && <p className="text-[var(--halo-danger)]">Username is unavailable.</p>}
            <Input type="password" value={password} onChange={(e) => setPassword(e.target.value)} placeholder="Password (min 8 chars)" />
            <Input type="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="Email (if required by server)" />
            <Input value={token} onChange={(e) => setToken(e.target.value)} placeholder="Registration token (if required)" />
            {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
            <Button type="submit" variant="accent" className="w-full" disabled={busy}>
              {busy ? 'Creating account…' : 'Create Account'}
            </Button>
            <div className="flex items-center gap-2 text-[11px] text-[var(--halo-text-secondary)]">
              <div className="h-px flex-1 bg-[var(--halo-border)]" />
              <span>or</span>
              <div className="h-px flex-1 bg-[var(--halo-border)]" />
            </div>
            <Button type="button" variant="secondary" className="w-full" disabled={busy} onClick={() => void handleOidcCreate()}>
              Create account with SSO / OIDC
            </Button>
            <Button type="button" variant="ghost" className="w-full" onClick={onBackToLogin}>
              Back to Sign In
            </Button>
          </form>
        )}
      </div>
    </div>
  );
}
