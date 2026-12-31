// @vitest-environment node
/// <reference types="node" />
import type { MatrixClient } from 'matrix-js-sdk';
import { describe, expect, it, vi } from 'vitest';
import { createAccount, deactivate, signInDevice } from '../../../e2e/support/recoveryAccount.mjs';
import { createRecoveryKey, identityState, resetIdentity, setUpIdentity } from '../identity';
import { recover, RecoveryKeyHolder } from '../recovery';

const attempt = {
  isActive: () => true,
  requestPassword: async () => { throw new Error('A first identity needs no password on this server.'); },
};

describe.skipIf(process.env.HALO_LIVE_SYNAPSE !== '1')('setUpIdentity, against local Synapse', { timeout: 60_000 }, () => {
  /** Each test has its own account, so they can run side by side. */
  function newAccount(onTestFinished: (cleanup: () => Promise<void>) => void, account = createAccount()) {
    const clients: MatrixClient[] = [];
    onTestFinished(async () => {
      for (const client of clients) client.stopClient();
      await deactivate(account);
    });
    return async function newDevice() {
      const holder = new RecoveryKeyHolder();
      const client = await signInDevice(account, holder);
      clients.push(client);
      return { client, holder, crypto: client.getCrypto()! };
    };
  }

  async function masterKey(client: MatrixClient) {
    const user = client.getSafeUserId();
    return (await client.downloadKeysForUsers([user])).master_keys?.[user]?.keys;
  }

  it.concurrent('gives a new account an identity whose recovery key verifies another device', async ({ onTestFinished }) => {
    const newDevice = newAccount(onTestFinished);
    const { client, holder } = await newDevice();
    expect(await identityState(client)).toBe('none');
    const key = await createRecoveryKey(client);
    expect(await identityState(client)).toBe('none');
    await setUpIdentity(client, holder, key, attempt);
    expect(await identityState(client)).toBe('set');

    const other = await newDevice();
    expect(await identityState(other.client)).toBe('set');
    expect(await recover(other.client, other.holder, key, attempt)).toMatchObject({ verified: true, history: { state: 'restored' } });
    const first = await other.crypto.getDeviceVerificationStatus(client.getSafeUserId(), client.getDeviceId()!);
    expect(first?.crossSigningVerified).toBe(true);
  });

  it.concurrent('leaves an identity made on another device alone', async ({ onTestFinished }) => {
    const newDevice = newAccount(onTestFinished);
    const { client, holder } = await newDevice();
    const other = await newDevice();
    await setUpIdentity(client, holder, await createRecoveryKey(client), attempt);
    const identity = await masterKey(client);
    await expect(setUpIdentity(other.client, other.holder, await createRecoveryKey(other.client), attempt)).rejects.toMatchObject({ code: 'exists' });
    expect(await masterKey(client)).toEqual(identity);
  });

  it.concurrent('publishes on the next attempt after the first one failed to', async ({ onTestFinished }) => {
    const newDevice = newAccount(onTestFinished);
    const { client, holder, crypto } = await newDevice();
    await expect(crypto.bootstrapCrossSigning({
      setupNewCrossSigning: true,
      authUploadDeviceSigningKeys: async () => { throw new Error('Connection lost'); },
    })).rejects.toThrow('Connection lost');
    // Keys that were never published don't pass for an identity here.
    expect(await crypto.isCrossSigningReady()).toBe(false);
    expect(await identityState(client)).toBe('none');
    await setUpIdentity(client, holder, await createRecoveryKey(client), attempt);
    expect(await identityState(client)).toBe('set');
  });

  it.concurrent.for([
    ['the backup', 'resetKeyBackup'],
    ['the recovery key', 'bootstrapSecretStorage'],
  ] as const)('finishes the same identity after being interrupted before %s', async ([, step], { onTestFinished }) => {
    const newDevice = newAccount(onTestFinished);
    const { client, holder, crypto } = await newDevice();
    vi.spyOn(crypto, step).mockRejectedValueOnce(new Error('Closed'));
    await expect(setUpIdentity(client, holder, await createRecoveryKey(client), attempt)).rejects.toMatchObject({ code: 'failed' });
    expect(await identityState(client)).toBe('unfinished');
    const identity = await masterKey(client);
    const backup = await crypto.getKeyBackupInfo();

    const key = await createRecoveryKey(client);
    await setUpIdentity(client, holder, key, attempt);
    expect(await identityState(client)).toBe('set');
    expect(await masterKey(client)).toEqual(identity);
    if (backup) expect((await crypto.getKeyBackupInfo())?.version).toBe(backup.version);
    const other = await newDevice();
    expect(await recover(other.client, other.holder, key, attempt)).toMatchObject({ verified: true, history: { state: 'restored' } });
  });

  it.concurrent.for(['m.cross_signing.self_signing', 'm.megolm_backup.v1'] as const)('finishes when %s was never stored', async (name, { onTestFinished }) => {
    const newDevice = newAccount(onTestFinished);
    const { client, holder } = await newDevice();
    await setUpIdentity(client, holder, await createRecoveryKey(client), attempt);
    await client.setAccountData(name, {} as never);
    expect(await identityState(client)).toBe('unfinished');
    const key = await createRecoveryKey(client);
    await setUpIdentity(client, holder, key, attempt);
    const other = await newDevice();
    expect(await recover(other.client, other.holder, key, attempt)).toMatchObject({ verified: true, history: { state: 'restored' } });
  });

  it.concurrent('replaces an identity that has a recovery key, and only the new key opens it', async ({ onTestFinished }) => {
    const account = createAccount();
    const newDevice = newAccount(onTestFinished, account);
    const { client, holder } = await newDevice();
    const oldKey = await createRecoveryKey(client);
    await setUpIdentity(client, holder, oldKey, attempt);
    const oldIdentity = await masterKey(client);

    const newKey = await createRecoveryKey(client);
    await resetIdentity(client, holder, newKey, { isActive: () => true, requestPassword: async () => account.password });
    expect(await identityState(client)).toBe('set');
    expect(await masterKey(client)).not.toEqual(oldIdentity);

    const other = await newDevice();
    await expect(recover(other.client, other.holder, oldKey, attempt)).rejects.toMatchObject({ code: 'wrongKey' });
    expect(await recover(other.client, other.holder, newKey, attempt)).toMatchObject({ verified: true, history: { state: 'restored' } });
  });

  it.concurrent('keeps the identity and its recovery key when the person gives up on the password', async ({ onTestFinished }) => {
    const newDevice = newAccount(onTestFinished);
    const { client, holder, crypto } = await newDevice();
    const key = await createRecoveryKey(client);
    await setUpIdentity(client, holder, key, attempt);
    const identity = await masterKey(client);
    await expect(resetIdentity(client, holder, await createRecoveryKey(client), { isActive: () => true, requestPassword: async () => null }))
      .rejects.toMatchObject({ code: 'cancelled' });
    expect(await masterKey(client)).toEqual(identity);
    expect(await crypto.isCrossSigningReady()).toBe(true);
    const other = await newDevice();
    expect(await recover(other.client, other.holder, key, attempt)).toMatchObject({ verified: true, history: { state: 'restored' } });
  });
});
