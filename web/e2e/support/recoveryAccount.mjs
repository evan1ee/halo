// A second Matrix client, without a browser, that sets up recovery and a backup on a new local account.
// Run directly it prints what the browser test needs: Playwright can't load matrix-js-sdk itself.
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { ClientEvent, createClient, Method, SyncState } from 'matrix-js-sdk';

const baseUrl = 'http://127.0.0.1:8008';
export const OLD_MESSAGE = 'Sent before this browser existed';
const createUser = fileURLToPath(new URL('../../../infra/dev/create-user.sh', import.meta.url));

const passwordLogin = ({ user, password }) => ({ type: 'm.login.password', identifier: { type: 'm.id.user', user }, password });

/** An account per run: matrix-js-sdk loses the new signing keys when it resets the identity of an account that has one. */
export function createAccount() {
  const account = { user: `webrecovery${Date.now()}${randomBytes(3).toString('hex')}`, password: randomBytes(16).toString('hex') };
  execFileSync(createUser, [account.user], { env: { ...process.env, HALO_DEV_PASSWORD: account.password }, stdio: ['ignore', 'ignore', 'inherit'] });
  return account;
}

export async function deactivate(account) {
  const { access_token: accessToken, user_id: userId, device_id: deviceId } = await createClient({ baseUrl }).loginRequest(passwordLogin(account));
  await createClient({ baseUrl, accessToken, userId, deviceId }).deactivateAccount(passwordLogin(account), true);
}

export async function signInDevice(account, cryptoCallbacks) {
  const session = await createClient({ baseUrl }).loginRequest(passwordLogin(account));
  const client = createClient({
    baseUrl,
    userId: session.user_id,
    deviceId: session.device_id,
    accessToken: session.access_token,
    cryptoCallbacks,
  });
  await client.initRustCrypto({ useIndexedDB: false });
  const prepared = new Promise((resolve) => {
    client.on(ClientEvent.Sync, (state) => { if (state === SyncState.Prepared) resolve(); });
  });
  await client.startClient({ initialSyncLimit: 5 });
  await prepared;
  return client;
}

async function until(check) {
  for (let tries = 0; tries < 60; tries += 1) {
    if (await check()) return;
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  throw new Error('Timed out setting up the recovery account.');
}

export async function setUpRecovery() {
  const account = createAccount();
  let held = null;
  const client = await signInDevice(account, {
    getSecretStorageKey: async () => held,
    cacheSecretStorageKey: (id, _description, key) => { held = [id, key]; },
  });
  const crypto = client.getCrypto();
  await crypto.bootstrapCrossSigning({
    authUploadDeviceSigningKeys: async (request) => { await request(passwordLogin(account)); },
  });
  const created = await crypto.createRecoveryKeyFromPassphrase();
  await crypto.bootstrapSecretStorage({ createSecretStorageKey: async () => created, setupNewSecretStorage: true, setupNewKeyBackup: true });

  const roomName = `Recovery ${Date.now()}`;
  const { room_id: roomId } = await client.createRoom({
    name: roomName,
    initial_state: [{ type: 'm.room.encryption', state_key: '', content: { algorithm: 'm.megolm.v1.aes-sha2' } }],
  });
  await until(() => crypto.isEncryptionEnabledInRoom(roomId));
  await client.sendTextMessage(roomId, OLD_MESSAGE);
  await until(async () => {
    const backup = await client.http.authedRequest(Method.Get, '/room_keys/version', undefined, undefined, { prefix: '/_matrix/client/v3' });
    return backup.count > 0;
  });
  return { account, client, recoveryKey: created.encodedPrivateKey, roomName };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [command, user, password] = [process.argv[2], process.env.HALO_RECOVERY_USER, process.env.HALO_RECOVERY_PASSWORD];
  if (command === 'deactivate') {
    await deactivate({ user, password });
    process.exit(0);
  }
  if (command === 'create') {
    process.stdout.write(`\n${JSON.stringify({ account: createAccount() })}\n`, () => process.exit(0));
  } else {
    const { account, client, recoveryKey, roomName } = await setUpRecovery();
    await client.logout(true);
    process.stdout.write(`\n${JSON.stringify({ account, recoveryKey, roomName })}\n`, () => process.exit(0));
  }
}
