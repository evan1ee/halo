import { useEffect, useRef, useState, type FormEvent } from 'react';
import { Copy, Download } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { IdentityError } from '@/matrix/identity';

function describeError(err: unknown): string {
  switch (err instanceof IdentityError ? err.code : 'failed') {
    case 'exists':
      return 'This account already has an identity or a recovery key, so nothing was changed. Enter your recovery key in Settings, or verify with another device.';
    case 'unsupportedAuth':
      return 'Your server wants a confirmation that Halo Web doesn’t support. Set up the recovery key in Halo on iPhone.';
    case 'cryptoNotReady':
      return 'Encryption isn’t ready. Reload Halo and try again.';
    case 'offline':
      return 'Couldn’t reach the server. Try again.';
    case 'busy':
      return 'Your recovery key is already in use. Wait a moment and try again.';
    case 'cancelled':
      return 'Setup was cancelled. This browser isn’t verified yet.';
    default:
      return 'Setup couldn’t be finished. Try again.';
  }
}

/** Trying again can't help while the account stays as it is. */
const isFinal = (err: unknown) => err instanceof IdentityError && (err.code === 'exists' || err.code === 'unsupportedAuth');

function downloadKey(key: string) {
  const url = URL.createObjectURL(new Blob([`Halo recovery key\n\n${key}\n`], { type: 'text/plain' }));
  const link = document.createElement('a');
  link.href = url;
  link.download = 'halo-recovery-key.txt';
  link.click();
  // Later: some browsers read the file only after the click has returned.
  setTimeout(() => URL.revokeObjectURL(url), 60_000);
}

type Step =
  | { name: 'checking' }
  | { name: 'key' }
  | { name: 'unsaved' }
  | { name: 'working' }
  | { name: 'password'; wrong: boolean; answer: (password: string | null) => void }
  | { name: 'done' }
  /** Nothing further can be done here. */
  | { name: 'stopped' };

interface IdentitySetupDialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** The account may have changed, also after a failure. */
  onChanged: () => void;
}

export function IdentitySetupDialog({ open, onOpenChange, onChanged }: IdentitySetupDialogProps) {
  const [step, setStep] = useState<Step>({ name: 'checking' });
  const answer = step.name === 'password' ? step.answer : null;
  return (
    <Dialog
      open={open}
      onOpenChange={(next) => {
        // The key is needed until the server has everything.
        if (!next && step.name === 'working') return;
        if (!next) answer?.(null);
        onOpenChange(next);
      }}
    >
      {/* Mounted only while open, so closing drops the key. */}
      <DialogContent
        className="w-[min(94vw,480px)]"
        onInteractOutside={(event) => event.preventDefault()}
      >
        <SetupSteps step={step} setStep={setStep} onChanged={onChanged} close={() => onOpenChange(false)} />
      </DialogContent>
    </Dialog>
  );
}

