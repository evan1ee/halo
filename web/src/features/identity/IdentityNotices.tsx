import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { useMatrixStore } from '@/stores/matrixStore';
import { NOT_VERIFIED_TEXT } from '@/domain/origin';

/** Why something in this room doesn't count, and what this person can do about it. */
export function IdentityNotices({ needsVerification, changed }: { needsVerification: boolean; changed: string[] }) {
  const identities = useMatrixStore((state) => state.identities);
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);

  async function accept(userId: string) {
    setFailed(false);
    setBusy(true);
    try {
      await identities?.accept(userId);
    } catch {
      setFailed(true);
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      {needsVerification && (
        <p role="note" className="text-xs text-[var(--halo-text-secondary)]">{NOT_VERIFIED_TEXT}</p>
      )}
      {changed.map((userId) => (
        <div key={userId} role="alert" className="flex items-center justify-between gap-3 text-xs text-[var(--halo-text-secondary)]">
          <span>
            The identity of {userId} changed. Nothing they send counts here until you accept it. Check with them another way first.
          </span>
          <Button size="small" variant="secondary" disabled={busy} onClick={() => void accept(userId)}>
            Accept
          </Button>
        </div>
      ))}
      {failed && <p role="alert" className="text-xs text-[var(--halo-danger)]">The new identity couldn't be accepted.</p>}
    </>
  );
}
