import { ConnectionError, MatrixError, type MatrixClient } from 'matrix-js-sdk';
import { decodeRecoveryKey, encodeRecoveryKey, type CreateSecretStorageOpts } from 'matrix-js-sdk/lib/crypto-api/index.js';
import { describe, expect, it, vi } from 'vitest';
import { createRecoveryKey, identityState, resetIdentity, setUpIdentity } from '../identity';
import { RecoveryKeyHolder } from '../recovery';

const KEY = encodeRecoveryKey(new Uint8Array(32).map((_, index) => index + 1))!;
const OURS = 'our-master-key';
const NEW = 'our-new-master-key';
const SECRETS = ['m.cross_signing.master', 'm.cross_signing.self_signing', 'm.cross_signing.user_signing'];
const notFound = () => new MatrixError({ errcode: 'M_NOT_FOUND' }, 404);
const challenge = (stages: string[], errcode?: string) => new MatrixError({ errcode, session: 'uia', flows: [{ stages }] }, 401);

/** An account on a server, and one device of it. */
function fakeAccount() {
  const holder = new RecoveryKeyHolder();
  const calls: string[] = [];
  const server = {
    masterKey: null as string | null,
    backup: null as { version: string } | null,
    accountData: {} as Record<string, Record<string, unknown>>,
    /** What the server answers to an upload of signing keys, one entry per request; accepted once empty. */
    uploadAnswers: [] as Array<() => unknown>,
  };
  const device = { masterKey: null as string | null, holdsBackupKey: false };
  const upload = vi.fn(async (_auth: object | null) => {
    const answer = server.uploadAnswers.shift()?.();
    if (answer) throw answer;
    server.masterKey = OURS;
  });
  const unlocked = async () => Boolean(await holder.getSecretStorageKey({ keys: { main: {} } }));
  const makeBackup = () => {
    server.backup = { version: '1' };
    device.holdsBackupKey = true;
  };
  const crypto = {
    createRecoveryKeyFromPassphrase: vi.fn(async () => ({ privateKey: decodeRecoveryKey(KEY), encodedPrivateKey: KEY as string | undefined })),
    userHasCrossSigningKeys: vi.fn(async () => Boolean(server.masterKey)),
    getCrossSigningKeyId: vi.fn(async () => device.masterKey),
    isCrossSigningReady: vi.fn(async () => device.masterKey !== null),
    isKeyBackupTrusted: vi.fn(async () => ({ trusted: true, matchesDecryptionKey: device.holdsBackupKey })),
    bootstrapCrossSigning: vi.fn(async (opts: { authUploadDeviceSigningKeys(send: typeof upload): Promise<void> }) => {
      calls.push('identity');
      device.masterKey = OURS;
      await opts.authUploadDeviceSigningKeys(upload);
    }),
    /** Like the SDK's: nothing changes until the server took the new identity, then the old recovery key and backup go. */
    resetEncryption: vi.fn(async (authorise: (send: typeof upload) => Promise<void>) => {
      await authorise(upload);
      calls.push('identity replaced');
      server.masterKey = device.masterKey = NEW;
      server.accountData = {};
      makeBackup();
    }),
    resetKeyBackup: vi.fn(async () => {
      calls.push('backup');
      makeBackup();
    }),
    bootstrapSecretStorage: vi.fn(async (opts: CreateSecretStorageOpts) => {
      const { privateKey } = await opts.createSecretStorageKey!();
      holder.cacheSecretStorageKey('main', {}, privateKey);
      calls.push(`recovery key${opts.setupNewKeyBackup ? ' with backup' : ''}, unlocked: ${await unlocked()}`);
      if (opts.setupNewKeyBackup) makeBackup();
      server.accountData['m.secret_storage.default_key'] = { key: 'main' };
      for (const name of [...SECRETS, 'm.megolm_backup.v1']) server.accountData[name] = { encrypted: { main: {} } };
    }),
  };
  const authedRequest = vi.fn(async (_method: string, path: string): Promise<unknown> => {
    const found = path === '/room_keys/version' ? server.backup : server.accountData[decodeURIComponent(path.split('/').at(-1)!)];
    if (!found) throw notFound();
    return found;
  });
  const downloadKeysForUsers = vi.fn(async ([user]: string[]) => ({
    failures: {},
    master_keys: server.masterKey ? { [user!]: { keys: { [`ed25519:${server.masterKey}`]: server.masterKey } } } : {},
  }));
  let cryptoApi: typeof crypto | undefined = crypto;
  const client = {
    getCrypto: () => cryptoApi, getSafeUserId: () => '@me:example.org', http: { authedRequest }, downloadKeysForUsers,
  } as unknown as MatrixClient;
  let active = true;
  const requestPassword = vi.fn(async (_previousWasWrong: boolean): Promise<string | null> => 'secret');
  return {
    client, server, device, crypto, calls, upload, authedRequest, downloadKeysForUsers, requestPassword, unlocked,
    end: () => { active = false; },
    withoutCrypto: () => { cryptoApi = undefined; },
    state: () => identityState(client),
    setUp: () => setUpIdentity(client, holder, KEY, { isActive: () => active, requestPassword }),
    reset: () => resetIdentity(client, holder, KEY, { isActive: () => active, requestPassword }),
    /** The device holds the identity, and a recovery key opens it. */
    async complete() {
      server.masterKey = device.masterKey = OURS;
      await crypto.resetKeyBackup();
      await crypto.bootstrapSecretStorage({ createSecretStorageKey: async () => ({ privateKey: decodeRecoveryKey(KEY) }) });
      calls.length = 0;
      holder.clear();
      vi.clearAllMocks();
    },
  };
}