function SetupSteps({ step, setStep, onChanged, close }: {
  step: Step;
  setStep: (step: Step) => void;
  onChanged: () => void;
  close: () => void;
}) {
  const [key, setKey] = useState<string | null>(null);
  const [saved, setSaved] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [checks, setChecks] = useState(0);
  const mounted = useRef(true);

  useEffect(() => {
    mounted.current = true;
    return () => { mounted.current = false; };
  }, []);

  useEffect(() => {
    let active = true;
    setStep({ name: 'checking' });
    void (async () => {
      try {
        if ((await haloMatrix.identityState()) === 'set') throw new IdentityError('exists');
        const created = await haloMatrix.createRecoveryKey();
        if (!active) return;
        setKey(created);
        setStep({ name: 'key' });
      } catch (err) {
        if (!active) return;
        setError(describeError(err));
        if (isFinal(err)) setStep({ name: 'stopped' });
      }
    })();
    return () => { active = false; };
  }, [checks, setStep]);

  async function create(recoveryKey: string) {
    setError(null);
    setNotice(null);
    setStep({ name: 'working' });
    try {
      await haloMatrix.setUpIdentity(recoveryKey, (wrong) =>
        new Promise((resolve) => {
          if (!mounted.current) return resolve(null);
          setStep({
            name: 'password',
            wrong,
            answer: (password) => {
              setStep({ name: 'working' });
              resolve(password);
            },
          });
        }));
      if (mounted.current) setStep({ name: 'done' });
    } catch (err) {
      if (mounted.current) {
        setError(describeError(err));
        setStep({ name: isFinal(err) ? 'stopped' : 'key' });
      }
    }
    onChanged();
  }

  const alert = error && <p role="alert" className="text-xs text-[var(--halo-danger)]">{error}</p>;

  if (step.name === 'done') {
    return (
      <>
        <DialogHeader>
          <DialogTitle>This browser is verified</DialogTitle>
          <DialogDescription>Use your recovery key to verify other devices and restore your messages there.</DialogDescription>
        </DialogHeader>
        <Button variant="accent" onClick={close}>Done</Button>
      </>
    );
  }
  if (step.name === 'password') return <PasswordStep key={String(step.wrong)} wrong={step.wrong} onAnswer={step.answer} />;
  if (step.name === 'checking' || step.name === 'working' || step.name === 'stopped' || !key) {
    const failed = step.name === 'checking' && error !== null;
    return (
      <>
        <DialogHeader>
          <DialogTitle>Set up recovery key</DialogTitle>
          <DialogDescription>
            {step.name === 'working' ? 'Keep this page open until it’s finished.' : 'Verifies this browser and backs up your message keys.'}
          </DialogDescription>
        </DialogHeader>
        {!failed && step.name !== 'stopped' && (
          <p role="status" className="text-sm text-[var(--halo-text-secondary)]">
            {step.name === 'working' ? 'Setting up…' : 'Checking your account…'}
          </p>
        )}
        <div className="space-y-3">
          {alert}
          {failed && (
            <Button variant="accent" onClick={() => { setError(null); setChecks((count) => count + 1); }}>Try again</Button>
          )}
          {step.name === 'stopped' && <Button variant="secondary" onClick={close}>Close</Button>}
        </div>
      </>
    );
  }
  if (step.name === 'unsaved') {
    return (
      <>
        <DialogHeader>
          <DialogTitle>Did you save the key?</DialogTitle>
          <DialogDescription>Halo can’t show this recovery key again. Make sure you saved it somewhere safe.</DialogDescription>
        </DialogHeader>
        <div className="flex flex-wrap gap-2">
          <Button variant="accent" onClick={() => setStep({ name: 'key' })}>Go back</Button>
          <Button variant="secondary" onClick={() => void create(key)}>I’ve saved it</Button>
        </div>
      </>
    );
  }

  return (
    <>
      <DialogHeader>
        <DialogTitle>Your recovery key</DialogTitle>
        <DialogDescription>
          Keep this key somewhere safe, like a password manager. Without another verified device, it is the only way to read your
          encrypted history on a new one. Halo can’t show it again.
        </DialogDescription>
      </DialogHeader>
      <div className="space-y-3">
        <code
          role="group"
          aria-label="Recovery key"
          onClick={() => setSaved(true)}
          onCopy={() => setSaved(true)}
          className="block select-all break-words rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 font-mono text-sm"
        >
          {key}
        </code>
        <div className="flex flex-wrap gap-2">
          <Button
            size="compact"
            variant="secondary"
            onClick={async () => {
              try {
                await navigator.clipboard.writeText(key);
                setSaved(true);
                setNotice('Recovery key copied.');
              } catch {
                setNotice('Copying didn’t work. Select the key or download it.');
              }
            }}
          >
            <Copy className="h-3.5 w-3.5" /> Copy
          </Button>
          <Button size="compact" variant="secondary" onClick={() => { downloadKey(key); setSaved(true); setNotice('Recovery key downloaded.'); }}>
            <Download className="h-3.5 w-3.5" /> Download
          </Button>
        </div>
        {notice && <p role="status" className="text-xs text-[var(--halo-text-secondary)]">{notice}</p>}
        {alert}
        <p className="text-xs text-[var(--halo-text-secondary)]">
          Next, Halo verifies this browser and backs up your message keys, locked with this key.
        </p>
        <Button variant="accent" onClick={() => (saved ? void create(key) : setStep({ name: 'unsaved' }))}>
          {error ? 'Try again' : 'I’ve saved it'}
        </Button>
      </div>
    </>
  );
}

function PasswordStep({ wrong, onAnswer }: { wrong: boolean; onAnswer: (password: string | null) => void }) {
  const [password, setPassword] = useState('');
  function submit(event: FormEvent) {
    event.preventDefault();
    if (password) onAnswer(password);
  }
  return (
    <form onSubmit={submit} className="space-y-3">
      <DialogHeader>
        <DialogTitle>Confirm with your password</DialogTitle>
        <DialogDescription>Your server asks for your account password to add the identity.</DialogDescription>
      </DialogHeader>
      <label htmlFor="identity-password" className="text-xs text-[var(--halo-text-secondary)]">Account password</label>
      <Input
        id="identity-password"
        type="password"
        autoComplete="current-password"
        autoFocus
        value={password}
        onChange={(event) => setPassword(event.target.value)}
      />
      {wrong && <p role="alert" className="text-xs text-[var(--halo-danger)]">That password isn’t right. Try again.</p>}
      <div className="flex flex-wrap gap-2">
        <Button type="submit" variant="accent" disabled={!password}>Continue</Button>
        <Button type="button" variant="secondary" onClick={() => onAnswer(null)}>Cancel</Button>
      </div>
    </form>
  );
}
