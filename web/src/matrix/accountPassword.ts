import { MatrixError, Method, type MatrixClient } from 'matrix-js-sdk';
import { acceptsPassword, isAuthChallenge, passwordAuth } from './passwordAuth';
import { isOffline } from './recovery';

/**
 * - `wrongCurrent`: the current password was wrong.
 * - `refusedNew`: the server's rules refuse the new password.
 * - `unsupported`: the password of this account can't be changed with the current one alone.
 * - `unconfirmed`: the answer to the change got lost, so either password may be the valid one.
 */
export type PasswordErrorCode = 'wrongCurrent' | 'refusedNew' | 'unsupported' | 'throttled' | 'offline' | 'unconfirmed' | 'failed';

export class PasswordError extends Error {
  readonly code: PasswordErrorCode;

  constructor(code: PasswordErrorCode, cause?: unknown) {
    super(code, { cause });
    this.name = 'PasswordError';
    this.code = code;
  }
}

/** False only when the server says so: the Matrix spec takes a missing capability for a yes. */
export async function canChangePassword(client: MatrixClient): Promise<boolean> {
  try {
    return (await client.getCapabilities())['m.change_password']?.enabled !== false;
  } catch {
    // Not known. Trying to change it gives the reason.
    return true;
  }
}

export async function changePassword(client: MatrixClient, current: string, next: string): Promise<void> {
  const send = (auth?: ReturnType<typeof passwordAuth>) =>
    // Left out, `logout_devices` signs out every other device, which can lose the only copy of its message keys.
    client.http.authedRequest(Method.Post, '/account/password', undefined, { new_password: next, logout_devices: false, auth }, {
      prefix: '/_matrix/client/v3',
    });

  let challenge: MatrixError;
  try {
    // The current password is sent only once the server has asked for it.
    await send();
    return;
  } catch (err) {
    if (!isAuthChallenge(err)) throw refusedBeforeProof(err);
    challenge = err;
  }
  if (!acceptsPassword(challenge)) throw new PasswordError('unsupported');
  try {
    await send(passwordAuth(client, challenge, current));
  } catch (err) {
    if (isAuthChallenge(err) || (err instanceof MatrixError && err.errcode === 'M_FORBIDDEN')) throw new PasswordError('wrongCurrent', err);
    if (isOffline(err)) throw new PasswordError('unconfirmed', err);
    throw commonError(err);
  }
}

function refusedBeforeProof(err: unknown): PasswordError {
  if (isOffline(err)) return new PasswordError('offline', err);
  if (err instanceof MatrixError && (err.httpStatus === 403 || err.httpStatus === 404)) return new PasswordError('unsupported', err);
  return commonError(err);
}

function commonError(err: unknown): PasswordError {
  if (err instanceof MatrixError) {
    if (err.httpStatus === 429) return new PasswordError('throttled', err);
    if (err.httpStatus === 400 && /^M_(WEAK_PASSWORD$|PASSWORD_)/.test(err.errcode ?? '')) return new PasswordError('refusedNew', err);
  }
  return new PasswordError('failed', err);
}
