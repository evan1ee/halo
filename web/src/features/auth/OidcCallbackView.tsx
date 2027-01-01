import { useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { AppIcon } from '@/components/AppIcon';
import { Button } from '@/components/ui/button';
import { completeOidcCallback } from '@/matrix/oidc';
import { useAuthStore } from '@/stores/authStore';

export function OidcCallbackView() {
  const navigate = useNavigate();
  const completeSession = useAuthStore((s) => s.completeSession);
  const [error, setError] = useState<string | null>(null);
  const startedRef = useRef(false);

  useEffect(() => {
    if (startedRef.current) return;
    startedRef.current = true;
    const search = new URLSearchParams(window.location.search);
    const hash = window.location.hash ? new URLSearchParams(window.location.hash.replace(/^#/, '')) : undefined;
    void completeOidcCallback(search, hash)
      .then((session) => completeSession(session))
      .then(() => {
        navigate('/', { replace: true });
      })
      .catch((err: unknown) => {
        setError(err instanceof Error ? err.message : 'Unable to complete SSO / OIDC sign-in.');
      });
  }, [completeSession, navigate]);

  return (
    <div className="flex h-full items-center justify-center bg-[var(--halo-bg-primary)] px-4">
      <div className="w-full max-w-[400px] rounded-[var(--halo-radius-sheet)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-6 text-center space-y-4">
        <AppIcon className="h-14 w-14 mx-auto" />
        {error ? (
          <>
            <h1 className="text-lg font-semibold">Sign-in failed</h1>
            <p role="alert" className="text-xs text-[var(--halo-danger)]">{error}</p>
            <Button variant="accent" className="w-full" onClick={() => navigate('/login', { replace: true })}>
              Back to sign in
            </Button>
          </>
        ) : (
          <>
            <h1 className="text-lg font-semibold">Completing sign-in…</h1>
            <p className="text-xs text-[var(--halo-text-secondary)]">
              Exchanging authorization code and initializing E2EE.
            </p>
          </>
        )}
      </div>
    </div>
  );
}
