import { useCallback, useEffect, useMemo, useRef, useState, type ChangeEvent, type ClipboardEvent, type CSSProperties, type DragEvent, type KeyboardEvent } from 'react';
import { useVirtualizer } from '@tanstack/react-virtual';
import {
  ArrowLeft,
  Award,
  BarChart3,
  Bell,
  CheckSquare,
  Clock,
  Coins,
  Dices,
  Edit3,
  FileEdit,
  Flag,
  Forward,
  Gift,
  Info,
  LayoutDashboard,
  Lock,
  MapPin,
  MessagesSquare,
  Mic,
  Paperclip,
  Pin,
  Plus,
  Receipt,
  Reply,
  RotateCw,
  Search,
  Send,
  ShieldAlert,
  Smile,
  SmilePlus,
  Sparkles,
  Trash2,
  X,
} from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { Button } from '@/components/ui/button';
import { HaloPill } from '@/components/ui/badge';
import {
  CoinNoticeCard,
  DiceCard,
  GiveCardWidget,
  LedgerCard,
  LifeShareCard,
  ListCard,
  PollCard,
  WheelCard,
} from '@/features/interactive/InteractiveCards';
import { EffectCard } from '@/features/effects/EffectCard';
import { HaloComposerModals, type ComposerModalKind } from '@/features/interactive/HaloComposerModals';
import { CoinDrawer } from '@/features/coin/CoinDrawer';
import { BadgesDrawer } from '@/features/badges/BadgesDrawer';
import { RoomDetailsDrawer } from '@/features/rooms/RoomDetailsDrawer';
import { IdentityNotices } from '@/features/identity/IdentityNotices';
import {
  GLOBAL_APPEARANCE_ROOM_ID,
  resolveBackgroundStyle,
  resolveBubbleTheme,
  type BackgroundConfig,
} from '@/domain/appearance';
import { richHtmlToMarkdown } from '@/domain/outgoingRichText';
import { UNPROVEN_TEXT } from '@/domain/origin';
import { canDeleteSelection, MESSAGE_SELECTION_LIMIT } from '@/domain/forwarding';
import { extractKlipyMediaUrl } from '@/domain/klipy';
import { extractPreviewableUrl, shouldFetchLinkPreview } from '@/domain/linkPreview';
import type { MatrixLinkTarget } from '@/domain/matrixLink';
import { filterMentionCandidates, findMentionQuery, insertMention } from '@/domain/mentions';
import { groupTimelineRows } from '@/domain/photoStack';
import { buildRoomDashboard } from '@/domain/roomDashboard';
import { ClientEvent, RoomStateEvent, type MatrixEvent } from 'matrix-js-sdk';
import { getRoomPinnedEventIds, PERSONAL_PINS_ACCOUNT_DATA, pinEvent, unpinEvent } from '@/matrix/pins';
import { HaloStorage } from '@/storage/haloDb';
import { ArticleComposerModal } from './ArticleComposerModal';
import { EmojiPickerPopover } from './EmojiPickerPopover';
import { FormattedText } from './FormattedText';
import { ForwardModal } from './ForwardModal';
import { LinkPreviewCard } from './LinkPreviewCard';
import { LocationCard } from './LocationCard';
import { MatrixLinkModal } from './MatrixLinkModal';
import { MediaAttachment } from './MediaAttachment';
import { MessageInfoModal } from './MessageInfoModal';
import { OutgoingAttachments } from './OutgoingAttachments';
import { PhotoStackView } from './PhotoStackView';
import { PinnedMessagesModal } from './PinnedMessagesModal';
import { ReplyQuote } from './ReplyQuote';
import { ReportModal } from './ReportModal';
import { RoomDashboardModal } from './RoomDashboardModal';
import { RoomLifecycleBanner } from './RoomLifecycleBanner';
import { RoomSearchBar } from './RoomSearchBar';
import { ScheduledSendModal } from './ScheduledSendModal';
import { StickerMessage } from './StickerMessage';
import { InThread, ThreadReplies } from './ThreadMarkers';
import { ThreadPanel } from './ThreadPanel';
import { StickerPanelModal } from '@/features/stickers/StickerPanelModal';
import { KlipyPanelModal } from '@/features/klipy/KlipyPanelModal';
import { UserProfileModal } from '@/features/profile/UserProfileModal';
import { loadImagePacks, saveMxcStickerToPersonalPack } from '@/matrix/stickers';
import {
  getActiveLiveShare,
  stopLiveLocationShare,
  subscribeActiveLiveShares,
  type ActiveLiveShare,
} from '@/matrix/liveLocation';
import { fetchRoomMemberStatuses, type UserMoodStatus } from '@/matrix/userStatus';
import { VoiceRecorderBar, type RecordedVoiceNote } from './VoiceRecorderBar';
import { cn, formatRelativeTime } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import type { TimelineItem } from '@/matrix/timeline';
import { useMatrixStore } from '@/stores/matrixStore';
import { useOutgoingAttachments } from '@/stores/outgoingAttachments';

const QUICK_REACTIONS = ['👍', '❤️', '😂', '🎉', '🔥', '👀'];

interface TimelineViewProps {
  onBackMobile?: () => void;
}

