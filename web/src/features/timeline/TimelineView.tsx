import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type ChangeEvent, type ClipboardEvent, type CSSProperties, type DragEvent, type KeyboardEvent } from 'react';
import { useVirtualizer } from '@tanstack/react-virtual';
import {
  BarChart3,
  CheckSquare,
  ChevronLeft,
  Clock,
  Dices,
  FileEdit,
  Forward,
  Gift,
  MapPin,
  Mic,
  PanelLeft,
  Paperclip,
  Plus,
  Receipt,
  RotateCw,
  Send,
  ShieldAlert,
  Smile,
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
import { RoomInfoCard } from '@/features/rooms/RoomInfoCard';
import { IdentityNotices } from '@/features/identity/IdentityNotices';
import { resolveBubbleTheme, type BackdropKind } from '@/domain/appearance';
import { richHtmlToMarkdown } from '@/domain/outgoingRichText';
import { UNPROVEN_TEXT } from '@/domain/origin';
import { canDeleteSelection, MESSAGE_SELECTION_LIMIT } from '@/domain/forwarding';
import { extractKlipyMediaUrl } from '@/domain/klipy';
import { extractPreviewableUrl, shouldFetchLinkPreview } from '@/domain/linkPreview';
import type { MatrixLinkTarget } from '@/domain/matrixLink';
import { filterMentionCandidates, findMentionQuery, insertMention } from '@/domain/mentions';
import { clockTime, dayAbove } from '@/domain/messageDay';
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
import { MessageActions } from './MessageActions';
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
import { avatarColorFor, cn } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import type { TimelineItem } from '@/matrix/timeline';
import { useMatrixStore } from '@/stores/matrixStore';
import { useOutgoingAttachments } from '@/stores/outgoingAttachments';

const FLOATING_BUTTON =
  'halo-panel pointer-events-auto flex h-[46px] w-[46px] cursor-pointer items-center justify-center rounded-full text-[var(--halo-text-primary)]';
/** Text on the page itself needs a surface of its own once a picture is behind it. */
const OVER_PICTURE = 'rounded-full bg-[var(--halo-paper-over)] px-2 py-0.5';
/** A day's name floats over the picture: frosted on a scene, smoked on the rest. */
const DAY_SURFACE: Record<BackdropKind, string> = {
  plain: 'text-[var(--halo-text-secondary)]',
  scene: 'rounded-full bg-[var(--halo-bg-primary)]/72 px-3 py-1 text-[var(--halo-text-secondary)]',
  graphic: 'rounded-full bg-black/60 px-3 py-1 text-white',
  photo: 'rounded-full bg-black/60 px-3 py-1 text-white',
};
/** How far back a jump looks by itself: 40 events a page, so a very old result can't load a whole history. */
const MAX_JUMP_PAGES = 10;
/** Still counts as reading the newest message. */
const NEAR_BOTTOM_PX = 120;

interface TimelineViewProps {
  /** What is drawn behind the messages. */
  backdrop: BackdropKind;
  sidebarHidden: boolean;
  onShowSidebar: () => void;
  onBackMobile: () => void;
}

export function TimelineView({ backdrop, sidebarHidden, onShowSidebar, onBackMobile }: TimelineViewProps) {
  const overPicture = backdrop !== 'plain';
  // Plain secondary text is readable on every scene (`backdropCatalogue.test.ts`), on a wallpaper or a photo it isn't.
  const captionSurface = backdrop === 'graphic' || backdrop === 'photo' ? OVER_PICTURE : undefined;
  const { session, preferences, resolvedTheme } = useAuthStore();
  const {
    rooms,
    activeRoomId,
    timeline,
    activeCoin,
    activeTrust,
    activeBadges,
    isTimelineRead,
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
    jumpTarget,
    clearJumpTarget,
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
  const [infoOpen, setInfoOpen] = useState(false);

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
  const [memberStatuses, setMemberStatuses] = useState<Record<string, UserMoodStatus>>({});
  const [liveShareTick, setLiveShareTick] = useState(0);

  useEffect(() => subscribeActiveLiveShares(() => setLiveShareTick((v) => v + 1)), []);
  const activeLiveShare: ActiveLiveShare | null = useMemo(() => {
    void liveShareTick;
    return activeRoomId ? getActiveLiveShare(activeRoomId) : null;
  }, [activeRoomId, liveShareTick]);

  const scrollRef = useRef<HTMLDivElement>(null);
  const atNewestRef = useRef(true);
  const composerRef = useRef<HTMLTextAreaElement>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const typingTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const activeRoom = rooms.find((r) => r.roomId === activeRoomId);
  const myUserId = session?.userId ?? '';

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
    // By message: by place, one chat's row heights would be used for the next chat's rows.
    getItemKey: (index) => {
      const group = rowGroups[index]!;
      return group.kind === 'single' ? group.item.rowKey : `stack-${group.items[0]!.rowKey}`;
    },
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

  const showToast = useCallback((msg: string, ms = 2500) => {
    setStatusToast(msg);
    window.setTimeout(() => setStatusToast((cur) => (cur === msg ? null : cur)), ms);
  }, []);

  const jumpToEvent = useCallback(
    (eventId: string) => {
      const idx = rowGroups.findIndex((g) =>
        g.kind === 'single' ? g.item.eventId === eventId : g.items.some((i) => i.eventId === eventId),
      );
      if (idx < 0) return false;
      atNewestRef.current = false;
      virtualizer.scrollToIndex(idx, { align: 'center' });
      return true;
    },
    [rowGroups, virtualizer],
  );

  // Before the effect that follows the newest message, which reads this.
  useLayoutEffect(() => {
    atNewestRef.current = true;
  }, [activeRoomId]);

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

  // Row heights are only known once drawn, so the end moves several times while a chat opens: follow it until the
  // person scrolls away.
  const timelineHeight = virtualizer.getTotalSize();
  useLayoutEffect(() => {
    const el = scrollRef.current;
    if (el && atNewestRef.current) el.scrollTop = el.scrollHeight;
  }, [timelineHeight, activeRoomId]);

  const hasActiveRoom = activeRoom !== undefined;
  useEffect(() => {
    const el = scrollRef.current;
    if (!el || typeof ResizeObserver === 'undefined') return;
    // A composer that grows takes its room from the messages above it.
    const observer = new ResizeObserver(() => {
      if (atNewestRef.current) el.scrollTop = el.scrollHeight;
    });
    observer.observe(el);
    return () => observer.disconnect();
  }, [hasActiveRoom]);

  const jumpPagesRef = useRef<{ target: typeof jumpTarget; pages: number }>({ target: null, pages: 0 });
  useEffect(() => {
    if (!jumpTarget || jumpTarget.roomId !== activeRoomId || timeline.length === 0 || isLoadingOlder) return;
    if (jumpPagesRef.current.target !== jumpTarget) jumpPagesRef.current = { target: jumpTarget, pages: 0 };
    const search = jumpPagesRef.current;
    if (jumpToEvent(jumpTarget.eventId)) {
      clearJumpTarget();
      if (search.pages > 0) setStatusToast(null);
      return;
    }
    if (canPaginateOlder && search.pages < MAX_JUMP_PAGES) {
      search.pages += 1;
      showToast('Finding that message…', 20_000);
      loadOlderMessages().catch(() => {
        // Another chat or message may have been opened meanwhile.
        if (useMatrixStore.getState().jumpTarget !== jumpTarget) return;
        clearJumpTarget();
        showToast('Earlier messages couldn’t be loaded.', 6000);
      });
      return;
    }
    clearJumpTarget();
    showToast(
      canPaginateOlder
        ? 'That message is further back. Load earlier messages to reach it.'
        : 'That message couldn’t be found in this chat.',
      6000,
    );
  }, [jumpTarget, activeRoomId, timeline.length, isLoadingOlder, canPaginateOlder, jumpToEvent, clearJumpTarget, loadOlderMessages, showToast]);

  if (!activeRoom || !activeRoomId) {
    return (
      <div className="relative flex h-full flex-col items-center justify-center px-6 text-center">
        {sidebarHidden && (
          <button type="button" onClick={onShowSidebar} aria-label="Show sidebar" title="Show sidebar" className={cn(FLOATING_BUTTON, 'absolute top-3.5 left-3.5')}>
            <PanelLeft className="h-5 w-5" />
          </button>
        )}
        <img src="/halo-mark.svg" alt="Halo" className="h-14 w-14 mb-4" />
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
    if (item.interactive?.kind === 'list' || item.isRedacted) return;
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

  function saveSticker(item: TimelineItem) {
    if (!sdkClient || item.media?.kind !== 'plain') return;
    void saveMxcStickerToPersonalPack(sdkClient, item.media.url, item.body, item.mediaMimetype)
      .then((code) => showToast(`Saved :${code}: to your sticker pack.`))
      .catch((err) => showToast(err instanceof Error ? err.message : 'Could not save sticker.'));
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
  const timelineStyle = {
    '--halo-bubble-own': isDark ? bubbleTheme.ownDark : bubbleTheme.ownLight,
    '--halo-bubble-other': isDark ? bubbleTheme.otherDark : bubbleTheme.otherLight,
  } as CSSProperties;
  const solidOwn = bubbleTheme.solid === true;
  const cardOpen = infoOpen || activeThreadRootId !== null;
  const needsTrustNotice =
    activeTrust.changedIdentities.length > 0 || (activeTrust.needsVerification && timeline.some((item) => item.isUnproven));
  const hasNotices = searchOpen || selectedIds.length > 0 || statusToast !== null || activeLiveShare !== null || needsTrustNotice;

  return (
    <section
      aria-label={activeRoom.name}
      className="@container relative flex h-full min-w-0 flex-col"
      style={timelineStyle}
      onDragOver={handleDragOver}
      onDragLeave={handleDragLeave}
      onDrop={handleDrop}
    >
      {dragActive && (
        <div className="pointer-events-none absolute inset-0 z-40 flex items-center justify-center bg-[var(--halo-accent)]/15 backdrop-blur-xs">
          <div className="rounded-2xl border-2 border-dashed border-[var(--halo-accent)] bg-[var(--halo-bg-elevated)] px-6 py-4 text-sm font-semibold">
            Drop files to attach to {activeRoom.name}
          </div>
        </div>
      )}
      <header className="pointer-events-none absolute inset-x-0 top-0 z-20 flex justify-between px-3.5 pt-3.5">
        <h2 className="sr-only">{activeRoom.name}</h2>
        <div className="flex gap-2">
          <button
            type="button"
            onClick={() => {
              setInfoOpen(false);
              onBackMobile();
            }}
            aria-label="Back to chats"
            className={cn(FLOATING_BUTTON, 'md:hidden')}
          >
            <ChevronLeft className="h-5 w-5" />
          </button>
          {sidebarHidden && (
            <button type="button" onClick={onShowSidebar} aria-label="Show sidebar" title="Show sidebar" className={cn(FLOATING_BUTTON, 'hidden md:flex')}>
              <PanelLeft className="h-5 w-5" />
            </button>
          )}
        </div>
        <button
          type="button"
          onClick={() => {
            setInfoOpen(activeThreadRootId !== null || !infoOpen);
            setActiveThreadRootId(null);
          }}
          aria-expanded={infoOpen && activeThreadRootId === null}
          aria-label={dashboardSnapshot.needsMe ? 'Chat info, something needs you' : 'Chat info'}
          title={`${activeRoom.name}: chat info`}
          className={cn(FLOATING_BUTTON, 'relative')}
        >
          <HaloAvatar name={activeRoom.name} seed={activeRoom.roomId} mxcUrl={activeRoom.avatarMxc} size="sm" className="h-9 w-9" />
          {dashboardSnapshot.needsMe && (
            <span className="absolute top-0 right-0 h-3 w-3 rounded-full border-2 border-[var(--halo-bg-primary)] bg-[var(--halo-warning)]" />
          )}
        </button>
      </header>

      {/* The messages step aside for an open card while at least 420px stay theirs; on less, the card covers them. */}
      <div className={cn('flex min-h-0 flex-1 flex-col', cardOpen && '@min-[788px]:pr-[354px]')}>
      {hasNotices && (
      <div className="relative z-10 shrink-0 space-y-2 px-3.5 pt-[70px]">
      {searchOpen && myUserId && (
        <RoomSearchBar
          userId={myUserId}
          roomId={activeRoomId}
          onJump={jumpToEvent}
          onClose={() => setSearchOpen(false)}
        />
      )}

      {selectedIds.length > 0 && (
        <div className="halo-panel flex items-center justify-between gap-2 rounded-3xl px-4 py-2 text-xs">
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
        <div role="status" className="halo-panel mx-auto w-fit rounded-3xl px-4 py-2 text-center text-xs">
          {statusToast}
        </div>
      )}

      {activeLiveShare && (
        <div
          role="status"
          className="halo-panel flex items-center justify-between gap-2 rounded-3xl px-4 py-2 text-xs"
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

      {needsTrustNotice && (
        <div className="halo-panel space-y-2 rounded-3xl px-4 py-2">
          <IdentityNotices needsVerification={activeTrust.needsVerification} changed={activeTrust.changedIdentities} />
        </div>
      )}
      </div>
      )}

      <div
        ref={scrollRef}
        data-testid="messages"
        onScroll={(e) => {
          const el = e.currentTarget;
          atNewestRef.current = el.scrollHeight - el.scrollTop - el.clientHeight < NEAR_BOTTOM_PX;
        }}
        className={cn('min-h-0 flex-1 overflow-x-hidden overflow-y-auto px-4 pb-4 md:px-7', hasNotices ? 'pt-4' : 'pt-[70px]')}
      >
        {canPaginateOlder && (
          <div className="flex justify-center pb-3">
            <Button size="small" variant="secondary" className={cn(overPicture && 'bg-[var(--halo-paper-over)]')} disabled={isLoadingOlder} onClick={() => void loadOlderMessages()}>
              {isLoadingOlder ? 'Loading history…' : 'Load earlier messages'}
            </Button>
          </div>
        )}

        {timeline.length === 0 ? (
          <div className="py-16 text-center text-xs text-[var(--halo-text-secondary)]">
            {isTimelineRead ? 'No messages in this timeline yet. Say hello or launch a Halo interactive widget!' : 'Opening chat…'}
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
              const before = vItem.index > 0 ? rowGroups[vItem.index - 1]! : null;
              const day = dayAbove(
                (group.kind === 'single' ? group.item : group.items[0]!).timestamp,
                before ? (before.kind === 'single' ? before.item : before.items.at(-1)!).timestamp : null,
              );
              const dayLine = day && (
                <div className="flex justify-center pt-1 pb-4">
                  <span className={cn('text-[13px] font-semibold', DAY_SURFACE[backdrop])}>{day}</span>
                </div>
              );
              if (group.kind === 'photoStack') {
                const first = group.items[0]!;
                return (
                  <div
                    key={`stack-${first.rowKey}`}
                    data-index={vItem.index}
                    ref={virtualizer.measureElement}
                    style={{
                      position: 'absolute',
                      top: 0,
                      left: 0,
                      width: '100%',
                      transform: `translateY(${vItem.start}px)`,
                    }}
                    className="pb-4.5"
                  >
                    {dayLine}
                    <div className={cn('flex items-start gap-3', first.isOwn ? 'flex-row-reverse' : 'flex-row')}>
                      {!first.isOwn && (
                        <HaloAvatar name={first.senderName} seed={first.sender} mxcUrl={first.senderAvatarMxc} size="sm" className="h-9 w-9" />
                      )}
                      <div className={cn('max-w-[82%] sm:max-w-[70%] flex flex-col', first.isOwn ? 'items-end' : 'items-start')}>
                        {!first.isOwn && (
                          <span className={cn('mb-1 text-[13px] leading-[18px] font-semibold text-[var(--halo-text-secondary)]', captionSurface)}>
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
              // Everything that isn't a card, a sticker or a place: what a bubble holds.
              const isPlain =
                !item.poll && !item.interactive && !item.lifeShare && !item.location && (!item.isSticker || item.isRedacted);
              // A picture without words stands on the page by itself.
              const isBarePicture =
                isPlain &&
                !item.isRedacted &&
                (klipyMedia !== null ||
                  ((item.msgtype === 'm.image' || item.msgtype === 'm.video') &&
                    !item.replyPreview &&
                    (!item.mediaFilename || item.mediaFilename === item.body)));
              const inBubble = isPlain && !isBarePicture && (item.isOwn || overPicture);
              const tint = avatarColorFor(item.sender);
              const previewUrl =
                linkPreviewsActive && !item.isRedacted && !item.interactive && !item.poll && !klipyMedia && item.msgtype === 'm.text'
                  ? extractPreviewableUrl(item.body)
                  : null;
              const isSelected = selectedIds.includes(item.eventId);

              return (
                <div
                  key={item.rowKey}
                  data-index={vItem.index}
                  ref={virtualizer.measureElement}
                  style={{
                    position: 'absolute',
                    top: 0,
                    left: 0,
                    width: '100%',
                    transform: `translateY(${vItem.start}px)`,
                  }}
                  className={cn('pb-4.5', isSelected && 'rounded-2xl bg-[var(--halo-accent)]/10')}
                >
                  {dayLine}
                  <div
                    className={cn(
                      'flex items-start gap-3',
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
                          size="sm"
                          className="h-9 w-9"
                        />
                      </button>
                    )}

                    <div
                      // Focusable by a tap, which is what shows the actions where there is no pointer to hover with.
                      tabIndex={-1}
                      className={cn(
                        'group relative flex min-w-0 max-w-[85%] flex-col outline-none sm:max-w-[540px]',
                        item.isOwn ? 'items-end' : 'items-start',
                        item.interactive || item.poll ? 'w-full' : '',
                      )}
                    >
                      {!item.isRedacted && (
                        <MessageActions
                          item={item}
                          selected={isSelected}
                          onReact={(emoji) => void toggleReaction(item, emoji)}
                          onReply={() => setReplyingTo(item)}
                          onThread={() => setActiveThreadRootId(item.threadRoot ?? item.eventId)}
                          onEdit={() => setEditingItem(item)}
                          onDelete={() => {
                            if (!window.confirm('Delete this message for everyone?')) return;
                            void haloMatrix.redactEvent(activeRoomId, item.eventId);
                          }}
                          onForward={() => setForwardItems([item])}
                          onPin={() => void handlePin(item.eventId)}
                          onRemind={() => void handleRemind(item)}
                          onInfo={() => setInfoItem(item)}
                          onReport={() => setReportTarget({ eventId: item.eventId, sender: item.sender })}
                          onToggleSelected={() => toggleSelected(item.eventId)}
                          onSaveSticker={item.isSticker && item.media?.kind === 'plain' && sdkClient ? () => saveSticker(item) : undefined}
                        />
                      )}
                      {!item.isOwn && (
                        <button
                          type="button"
                          onClick={() => setProfileUser({ userId: item.sender, displayName: item.senderName, avatarMxc: item.senderAvatarMxc })}
                          style={{ '--avatar-light': tint.light, '--avatar-dark': tint.dark } as CSSProperties}
                          className={cn(
                            'halo-name-ink inline-flex cursor-pointer items-center gap-1 text-[13px] leading-[18px] font-semibold hover:underline',
                            !isPlain && 'mb-1',
                            overPicture && cn(OVER_PICTURE, 'mb-1'),
                          )}
                        >
                          <span>{item.senderName}</span>
                          {memberStatuses[item.sender] && (
                            <span title="Mood status" aria-label={`Status ${memberStatuses[item.sender]!.emoji}`}>
                              {memberStatuses[item.sender]!.emoji}
                            </span>
                          )}
                        </button>
                      )}

                      {item.threadRoot && <InThread className={cn(overPicture && OVER_PICTURE)} onClick={() => setActiveThreadRootId(item.threadRoot!)} />}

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
                            'max-w-full text-base leading-[23px] break-words text-[var(--halo-text-primary)]',
                            inBubble && 'rounded-[21px] px-4 py-2.5',
                            inBubble && overPicture && 'shadow-[0_0_0_0.5px_var(--halo-border),0_1.5px_3.5px_rgba(0,0,0,0.08)]',
                            inBubble && (item.isOwn && !item.isRedacted ? 'halo-own-bubble' : 'bg-[var(--halo-bubble-other)]'),
                            item.isOwn && item.isRedacted && 'border border-[var(--halo-border)]',
                            item.sendStatus === 'sending' && 'opacity-70 border border-dashed border-[var(--halo-border-strong)]',
                            item.sendStatus === 'failed' && 'border border-[var(--halo-danger)]',
                            item.isRedacted && 'italic text-[var(--halo-text-secondary)]',
                          )}
                          data-solid={solidOwn}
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
                          {!isBarePicture && (
                            <MessageTime
                              item={item}
                              className="ml-2 [a+&]:mt-1 [a+&]:ml-0 [a+&]:block [a+&]:text-right [div+&]:mt-1 [div+&]:ml-0 [div+&]:block [div+&]:text-right"
                            />
                          )}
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

                      {item.threadReplies > 0 && <ThreadReplies className={cn(overPicture && OVER_PICTURE)} count={item.threadReplies} onClick={() => setActiveThreadRootId(item.eventId)} />}

                      <div
                        className={cn(
                          'mt-1 flex items-center gap-1.5 text-[var(--halo-text-secondary)] empty:hidden',
                          captionSurface,
                        )}
                      >
                        {(!isPlain || isBarePicture) && <MessageTime item={item} />}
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

                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {activeRoom.typingUsers.length > 0 && (
        <div className={cn('mx-5 mb-1 w-fit shrink-0 text-[13px] text-[var(--halo-text-secondary)] md:mx-8', captionSurface)}>
          {activeRoom.typingUsers.join(', ')} {activeRoom.typingUsers.length === 1 ? 'is' : 'are'} typing…
        </div>
      )}

      </div>

      {!canSendInRoom ? (
        <div className="relative z-10 shrink-0 px-3.5 pb-[max(0.875rem,env(safe-area-inset-bottom))]">
          <div className="halo-panel overflow-hidden rounded-[26px]"><RoomLifecycleBanner roomId={activeRoomId} /></div>
        </div>
      ) : (
      <div className="relative z-10 shrink-0 px-3.5 pb-[max(0.875rem,env(safe-area-inset-bottom))]">
        {sendError && (
          <div
            role="alert"
            className="mb-2 flex items-center justify-between gap-2 halo-panel rounded-2xl px-3.5 py-2 text-xs text-[var(--halo-danger)]"
          >
            <span>{sendError}</span>
            <button type="button" onClick={() => setSendError(null)} aria-label="Dismiss error" className="cursor-pointer">
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        )}
        <OutgoingAttachments roomId={activeRoomId} />
        {pendingFile && (
          <div className="halo-panel mb-2 flex flex-col gap-2 rounded-2xl p-3 text-xs">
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
          <div className="halo-panel mb-2 flex items-center justify-between gap-2 rounded-2xl px-4 py-2 text-[13px]">
            <div className="truncate">
              <span className="font-semibold text-[var(--halo-paper-ink)]">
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
              aria-label={editingItem ? 'Cancel editing' : 'Cancel reply'}
              className="p-0.5 text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        )}

        {actionsOpen && (
          <div className="halo-panel mb-2 grid max-w-[560px] grid-cols-4 gap-1 rounded-[26px] p-2.5 sm:grid-cols-7">
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                fileInputRef.current?.click();
              }}
              aria-label="Attach media or file"
              className="flex flex-col items-center justify-center gap-1 rounded-2xl py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-paper-card)] transition-colors cursor-pointer"
            >
              <Paperclip className="h-5 w-5 text-[var(--halo-paper-ink)]" />
              <span className="truncate">File</span>
            </button>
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
                className="flex flex-col items-center justify-center gap-1 rounded-2xl py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-paper-card)] transition-colors cursor-pointer"
              >
                <Icon className="h-5 w-5 text-[var(--halo-paper-ink)]" />
                <span className="truncate">{label}</span>
              </button>
            ))}
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setArticleOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-2xl py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-paper-card)] transition-colors cursor-pointer"
            >
              <FileEdit className="h-5 w-5 text-[var(--halo-paper-ink)]" />
              <span className="truncate">Article</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setScheduledOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-2xl py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-paper-card)] transition-colors cursor-pointer"
            >
              <Clock className="h-5 w-5 text-[var(--halo-paper-ink)]" />
              <span className="truncate">Schedule</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setStickerOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-2xl py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-paper-card)] transition-colors cursor-pointer"
            >
              <Smile className="h-5 w-5 text-[var(--halo-paper-ink)]" />
              <span className="truncate">Stickers</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setActionsOpen(false);
                setKlipyOpen(true);
              }}
              className="flex flex-col items-center justify-center gap-1 rounded-2xl py-2 px-1 text-[11px] font-medium hover:bg-[var(--halo-paper-card)] transition-colors cursor-pointer"
            >
              <Sparkles className="h-5 w-5 text-[var(--halo-paper-ink)]" />
              <span className="truncate">GIFs</span>
            </button>
          </div>
        )}

        {emojiPickerOpen && (
          <div className="absolute right-3.5 bottom-full z-30 mb-2">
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
          <div className="halo-panel rounded-[26px] px-2 py-1.5">
            <VoiceRecorderBar onSend={handleVoiceSend} onCancel={() => setRecordingVoice(false)} />
          </div>
        ) : (
        <div className="halo-panel flex min-h-[52px] items-end gap-0.5 rounded-[26px] p-[3px]">
          <Button
            variant="ghost"
            size="iconLg"
            onClick={() => setActionsOpen((o) => !o)}
            aria-expanded={actionsOpen}
            title="Halo Interactive Actions"
            aria-label="Attach or create"
          >
            <Plus className={cn('h-5 w-5 transition-transform motion-reduce:transition-none', actionsOpen && 'rotate-45')} />
          </Button>
          <input ref={fileInputRef} type="file" className="hidden" onChange={handleFileUpload} />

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
            placeholder="Message"
            aria-label={`Message ${activeRoom.name}`}
            className="max-h-32 min-h-11 min-w-0 flex-1 resize-none bg-transparent px-1.5 py-2.5 text-base leading-6 text-[var(--halo-text-primary)] placeholder:text-[var(--halo-text-secondary)] focus:outline-none"
          />

          <Button
            variant="ghost"
            size="iconLg"
            onClick={() => setEmojiPickerOpen((o) => !o)}
            title="Insert emoji"
            aria-label="Insert emoji"
          >
            <Smile className="h-5 w-5" />
          </Button>

          {draft.trim() ? (
            <Button
              variant="accent"
              size="iconLg"
              disabled={sending}
              onClick={() => void handleSend()}
              title="Send message"
              aria-label="Send message"
              className="bg-[var(--halo-paper-own)] text-white"
            >
              <Send className="h-5 w-5" />
            </Button>
          ) : (
            <Button
              variant="ghost"
              size="iconLg"
              onClick={() => setRecordingVoice(true)}
              title="Record voice message"
              aria-label="Record voice message"
            >
              <Mic className="h-5 w-5" />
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

      {activeThreadRootId ? (
        <ThreadPanel
          key={`${activeRoomId}:${activeThreadRootId}`}
          roomId={activeRoomId}
          rootEventId={activeThreadRootId}
          timeline={timeline}
          sendOnEnter={preferences.sendOnEnter}
          solidOwn={solidOwn}
          onClose={() => setActiveThreadRootId(null)}
        />
      ) : (
        infoOpen && (
          <RoomInfoCard
            key={activeRoomId}
            roomId={activeRoomId}
            pinnedCount={pins.merged.length}
            hasDashboard={hasDashboardItems || dashboardSnapshot.needsMe}
            needsMe={dashboardSnapshot.needsMe}
            onClose={() => setInfoOpen(false)}
            onSearch={() => {
              // On a narrow window the card would cover the search field.
              setInfoOpen(false);
              setSearchOpen(true);
            }}
            onOpenThread={setActiveThreadRootId}
            onOpenPins={() => setPinsOpen(true)}
            onOpenDashboard={() => setDashboardOpen(true)}
            onOpenCoin={() => setCoinOpen(true)}
            onOpenBadges={() => setBadgesOpen(true)}
          />
        )
      )}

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
  );
}

function MessageTime({ item, className }: { item: TimelineItem; className?: string }) {
  return (
    <span className={cn('text-xs whitespace-nowrap not-italic text-[var(--halo-text-secondary)]', className)}>
      {clockTime(item.timestamp)}
      {item.isEdited && ' · edited'}
    </span>
  );
}
