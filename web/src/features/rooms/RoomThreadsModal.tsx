import { useEffect, useState } from 'react';
import { MessagesSquare } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import { haloMatrix } from '@/matrix/client';

interface ThreadSummary {
  eventId: string;
  sender: string;
  body: string;
  replyCount: number;
  ts: number;
}

interface RoomThreadsModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
  onOpenThread: (rootEventId: string) => void;
}

export function RoomThreadsModal({ open, onOpenChange, roomId, onOpenThread }: RoomThreadsModalProps) {
  const [threads, setThreads] = useState<ThreadSummary[]>([]);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!open) return;
    const client = haloMatrix.getClient();
    const room = client?.getRoom(roomId);
    if (!client || !room) return;
    let active = true;
    const load = async () => {
      setLoading(true);
      try {
        const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
        const token = client.getAccessToken();
        const resp = await fetch(
          `${baseUrl}/_matrix/client/v1/rooms/${encodeURIComponent(roomId)}/threads?limit=50`,
          { headers: token ? { Authorization: `Bearer ${token}` } : {} },
        );
        const found: ThreadSummary[] = [];
        if (resp.ok) {
          const json = (await resp.json()) as { chunk?: Array<Record<string, unknown>> };
          for (const ev of json.chunk ?? []) {
            const eventId = typeof ev.event_id === 'string' ? ev.event_id : '';
            const content = (ev.content && typeof ev.content === 'object' ? ev.content : {}) as Record<string, unknown>;
            const unsigned = (ev.unsigned && typeof ev.unsigned === 'object' ? ev.unsigned : {}) as Record<string, unknown>;
            const relations = (unsigned['m.relations'] && typeof unsigned['m.relations'] === 'object' ? unsigned['m.relations'] : {}) as Record<string, unknown>;
            const threadMeta = (relations['m.thread'] && typeof relations['m.thread'] === 'object' ? relations['m.thread'] : {}) as Record<string, unknown>;
            if (eventId) {
              found.push({
                eventId,
                sender: typeof ev.sender === 'string' ? ev.sender : '',
                body: typeof content.body === 'string' ? content.body : 'Thread',
                replyCount: typeof threadMeta.count === 'number' ? threadMeta.count : 0,
                ts: typeof ev.origin_server_ts === 'number' ? ev.origin_server_ts : 0,
              });
            }
          }
        }
        if (active) setThreads(found);
      } finally {
        if (active) setLoading(false);
      }
    };
    void load();
    return () => {
      active = false;
    };
  }, [open, roomId]);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)] max-h-[82vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <MessagesSquare className="h-4 w-4 text-[var(--halo-accent)]" /> Threads
          </DialogTitle>
          <DialogDescription>Active threads in this room.</DialogDescription>
        </DialogHeader>
        {loading ? (
          <p className="py-6 text-center text-xs text-[var(--halo-text-secondary)]">Loading threads…</p>
        ) : threads.length === 0 ? (
          <p className="py-6 text-center text-xs text-[var(--halo-text-secondary)]">No threads found in this room.</p>
        ) : (
          <div className="space-y-1.5">
            {threads.map((t) => (
              <button
                key={t.eventId}
                type="button"
                onClick={() => {
                  onOpenThread(t.eventId);
                  onOpenChange(false);
                }}
                className="w-full flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 py-2 text-left text-xs hover:border-[var(--halo-accent)] cursor-pointer"
              >
                <div className="min-w-0">
                  <div className="font-medium truncate">{t.body}</div>
                  <div className="text-[10px] text-[var(--halo-text-secondary)]">
                    {t.sender.split(':')[0]} · {t.ts ? new Date(t.ts).toLocaleDateString() : ''}
                  </div>
                </div>
                <HaloPill tone="accent">{t.replyCount} replies</HaloPill>
              </button>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
