import { useState } from 'react';
import { UserX } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { failure, type Notice } from './notice';
import { NoticeText, SettingsAction, SettingsGroup } from './SettingsControls';

export function DeactivateAccountSection() {
  const { session, logout } = useAuthStore();
  const userId = session?.userId ?? '';
  const [open, setOpen] = useState(false);
  const [confirmation, setConfirmation] = useState('');
  const [password, setPassword] = useState('');
  const [erase, setErase] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<Notice | null>(null);

  async function deactivate() {
    const client = haloMatrix.getClient();
    if (!client || confirmation !== userId || !password) return;
    setBusy(true);
    setNotice(null);
    try {
      const token = client.getAccessToken();
      const post = (body: object) =>
        fetch(`${client.getHomeserverUrl().replace(/\/+$/, '')}/_matrix/client/v3/account/deactivate`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
          body: JSON.stringify(body),
        });
      const first = await post({ erase });
      if (first.status === 401) {
        const challenge = (await first.json()) as { session?: string };
        const second = await post({
          erase,
          auth: { type: 'm.login.password', session: challenge.session, identifier: { type: 'm.id.user', user: userId }, password },
        });
        if (!second.ok) throw new Error('Password incorrect or deactivation refused.');
      } else if (!first.ok) {
        throw new Error(`Deactivation failed (${first.status}).`);
      }
      await logout();
    } catch (err) {
      setNotice(failure(err, 'Could not deactivate account.'));
    } finally {
      setBusy(false);
    }
  }

  // The account's own website does this for an account that signs in there.
  if (session?.oidc) return null;

  return (
    <SettingsGroup>
      <SettingsAction danger icon={UserX} label="Deactivate Account" expanded={open} onClick={() => setOpen((shown) => !shown)} />
      {open && (
        <div className="space-y-3 p-4 text-sm">
          <p className="text-[var(--halo-danger)]">This permanently deactivates your Matrix account. It can’t be undone.</p>
          <label className="flex min-h-9 cursor-pointer items-center gap-2.5">
            <input type="checkbox" checked={erase} onChange={(e) => setErase(e.target.checked)} className="h-4 w-4 accent-[var(--halo-paper-own)]" />
            Erase my messages and data
          </label>
          <label className="block space-y-1">
            <span className="text-[13px] break-all text-[var(--halo-text-secondary)]">Type {userId} to confirm</span>
            <Input value={confirmation} onChange={(e) => setConfirmation(e.target.value)} autoComplete="off" className="bg-[var(--halo-bg-primary)]" />
          </label>
          <label className="block space-y-1">
            <span className="text-[13px] text-[var(--halo-text-secondary)]">Current password</span>
            <Input
              type="password"
              autoComplete="current-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className="bg-[var(--halo-bg-primary)]"
            />
          </label>
          <Button size="compact" variant="danger" disabled={busy || confirmation !== userId || !password} onClick={() => void deactivate()}>
            Permanently Deactivate
          </Button>
          <NoticeText notice={notice} />
        </div>
      )}
    </SettingsGroup>
  );
}
