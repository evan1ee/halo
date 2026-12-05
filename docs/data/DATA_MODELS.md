# Data Models

Three kinds of model, never mixed:
1. **Domain models** (`HaloDomain`): `Sendable` value types used by features and policies.
2. **Persistence records** (`HaloPersistence`): GRDB records for app-owned tables; mapped to domain models in repositories.
3. **Upstream FFI types**: only inside `HaloMatrixAdapter`.

## 1. Identifiers
`UserID`, `RoomID`, `EventID`, `DeviceID` (in `HaloFoundation`, M0), later `TransactionID`, `MXCURI`: wrapper structs around
`String` with validation of the sigil (`@`, `!`, `$`), the 255-byte limit, and the server name for user IDs (room IDs don't require
one: not every room version includes it). Their `description` is redacted, so interpolating one into a log line never leaks it
(SECURITY §6); the raw value is `rawValue`. `AccountID = UserID`. `TimelineItemID` wraps the upstream unique id.

## 2. Domain models (key ones)

| Model | Fields (summary) | Defined in spec |
|---|---|---|
| `RoomSummary` | id, name, avatar, isDirect, isEncrypted, membership, latest: `LatestEventPreview?`, isFavourite, mode | [../features/ROOM_LIST.md](../features/ROOM_LIST.md) |
| `RoomReadInputs`, `RoomReadState` | see the spec | [../matrix/UNREAD_STATE.md](../matrix/UNREAD_STATE.md) §4 |
| `ReadIntent` | roomId, eventId, eventTs, createdAt, state (`pending`/`sent`), attempts | READ_RECEIPTS |
| `TimelineItem`, `TimelineDiff` | see the spec | [../features/TIMELINE.md](../features/TIMELINE.md) §7 |
| `MessageDraft`, `SendState` | text, mentions, replyTo | MESSAGING |
| `MediaRef`, `MediaInfo` | opaque source, mime, size, dims, duration, blurhash | MEDIA_ATTACHMENTS |
| `StickerPack`, `Sticker`, `StickerPrefs` | see the spec | [../features/STICKERS.md](../features/STICKERS.md) §8 |
| `BotMessageInput`, `ParsedCard`, `BotTaskRef`, `BotTask` | see the spec | [../features/BOT_MESSAGES.md](../features/BOT_MESSAGES.md) §7 |
| `SyncStatus`, `SessionEvent`, `VerificationState` | — | SYNC_ENGINE, AUTHENTICATION, ENCRYPTION |
| `HaloError` | see the spec | [../architecture/ERROR_HANDLING.md](../architecture/ERROR_HANDLING.md) |

## 3. Persistence schema — `halo.sqlite` (v1)

All tables have `account TEXT NOT NULL` (the user id) as the first key column (multi-account ready).
Content columns marked 🔒 are encrypted (see [PERSISTENCE.md](PERSISTENCE.md) §3).

