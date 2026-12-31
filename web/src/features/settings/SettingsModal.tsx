import { useEffect, useState } from 'react';
import { Edit3, KeyRound, LogOut, ShieldCheck, Smartphone, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { formatRelativeTime } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import type { ManagedDevice } from '@/matrix/devices';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { AdvancedSettingsSections } from './AdvancedSettingsSections';
import { ChangePasswordSection } from './ChangePasswordSection';
import { RecoveryKeySection } from './RecoveryKeySection';

interface SettingsModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSetUpIdentity: () => void;
  onOpenProfile?: () => void;
  onOpenAccounts?: () => void;
}

export function SettingsModal({ open, onOpenChange, onSetUpIdentity, onOpenProfile, onOpenAccounts }: SettingsModalProps) {
  const { session, preferences, updatePreferences, logout } = useAuthStore();
  const [secInfo, setSecInfo] = useState<Awaited<ReturnType<typeof haloMatrix.getDeviceSecurityInfo>> | null>(null);
  const [managedDevices, setManagedDevices] = useState<ManagedDevice[] | null>(null);
  const [statusMsg, setStatusMsg] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [recoveries, setRecoveries] = useState(0);
  const [checked, setChecked] = useState(false);
  const [renamingId, setRenamingId] = useState<string | null>(null);
  const [renameDraft, setRenameDraft] = useState('');
  const [passwordPromptId, setPasswordPromptId] = useState<string | null>(null);
  const [passwordDraft, setPasswordDraft] = useState('');

  async function reloadDevices() {
    try {
      const list = await haloMatrix.listDevices();
      setManagedDevices(list);
    } catch {
      setManagedDevices(null);
    }
  }

  useEffect(() => {
    if (!open) return;
    let active = true;
    void haloMatrix
      .getDeviceSecurityInfo()
      .then((info) => {
        if (active) {
          setStatusMsg(null);
          setSecInfo(info);
        }
      })
      .catch(() => {
        if (active) setSecInfo(null);
      })
      .finally(() => {
        if (active) setChecked(true);
      });
    void haloMatrix
      .listDevices()
      .then((list) => {
        if (active) setManagedDevices(list);
      })
      .catch(() => {
        if (active) setManagedDevices(null);
      });
    return () => {
      active = false;
    };
  }, [open, recoveries]);

  async function handleRequestVerification() {
    setBusy(true);
    setStatusMsg(null);
    try {
      await haloMatrix.requestSelfVerification();
      setStatusMsg('Verification request sent to your other signed-in devices (e.g. Halo iOS).');
    } catch (err) {
      setStatusMsg(err instanceof Error ? err.message : 'Unable to start verification.');
    } finally {
      setBusy(false);
    }
  }

  async function handleVerifyDevice(deviceId: string) {
    const userId = secInfo?.userId || session?.userId;
    if (!userId) return;
    setBusy(true);
    setStatusMsg(null);
    try {
      await haloMatrix.requestDeviceVerification(userId, deviceId);
    } catch (err) {
      setStatusMsg(err instanceof Error ? err.message : 'Unable to start device verification.');
    } finally {
      setBusy(false);
    }
  }

  async function handleRenameSubmit(deviceId: string) {
    setBusy(true);
    setStatusMsg(null);
    try {
      await haloMatrix.renameDevice(deviceId, renameDraft);
      setRenamingId(null);
      setRenameDraft('');
      setStatusMsg('Device renamed.');
      await reloadDevices();
    } catch (err) {
      setStatusMsg(err instanceof Error ? err.message : 'Could not rename device.');
    } finally {
      setBusy(false);
    }
  }

  async function handleSignOutDevice(deviceId: string, password?: string) {
    setBusy(true);
    setStatusMsg(null);
    try {
      const result = await haloMatrix.signOutDevice(deviceId, password);
      if (result.needsPassword) {
        setPasswordPromptId(deviceId);
        setPasswordDraft('');
        return;
      }
      setPasswordPromptId(null);
      setPasswordDraft('');
      setStatusMsg('Device signed out.');
      await reloadDevices();
    } catch (err) {
      setStatusMsg(err instanceof Error ? err.message : 'Could not sign out device.');
    } finally {
      setBusy(false);
    }
  }

  async function handleClearCache() {
    if (!session?.userId) return;
    await HaloStorage.clearAccountDerivedData(session.userId);
    setStatusMsg('Cleared local derived search, card, and read-intent caches.');
  }

  const displayedDevices: ManagedDevice[] =
    managedDevices ??
    (secInfo?.devices ?? []).map((d) => ({
      deviceId: d.deviceId,
      displayName: d.displayName,
      isCurrent: d.deviceId === session?.deviceId,
      trust: d.verified ? 'verified' : 'unverified',
    }));

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,600px)] max-h-[90vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>Settings &amp; Security</DialogTitle>
          <DialogDescription>
            Appearance, E2EE device verification, key backup, and local storage management.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-5">
          <section className="space-y-2">
            <h3 className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
              Appearance
            </h3>
            <div className="flex gap-2">
              {(['system', 'light', 'dark'] as const).map((mode) => (
                <Button
                  key={mode}
                  size="small"
                  variant={preferences.theme === mode ? 'accent' : 'secondary'}
                  onClick={() => void updatePreferences({ theme: mode })}
                  className="capitalize"
                >
                  {mode}
                </Button>
              ))}
            </div>
            <label className="flex items-center gap-2 text-xs pt-1 cursor-pointer">
              <input
                type="checkbox"
                checked={preferences.sendOnEnter}
                onChange={(e) => void updatePreferences({ sendOnEnter: e.target.checked })}
              />
              Press Enter to send (Shift+Enter for new line)
            </label>
            <label className="flex items-center gap-2 text-xs pt-1 cursor-pointer">
              <input
                type="checkbox"
                checked={preferences.effectSound}
                onChange={(e) => void updatePreferences({ effectSound: e.target.checked })}
              />
              Play Express Effect sound effects
            </label>
          </section>

          <section className="space-y-2.5 pt-3 border-t border-[var(--halo-border)]">
            <h3 className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] flex items-center gap-1.5">
              <ShieldCheck className="h-3.5 w-3.5 text-[var(--halo-success)]" /> End-to-End Encryption &amp; Devices
            </h3>
            <div className="rounded-[var(--halo-radius-medium)] bg-[var(--halo-bg-secondary)] p-3 text-xs space-y-1.5">
              <div className="flex items-center justify-between">
                <span>Rust Crypto WASM</span>
                <HaloPill tone={secInfo?.cryptoReady ? 'success' : 'warning'}>
                  {secInfo?.cryptoReady ? 'Active' : 'Unavailable'}
                </HaloPill>
              </div>
              <div className="flex items-center justify-between">
                <span>Cross-Signing</span>
                <HaloPill tone={secInfo?.crossSigningReady ? 'success' : 'neutral'}>
                  {secInfo?.crossSigningReady ? 'Verified' : 'Not verified'}
                </HaloPill>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span>Device ID</span>
                <span className="inline-flex items-center gap-1.5">
                  <code className="font-mono text-[11px]">{session?.deviceId}</code>
                  {session?.deviceId && (
                    <button
                      type="button"
                      onClick={() => {
                        void navigator.clipboard?.writeText(session.deviceId);
                        setStatusMsg('Device ID copied.');
                      }}
                      className="text-[11px] text-[var(--halo-accent)] hover:underline cursor-pointer"
                    >
                      Copy
                    </button>
                  )}
                </span>
              </div>
            </div>

            <Button size="compact" variant="secondary" disabled={busy} onClick={() => void handleRequestVerification()}>
              <Smartphone className="h-3.5 w-3.5" /> Verify with Another Device
            </Button>

            {!checked ? (
              <p role="status" className="text-xs text-[var(--halo-text-secondary)]">Checking your account…</p>
            ) : secInfo?.identity === 'none' || secInfo?.identity === 'unfinished' ? (
              <div className="space-y-1.5 pt-1">
                <p className="text-[11px] text-[var(--halo-text-secondary)]">
                  {secInfo.identity === 'none'
                    ? 'This account has no recovery key yet. Setting one up verifies this browser and backs up your message keys.'
                    : 'Setup isn’t finished: no recovery key opens your message backup yet.'}
                </p>
                <Button size="small" variant="accent" onClick={onSetUpIdentity}>
                  <KeyRound className="h-3.5 w-3.5" /> {secInfo.identity === 'none' ? 'Set up recovery key' : 'Finish setup'}
                </Button>
              </div>
            ) : (
              <>
                {secInfo?.cryptoReady && secInfo.identity === null && (
                  <p role="alert" className="text-xs text-[var(--halo-danger)]">
                    Couldn’t check whether this account has a recovery key. Open Settings again to retry.
                  </p>
                )}
                <RecoveryKeySection onRecovered={() => setRecoveries((count) => count + 1)} />
              </>
            )}

            {displayedDevices.length > 0 && (
              <div className="space-y-1 pt-1">
                <div className="text-[11px] font-medium text-[var(--halo-text-secondary)]">
                  Signed-in Devices ({displayedDevices.length})
                </div>
                <div className="max-h-56 overflow-y-auto rounded-lg border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
                  {displayedDevices.map((d) => (
                    <div key={d.deviceId} className="px-3 py-2 text-xs space-y-1.5">
                      <div className="flex items-center justify-between gap-2">
                        <div className="min-w-0 flex-1">
                          <div className="truncate font-medium">
                            {d.displayName}{' '}
                            {d.isCurrent && (
                              <span className="text-[10px] text-[var(--halo-accent)] font-normal">(This browser)</span>
                            )}
                          </div>
                          <div className="text-[10px] text-[var(--halo-text-secondary)] font-mono truncate">
                            {d.deviceId}
                            {d.lastSeenTs ? ` · ${formatRelativeTime(d.lastSeenTs)}` : ''}
                          </div>
                        </div>
                        <HaloPill tone={d.trust === 'verified' ? 'success' : d.trust === 'unverified' ? 'warning' : 'neutral'}>
                          {d.trust === 'verified' ? 'Verified' : d.trust === 'unverified' ? 'Unverified' : 'Unknown'}
                        </HaloPill>
                      </div>

                      {renamingId === d.deviceId ? (
                        <div className="flex items-center gap-1.5">
                          <Input
                            value={renameDraft}
                            onChange={(e) => setRenameDraft(e.target.value)}
                            placeholder="New device name"
                            aria-label="New device name"
                            className="h-7 text-xs"
                          />
                          <Button size="small" variant="accent" disabled={busy || !renameDraft.trim()} onClick={() => void handleRenameSubmit(d.deviceId)}>
                            Save
                          </Button>
                          <Button size="small" variant="ghost" disabled={busy} onClick={() => setRenamingId(null)}>
                            Cancel
                          </Button>
                        </div>
                      ) : passwordPromptId === d.deviceId ? (
                        <div className="flex items-center gap-1.5">
                          <Input
                            type="password"
                            value={passwordDraft}
                            onChange={(e) => setPasswordDraft(e.target.value)}
                            placeholder="Confirm account password"
                            aria-label="Confirm account password"
                            className="h-7 text-xs"
                          />
                          <Button size="small" variant="danger" disabled={busy || !passwordDraft} onClick={() => void handleSignOutDevice(d.deviceId, passwordDraft)}>
                            Confirm
                          </Button>
                          <Button size="small" variant="ghost" disabled={busy} onClick={() => setPasswordPromptId(null)}>
                            Cancel
                          </Button>
                        </div>
                      ) : (
                        <div className="flex flex-wrap items-center gap-1.5">
                          <Button
                            size="small"
                            variant="ghost"
                            disabled={busy}
                            onClick={() => {
                              setRenamingId(d.deviceId);
                              setRenameDraft(d.displayName);
                            }}
                          >
                            <Edit3 className="h-3 w-3" /> Rename
                          </Button>
                          {!d.isCurrent && d.trust === 'unverified' && (
                            <Button
                              size="small"
                              variant="secondary"
                              disabled={busy}
                              onClick={() => void handleVerifyDevice(d.deviceId)}
                            >
                              Verify
                            </Button>
                          )}
                          {!d.isCurrent && (
                            <Button
                              size="small"
                              variant="danger"
                              disabled={busy}
                              onClick={() => void handleSignOutDevice(d.deviceId)}
                            >
                              Sign out
                            </Button>
                          )}
                        </div>
                      )}
                    </div>
                  ))}
                </div>
              </div>
            )}
          </section>

          <ChangePasswordSection />

          <AdvancedSettingsSections
            onOpenProfile={() => onOpenProfile?.()}
            onOpenAccounts={() => onOpenAccounts?.()}
            onIdentityChanged={() => setRecoveries((count) => count + 1)}
          />

          {statusMsg && (
            <div
              role="status"
              className="rounded-lg border border-[var(--halo-accent)]/30 bg-[var(--halo-accent)]/10 px-3 py-2 text-xs"
            >
              {statusMsg}
            </div>
          )}

          <section className="flex flex-wrap items-center justify-between gap-2 pt-3 border-t border-[var(--halo-border)]">
            <Button size="compact" variant="secondary" onClick={() => void handleClearCache()}>
              <Trash2 className="h-3.5 w-3.5" /> Clear Derived Cache
            </Button>
            <Button
              size="compact"
              variant="danger"
              onClick={() => {
                if (!window.confirm('Sign out of Halo Web? Make sure your recovery key is saved.')) return;
                onOpenChange(false);
                void logout();
              }}
            >
              <LogOut className="h-3.5 w-3.5" /> Sign Out
            </Button>
          </section>

          <p className="text-[11px] text-[var(--halo-text-secondary)]">
            Halo Web · Matrix protocol powered by Apache-2.0 matrix-js-sdk &amp; matrix-sdk-crypto-wasm.
          </p>
        </div>
      </DialogContent>
    </Dialog>
  );
}
