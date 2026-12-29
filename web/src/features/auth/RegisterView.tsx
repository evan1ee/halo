import { useState, type FormEvent } from 'react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { checkUsernameAvailable, registerAccount } from '@/matrix/registration';
import { useAuthStore } from '@/stores/authStore';

interface RegisterViewProps {
  onBackToLogin: () => void;
}

export function RegisterView({ onBackToLogin }: RegisterViewProps) {
  const { completeSession } = useAuthStore();
  const [homeserverUrl, setHomeserverUrl] = useState('https://matrix.org');
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [token, setToken] = useState('');
  const [available, setAvailable] = useState<boolean | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleCheck() {
    if (!username.trim()) return;
    setAvailable(await checkUsernameAvailable(homeserverUrl, username));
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
      const session = await registerAccount({
        homeserverUrl,
        username,
        password,
        registrationToken: token || undefined,
      });
      await completeSession(session);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Registration failed.');
    } finally {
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
          <Input value={token} onChange={(e) => setToken(e.target.value)} placeholder="Registration token (if required)" />
          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
          <Button type="submit" variant="accent" className="w-full" disabled={busy}>
            {busy ? 'Creating account…' : 'Create Account'}
          </Button>
          <Button type="button" variant="ghost" className="w-full" onClick={onBackToLogin}>
            Back to Sign In
          </Button>
        </form>
      </div>
    </div>
  );
}
