import { useEffect, useState } from 'react';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { failure, success, type Notice } from './notice';
import { NoticeText, SettingsGroup, SettingsRow, SettingsSwitch } from './SettingsControls';

type InviteBlocking = 'checking' | 'unsupported' | 'unknown' | 'allowed' | 'blocked';

const INVITE_NOTES: Record<InviteBlocking, string> = {
  checking: 'Checking what your server supports…',
  unsupported: 'Your server doesn’t support this yet.',
  unknown: 'Your server couldn’t be asked. Open Settings again to retry.',
  allowed: 'Anyone can invite you.',
  blocked: 'Nobody can send you a new invitation.',
};

/** Matrix 1.18 (MSC4380): the server turns invitations away itself. */
async function readInviteBlocking(userId: string): Promise<InviteBlocking> {
  const client = haloMatrix.getClient();
  if (!client) return 'unknown';
  const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
  const token = client.getAccessToken();
  const headers: HeadersInit = token ? { Authorization: `Bearer ${token}` } : {};
  const versionsResp = await fetch(`${baseUrl}/_matrix/client/versions`, { headers });
  if (!versionsResp.ok) return 'unknown';
  const versions = (await versionsResp.json()) as { versions?: string[]; unstable_features?: Record<string, boolean> };
  const supported =
    (versions.versions ?? []).some((v) => /^v1\.(1[89]|[2-9]\d)/.test(v)) || versions.unstable_features?.['org.matrix.msc4380.stable'] === true;
  if (!supported) return 'unsupported';
  const resp = await fetch(`${baseUrl}/_matrix/client/v3/user/${encodeURIComponent(userId)}/account_data/m.invite_permission_config`, { headers });
  // Never set on this account.
  if (resp.status === 404) return 'allowed';
  if (!resp.ok) return 'unknown';
  return ((await resp.json()) as { default_action?: string }).default_action === 'block' ? 'blocked' : 'allowed';
}

export function PrivacyPage() {
  const { session, preferences, updatePreferences } = useAuthStore();
  const userId = session?.userId ?? '';
  const [invites, setInvites] = useState<InviteBlocking>('checking');
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<Notice | null>(null);

  useEffect(() => {
    if (!userId) return;
    let active = true;
    readInviteBlocking(userId).then(
      (state) => active && setInvites(state),
      () => active && setInvites('unknown'),
    );
    return () => {
      active = false;
    };
  }, [userId]);

  async function setBlocking(block: boolean) {
    setBusy(true);
    setNotice(null);
    try {
      const client = haloMatrix.getClient();
      if (!client) throw new Error('Halo isn’t connected.');
      await client.setAccountData('m.invite_permission_config' as never, (block ? { default_action: 'block' } : {}) as never);
      setInvites(block ? 'blocked' : 'allowed');
      setNotice(success(block ? 'New invitations are now blocked.' : 'New invitations are now allowed.'));
    } catch (err) {
      setNotice(failure(err, 'Could not update invite blocking.'));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <SettingsGroup title="Invitations" note={INVITE_NOTES[invites]}>
        {invites === 'allowed' || invites === 'blocked' ? (
          <SettingsSwitch label="Block new invitations" checked={invites === 'blocked'} disabled={busy} onChange={(block) => void setBlocking(block)} />
        ) : (
          <SettingsRow label="Block new invitations">
            <span className="text-sm text-[var(--halo-text-secondary)]">{invites === 'checking' ? 'Checking…' : 'Unavailable'}</span>
          </SettingsRow>
        )}
      </SettingsGroup>
      <SettingsGroup title="Link previews" note="Your server loads the page for you, so it learns which links you see, in encrypted chats too if you allow it there.">
        <SettingsSwitch
          label="Show link previews"
          checked={preferences.linkPreviewsEnabled}
          onChange={(linkPreviewsEnabled) => void updatePreferences({ linkPreviewsEnabled })}
        />
        <SettingsSwitch
          label="Also in encrypted chats"
          disabled={!preferences.linkPreviewsEnabled}
          checked={preferences.linkPreviewsInEncrypted}
          onChange={(linkPreviewsInEncrypted) => void updatePreferences({ linkPreviewsInEncrypted })}
        />
      </SettingsGroup>
      <NoticeText notice={notice} />
    </>
  );
}
