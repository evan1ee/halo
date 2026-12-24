import { ConnectionError, MatrixError, type MatrixClient } from 'matrix-js-sdk';
import { deriveRecoveryKeyFromPassphrase, encodeRecoveryKey, ImportRoomKeyStage } from 'matrix-js-sdk/lib/crypto-api/index.js';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { MAX_PASSPHRASE_ITERATIONS, recover, RecoveryKeyHolder } from '../recovery';

const KEY = new Uint8Array(32).map((_, index) => index + 1);
const TEXT = encodeRecoveryKey(KEY)!;
const PASSPHRASE = { algorithm: 'm.pbkdf2', salt: 'salt', iterations: 10, bits: 256 };

function fakeAccount({ key = KEY, passphrase }: { key?: Uint8Array; passphrase?: unknown } = {}) {
  const holder = new RecoveryKeyHolder();
  const description = { algorithm: 'm.secret_storage.v1.aes-hmac-sha2', iv: 'iv', mac: 'mac', passphrase };
  const calls: string[] = [];
  const unlocked = async () => Boolean(await holder.getSecretStorageKey({ keys: { main: description } }));
  const crypto = {
    userHasCrossSigningKeys: vi.fn(async () => true),
    bootstrapCrossSigning: vi.fn(async () => { calls.push(`verify, unlocked: ${await unlocked()}`); }),
    isCrossSigningReady: vi.fn(async () => true),
    checkKeyBackupAndEnable: vi.fn(async (): Promise<object | null> => ({})),
    loadSessionBackupPrivateKeyFromSecretStorage: vi.fn(async () => { calls.push(`load, unlocked: ${await unlocked()}`); }),
    restoreKeyBackup: vi.fn(async (opts?: { progressCallback?: (progress: object) => void }) => {
      calls.push('restore');
      opts?.progressCallback?.({ stage: ImportRoomKeyStage.Fetch });
      opts?.progressCallback?.({ stage: ImportRoomKeyStage.LoadKeys, successes: 2, failures: 0, total: 3 });
      return { imported: 3, total: 3 };
    }),
  };
  const secretStorage = {
    getKey: vi.fn(async (): Promise<unknown> => ['main', description]),
    checkKey: vi.fn(async (candidate: Uint8Array) => candidate.every((byte, index) => byte === key[index])),
    isStored: vi.fn(async (): Promise<object | null> => ({ main: description })),
  };
  const http = { authedRequest: vi.fn(async (): Promise<object> => ({})) };
  const client = { getCrypto: () => crypto, getSafeUserId: () => '@me:example.org', secretStorage, http } as unknown as MatrixClient;
  let active = true;
  const onProgress = vi.fn();
  return {
    crypto, secretStorage, http, holder, calls, onProgress, unlocked,
    end: () => { active = false; },
    recover: (input = TEXT) => recover(client, holder, input, { isActive: () => active, onProgress }),
  };
}

beforeEach(() => { vi.spyOn(console, 'warn').mockImplementation(() => {}); });
afterEach(() => { vi.restoreAllMocks(); });

