import { openDB, type DBSchema, type IDBPDatabase } from 'idb';

/**
 * Halo Web Derived Storage (IndexedDB).
 *
 * Domain Invariant (AGENTS.md §1):
 * Matrix state lives on the server and SDK replica (matrix-js-sdk IndexedDBStore + Rust crypto store).
 * `halo-web-derived` holds ONLY derived, rebuildable data (`searchIndex`, `cardIndex`) and
 * explicit local intents (`readIntents`, `sessionMeta`, `preferences`) — never a second copy of sync state.
 */

export interface StoredSession {
  userId: string;
  homeserverUrl: string;
  accessToken: string;
  deviceId: string;
  createdAt: number;
  refreshToken?: string;
  oidc?: {
    clientId: string;
    issuer: string;
    tokenEndpoint: string;
    revocationEndpoint: string;
    accountManagementUri?: string;
  };
}

export interface ReadIntentRecord {
  key: string; // `${userId}::${roomId}`
  userId: string;
  roomId: string;
  eventId: string;
  eventTs: number;
  confirmed: boolean;
  updatedAt: number;
}

export interface SearchIndexEntry {
  key: string; // `${userId}::${roomId}::${eventId}`
  userId: string;
  roomId: string;
  eventId: string;
  sender: string;
  body: string;
  bodyLower: string;
  timestamp: number;
}

export interface IndexedCardEntry {
  key: string; // `${userId}::${roomId}::${eventId}`
  userId: string;
  roomId: string;
  eventId: string;
  cardId: string;
  title: string;
  category: string;
  issuer: string;
  recipient: string;
  phase: string;
  issuedAt: number;
  expiresAt?: number;
  /** What its events were when the room was last read (`EventOrigin`). */
  origin: 'proven' | 'clear';
}

export interface UiPreferences {
  id: 'default';
  theme: 'system' | 'light' | 'dark';
  compactMode: boolean;
  sendOnEnter: boolean;
  effectSound: boolean;
}

interface HaloDerivedSchema extends DBSchema {
  sessions: {
    key: string;
    value: StoredSession;
  };
  readIntents: {
    key: string; // `${userId}::${roomId}`
    value: ReadIntentRecord;
    indexes: { 'by-user': string };
  };
  searchIndex: {
    key: string; // `${userId}::${roomId}::${eventId}`
    value: SearchIndexEntry;
    indexes: { 'by-user': string; 'by-room': [string, string] };
  };
  cardIndex: {
    key: string; // `${userId}::${roomId}::${eventId}`
    value: IndexedCardEntry;
    indexes: { 'by-user': string };
  };
  preferences: {
    key: 'default';
    value: UiPreferences;
  };
}

const DB_NAME = 'halo-web-derived';
const DB_VERSION = 2;

let dbPromise: Promise<IDBPDatabase<HaloDerivedSchema>> | null = null;

export function getHaloDb(): Promise<IDBPDatabase<HaloDerivedSchema>> {
  if (!dbPromise) {
    dbPromise = openDB<HaloDerivedSchema>(DB_NAME, DB_VERSION, {
      upgrade(db, oldVersion, _newVersion, transaction) {
        // Version 1 didn't ask whether a card's sender could be told. Each room's cards come back when it is opened.
        if (oldVersion === 1) void transaction.objectStore('cardIndex').clear();
        if (!db.objectStoreNames.contains('sessions')) {
          db.createObjectStore('sessions', { keyPath: 'userId' });
        }
        if (!db.objectStoreNames.contains('readIntents')) {
          const store = db.createObjectStore('readIntents', { keyPath: 'key' });
          store.createIndex('by-user', 'userId');
        }
        if (!db.objectStoreNames.contains('searchIndex')) {
          const store = db.createObjectStore('searchIndex', { keyPath: 'key' });
          store.createIndex('by-user', 'userId');
          store.createIndex('by-room', ['userId', 'roomId']);
        }
        if (!db.objectStoreNames.contains('cardIndex')) {
          const store = db.createObjectStore('cardIndex', { keyPath: 'key' });
          store.createIndex('by-user', 'userId');
        }
        if (!db.objectStoreNames.contains('preferences')) {
          db.createObjectStore('preferences', { keyPath: 'id' });
        }
      },
    });
  }
  return dbPromise;
}

