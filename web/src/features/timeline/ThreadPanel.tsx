import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import { Reply, Send, Trash2, X } from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { cn, formatRelativeTime } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { collectThreadItems, latestThreadEventId, type TimelineItem } from '@/matrix/timeline';
import { FormattedText } from './FormattedText';
import { LocationCard } from './LocationCard';
import { MediaAttachment } from './MediaAttachment';
import { ReplyQuote } from './ReplyQuote';
import { StickerMessage } from './StickerMessage';

interface ThreadPanelProps {
  roomId: string;
  rootEventId: string;
  timeline: TimelineItem[];
  sendOnEnter: boolean;
  /** Own messages are a solid colour that needs white text. */
  solidOwn?: boolean;
  onClose: () => void;
}

function renderItemBody(item: TimelineItem) {
  if (item.isSticker && !item.isRedacted) {
    return (
      <StickerMessage
        media={item.media}
        body={item.body}
        mimetype={item.mediaMimetype}
        size={item.mediaSize}
      />
    );
  }
  if (item.location) {
    return <LocationCard location={item.location} sendStatus={item.sendStatus} />;
  }
  if (item.msgtype && ['m.image', 'm.video', 'm.audio', 'm.file'].includes(item.msgtype) && !item.isRedacted) {
    return (
      <MediaAttachment
        msgtype={item.msgtype}
        media={item.media}
        body={item.body}
        mimetype={item.mediaMimetype}
        size={item.mediaSize}
      />
    );
  }
  return <FormattedText html={item.formattedBody} body={item.body} />;
}

