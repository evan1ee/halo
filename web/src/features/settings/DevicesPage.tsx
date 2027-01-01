import { useState, type FormEvent } from 'react';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { formatRelativeTime } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import type { DeviceTrust, ManagedDevice } from '@/matrix/devices';
import { failure, success, type Notice } from './notice';
import { NoticeText, SettingsGroup } from './SettingsControls';

const TRUST: Record<DeviceTrust, { tone: 'success' | 'warning' | 'neutral'; label: string }> = {
  verified: { tone: 'success', label: 'Verified' },
  unverified: { tone: 'warning', label: 'Unverified' },
  unknown: { tone: 'neutral', label: 'Unknown' },
};

export function DevicesPage({ devices, userId, onChanged }: {
  /** `undefined` while loading, `null` when the server couldn't be asked. */
  devices: ManagedDevice[] | null | undefined;
  userId: string;
  onChanged: () => Promise<void>;
}) {
  const [editing, setEditing] = useState<{ deviceId: string; kind: 'rename' | 'password'; draft: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<Notice | null>(null);

  async function run(work: () => Promise<Notice | null>, fallback: string) {
    setBusy(true);
    setNotice(null);
    try {
      setNotice(await work());
    } catch (err) {
      setNotice(failure(err, fallback));
    } finally {
      setBusy(false);
    }
  }

  const verify = (deviceId: string) =>
    void run(async () => {
      await haloMatrix.requestDeviceVerification(userId, deviceId);
      return null;
    }, 'Unable to start device verification.');

  const rename = (deviceId: string, name: string) =>
    void run(async () => {
      await haloMatrix.renameDevice(deviceId, name);
      setEditing(null);
      await onChanged();
      return success('Device renamed.');
    }, 'Could not rename device.');

  const signOut = (deviceId: string, password?: string) =>
    void run(async () => {
      const { needsPassword } = await haloMatrix.signOutDevice(deviceId, password);
      if (needsPassword) {
        setEditing({ deviceId, kind: 'password', draft: '' });
        return null;
      }
      setEditing(null);
      await onChanged();
      return success('Device signed out.');
    }, 'Could not sign out device.');

  if (devices === undefined) return <p role="status" className="px-4 text-sm text-[var(--halo-text-secondary)]">Loading your devices…</p>;
  if (devices === null) return <NoticeText notice={{ ok: false, text: 'Your devices couldn’t be loaded. Open Settings again to retry.' }} />;

  function card(device: ManagedDevice) {
    const edit = editing?.deviceId === device.deviceId ? editing : null;
    const label = edit?.kind === 'password' ? 'Confirm account password' : 'New device name';
    return (
      <div key={device.deviceId} className="space-y-2 px-4 py-3">
        <div className="flex items-center gap-3">
          <div className="min-w-0 flex-1">
            <div className="truncate text-[15px] font-medium">{device.displayName}</div>
            <div className="truncate text-[13px] text-[var(--halo-text-secondary)]">
              {device.lastSeenTs ? `${formatRelativeTime(device.lastSeenTs)} · ` : ''}
              <span className="font-mono text-xs select-text">{device.deviceId}</span>
            </div>
          </div>
          <HaloPill tone={TRUST[device.trust].tone}>{TRUST[device.trust].label}</HaloPill>
        </div>
        {edit ? (
          <form
            className="flex flex-wrap items-center gap-2"
            onSubmit={(event: FormEvent) => {
              event.preventDefault();
              if (edit.kind === 'rename') rename(device.deviceId, edit.draft);
              else signOut(device.deviceId, edit.draft);
            }}
          >
            <Input
              autoFocus
              type={edit.kind === 'password' ? 'password' : 'text'}
              autoComplete={edit.kind === 'password' ? 'current-password' : 'off'}
              value={edit.draft}
              onChange={(e) => setEditing({ ...edit, draft: e.target.value })}
              placeholder={label}
              aria-label={label}
              className="min-w-40 flex-1 bg-[var(--halo-bg-primary)]"
            />
            <Button
              type="submit"
              size="compact"
              variant={edit.kind === 'password' ? 'danger' : 'accent'}
              disabled={busy || !(edit.kind === 'password' ? edit.draft : edit.draft.trim())}
            >
              {edit.kind === 'password' ? 'Sign out' : 'Save'}
            </Button>
            <Button type="button" size="compact" variant="ghost" disabled={busy} onClick={() => setEditing(null)}>
              Cancel
            </Button>
          </form>
        ) : (
          <div className="flex flex-wrap gap-2">
            {!device.isCurrent && device.trust === 'unverified' && (
              <Button size="compact" variant="secondary" disabled={busy} onClick={() => verify(device.deviceId)}>Verify</Button>
            )}
            <Button
              size="compact"
              variant="secondary"
              disabled={busy}
              onClick={() => setEditing({ deviceId: device.deviceId, kind: 'rename', draft: device.displayName })}
            >
              Rename
            </Button>
            {!device.isCurrent && (
              <Button size="compact" variant="secondary" disabled={busy} onClick={() => signOut(device.deviceId)} className="text-[var(--halo-danger)]">
                Sign out
              </Button>
            )}
          </div>
        )}
      </div>
    );
  }

  const current = devices.filter((d) => d.isCurrent);
  const others = devices.filter((d) => !d.isCurrent);
  return (
    <>
      <NoticeText notice={notice} />
      {current.length > 0 && <SettingsGroup title="This browser">{current.map(card)}</SettingsGroup>}
      {others.length > 0 && (
        <SettingsGroup title={`Other devices (${others.length})`} note="Sign out any device you don’t recognise, then change your password.">
          {others.map(card)}
        </SettingsGroup>
      )}
    </>
  );
}
