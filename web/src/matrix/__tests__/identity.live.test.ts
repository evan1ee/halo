// @vitest-environment node
/// <reference types="node" />
import type { MatrixClient } from 'matrix-js-sdk';
import { describe, expect, it, vi } from 'vitest';
import { createAccount, deactivate, signInDevice } from '../../../e2e/support/recoveryAccount.mjs';
import { createRecoveryKey, identityState, setUpIdentity } from '../identity';
import { recover, RecoveryKeyHolder } from '../recovery';

const attempt = {
  isActive: () => true,
  requestPassword: async () => { throw new Error('A first identity needs no password on this server.'); },
};

describe.skipIf(process.env.HALO_LIVE_SYNAPSE !== '1')('setUpIdentity, against local Synapse', { timeout: 60_000 }, () => {
  /** Each test has its own account, so they can run side by side. */
  function newAccount(onTestFinished: (cleanup: () => Promise<void>) => void) {
    const account = createAccount();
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
    // This device now takes its own unpublished keys for an identity.
    expect(await crypto.isCrossSigningReady()).toBe(true);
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
});