type Account = ReturnType<typeof fakeAccount>;

describe('identityState', () => {
  it('is none only for an account with no identity, recovery key or backup', async () => {
    expect(await fakeAccount().state()).toBe('none');
  });

  it.each<[string, (account: Account) => void]>([
    ['an identity this device doesn’t hold', ({ server }) => { server.masterKey = 'someone-elses'; }],
    ['an identity that replaced this device’s', ({ server, device }) => { server.masterKey = 'newer'; device.masterKey = OURS; }],
    ['an old recovery key without an identity', ({ server }) => { server.accountData['m.secret_storage.default_key'] = { key: 'old' }; }],
    ['an old backup without an identity', ({ server }) => { server.backup = { version: '7' }; }],
    ['a backup this device can’t open', ({ server, device }) => { server.masterKey = device.masterKey = OURS; server.backup = { version: '7' }; }],
  ])('is set, so nothing is offered, for %s', async (_, arrange) => {
    const account = fakeAccount();
    arrange(account);
    expect(await account.state()).toBe('set');
    await expect(account.setUp()).rejects.toMatchObject({ code: 'exists' });
    expect(account.calls).toEqual([]);
  });

  it('is none again after a deleted recovery key left an empty entry', async () => {
    const account = fakeAccount();
    account.server.accountData['m.secret_storage.default_key'] = {};
    expect(await account.state()).toBe('none');
  });

  it('is set once complete, also when the owner has no backup', async () => {
    const account = fakeAccount();
    await account.complete();
    expect(await account.state()).toBe('set');
    account.server.backup = null;
    delete account.server.accountData['m.megolm_backup.v1'];
    expect(await account.state()).toBe('set');
  });

  it.each([...SECRETS, 'm.megolm_backup.v1', 'm.secret_storage.default_key'])('is unfinished without %s', async (name) => {
    const account = fakeAccount();
    await account.complete();
    delete account.server.accountData[name];
    expect(await account.state()).toBe('unfinished');
  });

  it('never takes a failed request for an empty account', async () => {
    const offline = fakeAccount();
    offline.authedRequest.mockRejectedValue(new ConnectionError('offline'));
    await expect(offline.state()).rejects.toMatchObject({ code: 'offline' });
    const refused = fakeAccount();
    refused.authedRequest.mockRejectedValue(new MatrixError({ errcode: 'M_LIMIT_EXCEEDED' }, 429));
    await expect(refused.state()).rejects.toMatchObject({ code: 'failed' });
    const partial = fakeAccount();
    partial.downloadKeysForUsers.mockResolvedValue({ failures: { 'example.org': {} }, master_keys: {} });
    await expect(partial.setUp()).rejects.toMatchObject({ code: 'failed' });
    expect(partial.calls).toEqual([]);
  });

  it('needs encryption', async () => {
    const account = fakeAccount();
    account.withoutCrypto();
    await expect(account.state()).rejects.toMatchObject({ code: 'cryptoNotReady' });
    await expect(account.setUp()).rejects.toMatchObject({ code: 'cryptoNotReady' });
  });
});

