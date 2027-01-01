import { useState } from 'react';
import { ExternalLink, KeyRound, Smartphone } from 'lucide-react';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { ChangePasswordSection } from './ChangePasswordSection';
import { DeactivateAccountSection } from './DeactivateAccountSection';
import { IdentityResetSection } from './IdentityResetSection';
import { RecoveryKeySection } from './RecoveryKeySection';
import { failure, success, type Notice } from './notice';
import { NoticeText, SettingsAction, SettingsGroup, SettingsRow } from './SettingsControls';
import type { SecurityInfo } from './SettingsModal';

export function SecurityPage({ info, checked, onSetUpIdentity, onChanged }: {
  info: SecurityInfo | null;
  /** False until the account was looked at, whatever came of it. */
  checked: boolean;
  onSetUpIdentity: () => void;
  onChanged: () => void;
}) {
  const accountPage = useAuthStore((s) => s.session?.oidc?.accountManagementUri);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<Notice | null>(null);

  async function requestVerification() {
    setBusy(true);
    setNotice(null);
    try {
      await haloMatrix.requestSelfVerification();
      setNotice(success('Verification request sent to your other signed-in devices (e.g. Halo iOS).'));
    } catch (err) {
      setNotice(failure(err, 'Unable to start verification.'));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <SettingsGroup title="End-to-end encryption">
        <SettingsRow label="Message encryption">
          {checked && <HaloPill tone={info?.cryptoReady ? 'success' : 'warning'}>{info?.cryptoReady ? 'Active' : 'Unavailable'}</HaloPill>}
        </SettingsRow>
        <SettingsRow label="This browser">
          {checked && (
            <HaloPill tone={info?.crossSigningReady ? 'success' : 'warning'}>
              {info === null ? 'Unknown' : info.crossSigningReady ? 'Verified' : 'Not verified'}
            </HaloPill>
          )}
        </SettingsRow>
        <SettingsAction icon={Smartphone} label="Verify with another device" disabled={busy} onClick={() => void requestVerification()} />
        {!checked ? (
          <p role="status" className="px-4 py-3 text-sm text-[var(--halo-text-secondary)]">Checking your account…</p>
        ) : info?.identity === 'none' || info?.identity === 'unfinished' ? (
          <div className="space-y-3 px-4 py-3">
            <p className="text-sm text-[var(--halo-text-secondary)]">
              {info.identity === 'none'
                ? 'This account has no recovery key yet. Setting one up verifies this browser and backs up your message keys.'
                : 'Setup isn’t finished: no recovery key opens your message backup yet.'}
            </p>
            <Button size="compact" variant="accent" onClick={onSetUpIdentity}>
              <KeyRound className="h-4 w-4" /> {info.identity === 'none' ? 'Set up recovery key' : 'Finish setup'}
            </Button>
          </div>
        ) : (
          <>
            {info?.cryptoReady && info.identity === null && (
              <p role="alert" className="px-4 py-3 text-sm text-[var(--halo-danger)]">
                Couldn’t check whether this account has a recovery key. Open Settings again to retry.
              </p>
            )}
            <RecoveryKeySection onRecovered={onChanged} />
          </>
        )}
      </SettingsGroup>
      <NoticeText notice={notice} />

      <ChangePasswordSection />

      {accountPage && (
        <SettingsGroup title="Account">
          <a
            href={accountPage}
            target="_blank"
            rel="noopener noreferrer"
            className="flex min-h-12 items-center gap-3 px-4 py-2 text-[15px] font-medium text-[var(--halo-paper-ink)] hover:bg-[var(--halo-paper-own-card)]"
          >
            <ExternalLink className="h-5 w-5" /> Open account page
          </a>
        </SettingsGroup>
      )}

      <div className="space-y-3">
        <IdentityResetSection onChanged={onChanged} />
        <DeactivateAccountSection />
      </div>
    </>
  );
}
