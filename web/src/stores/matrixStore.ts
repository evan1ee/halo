import { create } from 'zustand';
import * as sdk from 'matrix-js-sdk';
import type { MatrixClient, MatrixEvent, Room } from 'matrix-js-sdk';
import {
  BadgeCalculator,
  ReadStatePolicy,
  type Membership,
  type NotificationMode,
  type RoomReadInputs,
  type RoomReadState,
} from '@/domain/readState';
import { BADGE_EVENT_TYPES } from '@/domain/badge/protocol';
import { reduceRoomBadges, type RawBadgeEvent, type RoomBadgeState } from '@/domain/badge/reducer';
import { EFFECT_KIND, decodeEffect, type EffectState } from '@/domain/interactive/effect';
import { CARD_KIND } from '@/domain/interactive/card';
import { decodeInteractiveEvent } from '@/domain/interactive/envelope';
import type { SpaceSummary } from '@/domain/spaces';
import { preloadRoomBackground } from '@/features/appearance/useRoomBackground';
import { deviceEffectCoordinator } from '@/features/effects/playbackCoordinator';
import { haloMatrix } from '@/matrix/client';
import { CoinHistory, type CoinRoomView } from '@/matrix/coinHistory';
import { IdentityChanges } from '@/matrix/identityChanges';
import { ReadReceipts } from '@/matrix/readReceipts';
import { readTimeline, type RoomTrust } from '@/matrix/readTimeline';
import { klipySummaryLabel } from '@/domain/klipy';
import { findSupersededLifeShareEventIds } from '@/domain/lifeshare/codec';
import {
  collectTimeline,
  isShown,
  previewOf,
  reduceInteractive,
  toTimelineItem,
  type CollectedTimeline,
  type InteractiveState,
  type TimelineItem,
} from '@/matrix/timeline';
import { HaloStorage, type IndexedListLedgerEntry, type ReadIntentRecord } from '@/storage/haloDb';
import { useAuthStore } from './authStore';

export type RoomFilterTab = 'all' | 'unread' | 'favourites' | 'dm' | 'groups' | 'invites';
export type { SpaceSummary };

export interface RoomSummary {
  roomId: string;
  name: string;
  topic: string;
  avatarMxc: string | null;
  membership: Membership;
  isEncrypted: boolean;
  isDirect: boolean;
  isFavourite: boolean;
  isLowPriority: boolean;
  inviter?: string;
  memberCount: number;
  lastEventTs: number;
  lastMessagePreview: string;
  lastMessageSender: string;
  readState: RoomReadState;
  typingUsers: string[];
}

const NOTHING_IN_DOUBT: RoomTrust = { needsVerification: false, changedIdentities: [] };

interface MatrixStoreState {
  rooms: RoomSummary[];
  spaces: SpaceSummary[];
  selectedSpaceId: string | null;
  totalBadgeCount: number;
  activeRoomId: string | null;
  /** The chat that replaces the open one as soon as its messages are read. */
  openingRoomId: string | null;
  /** Whether `timeline` is what the open chat holds: until then, an empty one says nothing about the chat. */
  isTimelineRead: boolean;
  roomFilter: RoomFilterTab;
  roomQuery: string;
  /** The message a search result leads to, until the open chat has shown it. */
  jumpTarget: { roomId: string; eventId: string } | null;
  timeline: TimelineItem[];
  /** The open room's points ledger; null before the room was looked at. */
  activeCoin: CoinRoomView | null;
  activeTrust: RoomTrust;
  /** Whose identity changed; null while signed out. */
  identities: IdentityChanges | null;
  /** Reads and extends points ledgers; null while signed out. */
  coinHistory: CoinHistory | null;
  /** Sends read positions; null while signed out. */
  readReceipts: ReadReceipts | null;
  activeBadges: RoomBadgeState | null;
  isLoadingOlder: boolean;
  canPaginateOlder: boolean;
  replyingTo: TimelineItem | null;
  editingItem: TimelineItem | null;
  playingEffect: EffectState | null;
  playingInlineEffects: Record<string, EffectState>;
  firstSyncComplete: boolean;