```sql
-- read state (M3)
CREATE TABLE read_intent (
  account TEXT NOT NULL, room_id TEXT NOT NULL,
  event_id TEXT NOT NULL, event_ts INTEGER NOT NULL,       -- origin_server_ts (ms)
  created_at INTEGER NOT NULL, state TEXT NOT NULL CHECK (state IN ('pending','sent')),
  attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT,
  receipt_type TEXT NOT NULL CHECK (receipt_type IN ('read','read_private')),
  PRIMARY KEY (account, room_id)
);
CREATE TABLE draft (                                        -- unsent message per room (MESSAGING FR-5); local only
  account TEXT NOT NULL, room_id TEXT NOT NULL, body TEXT NOT NULL, updated_at INTEGER NOT NULL,
  PRIMARY KEY (account, room_id)
);
CREATE TABLE notification_record (
  account TEXT NOT NULL, event_id TEXT NOT NULL, room_id TEXT NOT NULL,
  event_ts INTEGER NOT NULL, is_mention INTEGER NOT NULL, delivered_at INTEGER NOT NULL,
  source TEXT NOT NULL CHECK (source IN ('nse','app')),
  PRIMARY KEY (account, event_id)
);
CREATE INDEX notification_record_room ON notification_record(account, room_id, event_ts);
CREATE TABLE audit_event (
  id INTEGER PRIMARY KEY AUTOINCREMENT, account TEXT NOT NULL, at INTEGER NOT NULL,
  room_hash TEXT NOT NULL, kind TEXT NOT NULL CHECK (kind IN ('explained','unexplained')),
  reason TEXT NOT NULL, inputs_json TEXT NOT NULL,          -- counts only, hashed ids
  app_version TEXT NOT NULL
);
CREATE TABLE badge_cache (account TEXT PRIMARY KEY, value INTEGER NOT NULL, computed_at INTEGER NOT NULL, source TEXT NOT NULL);

-- stickers (M4) — cache of parsed packs; truth is room state / account data
CREATE TABLE sticker_pack_cache (
  account TEXT NOT NULL, pack_room_id TEXT NOT NULL, state_key TEXT NOT NULL,
  content_json TEXT NOT NULL, fetched_at INTEGER NOT NULL,
  PRIMARY KEY (account, pack_room_id, state_key)
);
CREATE TABLE sticker_pack_draft (                           -- resumable creation
  account TEXT NOT NULL, draft_id TEXT NOT NULL, json TEXT NOT NULL, updated_at INTEGER NOT NULL,
  PRIMARY KEY (account, draft_id)
);

-- bots (M6–M7) — derived index; truth is the bot backend
CREATE TABLE bot_task (   -- as built (migration v5-bot-task); entity_id is the bot's number kept as text
  account TEXT NOT NULL, room_id TEXT NOT NULL, bot_sender TEXT NOT NULL,
  entity_type TEXT NOT NULL CHECK (entity_type IN ('todo','reminder')), entity_id TEXT NOT NULL,
  source_event_id TEXT, title TEXT, detail TEXT,            -- title: plain, like draft bodies (file protection, no column encryption yet); detail: reminder time text or task owner
  status TEXT NOT NULL CHECK (status IN ('open','completed','deleted')),
  as_of_ts INTEGER NOT NULL, updated_at INTEGER NOT NULL,   -- 'unknown' status is not built; source_redacted INTEGER NOT NULL DEFAULT 0 was added by migration v6
  PRIMARY KEY (account, room_id, bot_sender, entity_type, entity_id)
);
-- bot_action is not built: BotActionCoordinator keeps pending ticks in memory (a tick is idempotent, so a restart loses only the spinner)
CREATE TABLE bot_action (
  account TEXT NOT NULL, room_id TEXT NOT NULL, bot_sender TEXT NOT NULL,
  entity_type TEXT NOT NULL, entity_id INTEGER NOT NULL,
  target_event_id TEXT NOT NULL, action TEXT NOT NULL, state TEXT NOT NULL CHECK (state IN ('pending','failed')),
  started_at INTEGER NOT NULL, transaction_id TEXT,
  PRIMARY KEY (account, room_id, bot_sender, entity_type, entity_id)
);
-- LifeShare (migration v10-life-share, ADR-0029): the person's choices and Halo's own send intents; no health data, no content
CREATE TABLE life_share_policy (
  account TEXT NOT NULL PRIMARY KEY, policy_json TEXT NOT NULL,   -- LifeSharePolicy as JSON; unreadable → defaults (nothing automatic)
  updated_at INTEGER NOT NULL
);
CREATE TABLE life_share_record (   -- the send ledger (PROTOCOL §6): dedupe and revisions per chat
  account TEXT NOT NULL, room_id TEXT NOT NULL, snapshot_id TEXT NOT NULL, revision INTEGER NOT NULL,
  fingerprint TEXT NOT NULL, sent_at INTEGER NOT NULL,
  origin TEXT NOT NULL CHECK (origin IN ('manual','automatic')),
  state TEXT NOT NULL CHECK (state IN ('reserved','queued')),   -- reserved before the send, removed if it throws
  PRIMARY KEY (account, room_id, snapshot_id, revision)
);
CREATE INDEX life_share_record_sent ON life_share_record(account, sent_at);
```

## 3b. `search-index.sqlite` (D123)

