import { useEffect, useState, type FormEvent } from 'react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { PasswordError } from '@/matrix/accountPassword';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { SettingsAction, SettingsGroup } from './SettingsControls';

/** The same as in Halo on iPhone. The server may ask for more. */
const MINIMUM_LENGTH = 8;

const EMPTY = { current: '', next: '', confirmation: '' };
type Fields = typeof EMPTY;

/** Why the form can't be sent yet. Nothing until a new password is typed. */
function describeHint({ current, next, confirmation }: Fields): string | null {
  if (!next) return null;
  if (next.length < MINIMUM_LENGTH) return `Use at least ${MINIMUM_LENGTH} characters.`;
  if (next === current) return 'The new password must differ from the current one.';
  if (confirmation && confirmation !== next) return 'The two new passwords don’t match.';
  if (!current && confirmation === next) return 'Enter your current password to continue.';
  return null;
}

function describeError(err: unknown): string {
  switch (err instanceof PasswordError ? err.code : 'failed') {
    case 'wrongCurrent':
      return 'The current password is wrong.';
    case 'refusedNew':
      return 'The server didn’t accept that password. Choose a longer or less common one.';
    case 'unsupported':
      return 'This server doesn’t let you change your password here.';
    case 'throttled':
      return 'Too many attempts. Wait a moment and try again.';
    case 'offline':
      return 'Couldn’t reach the server. Your password hasn’t changed.';
    case 'unconfirmed':
      return 'The connection was lost, so your password may or may not have changed. Try again; if your current password is now wrong, the new one is in use.';
    default:
      return 'The password couldn’t be changed. Try again.';
  }
}

export function ChangePasswordSection() {
  const userId = useAuthStore((state) => state.session?.userId);
  const isOidc = useAuthStore((state) => Boolean(state.session?.oidc));
  const [available, setAvailable] = useState(false);
  const [editing, setEditing] = useState(false);
  const [fields, setFields] = useState(EMPTY);
  const [working, setWorking] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [changed, setChanged] = useState(false);

  useEffect(() => {
    if (isOidc) return;
    let active = true;
    // Async, so that a missing session is a rejection too.
    void (async () => haloMatrix.canChangePassword())()
      .then((can) => {
        if (active) setAvailable(can);
      })
      .catch(() => {});
    return () => {
      active = false;
    };
  }, [isOidc]);

  if (isOidc || !available) return null;

  const { current, next, confirmation } = fields;
  const hint = describeHint(fields);
  const canSubmit = !working && Boolean(current) && next.length >= MINIMUM_LENGTH && next !== current && confirmation === next;

  function close() {
    setFields(EMPTY);
    setError(null);
    setEditing(false);
  }

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (!canSubmit) return;
    setWorking(true);
    setError(null);
    try {
      await haloMatrix.changePassword(current, next);
      close();
      setChanged(true);
    } catch (err) {
      setError(describeError(err));
    } finally {
      setWorking(false);
    }
  }

  const input = (name: keyof Fields, label: string, autoComplete: string) => (
    <div className="space-y-1">
      <label htmlFor={`password-${name}`} className="text-[13px] text-[var(--halo-text-secondary)]">
        {label}
      </label>
      <Input
        id={`password-${name}`}
        type="password"
        autoComplete={autoComplete}
        aria-describedby={name === 'current' ? undefined : 'password-note'}
        value={fields[name]}
        disabled={working}
        onChange={(event) => setFields({ ...fields, [name]: event.target.value })}
        className="bg-[var(--halo-bg-primary)]"
      />
    </div>
  );

  return (
    <SettingsGroup title="Password">
      {editing ? (
        <form className="space-y-3 p-4" onSubmit={(event) => void submit(event)}>
          {/* Tells password managers which saved login to update. */}
          <input type="text" name="username" autoComplete="username" value={userId ?? ''} readOnly hidden />
          {input('current', 'Current password', 'current-password')}
          {input('next', 'New password', 'new-password')}
          {input('confirmation', 'New password again', 'new-password')}
          <p id="password-note" className="text-[13px] text-[var(--halo-text-secondary)]">
            {hint ?? 'Your other devices stay signed in.'}
          </p>
          {error && (
            <p role="alert" className="text-sm text-[var(--halo-danger)]">
              {error}
            </p>
          )}
          <div className="flex gap-2">
            <Button type="submit" size="compact" variant="accent" disabled={!canSubmit}>
              {working ? 'Changing…' : 'Change password'}
            </Button>
            <Button type="button" size="compact" variant="secondary" disabled={working} onClick={close}>
              Cancel
            </Button>
          </div>
        </form>
      ) : (
        <>
          <SettingsAction
            label="Change password"
            onClick={() => {
              setChanged(false);
              setEditing(true);
            }}
          />
          {changed && (
            <p role="status" className="px-4 py-3 text-sm">
              Password changed. Your other devices stay signed in.
            </p>
          )}
        </>
      )}
    </SettingsGroup>
  );
}
