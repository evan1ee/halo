import { useEffect, useRef, useState, type ChangeEvent, type KeyboardEvent } from 'react';
import { useVirtualizer } from '@tanstack/react-virtual';
import {
  ArrowLeft,
  Award,
  BarChart3,
  CheckSquare,
  Coins,
  Dices,
  Edit3,
  Gift,
  Info,
  Lock,
  MapPin,
  MessagesSquare,
  Paperclip,
  Plus,
  Receipt,
  Reply,
  RotateCw,
  Send,
  ShieldAlert,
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
import { richHtmlToMarkdown } from '@/domain/outgoingRichText';
import { UNPROVEN_TEXT } from '@/domain/origin';
import { FormattedText } from './FormattedText';
import { LocationCard } from './LocationCard';
import { MediaAttachment } from './MediaAttachment';
import { OutgoingAttachments } from './OutgoingAttachments';
import { ReplyQuote } from './ReplyQuote';
import { StickerMessage } from './StickerMessage';
import { InThread, ThreadReplies } from './ThreadMarkers';
import { ThreadPanel } from './ThreadPanel';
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
  const { session, preferences } = useAuthStore();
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
  const setDraft = (next: string) => {
    if (!activeRoomId) return;
    setDraftsByRoom((prev) => ({ ...prev, [activeRoomId]: next }));
  };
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

  const scrollRef = useRef<HTMLDivElement>(null);
  const composerRef = useRef<HTMLTextAreaElement>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const typingTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const activeRoom = rooms.find((r) => r.roomId === activeRoomId);
  const myUserId = session?.userId ?? '';

  const roomMembers = (() => {
    const client = haloMatrix.getClient();
    const room = activeRoomId ? client?.getRoom(activeRoomId) : null;
    if (!room) return myUserId ? [myUserId] : [];
    return room.getJoinedMembers().map((m) => m.userId);
  })();

  const virtualizer = useVirtualizer({
    count: timeline.length,
    getScrollElement: () => scrollRef.current,
    estimateSize: () => 84,
    overscan: 8,
  });

  useEffect(() => {
    setActionsOpen(false);
    setSendError(null);
    setActiveThreadRootId(null);
    setPendingFile(null);
    setPendingCaption('');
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
    if (timeline.length === 0) return;
    const el = scrollRef.current;
    if (!el) return;
    const distFromBottom = el.scrollHeight - el.scrollTop - el.clientHeight;
    if (distFromBottom < 260) {
      virtualizer.scrollToIndex(timeline.length - 1, { align: 'end' });
    }
  }, [timeline.length, activeRoomId, virtualizer]);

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
        await haloMatrix.editTextMessage(activeRoomId, editingItem.eventId, text);
        setEditingItem(null);
      } else {
        await haloMatrix.sendTextMessage(activeRoomId, text, {
          replyToEventId: replyingTo?.eventId,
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

  return (
    <div className="flex h-full min-w-0">
    <section className="flex h-full flex-1 flex-col bg-[var(--halo-bg-primary)] min-w-0">
      <header className="flex items-center justify-between gap-3 border-b border-[var(--halo-border)] bg-[var(--halo-bg-primary)]/90 px-4 py-3 backdrop-blur-md">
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

      {(activeTrust.changedIdentities.length > 0 || (activeTrust.needsVerification && timeline.some((item) => item.isUnproven))) && (
        <div className="space-y-2 border-b border-[var(--halo-border)] px-4 py-2">
          <IdentityNotices needsVerification={activeTrust.needsVerification} changed={activeTrust.changedIdentities} />
        </div>
      )}

      <div ref={scrollRef} className="flex-1 overflow-y-auto px-4 py-3">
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
              const item = timeline[vItem.index]!;
              const isTodo = item.interactive?.kind === 'list';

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
                  className="pb-2.5"
                >
                  <div
                    className={cn(
                      'group flex items-end gap-2',
                      item.isOwn ? 'flex-row-reverse' : 'flex-row',
                    )}
                  >
                    {!item.isOwn && (
                      <HaloAvatar
                        name={item.senderName}
                        seed={item.sender}
                        mxcUrl={item.senderAvatarMxc}
                        size="xs"
                      />
                    )}

                    <div className={cn('max-w-[82%] sm:max-w-[70%] flex flex-col', item.isOwn ? 'items-end' : 'items-start')}>
                      {!item.isOwn && (
                        <span className="text-[11px] font-medium text-[var(--halo-text-secondary)] mb-0.5 px-1">
                          {item.senderName}
                        </span>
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
                          ) : (
                            <FormattedText html={item.formattedBody} body={item.body} />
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

      <div className="border-t border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 pt-2.5 pb-[max(0.625rem,env(safe-area-inset-bottom))]">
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
          <div className="mb-2.5 grid grid-cols-4 sm:grid-cols-8 gap-1.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-2">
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
          </div>
        )}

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

          <textarea
            ref={composerRef}
            rows={1}
            value={draft}
            onChange={(e) => {
              setDraft(e.target.value);
              notifyTyping();
            }}
            onKeyDown={handleKeyDown}
            placeholder={`Message ${activeRoom.name}…`}
            className="flex-1 max-h-32 min-h-[38px] resize-none rounded-2xl border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-3.5 py-2 text-sm text-[var(--halo-text-primary)] placeholder:text-[var(--halo-text-secondary)] focus:outline-none focus:border-[var(--halo-accent)]"
          />

          <Button
            variant="accent"
            size="icon"
            disabled={!draft.trim() || sending}
            onClick={() => void handleSend()}
            title="Send message"
            aria-label="Send message"
          >
            <Send className="h-4 w-4" />
          </Button>
        </div>
      </div>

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
