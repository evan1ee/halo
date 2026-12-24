import { useEffect, useState } from 'react';
import { ShieldAlert, X } from 'lucide-react';
import { haloMatrix } from '@/matrix/client';
import type { IdentityState } from '@/matrix/identity';
import { dismissBanner, isBannerDismissed } from './dismissedBanner';

interface IdentityBannerProps {
  userId: string;
  /** Checks the account again whenever this changes; not while it is null. */
  checkKey: string | null;
  onOpen: () => void;
}

/** Offers setting up the account's identity until it is done or the person closes the banner. */
export function IdentityBanner({ userId, checkKey, onOpen }: IdentityBannerProps) {
  const [state, setState] = useState<IdentityState | null>(null);

  useEffect(() => {
    if (checkKey === null) return;
    let active = true;
    haloMatrix.identityState().then(
      (found) => { if (active) setState(isBannerDismissed(userId, found) ? null : found); },
      // Unknown is not "none": say nothing until the server answers. Settings reports the failure.
      () => { if (active) setState(null); },
    );
    return () => { active = false; };
  }, [userId, checkKey]);

  if (state !== 'none' && state !== 'unfinished') return null;
  return (
    <div className="flex items-center gap-1 border-b border-[var(--halo-border)] bg-[var(--halo-warning)]/15 pl-4 pr-2 py-1 shrink-0">
      <button type="button" onClick={onOpen} className="flex flex-1 min-w-0 items-center gap-2 py-1.5 text-left text-xs font-medium cursor-pointer hover:underline">
        <ShieldAlert className="h-4 w-4 shrink-0 text-[var(--halo-warning)]" aria-hidden />
        {state === 'none' ? 'Set up a recovery key and verify this browser' : 'Finish setting up your recovery key'}
      </button>
      <button
        type="button"
        aria-label="Dismiss"
        onClick={() => {
          dismissBanner(userId, state);
          setState(null);
        }}
        className="rounded-full p-1.5 text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
      >
        <X className="h-4 w-4" />
      </button>
    </div>
  );
}
