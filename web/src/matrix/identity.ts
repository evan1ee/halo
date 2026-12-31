import { MatrixError, Method, type MatrixClient } from 'matrix-js-sdk';
import { decodeRecoveryKey, type CryptoApi, type KeyBackupInfo } from 'matrix-js-sdk/lib/crypto-api/index.js';
import { acceptsPassword, isAuthChallenge, passwordAuth } from './passwordAuth';
import { CROSS_SIGNING_SECRETS, isOffline, type RecoveryKeyHolder } from './recovery';

/**
 * - `none`: the account has no identity, recovery key or message backup, so setting one up replaces nothing.
 * - `unfinished`: this device holds the account's identity, but no recovery key opens all of it yet.
 * - `set`: anything else. Setting up could replace something, so it isn't offered.
 */
export type IdentityState = 'none' | 'unfinished' | 'set';

/** `incomplete`: a reset replaced the identity, but a later step failed, so the new recovery key may or may not work. */
export type IdentityErrorCode =
  | 'exists' | 'unsupportedAuth' | 'cryptoNotReady' | 'offline' | 'failed' | 'busy' | 'cancelled' | 'incomplete';

export class IdentityError extends Error {
  readonly code: IdentityErrorCode;

  constructor(code: IdentityErrorCode, cause?: unknown) {
    super(code, { cause });
    this.name = 'IdentityError';
    this.code = code;
  }
}

export interface IdentityAttempt {
  /** False once the session this attempt belongs to has ended. */
  isActive(): boolean;
  /** The account password, or null when the person gives up. Only called when the server asks for it. */
  requestPassword(previousWasWrong: boolean): Promise<string | null>;
}

interface AccountKeys {
  state: IdentityState;
  secretStorageKeyId: string | null;
  backup: KeyBackupInfo | null;
}

export async function identityState(client: MatrixClient): Promise<IdentityState> {
  try {
    return (await readAccountKeys(client, requireCrypto(client))).state;
  } catch (err) {
    throw asIdentityError(err);
  }
}

/** A new recovery key. Nothing is stored or sent until `setUpIdentity`. */
export async function createRecoveryKey(client: MatrixClient): Promise<string> {
  const { encodedPrivateKey, privateKey } = await requireCrypto(client).createRecoveryKeyFromPassphrase();
  privateKey.fill(0);
  if (!encodedPrivateKey) throw new IdentityError('failed');
  return encodedPrivateKey;
}

/**
 * Creates the account's identity, message backup and secret storage, opened by `recoveryKey`, and verifies this device.
 * It never replaces an identity: one that exists is only completed, and only when this device holds it.
 */
export async function setUpIdentity(
  client: MatrixClient,
  holder: RecoveryKeyHolder,
  recoveryKey: string,
  attempt: IdentityAttempt,
): Promise<void> {
  const ensureActive = () => {
    if (!attempt.isActive()) throw new IdentityError('cancelled');
  };
  try {
    const crypto = requireCrypto(client);
    const { state, secretStorageKeyId, backup } = await readAccountKeys(client, crypto);
    ensureActive();
    if (state === 'set') throw new IdentityError('exists');
    if (state === 'none') {
      // Not `bootstrapCrossSigning({})`: before matrix-js-sdk 45.3 an attempt that failed to publish left its keys in this
      // browser, and that would see them and do nothing.
      await crypto.bootstrapCrossSigning({
        setupNewCrossSigning: true,
        authUploadDeviceSigningKeys: (upload) => authorise(client, attempt, ensureActive, upload),
      });
      ensureActive();
    }

    // The backup comes first when it can: interrupted after it, the missing recovery key shows that setup isn't finished.
    // The other way round, an account without a backup looks the same as one whose owner turned it off.
    const backupFirst = !backup && !secretStorageKeyId;
    if (backupFirst) {
      await crypto.resetKeyBackup();
      ensureActive();
    }
    await crypto.bootstrapSecretStorage({
      setupNewSecretStorage: true,
      // Making a backup deletes the one on the server.
      setupNewKeyBackup: !backup && !backupFirst,
      createSecretStorageKey: async () => ({ privateKey: decodeRecoveryKey(recoveryKey), encodedPrivateKey: recoveryKey }),
    });
    ensureActive();

    // The SDK skips secrets it can't store instead of failing, so ask the server what is really there.
    const result = await readAccountKeys(client, crypto);
    ensureActive();
    if (result.state !== 'set' || !(await crypto.isCrossSigningReady())) throw new IdentityError('failed');
  } catch (err) {
    throw asIdentityError(err);
  } finally {
    holder.clear();
  }
}