export const HaloStorage = {
  async saveSession(session: StoredSession): Promise<void> {
    const db = await getHaloDb();
    await db.put('sessions', session);
  },

  async listSessions(): Promise<StoredSession[]> {
    const db = await getHaloDb();
    return db.getAll('sessions');
  },

  async deleteSession(userId: string): Promise<void> {
    const db = await getHaloDb();
    await db.delete('sessions', userId);
  },

  /**
   * Stores how far a room was read. Never moves backwards: by timestamp, unless the caller knows from the timeline that the
   * event comes after the stored one. Returns whether it was stored.
   */
  async upsertReadIntent(
    record: Omit<ReadIntentRecord, 'key'>,
    { advancesOrder = false }: { advancesOrder?: boolean } = {},
  ): Promise<boolean> {
    const db = await getHaloDb();
    const key = `${record.userId}::${record.roomId}`;
    const tx = db.transaction('readIntents', 'readwrite');
    const existing = await tx.store.get(key);
    const isStored = advancesOrder || !existing || existing.eventTs <= record.eventTs;
    if (isStored) await tx.store.put({ ...record, key });
    await tx.done;
    return isStored;
  },

  /** The server has this position. Does nothing when the room was read further since. */
  async confirmReadIntent(userId: string, roomId: string, eventId: string): Promise<void> {
    const db = await getHaloDb();
    const tx = db.transaction('readIntents', 'readwrite');
    const existing = await tx.store.get(`${userId}::${roomId}`);
    if (existing?.eventId === eventId) await tx.store.put({ ...existing, confirmed: true, updatedAt: Date.now() });
    await tx.done;
  },

  async getReadIntents(userId: string): Promise<Map<string, ReadIntentRecord>> {
    const db = await getHaloDb();
    const rows = await db.getAllFromIndex('readIntents', 'by-user', userId);
    const map = new Map<string, ReadIntentRecord>();
    for (const r of rows) map.set(r.roomId, r);
    return map;
  },

  async indexMessages(entries: Array<Omit<SearchIndexEntry, 'key' | 'bodyLower'>>): Promise<void> {
    if (entries.length === 0) return;
    const db = await getHaloDb();
    const tx = db.transaction('searchIndex', 'readwrite');
    for (const e of entries) {
      const key = `${e.userId}::${e.roomId}::${e.eventId}`;
      tx.store.put({ ...e, key, bodyLower: e.body.toLowerCase() });
    }
    await tx.done;
  },

  async searchMessages(
    userId: string,
    query: string,
    options?: { roomId?: string; limit?: number },
  ): Promise<SearchIndexEntry[]> {
    const q = query.trim().toLowerCase();
    if (!q) return [];
    const limit = options?.limit ?? 50;
    const db = await getHaloDb();
    const rows = options?.roomId
      ? await db.getAllFromIndex('searchIndex', 'by-room', [userId, options.roomId])
      : await db.getAllFromIndex('searchIndex', 'by-user', userId);

    const matches = rows.filter((r) => r.bodyLower.includes(q));
    matches.sort((a, b) => b.timestamp - a.timestamp);
    return matches.slice(0, limit);
  },

  async upsertCards(entries: Array<Omit<IndexedCardEntry, 'key'>>): Promise<void> {
    if (entries.length === 0) return;
    const db = await getHaloDb();
    const tx = db.transaction('cardIndex', 'readwrite');
    for (const e of entries) {
      tx.store.put({ ...e, key: `${e.userId}::${e.roomId}::${e.eventId}` });
    }
    await tx.done;
  },

  async removeCards(userId: string, roomId: string, eventIds: string[]): Promise<void> {
    if (eventIds.length === 0) return;
    const db = await getHaloDb();
    const tx = db.transaction('cardIndex', 'readwrite');
    for (const eventId of eventIds) void tx.store.delete(`${userId}::${roomId}::${eventId}`);
    await tx.done;
  },

  async listCards(userId: string): Promise<IndexedCardEntry[]> {
    const db = await getHaloDb();
    const rows = await db.getAllFromIndex('cardIndex', 'by-user', userId);
    rows.sort((a, b) => b.issuedAt - a.issuedAt);
    return rows;
  },

  async clearAccountDerivedData(userId: string): Promise<void> {
    const db = await getHaloDb();
    const tx = db.transaction(['readIntents', 'searchIndex', 'cardIndex'], 'readwrite');
    for (const storeName of ['readIntents', 'searchIndex', 'cardIndex'] as const) {
      const keys = await tx.objectStore(storeName).index('by-user').getAllKeys(userId);
      for (const k of keys) {
        tx.objectStore(storeName).delete(k);
      }
    }
    await tx.done;
  },

  async getPreferences(): Promise<UiPreferences> {
    const db = await getHaloDb();
    const prefs = await db.get('preferences', 'default');
    return {
      id: 'default',
      theme: prefs?.theme ?? 'system',
      compactMode: prefs?.compactMode ?? false,
      sendOnEnter: prefs?.sendOnEnter ?? true,
      effectSound: prefs?.effectSound ?? true,
    };
  },

  async savePreferences(prefs: UiPreferences): Promise<void> {
    const db = await getHaloDb();
    await db.put('preferences', prefs);
  },
};