describe('recover', () => {
  it('verifies the device, then restores, and holds the key only meanwhile', async () => {
    const account = fakeAccount();
    expect(await account.unlocked()).toBe(false);
    expect(await account.recover()).toEqual({ verified: true, history: { state: 'restored', imported: 3, total: 3 } });
    expect(account.calls).toEqual(['verify, unlocked: true', 'load, unlocked: true', 'restore']);
    expect(account.onProgress.mock.calls).toEqual([[2, 3]]);
    expect(await account.unlocked()).toBe(false);
  });

  it.each([
    ['line breaks', TEXT.replaceAll(' ', '\n')],
    ['non-breaking spaces', TEXT.replaceAll(' ', '\u00a0')],
    ['no spaces and a trailing newline', `${TEXT.replaceAll(' ', '')}\n`],
  ])('accepts a key pasted with %s', async (_, pasted) => {
    expect((await fakeAccount().recover(pasted)).verified).toBe(true);
  });

  it.each([
    ['another account’s key', encodeRecoveryKey(new Uint8Array(32).fill(9))!],
    ['a changed character', TEXT.slice(0, -1) + (TEXT.endsWith('a') ? 'b' : 'a')],
    ['other text', 'not a key'],
  ])('changes nothing for %s', async (_, input) => {
    const account = fakeAccount();
    await expect(account.recover(input)).rejects.toMatchObject({ code: 'wrongKey' });
    expect(account.calls).toEqual([]);
    expect(account.crypto.checkKeyBackupAndEnable).not.toHaveBeenCalled();
    expect(await account.unlocked()).toBe(false);
  });

  it('accepts the passphrase the key was made from, spaces included', async () => {
    const key = await deriveRecoveryKeyFromPassphrase(' correct horse ', PASSPHRASE.salt, PASSPHRASE.iterations, 256);
    const account = fakeAccount({ key, passphrase: PASSPHRASE });
    await expect(account.recover('correct horse')).rejects.toMatchObject({ code: 'wrongKey' });
    expect((await account.recover(' correct horse ')).verified).toBe(true);
  });

  it('refuses a passphrase setting that would freeze the page', async () => {
    const account = fakeAccount({ passphrase: { ...PASSPHRASE, iterations: MAX_PASSPHRASE_ITERATIONS + 1 } });
    await expect(account.recover('correct horse')).rejects.toMatchObject({ code: 'failed' });
  });

  it('says so when the account has no recovery key', async () => {
    const account = fakeAccount();
    account.secretStorage.getKey.mockResolvedValue(null);
    await expect(account.recover()).rejects.toMatchObject({ code: 'noRecoveryKey' });
  });

  // bootstrapCrossSigning would replace the account's identity and overwrite secret storage.
  it.each([
    ['missing', null],
    ['locked with another key', { other: {} }],
  ])('never sets up new account keys when a secret is %s', async (_, third) => {
    const account = fakeAccount();
    account.secretStorage.isStored.mockResolvedValueOnce({ main: {} }).mockResolvedValueOnce({ main: {} }).mockResolvedValueOnce(third);
    expect(await account.recover()).toEqual({ verified: false, history: { state: 'restored', imported: 3, total: 3 } });
    expect(account.crypto.bootstrapCrossSigning).not.toHaveBeenCalled();
  });

  it('never sets up new account keys when the account has no identity', async () => {
    const account = fakeAccount();
    account.crypto.userHasCrossSigningKeys.mockResolvedValue(false);
    expect((await account.recover()).verified).toBe(false);
    expect(account.crypto.bootstrapCrossSigning).not.toHaveBeenCalled();
  });

  it('still restores when verifying fails', async () => {
    const account = fakeAccount();
    account.crypto.bootstrapCrossSigning.mockRejectedValue(new Error('no'));
    expect(await account.recover()).toEqual({ verified: false, history: { state: 'restored', imported: 3, total: 3 } });
  });

  it('still counts as verified when restoring fails', async () => {
    const account = fakeAccount();
    account.crypto.restoreKeyBackup.mockRejectedValue(new ConnectionError('down'));
    expect(await account.recover()).toEqual({ verified: true, history: { state: 'failed', offline: true } });
  });

  it('does not call it restored when no key could be read', async () => {
    const account = fakeAccount();
    account.crypto.restoreKeyBackup.mockResolvedValue({ imported: 0, total: 120 });
    expect((await account.recover()).history).toEqual({ state: 'failed', offline: false });
  });

  it('reports no backup only when the server says so', async () => {
    const account = fakeAccount();
    account.crypto.checkKeyBackupAndEnable.mockResolvedValue(null);
    account.http.authedRequest.mockRejectedValueOnce(new MatrixError({ errcode: 'M_NOT_FOUND' }, 404));
    expect((await account.recover()).history).toEqual({ state: 'noBackup' });
    account.http.authedRequest.mockRejectedValueOnce(new ConnectionError('down'));
    expect((await account.recover()).history).toEqual({ state: 'failed', offline: true });
  });

  it('is one failure when neither half worked', async () => {
    const account = fakeAccount();
    account.crypto.bootstrapCrossSigning.mockRejectedValue(new ConnectionError('down'));
    account.crypto.loadSessionBackupPrivateKeyFromSecretStorage.mockRejectedValue(new ConnectionError('down'));
    await expect(account.recover()).rejects.toMatchObject({ code: 'offline' });
  });

  it('stops when the session ends', async () => {
    const account = fakeAccount();
    account.crypto.bootstrapCrossSigning.mockImplementation(async () => account.end());
    await expect(account.recover()).rejects.toMatchObject({ code: 'cancelled' });
    expect(account.crypto.loadSessionBackupPrivateKeyFromSecretStorage).not.toHaveBeenCalled();
    expect(await account.unlocked()).toBe(false);
  });

});