/**
 * Replaces the account's cross-signing identity, resets the key backup, and creates fresh
 * secret storage encrypted with `recoveryKey`. Unlike `setUpIdentity`, this explicitly
 * overwrites an existing identity. The old backup is deleted, so messages that only it could open are lost
 * and the previous recovery key opens nothing. Fails with `incomplete` once the old identity is gone.
 */
export async function resetIdentity(
  client: MatrixClient,
  holder: RecoveryKeyHolder,
  recoveryKey: string,
  attempt: IdentityAttempt,
): Promise<void> {
  const ensureActive = () => {
    if (!attempt.isActive()) throw new IdentityError('cancelled');
  };
  let replaced = false;
  try {
    const crypto = requireCrypto(client);
    ensureActive();
    // Not `bootstrapCrossSigning`: that publishes the new identity, then fails to store it under the old recovery key, which
    // nobody typed. This changes nothing until the server accepts the new identity, then removes the old recovery key and backup.
    await crypto.resetEncryption(async (upload) => {
      await authoriseReset(client, attempt, ensureActive, upload);
      replaced = true;
    });
    ensureActive();
    await crypto.bootstrapSecretStorage({
      setupNewSecretStorage: true,
      setupNewKeyBackup: false,
      createSecretStorageKey: async () => ({ privateKey: decodeRecoveryKey(recoveryKey), encodedPrivateKey: recoveryKey }),
    });
    ensureActive();
    const result = await readAccountKeys(client, crypto);
    ensureActive();
    if (result.state !== 'set' || !(await crypto.isCrossSigningReady())) throw new IdentityError('failed');
  } catch (err) {
    // The caller must show the new key all the same: nothing else can.
    if (replaced && attempt.isActive()) throw new IdentityError('incomplete', err);
    throw asIdentityError(err);
  } finally {
    holder.clear();
  }
}

type UploadKeys = (auth: { type: string; [key: string]: unknown } | null) => Promise<void>;

/** Authorizes replacing an existing identity via account password UIAA. */
async function authoriseReset(client: MatrixClient, attempt: IdentityAttempt, ensureActive: () => void, upload: UploadKeys): Promise<void> {
  let challenge: MatrixError;
  try {
    await upload(null);
    return;
  } catch (err) {
    if (!isAuthChallenge(err)) throw err;
    challenge = err;
  }
  for (let wrong = false; ; wrong = true) {
    ensureActive();
    if (!acceptsPassword(challenge)) throw new IdentityError('unsupportedAuth');
    const password = await attempt.requestPassword(wrong);
    ensureActive();
    if (password === null) throw new IdentityError('cancelled');
    ensureActive();
    try {
      await upload(passwordAuth(client, challenge, password));
      return;
    } catch (err) {
      if (!isAuthChallenge(err)) throw err;
      challenge = err;
    }
  }
}

