import { ConnectionError, HTTPError, MatrixError, Method, type MatrixClient, type SecretStorage } from 'matrix-js-sdk';
import { decodeRecoveryKey, deriveRecoveryKeyFromPassphrase, ImportRoomKeyStage, type CryptoApi } from 'matrix-js-sdk/lib/crypto-api/index.js';

/** The server chooses this number, and a huge one would keep the page busy for minutes. */
export const MAX_PASSPHRASE_ITERATIONS = 5_000_000;

export type RecoveryErrorCode = 'wrongKey' | 'noRecoveryKey' | 'cryptoNotReady' | 'offline' | 'failed' | 'busy' | 'cancelled';

export class RecoveryError extends Error {
  readonly code: RecoveryErrorCode;

  constructor(code: RecoveryErrorCode, cause?: unknown) {
    super(code, { cause });
    this.name = 'RecoveryError';
    this.code = code;
  }
}

export type RestoredHistory =
  | { state: 'restored'; imported: number; total: number }
  | { state: 'noBackup' }
  | { state: 'failed'; offline: boolean };

export interface RecoveryResult {
  /** This device is signed by the account's own identity. */
  verified: boolean;
  history: RestoredHistory;
}

export interface RecoveryAttempt {
  /** False once the session this attempt belongs to has ended. */
  isActive(): boolean;
  onProgress?(done: number, total: number): void;
}

type KeyDescription = SecretStorage.SecretStorageKeyDescription;

/** The secret storage key, readable by the SDK only while a recovery or an identity setup runs. */
export class RecoveryKeyHolder {
  private held: { id: string; key: Uint8Array<ArrayBuffer> } | null = null;

  hold(id: string, key: Uint8Array<ArrayBuffer>): void {
    this.held = { id, key };
  }

  /** The SDK hands over the key it has just made secret storage with, to store the secrets under it. */
  readonly cacheSecretStorageKey = (id: string, _description: unknown, key: Uint8Array<ArrayBuffer>): void => this.hold(id, key);

  clear(): void {
    this.held?.key.fill(0);
    this.held = null;
  }

  readonly getSecretStorageKey = async ({ keys }: { keys: Record<string, unknown> }): Promise<[string, Uint8Array<ArrayBuffer>] | null> =>
    this.held && this.held.id in keys ? [this.held.id, this.held.key] : null;
}

export const CROSS_SIGNING_SECRETS = ['m.cross_signing.master', 'm.cross_signing.self_signing', 'm.cross_signing.user_signing'] as const;

/**
 * Unlocks secret storage with a recovery key or passphrase, then verifies this device and restores the message backup.
 * It only reads secret storage: it never creates or replaces the account's keys.
 */
export async function recover(
  client: MatrixClient,
  holder: RecoveryKeyHolder,
  input: string,
  attempt: RecoveryAttempt,
): Promise<RecoveryResult> {
  const crypto = client.getCrypto();
  if (!crypto) throw new RecoveryError('cryptoNotReady');
  const ensureActive = () => {
    if (!attempt.isActive()) throw new RecoveryError('cancelled');
  };

  try {
    const stored = await client.secretStorage.getKey().catch((err: unknown) => {
      throw asRecoveryError(err);
    });
    ensureActive();
    if (!stored) throw new RecoveryError('noRecoveryKey');
    const [id, description] = stored;
    const key = await readKey(input, description);
    if (!(await client.secretStorage.checkKey(key, description))) throw new RecoveryError('wrongKey');
    ensureActive();
    holder.hold(id, key);

    // The two halves don't depend on each other: one failing must not cost the person the other.
    let verifyError: unknown;
    const verified = await verifyDevice(client, crypto, id, ensureActive).catch((err: unknown) => {
      verifyError = err;
      return false;
    });
    ensureActive();
    let history: RestoredHistory;
    try {
      history = await restoreHistory(client, crypto, attempt, ensureActive);
    } catch (err) {
      ensureActive();
      console.warn('[HaloMatrix] Message backup could not be restored:', err);
      if (!verified) throw asRecoveryError(err);
      history = { state: 'failed', offline: isOffline(err) };
    }
    ensureActive();
    if (verifyError) console.warn('[HaloMatrix] This device could not be verified:', verifyError);
    return { verified, history };
  } finally {
    holder.clear();
  }
}

