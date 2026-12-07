import { useEffect, useState } from 'react';
import { KeyRound, LogOut, ShieldCheck, Smartphone, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';

interface SettingsModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function SettingsModal({ open, onOpenChange }: SettingsModalProps) {
  const { session, preferences, updatePreferences, logout } = useAuthStore();
  const [secInfo, setSecInfo] = useState<Awaited<ReturnType<typeof haloMatrix.getDeviceSecurityInfo>> | null>(null);
  const [recoveryKey, setRecoveryKey] = useState('');
  const [statusMsg, setStatusMsg] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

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
      });
    return () => {
      active = false;
    };
  }, [open]);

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

  async function handleRestoreKey() {
    if (!recoveryKey.trim()) return;
    setBusy(true);
    setStatusMsg(null);
    try {
      const res = await haloMatrix.restoreBackupWithRecoveryKey(recoveryKey.trim());
      setStatusMsg(`Restored ${res.imported} of ${res.total} encrypted room keys.`);
      setRecoveryKey('');
    } catch (err) {
      setStatusMsg(err instanceof Error ? err.message : 'Recovery key restore failed.');
    } finally {
      setBusy(false);
    }
  }

  async function handleClearCache() {
    if (!session?.userId) return;
    await HaloStorage.clearAccountDerivedData(session.userId);
    setStatusMsg('Cleared local derived search, card, and read-intent caches.');
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,600px)]">
        <DialogHeader>
          <DialogTitle>Settings &amp; Security</DialogTitle>
          <DialogDescription>
            Appearance, E2EE device verification, key backup, and local storage management.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-5">
          {/* Appearance */}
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

          {/* E2EE & Device Verification */}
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
              <div className="flex items-center justify-between">
                <span>Device ID</span>
                <code className="font-mono text-[11px]">{session?.deviceId}</code>
              </div>
            </div>

            <Button size="compact" variant="secondary" disabled={busy} onClick={() => void handleRequestVerification()}>
              <Smartphone className="h-3.5 w-3.5" /> Verify with Another Device
            </Button>

            <div className="space-y-1.5 pt-1">
              <label className="text-xs text-[var(--halo-text-secondary)] flex items-center gap-1">
                <KeyRound className="h-3.5 w-3.5" /> Restore Encrypted History (Recovery Key)
              </label>
              <div className="flex gap-2">
                <Input
                  type="password"
                  value={recoveryKey}
                  onChange={(e) => setRecoveryKey(e.target.value)}
                  placeholder="EsT… recovery key or passphrase"
                  className="h-9 text-xs"
                />
                <Button size="small" variant="accent" disabled={busy || !recoveryKey.trim()} onClick={() => void handleRestoreKey()}>
                  Restore
                </Button>
              </div>
            </div>

            {secInfo && secInfo.devices.length > 0 && (
              <div className="space-y-1 pt-1">
                <div className="text-[11px] font-medium text-[var(--halo-text-secondary)]">
                  Signed-in Devices ({secInfo.devices.length})
                </div>
                <div className="max-h-28 overflow-y-auto rounded-lg border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
                  {secInfo.devices.map((d) => (
                    <div key={d.deviceId} className="flex items-center justify-between px-3 py-1.5 text-xs">
                      <span className="truncate">
                        {d.displayName}{' '}
                        <span className="text-[10px] text-[var(--halo-text-secondary)] font-mono">
                          ({d.deviceId})
                        </span>
                      </span>
                      <HaloPill tone={d.verified ? 'success' : 'warning'}>
                        {d.verified ? 'Verified' : 'Unverified'}
                      </HaloPill>
                    </div>
                  ))}
                </div>
              </div>
            )}
          </section>

          {statusMsg && (
            <div className="rounded-lg border border-[var(--halo-accent)]/30 bg-[var(--halo-accent)]/10 px-3 py-2 text-xs">
              {statusMsg}
            </div>
          )}

          {/* Storage & Account */}
          <section className="flex flex-wrap items-center justify-between gap-2 pt-3 border-t border-[var(--halo-border)]">
            <Button size="compact" variant="secondary" onClick={() => void handleClearCache()}>
              <Trash2 className="h-3.5 w-3.5" /> Clear Derived Cache
            </Button>
            <Button
              size="compact"
              variant="danger"
              onClick={() => {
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
