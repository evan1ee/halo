import { useEffect, useState } from 'react';
import type { MatrixClient } from 'matrix-js-sdk';
import { Clock, Send, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { validateScheduledTime, type DelayedEventCapabilities, type ScheduledEventSummary } from '@/domain/scheduledSend';
import { fetchDelayedEventCapabilities, listScheduledEvents, scheduleTextMessage, updateDelayedEvent } from '@/matrix/scheduledSend';
import { haloMatrix } from '@/matrix/client';

async function loadWaiting(
  client: MatrixClient,
  roomId: string,
): Promise<{ list: ScheduledEventSummary[] | null; error: string | null }> {
  try {
    const all = await listScheduledEvents(client);
    return { list: all.filter((s) => s.roomId === roomId), error: null };
  } catch (err) {
    return { list: null, error: err instanceof Error ? err.message : 'Could not load scheduled messages.' };
  }
}

interface ScheduledSendModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
  draft: string;
  replyToEventId?: string;
  onScheduled: () => void;
}

/**
 * The minute the person picked. The server counts the delay by its own clock, so its time can be a moment before that minute,
 * and leaving out the seconds alone would show the minute before.
 */
function sendTimeLabel(sendAtMs: number): string {
  return new Date(Math.round(sendAtMs / 60_000) * 60_000).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' });
}

export function ScheduledSendModal({
  open,
  onOpenChange,
  roomId,
  draft,
  replyToEventId,
  onScheduled,
}: ScheduledSendModalProps) {
  const [caps, setCaps] = useState<DelayedEventCapabilities | null>(null);
  const [scheduled, setScheduled] = useState<ScheduledEventSummary[]>([]);
  const [whenValue, setWhenValue] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [listError, setListError] = useState<string | null>(null);

  useEffect(() => {
    if (!open) return;
    const client = haloMatrix.getClient();
    if (!client) return;
    let active = true;
    void Promise.all([fetchDelayedEventCapabilities(client), loadWaiting(client, roomId)]).then(([c, waiting]) => {
      if (!active) return;
      setCaps(c);
      setError(null);
      setScheduled(waiting.list ?? []);
      setListError(waiting.error);
    });
    return () => {
      active = false;
    };
  }, [open, roomId]);

  async function refreshWaiting(client: MatrixClient) {
    const waiting = await loadWaiting(client, roomId);
    if (waiting.list) setScheduled(waiting.list);
    setListError(waiting.error);
  }

  async function handleSchedule() {
    const client = haloMatrix.getClient();
    if (!client || !draft.trim() || !whenValue) return;
    const targetMs = Date.parse(whenValue);
    const problem = validateScheduledTime(targetMs, Date.now(), caps?.maxDelayMs);
    if (problem) {
      setError(problem);
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await scheduleTextMessage(client, roomId, draft.trim(), targetMs - Date.now(), { replyToEventId });
      onScheduled();
      setWhenValue('');
      await refreshWaiting(client);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not schedule message.');
    } finally {
      setBusy(false);
    }
  }

  async function handleAction(delayId: string, action: 'cancel' | 'send') {
    const client = haloMatrix.getClient();
    if (!client) return;
    setBusy(true);
    setError(null);
    try {
      await updateDelayedEvent(client, delayId, action);
      setScheduled((prev) => prev.filter((s) => s.delayId !== delayId));
    } catch (err) {
      setError(err instanceof Error ? err.message : `Could not ${action} scheduled message.`);
      await refreshWaiting(client);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,480px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Clock className="h-4 w-4 text-[var(--halo-accent)]" /> Schedule Message (MSC4140)
          </DialogTitle>
          <DialogDescription>
            Deliver a message later via your homeserver&apos;s delayed events support.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-3 text-xs">
          {caps === null ? (
            <p className="text-[var(--halo-text-secondary)]">Checking homeserver support…</p>
          ) : !caps.enabled ? (
            <p className="rounded-lg bg-[var(--halo-bg-secondary)] px-3 py-2 text-[var(--halo-text-secondary)]">
              This homeserver does not advertise MSC4140 delayed events.
            </p>
          ) : draft.trim() ? (
            <div className="space-y-2 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3">
              <div className="line-clamp-2 text-[var(--halo-text-secondary)]">“{draft.trim()}”</div>
              <Input type="datetime-local" value={whenValue} onChange={(e) => setWhenValue(e.target.value)} className="h-8 text-xs" />
              <div className="flex justify-end">
                <Button size="compact" variant="accent" disabled={busy || !whenValue} onClick={() => void handleSchedule()}>
                  Schedule Send
                </Button>
              </div>
            </div>
          ) : (
            <p className="text-[var(--halo-text-secondary)]">Type a message in the composer first to schedule it.</p>
          )}

          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}

          {caps?.enabled && listError && <p role="alert" className="text-[var(--halo-danger)]">{listError}</p>}

          {scheduled.length > 0 && (
            <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
              <div className="font-semibold text-[var(--halo-text-secondary)]">Waiting ({scheduled.length})</div>
              {scheduled.map((s) => (
                <div key={s.delayId} className="flex items-center justify-between gap-2 rounded border border-[var(--halo-border)] px-3 py-2">
                  <div className="min-w-0">
                    {s.body === null ? (
                      <div className="truncate italic text-[var(--halo-text-secondary)]">
                        {s.eventType === 'm.room.encrypted' ? 'Encrypted message' : 'Message without a preview'}
                      </div>
                    ) : (
                      <div className="truncate font-medium">{s.body}</div>
                    )}
                    <div className="text-[10px] text-[var(--halo-text-secondary)]">{s.sendAtMs === null ? 'Time unknown' : sendTimeLabel(s.sendAtMs)}</div>
                  </div>
                  <div className="flex gap-1 shrink-0">
                    <Button size="iconSm" variant="ghost" title="Send now" disabled={busy} onClick={() => void handleAction(s.delayId, 'send')}>
                      <Send className="h-3.5 w-3.5" />
                    </Button>
                    <Button size="iconSm" variant="ghost" title="Cancel" disabled={busy} onClick={() => void handleAction(s.delayId, 'cancel')}>
                      <Trash2 className="h-3.5 w-3.5 text-[var(--halo-danger)]" />
                    </Button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}