export function TimelineView({ onBackMobile }: TimelineViewProps) {
  const { session, preferences, resolvedTheme } = useAuthStore();
  const {
    rooms,
    activeRoomId,
    timeline,
    activeCoin,
    activeTrust,
    activeBadges,
    isLoadingOlder,
    canPaginateOlder,
    replyingTo,
    editingItem,
    loadOlderMessages,
    refreshActiveTimeline,
    setReplyingTo,
    setEditingItem,
    playingEffect,
    playingInlineEffects,
    effectCardAppeared,
    toggleEffect,
    finishEffect,
  } = useMatrixStore();

  const addAttachment = useOutgoingAttachments((s) => s.add);

  const [draftsByRoom, setDraftsByRoom] = useState<Record<string, string>>({});
  const draft = activeRoomId ? (draftsByRoom[activeRoomId] ?? '') : '';
  const setDraft = useCallback((next: string) => {
    if (!activeRoomId) return;
    setDraftsByRoom((prev) => ({ ...prev, [activeRoomId]: next }));
  }, [activeRoomId]);
  const [sendError, setSendError] = useState<string | null>(null);
  const [sending, setSending] = useState(false);
  const [actionsOpen, setActionsOpen] = useState(false);
  const [composerModal, setComposerModal] = useState<ComposerModalKind>(null);
  const [coinOpen, setCoinOpen] = useState(false);
  const [badgesOpen, setBadgesOpen] = useState(false);
  const [activeThreadRootId, setActiveThreadRootId] = useState<string | null>(null);
  const [pendingFile, setPendingFile] = useState<File | null>(null);
  const [pendingCaption, setPendingCaption] = useState('');
  const [detailsOpen, setDetailsOpen] = useState(false);

  // Milestone 3 UI states
  const [dragActive, setDragActive] = useState(false);
  const [emojiPickerOpen, setEmojiPickerOpen] = useState(false);
  const [articleOpen, setArticleOpen] = useState(false);
  const [recordingVoice, setRecordingVoice] = useState(false);
  const [scheduledOpen, setScheduledOpen] = useState(false);
  const [stickerOpen, setStickerOpen] = useState(false);
  const [klipyOpen, setKlipyOpen] = useState(false);
  const [searchOpen, setSearchOpen] = useState(false);
  const [pinsOpen, setPinsOpen] = useState(false);
  const [dashboardOpen, setDashboardOpen] = useState(false);
  const [infoItem, setInfoItem] = useState<TimelineItem | null>(null);
  const [reportTarget, setReportTarget] = useState<{ eventId: string; sender: string } | null>(null);
  const [forwardItems, setForwardItems] = useState<TimelineItem[] | null>(null);
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const [matrixLinkTarget, setMatrixLinkTarget] = useState<MatrixLinkTarget | null>(null);
  const [mentionPos, setMentionPos] = useState<number | null>(null);
  const [pinsVersion, setPinsVersion] = useState(0);
  const [statusToast, setStatusToast] = useState<string | null>(null);
  const [profileUser, setProfileUser] = useState<{ userId: string; displayName: string; avatarMxc?: string | null } | null>(null);
  const [roomBackground, setRoomBackground] = useState<BackgroundConfig | undefined>(undefined);
  const [memberStatuses, setMemberStatuses] = useState<Record<string, UserMoodStatus>>({});
  const [liveShareTick, setLiveShareTick] = useState(0);

  useEffect(() => subscribeActiveLiveShares(() => setLiveShareTick((v) => v + 1)), []);
  const activeLiveShare: ActiveLiveShare | null = useMemo(() => {
    void liveShareTick;
    return activeRoomId ? getActiveLiveShare(activeRoomId) : null;
  }, [activeRoomId, liveShareTick]);

  const scrollRef = useRef<HTMLDivElement>(null);
  const composerRef = useRef<HTMLTextAreaElement>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const typingTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const activeRoom = rooms.find((r) => r.roomId === activeRoomId);
  const myUserId = session?.userId ?? '';

  useEffect(() => {
    if (!myUserId || !activeRoomId) {
      return;
    }
    let active = true;
    const load = () => {
      void Promise.all([
        HaloStorage.getRoomAppearance(myUserId, activeRoomId),
        HaloStorage.getRoomAppearance(myUserId, GLOBAL_APPEARANCE_ROOM_ID),
      ]).then(([roomRec, globalRec]) => {
        if (!active) return;
        const chosen = roomRec?.background ?? globalRec?.background;
        setRoomBackground(chosen as BackgroundConfig | undefined);
      });
    };
    load();
    const onChange = (e: Event) => {
      const detail = (e as CustomEvent<{ roomId?: string }>).detail;
      if (!detail?.roomId || detail.roomId === activeRoomId || detail.roomId === GLOBAL_APPEARANCE_ROOM_ID) load();
    };
    window.addEventListener('halo:room-appearance', onChange);
    return () => {
      active = false;
      window.removeEventListener('halo:room-appearance', onChange);
    };
  }, [myUserId, activeRoomId]);

  const sdkClient = haloMatrix.getClient();
  const sdkRoom = activeRoomId ? sdkClient?.getRoom(activeRoomId) ?? null : null;
  const roomMembers = useMemo(() => {
    if (!sdkRoom) return myUserId ? [myUserId] : [];
    return sdkRoom.getJoinedMembers().map((m) => m.userId);
  }, [sdkRoom, myUserId]);

  useEffect(() => {
    if (!sdkClient || !activeRoomId) return;
    const others = roomMembers.filter((id) => id !== myUserId);
    if (others.length === 0) return;
    let active = true;
    void fetchRoomMemberStatuses(sdkClient, others).then((map) => {
      if (active) setMemberStatuses(map);
    });
    return () => {
      active = false;
    };
  }, [sdkClient, activeRoomId, roomMembers, myUserId]);

  const mentionCandidates = useMemo(() => {
    if (!sdkRoom) return [];
    return sdkRoom.getJoinedMembers().map((m) => ({
      userId: m.userId,
      displayName: m.name || m.userId,
      avatarMxc: m.getMxcAvatarUrl() ?? null,
    }));
  }, [sdkRoom]);

  const { customEmojiItems, emoticonMap } = useMemo(() => {
    const items: Array<{ shortcode: string; mxcUrl: string }> = [];
    const map = new Map<string, string>();
    if (!sdkClient || !activeRoomId) return { customEmojiItems: items, emoticonMap: map };
    for (const pack of loadImagePacks(sdkClient, activeRoomId)) {
      for (const entry of pack.entries) {
        if (!entry.usage.includes('emoticon')) continue;
        if (!map.has(entry.shortcode)) {
          map.set(entry.shortcode, entry.url);
          items.push({ shortcode: entry.shortcode, mxcUrl: entry.url });
        }
      }
    }
    return { customEmojiItems: items, emoticonMap: map };
  }, [sdkClient, activeRoomId]);

  const rowGroups = useMemo(() => groupTimelineRows(timeline), [timeline]);
  const dashboardSnapshot = useMemo(() => {
    const lists = timeline.flatMap((t) => (t.interactive?.kind === 'list' ? [t.interactive.state] : []));
    const ledgers = timeline.flatMap((t) => (t.interactive?.kind === 'ledger' ? [t.interactive.state] : []));
    const polls = timeline.flatMap((t) => (t.poll ? [t.poll] : []));
    const cards = timeline.flatMap((t) => (t.interactive?.kind === 'card' ? [t.interactive.state] : []));
    return buildRoomDashboard({
      lists,
      ledgers,
      polls,
      cards,
      badges: activeBadges?.grants ?? [],
      myUserId,
      nowMs: 0,
    });
  }, [timeline, activeBadges, myUserId]);

  useEffect(() => {
    if (!sdkClient || !activeRoomId) return;
    const onStateEvent = (event: MatrixEvent) => {
      if (event.getRoomId() === activeRoomId && event.getType() === 'm.room.pinned_events') {
        setPinsVersion((v) => v + 1);
      }
    };
    const onAccountData = (event: MatrixEvent) => {
      if (event.getType() === PERSONAL_PINS_ACCOUNT_DATA) {
        setPinsVersion((v) => v + 1);
      }
    };
    sdkClient.on(RoomStateEvent.Events, onStateEvent);
    sdkClient.on(ClientEvent.AccountData, onAccountData);
    return () => {
      sdkClient.off(RoomStateEvent.Events, onStateEvent);
      sdkClient.off(ClientEvent.AccountData, onAccountData);
    };
  }, [sdkClient, activeRoomId]);

  const pins = useMemo(() => {
    if (!sdkClient || !activeRoomId) return { roomPins: [], personalPins: [], merged: [] };
    void pinsVersion;
    return getRoomPinnedEventIds(sdkClient, activeRoomId);
  }, [sdkClient, activeRoomId, pinsVersion]);

  const virtualizer = useVirtualizer({
    count: rowGroups.length,
    getScrollElement: () => scrollRef.current,
    estimateSize: () => 84,
    overscan: 8,
  });

  // Load persisted draft when switching rooms
  useEffect(() => {
    if (!myUserId || !activeRoomId) return;
    let active = true;
    void HaloStorage.getDraft(myUserId, activeRoomId).then((saved) => {
      if (active && saved) {
        setDraftsByRoom((prev) => (prev[activeRoomId] ? prev : { ...prev, [activeRoomId]: saved }));
      }
    });
    return () => {
      active = false;
    };
  }, [myUserId, activeRoomId]);

  // Persist draft debounced
  useEffect(() => {
    if (!myUserId || !activeRoomId) return;
    const timer = window.setTimeout(() => {
      void HaloStorage.saveDraft(myUserId, activeRoomId, draft);
    }, 300);
    return () => window.clearTimeout(timer);
  }, [myUserId, activeRoomId, draft]);

  const jumpToEvent = useCallback(
    (eventId: string) => {
      const idx = rowGroups.findIndex((g) =>
        g.kind === 'single' ? g.item.eventId === eventId : g.items.some((i) => i.eventId === eventId),
      );
      if (idx >= 0) {
        virtualizer.scrollToIndex(idx, { align: 'center' });
      }
    },
    [rowGroups, virtualizer],
  );

  useEffect(() => {
    setActionsOpen(false);
    setSendError(null);
    setActiveThreadRootId(null);
    setPendingFile(null);
    setPendingCaption('');
    setSelectedIds([]);
    setRecordingVoice(false);
    setEmojiPickerOpen(false);
    setSearchOpen(false);
  }, [activeRoomId]);

  useEffect(() => {
    if (editingItem && activeRoomId) {
      const editable = editingItem.formattedBody
        ? richHtmlToMarkdown(editingItem.formattedBody, editingItem.body)
        : editingItem.body;
      const prefixed = editingItem.msgtype === 'm.emote' ? `/me ${editable}` : editable;
      setDraftsByRoom((prev) => ({ ...prev, [activeRoomId]: prefixed }));
      composerRef.current?.focus();
    }
  }, [editingItem, activeRoomId]);

  useEffect(() => {
    if (replyingTo) {
      composerRef.current?.focus();
    }
  }, [replyingTo]);

  useEffect(() => {
    const el = composerRef.current;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.min(el.scrollHeight, 128)}px`;
  }, [draft]);

  useEffect(() => {
    if (rowGroups.length === 0) return;
    const el = scrollRef.current;
    if (!el) return;
    const distFromBottom = el.scrollHeight - el.scrollTop - el.clientHeight;
    if (distFromBottom < 260) {
      virtualizer.scrollToIndex(rowGroups.length - 1, { align: 'end' });
    }
  }, [rowGroups.length, activeRoomId, virtualizer]);

  if (!activeRoom || !activeRoomId) {
    return (
      <div className="flex h-full flex-col items-center justify-center bg-[var(--halo-bg-primary)] px-6 text-center">
        <img src="/halo-mark.svg" alt="Halo" className="h-14 w-14 rounded-2xl mb-4 opacity-90" />
        <h2 className="text-lg font-semibold">Welcome to Halo Web</h2>
        <p className="text-sm text-[var(--halo-text-secondary)] max-w-sm mt-1">
          Select a conversation from the sidebar or start a new encrypted chat with Polls, Todos, Expenses, Lucky Wheels, Halo Cards, Halo Coin, and Badges.
        </p>
      </div>
    );
  }

  function notifyTyping() {
    if (!activeRoomId) return;
    void haloMatrix.sendTyping(activeRoomId, true);
    if (typingTimerRef.current) clearTimeout(typingTimerRef.current);
    typingTimerRef.current = setTimeout(() => {
      if (activeRoomId) void haloMatrix.sendTyping(activeRoomId, false);
    }, 4_000);
  }

  async function handleSend() {
    const text = draft.trim();
    if (!text || !activeRoomId || sending) return;
    setSending(true);
    setSendError(null);
    setDraft('');
    try {
      if (editingItem) {
        await haloMatrix.editTextMessage(activeRoomId, editingItem.eventId, text, { emoticons: emoticonMap });
        setEditingItem(null);
      } else {
        await haloMatrix.sendTextMessage(activeRoomId, text, {
          replyToEventId: replyingTo?.eventId,
          emoticons: emoticonMap,
        });
        setReplyingTo(null);
      }
      void haloMatrix.sendTyping(activeRoomId, false);
    } catch (err) {
      setDraft(text);
      setSendError(err instanceof Error ? err.message : 'Message could not be sent.');
    } finally {
      setSending(false);
    }
  }

  function handleKeyDown(e: KeyboardEvent<HTMLTextAreaElement>) {
    if (e.key === 'Escape') {
      setReplyingTo(null);
      setEditingItem(null);
      setActionsOpen(false);
      return;
    }
    if (e.key === 'Enter' && !e.shiftKey && preferences.sendOnEnter) {
      e.preventDefault();
      void handleSend();
    }
  }

  function handleFileUpload(e: ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file || !activeRoomId) return;
    e.target.value = '';
    setPendingFile(file);
    setPendingCaption('');
  }

  function handleSendPendingFile() {
    if (!pendingFile || !activeRoomId) return;
    const caption = pendingCaption.trim() || undefined;
    addAttachment(activeRoomId, pendingFile, caption);
    setPendingFile(null);
    setPendingCaption('');
  }

  async function toggleReaction(item: TimelineItem, key: string) {
    if (!activeRoomId) return;
    // Domain invariant (AGENTS.md §3): never react to a todo-list message
    if (item.interactive?.kind === 'list') return;
    const existing = item.reactions.find((r) => r.key === key && r.myEventId);
    if (existing?.myEventId) {
      await haloMatrix.redactEvent(activeRoomId, existing.myEventId);
    } else {
      await haloMatrix.sendReaction(activeRoomId, item.eventId, key);
    }
  }

  function handleDragOver(e: DragEvent<HTMLElement>) {
    e.preventDefault();
    if (!dragActive) setDragActive(true);
  }

  function handleDragLeave(e: DragEvent<HTMLElement>) {
    if (e.currentTarget === e.target) setDragActive(false);
  }

  function handleDrop(e: DragEvent<HTMLElement>) {
    e.preventDefault();
    setDragActive(false);
    if (!activeRoomId) return;
    const files = Array.from(e.dataTransfer.files);
    if (files.length > 0) {
      for (const file of files) addAttachment(activeRoomId, file);
      return;
    }
    const text = e.dataTransfer.getData('text/plain');
    if (text) setDraft(draft ? `${draft} ${text}` : text);
  }

  function handlePaste(e: ClipboardEvent<HTMLTextAreaElement>) {
    if (!activeRoomId) return;
    const files = Array.from(e.clipboardData.files);
    if (files.length > 0) {
      e.preventDefault();
      for (const file of files) addAttachment(activeRoomId, file);
    }
  }

  function handleVoiceSend(note: RecordedVoiceNote) {
    setRecordingVoice(false);
    if (!activeRoomId) return;
    addAttachment(activeRoomId, note.file, 'Voice message');
  }

  function showToast(msg: string) {
    setStatusToast(msg);
    window.setTimeout(() => setStatusToast((cur) => (cur === msg ? null : cur)), 2500);
  }

  function toggleSelected(eventId: string) {
    setSelectedIds((prev) => {
      if (prev.includes(eventId)) return prev.filter((id) => id !== eventId);
      if (prev.length >= MESSAGE_SELECTION_LIMIT) return prev;
      return [...prev, eventId];
    });
  }

  async function handlePin(eventId: string) {
    if (!sdkClient || !activeRoomId) return;
    const scope = await pinEvent(sdkClient, activeRoomId, eventId);
    setPinsVersion((v) => v + 1);
    showToast(scope === 'room' ? 'Pinned to room.' : 'Pinned for you.');
  }

  async function handleRemind(item: TimelineItem) {
    if (!myUserId || !activeRoomId) return;
    const fireAt = Date.now() + 3_600_000;
    await HaloStorage.saveReminder({
      userId: myUserId,
      roomId: activeRoomId,
      eventId: item.eventId,
      senderName: item.senderName,
      preview: item.body.slice(0, 200),
      fireAt,
      fired: false,
      createdAt: Date.now(),
    });
    showToast('Reminder set for 1 hour from now (Today view).');
  }

  const mentionQuery = mentionPos !== null ? findMentionQuery(draft, mentionPos) : null;
  const matchingMentions = mentionQuery ? filterMentionCandidates(mentionCandidates, mentionQuery.query) : [];
  const selectedItems = timeline.filter((t) => selectedIds.includes(t.eventId));
  const canDeleteSelected = canDeleteSelection(selectedItems, {
    canRedactOwn: true,
    canRedactOther: Boolean(sdkRoom?.currentState.hasSufficientPowerLevelFor('redact', sdkRoom.currentState.getMember(myUserId)?.powerLevel ?? 0)),
  });
  const canSendInRoom = !sdkRoom || sdkRoom.getMyMembership() === 'join';
  const hasDashboardItems =
    dashboardSnapshot.openTodosCount +
      dashboardSnapshot.unsettledLedgersCount +
      dashboardSnapshot.openPollsCount +
      dashboardSnapshot.activeCardsCount +
      dashboardSnapshot.pendingBadgesCount >
    0;
  const linkPreviewsActive = shouldFetchLinkPreview({
    enabled: preferences.linkPreviewsEnabled,
    inEncryptedChats: preferences.linkPreviewsInEncrypted,
    isRoomEncrypted: activeRoom.isEncrypted,
  });

  const bubbleTheme = resolveBubbleTheme(preferences.bubbleTheme);
  const isDark = resolvedTheme === 'dark';
  const bgSpec = resolveBackgroundStyle(roomBackground, isDark);
  const timelineStyle = {
    '--halo-bubble-own': isDark ? bubbleTheme.ownDark : bubbleTheme.ownLight,
    '--halo-bubble-other': isDark ? bubbleTheme.otherDark : bubbleTheme.otherLight,
    ...(bgSpec.kind === 'scene' ? { backgroundImage: bgSpec.css } : {}),
  } as CSSProperties;

  return (
    <div className="flex h-full min-w-0">
    <section
      className="relative flex h-full flex-1 flex-col bg-[var(--halo-bg-primary)] min-w-0 overflow-hidden"
      style={timelineStyle}
      onDragOver={handleDragOver}
      onDragLeave={handleDragLeave}
      onDrop={handleDrop}
    >
      {bgSpec.kind === 'photo' && (
        <div aria-hidden="true" className="pointer-events-none absolute inset-0 z-0 overflow-hidden">
          <img
            src={bgSpec.dataUrl}
            alt=""
            className="h-full w-full object-cover scale-105"
            style={{ filter: bgSpec.blurPx > 0 ? `blur(${bgSpec.blurPx}px)` : undefined }}
          />
          {bgSpec.dimOpacity > 0 && (
            <div className="absolute inset-0 bg-black" style={{ opacity: bgSpec.dimOpacity }} />
          )}
        </div>
      )}
      {dragActive && (
        <div className="pointer-events-none fixed inset-0 z-40 flex items-center justify-center bg-[var(--halo-accent)]/15 backdrop-blur-xs">
          <div className="rounded-2xl border-2 border-dashed border-[var(--halo-accent)] bg-[var(--halo-bg-elevated)] px-6 py-4 text-sm font-semibold">
            Drop files to attach to {activeRoom.name}
          </div>
        </div>
      )}
      <header className="relative z-10 flex items-center justify-between gap-3 border-b border-[var(--halo-border)] bg-[var(--halo-bg-primary)]/90 px-4 py-3 backdrop-blur-md">
        <div className="flex items-center gap-2.5 min-w-0">
          {onBackMobile && (
            <Button variant="ghost" size="iconSm" onClick={onBackMobile} className="md:hidden" aria-label="Back to rooms">
              <ArrowLeft className="h-4 w-4" />
            </Button>
          )}
          <HaloAvatar name={activeRoom.name} seed={activeRoom.roomId} mxcUrl={activeRoom.avatarMxc} size="sm" />
          <div className="min-w-0">
            <div className="flex items-center gap-1.5">
              <h2 className="font-semibold text-sm truncate">{activeRoom.name}</h2>
              {activeRoom.isEncrypted && (
                <Lock className="h-3.5 w-3.5 text-[var(--halo-success)] shrink-0" aria-label="End-to-end encrypted" />
              )}
            </div>
            <div className="text-[11px] text-[var(--halo-text-secondary)] truncate">
              {activeRoom.memberCount.toLocaleString()} {activeRoom.memberCount === 1 ? 'member' : 'members'}
              {activeRoom.topic ? ` · ${activeRoom.topic}` : ''}
            </div>
          </div>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          {(hasDashboardItems || dashboardSnapshot.needsMe) && (
            <Button size="small" variant="secondary" onClick={() => setDashboardOpen(true)} title="Room Dashboard">
              <LayoutDashboard className="h-3.5 w-3.5 text-[var(--halo-accent)]" />
              {dashboardSnapshot.needsMe && <span className="h-1.5 w-1.5 rounded-full bg-[var(--halo-warning)]" />}
            </Button>
          )}
          <Button size="iconSm" variant="ghost" onClick={() => setSearchOpen((v) => !v)} aria-label="Search in chat" title="Search in chat">
            <Search className="h-4 w-4" />
          </Button>
          {pins.merged.length > 0 && (
            <Button size="small" variant="secondary" onClick={() => setPinsOpen(true)} title="Pinned messages">
              <Pin className="h-3.5 w-3.5 text-[var(--halo-accent)]" />
              <span className="text-[11px] tabular-nums">{pins.merged.length}</span>
            </Button>
          )}
          <Button size="small" variant="secondary" onClick={() => setCoinOpen(true)} title="Halo Coin Ledger">
            <Coins className="h-3.5 w-3.5 text-[var(--halo-warning)]" />
            <span className="hidden sm:inline">Coin</span>
          </Button>
          <Button size="small" variant="secondary" onClick={() => setBadgesOpen(true)} title="Halo Badges">
            <Award className="h-3.5 w-3.5 text-[var(--halo-accent)]" />
            <span className="hidden sm:inline">Badges</span>
          </Button>
          <Button size="iconSm" variant="ghost" onClick={() => setDetailsOpen(true)} aria-label="Room info" title="Room info">
            <Info className="h-4 w-4" />
          </Button>
        </div>
      </header>

      {searchOpen && myUserId && (
        <RoomSearchBar
          userId={myUserId}
          roomId={activeRoomId}
          onJump={jumpToEvent}
          onClose={() => setSearchOpen(false)}
        />
      )}

      {selectedIds.length > 0 && (
        <div className="flex items-center justify-between gap-2 border-b border-[var(--halo-border)] bg-[var(--halo-accent)]/10 px-4 py-2 text-xs">
          <span className="font-semibold">{selectedIds.length} selected</span>
          <div className="flex items-center gap-1.5">
            <Button size="small" variant="accent" onClick={() => setForwardItems(selectedItems)}>
              <Forward className="h-3.5 w-3.5" /> Forward
            </Button>
            {canDeleteSelected && (
              <Button
                size="small"
                variant="danger"
                onClick={() => {
                  if (!window.confirm(`Delete ${selectedIds.length} selected message(s)?`)) return;
                  for (const id of selectedIds) void haloMatrix.redactEvent(activeRoomId, id);
                  setSelectedIds([]);
                }}
              >
                <Trash2 className="h-3.5 w-3.5" /> Delete
              </Button>
            )}
            <Button size="small" variant="ghost" onClick={() => setSelectedIds([])}>Cancel</Button>
          </div>
        </div>
      )}

      {statusToast && (
        <div role="status" className="border-b border-[var(--halo-border)] bg-[var(--halo-accent)]/10 px-4 py-1.5 text-xs text-center">
          {statusToast}
        </div>
      )}

      {activeLiveShare && (
        <div
          role="status"
          className="relative z-10 flex items-center justify-between gap-2 border-b border-[var(--halo-border)] bg-[var(--halo-success)]/12 px-4 py-2 text-xs"
        >
          <span className="inline-flex items-center gap-1.5 font-medium text-[var(--halo-success)]">
            <MapPin className="h-3.5 w-3.5 shrink-0" />
            Sharing live location until {new Date(activeLiveShare.expiresAtMs).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
          </span>
          <Button
            size="small"
            variant="danger"
            onClick={() => void stopLiveLocationShare(activeLiveShare.roomId)}
          >
            Stop sharing
          </Button>
        </div>
      )}

      {(activeTrust.changedIdentities.length > 0 || (activeTrust.needsVerification && timeline.some((item) => item.isUnproven))) && (
        <div className="space-y-2 border-b border-[var(--halo-border)] px-4 py-2">
          <IdentityNotices needsVerification={activeTrust.needsVerification} changed={activeTrust.changedIdentities} />
        </div>
      )}

      <div ref={scrollRef} className="relative z-10 flex-1 overflow-y-auto px-4 py-3">
        {canPaginateOlder && (
          <div className="flex justify-center pb-3">
            <Button size="small" variant="secondary" disabled={isLoadingOlder} onClick={() => void loadOlderMessages()}>
              {isLoadingOlder ? 'Loading history…' : 'Load earlier messages'}
            </Button>
          </div>
        )}

        {timeline.length === 0 ? (
          <div className="py-16 text-center text-xs text-[var(--halo-text-secondary)]">
            No messages in this timeline yet. Say hello or launch a Halo interactive widget!
          </div>
        ) : (
          <div
            style={{
              height: `${virtualizer.getTotalSize()}px`,
              width: '100%',
              position: 'relative',
            }}
          >
            {virtualizer.getVirtualItems().map((vItem) => {
              const group = rowGroups[vItem.index]!;
              if (group.kind === 'photoStack') {
                const first = group.items[0]!;
                return (
                  <div
                    key={`stack-${first.eventId}`}
                    data-index={vItem.index}
                    ref={virtualizer.measureElement}
                    style={{
                      position: 'absolute',
                      top: 0,
                      left: 0,
                      width: '100%',
                      transform: `translateY(${vItem.start}px)`,
                    }}
                    className="pb-2.5"
                  >
                    <div className={cn('flex items-end gap-2', first.isOwn ? 'flex-row-reverse' : 'flex-row')}>
                      {!first.isOwn && (
                        <HaloAvatar name={first.senderName} seed={first.sender} mxcUrl={first.senderAvatarMxc} size="xs" />
                      )}
                      <div className={cn('max-w-[82%] sm:max-w-[70%] flex flex-col', first.isOwn ? 'items-end' : 'items-start')}>
                        {!first.isOwn && (
                          <span className="text-[11px] font-medium text-[var(--halo-text-secondary)] mb-0.5 px-1">
                            {first.senderName}
                          </span>
                        )}
                        <PhotoStackView items={group.items} />
                      </div>
                    </div>
                  </div>
                );
              }
              const item = group.item;
              const isTodo = item.interactive?.kind === 'list';
              const klipyMedia = !item.isRedacted && item.msgtype === 'm.text' ? extractKlipyMediaUrl(item.body) : null;
              const previewUrl =
                linkPreviewsActive && !item.isRedacted && !item.interactive && !item.poll && !klipyMedia && item.msgtype === 'm.text'
                  ? extractPreviewableUrl(item.body)
                  : null;
              const isSelected = selectedIds.includes(item.eventId);

              return (
                <div
                  key={item.eventId}
                  data-index={vItem.index}
                  ref={virtualizer.measureElement}
                  style={{
                    position: 'absolute',
                    top: 0,
                    left: 0,
                    width: '100%',
                    transform: `translateY(${vItem.start}px)`,
                  }}
                  className={cn('pb-2.5', isSelected && 'rounded-xl bg-[var(--halo-accent)]/8')}
                >
                  <div
                    className={cn(
                      'group flex items-end gap-2',
                      item.isOwn ? 'flex-row-reverse' : 'flex-row',
                    )}
                  >
                    {!item.isOwn && (
                      <button
                        type="button"
                        onClick={() => setProfileUser({ userId: item.sender, displayName: item.senderName, avatarMxc: item.senderAvatarMxc })}
                        aria-label={`View profile for ${item.senderName}`}
                        className="shrink-0 rounded-full cursor-pointer"
                      >
                        <HaloAvatar
                          name={item.senderName}
                          seed={item.sender}
                          mxcUrl={item.senderAvatarMxc}
                          size="xs"
                        />
                      </button>
                    )}

                    <div className={cn('max-w-[82%] sm:max-w-[70%] flex flex-col', item.isOwn ? 'items-end' : 'items-start')}>
                      {!item.isOwn && (
                        <button
                          type="button"
                          onClick={() => setProfileUser({ userId: item.sender, displayName: item.senderName, avatarMxc: item.senderAvatarMxc })}
                          className="inline-flex items-center gap-1 text-[11px] font-medium text-[var(--halo-text-secondary)] hover:text-[var(--halo-accent)] mb-0.5 px-1 cursor-pointer"
                        >
                          <span>{item.senderName}</span>
                          {memberStatuses[item.sender] && (
                            <span title="Mood status" aria-label={`Status ${memberStatuses[item.sender]!.emoji}`}>
                              {memberStatuses[item.sender]!.emoji}
                            </span>
                          )}
                        </button>
                      )}

                      {item.threadRoot && <InThread onClick={() => setActiveThreadRootId(item.threadRoot!)} />}

                      {item.replyPreview && (item.isSticker || item.location) && (
                        <ReplyQuote preview={item.replyPreview} className="mb-1" />
                      )}

                      {item.poll ? (
                        <PollCard roomId={activeRoomId} poll={item.poll} myUserId={myUserId} />
                      ) : item.interactive?.kind === 'list' ? (
                        <ListCard roomId={activeRoomId} list={item.interactive.state} myUserId={myUserId} roomMembers={roomMembers} />
                      ) : item.interactive?.kind === 'ledger' ? (
                        <LedgerCard
                          roomId={activeRoomId}
                          ledger={item.interactive.state}
                          myUserId={myUserId}
                          roomMembers={roomMembers}
                        />
                      ) : item.interactive?.kind === 'wheel' ? (
                        <WheelCard roomId={activeRoomId} wheel={item.interactive.state} myUserId={myUserId} />
                      ) : item.interactive?.kind === 'dice' ? (
                        <DiceCard dice={item.interactive.state} />
                      ) : item.interactive?.kind === 'effect' ? (
                        <EffectCard
                          effect={item.interactive.state}
                          sentMs={item.timestamp || undefined}
                          isPlaying={
                            playingEffect?.eventId === item.interactive.state.eventId ||
                            Boolean(playingInlineEffects[item.interactive.state.eventId])
                          }
                          inlineRequest={playingInlineEffects[item.interactive.state.eventId] ?? null}
                          soundEnabled={preferences.effectSound}
                          onAppeared={effectCardAppeared}
                          onToggle={toggleEffect}
                          onInlineFinished={finishEffect}
                        />
                      ) : item.interactive?.kind === 'card' ? (
                        <GiveCardWidget roomId={activeRoomId} card={item.interactive.state} myUserId={myUserId} />
                      ) : item.interactive?.kind === 'coinNotice' ? (
                        <CoinNoticeCard notice={item.interactive.state} ledger={activeCoin?.ledger ?? null} />
                      ) : item.lifeShare ? (
                        <LifeShareCard snapshot={item.lifeShare} superseded={item.lifeShareSuperseded} />
                      ) : item.isSticker && !item.isRedacted ? (
                        <StickerMessage media={item.media} body={item.body} mimetype={item.mediaMimetype} size={item.mediaSize} />
                      ) : item.location ? (
                        <LocationCard location={item.location} sendStatus={item.sendStatus} />
                      ) : (
                        <div
                          className={cn(
                            'rounded-[var(--halo-radius-bubble)] px-3.5 py-2 text-sm leading-relaxed break-words',
                            item.isOwn
                              ? 'bg-[var(--halo-bubble-own)] text-[var(--halo-text-primary)]'
                              : 'bg-[var(--halo-bubble-other)] text-[var(--halo-text-primary)]',
                            item.sendStatus === 'sending' && 'opacity-70 border border-dashed border-[var(--halo-border-strong)]',
                            item.sendStatus === 'failed' && 'border border-[var(--halo-danger)]',
                            item.isRedacted && 'italic text-[var(--halo-text-secondary)]',
                          )}
                        >
                          {item.replyPreview && !item.isSticker && <ReplyQuote preview={item.replyPreview} className="mb-1.5" />}

                          {item.msgtype && ['m.image', 'm.video', 'm.audio', 'm.file'].includes(item.msgtype) && !item.isRedacted ? (
                            <MediaAttachment
                              msgtype={item.msgtype}
                              media={item.media}
                              body={item.body}
                              filename={item.mediaFilename}
                              mimetype={item.mediaMimetype}
                              size={item.mediaSize}
                            />
                          ) : klipyMedia ? (
                            <img
                              src={klipyMedia.url}
                              alt={klipyMedia.kind === 'sticker' ? 'Sticker' : 'GIF'}
                              loading="lazy"
                              className="max-h-56 max-w-[260px] rounded-[var(--halo-radius-medium)] object-contain"
                            />
                          ) : (
                            <FormattedText
                              html={item.formattedBody}
                              body={item.body}
                              onMatrixLink={(target) => {
                                if (target.kind === 'room') {
                                  const existing = rooms.find((r) => r.roomId === target.roomIdOrAlias && r.membership === 'joined');
                                  if (existing) {
                                    void useMatrixStore.getState().selectRoom(existing.roomId);
                                    return;
                                  }
                                }
                                setMatrixLinkTarget(target);
                              }}
                            />
                          )}
                          {previewUrl && <LinkPreviewCard url={previewUrl} ts={item.timestamp} />}
                        </div>
                      )}

                      {item.isUnproven && (
                        <span className="mt-1 flex items-center gap-1 px-1 text-[11px] text-[var(--halo-text-secondary)]">
                          <ShieldAlert className="h-3 w-3 shrink-0" aria-hidden /> {UNPROVEN_TEXT}
                        </span>
                      )}

                      {!isTodo && item.reactions.length > 0 && (
                        <div className="flex flex-wrap gap-1 mt-1">
                          {item.reactions.map((r) => (
                            <button
                              key={r.key}
                              type="button"
                              onClick={() => void toggleReaction(item, r.key)}
                              className={cn(
                                'inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-xs transition-colors cursor-pointer',
                                r.myEventId
                                  ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12'
                                  : 'border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] hover:border-[var(--halo-border-strong)]',
                              )}
                            >
                              <span>{r.key}</span>
                              <span className="text-[11px] tabular-nums">{r.count}</span>
                            </button>
                          ))}
                        </div>
                      )}

                      {item.threadReplies > 0 && <ThreadReplies count={item.threadReplies} onClick={() => setActiveThreadRootId(item.eventId)} />}

                      <div className="flex items-center gap-1.5 mt-0.5 px-1 text-[10px] text-[var(--halo-text-secondary)]">
                        <span>{formatRelativeTime(item.timestamp)}</span>
                        {item.isEdited && <span>· edited</span>}
                        {item.sendStatus === 'sending' && (
                          <HaloPill tone="warning" className="text-[10px] py-0 px-1.5">Sending…</HaloPill>
                        )}
                        {item.sendStatus === 'failed' && (
                          <button
                            type="button"
                            onClick={() => {
                              setDraft(item.body);
                              composerRef.current?.focus();
                            }}
                            className="inline-flex items-center gap-1 cursor-pointer"
                            title="Load message into composer to retry"
                          >
                            <HaloPill tone="danger" className="text-[10px] py-0 px-1.5">Not sent · Retry</HaloPill>
                          </button>
                        )}
                      </div>
                    </div>

                    {!item.isRedacted && (
                      <div className="opacity-0 group-hover:opacity-100 focus-within:opacity-100 transition-opacity flex items-center gap-0.5 self-center">
                        <Button
                          variant="ghost"
                          size="iconSm"
                          onClick={() => setReplyingTo(item)}
                          title="Reply"
                        >
                          <Reply className="h-3.5 w-3.5" />
                        </Button>
                        <Button
                          variant="ghost"
                          size="iconSm"
                          onClick={() => setActiveThreadRootId(item.threadRoot ?? item.eventId)}
                          title={item.threadRoot ? 'Open thread' : 'Reply in thread'}
                          aria-label={item.threadRoot ? 'Open thread' : 'Reply in thread'}
                        >
                          <MessagesSquare className="h-3.5 w-3.5" />
                        </Button>
                        {!isTodo && (
                          <div className="relative group/react">
                            <Button variant="ghost" size="iconSm" title="React">
                              <SmilePlus className="h-3.5 w-3.5" />
                            </Button>
                            <div className="hidden group-hover/react:flex group-focus-within/react:flex absolute bottom-full pb-1 left-1/2 -translate-x-1/2 z-20">
                              <div className="flex halo-glass rounded-full px-1.5 py-1 gap-0.5">
                                {QUICK_REACTIONS.map((emoji) => (
                                  <button
                                    key={emoji}
                                    type="button"
                                    aria-label={`React with ${emoji}`}
                                    onClick={() => void toggleReaction(item, emoji)}
                                    className="h-7 w-7 rounded-full hover:bg-[var(--halo-secondary-bg)] text-sm cursor-pointer"
                                  >
                                    {emoji}
                                  </button>
                                ))}
                              </div>
                            </div>
                          </div>
                        )}
                        {item.isOwn && !item.interactive && !item.poll && !item.isSticker && !item.location && (
                          <Button
                            variant="ghost"
                            size="iconSm"
                            disabled={!item.eventId.startsWith('$')}
                            onClick={() => setEditingItem(item)}
                            title="Edit"
                          >
                            <Edit3 className="h-3.5 w-3.5" />
                          </Button>
                        )}
                        {item.isOwn && (
                          <Button
                            variant="ghost"
                            size="iconSm"
                            aria-label="Delete message"
                            onClick={() => {
                              if (!window.confirm('Delete this message for everyone?')) return;
                              void haloMatrix.redactEvent(activeRoomId, item.eventId);
                            }}
                            title="Delete"
                          >
                            <Trash2 className="h-3.5 w-3.5 text-[var(--halo-danger)]" />
                          </Button>
                        )}
                        <Button variant="ghost" size="iconSm" onClick={() => setForwardItems([item])} title="Forward">
                          <Forward className="h-3.5 w-3.5" />
                        </Button>
                        <Button
                          variant="ghost"
                          size="iconSm"
                          disabled={!item.eventId.startsWith('$')}
                          onClick={() => void handlePin(item.eventId)}
                          title="Pin message"
                        >
                          <Pin className="h-3.5 w-3.5" />
                        </Button>
                        <Button variant="ghost" size="iconSm" onClick={() => void handleRemind(item)} title="Remind me in 1h">
                          <Bell className="h-3.5 w-3.5" />
                        </Button>
                        {item.isSticker && item.media?.kind === 'plain' && sdkClient && (
                          <Button
                            variant="ghost"
                            size="iconSm"
                            onClick={() => {
                              const media = item.media;
                              if (media?.kind !== 'plain') return;
                              void saveMxcStickerToPersonalPack(sdkClient, media.url, item.body, item.mediaMimetype)
                                .then((code) => showToast(`Saved :${code}: to your sticker pack.`))
                                .catch((err) => showToast(err instanceof Error ? err.message : 'Could not save sticker.'));
                            }}
                            title="Save to stickers"
                          >
                            <Plus className="h-3.5 w-3.5" />
                          </Button>
                        )}
                        <Button variant="ghost" size="iconSm" onClick={() => setInfoItem(item)} title="Message info">
                          <Info className="h-3.5 w-3.5" />
                        </Button>
                        {!item.isOwn && (
                          <Button
                            variant="ghost"
                            size="iconSm"
                            onClick={() => setReportTarget({ eventId: item.eventId, sender: item.sender })}
                            title="Report message"
                          >
                            <Flag className="h-3.5 w-3.5" />
                          </Button>
                        )}
                        <Button
                          variant="ghost"
                          size="iconSm"
                          onClick={() => toggleSelected(item.eventId)}
                          title={isSelected ? 'Deselect' : 'Select'}
                        >
                          <CheckSquare className={cn('h-3.5 w-3.5', isSelected && 'text-[var(--halo-accent)]')} />
                        </Button>
                      </div>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {activeRoom.typingUsers.length > 0 && (
        <div className="px-5 pb-1 text-xs text-[var(--halo-text-secondary)]">
          {activeRoom.typingUsers.join(', ')} {activeRoom.typingUsers.length === 1 ? 'is' : 'are'} typing…
        </div>
      )}

      {!canSendInRoom ? (
        <RoomLifecycleBanner roomId={activeRoomId} />
      ) : (
      <div className="relative z-10 border-t border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 pt-2.5 pb-[max(0.625rem,env(safe-area-inset-bottom))]">
        {sendError && (
          <div
            role="alert"
            className="mb-2 flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-1.5 text-xs text-[var(--halo-danger)]"
          >
            <span>{sendError}</span>
            <button type="button" onClick={() => setSendError(null)} aria-label="Dismiss error" className="cursor-pointer">
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        )}
        <OutgoingAttachments roomId={activeRoomId} />
        {pendingFile && (
          <div className="mb-2 flex flex-col gap-2 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] p-2.5 text-xs">
            <div className="flex items-center justify-between gap-2">
              <span className="truncate font-medium">{pendingFile.name}</span>
              <button
                type="button"
                onClick={() => {
                  setPendingFile(null);
                  setPendingCaption('');
                }}
                aria-label="Cancel attachment"
                className="p-0.5 text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
              >
                <X className="h-3.5 w-3.5" />
              </button>
            </div>
            <div className="flex items-center gap-2">
              <input
                type="text"
                value={pendingCaption}
                onChange={(e) => setPendingCaption(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') {
                    e.preventDefault();
                    handleSendPendingFile();
                  }
                }}
                placeholder="Add a caption (optional)…"
                aria-label="Attachment caption"
                className="flex-1 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2.5 py-1.5 text-xs text-[var(--halo-text-primary)] placeholder:text-[var(--halo-text-secondary)] focus:outline-none focus:border-[var(--halo-accent)]"
              />
              <Button variant="accent" size="small" onClick={handleSendPendingFile}>
                Send
              </Button>
            </div>
          </div>
        )}
        {(replyingTo || editingItem) && (
          <div className="mb-2 flex items-center justify-between rounded-lg bg-[var(--halo-bg-primary)] px-3 py-1.5 text-xs border border-[var(--halo-border)]">
            <div className="truncate">
              <span className="font-semibold text-[var(--halo-accent)]">
                {editingItem ? 'Editing message: ' : `Replying to ${replyingTo?.senderName}: `}
              </span>
              <span className="text-[var(--halo-text-secondary)]">
                {(editingItem ?? replyingTo)?.body}
              </span>
            </div>
            <button
              type="button"
              onClick={() => {
                setReplyingTo(null);
                setEditingItem(null);
                if (editingItem) setDraft('');
              }}
              className="p-0.5 text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        )}

        {actionsOpen && (
          <div className="mb-2.5 grid grid-cols-4 sm:grid-cols-10 gap-1.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-2">
            {[
              { id: 'poll', label: 'Poll', icon: BarChart3 },
              { id: 'list', label: 'Todo', icon: CheckSquare },
              { id: 'ledger', label: 'Expense', icon: Receipt },
              { id: 'wheel', label: 'Wheel / Flip', icon: RotateCw },
              { id: 'dice', label: 'Dice', icon: Dices },
              { id: 'effect', label: 'Effect', icon: Sparkles },
              { id: 'card', label: 'Halo Card', icon: Gift },
              { id: 'location', label: 'Location', icon: MapPin },
            ].map(({ id, label, icon: Icon }) => (
              <button
                key={id}
                type="button"
                onClick={() => {
                  setActionsOpen(false);
                  setComposerModal(id as ComposerModalKind);
                }}
                className="flex flex-col items-center justify-center gap-1 rounded-lg py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-secondary-bg)] transition-colors cursor-pointer"
              >
                <Icon className="h-4 w-4 text-[var(--halo-accent)]" />
                <span className="truncate">{label}</span>
              </button>
            ))}
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setArticleOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-lg py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-secondary-bg)] transition-colors cursor-pointer"
            >
              <FileEdit className="h-4 w-4 text-[var(--halo-accent)]" />
              <span className="truncate">Article</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setScheduledOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-lg py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-secondary-bg)] transition-colors cursor-pointer"
            >
              <Clock className="h-4 w-4 text-[var(--halo-accent)]" />
              <span className="truncate">Schedule</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setStickerOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-lg py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-secondary-bg)] transition-colors cursor-pointer"
            >
              <Smile className="h-4 w-4 text-[var(--halo-accent)]" />
              <span className="truncate">Stickers</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setKlipyOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-lg py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-secondary-bg)] transition-colors cursor-pointer"
            >
              <Sparkles className="h-4 w-4 text-[var(--halo-accent)]" />
              <span className="truncate">GIFs</span>
            </button>
          </div>
        )}

        {emojiPickerOpen && (
          <div className="absolute bottom-full left-3 mb-2 z-30">
            <EmojiPickerPopover
              customEmojis={customEmojiItems}
              onSelect={(emoji) => {
                setDraft(`${draft}${emoji}`);
                composerRef.current?.focus();
              }}
              onClose={() => setEmojiPickerOpen(false)}
            />
          </div>
        )}

        {mentionQuery && matchingMentions.length > 0 && (
          <div className="absolute bottom-full left-12 mb-2 z-30 w-64 max-h-52 overflow-y-auto rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] shadow-xl divide-y divide-[var(--halo-border)]">
            {matchingMentions.map((m) => (
              <button
                key={m.userId}
                type="button"
                onClick={() => {
                  const { nextText, nextCaret } = insertMention(draft, mentionQuery.start, mentionPos ?? draft.length, m.userId);
                  setDraft(nextText);
                  setMentionPos(null);
                  requestAnimationFrame(() => {
                    composerRef.current?.focus();
                    composerRef.current?.setSelectionRange(nextCaret, nextCaret);
                  });
                }}
                className="w-full flex items-center justify-between gap-2 px-3 py-2 text-xs text-left hover:bg-[var(--halo-secondary-bg)] cursor-pointer"
              >
                <span className="font-medium truncate">{m.displayName}</span>
                <span className="text-[10px] font-mono text-[var(--halo-text-secondary)] truncate">{m.userId}</span>
              </button>
            ))}
          </div>
        )}

        {recordingVoice ? (
          <VoiceRecorderBar onSend={handleVoiceSend} onCancel={() => setRecordingVoice(false)} />
        ) : (
        <div className="flex items-end gap-2">
          <Button
            variant={actionsOpen ? 'accent' : 'secondary'}
            size="icon"
            onClick={() => setActionsOpen((o) => !o)}
            title="Halo Interactive Actions"
            aria-label="Halo Interactive Actions"
          >
            <Plus className={cn('h-4 w-4 transition-transform', actionsOpen && 'rotate-45')} />
          </Button>

          <Button
            variant="ghost"
            size="icon"
            onClick={() => fileInputRef.current?.click()}
            title="Attach media or file"
            aria-label="Attach media or file"
          >
            <Paperclip className="h-4 w-4" />
          </Button>
          <input ref={fileInputRef} type="file" className="hidden" onChange={handleFileUpload} />

          <Button
            variant="ghost"
            size="icon"
            onClick={() => setEmojiPickerOpen((o) => !o)}
            title="Insert emoji"
            aria-label="Insert emoji"
          >
            <Smile className="h-4 w-4" />
          </Button>

          <textarea
            ref={composerRef}
            rows={1}
            value={draft}
            onChange={(e) => {
              setDraft(e.target.value);
              setMentionPos(e.target.selectionStart);
              notifyTyping();
            }}
            onClick={(e) => setMentionPos(e.currentTarget.selectionStart)}
            onPaste={handlePaste}
            onKeyDown={handleKeyDown}
            placeholder={`Message ${activeRoom.name}…`}
            className="flex-1 max-h-32 min-h-[38px] resize-none rounded-2xl border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-3.5 py-2 text-sm text-[var(--halo-text-primary)] placeholder:text-[var(--halo-text-secondary)] focus:outline-none focus:border-[var(--halo-accent)]"
          />

          {draft.trim() ? (
            <Button
              variant="accent"
              size="icon"
              disabled={sending}
              onClick={() => void handleSend()}
              title="Send message"
              aria-label="Send message"
            >
              <Send className="h-4 w-4" />
            </Button>
          ) : (
            <Button
              variant="secondary"
              size="icon"
              onClick={() => setRecordingVoice(true)}
              title="Record voice message"
              aria-label="Record voice message"
            >
              <Mic className="h-4 w-4" />
            </Button>
          )}
        </div>
        )}
      </div>
      )}

      <HaloComposerModals
        roomId={activeRoomId}
        myUserId={myUserId}
        roomMembers={roomMembers}
        activeModal={composerModal}
        onClose={() => setComposerModal(null)}
      />

      <CoinDrawer
        open={coinOpen}
        onOpenChange={setCoinOpen}
        roomId={activeRoomId}
        isEncrypted={activeRoom.isEncrypted}
        coin={activeCoin}
        roomMembers={roomMembers}
        onUpdated={refreshActiveTimeline}
      />

      <BadgesDrawer
        open={badgesOpen}
        onOpenChange={setBadgesOpen}
        roomId={activeRoomId}
        badges={activeBadges}
        roomMembers={roomMembers}
        onUpdated={refreshActiveTimeline}
      />
      <RoomDetailsDrawer open={detailsOpen} onOpenChange={setDetailsOpen} roomId={activeRoomId} />

      <ArticleComposerModal
        open={articleOpen}
        onOpenChange={setArticleOpen}
        onSend={async (markdown) => {
          await haloMatrix.sendTextMessage(activeRoomId, markdown, { replyToEventId: replyingTo?.eventId });
          setReplyingTo(null);
        }}
      />
      <ScheduledSendModal
        open={scheduledOpen}
        onOpenChange={setScheduledOpen}
        roomId={activeRoomId}
        draft={draft}
        replyToEventId={replyingTo?.eventId}
        onScheduled={() => {
          setDraft('');
          setReplyingTo(null);
          showToast('Message scheduled.');
        }}
      />
      <PinnedMessagesModal
        open={pinsOpen}
        onOpenChange={setPinsOpen}
        roomPins={pins.roomPins}
        personalPins={pins.personalPins}
        timeline={timeline}
        onJump={jumpToEvent}
        onUnpin={async (eventId) => {
          if (!sdkClient) return;
          await unpinEvent(sdkClient, activeRoomId, eventId);
          setPinsVersion((v) => v + 1);
        }}
      />
      <RoomDashboardModal
        open={dashboardOpen}
        onOpenChange={setDashboardOpen}
        snapshot={dashboardSnapshot}
        onOpenBadges={() => setBadgesOpen(true)}
        onJump={jumpToEvent}
      />
      <MessageInfoModal
        open={infoItem !== null}
        onOpenChange={(openNow) => {
          if (!openNow) setInfoItem(null);
        }}
        roomId={activeRoomId}
        item={infoItem}
        isPinned={infoItem ? pins.merged.includes(infoItem.eventId) : false}
      />
      <ReportModal
        open={reportTarget !== null}
        onOpenChange={(openNow) => {
          if (!openNow) setReportTarget(null);
        }}
        roomId={activeRoomId}
        eventId={reportTarget?.eventId}
        targetUserId={reportTarget?.sender}
      />
      <ForwardModal
        open={forwardItems !== null}
        onOpenChange={(openNow) => {
          if (!openNow) setForwardItems(null);
        }}
        sourceIsEncrypted={activeRoom.isEncrypted}
        items={forwardItems ?? []}
        onDone={() => setSelectedIds([])}
      />
      <MatrixLinkModal target={matrixLinkTarget} onClose={() => setMatrixLinkTarget(null)} />
      <StickerPanelModal open={stickerOpen} onOpenChange={setStickerOpen} roomId={activeRoomId} />
      <KlipyPanelModal open={klipyOpen} onOpenChange={setKlipyOpen} roomId={activeRoomId} />
      {profileUser && (
        <UserProfileModal
          open
          onOpenChange={(isOpen) => {
            if (!isOpen) setProfileUser(null);
          }}
          userId={profileUser.userId}
          displayName={profileUser.displayName}
          avatarMxc={profileUser.avatarMxc}
        />
      )}
    </section>
    {activeThreadRootId && (
      <ThreadPanel
        key={`${activeRoomId}:${activeThreadRootId}`}
        roomId={activeRoomId}
        rootEventId={activeThreadRootId}
        timeline={timeline}
        sendOnEnter={preferences.sendOnEnter}
        onClose={() => setActiveThreadRootId(null)}
      />
    )}
    </div>
  );
}