describe('createRecoveryKey', () => {
  it('changes nothing', async () => {
    const account = fakeAccount();
    expect(await createRecoveryKey(account.client)).toBe(KEY);
    expect(account.calls).toEqual([]);
  });
});

describe('setUpIdentity', () => {
  it('makes identity, backup and recovery key in that order, and holds the key only meanwhile', async () => {
    const account = fakeAccount();
    await account.setUp();
    expect(account.calls).toEqual(['identity', 'backup', 'recovery key, unlocked: true']);
    expect(account.upload.mock.calls).toEqual([[null]]);
    expect(account.requestPassword).not.toHaveBeenCalled();
    expect(await account.unlocked()).toBe(false);
    expect(await account.state()).toBe('set');
  });

  it('completes the identity this device holds, and keeps its backup', async () => {
    const account = fakeAccount();
    await account.complete();
    delete account.server.accountData['m.secret_storage.default_key'];
    await account.setUp();
    expect(account.calls).toEqual(['recovery key, unlocked: true']);
  });

  it('makes a missing backup under the new recovery key when an incomplete old one exists', async () => {
    const account = fakeAccount();
    await account.complete();
    account.server.backup = null;
    delete account.server.accountData['m.cross_signing.master'];
    await account.setUp();
    expect(account.calls).toEqual(['recovery key with backup, unlocked: true']);
  });

  it('asks for the password only when the server does, and again after a wrong one', async () => {
    const account = fakeAccount();
    account.server.uploadAnswers = [() => challenge(['m.login.password']), () => challenge(['m.login.password'], 'M_FORBIDDEN')];
    await account.setUp();
    expect(account.requestPassword.mock.calls).toEqual([[false], [true]]);
    expect(account.upload).toHaveBeenLastCalledWith({
      type: 'm.login.password', identifier: { type: 'm.id.user', user: '@me:example.org' }, password: 'secret', session: 'uia',
    });
  });

  it('stops without a password when another device made an identity meanwhile', async () => {
    const account = fakeAccount();
    account.server.uploadAnswers = [() => { account.server.masterKey = 'from-iphone'; return challenge(['m.login.password']); }];
    await expect(account.setUp()).rejects.toMatchObject({ code: 'exists' });
    expect(account.requestPassword).not.toHaveBeenCalled();
    expect(account.server.masterKey).toBe('from-iphone');
    expect(account.calls).toEqual(['identity']);
  });

  it('doesn’t send the password when another device made an identity while it was typed', async () => {
    const account = fakeAccount();
    account.server.uploadAnswers = [() => challenge(['m.login.password'])];
    account.requestPassword.mockImplementation(async () => { account.server.masterKey = 'from-iphone'; return 'secret'; });
    await expect(account.setUp()).rejects.toMatchObject({ code: 'exists' });
    expect(account.upload).toHaveBeenCalledOnce();
  });

  it('stops when the server wants something other than a password', async () => {
    const account = fakeAccount();
    account.server.uploadAnswers = [() => challenge(['m.oauth'])];
    await expect(account.setUp()).rejects.toMatchObject({ code: 'unsupportedAuth' });
  });

  it('publishes on the next attempt after the person gave up on the password', async () => {
    const account = fakeAccount();
    account.server.uploadAnswers = [() => challenge(['m.login.password'])];
    account.requestPassword.mockResolvedValueOnce(null);
    await expect(account.setUp()).rejects.toMatchObject({ code: 'cancelled' });
    expect(account.server.masterKey).toBeNull();
    await account.setUp();
    expect(account.crypto.bootstrapCrossSigning).toHaveBeenLastCalledWith(expect.objectContaining({ setupNewCrossSigning: true }));
    expect(await account.state()).toBe('set');
  });

  it('stops when the session ends meanwhile', async () => {
    const account = fakeAccount();
    account.upload.mockImplementation(async () => { account.end(); });
    await expect(account.setUp()).rejects.toMatchObject({ code: 'cancelled' });
    expect(account.calls).toEqual(['identity']);
  });

  it('doesn’t report success when a secret wasn’t stored', async () => {
    const account = fakeAccount();
    account.crypto.bootstrapSecretStorage.mockImplementation(async () => {});
    await expect(account.setUp()).rejects.toMatchObject({ code: 'failed' });
  });

  it('forgets the key after a failure', async () => {
    const account = fakeAccount();
    const store = account.crypto.bootstrapSecretStorage.getMockImplementation()!;
    account.crypto.bootstrapSecretStorage.mockImplementation(async (opts) => { await store(opts); throw new ConnectionError('offline'); });
    await expect(account.setUp()).rejects.toMatchObject({ code: 'offline' });
    expect(await account.unlocked()).toBe(false);
  });
});

