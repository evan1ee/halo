import { useEffect, useRef, useState } from 'react';
import { Bell, Copy, Database, ExternalLink, Image as ImageIcon, KeyRound, Link2, Palette, ShieldOff, Trash2, Upload, UserX } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { HaloPill } from '@/components/ui/badge';
import {
  BUBBLE_THEMES,
  GLOBAL_APPEARANCE_ROOM_ID,
  SCENE_BACKGROUNDS,
  type BackgroundConfig,
} from '@/domain/appearance';
import { SettingsUtilitiesSection } from './SettingsUtilitiesSection';
import {
  parseGlobalNotificationDefaults,
  type GlobalNotificationDefaults,
  type NotificationDefaultChoice,
} from '@/domain/notificationRules';
import { haloMatrix } from '@/matrix/client';
import {
  fetchPushRules,
  setGlobalMentionRule,
  setGlobalNotificationDefault,
} from '@/matrix/notifications';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';

export function AdvancedSettingsSections({ onOpenProfile, onOpenAccounts }: { onOpenProfile: () => void; onOpenAccounts: () => void }) {
  const { session, preferences, updatePreferences, logout } = useAuthStore();
  const userId = session?.userId ?? '';

  const [inviteBlockState, setInviteBlockState] = useState<'checking' | 'unsupported' | 'allowed' | 'blocked'>('checking');
  const [keywords, setKeywords] = useState<string[]>([]);
  const [newKeyword, setNewKeyword] = useState('');
  const [notifDefaults, setNotifDefaults] = useState<GlobalNotificationDefaults>({
    directChats: null,
    groupChats: null,
    userMentions: null,
    roomMentions: null,
  });
  const [searchCount, setSearchCount] = useState<number | null>(null);
  const [storageInfo, setStorageInfo] = useState<{ usage?: number; quota?: number } | null>(null);
  const [deactivateOpen, setDeactivateOpen] = useState(false);
  const [deactivateConfirm, setDeactivateConfirm] = useState('');
  const [deactivatePassword, setDeactivatePassword] = useState('');
  const [deactivateErase, setDeactivateErase] = useState(false);
  const [resetOpen, setResetOpen] = useState(false);
  const [resetConfirm, setResetConfirm] = useState('');
  const [resetPassword, setResetPassword] = useState('');
  const [newRecoveryKey, setNewRecoveryKey] = useState<string | null>(null);
  const [globalBg, setGlobalBg] = useState<BackgroundConfig | null>(null);
  const bgFileRef = useRef<HTMLInputElement>(null);
  const [msg, setMsg] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (!userId) return;
    let active = true;
    void HaloStorage.getRoomAppearance(userId, GLOBAL_APPEARANCE_ROOM_ID).then((rec) => {
      if (active) setGlobalBg((rec?.background as BackgroundConfig | undefined) ?? null);
    });
    return () => {
      active = false;
    };
  }, [userId]);

  function saveGlobalBg(next: BackgroundConfig | null) {
    if (!userId) return;
    setGlobalBg(next);
    const op = next
      ? HaloStorage.saveRoomAppearance({
          userId,
          roomId: GLOBAL_APPEARANCE_ROOM_ID,
          background: next,
          updatedAt: Date.now(),
        })
      : HaloStorage.deleteRoomAppearance(userId, GLOBAL_APPEARANCE_ROOM_ID);
    void op.then(() => {
      window.dispatchEvent(new CustomEvent('halo:room-appearance', { detail: { roomId: GLOBAL_APPEARANCE_ROOM_ID } }));
    });
  }

  useEffect(() => {
    const client = haloMatrix.getClient();
    if (!client || !userId) return;
    let active = true;
    const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
    const token = client.getAccessToken();
    const headers: HeadersInit = token ? { Authorization: `Bearer ${token}` } : {};

    void HaloStorage.countSearchEntries(userId).then((count) => {
      if (active) setSearchCount(count);
    });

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

    // Push rules: global defaults, mentions, and notification keywords
    void fetchPushRules(client)
      .then((doc) => {
        if (!active) return;
        setNotifDefaults(parseGlobalNotificationDefaults(doc));
        const found = (doc.global?.content ?? [])
          .filter((r) => !r.default && r.enabled !== false && typeof r.pattern === 'string')
          .map((r) => r.pattern!);
        setKeywords(found);
      })
      .catch(() => {});

    return () => {
      active = false;
    };
  }, [userId]);

  async function updateNotifDefault(target: 'directChats' | 'groupChats', choice: NotificationDefaultChoice) {
    const client = haloMatrix.getClient();
    if (!client) return;
    setBusy(true);
    setMsg(null);
    try {
      await setGlobalNotificationDefault(client, target, choice);
      setNotifDefaults((prev) => ({ ...prev, [target]: choice }));
      setMsg('Notification default updated.');
    } catch (err) {
      setMsg(err instanceof Error ? err.message : 'Could not update notification default.');
    } finally {
      setBusy(false);
    }
  }

  async function updateMentionRule(target: 'userMentions' | 'roomMentions', enabled: boolean) {
    const client = haloMatrix.getClient();
    if (!client) return;
    setBusy(true);
    setMsg(null);
    try {
      await setGlobalMentionRule(client, target, enabled);
      setNotifDefaults((prev) => ({ ...prev, [target]: enabled }));
      setMsg('Mention rule updated.');
    } catch (err) {
      setMsg(err instanceof Error ? err.message : 'Could not update mention rule.');
    } finally {
      setBusy(false);
    }
  }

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
    setMsg(null);
    try {
      const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
      const token = client.getAccessToken();
      const resp = await fetch(`${baseUrl}/_matrix/client/v3/pushrules/global/content/${encodeURIComponent(word)}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
        body: JSON.stringify({
          pattern: word,
          actions: ['notify', { set_tweak: 'sound', value: 'default' }, { set_tweak: 'highlight' }],
        }),
      });
      if (!resp.ok) {
        const err = (await resp.json().catch(() => ({}))) as { error?: string };
        setMsg(err.error || `Could not add keyword (${resp.status}).`);
        return;
      }
      setKeywords((prev) => [...prev, word]);
      setNewKeyword('');
    } catch (err) {
      setMsg(err instanceof Error ? err.message : 'Could not add keyword.');
    } finally {
      setBusy(false);
    }
  }

  async function removeKeyword(word: string) {
    const client = haloMatrix.getClient();
    if (!client) return;
    setMsg(null);
    try {
      const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
      const token = client.getAccessToken();
      const resp = await fetch(`${baseUrl}/_matrix/client/v3/pushrules/global/content/${encodeURIComponent(word)}`, {
        method: 'DELETE',
        headers: token ? { Authorization: `Bearer ${token}` } : {},
      });
      if (!resp.ok) {
        const err = (await resp.json().catch(() => ({}))) as { error?: string };
        setMsg(err.error || `Could not remove keyword (${resp.status}).`);
        return;
      }
      setKeywords((prev) => prev.filter((k) => k !== word));
    } catch (err) {
      setMsg(err instanceof Error ? err.message : 'Could not remove keyword.');
    }
  }

  async function handleResetIdentity() {
    if (resetConfirm !== 'RESET') return;
    if (!session?.oidc && !resetPassword) return;
    setBusy(true);
    setMsg(null);
    setNewRecoveryKey(null);
    try {
      const key = await haloMatrix.createRecoveryKey();
      let usedPassword = false;
      await haloMatrix.resetIdentity(key, async (previousWasWrong) => {
        if (previousWasWrong || usedPassword || !resetPassword) return null;
        usedPassword = true;
        return resetPassword;
      });
      setNewRecoveryKey(key);
      setResetConfirm('');
      setResetPassword('');
      setMsg('Encryption identity reset. Save your new recovery key below immediately.');
    } catch (err) {
      setMsg(err instanceof Error ? err.message : 'Could not reset encryption identity.');
    } finally {
      setBusy(false);
    }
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

      <section className="space-y-2">
        <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
          <ImageIcon className="h-3.5 w-3.5" /> Default Chat Background
        </h4>
        <div className="flex flex-wrap gap-1.5">
          <button
            type="button"
            onClick={() => saveGlobalBg(null)}
            className={`rounded-full border px-2 py-0.5 text-[11px] cursor-pointer ${
              !globalBg || globalBg.kind === 'plain'
                ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12 font-medium'
                : 'border-[var(--halo-border)]'
            }`}
          >
            Plain
          </button>
          {SCENE_BACKGROUNDS.map((scene) => (
            <button
              key={scene.id}
              type="button"
              onClick={() => saveGlobalBg({ kind: 'scene', name: scene.id })}
              className={`rounded-full border px-2 py-0.5 text-[11px] cursor-pointer ${
                globalBg?.kind === 'scene' && globalBg.name === scene.id
                  ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12 font-medium'
                  : 'border-[var(--halo-border)]'
              }`}
            >
              {scene.label}
            </button>
          ))}
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <input
            ref={bgFileRef}
            type="file"
            accept="image/*"
            className="hidden"
            onChange={(e) => {
              const file = e.target.files?.[0];
              e.target.value = '';
              if (!file) return;
              if (file.size > 3 * 1024 * 1024) {
                setMsg('Background photo must be 3 MB or smaller.');
                return;
              }
              const reader = new FileReader();
              reader.onload = () => {
                if (typeof reader.result !== 'string') return;
                saveGlobalBg({
                  kind: 'photo',
                  photoDataUrl: reader.result,
                  blur: globalBg?.blur ?? 0,
                  dim: globalBg?.dim ?? 0.2,
                  autoDimInDarkMode: globalBg?.autoDimInDarkMode ?? true,
                });
              };
              reader.readAsDataURL(file);
            }}
          />
          <Button size="small" variant="secondary" onClick={() => bgFileRef.current?.click()}>
            <Upload className="h-3 w-3" /> Upload Photo
          </Button>
          {globalBg && (
            <Button size="small" variant="ghost" onClick={() => saveGlobalBg(null)}>
              Reset
            </Button>
          )}
        </div>
        {globalBg?.kind === 'photo' && (
          <div className="space-y-1.5 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-2 text-[11px]">
            <label className="flex items-center justify-between gap-2">
              <span>Blur ({globalBg.blur ?? 0}px)</span>
              <input
                type="range"
                min={0}
                max={16}
                step={1}
                value={globalBg.blur ?? 0}
                onChange={(e) => saveGlobalBg({ ...globalBg, blur: Number(e.target.value) })}
              />
            </label>
            <label className="flex items-center justify-between gap-2">
              <span>Dim ({Math.round((globalBg.dim ?? 0) * 100)}%)</span>
              <input
                type="range"
                min={0}
                max={0.8}
                step={0.05}
                value={globalBg.dim ?? 0}
                onChange={(e) => saveGlobalBg({ ...globalBg, dim: Number(e.target.value) })}
              />
            </label>
            <label className="flex items-center gap-2 cursor-pointer">
              <input
                type="checkbox"
                checked={globalBg.autoDimInDarkMode ?? true}
                onChange={(e) => saveGlobalBg({ ...globalBg, autoDimInDarkMode: e.target.checked })}
              />
              Auto-dim in dark mode
            </label>
          </div>
        )}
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

      <section className="space-y-2">
        <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
          <Bell className="h-3.5 w-3.5" /> Notification Defaults
        </h4>
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
          <label className="space-y-1">
            <span className="text-[11px] text-[var(--halo-text-secondary)]">Direct chats</span>
            <select
              disabled={busy}
              value={notifDefaults.directChats ?? ''}
              onChange={(e) => {
                const val = e.target.value as NotificationDefaultChoice;
                if (val === 'allMessages' || val === 'mentionsAndKeywords') void updateNotifDefault('directChats', val);
              }}
              className="w-full rounded-md border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-2 py-1 text-xs"
            >
              <option value="" disabled>Custom / Unset</option>
              <option value="allMessages">All messages</option>
              <option value="mentionsAndKeywords">Mentions &amp; keywords</option>
            </select>
          </label>
          <label className="space-y-1">
            <span className="text-[11px] text-[var(--halo-text-secondary)]">Group chats</span>
            <select
              disabled={busy}
              value={notifDefaults.groupChats ?? ''}
              onChange={(e) => {
                const val = e.target.value as NotificationDefaultChoice;
                if (val === 'allMessages' || val === 'mentionsAndKeywords') void updateNotifDefault('groupChats', val);
              }}
              className="w-full rounded-md border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-2 py-1 text-xs"
            >
              <option value="" disabled>Custom / Unset</option>
              <option value="allMessages">All messages</option>
              <option value="mentionsAndKeywords">Mentions &amp; keywords</option>
            </select>
          </label>
        </div>
        {notifDefaults.userMentions !== null && (
          <label className="flex items-center gap-2 cursor-pointer">
            <input
              type="checkbox"
              disabled={busy}
              checked={notifDefaults.userMentions}
              onChange={(e) => void updateMentionRule('userMentions', e.target.checked)}
            />
            Notify on mentions of my name
          </label>
        )}
        {notifDefaults.roomMentions !== null && (
          <label className="flex items-center gap-2 cursor-pointer">
            <input
              type="checkbox"
              disabled={busy}
              checked={notifDefaults.roomMentions}
              onChange={(e) => void updateMentionRule('roomMentions', e.target.checked)}
            />
            Notify on @room mentions
          </label>
        )}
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

      <section className="space-y-2 pt-2 border-t border-[var(--halo-border)]">
        <Button size="small" variant="danger" onClick={() => setResetOpen((v) => !v)}>
          <KeyRound className="h-3.5 w-3.5" /> Reset Encryption Identity
        </Button>
        {resetOpen && (
          <div className="space-y-2 rounded-lg border border-[var(--halo-danger)]/40 bg-[var(--halo-danger)]/5 p-3">
            <p className="text-[var(--halo-danger)]">
              Warning: Resetting your encryption identity creates a new cross-signing identity and recovery key.
              Previously unreadable encrypted messages will remain unreadable without your old recovery key.
            </p>
            <Input
              value={resetConfirm}
              onChange={(e) => setResetConfirm(e.target.value)}
              placeholder="Type RESET to confirm"
              className="h-8 text-xs"
            />
            {!session?.oidc && (
              <Input
                type="password"
                value={resetPassword}
                onChange={(e) => setResetPassword(e.target.value)}
                placeholder="Current password"
                className="h-8 text-xs"
              />
            )}
            <Button
              size="small"
              variant="danger"
              disabled={busy || resetConfirm !== 'RESET' || (!session?.oidc && !resetPassword)}
              onClick={() => void handleResetIdentity()}
            >
              Reset Identity &amp; Generate Key
            </Button>
            {newRecoveryKey && (
              <div className="space-y-1.5 rounded border border-[var(--halo-success)]/40 bg-[var(--halo-bg-primary)] p-2">
                <div className="font-semibold text-[var(--halo-success)]">New Recovery Key (save now):</div>
                <div className="flex items-center gap-2">
                  <code className="font-mono text-[11px] break-all flex-1">{newRecoveryKey}</code>
                  <Button
                    size="small"
                    variant="secondary"
                    onClick={() => {
                      void navigator.clipboard?.writeText(newRecoveryKey);
                      setMsg('Recovery key copied.');
                    }}
                  >
                    <Copy className="h-3 w-3" /> Copy
                  </Button>
                </div>
              </div>
            )}
          </div>
        )}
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

      <SettingsUtilitiesSection />

      {msg && <p role="status" className="text-[var(--halo-accent)]">{msg}</p>}
    </div>
  );
}
