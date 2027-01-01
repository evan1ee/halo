import { useState, type FormEvent } from 'react';
import { KeyRound } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { RecoveryError, type RecoveryResult } from '@/matrix/recovery';

interface Outcome {
  ok: boolean;
  text: string;
}

const count = (keys: number) => `${keys} message ${keys === 1 ? 'key' : 'keys'}`;

function describeResult({ verified, history }: RecoveryResult): Outcome {
  if (history.state === 'failed') {
    const reason = history.offline ? ' because the server couldn’t be reached' : '';
    return { ok: false, text: `This browser is verified, but your older messages couldn’t be restored${reason}. Try again.` };
  }
  if (history.state === 'noBackup') {
    return verified
      ? { ok: true, text: 'This browser is verified. There’s no message backup on this account.' }
      : { ok: false, text: 'This browser couldn’t be verified, and there’s no message backup on this account.' };
  }
  const { imported, total } = history;
  const restored =
    imported < total
      ? `Restored ${imported} of ${count(total)}. Some older messages may stay unreadable.`
      : total === 0
        ? 'The message backup is empty.'
        : `Restored ${count(total)}.`;
  return verified
    ? { ok: true, text: `This browser is verified. ${restored}` }
    : { ok: false, text: `${restored} This browser couldn’t be verified.` };
}

function describeError(err: unknown): string | null {
  switch (err instanceof RecoveryError ? err.code : 'failed') {
    case 'wrongKey':
      return 'That recovery key doesn’t match. Check it and try again.';
    case 'noRecoveryKey':
      return 'This account has no recovery key. Set one up in Halo on iPhone, or verify with another device.';
    case 'cryptoNotReady':
      return 'Encryption isn’t ready. Reload Halo and try again.';
    case 'offline':
      return 'Couldn’t reach the server. Try again.';
    case 'busy':
      return 'Your messages are already being restored.';
    case 'cancelled':
      return null;
    default:
      return 'Your messages couldn’t be restored. Try again.';
  }
}

export function RecoveryKeySection({ onRecovered }: { onRecovered: () => void }) {
  const [input, setInput] = useState('');
  const [progress, setProgress] = useState<string | null>(null);
  const [outcome, setOutcome] = useState<Outcome | null>(null);
  const working = progress !== null;

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (working || !input.trim()) return;
    setOutcome(null);
    setProgress('Restoring…');
    try {
      const result = await haloMatrix.recover(input, (done, total) => setProgress(`Restoring… ${done} of ${count(total)}`));
      const described = describeResult(result);
      setOutcome(described);
      // Kept after a failure, so trying again doesn't mean finding the key again.
      if (described.ok) setInput('');
      onRecovered();
    } catch (err) {
      const text = describeError(err);
      setOutcome(text ? { ok: false, text } : null);
    } finally {
      setProgress(null);
    }
  }

  return (
    <form className="space-y-2 px-4 py-3" onSubmit={(event) => void submit(event)}>
      <label htmlFor="recovery-key" className="flex items-center gap-2 text-[15px]">
        <KeyRound className="h-5 w-5 text-[var(--halo-paper-ink)]" /> Recovery key
      </label>
      <p id="recovery-key-note" className="text-[13px] text-[var(--halo-text-secondary)]">
        Verifies this browser and restores your older encrypted messages.
      </p>
      <div className="flex gap-2">
        <Input
          id="recovery-key"
          type="password"
          autoComplete="off"
          aria-describedby="recovery-key-note"
          value={input}
          disabled={working}
          onChange={(event) => setInput(event.target.value)}
          placeholder="EsT… recovery key or passphrase"
          className="bg-[var(--halo-bg-primary)]"
        />
        <Button type="submit" size="regular" variant="accent" disabled={working || !input.trim()}>
          Restore
        </Button>
      </div>
      {working && (
        <p role="status" className="text-sm text-[var(--halo-text-secondary)]">
          {progress}
        </p>
      )}
      {outcome && (
        <p
          role={outcome.ok ? 'status' : 'alert'}
          className={`text-sm ${outcome.ok ? 'text-[var(--halo-text-primary)]' : 'text-[var(--halo-danger)]'}`}
        >
          {outcome.text}
        </p>
      )}
    </form>
  );
}
