import { useState } from 'react';
import { Copy, KeyRound } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { IdentityError } from '@/matrix/identity';
import { useAuthStore } from '@/stores/authStore';

function describeError(err: unknown, passwordWasWrong: boolean): string {
  switch (err instanceof IdentityError ? err.code : 'failed') {
    case 'incomplete':
      return 'Your identity was replaced, but Halo couldn’t confirm that the new recovery key works. Save it anyway. If Settings offers “Finish setup”, use it: it gives you another key, which replaces this one.';
    case 'unsupportedAuth':
      return 'Your server wants a confirmation that Halo Web doesn’t support. Reset your encryption keys in Halo on iPhone.';
    case 'cryptoNotReady':
      return 'Encryption isn’t ready. Reload Halo and try again.';
    case 'offline':
      return 'Couldn’t reach the server. Try again.';
    case 'busy':
      return 'Your recovery key is already in use. Wait a moment and try again.';
    case 'cancelled':
      return passwordWasWrong ? 'That password isn’t right. Nothing was changed.' : 'The reset was cancelled. Nothing was changed.';
    default:
      return 'The reset couldn’t be finished. Try again.';
  }
}

/** Replaces the account's encryption identity, for someone who lost the recovery key and every verified device. */
export function IdentityResetSection({ onChanged }: { onChanged: () => void }) {
  const oidc = useAuthStore((state) => Boolean(state.session?.oidc));
  const [open, setOpen] = useState(false);
  const [confirmation, setConfirmation] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [newKey, setNewKey] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function reset() {
    setBusy(true);
    setNotice(null);
    setError(null);
    let key: string | null = null;
    let passwordWasWrong = false;
    try {
      key = await haloMatrix.createRecoveryKey();
      await haloMatrix.resetIdentity(key, async (previousWasWrong) => {
        passwordWasWrong = previousWasWrong;
        return previousWasWrong ? null : password || null;
      });
      setNewKey(key);
      setConfirmation('');
      setNotice('Encryption identity reset. Save your new recovery key now.');
    } catch (err) {
      // The identity is already replaced then, and only this page knows the key that may open it.
      if (err instanceof IdentityError && err.code === 'incomplete') {
        setNewKey(key);
        setConfirmation('');
      }
      setError(describeError(err, passwordWasWrong));
    } finally {
      setPassword('');
      setBusy(false);
      onChanged();
    }
  }

  return (
    <section className="space-y-2 pt-2 border-t border-[var(--halo-border)]">
      <Button size="small" variant="danger" disabled={busy} onClick={() => setOpen((shown) => !shown)}>
        <KeyRound className="h-3.5 w-3.5" /> Reset Encryption Identity
      </Button>
      {open && (
        <div className="space-y-2 rounded-lg border border-[var(--halo-danger)]/40 bg-[var(--halo-danger)]/5 p-3">
          <div className="space-y-1 text-[var(--halo-danger)]">
            <p>Use this only if you have lost your recovery key and have no other verified device.</p>
            <ul className="list-disc space-y-1 pl-4">
              <li>
                Your message backup is deleted for good, and your old recovery key stops working. Messages that only the backup could
                open can’t be read again on any device.
              </li>
              <li>Your other signed-in devices become unverified, and your contacts see that your identity changed.</li>
            </ul>
          </div>
          <Input
            value={confirmation}
            onChange={(e) => setConfirmation(e.target.value)}
            placeholder="Type RESET to confirm"
            aria-label="Type RESET to confirm"
            className="h-8 text-xs"
          />
          {!oidc && (
            <Input
              type="password"
              autoComplete="current-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="Current password"
              aria-label="Current password"
              className="h-8 text-xs"
            />
          )}
          <Button
            size="small"
            variant="danger"
            disabled={busy || confirmation !== 'RESET' || (!oidc && !password)}
            onClick={() => void reset()}
          >
            Reset Identity &amp; Generate Key
          </Button>
          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
          {newKey && (
            <div className="space-y-1.5 rounded border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] p-2">
              <div className="font-semibold">New recovery key (save it now)</div>
              <div className="flex items-center gap-2">
                <code role="group" aria-label="New recovery key" className="font-mono text-[11px] break-all flex-1">{newKey}</code>
                <Button
                  size="small"
                  variant="secondary"
                  onClick={async () => {
                    try {
                      await navigator.clipboard.writeText(newKey);
                      setNotice('Recovery key copied.');
                    } catch {
                      setNotice('Copying didn’t work. Select the key instead.');
                    }
                  }}
                >
                  <Copy className="h-3 w-3" /> Copy
                </Button>
              </div>
            </div>
          )}
          {notice && <p role="status" className="text-[var(--halo-text-secondary)]">{notice}</p>}
        </div>
      )}
    </section>
  );
}
