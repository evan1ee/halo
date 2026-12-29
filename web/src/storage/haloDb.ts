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

export interface CustomEffectRecord {
  key: string; // `${userId}::${id}`
  userId: string;
  id: string; // `custom.<32 hex>`
  name: string;
  emoji: string;
  recipe: string;
  revision: number;
  creatorId: string;
  updatedAt: number;
}

export interface DraftRecord {
  key: string; // `${userId}::${roomId}`
  userId: string;
  roomId: string;
  body: string;
  updatedAt: number;
}

export interface ReminderRecord {
  key: string; // `${userId}::${roomId}::${eventId}`
  userId: string;
  roomId: string;
  eventId: string;
  senderName: string;
  preview: string;
  fireAt: number;
  fired: boolean;
  createdAt: number;
}

export interface IndexedListLedgerEntry {
  key: string; // `${userId}::${roomId}::${eventId}`
  userId: string;
  roomId: string;
  eventId: string;
  kind: 'list' | 'ledger';
  title: string;
  currency?: string;
  closed: boolean;
  openItemCount: number;
  totalItemCount: number;
  lastActivity: number;
  origin: 'proven' | 'clear';
}

export interface RoomAppearanceRecord {
  key: string; // `${userId}::${roomId}` (`__default__` for global)
  userId: string;
  roomId: string;
  bubbleTheme?: string;
  background?: {
    kind: 'plain' | 'scene' | 'graphic' | 'photo';
    name?: string;
    showsPattern?: boolean;
    palette?: string;
    intensity?: 'subtle' | 'balanced' | 'vivid';
    darkStyle?: 'oledInk' | 'tintedCanvas';
    photoDataUrl?: string;
    blur?: number;
    dim?: number;
    autoDimInDarkMode?: boolean;
  };
  updatedAt: number;
}

export interface UiPreferences {
  id: 'default';
  theme: 'system' | 'light' | 'dark';
  compactMode: boolean;
  sendOnEnter: boolean;
  effectSound: boolean;
  favoriteEffects: string[];
  linkPreviewsEnabled: boolean;
  linkPreviewsInEncrypted: boolean;
  bubbleTheme: string;
  searchHistoryPaused: boolean;
  mediaCacheMaxBytes: number;
  mediaCacheMaxAgeDays: number;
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
  customEffects: {
    key: string;
    value: CustomEffectRecord;
    indexes: { 'by-user': string };
  };
  drafts: {
    key: string;
    value: DraftRecord;
    indexes: { 'by-user': string };
  };
  reminders: {
    key: string;
    value: ReminderRecord;
    indexes: { 'by-user': string };
  };
  listLedgerIndex: {
    key: string;
    value: IndexedListLedgerEntry;
    indexes: { 'by-user': string };
  };
  roomAppearance: {
    key: string;
    value: RoomAppearanceRecord;
    indexes: { 'by-user': string };
  };
  preferences: {
    key: 'default';
    value: UiPreferences;
  };
}

