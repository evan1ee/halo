// @vitest-environment node
/// <reference types="node" />
import { Method, type MatrixClient } from 'matrix-js-sdk';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { deactivate, setUpRecovery, signInDevice, type RecoveryAccount } from '../../../e2e/support/recoveryAccount.mjs';
import { recover, RecoveryKeyHolder } from '../recovery';

const attempt = { isActive: () => true };

describe.skipIf(process.env.HALO_LIVE_SYNAPSE !== '1')('recover, against local Synapse', { timeout: 60_000 }, () => {
  const clients: MatrixClient[] = [];
  let account: RecoveryAccount | undefined;
  let owner: MatrixClient;
  let recoveryKey: string;

  async function newDevice() {
    const holder = new RecoveryKeyHolder();
    const client = await signInDevice(account!, { getSecretStorageKey: holder.getSecretStorageKey });
    clients.push(client);
    return { client, holder, crypto: client.getCrypto()! };
  }

  async function publishedIdentity() {
    const user = owner.getSafeUserId();
    const reply = await owner.http.authedRequest<{ master_keys: Record<string, { keys: object }> }>(
      Method.Post, '/keys/query', undefined, { device_keys: { [user]: [] } }, { prefix: '/_matrix/client/v3' },
    );
    return reply.master_keys[user]!.keys;
  }

  beforeAll(async () => {
    ({ account, client: owner, recoveryKey } = await setUpRecovery());
    clients.push(owner);
  }, 60_000);

  afterAll(async () => {
    for (const client of clients) client.stopClient();
    if (account) await deactivate(account);
  });

  it('replaces a wrong backup key that an earlier version stored, and other devices see this one as verified', async () => {
    const { client, holder, crypto } = await newDevice();
    const backup = (await crypto.getKeyBackupInfo())!;
    await crypto.storeSessionBackupPrivateKey(new Uint8Array(32).fill(7), backup.version!);
    expect(await recover(client, holder, recoveryKey, attempt)).toEqual({
      verified: true,
      history: { state: 'restored', imported: 1, total: 1 },
    });
    expect(await crypto.isKeyBackupTrusted(backup)).toMatchObject({ matchesDecryptionKey: true });

    const user = owner.getSafeUserId();
    await expect.poll(async () => {
      await owner.getCrypto()!.userHasCrossSigningKeys(user, true);
      return (await owner.getCrypto()!.getDeviceVerificationStatus(user, client.getDeviceId()!))?.crossSigningVerified;
    }, { timeout: 15_000 }).toBe(true);
  });

  it('keeps the account’s identity when a signing key is not in secret storage', async () => {
    const identity = await publishedIdentity();
    await owner.setAccountData('m.cross_signing.user_signing', {} as never);
    const { client, holder } = await newDevice();
    const secret = await client.getAccountDataFromServer('m.cross_signing.master');
    expect(await recover(client, holder, recoveryKey, attempt)).toEqual({
      verified: false,
      history: { state: 'restored', imported: 1, total: 1 },
    });
    expect(await publishedIdentity()).toEqual(identity);
    expect(secret).toBeTruthy();
    expect(await client.getAccountDataFromServer('m.cross_signing.master')).toEqual(secret);
  });
});