export function ThreadPanel({ roomId, rootEventId, timeline, sendOnEnter, solidOwn = true, onClose }: ThreadPanelProps) {
  const { root, replies } = collectThreadItems(timeline, rootEventId);
  const [draft, setDraft] = useState('');
  const [replyingTo, setReplyingTo] = useState<TimelineItem | null>(null);
  const [sending, setSending] = useState(false);
  const [sendError, setSendError] = useState<string | null>(null);
  const composerRef = useRef<HTMLTextAreaElement>(null);
  const bottomRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth', block: 'end' });
  }, [replies.length]);

  async function handleSend() {
    const text = draft.trim();
    if (!text || sending) return;
    setSending(true);
    setSendError(null);
    setDraft('');
    try {
      await haloMatrix.sendTextMessage(roomId, text, {
        threadRootId: rootEventId,
        latestThreadEventId: latestThreadEventId(replies, rootEventId),
        replyToEventId: replyingTo?.eventId,
      });
      setReplyingTo(null);
    } catch (err) {
      setDraft(text);
      setSendError(err instanceof Error ? err.message : 'Reply could not be sent.');
    } finally {
      setSending(false);
    }
  }

  function handleKeyDown(e: KeyboardEvent<HTMLTextAreaElement>) {
    if (e.key === 'Escape') {
      if (replyingTo) {
        setReplyingTo(null);
      } else {
        onClose();
      }
      return;
    }
    if (e.key === 'Enter' && !e.shiftKey && sendOnEnter) {
      e.preventDefault();
      void handleSend();
    }
  }

  return (
    <aside
      aria-label="Thread"
      className="halo-panel absolute top-[70px] right-3.5 bottom-20 left-3.5 z-20 flex flex-col overflow-hidden rounded-[var(--halo-radius-panel)] md:left-auto md:w-[340px]"
    >
      <header className="flex shrink-0 items-center gap-2 pt-2 pr-2 pl-5">
        <h3 className="text-lg leading-6 font-bold">Thread</h3>
        <p className="flex-1 pt-0.5 text-[13px] text-[var(--halo-text-secondary)]">
          {replies.length} {replies.length === 1 ? 'reply' : 'replies'}
        </p>
        <Button variant="ghost" size="iconLg" onClick={onClose} aria-label="Close thread">
          <X className="h-5 w-5" />
        </Button>
      </header>

      <div className="min-h-0 flex-1 overflow-y-auto px-4 py-2 space-y-3">
        {root ? (
          <div className="rounded-[18px] bg-[var(--halo-paper-card)] p-3">
            <div className="flex items-center gap-2 mb-1.5">
              <HaloAvatar name={root.senderName} seed={root.sender} mxcUrl={root.senderAvatarMxc} size="xs" />
              <span className="text-xs font-semibold truncate">{root.senderName}</span>
              <span className="text-[10px] text-[var(--halo-text-secondary)] shrink-0">
                {formatRelativeTime(root.timestamp)}
              </span>
            </div>
            <div className={cn('text-sm leading-relaxed break-words', root.isRedacted && 'italic text-[var(--halo-text-secondary)]')}>
              {renderItemBody(root)}
            </div>
          </div>
        ) : (
          <div className="rounded-[var(--halo-radius-medium)] border border-dashed border-[var(--halo-border)] p-3 text-xs text-[var(--halo-text-secondary)]">
            Original message is not loaded in this view yet.
          </div>
        )}

        <div className="border-t border-[var(--halo-border)] pt-2 space-y-2.5">
          {replies.length === 0 ? (
            <p className="py-6 text-center text-xs text-[var(--halo-text-secondary)]">
              No replies yet. Start the thread below.
            </p>
          ) : (
            replies.map((reply) => (
              <div key={reply.rowKey} tabIndex={-1} className="group flex items-start gap-2 outline-none">
                <HaloAvatar name={reply.senderName} seed={reply.sender} mxcUrl={reply.senderAvatarMxc} size="xs" />
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-1.5">
                    <span className="text-[11px] font-semibold truncate">{reply.senderName}</span>
                    <span className="text-[10px] text-[var(--halo-text-secondary)] shrink-0">
                      {formatRelativeTime(reply.timestamp)}
                    </span>
                    {reply.isEdited && <span className="text-[10px] text-[var(--halo-text-secondary)]">· edited</span>}
                  </div>
                  <div
                    className={cn(
                      'mt-0.5 text-[15px] leading-[22px] break-words text-[var(--halo-text-primary)]',
                      reply.isOwn && !reply.isRedacted && 'halo-own-bubble w-fit max-w-full rounded-[18px] px-3.5 py-2',
                      reply.sendStatus === 'sending' && 'opacity-70 border border-dashed border-[var(--halo-border-strong)]',
                      reply.sendStatus === 'failed' && 'border border-[var(--halo-danger)]',
                      reply.isRedacted && 'italic text-[var(--halo-text-secondary)]',
                    )}
                    data-solid={solidOwn}
                  >
                    {reply.replyPreview && <ReplyQuote preview={reply.replyPreview} className="mb-1" />}
                    {renderItemBody(reply)}
                  </div>
                  <div className="mt-0.5 flex items-center gap-1.5 px-1">
                    {reply.sendStatus === 'sending' && (
                      <HaloPill tone="warning" className="text-[10px] py-0 px-1.5">Sending…</HaloPill>
                    )}
                    {reply.sendStatus === 'failed' && (
                      <HaloPill tone="danger" className="text-[10px] py-0 px-1.5">Not sent</HaloPill>
                    )}
                    {!reply.isRedacted && (
                      <div className="opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 transition-opacity flex items-center gap-0.5">
                        <Button
                          variant="ghost"
                          size="iconSm"
                          aria-label={`Reply to ${reply.senderName} in thread`}
                          onClick={() => {
                            setReplyingTo(reply);
                            composerRef.current?.focus();
                          }}
                        >
                          <Reply className="h-3 w-3" />
                        </Button>
                        {reply.isOwn && (
                          <Button
                            variant="ghost"
                            size="iconSm"
                            aria-label="Delete thread reply"
                            onClick={() => {
                              if (!window.confirm('Delete this reply for everyone?')) return;
                              void haloMatrix.redactEvent(roomId, reply.eventId);
                            }}
                          >
                            <Trash2 className="h-3 w-3 text-[var(--halo-danger)]" />
                          </Button>
                        )}
                      </div>
                    )}
                  </div>
                </div>
              </div>
            ))
          )}
          <div ref={bottomRef} />
        </div>
      </div>

      <div className="shrink-0 p-2">
        {sendError && (
          <div
            role="alert"
            className="mb-2 flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-1.5 text-xs text-[var(--halo-danger)]"
          >
            <span>{sendError}</span>
            <button type="button" onClick={() => setSendError(null)} aria-label="Dismiss thread error" className="cursor-pointer">
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        )}
        {replyingTo && (
          <div className="mb-2 flex items-center justify-between rounded-lg bg-[var(--halo-bg-primary)] px-2.5 py-1 text-xs border border-[var(--halo-border)]">
            <span className="truncate">
              <span className="font-semibold text-[var(--halo-accent)]">Replying to {replyingTo.senderName}: </span>
              <span className="text-[var(--halo-text-secondary)]">{replyingTo.body}</span>
            </span>
            <button
              type="button"
              onClick={() => setReplyingTo(null)}
              aria-label="Cancel thread reply target"
              className="p-0.5 text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        )}
        <div className="flex min-h-12 items-end rounded-3xl bg-[var(--halo-paper-card)] p-0.5">
          <textarea
            ref={composerRef}
            rows={1}
            value={draft}
            onChange={(e) => setDraft(e.target.value)}
            onKeyDown={handleKeyDown}
            placeholder="Reply in thread…"
            aria-label="Reply in thread"
            className="max-h-28 min-h-11 min-w-0 flex-1 resize-none bg-transparent px-4 py-2.5 text-base leading-6 text-[var(--halo-text-primary)] placeholder:text-[var(--halo-text-secondary)] focus:outline-none md:text-[15px]"
          />
          <Button
            variant="accent"
            size="iconLg"
            className="bg-[var(--halo-paper-own)] text-white"
            disabled={!draft.trim() || sending}
            onClick={() => void handleSend()}
            aria-label="Send thread reply"
          >
            <Send className="h-4 w-4" />
          </Button>
        </div>
      </div>
    </aside>
  );
}