/** What the person typed or pasted, as the secret storage key it stands for. */
async function readKey(input: string, description: KeyDescription): Promise<Uint8Array<ArrayBuffer>> {
  try {
    return decodeRecoveryKey(input.replace(/\s/g, ''));
  } catch {
    // Not a recovery key: it may be the passphrase the key was made from.
  }
  // The SDK's type says it is always there; the specification says it is optional.
  const passphrase = description.passphrase as KeyDescription['passphrase'] | undefined;
  if (passphrase?.algorithm !== 'm.pbkdf2' || typeof passphrase.salt !== 'string') throw new RecoveryError('wrongKey');
  const { iterations, bits = 256 } = passphrase;
  if (!Number.isInteger(iterations) || iterations < 1 || iterations > MAX_PASSPHRASE_ITERATIONS || bits !== 256) {
    throw new RecoveryError('failed');
  }
  return deriveRecoveryKeyFromPassphrase(input, passphrase.salt, iterations, bits);
}

async function verifyDevice(client: MatrixClient, crypto: CryptoApi, keyId: string, ensureActive: () => void): Promise<boolean> {
  // The import needs the public identity, which a new device may not have fetched yet.
  if (!(await crypto.userHasCrossSigningKeys(client.getSafeUserId(), true))) return false;
  const stored = await Promise.all(CROSS_SIGNING_SECRETS.map((name) => client.secretStorage.isStored(name)));
  ensureActive();
  // Without every secret, bootstrapCrossSigning makes a new identity and overwrites secret storage with it.
  if (!stored.every((keys) => keys && keyId in keys)) return false;
  await crypto.bootstrapCrossSigning({});
  return crypto.isCrossSigningReady();
}

async function restoreHistory(
  client: MatrixClient,
  crypto: CryptoApi,
  attempt: RecoveryAttempt,
  ensureActive: () => void,
): Promise<RestoredHistory> {
  // Asks the server again, so a backup replaced on another device isn't compared with an old answer.
  if (!(await crypto.checkKeyBackupAndEnable()) && !(await backupExists(client))) return { state: 'noBackup' };
  ensureActive();
  await crypto.loadSessionBackupPrivateKeyFromSecretStorage();
  ensureActive();
  await crypto.checkKeyBackupAndEnable();
  ensureActive();
  const { imported, total } = await crypto.restoreKeyBackup({
    progressCallback: (progress) => {
      if (progress.stage === ImportRoomKeyStage.LoadKeys && attempt.isActive()) attempt.onProgress?.(progress.successes, progress.total);
    },
  });
  // The SDK skips keys it can't read instead of failing.
  if (total > 0 && imported === 0) throw new Error('No key in the backup could be read.');
  return { state: 'restored', imported, total };
}

/** The SDK reports "no backup" for a failed request too, so only a clear answer from the server counts as none. */
async function backupExists(client: MatrixClient): Promise<boolean> {
  try {
    await client.http.authedRequest(Method.Get, '/room_keys/version', undefined, undefined, { prefix: '/_matrix/client/v3' });
    return true;
  } catch (err) {
    if (err instanceof MatrixError && err.errcode === 'M_NOT_FOUND') return false;
    throw err;
  }
}

export function isOffline(err: unknown): boolean {
  return err instanceof ConnectionError || (err instanceof HTTPError && (err.httpStatus ?? 0) >= 500);
}

function asRecoveryError(err: unknown): RecoveryError {
  if (err instanceof RecoveryError) return err;
  return new RecoveryError(isOffline(err) ? 'offline' : 'failed', err);
}
