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
import {
  decodeInteractiveEvent,
  INTERACTIVE_UPDATE_EVENT_TYPE,
  type DecodedInteractiveEvent,
} from '@/domain/interactive/envelope';
import { CARD_KIND, reduceCard, type CardState } from '@/domain/interactive/card';
import { LIST_KIND, reduceList, type ListState } from '@/domain/interactive/list';
import { LEDGER_KIND, reduceLedger, type LedgerState } from '@/domain/interactive/ledger';
import { WHEEL_KIND, reduceWheel, type WheelState } from '@/domain/interactive/wheel';
import { DICE_KIND, decodeDice, type DiceState } from '@/domain/interactive/dice';
import { EFFECT_KIND, decodeEffect, type EffectState } from '@/domain/interactive/effect';
import { deviceEffectCoordinator } from '@/features/effects/playbackCoordinator';
import { COIN_NOTICE_KIND, decodeCoinNotice, type CoinNotice } from '@/domain/interactive/coinNotice';
import {
  isPollEndEvent,
  isPollResponseEvent,
  isPollStartEvent,
  reducePoll,
  type PollState,
  type RawPollEvent,
} from '@/domain/interactive/poll';
import { isCoinTimelineEventType } from '@/domain/coin/protocol';
import { reduceCoinLedger, type CoinLedgerState, type RawCoinEvent } from '@/domain/coin/reducer';
import { BADGE_EVENT_TYPES } from '@/domain/badge/protocol';
import { reduceRoomBadges, type RawBadgeEvent, type RoomBadgeState } from '@/domain/badge/reducer';
import { decodeLifeShare, type LifeShareSnapshot } from '@/domain/lifeshare/codec';
import { haloMatrix } from '@/matrix/client';
import { HaloStorage, type ReadIntentRecord } from '@/storage/haloDb';
import { useAuthStore } from './authStore';

export type RoomFilterTab = 'all' | 'unread' | 'dm' | 'groups' | 'invites';

export interface RoomSummary {
  roomId: string;
  name: string;
  topic: string;
  avatarMxc: string | null;
  membership: Membership;
  isEncrypted: boolean;
  isDirect: boolean;
  isLowPriority: boolean;
  memberCount: number;
  lastEventTs: number;
  lastMessagePreview: string;
  lastMessageSender: string;
  readState: RoomReadState;
  typingUsers: string[];
}

export interface TimelineReactionGroup {
  key: string;
  count: number;
  senders: string[];
  myEventId?: string;
}

export interface TimelineItem {
  eventId: string;
  sender: string;
  senderName: string;
  senderAvatarMxc: string | null;
  timestamp: number;
  type: string;
  msgtype?: string;
  body: string;
  isOwn: boolean;
  isRedacted: boolean;
  isEdited: boolean;
  isEncrypted: boolean;
  isDecryptionFailure: boolean;
  replyToEventId?: string;
  replyPreview?: { sender: string; body: string };
  mediaUrl?: string;
  mediaMimetype?: string;
  mediaSize?: number;
  reactions: TimelineReactionGroup[];
  sendStatus: 'confirmed' | 'sending' | 'failed';
  interactive?:
    | { kind: 'dice'; state: DiceState }
    | { kind: 'effect'; state: EffectState }
    | { kind: 'list'; state: ListState }
    | { kind: 'ledger'; state: LedgerState }
    | { kind: 'wheel'; state: WheelState }
    | { kind: 'card'; state: CardState }
    | { kind: 'coinNotice'; state: CoinNotice };
  poll?: PollState;
  lifeShare?: LifeShareSnapshot;
  rawEvent?: MatrixEvent;
}

export interface ActiveEffectPlayback {
  id: string;
  state: EffectState;
}

