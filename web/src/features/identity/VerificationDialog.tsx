import { CheckCircle2, ShieldAlert, ShieldCheck, XCircle } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { useVerificationStore } from '@/matrix/verification';

export function VerificationDialog() {
  const { snapshot, accept, startSas, confirmSas, mismatchSas, cancel, dismiss } = useVerificationStore();
  if (!snapshot) return null;

  const isClosable = snapshot.phase === 'done' || snapshot.phase === 'cancelled';

  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open) {
          if (isClosable) dismiss();
          else void cancel();
        }
      }}
    >
      <DialogContent className="w-[min(94vw,460px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            {snapshot.phase === 'done' ? (
              <CheckCircle2 className="h-5 w-5 text-[var(--halo-success)]" aria-hidden />
            ) : snapshot.phase === 'cancelled' ? (
              <XCircle className="h-5 w-5 text-[var(--halo-danger)]" aria-hidden />
            ) : (
              <ShieldCheck className="h-5 w-5 text-[var(--halo-accent)]" aria-hidden />
            )}
            Verify session
          </DialogTitle>
          <DialogDescription>
            {snapshot.isSelfVerification
              ? `Verify with ${snapshot.otherDeviceId ? `device ${snapshot.otherDeviceId}` : 'your other device'}.`
              : `Verify with ${snapshot.otherUserId}.`}
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-4 text-sm">
          {snapshot.error && (
            <div
              role="alert"
              className="flex items-start gap-2 rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-2 text-xs text-[var(--halo-danger)]"
            >
              <ShieldAlert className="h-4 w-4 shrink-0 mt-0.5" aria-hidden />
              <span>{snapshot.error}</span>
            </div>
          )}

          {snapshot.phase === 'requested' && !snapshot.initiatedByMe && (
            <div className="space-y-3">
              <p className="text-xs text-[var(--halo-text-secondary)]">
                Another device wants to verify this session. Accept only if you started this request.
              </p>
              <div className="flex justify-end gap-2">
                <Button variant="danger" size="compact" onClick={() => void cancel()}>
                  Decline
                </Button>
                <Button variant="accent" size="compact" onClick={() => void accept()}>
                  Accept
                </Button>
              </div>
            </div>
          )}

          {snapshot.phase === 'requested' && snapshot.initiatedByMe && (
            <div className="space-y-3">
              <p role="status" className="text-xs text-[var(--halo-text-secondary)]">
                Waiting for your other device to accept…
              </p>
              <div className="flex justify-end">
                <Button variant="secondary" size="compact" onClick={() => void cancel()}>
                  Cancel
                </Button>
              </div>
            </div>
          )}

          {snapshot.phase === 'ready' && !snapshot.canStart && (
            <div className="space-y-3">
              <p role="status" className="text-xs text-[var(--halo-text-secondary)]">
                Waiting for the other device to start the comparison…
              </p>
              <div className="flex justify-end">
                <Button variant="secondary" size="compact" onClick={() => void cancel()}>
                  Cancel
                </Button>
              </div>
            </div>
          )}

          {snapshot.phase === 'ready' && snapshot.canStart && (
            <div className="space-y-3">
              <p className="text-xs text-[var(--halo-text-secondary)]">
                Both devices are ready. Compare emojis or numbers to confirm nobody is intercepting this session.
              </p>
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="compact" onClick={() => void cancel()}>
                  Cancel
                </Button>
                <Button variant="accent" size="compact" onClick={() => void startSas()}>
                  Compare Emojis / Numbers
                </Button>
              </div>
            </div>
          )}

          {snapshot.phase === 'started' && (
            <div className="space-y-3">
              <p role="status" className="text-xs text-[var(--halo-text-secondary)]">
                Exchanging keys…
              </p>
              <div className="flex justify-end">
                <Button variant="secondary" size="compact" onClick={() => void cancel()}>
                  Cancel
                </Button>
              </div>
            </div>
          )}

          {(snapshot.phase === 'showing_sas' || snapshot.phase === 'waiting_confirm') && (
            <div className="space-y-4">
              {snapshot.emojis && snapshot.emojis.length > 0 && (
                <div className="grid grid-cols-4 gap-2 sm:grid-cols-7" aria-label="Verification emojis">
                  {snapshot.emojis.map((emoji, idx) => (
                    <div
                      key={`${emoji.name}-${idx}`}
                      className="flex flex-col items-center gap-1 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-2 text-center"
                    >
                      <span className="text-2xl leading-none" aria-hidden>{emoji.symbol}</span>
                      <span className="text-[10px] text-[var(--halo-text-secondary)]">{emoji.name}</span>
                    </div>
                  ))}
                </div>
              )}

              {snapshot.decimals && (
                <div
                  className="rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 py-2 text-center font-mono text-base font-semibold tracking-wider"
                  aria-label="Verification numbers"
                >
                  {snapshot.decimals.join('  ')}
                </div>
              )}

              {snapshot.phase === 'waiting_confirm' ? (
                <p role="status" className="text-xs text-[var(--halo-text-secondary)] text-center">
                  Waiting for the other device to confirm…
                </p>
              ) : (
                <div className="flex justify-end gap-2">
                  <Button variant="danger" size="compact" onClick={mismatchSas}>
                    They don&apos;t match
                  </Button>
                  <Button variant="accent" size="compact" onClick={() => void confirmSas()}>
                    They match
                  </Button>
                </div>
              )}
            </div>
          )}

          {snapshot.phase === 'done' && (
            <div className="space-y-3">
              <p className="text-xs text-[var(--halo-success)] font-medium">
                This session has been verified.
              </p>
              <div className="flex justify-end">
                <Button variant="accent" size="compact" onClick={dismiss}>
                  Done
                </Button>
              </div>
            </div>
          )}

          {snapshot.phase === 'cancelled' && (
            <div className="space-y-3">
              <p className="text-xs text-[var(--halo-text-secondary)]">
                Verification was cancelled{snapshot.cancellationCode ? ` (${snapshot.cancellationCode})` : ''}.
              </p>
              <div className="flex justify-end">
                <Button variant="secondary" size="compact" onClick={dismiss}>
                  Close
                </Button>
              </div>
            </div>
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}
