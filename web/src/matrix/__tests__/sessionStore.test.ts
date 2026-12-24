import * as sdk from 'matrix-js-sdk';
import { afterEach, expect, it, vi } from 'vitest';
import { haloMatrix } from '../client';

const session = {
  userId: '@me:example.org',
  homeserverUrl: 'https://example.org',
  accessToken: 'token',
  deviceId: 'DEVICE',
  createdAt: 0,
};

afterEach(async () => {
  await haloMatrix.stop();
  vi.restoreAllMocks();
});

// Without the saved position the server doesn't say whose devices changed while Halo was closed, so messages were encrypted
// without the new devices and stayed unreadable there.
it('continues from the saved sync position once a contact’s presence was saved', async () => {
  const saved = new sdk.IndexedDBStore({ indexedDB, dbName: 'halo__me_example_org_sync' });
  sdk.createClient({ baseUrl: session.homeserverUrl, userId: session.userId, store: saved });
  await saved.startup();
  const contact = new sdk.User('@friend:example.org');
  contact.setPresenceEvent(
    new sdk.MatrixEvent({ type: 'm.presence', sender: contact.userId, content: { presence: 'online' } }),
  );
  saved.storeUser(contact);
  await saved.setSyncData({ next_batch: 'saved-position', rooms: {} } as never);
  await saved.save(true);
  await saved.destroy();

  vi.spyOn(sdk.MatrixClient.prototype, 'initRustCrypto').mockResolvedValue();
  vi.spyOn(sdk.MatrixClient.prototype, 'startClient').mockResolvedValue();
  const client = await haloMatrix.startSession(session);
  expect(await client.store.getSavedSyncToken()).toBe('saved-position');
});