/** Publishes the new keys, with the account password only if the server wants it. */
async function authorise(client: MatrixClient, attempt: IdentityAttempt, ensureActive: () => void, upload: UploadKeys): Promise<void> {
  let challenge: MatrixError;
  try {
    // Servers take a first identity without a password, but never a replacement.
    await upload(null);
    return;
  } catch (err) {
    if (!isAuthChallenge(err)) throw err;
    challenge = err;
  }
  // The password would also let the upload replace an identity that another device made in the meantime.
  if (await publishedMasterKey(client)) throw new IdentityError('exists');
  for (let wrong = false; ; wrong = true) {
    ensureActive();
    if (!acceptsPassword(challenge)) throw new IdentityError('unsupportedAuth');
    const password = await attempt.requestPassword(wrong);
    ensureActive();
    if (password === null) throw new IdentityError('cancelled');
    if (await publishedMasterKey(client)) throw new IdentityError('exists');
    ensureActive();
    try {
      await upload(passwordAuth(client, challenge, password));
      return;
    } catch (err) {
      if (!isAuthChallenge(err)) throw err;
      challenge = err;
    }
  }
}

/** Read from the server: this device's own copy can hold keys that were never published, or miss ones made elsewhere. */
async function readAccountKeys(client: MatrixClient, crypto: CryptoApi): Promise<AccountKeys> {
  const [masterKey, defaultKey, backup] = await Promise.all([
    publishedMasterKey(client),
    accountData<{ key?: string }>(client, 'm.secret_storage.default_key'),
    getOrNull<KeyBackupInfo>(client, '/room_keys/version'),
  ]);
  const secretStorageKeyId = defaultKey?.key ?? null;
  const keys = { secretStorageKeyId, backup };
  if (!masterKey) return { ...keys, state: secretStorageKeyId || backup ? 'set' : 'none' };

  // Also fetches the public identity, which the next line compares with this device's private keys.
  await crypto.userHasCrossSigningKeys(client.getSafeUserId(), true);
  if ((await crypto.getCrossSigningKeyId()) !== masterKey) return { ...keys, state: 'set' };
  // A backup this device can't open would stay closed to the new recovery key too.
  if (backup && !(await crypto.isKeyBackupTrusted(backup)).matchesDecryptionKey) return { ...keys, state: 'set' };
  if (!secretStorageKeyId) return { ...keys, state: 'unfinished' };
  const secrets = await Promise.all(
    [...CROSS_SIGNING_SECRETS, ...(backup ? ['m.megolm_backup.v1'] : [])].map((name) =>
      accountData<{ encrypted?: Record<string, unknown> }>(client, name),
    ),
  );
  const complete = secrets.every((secret) => secret?.encrypted && secretStorageKeyId in secret.encrypted);
  return { ...keys, state: complete ? 'set' : 'unfinished' };
}

async function publishedMasterKey(client: MatrixClient): Promise<string | null> {
  const userId = client.getSafeUserId();
  const { master_keys: masterKeys, failures } = await client.downloadKeysForUsers([userId]);
  if (failures && Object.keys(failures).length > 0) throw new Error('The server couldn’t look up the account’s keys.');
  return Object.values(masterKeys?.[userId]?.keys ?? {})[0] ?? null;
}

function accountData<T>(client: MatrixClient, type: string): Promise<T | null> {
  return getOrNull(client, `/user/${encodeURIComponent(client.getSafeUserId())}/account_data/${encodeURIComponent(type)}`);
}

/** Null only when the server says there is none: any other failure must not pass for an empty account. */
async function getOrNull<T>(client: MatrixClient, path: string): Promise<T | null> {
  try {
    return await client.http.authedRequest<T>(Method.Get, path, undefined, undefined, { prefix: '/_matrix/client/v3' });
  } catch (err) {
    if (err instanceof MatrixError && err.errcode === 'M_NOT_FOUND') return null;
    throw err;
  }
}

function requireCrypto(client: MatrixClient): CryptoApi {
  const crypto = client.getCrypto();
  if (!crypto) throw new IdentityError('cryptoNotReady');
  return crypto;
}

function asIdentityError(err: unknown): IdentityError {
  if (err instanceof IdentityError) return err;
  return new IdentityError(isOffline(err) ? 'offline' : 'failed', err);
}