const DB_NAME = 'halo-web-derived';
const DB_VERSION = 3;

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
        if (!db.objectStoreNames.contains('customEffects')) {
          const store = db.createObjectStore('customEffects', { keyPath: 'key' });
          store.createIndex('by-user', 'userId');
        }
        if (!db.objectStoreNames.contains('drafts')) {
          const store = db.createObjectStore('drafts', { keyPath: 'key' });
          store.createIndex('by-user', 'userId');
        }
        if (!db.objectStoreNames.contains('reminders')) {
          const store = db.createObjectStore('reminders', { keyPath: 'key' });
          store.createIndex('by-user', 'userId');
        }
        if (!db.objectStoreNames.contains('listLedgerIndex')) {
          const store = db.createObjectStore('listLedgerIndex', { keyPath: 'key' });
          store.createIndex('by-user', 'userId');
        }
        if (!db.objectStoreNames.contains('roomAppearance')) {
          const store = db.createObjectStore('roomAppearance', { keyPath: 'key' });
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
    const stores = ['readIntents', 'searchIndex', 'cardIndex', 'customEffects', 'drafts', 'reminders', 'listLedgerIndex', 'roomAppearance'] as const;
    const tx = db.transaction([...stores], 'readwrite');
    for (const storeName of stores) {
      const keys = await tx.objectStore(storeName).index('by-user').getAllKeys(userId);
      for (const k of keys) {
        tx.objectStore(storeName).delete(k);
      }
    }
    await tx.done;
  },

  async clearSearchIndex(userId: string): Promise<void> {
    const db = await getHaloDb();
    const tx = db.transaction('searchIndex', 'readwrite');
    const keys = await tx.store.index('by-user').getAllKeys(userId);
    for (const k of keys) tx.store.delete(k);
    await tx.done;
  },

  async countSearchEntries(userId: string): Promise<number> {
    const db = await getHaloDb();
    return db.countFromIndex('searchIndex', 'by-user', userId);
  },

  async listCustomEffects(userId: string): Promise<CustomEffectRecord[]> {
    const db = await getHaloDb();
    const rows = await db.getAllFromIndex('customEffects', 'by-user', userId);
    rows.sort((a, b) => b.updatedAt - a.updatedAt);
    return rows;
  },

  async saveCustomEffect(entry: Omit<CustomEffectRecord, 'key'>): Promise<void> {
    const db = await getHaloDb();
    await db.put('customEffects', { ...entry, key: `${entry.userId}::${entry.id}` });
  },

  async deleteCustomEffect(userId: string, id: string): Promise<void> {
    const db = await getHaloDb();
    await db.delete('customEffects', `${userId}::${id}`);
  },

  async getDraft(userId: string, roomId: string): Promise<string> {
    const db = await getHaloDb();
    return (await db.get('drafts', `${userId}::${roomId}`))?.body ?? '';
  },

  async saveDraft(userId: string, roomId: string, body: string): Promise<void> {
    const db = await getHaloDb();
    const key = `${userId}::${roomId}`;
    if (!body.trim()) {
      await db.delete('drafts', key);
    } else {
      await db.put('drafts', { key, userId, roomId, body, updatedAt: Date.now() });
    }
  },

  async listReminders(userId: string): Promise<ReminderRecord[]> {
    const db = await getHaloDb();
    const rows = await db.getAllFromIndex('reminders', 'by-user', userId);
    rows.sort((a, b) => a.fireAt - b.fireAt);
    return rows;
  },

  async saveReminder(entry: Omit<ReminderRecord, 'key'>): Promise<void> {
    const db = await getHaloDb();
    await db.put('reminders', { ...entry, key: `${entry.userId}::${entry.roomId}::${entry.eventId}` });
  },

  async deleteReminder(userId: string, roomId: string, eventId: string): Promise<void> {
    const db = await getHaloDb();
    await db.delete('reminders', `${userId}::${roomId}::${eventId}`);
  },

  async upsertListLedgers(entries: Array<Omit<IndexedListLedgerEntry, 'key'>>): Promise<void> {
    if (entries.length === 0) return;
    const db = await getHaloDb();
    const tx = db.transaction('listLedgerIndex', 'readwrite');
    for (const e of entries) {
      tx.store.put({ ...e, key: `${e.userId}::${e.roomId}::${e.eventId}` });
    }
    await tx.done;
  },

  async listListLedgers(userId: string): Promise<IndexedListLedgerEntry[]> {
    const db = await getHaloDb();
    const rows = await db.getAllFromIndex('listLedgerIndex', 'by-user', userId);
    rows.sort((a, b) => b.lastActivity - a.lastActivity);
    return rows;
  },

  async getRoomAppearance(userId: string, roomId: string): Promise<RoomAppearanceRecord | undefined> {
    const db = await getHaloDb();
    return db.get('roomAppearance', `${userId}::${roomId}`);
  },

  async listRoomAppearances(userId: string): Promise<RoomAppearanceRecord[]> {
    const db = await getHaloDb();
    return db.getAllFromIndex('roomAppearance', 'by-user', userId);
  },

  async saveRoomAppearance(entry: Omit<RoomAppearanceRecord, 'key'>): Promise<void> {
    const db = await getHaloDb();
    await db.put('roomAppearance', { ...entry, key: `${entry.userId}::${entry.roomId}` });
  },

  async deleteRoomAppearance(userId: string, roomId: string): Promise<void> {
    const db = await getHaloDb();
    await db.delete('roomAppearance', `${userId}::${roomId}`);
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
      favoriteEffects: Array.isArray(prefs?.favoriteEffects) ? prefs.favoriteEffects : [],
      linkPreviewsEnabled: prefs?.linkPreviewsEnabled ?? false,
      linkPreviewsInEncrypted: prefs?.linkPreviewsInEncrypted ?? false,
      bubbleTheme: prefs?.bubbleTheme ?? 'halo',
      searchHistoryPaused: prefs?.searchHistoryPaused ?? false,
      mediaCacheMaxBytes: prefs?.mediaCacheMaxBytes ?? 1024 * 1024 * 1024,
      mediaCacheMaxAgeDays: prefs?.mediaCacheMaxAgeDays ?? 30,
    };
  },

  async savePreferences(prefs: UiPreferences): Promise<void> {
    const db = await getHaloDb();
    await db.put('preferences', prefs);
  },
};