  bindClient: (client: MatrixClient) => () => void;
  refreshRooms: () => Promise<void>;
  selectRoom: (roomId: string | null) => Promise<void>;
  openMessage: (roomId: string, eventId: string) => void;
  clearJumpTarget: () => void;
  refreshActiveTimeline: () => Promise<void>;
  loadOlderMessages: () => Promise<void>;
  markActiveRoomRead: () => Promise<void>;
  setRoomFilter: (tab: RoomFilterTab) => void;
  setSelectedSpace: (spaceId: string | null) => void;
  setRoomQuery: (q: string) => void;
  setReplyingTo: (item: TimelineItem | null) => void;
  setEditingItem: (item: TimelineItem | null) => void;
  effectCardAppeared: (state: EffectState, sentMs?: number) => void;
  toggleEffect: (state: EffectState) => void;
  finishEffect: (state: EffectState) => void;
  cancelAllEffects: () => void;
}

function getHiddenStickerRoomIds(client: MatrixClient): Set<string> {
  const hidden = new Set<string>();
  const ev = client.getAccountData('one.mbm.halo.sticker_rooms' as never);
  const content = ev?.getContent() as { version?: unknown; rooms?: unknown } | undefined;
  if (!content || typeof content !== 'object') return hidden;
  if (typeof content.version === 'number' && content.version > 1) return hidden;
  if (Array.isArray(content.rooms)) {
    for (const id of content.rooms) {
      if (typeof id === 'string' && id.startsWith('!')) hidden.add(id);
    }
  }
  return hidden;
}

function getDirectRoomIds(client: MatrixClient): Set<string> {
  const directIds = new Set<string>();
  const directEv = client.getAccountData('m.direct' as never);
  const content = directEv?.getContent() as Record<string, string[]> | undefined;
  if (content && typeof content === 'object') {
    for (const ids of Object.values(content)) {
      if (Array.isArray(ids)) {
        for (const id of ids) directIds.add(id);
      }
    }
  }
  return directIds;
}

function getNotificationMode(client: MatrixClient, room: Room): NotificationMode {
  try {
    const mode = client.getRoomPushRule('global', room.roomId);
    if (!mode) return room.getJoinedMemberCount() <= 2 ? 'allMessages' : 'mentionsAndKeywords';
    const actions = mode.actions ?? [];
    if (actions.includes('dont_notify' as never)) return 'mute';
    if (actions.includes('notify' as never)) return 'allMessages';
  } catch {
    // fallback to default Matrix rule
  }
  return room.getJoinedMemberCount() <= 2 ? 'allMessages' : 'mentionsAndKeywords';
}

