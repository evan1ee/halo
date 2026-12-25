import { openDB } from 'idb';
import { expect, it } from 'vitest';
import { HaloStorage } from '../haloDb';

it("forgets the cards of a version that didn't ask who sent them, and nothing else", async () => {
  const old = await openDB('halo-web-derived', 1, {
    upgrade(db) {
      db.createObjectStore('sessions', { keyPath: 'userId' });
      for (const name of ['readIntents', 'searchIndex', 'cardIndex']) {
        const store = db.createObjectStore(name, { keyPath: 'key' });
        store.createIndex('by-user', 'userId');
        if (name === 'searchIndex') store.createIndex('by-room', ['userId', 'roomId']);
      }
      db.createObjectStore('preferences', { keyPath: 'id' });
    },
  });
  await old.put('cardIndex', { key: 'k', userId: '@a:x.org', roomId: '!r', eventId: '$1', issuedAt: 1 });
  await old.put('sessions', { userId: '@a:x.org' });
  old.close();
  expect(await HaloStorage.listCards('@a:x.org')).toEqual([]);
  expect(await HaloStorage.listSessions()).toHaveLength(1);
});