describe('resetIdentity', () => {
  it('replaces the identity, then stores it under the new recovery key', async () => {
    const account = fakeAccount();
    await account.complete();
    account.server.uploadAnswers = [() => challenge(['m.login.password'])];
    await account.reset();
    expect(account.requestPassword.mock.calls).toEqual([[false]]);
    expect(account.calls).toEqual(['identity replaced', 'recovery key, unlocked: true']);
    // It would publish the new identity and then fail for want of the old recovery key.
    expect(account.crypto.bootstrapCrossSigning).not.toHaveBeenCalled();
    expect(await account.state()).toBe('set');
    expect(await account.unlocked()).toBe(false);
  });

  it('changes nothing when the person gives up on the password', async () => {
    const account = fakeAccount();
    await account.complete();
    account.server.uploadAnswers = [() => challenge(['m.login.password'])];
    account.requestPassword.mockResolvedValueOnce(null);
    await expect(account.reset()).rejects.toMatchObject({ code: 'cancelled' });
    expect(account.calls).toEqual([]);
    expect(account.server.masterKey).toBe(OURS);
    expect(await account.state()).toBe('set');
  });

  it.each<[string, (account: Account) => void]>([
    ['the new recovery key couldn’t be stored', ({ crypto }) => { crypto.bootstrapSecretStorage.mockRejectedValueOnce(new ConnectionError('offline')); }],
    ['the last check failed', ({ crypto }) => { crypto.isCrossSigningReady.mockRejectedValueOnce(new ConnectionError('offline')); }],
  ])('says that the identity is already replaced when %s', async (_, arrange) => {
    const account = fakeAccount();
    await account.complete();
    arrange(account);
    await expect(account.reset()).rejects.toMatchObject({ code: 'incomplete' });
    expect(account.server.masterKey).toBe(NEW);
  });

  it('is an ordinary failure while the old identity is still there', async () => {
    const account = fakeAccount();
    await account.complete();
    account.server.uploadAnswers = [() => new ConnectionError('offline')];
    await expect(account.reset()).rejects.toMatchObject({ code: 'offline' });
    expect(account.server.masterKey).toBe(OURS);
  });

  it('hands no key to a session that has ended', async () => {
    const account = fakeAccount();
    await account.complete();
    account.crypto.bootstrapSecretStorage.mockImplementationOnce(async () => { account.end(); });
    await expect(account.reset()).rejects.toMatchObject({ code: 'cancelled' });
  });
});