interface MatrixStoreState {
  rooms: RoomSummary[];
  totalBadgeCount: number;
  activeRoomId: string | null;
  roomFilter: RoomFilterTab;
  roomQuery: string;
  timeline: TimelineItem[];
  activeCoinLedger: CoinLedgerState | null;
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
  refreshActiveTimeline: () => Promise<void>;
  loadOlderMessages: () => Promise<void>;
  markActiveRoomRead: () => Promise<void>;
  setRoomFilter: (tab: RoomFilterTab) => void;
  setRoomQuery: (q: string) => void;
  setReplyingTo: (item: TimelineItem | null) => void;
  setEditingItem: (item: TimelineItem | null) => void;
  effectCardAppeared: (state: EffectState, sentMs?: number) => void;
  toggleEffect: (state: EffectState) => void;
  finishEffect: (state: EffectState) => void;
  cancelAllEffects: () => void;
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

function extractRoomPreview(room: Room): { ts: number; body: string; sender: string } {
  const events = room.getLiveTimeline().getEvents();
  for (let i = events.length - 1; i >= 0; i--) {
    const ev = events[i]!;
    const type = ev.getType();
    if (
      type === INTERACTIVE_UPDATE_EVENT_TYPE ||
      type === 'm.reaction' ||
      isCoinTimelineEventType(type) ||
      type === BADGE_EVENT_TYPES.definition ||
      type === BADGE_EVENT_TYPES.award ||
      type === BADGE_EVENT_TYPES.revoke ||
      type === BADGE_EVENT_TYPES.response ||
      isPollResponseEvent(type)
    ) {
      continue;
    }
    if (type === 'm.room.message') {
      const content = ev.getContent();
      const rel = content['m.relates_to'] as Record<string, unknown> | undefined;
      if (rel?.rel_type === 'm.replace') continue;
      const body = ev.isRedacted()
        ? 'Message deleted'
        : typeof content.body === 'string'
          ? content.body
          : '';
      return {
        ts: ev.getTs() || 0,
        body,
        sender: ev.sender?.name ?? ev.getSender() ?? '',
      };
    }
    if (isPollStartEvent(type)) {
      const content = ev.getContent();
      const poll = (content['m.poll'] ?? content['org.matrix.msc3381.poll.start']) as
        | { question?: { 'm.text'?: string; 'org.matrix.msc1767.text'?: string } }
        | undefined;
      const q = poll?.question?.['m.text'] ?? poll?.question?.['org.matrix.msc1767.text'] ?? 'Poll';
      return {
        ts: ev.getTs() || 0,
        body: `📊 ${q}`,
        sender: ev.sender?.name ?? ev.getSender() ?? '',
      };
    }
  }
  return { ts: room.getLastActiveTimestamp() || 0, body: '', sender: '' };
}

function mapMembership(m: string | undefined): Membership {
  if (m === 'invite') return 'invited';
  if (m === 'join') return 'joined';
  if (m === 'knock') return 'knocked';
  if (m === 'ban') return 'banned';
  return 'left';
}

export const useMatrixStore = create<MatrixStoreState>((set, get) => ({
  rooms: [],
  totalBadgeCount: 0,
  activeRoomId: null,
  roomFilter: 'all',
  roomQuery: '',
  timeline: [],
  activeCoinLedger: null,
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
      if (roomId && roomId !== get().activeRoomId) return;
      if (timelineRefreshTimer) return;
      timelineRefreshTimer = setTimeout(() => {
        timelineRefreshTimer = null;
        void get().refreshActiveTimeline();
      }, 80);
    };

    const onSync = (state: sdk.SyncState) => {
      const auth = useAuthStore.getState();
      if (state === sdk.SyncState.Prepared || state === sdk.SyncState.Syncing) {
        auth.setSyncState('syncing');
        if (!get().firstSyncComplete) {
          set({ firstSyncComplete: true });
        }
        scheduleRoomRefresh();
        scheduleTimelineRefresh();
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
      if (room.roomId === get().activeRoomId) {
        scheduleTimelineRefresh(room.roomId);
        notifyLiveEffect(event, room.roomId);
      }

      // Background index decrypted message for client-side search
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

    client.on(sdk.ClientEvent.Sync, onSync);
    client.on(sdk.RoomEvent.Timeline, onTimeline);
    client.on(sdk.RoomEvent.Receipt, onRoomChange);
    client.on(sdk.RoomEvent.AccountData, onRoomChange);
    client.on(sdk.RoomEvent.Name, onRoomChange);
    client.on(sdk.RoomEvent.MyMembership, onRoomChange);
    client.on(sdk.RoomEvent.LocalEchoUpdated, (_ev, room) => {
      scheduleRoomRefresh();
      scheduleTimelineRefresh(room.roomId);
    });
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
      client.off(sdk.ClientEvent.Sync, onSync);
      client.off(sdk.RoomEvent.Timeline, onTimeline);
      client.off(sdk.RoomEvent.Receipt, onRoomChange);
      client.off(sdk.RoomEvent.AccountData, onRoomChange);
      client.off(sdk.RoomEvent.Name, onRoomChange);
      client.off(sdk.RoomEvent.MyMembership, onRoomChange);
      client.off(sdk.RoomMemberEvent.Typing, onTyping);
      client.off(sdk.MatrixEventEvent.Decrypted, onDecrypted);
    };
  },

  async refreshRooms() {
    const client = haloMatrix.getClient();
    if (!client) return;
    const myUserId = client.getUserId() ?? '';
    const directIds = getDirectRoomIds(client);
    const readIntents: Map<string, ReadIntentRecord> = myUserId
      ? await HaloStorage.getReadIntents(myUserId)
      : new Map();

    const evaluatedMap = new Map<string, RoomReadState>();
    const lowPrioritySet = new Set<string>();
    const summaries: RoomSummary[] = [];

    for (const room of client.getRooms()) {
      const membership = mapMembership(room.getMyMembership());
      if (membership === 'left' || membership === 'banned') continue;

      const isEncrypted = client.isRoomEncrypted(room.roomId);
      const isLowPriority = Boolean(room.tags?.['m.lowpriority']);
      if (isLowPriority) lowPrioritySet.add(room.roomId);

      const markedUnreadEv = room.getAccountData('m.marked_unread' as never);
      const isMarkedUnread = Boolean(markedUnreadEv?.getContent()?.unread);

      const serverNotif = room.getUnreadNotificationCount(sdk.NotificationCountType.Total) || 0;
      const serverHighlight = room.getUnreadNotificationCount(sdk.NotificationCountType.Highlight) || 0;

      const preview = extractRoomPreview(room);
      const liveEvents = room.getLiveTimeline().getEvents();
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
        isLowPriority,
        memberCount: room.getJoinedMemberCount(),
        lastEventTs: preview.ts,
        lastMessagePreview: preview.body,
        lastMessageSender: preview.sender,
        readState,
        typingUsers,
      });
    }

    summaries.sort((a, b) => {
      if (a.membership === 'invited' && b.membership !== 'invited') return -1;
      if (b.membership === 'invited' && a.membership !== 'invited') return 1;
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

    set({ rooms: summaries, totalBadgeCount });
  },

  async selectRoom(roomId) {
    deviceEffectCoordinator.cancelAll();
    set({
      activeRoomId: roomId,
      replyingTo: null,
      editingItem: null,
      timeline: [],
      activeCoinLedger: null,
      activeBadges: null,
    });
    if (roomId) {
      await get().refreshActiveTimeline();
      await get().markActiveRoomRead();
    }
  },

  async refreshActiveTimeline() {
    const client = haloMatrix.getClient();
    const roomId = get().activeRoomId;
    if (!client || !roomId) return;
    const room = client.getRoom(roomId);
    if (!room) return;

    const myUserId = client.getUserId() ?? '';
    const liveTimeline = room.getLiveTimeline();
    const rawEvents = liveTimeline.getEvents();
    const canPaginateOlder = Boolean(liveTimeline.getPaginationToken(sdk.EventTimeline.BACKWARDS));

    // Pre-pass: collect edits, reactions, IMP events, polls, coin events, badge events
    const editsByTarget = new Map<string, MatrixEvent>();
    const reactionsByTarget = new Map<string, Map<string, { senders: Set<string>; myEventId?: string }>>();
    const decodedInteractive: DecodedInteractiveEvent[] = [];
    const pollEvents: RawPollEvent[] = [];
    const coinEvents: RawCoinEvent[] = [];
    const badgeTimelineEvents: RawBadgeEvent[] = [];
    const eventsById = new Map<string, MatrixEvent>();

    for (const ev of rawEvents) {
      const id = ev.getId();
      if (!id) continue;
      eventsById.set(id, ev);
      const type = ev.getType();
      const rawContent = ev.getContent();
      const wireRelates = ev.getWireContent()?.['m.relates_to'];
      // In E2EE rooms, matrix-js-sdk hoists `m.relates_to` to the outer cleartext wire event
      // so homeservers can index relations; merge it back when absent on decrypted clear content.
      const content: Record<string, unknown> =
        !rawContent['m.relates_to'] && wireRelates
          ? { ...rawContent, 'm.relates_to': wireRelates }
          : rawContent;
      const sender = ev.getSender() ?? '';
      const ts = ev.getTs() || 0;
      const isRedacted = ev.isRedacted();

      // Edits (m.replace)
      const rel = content['m.relates_to'] as Record<string, unknown> | undefined;
      if (type === 'm.room.message' && rel?.rel_type === 'm.replace' && typeof rel.event_id === 'string' && !isRedacted) {
        editsByTarget.set(rel.event_id, ev);
        continue;
      }

      // Reactions (m.annotation)
      if (type === 'm.reaction' && !isRedacted && rel?.rel_type === 'm.annotation') {
        const targetId = typeof rel.event_id === 'string' ? rel.event_id : '';
        const key = typeof rel.key === 'string' ? rel.key : '';
        if (targetId && key) {
          let byKey = reactionsByTarget.get(targetId);
          if (!byKey) {
            byKey = new Map();
            reactionsByTarget.set(targetId, byKey);
          }
          let entry = byKey.get(key);
          if (!entry) {
            entry = { senders: new Set() };
            byKey.set(key, entry);
          }
          entry.senders.add(sender);
          if (sender === myUserId) entry.myEventId = id;
        }
        continue;
      }

      // IMP v1 events
      const imp = decodeInteractiveEvent({
        eventId: id,
        type,
        sender,
        originServerTs: ts,
        content,
        isRedacted,
      });
      if (imp) decodedInteractive.push(imp);

      // MSC3381 Polls
      if (isPollStartEvent(type) || isPollResponseEvent(type) || isPollEndEvent(type)) {
        pollEvents.push({ eventId: id, type, sender, originServerTs: ts, content, isRedacted });
      }

      // Halo Coin
      if (isCoinTimelineEventType(type)) {
        const wireContent = ev.getWireContent();
        const senderDevice =
          typeof wireContent?.device_id === 'string'
            ? wireContent.device_id
            : (ev.getClearContent() as Record<string, unknown> | undefined)?.device_id as string | undefined;
        coinEvents.push({
          eventId: id,
          roomId,
          type,
          sender,
          senderDevice,
          originServerTs: ts,
          content,
          isEncrypted: ev.isEncrypted() || client.isRoomEncrypted(roomId),
          isRedacted,
          isUndecryptable: ev.isDecryptionFailure(),
        });
      }

      // Halo Badge
      if (
        type === BADGE_EVENT_TYPES.definition ||
        type === BADGE_EVENT_TYPES.award ||
        type === BADGE_EVENT_TYPES.revoke ||
        type === BADGE_EVENT_TYPES.response
      ) {
        badgeTimelineEvents.push({
          eventId: id,
          roomId,
          type,
          sender,
          originServerTs: ts,
          content,
          isRedacted,
          isUndecryptable: ev.isDecryptionFailure(),
        });
      }
    }

    // Reduce Coin Ledger & Room Badges asynchronously
    const anchorStateEvents = room.currentState
      .getStateEvents(BADGE_EVENT_TYPES.anchor)
      .map((ev): RawBadgeEvent => ({
        eventId: ev.getId() ?? '',
        roomId,
        type: ev.getType(),
        stateKey: ev.getStateKey(),
        sender: ev.getSender() ?? '',
        originServerTs: ev.getTs() || 0,
        content: ev.getContent(),
      }));

    const [coinLedger, roomBadges] = await Promise.all([
      coinEvents.length > 0 ? reduceCoinLedger(roomId, coinEvents) : Promise.resolve(null),
      anchorStateEvents.length > 0 || badgeTimelineEvents.length > 0
        ? reduceRoomBadges(roomId, anchorStateEvents, badgeTimelineEvents)
        : Promise.resolve(null),
    ]);

    // Reduce interactive roots
    const interactiveByEventId = new Map<string, TimelineItem['interactive']>();
    const cardsToIndex: Array<{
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
    }> = [];

    for (const imp of decodedInteractive) {
      if (imp.role !== 'root') continue;
      if (imp.envelope.kind === DICE_KIND) {
        const s = decodeDice(imp);
        if (s) interactiveByEventId.set(imp.eventId, { kind: 'dice', state: s });
      } else if (imp.envelope.kind === EFFECT_KIND) {
        const s = decodeEffect(imp);
        if (s) interactiveByEventId.set(imp.eventId, { kind: 'effect', state: s });
      } else if (imp.envelope.kind === LIST_KIND) {
        const s = reduceList(imp, decodedInteractive);
        if (s) interactiveByEventId.set(imp.eventId, { kind: 'list', state: s });
      } else if (imp.envelope.kind === LEDGER_KIND) {
        const s = reduceLedger(imp, decodedInteractive);
        if (s) interactiveByEventId.set(imp.eventId, { kind: 'ledger', state: s });
      } else if (imp.envelope.kind === WHEEL_KIND) {
        const s = await reduceWheel(imp, decodedInteractive);
        if (s) interactiveByEventId.set(imp.eventId, { kind: 'wheel', state: s });
      } else if (imp.envelope.kind === CARD_KIND) {
        const s = reduceCard(imp, decodedInteractive);
        if (s) {
          interactiveByEventId.set(imp.eventId, { kind: 'card', state: s });
          if (myUserId) {
            cardsToIndex.push({
              userId: myUserId,
              roomId,
              eventId: s.eventId,
              cardId: s.cardId,
              title: s.title,
              category: s.category,
              issuer: s.issuer,
              recipient: s.recipient,
              phase: s.phase,
              issuedAt: s.issuedAt,
              expiresAt: s.expiresAt,
            });
          }
        }
      } else if (imp.envelope.kind === COIN_NOTICE_KIND) {
        const s = decodeCoinNotice(imp);
        if (s) interactiveByEventId.set(imp.eventId, { kind: 'coinNotice', state: s });
      }
    }

    if (cardsToIndex.length > 0) {
      void HaloStorage.upsertCards(cardsToIndex);
    }

    // Build visible timeline items
    const items: TimelineItem[] = [];
    for (const ev of rawEvents) {
      const id = ev.getId();
      if (!id) continue;
      const type = ev.getType();
      const content = ev.getContent();
      const rel = content['m.relates_to'] as Record<string, unknown> | undefined;

      // Skip hidden protocol/update events
      if (
        type === INTERACTIVE_UPDATE_EVENT_TYPE ||
        type === 'm.reaction' ||
        type === 'm.room.redaction' ||
        isCoinTimelineEventType(type) ||
        type === BADGE_EVENT_TYPES.definition ||
        type === BADGE_EVENT_TYPES.award ||
        type === BADGE_EVENT_TYPES.revoke ||
        type === BADGE_EVENT_TYPES.response ||
        isPollResponseEvent(type) ||
        isPollEndEvent(type)
      ) {
        continue;
      }
      if (type === 'm.room.message' && rel?.rel_type === 'm.replace') continue;
      if (type !== 'm.room.message' && !isPollStartEvent(type)) continue;

      const sender = ev.getSender() ?? '';
      const member = room.getMember(sender);
      const editEv = editsByTarget.get(id);
      const effectiveContent =
        editEv && typeof editEv.getContent()['m.new_content'] === 'object'
          ? (editEv.getContent()['m.new_content'] as Record<string, unknown>)
          : content;

      const replyObj = rel?.['m.in_reply_to'] as Record<string, unknown> | undefined;
      const replyToEventId = typeof replyObj?.event_id === 'string' ? replyObj.event_id : undefined;
      let replyPreview: { sender: string; body: string } | undefined;
      if (replyToEventId) {
        const refEv = eventsById.get(replyToEventId);
        if (refEv) {
          replyPreview = {
            sender: refEv.sender?.name ?? refEv.getSender() ?? '',
            body: typeof refEv.getContent().body === 'string' ? refEv.getContent().body : 'Message',
          };
        }
      }

      const rawReacts = reactionsByTarget.get(id);
      const reactions: TimelineReactionGroup[] = rawReacts
        ? Array.from(rawReacts.entries()).map(([key, v]) => ({
            key,
            count: v.senders.size,
            senders: Array.from(v.senders),
            myEventId: v.myEventId,
          }))
        : [];

      const sendStatus: TimelineItem['sendStatus'] =
        ev.status === sdk.EventStatus.SENDING || ev.status === sdk.EventStatus.QUEUED
          ? 'sending'
          : ev.status === sdk.EventStatus.NOT_SENT
            ? 'failed'
            : 'confirmed';

      const poll = isPollStartEvent(type)
        ? reducePoll(
            {
              eventId: id,
              type,
              sender,
              originServerTs: ev.getTs() || 0,
              content,
              isRedacted: ev.isRedacted(),
            },
            pollEvents,
          ) ?? undefined
        : undefined;

      const lifeShare = type === 'm.room.message' ? decodeLifeShare(effectiveContent) ?? undefined : undefined;
      const info = effectiveContent.info as Record<string, unknown> | undefined;

      items.push({
        eventId: id,
        sender,
        senderName: member?.name ?? sender,
        senderAvatarMxc: member?.getMxcAvatarUrl() ?? null,
        timestamp: ev.getTs() || 0,
        type,
        msgtype: typeof effectiveContent.msgtype === 'string' ? effectiveContent.msgtype : undefined,
        body: ev.isRedacted()
          ? 'Message deleted'
          : ev.isDecryptionFailure()
            ? 'Unable to decrypt message — waiting for keys'
            : typeof effectiveContent.body === 'string'
              ? effectiveContent.body
              : '',
        isOwn: sender === myUserId,
        isRedacted: ev.isRedacted(),
        isEdited: Boolean(editEv),
        isEncrypted: ev.isEncrypted(),
        isDecryptionFailure: ev.isDecryptionFailure(),
        replyToEventId,
        replyPreview,
        mediaUrl: typeof effectiveContent.url === 'string' ? effectiveContent.url : undefined,
        mediaMimetype: typeof info?.mimetype === 'string' ? info.mimetype : undefined,
        mediaSize: typeof info?.size === 'number' ? info.size : undefined,
        reactions,
        sendStatus,
        interactive: interactiveByEventId.get(id),
        poll,
        lifeShare,
        rawEvent: ev,
      });
    }

    set({
      timeline: items,
      activeCoinLedger: coinLedger,
      activeBadges: roomBadges,
      canPaginateOlder,
    });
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
    const client = haloMatrix.getClient();
    const roomId = get().activeRoomId;
    if (!client || !roomId) return;
    const myUserId = client.getUserId();
    const room = client.getRoom(roomId);
    if (!myUserId || !room) return;

    const events = room.getLiveTimeline().getEvents();
    const latest = events[events.length - 1];
    if (!latest || !latest.getId()) return;

    // Write local monotonic read intent first for instant honest clearing (Rule E1)
    await HaloStorage.upsertReadIntent({
      userId: myUserId,
      roomId,
      eventId: latest.getId()!,
      eventTs: latest.getTs() || Date.now(),
      confirmed: false,
      updatedAt: Date.now(),
    });
    await get().refreshRooms();

    // Send unthreaded receipt to server
    await haloMatrix.sendReadReceipt(latest);
    await HaloStorage.upsertReadIntent({
      userId: myUserId,
      roomId,
      eventId: latest.getId()!,
      eventTs: latest.getTs() || Date.now(),
      confirmed: true,
      updatedAt: Date.now(),
    });
    await get().refreshRooms();
  },

  setRoomFilter: (roomFilter) => set({ roomFilter }),
  setRoomQuery: (roomQuery) => set({ roomQuery }),
  setReplyingTo: (replyingTo) => set({ replyingTo, editingItem: null }),
  setEditingItem: (editingItem) => set({ editingItem, replyingTo: null }),
  effectCardAppeared: (state, sentMs) => deviceEffectCoordinator.cardAppeared(state, sentMs),
  toggleEffect: (state) => deviceEffectCoordinator.toggle(state),
  finishEffect: (state) => deviceEffectCoordinator.finished(state),
  cancelAllEffects: () => deviceEffectCoordinator.cancelAll(),
}));
