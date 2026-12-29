import { useState, type FormEvent } from 'react';
import { Eye, EyeOff, Lock, Moon, Server, ShieldCheck, Sun } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { beginOidcLogin } from '@/matrix/oidc';
import { useAuthStore } from '@/stores/authStore';

export function LoginView({ onRegister }: { onRegister?: () => void } = {}) {
  const { login, syncState, error, resolvedTheme, updatePreferences } = useAuthStore();
  const [homeserverUrl, setHomeserverUrl] = useState('https://matrix.org');
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [localError, setLocalError] = useState<string | null>(null);
  const [oidcBusy, setOidcBusy] = useState(false);

  const isConnecting = syncState === 'connecting' || oidcBusy;

  async function handleOidcLogin() {
    setLocalError(null);
    if (!homeserverUrl.trim()) {
      setLocalError('Please enter your homeserver URL first.');
      return;
    }
    setOidcBusy(true);
    try {
      const redirectUri = `${window.location.origin}/auth/callback`;
      const { authorizationUrl } = await beginOidcLogin(homeserverUrl.trim(), redirectUri);
      window.location.assign(authorizationUrl);
    } catch (err) {
      setLocalError(err instanceof Error ? err.message : 'Unable to start SSO / OIDC sign-in.');
      setOidcBusy(false);
    }
  }

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    setLocalError(null);
    if (!homeserverUrl.trim() || !username.trim() || !password) {
      setLocalError('Please fill in homeserver, username, and password.');
      return;
    }
    try {
      await login({
        homeserverUrl: homeserverUrl.trim(),
        username: username.trim(),
        password,
        deviceDisplayName: 'Halo Web',
      });
    } catch (err) {
      setLocalError(err instanceof Error ? err.message : 'Unable to sign in.');
    }
  }

  const toggleTheme = () => {
    const next = resolvedTheme === 'dark' ? 'light' : 'dark';
    void updatePreferences({ theme: next });
  };

  return (
    <div className="h-full overflow-y-auto flex flex-col items-center justify-center bg-[var(--halo-bg-primary)] px-4 py-10 relative">
      <div aria-hidden="true" className="pointer-events-none absolute inset-0 overflow-hidden">
        <div
          className="absolute -top-40 left-1/2 -translate-x-1/2 h-[420px] w-[420px] rounded-full opacity-20 blur-3xl"
          style={{
            background: 'radial-gradient(circle, #5B4BDB 0%, #007AFF 45%, transparent 70%)',
          }}
        />
      </div>

      <div className="absolute top-4 right-4 z-20">
        <Button variant="ghost" size="icon" onClick={toggleTheme} aria-label="Toggle theme">
          {resolvedTheme === 'dark' ? <Sun className="h-4 w-4" /> : <Moon className="h-4 w-4" />}
        </Button>
      </div>

      <div className="w-full max-w-[420px] rounded-[var(--halo-radius-sheet)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-7 shadow-xl relative z-10">
        <div className="flex flex-col items-center text-center mb-6">
          <img src="/halo-mark.svg" alt="Halo" className="h-14 w-14 rounded-2xl mb-3 shadow-md" />
          <h1 className="text-2xl font-semibold tracking-tight">Sign in to Halo</h1>
          <p className="text-sm text-[var(--halo-text-secondary)] mt-1">
            Unified Matrix messaging, E2EE, and Halo interactive experiences across iOS &amp; Web.
          </p>
        </div>

        <form onSubmit={handleSubmit} className="space-y-4">
          <div className="space-y-1.5">
            <label htmlFor="homeserver" className="text-xs font-medium text-[var(--halo-text-secondary)] flex items-center gap-1.5">
              <Server className="h-3.5 w-3.5" /> Homeserver
            </label>
            <Input
              id="homeserver"
              value={homeserverUrl}
              onChange={(e) => setHomeserverUrl(e.target.value)}
              placeholder="https://matrix.org or http://127.0.0.1:8008"
              autoComplete="url"
              disabled={isConnecting}
            />
            <div className="flex flex-wrap gap-1.5 pt-1">
              <button
                type="button"
                onClick={() => setHomeserverUrl('https://matrix.org')}
                className="text-[11px] px-2 py-0.5 rounded-full bg-[var(--halo-secondary-bg)] text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
              >
                matrix.org
              </button>
              <button
                type="button"
                onClick={() => setHomeserverUrl('http://127.0.0.1:8008')}
                className="text-[11px] px-2 py-0.5 rounded-full bg-[var(--halo-secondary-bg)] text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
              >
                Local Synapse (:8008)
              </button>
            </div>
          </div>

          <div className="space-y-1.5">
            <label htmlFor="username" className="text-xs font-medium text-[var(--halo-text-secondary)]">
              Username or Matrix ID
            </label>
            <Input
              id="username"
              value={username}
              onChange={(e) => setUsername(e.target.value)}
              placeholder="@alice:halo.localhost"
              autoComplete="username"
              disabled={isConnecting}
            />
          </div>

          <div className="space-y-1.5">
            <label htmlFor="password" className="text-xs font-medium text-[var(--halo-text-secondary)]">
              Password
            </label>
            <div className="relative">
              <Input
                id="password"
                type={showPassword ? 'text' : 'password'}
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••"
                autoComplete="current-password"
                disabled={isConnecting}
                className="pr-10"
              />
              <button
                type="button"
                onClick={() => setShowPassword((prev) => !prev)}
                aria-label={showPassword ? 'Hide password' : 'Show password'}
                className="absolute right-2.5 top-1/2 -translate-y-1/2 text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] p-1 rounded cursor-pointer"
              >
                {showPassword ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
              </button>
            </div>
          </div>

          {(localError || error) && (
            <div
              role="alert"
              className="rounded-[var(--halo-radius-medium)] border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3.5 py-2.5 text-xs text-[var(--halo-danger)]"
            >
              {localError || error}
            </div>
          )}

          <Button type="submit" variant="accent" className="w-full" disabled={isConnecting}>
            {syncState === 'connecting' ? 'Connecting & initializing E2EE…' : 'Sign in'}
          </Button>

          <div className="flex items-center gap-2 text-[11px] text-[var(--halo-text-secondary)]">
            <div className="h-px flex-1 bg-[var(--halo-border)]" />
            <span>or</span>
            <div className="h-px flex-1 bg-[var(--halo-border)]" />
          </div>

          <Button
            type="button"
            variant="secondary"
            className="w-full"
            disabled={isConnecting}
            onClick={() => void handleOidcLogin()}
          >
            {oidcBusy ? 'Redirecting to SSO / OIDC…' : 'Sign in with SSO / OIDC'}
          </Button>
          {onRegister && (
            <Button
              type="button"
              variant="ghost"
              className="w-full"
              disabled={isConnecting}
              onClick={onRegister}
            >
              Create an account
            </Button>
          )}
        </form>

        <div className="mt-6 pt-4 border-t border-[var(--halo-border)] flex items-center justify-center gap-4 text-[11px] text-[var(--halo-text-secondary)]">
          <span className="inline-flex items-center gap-1">
            <Lock className="h-3 w-3 text-[var(--halo-success)]" /> Rust WASM E2EE
          </span>
          <span className="inline-flex items-center gap-1">
            <ShieldCheck className="h-3 w-3 text-[var(--halo-accent)]" /> iOS Protocol Parity
          </span>
        </div>
      </div>
    </div>
  );
}