/** The cards of a room, for the collection of all rooms. */
function indexCards(userId: string, roomId: string, collected: CollectedTimeline, states: Map<string, InteractiveState>): void {
  // One that turned out not to be its sender's leaves the collection.
  const roots = collected.interactive.filter(({ role, envelope }) => role === 'root' && envelope.kind === CARD_KIND);
  void HaloStorage.removeCards(userId, roomId, roots.flatMap(({ eventId }) => (states.has(eventId) ? [] : [eventId])));
  const clear = new Set(roots.flatMap(({ eventId, origin }) => (origin === 'clear' ? [eventId] : [])));
  const cards = [...states.values()].flatMap(({ kind, state }) =>
    kind === 'card'
      ? [
          {
            userId,
            roomId,
            eventId: state.eventId,
            cardId: state.cardId,
            title: state.title,
            category: state.category,
            issuer: state.issuer,
            recipient: state.recipient,
            phase: state.phase,
            issuedAt: state.issuedAt,
            expiresAt: state.expiresAt,
            origin: clear.has(state.eventId) ? ('clear' as const) : ('proven' as const),
          },
        ]
      : [],
  );
  if (cards.length > 0) void HaloStorage.upsertCards(cards);

  const listLedgers = [...states.values()].flatMap((entry): Array<Omit<IndexedListLedgerEntry, 'key'>> => {
    const rootEvent = collected.byId.get(entry.kind === 'list' || entry.kind === 'ledger' ? entry.state.eventId : '');
    const origin: 'proven' | 'clear' = rootEvent?.origin === 'clear' ? 'clear' : 'proven';
    if (entry.kind === 'list') {
      return [
        {
          userId,
          roomId,
          eventId: entry.state.eventId,
          kind: 'list' as const,
          title: entry.state.title,
          closed: entry.state.closed,
          openItemCount: entry.state.items.filter((i) => !i.checked).length,
          totalItemCount: entry.state.items.length,
          lastActivity: rootEvent?.originServerTs ?? Date.now(),
          origin,
        },
      ];
    }
    if (entry.kind === 'ledger') {
      const active = entry.state.entries.filter((e) => !e.voided);
      return [
        {
          userId,
          roomId,
          eventId: entry.state.eventId,
          kind: 'ledger' as const,
          title: entry.state.title,
          currency: entry.state.currency,
          closed: false,
          openItemCount: entry.state.transfers.length,
          totalItemCount: active.length,
          lastActivity: active.at(-1)?.timestamp ?? rootEvent?.originServerTs ?? Date.now(),
          origin,
        },
      ];
    }
    return [];
  });
  if (listLedgers.length > 0) void HaloStorage.upsertListLedgers(listLedgers);
}

function mapMembership(m: string | undefined): Membership {
  if (m === 'invite') return 'invited';
  if (m === 'join') return 'joined';
  if (m === 'knock') return 'knocked';
  if (m === 'ban') return 'banned';
  return 'left';
}

function isSpaceRoom(room: Room): boolean {
  const maybeIsSpace = (room as unknown as { isSpaceRoom?: () => boolean }).isSpaceRoom;
  if (typeof maybeIsSpace === 'function' && maybeIsSpace.call(room)) return true;
  const maybeGetType = (room as unknown as { getType?: () => string | undefined }).getType;
  return typeof maybeGetType === 'function' && maybeGetType.call(room) === 'm.space';
}

function extractSpaceChildIds(room: Room): string[] {
  const events = room.currentState.getStateEvents('m.space.child');
  const ids: string[] = [];
  for (const event of events) {
    const stateKey = event.getStateKey();
    const content = event.getContent() as { via?: unknown } | undefined;
    if (stateKey && Array.isArray(content?.via) && content.via.length > 0) {
      ids.push(stateKey);
    }
  }
  return ids;
}

type RoomContent = Pick<MatrixStoreState, 'timeline' | 'activeCoin' | 'activeTrust' | 'activeBadges' | 'canPaginateOlder'>;

const NOTHING_READ: RoomContent & { isTimelineRead: false } = {
  timeline: [],
  activeCoin: null,
  activeTrust: NOTHING_IN_DOUBT,
  activeBadges: null,
  canPaginateOlder: false,
  isTimelineRead: false,
};