```sql
CREATE TABLE room   (id INTEGER PRIMARY KEY, room_id TEXT NOT NULL UNIQUE);
CREATE TABLE sender (id INTEGER PRIMARY KEY, user_id TEXT NOT NULL UNIQUE, name TEXT);
CREATE TABLE event (
  id INTEGER PRIMARY KEY, room INTEGER NOT NULL, sender INTEGER NOT NULL,
  event_id TEXT NOT NULL, thread_root TEXT, ts INTEGER NOT NULL,   -- ts never in the future
  kind INTEGER NOT NULL,                                           -- message 0 | media 1 | file 2 | link 3
  body TEXT NOT NULL, searchable TEXT NOT NULL,                    -- searchable: tokeniser output (text, file name, address, sender)
  checked_at INTEGER NOT NULL,                                     -- when the SDK or the server was last asked (FR-11)
  UNIQUE (room, event_id)
);
CREATE INDEX event_room ON event(room, ts DESC);
CREATE INDEX event_kind ON event(kind, ts DESC);
CREATE INDEX event_time ON event(ts DESC);
CREATE VIRTUAL TABLE event_fts USING fts5(searchable, content='event', content_rowid='id',
  tokenize="unicode61 remove_diacritics 0 categories 'L* N* M* Co'", prefix='2 3');  -- text is already folded; triggers; secure-delete on
CREATE TABLE coverage (
  room INTEGER PRIMARY KEY, state INTEGER NOT NULL,                -- partial 0 | complete 1 | blocked 2
  anchor TEXT, oldest INTEGER, updated_at INTEGER NOT NULL         -- history before `anchor` is still to be read
);
CREATE TABLE gap     (room INTEGER NOT NULL, newer_event_id TEXT NOT NULL, PRIMARY KEY (room, newer_event_id));  -- '' = compare with the server first
CREATE TABLE pending (room INTEGER NOT NULL, event_id TEXT NOT NULL, state INTEGER NOT NULL,         -- no key yet 0 | nothing to search 1
  attempts INTEGER NOT NULL DEFAULT 0, next_at INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (room, event_id));
-- Schema 3 (ADR-0030): card events, written by the search lanes next to `event`, deleted with it (redaction, empty slice item, recheck "gone",
-- left room, clear). `ts` is the event's real origin_server_ts, NOT clamped like event.ts: card reduction orders by it.
CREATE TABLE card_event (
  room INTEGER NOT NULL, event_id TEXT NOT NULL,
  root_id TEXT NOT NULL,                                           -- roots: event_id; steps: the root they refer to (m.reference)
  role TEXT NOT NULL, sender TEXT NOT NULL, ts INTEGER NOT NULL,   -- role: root | update | notifyUpdate; sender: user ID
  kind TEXT NOT NULL, version INTEGER NOT NULL, op TEXT, op_id TEXT, data BLOB NOT NULL,  -- the IMP envelope; data = the object's `data` JSON
  issuer TEXT, recipient TEXT,                                     -- roots only: the sender, and the recipient named in the card
  PRIMARY KEY (room, event_id)
);
CREATE INDEX card_event_root ON card_event(room, root_id);
CREATE INDEX card_event_recipient ON card_event(recipient, ts DESC, event_id DESC) WHERE role = 'root';
CREATE INDEX card_event_issuer ON card_event(issuer, ts DESC, event_id DESC) WHERE role = 'root';
-- Schema 4 (ADR-0032, docs/coin/CLIENT.md §5): Coin events from both lanes and ledger repairs. A redaction or recheck "gone" keeps the row as
-- `redacted` (a gap the reducer must see); a redacted genesis is deleted; a left room deletes its rows. Never a balance.
CREATE TABLE coin_event (
  room INTEGER NOT NULL, event_id TEXT NOT NULL,
  ledger_id TEXT NOT NULL, relates_to TEXT,                        -- ledger: the m.reference target, or event_id for a genesis (relates_to NULL)
  type TEXT, sender TEXT NOT NULL, device TEXT,                    -- type NULL while undecryptable; device from EncryptionInfo (D188)
  ts INTEGER NOT NULL, state TEXT NOT NULL, content TEXT,          -- state: content | redacted | undecryptable; content: canonical JSON
  PRIMARY KEY (room, event_id)
);
CREATE INDEX coin_event_ledger ON coin_event(room, ledger_id);
```
One file per account. Nothing here decides what is read, unread or shown in a timeline (AGENTS §4.1). `card_event` is a derived view for the Card
Collection ([../features/CARDS.md](../features/CARDS.md) §4): it is reduced with `CardModule` on every load, never trusted as state (`CardIndexPort`).
`coin_event` is the same for Coin ledgers: reduced with `CoinReducer` on every read (`CoinIndexPort`).

## 4. Account data owned by Halo (synced via the homeserver)

| Type | Content | Spec |
|---|---|---|
| `one.mbm.halo.sticker_prefs` | favourites, recents (v1 schema in STICKERS §3) | STICKERS |
| `one.mbm.halo.sticker_rooms` | rooms created by Halo for personal packs | STICKERS |
| `one.mbm.halo.bot_allowlist` | `{ version: 1, bots: [userId] }` (synced allowlist; changed by the edit made, on the server's list, D120) | BOT_MESSAGES |

Rules: every Halo account-data type has a `version` field; unknown fields are preserved on write; readers ignore unknown versions gracefully.
The `one.mbm.halo.*` namespace follows the spec's Java-package-style naming for custom types **[DECISION D54, D63]**.

## 5. Repository interfaces (ports, sketch)
`ReadIntentStore { upsertIfNewer(_:) ; markSent(room:) ; delete(room:, ifEventId:) ; all() ; observe() }`
`NotificationRecordStore { insertIfAbsent(_:) -> Bool ; covered(room:, upTo:) -> [EventID] ; delete(_:) }`
`AuditStore { append(_:) ; prune(max:) ; export() }`, `StickerPackCache`, `BotTaskStore { apply(_ event: BotIndexEvent) ; tasks(filter:) }`.
All mutating methods are idempotent and monotonic where stated.
