import { useEffect, useState } from 'react';
import { Bell, Database, ExternalLink, Link2, Palette, ShieldOff, Trash2, UserX } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { HaloPill } from '@/components/ui/badge';
import { BUBBLE_THEMES } from '@/domain/appearance';
import { haloMatrix } from '@/matrix/client';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';

export function AdvancedSettingsSections({ onOpenProfile, onOpenAccounts }: { onOpenProfile: () => void; onOpenAccounts: () => void }) {
  const { session, preferences, updatePreferences, logout } = useAuthStore();
  const userId = session?.userId ?? '';

  const [inviteBlockState, setInviteBlockState] = useState<'checking' | 'unsupported' | 'allowed' | 'blocked'>('checking');
  const [keywords, setKeywords] = useState<string[]>([]);
  const [newKeyword, setNewKeyword] = useState('');
  const [searchCount, setSearchCount] = useState<number | null>(null);
  const [storageInfo, setStorageInfo] = useState<{ usage?: number; quota?: number } | null>(null);
  const [deactivateOpen, setDeactivateOpen] = useState(false);
  const [deactivateConfirm, setDeactivateConfirm] = useState('');
  const [deactivatePassword, setDeactivatePassword] = useState('');
  const [deactivateErase, setDeactivateErase] = useState(false);
  const [msg, setMsg] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    const client = haloMatrix.getClient();
    if (!client || !userId) return;
    let active = true;
    const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
    const token = client.getAccessToken();
    const headers: HeadersInit = token ? { Authorization: `Bearer ${token}` } : {};

    // Search index count
    void HaloStorage.countSearchEntries(userId).then((count) => {
      if (active) setSearchCount(count);
    });

    // Browser storage estimate
    if (navigator.storage?.estimate) {
      void navigator.storage.estimate().then((est) => {
        if (active) setStorageInfo({ usage: est.usage, quota: est.quota });
      });
    }

    // Matrix 1.18 / MSC4380 invite blocking probe
    void (async () => {
      try {
        const vResp = await fetch(`${baseUrl}/_matrix/client/versions`, { headers });
        const vJson = (await vResp.json()) as { versions?: string[]; unstable_features?: Record<string, boolean> };
        const hasV118 = (vJson.versions ?? []).some((v) => v === 'v1.18' || /^v1\.(1[89]|[2-9]\d)/.test(v));
        const hasStableFlag = vJson.unstable_features?.['org.matrix.msc4380.stable'] === true;
        if (!hasV118 && !hasStableFlag) {
          if (active) setInviteBlockState('unsupported');
          return;
        }
        const adResp = await fetch(
          `${baseUrl}/_matrix/client/v3/user/${encodeURIComponent(userId)}/account_data/m.invite_permission_config`,
          { headers },
        );
        if (!adResp.ok) {
          if (active) setInviteBlockState('allowed');
          return;
        }
        const adJson = (await adResp.json()) as { default_action?: string };
        if (active) setInviteBlockState(adJson.default_action === 'block' ? 'blocked' : 'allowed');
      } catch {
        if (active) setInviteBlockState('unsupported');
      }
    })();

    // Notification keywords
    void (async () => {
      try {
        const rResp = await fetch(`${baseUrl}/_matrix/client/v3/pushrules/`, { headers });
        if (!rResp.ok) return;
        const rJson = (await rResp.json()) as {
          global?: { content?: Array<{ rule_id: string; pattern?: string; default?: boolean; enabled?: boolean }> };
        };
        const found = (rJson.global?.content ?? [])
          .filter((r) => !r.default && r.enabled !== false && typeof r.pattern === 'string')
          .map((r) => r.pattern!);
        if (active) setKeywords(found);
      } catch {
        // ignore
      }
    })();

    return () => {
      active = false;
    };
  }, [userId]);

  async function toggleInviteBlocking() {
    const client = haloMatrix.getClient();
    if (!client || (inviteBlockState !== 'allowed' && inviteBlockState !== 'blocked')) return;
    setBusy(true);
    setMsg(null);
    const nextBlock = inviteBlockState === 'allowed';
    try {
      await client.setAccountData(
        'm.invite_permission_config' as never,
        (nextBlock ? { default_action: 'block' } : {}) as never,
      );
      setInviteBlockState(nextBlock ? 'blocked' : 'allowed');
      setMsg(nextBlock ? 'New invitations are now blocked.' : 'New invitations are now allowed.');
    } catch (err) {
      setMsg(err instanceof Error ? err.message : 'Could not update invite blocking.');
    } finally {
      setBusy(false);
    }
  }

  async function addKeyword() {
    const client = haloMatrix.getClient();
    const word = newKeyword.trim();
    if (!client || !word || word.length > 64 || /[*?]/.test(word)) {
      setMsg('Keywords must be 1–64 chars with no * or ? wildcards.');
      return;
    }
    if (keywords.some((k) => k.toLowerCase() === word.toLowerCase())) {
      setMsg('Keyword already added.');
      return;
    }
    if (keywords.length >= 25) {
      setMsg('Maximum 25 keywords allowed.');
      return;
    }
    setBusy(true);
    try {
      const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
      const token = client.getAccessToken();
      await fetch(`${baseUrl}/_matrix/client/v3/pushrules/global/content/${encodeURIComponent(word)}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
        body: JSON.stringify({
          pattern: word,
          actions: ['notify', { set_tweak: 'sound', value: 'default' }, { set_tweak: 'highlight' }],
        }),
      });
      setKeywords((prev) => [...prev, word]);
      setNewKeyword('');
    } finally {
      setBusy(false);
    }
  }

  async function removeKeyword(word: string) {
    const client = haloMatrix.getClient();
    if (!client) return;
    const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
    const token = client.getAccessToken();
    await fetch(`${baseUrl}/_matrix/client/v3/pushrules/global/content/${encodeURIComponent(word)}`, {
      method: 'DELETE',
      headers: token ? { Authorization: `Bearer ${token}` } : {},
    });
    setKeywords((prev) => prev.filter((k) => k !== word));
  }

  async function handleDeactivate() {
    const client = haloMatrix.getClient();
    if (!client || deactivateConfirm !== userId || !deactivatePassword) return;
    setBusy(true);
    setMsg(null);
    try {
      const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
      const token = client.getAccessToken();
      const first = await fetch(`${baseUrl}/_matrix/client/v3/account/deactivate`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
        body: JSON.stringify({ erase: deactivateErase }),
      });
      if (first.status === 401) {
        const challenge = (await first.json()) as { session?: string };
        const second = await fetch(`${baseUrl}/_matrix/client/v3/account/deactivate`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
          body: JSON.stringify({
            erase: deactivateErase,
            auth: {
              type: 'm.login.password',
              session: challenge.session,
              identifier: { type: 'm.id.user', user: userId },
              password: deactivatePassword,
            },
          }),
        });
        if (!second.ok) throw new Error('Password incorrect or deactivation refused.');
      } else if (!first.ok) {
        throw new Error(`Deactivation failed (${first.status}).`);
      }
      await logout();
    } catch (err) {
      setMsg(err instanceof Error ? err.message : 'Could not deactivate account.');
    } finally {
      setBusy(false);
    }
  }

  const fmtMb = (bytes?: number) => (bytes !== undefined ? `${(bytes / (1024 * 1024)).toFixed(1)} MB` : '—');

  return (
    <div className="space-y-4 pt-3 border-t border-[var(--halo-border)] text-xs">
      <div className="flex flex-wrap gap-2">
        <Button size="small" variant="secondary" onClick={onOpenProfile}>Edit Profile &amp; Status</Button>
        <Button size="small" variant="secondary" onClick={onOpenAccounts}>Switch Accounts</Button>
        {session?.oidc?.accountManagementUri && (
          <a
            href={session.oidc.accountManagementUri}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1 rounded-lg border border-[var(--halo-border)] px-2.5 py-1.5 font-medium hover:border-[var(--halo-accent)]"
          >
            Account Page <ExternalLink className="h-3 w-3" />
          </a>
        )}
      </div>

      <section className="space-y-2">
        <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
          <Palette className="h-3.5 w-3.5" /> Message Colors
        </h4>
        <div className="flex flex-wrap gap-1.5">
          {BUBBLE_THEMES.map((t) => (
            <button
              key={t.id}
              type="button"
              onClick={() => void updatePreferences({ bubbleTheme: t.id })}
              className={`rounded-full border px-2.5 py-1 cursor-pointer ${
                preferences.bubbleTheme === t.id
                  ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12 font-medium'
                  : 'border-[var(--halo-border)]'
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>
      </section>

      <section className="space-y-1.5">
        <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
          <Link2 className="h-3.5 w-3.5" /> Link Previews (Opt-In)
        </h4>
        <label className="flex items-center gap-2 cursor-pointer">
          <input
            type="checkbox"
            checked={preferences.linkPreviewsEnabled}
            onChange={(e) => void updatePreferences({ linkPreviewsEnabled: e.target.checked })}
          />
          Show link previews via homeserver
        </label>
        <label className="flex items-center gap-2 cursor-pointer">
          <input
            type="checkbox"
            disabled={!preferences.linkPreviewsEnabled}
            checked={preferences.linkPreviewsInEncrypted}
            onChange={(e) => void updatePreferences({ linkPreviewsInEncrypted: e.target.checked })}
          />
          Allow link previews in encrypted rooms
        </label>
      </section>

      <section className="space-y-1.5">
        <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
          <ShieldOff className="h-3.5 w-3.5" /> Invite Blocking (MSC4380)
        </h4>
        <div className="flex items-center justify-between gap-2">
          <HaloPill tone={inviteBlockState === 'blocked' ? 'warning' : 'neutral'}>
            {inviteBlockState === 'checking'
              ? 'Checking…'
              : inviteBlockState === 'unsupported'
                ? 'Not supported by server'
                : inviteBlockState === 'blocked'
                  ? 'Blocking new invites'
                  : 'Allowing new invites'}
          </HaloPill>
          {(inviteBlockState === 'allowed' || inviteBlockState === 'blocked') && (
            <Button size="small" variant="secondary" disabled={busy} onClick={() => void toggleInviteBlocking()}>
              {inviteBlockState === 'blocked' ? 'Allow Invites' : 'Block Invites'}
            </Button>
          )}
        </div>
      </section>

      <section className="space-y-1.5">
        <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
          <Bell className="h-3.5 w-3.5" /> Notification Keywords ({keywords.length}/25)
        </h4>
        <div className="flex gap-2">
          <Input value={newKeyword} onChange={(e) => setNewKeyword(e.target.value)} placeholder="Add keyword…" className="h-8 text-xs flex-1" />
          <Button size="small" variant="secondary" disabled={busy} onClick={() => void addKeyword()}>Add</Button>
        </div>
        {keywords.length > 0 && (
          <div className="flex flex-wrap gap-1">
            {keywords.map((k) => (
              <span key={k} className="inline-flex items-center gap-1 rounded-full bg-[var(--halo-secondary-bg)] px-2 py-0.5">
                {k}
                <button type="button" onClick={() => void removeKeyword(k)} className="text-[var(--halo-danger)] cursor-pointer">×</button>
              </span>
            ))}
          </div>
        )}
      </section>

      <section className="space-y-1.5">
        <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
          <Database className="h-3.5 w-3.5" /> Search Index &amp; Storage
        </h4>
        <div className="flex items-center justify-between text-[var(--halo-text-secondary)]">
          <span>Indexed messages: {searchCount ?? '…'}</span>
          <span>Browser storage: {fmtMb(storageInfo?.usage)} / {fmtMb(storageInfo?.quota)}</span>
        </div>
        <div className="flex flex-wrap gap-2">
          <Button
            size="small"
            variant="secondary"
            onClick={() => void updatePreferences({ searchHistoryPaused: !preferences.searchHistoryPaused })}
          >
            {preferences.searchHistoryPaused ? 'Resume indexing' : 'Pause indexing'}
          </Button>
          <Button
            size="small"
            variant="secondary"
            onClick={() => {
              if (!window.confirm('Clear and rebuild local search index?')) return;
              void HaloStorage.clearSearchIndex(userId).then(() => setSearchCount(0));
            }}
          >
            <Trash2 className="h-3 w-3" /> Rebuild search index
          </Button>
        </div>
      </section>

      {!session?.oidc && (
        <section className="space-y-2 pt-2 border-t border-[var(--halo-border)]">
          <Button size="small" variant="danger" onClick={() => setDeactivateOpen((v) => !v)}>
            <UserX className="h-3.5 w-3.5" /> Deactivate Account
          </Button>
          {deactivateOpen && (
            <div className="space-y-2 rounded-lg border border-[var(--halo-danger)]/40 bg-[var(--halo-danger)]/5 p-3">
              <p className="text-[var(--halo-danger)]">This permanently deactivates your Matrix account.</p>
              <label className="flex items-center gap-2 cursor-pointer">
                <input type="checkbox" checked={deactivateErase} onChange={(e) => setDeactivateErase(e.target.checked)} />
                Erase my messages and data
              </label>
              <Input
                value={deactivateConfirm}
                onChange={(e) => setDeactivateConfirm(e.target.value)}
                placeholder={`Type ${userId} to confirm`}
                className="h-8 text-xs"
              />
              <Input
                type="password"
                value={deactivatePassword}
                onChange={(e) => setDeactivatePassword(e.target.value)}
                placeholder="Current password"
                className="h-8 text-xs"
              />
              <Button
                size="small"
                variant="danger"
                disabled={busy || deactivateConfirm !== userId || !deactivatePassword}
                onClick={() => void handleDeactivate()}
              >
                Permanently Deactivate
              </Button>
            </div>
          )}
        </section>
      )}

      {msg && <p role="status" className="text-[var(--halo-accent)]">{msg}</p>}
    </div>
  );
}