/** What a chat shows, from the SDK's replica. */
async function readRoom(client: MatrixClient, room: Room, readers: Pick<MatrixStoreState, 'coinHistory' | 'identities'>): Promise<RoomContent> {
  const { roomId } = room;
  const myUserId = client.getUserId() ?? '';
  const liveTimeline = room.getLiveTimeline();
  const canPaginateOlder = Boolean(liveTimeline.getPaginationToken(sdk.EventTimeline.BACKWARDS));
  const [coin, { events, trust }] = await Promise.all([
    readers.coinHistory?.view(roomId) ?? null,
    readTimeline(client, readers.identities, roomId, liveTimeline.getEvents()),
  ]);
  const collected = collectTimeline(events, myUserId);
  const badges = collected.badges.map((event): RawBadgeEvent => ({ ...event, roomId, isUndecryptable: event.isDecryptionFailure }));
  const anchors = room.currentState.getStateEvents(BADGE_EVENT_TYPES.anchor).map(
    (event): RawBadgeEvent => ({
      eventId: event.getId() ?? '',
      roomId,
      type: event.getType(),
      stateKey: event.getStateKey(),
      sender: event.getSender() ?? '',
      originServerTs: event.getTs() || 0,
      content: event.getContent(),
    }),
  );

  const [roomBadges, interactive] = await Promise.all([
    anchors.length > 0 || badges.length > 0 ? reduceRoomBadges(roomId, anchors, badges) : null,
    reduceInteractive(collected.interactive),
  ]);
  if (myUserId) indexCards(myUserId, roomId, collected, interactive);

  const member = (userId: string) => {
    const found = room.getMember(userId);
    return found && { name: found.name, avatarMxc: found.getMxcAvatarUrl() ?? null };
  };
  const items = events.filter(isShown).map((event) => toTimelineItem(event, { collected, interactive, myUserId, member }));
  const superseded = findSupersededLifeShareEventIds(
    items.flatMap((item) => (item.lifeShare ? [{ eventId: item.eventId, sender: item.sender, snapshot: item.lifeShare }] : [])),
  );
  if (superseded.size > 0) {
    for (const item of items) {
      if (superseded.has(item.eventId)) item.lifeShareSuperseded = true;
    }
  }

  return { timeline: items, activeCoin: coin, activeTrust: trust, activeBadges: roomBadges, canPaginateOlder };
}

/** Refreshes overlap: each gets a number, and an older one never replaces what a newer one has shown. */
const timelineRefreshes = { started: 0, shown: 0 };

/** How long the chat before stays on screen while the next one is read. Longer would feel like a click that did nothing. */
const OPENING_LIMIT_MS = 250;
let latestOpening = 0;

export const useMatrixStore = create<MatrixStoreState>((set, get) => ({
  rooms: [],
  spaces: [],
  selectedSpaceId: null,
  totalBadgeCount: 0,
  activeRoomId: null,
  openingRoomId: null,
  isTimelineRead: false,
  roomFilter: 'all',
  roomQuery: '',
  jumpTarget: null,
  timeline: [],
  activeCoin: null,
  activeTrust: NOTHING_IN_DOUBT,
  identities: null,
  coinHistory: null,
  readReceipts: null,
  activeBadges: null,
  isLoadingOlder: false,
  canPaginateOlder: false,
  replyingTo: null,
  editingItem: null,
  playingEffect: null,
  playingInlineEffects: {},
  firstSyncComplete: false,

  bindClient(client: MatrixClient) {
    let roomRefreshTimer: ReturnType<typeof setTimeout> | null = null;
    let timelineRefreshTimer: ReturnType<typeof setTimeout> | null = null;

    const scheduleRoomRefresh = () => {
      if (roomRefreshTimer) return;
      roomRefreshTimer = setTimeout(() => {
        roomRefreshTimer = null;
        void get().refreshRooms();
      }, 120);
    };

    const scheduleTimelineRefresh = (roomId?: string) => {
      const { activeRoomId, openingRoomId } = get();
      if (roomId && roomId !== activeRoomId && roomId !== openingRoomId) return;
      if (timelineRefreshTimer) return;
      timelineRefreshTimer = setTimeout(() => {
        timelineRefreshTimer = null;
        // The chat being opened may have been read before this change: it is read again once it is open.
        if (get().openingRoomId) scheduleTimelineRefresh();
        else void get().refreshActiveTimeline();
      }, 80);
    };

    const onSync = (state: sdk.SyncState, previous: sdk.SyncState | null) => {
      const auth = useAuthStore.getState();
      if (state === sdk.SyncState.Prepared || state === sdk.SyncState.Syncing) {
        auth.setSyncState('syncing');
        if (!get().firstSyncComplete) {
          set({ firstSyncComplete: true });
        }
        scheduleRoomRefresh();
        scheduleTimelineRefresh();
        void readReceipts.synced();
        // Back online: what couldn't be sent doesn't wait for its next retry.
        if (previous !== sdk.SyncState.Syncing) void readReceipts.flush();
      } else if (state === sdk.SyncState.Reconnecting || state === sdk.SyncState.Catchup) {
        auth.setSyncState('reconnecting');
      } else if (state === sdk.SyncState.Error) {
        auth.setSyncState('error', 'Sync connection interrupted. Retrying…');
      }
    };

    const unsubscribeEffects = deviceEffectCoordinator.subscribe((snap) => {
      set({ playingEffect: snap.playing, playingInlineEffects: snap.playingInline });
    });

    const onVisibilityChange = () => {
      if (typeof document !== 'undefined' && document.visibilityState === 'hidden') {
        deviceEffectCoordinator.cancelAll();
      }
    };
    if (typeof document !== 'undefined') {
      document.addEventListener('visibilitychange', onVisibilityChange);
    }

    const notifyLiveEffect = (event: MatrixEvent, roomId: string | undefined) => {
      if (!roomId || roomId !== get().activeRoomId || event.isRedacted()) return;
      const id = event.getId();
      if (!id) return;
      const imp = decodeInteractiveEvent({
        eventId: id,
        type: event.getType(),
        sender: event.getSender() ?? '',
        originServerTs: event.getTs() || 0,
        content: event.getContent() as Record<string, unknown>,
        isRedacted: false,
      });
      if (imp && imp.role === 'root' && imp.envelope.kind === EFFECT_KIND) {
        const effectState = decodeEffect(imp);
        if (effectState) {
          deviceEffectCoordinator.arrived(effectState, event.getTs() || undefined);
        }
      }
    };

    const onTimeline = (event: MatrixEvent, room: Room | undefined) => {
      if (!room) return;
      scheduleRoomRefresh();
      scheduleTimelineRefresh(room.roomId);
      notifyLiveEffect(event, room.roomId);

      const userId = client.getUserId();
      if (userId && event.getType() === 'm.room.message' && !event.isRedacted()) {
        const body = event.getContent().body;
        if (typeof body === 'string' && body.trim().length > 0 && event.getId()) {
          void HaloStorage.indexMessages([
            {
              userId,
              roomId: room.roomId,
              eventId: event.getId()!,
              sender: event.getSender() ?? '',
              body,
              timestamp: event.getTs() || Date.now(),
            },
          ]);
        }
      }
    };

    const onRoomChange = () => scheduleRoomRefresh();
    const onTyping = (_ev: MatrixEvent, member: sdk.RoomMember) => {
      scheduleRoomRefresh();
      if (member.roomId === get().activeRoomId) {
        scheduleRoomRefresh();
      }
    };

    const identities = new IdentityChanges(client, () => scheduleTimelineRefresh());
    const coinHistory = new CoinHistory(client, identities, scheduleTimelineRefresh);
    const readReceipts = new ReadReceipts(client, scheduleRoomRefresh);
    set({ identities, coinHistory, readReceipts });
    void readReceipts.start();
    // After a gap in the sync the loaded messages no longer follow on from the ones before.
    const onTimelineReset = (room: Room | undefined) => {
      if (!room) return;
      coinHistory.invalidate(room.roomId);
      scheduleTimelineRefresh(room.roomId);
    };

    client.on(sdk.ClientEvent.Sync, onSync);
    client.on(sdk.RoomEvent.TimelineReset, onTimelineReset);
    client.on(sdk.RoomEvent.Timeline, onTimeline);
    client.on(sdk.RoomEvent.Receipt, onRoomChange);
    client.on(sdk.RoomEvent.AccountData, onRoomChange);
    client.on(sdk.RoomEvent.Name, onRoomChange);
    client.on(sdk.RoomEvent.MyMembership, onRoomChange);
    const onLocalEchoUpdated = (_ev: MatrixEvent, room: Room) => {
      scheduleRoomRefresh();
      scheduleTimelineRefresh(room.roomId);
    };
    client.on(sdk.RoomEvent.LocalEchoUpdated, onLocalEchoUpdated);
    client.on(sdk.RoomMemberEvent.Typing, onTyping);
    const onDecrypted = (ev: MatrixEvent) => {
      notifyLiveEffect(ev, ev.getRoomId());
      scheduleRoomRefresh();
      scheduleTimelineRefresh(ev.getRoomId());
    };
    client.on(sdk.MatrixEventEvent.Decrypted, onDecrypted);

    void get().refreshRooms();

    return () => {
      unsubscribeEffects();
      if (typeof document !== 'undefined') {
        document.removeEventListener('visibilitychange', onVisibilityChange);
      }
      deviceEffectCoordinator.cancelAll();
      if (roomRefreshTimer) clearTimeout(roomRefreshTimer);
      if (timelineRefreshTimer) clearTimeout(timelineRefreshTimer);
      coinHistory.dispose();
      identities.dispose();
      readReceipts.dispose();
      set({ identities: null, coinHistory: null, readReceipts: null });
      client.off(sdk.ClientEvent.Sync, onSync);
      client.off(sdk.RoomEvent.TimelineReset, onTimelineReset);
      client.off(sdk.RoomEvent.Timeline, onTimeline);
      client.off(sdk.RoomEvent.Receipt, onRoomChange);
      client.off(sdk.RoomEvent.AccountData, onRoomChange);
      client.off(sdk.RoomEvent.Name, onRoomChange);
      client.off(sdk.RoomEvent.MyMembership, onRoomChange);
      client.off(sdk.RoomEvent.LocalEchoUpdated, onLocalEchoUpdated);
      client.off(sdk.RoomMemberEvent.Typing, onTyping);
      client.off(sdk.MatrixEventEvent.Decrypted, onDecrypted);
    };
  },

  async refreshRooms() {
    const client = haloMatrix.getClient();
    if (!client) return;
    const myUserId = client.getUserId() ?? '';
    const directIds = getDirectRoomIds(client);
    const hiddenStickerRoomIds = getHiddenStickerRoomIds(client);
    const readIntents: Map<string, ReadIntentRecord> = myUserId
      ? await HaloStorage.getReadIntents(myUserId)
      : new Map();

    const evaluatedMap = new Map<string, RoomReadState>();
    const lowPrioritySet = new Set<string>();
    const ignoredUsers = new Set<string>(client.getIgnoredUsers?.() ?? []);
    const summaries: RoomSummary[] = [];
    const spaces: SpaceSummary[] = [];

    for (const room of client.getRooms()) {
      if (hiddenStickerRoomIds.has(room.roomId)) continue;
      const membership = mapMembership(room.getMyMembership());
      if (membership === 'left' || membership === 'banned') continue;

      let inviter: string | undefined;
      if (membership === 'invited') {
        inviter = room.currentState.getMember(myUserId)?.events.member?.getSender() ?? undefined;
        if (inviter && ignoredUsers.has(inviter)) continue;
      }

      if (isSpaceRoom(room)) {
        if (membership === 'joined') {
          spaces.push({
            roomId: room.roomId,
            name: room.name || room.roomId,
            avatarMxc: room.getMxcAvatarUrl(),
            childRoomIds: extractSpaceChildIds(room),
          });
          continue;
        }
        if (membership !== 'invited') continue;
      }

      const isEncrypted = client.isRoomEncrypted(room.roomId);
      const isFavourite = Boolean(room.tags?.['m.favourite']);
      const isLowPriority = Boolean(room.tags?.['m.lowpriority']);
      if (isLowPriority) lowPrioritySet.add(room.roomId);

      const markedUnreadEv = room.getAccountData('m.marked_unread' as never);
      const isMarkedUnread = Boolean(markedUnreadEv?.getContent()?.unread);

      const serverNotif = room.getUnreadNotificationCount(sdk.NotificationCountType.Total) || 0;
      const serverHighlight = room.getUnreadNotificationCount(sdk.NotificationCountType.Highlight) || 0;

      const liveEvents = room.getLiveTimeline().getEvents();
      const preview = previewOf(liveEvents) ?? { ts: room.getLastActiveTimestamp() || 0, body: '', sender: '' };
      const latestEv = liveEvents[liveEvents.length - 1];
      const latestEvent = latestEv
        ? {
            timestamp: latestEv.getTs() || 0,
            senderIsSelf: latestEv.getSender() === myUserId,
            isLocal: latestEv.status === sdk.EventStatus.SENDING,
            eventID: latestEv.getId(),
          }
        : undefined;

      const intent = readIntents.get(room.roomId);
      const inputs: RoomReadInputs = {
        roomID: room.roomId,
        membership,
        isEncrypted,
        counts: {
          mode: getNotificationMode(client, room),
          server: { notification: serverNotif, highlight: serverHighlight },
          sdk: {
            unreadMessages: serverNotif,
            unreadNotifications: serverNotif,
            unreadMentions: serverHighlight,
          },
          isMarkedUnread,
        },
        latestEvent,
        localIntent: intent?.eventTs,
        localIntentEventID: intent?.eventId,
        localIntentConfirmed: intent?.confirmed,
      };

      const readState = ReadStatePolicy.evaluate(inputs);
      evaluatedMap.set(room.roomId, readState);

      const topicEv = room.currentState.getStateEvents('m.room.topic', '');
      const topic = typeof topicEv?.getContent()?.topic === 'string' ? topicEv.getContent().topic : '';

      const typingUsers = room
        .getMembers()
        .filter((m) => m.typing && m.userId !== myUserId)
        .map((m) => m.name || m.userId);

      summaries.push({
        roomId: room.roomId,
        name: room.name || room.roomId,
        topic,
        avatarMxc: room.getMxcAvatarUrl(),
        membership,
        isEncrypted,
        isDirect: directIds.has(room.roomId),
        isFavourite,
        isLowPriority,
        inviter,
        memberCount: room.getJoinedMemberCount(),
        lastEventTs: preview.ts,
        lastMessagePreview: klipySummaryLabel(preview.body) ?? preview.body,
        lastMessageSender: preview.sender,
        readState,
        typingUsers,
      });
    }

    summaries.sort((a, b) => {
      if (a.membership === 'invited' && b.membership !== 'invited') return -1;
      if (b.membership === 'invited' && a.membership !== 'invited') return 1;
      if (a.isFavourite !== b.isFavourite) return a.isFavourite ? -1 : 1;
      if (a.isLowPriority !== b.isLowPriority) return a.isLowPriority ? 1 : -1;
      return b.lastEventTs - a.lastEventTs;
    });

    const attentionMap = BadgeCalculator.attentionCounts({
      evaluated: evaluatedMap,
      lowPriority: lowPrioritySet,
    });
    const totalBadgeCount = BadgeCalculator.totalFromMap(attentionMap);

    if (typeof document !== 'undefined') {
      document.title = totalBadgeCount > 0 ? `(${totalBadgeCount}) Halo` : 'Halo';
    }

    spaces.sort((a, b) => a.name.localeCompare(b.name));
    const currentSpace = get().selectedSpaceId;
    const selectedSpaceId = currentSpace && spaces.some((s) => s.roomId === currentSpace) ? currentSpace : null;

    set({ rooms: summaries, spaces, selectedSpaceId, totalBadgeCount });
  },

  async selectRoom(roomId) {
    latestOpening += 1;
    const opening = latestOpening;
    const open = (content: RoomContent | null) => {
      deviceEffectCoordinator.cancelAll();
      set({
        activeRoomId: roomId,
        openingRoomId: null,
        replyingTo: null,
        editingItem: null,
        ...(content ? { ...content, isTimelineRead: true } : NOTHING_READ),
      });
    };
    set({ jumpTarget: null });
    const client = haloMatrix.getClient();
    const room = roomId ? client?.getRoom(roomId) : null;
    if (!client || !room) return open(null);

    // Opened in one step with its messages and background: emptying the chat first made every switch flash.
    set({ openingRoomId: room.roomId });
    get().coinHistory?.invalidate(room.roomId);
    timelineRefreshes.started += 1;
    const refresh = timelineRefreshes.started;
    const userId = client.getUserId();
    const reading = Promise.all([
      readRoom(client, room, get()),
      // A background that can't be read must not keep the messages away.
      userId ? preloadRoomBackground(userId, room.roomId).catch(() => {}) : null,
    ]).then(([content]) => content);
    let limit: ReturnType<typeof setTimeout> | undefined;
    const late = new Promise<null>((resolve) => {
      limit = setTimeout(() => resolve(null), OPENING_LIMIT_MS);
    });
    const inTime = await Promise.race([reading.catch(() => null), late]);
    clearTimeout(limit);
    if (opening !== latestOpening) return;
    open(haloMatrix.getClient() === client ? inTime : null);
    if (inTime) {
      timelineRefreshes.shown = refresh;
    } else {
      const content = await reading;
      if (opening !== latestOpening) return;
      if (haloMatrix.getClient() === client && refresh >= timelineRefreshes.shown) {
        timelineRefreshes.shown = refresh;
        set({ ...content, isTimelineRead: true });
      }
    }
    await get().markActiveRoomRead();
  },

  openMessage(roomId, eventId) {
    if ((get().openingRoomId ?? get().activeRoomId) !== roomId) void get().selectRoom(roomId);
    set({ jumpTarget: { roomId, eventId } });
  },

  clearJumpTarget: () => set({ jumpTarget: null }),

  async refreshActiveTimeline() {
    const client = haloMatrix.getClient();
    const roomId = get().activeRoomId;
    if (!client || !roomId) return;
    const room = client.getRoom(roomId);
    if (!room) return;
    timelineRefreshes.started += 1;
    const refresh = timelineRefreshes.started;

    const content = await readRoom(client, room, get());

    // Reading took a while. Another room may be open by now, or a later refresh may have finished first.
    if (get().activeRoomId !== roomId || haloMatrix.getClient() !== client || refresh < timelineRefreshes.shown) return;
    timelineRefreshes.shown = refresh;
    set({ ...content, isTimelineRead: true });
  },

  async loadOlderMessages() {
    const client = haloMatrix.getClient();
    const roomId = get().activeRoomId;
    if (!client || !roomId || get().isLoadingOlder) return;
    const room = client.getRoom(roomId);
    if (!room) return;
    set({ isLoadingOlder: true });
    try {
      await haloMatrix.paginateRoom(room, 40);
      await get().refreshActiveTimeline();
    } finally {
      set({ isLoadingOlder: false });
    }
  },

  async markActiveRoomRead() {
    const roomId = get().activeRoomId;
    if (roomId) await get().readReceipts?.readToEnd(roomId);
  },

  setRoomFilter: (roomFilter) => set({ roomFilter }),
  setSelectedSpace: (selectedSpaceId) => set({ selectedSpaceId }),
  setRoomQuery: (roomQuery) => set({ roomQuery }),
  setReplyingTo: (replyingTo) => set({ replyingTo, editingItem: null }),
  setEditingItem: (editingItem) => set({ editingItem, replyingTo: null }),
  effectCardAppeared: (state, sentMs) => deviceEffectCoordinator.cardAppeared(state, sentMs),
  toggleEffect: (state) => deviceEffectCoordinator.toggle(state),
  finishEffect: (state) => deviceEffectCoordinator.finished(state),
  cancelAllEffects: () => deviceEffectCoordinator.cancelAll(),
}));
