import { useState } from 'react';
import { Copy, Info, Lock } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import { haloMatrix } from '@/matrix/client';
import type { TimelineItem } from '@/matrix/timeline';

interface MessageInfoModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
  item: TimelineItem | null;
  isPinned: boolean;
}

export function MessageInfoModal({ open, onOpenChange, roomId, item, isPinned }: MessageInfoModalProps) {
  const [showRaw, setShowRaw] = useState(false);
  if (!item) return null;

  const client = haloMatrix.getClient();
  const room = client?.getRoom(roomId);
  const rawEvent = room?.findEventById(item.eventId);

  const readers: Array<{ userId: string; ts?: number }> = [];
  if (room) {
    for (const userId of room.getUsersReadUpTo(rawEvent ?? ({ getId: () => item.eventId } as never))) {
      const receipt = room.getReadReceiptForUserId(userId);
      readers.push({ userId, ts: receipt?.data?.ts });
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Info className="h-4 w-4 text-[var(--halo-accent)]" /> Message Info
          </DialogTitle>
          <DialogDescription>Delivery state, read receipts, and event details.</DialogDescription>
        </DialogHeader>

        <div className="space-y-3 text-xs">
          <div className="rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3">
            <div className="font-semibold">{item.senderName}</div>
            <p className="text-[var(--halo-text-secondary)] mt-1 whitespace-pre-wrap break-words line-clamp-4">{item.body}</p>
          </div>

          <div className="flex flex-wrap gap-1.5">
            <HaloPill tone={item.sendStatus === 'confirmed' ? 'success' : item.sendStatus === 'failed' ? 'danger' : 'warning'} className="capitalize">
              {item.sendStatus}
            </HaloPill>
            {item.isEncrypted && (
              <HaloPill tone="success">
                <Lock className="h-3 w-3" /> Encrypted
              </HaloPill>
            )}
            {item.isEdited && <HaloPill tone="neutral">Edited</HaloPill>}
            {isPinned && <HaloPill tone="accent">Pinned</HaloPill>}
          </div>

          <div className="space-y-1">
            <div className="font-semibold text-[var(--halo-text-secondary)]">Sent</div>
            <div>{new Date(item.timestamp).toLocaleString()}</div>
          </div>

          <div className="space-y-1">
            <div className="font-semibold text-[var(--halo-text-secondary)]">Read by ({readers.length})</div>
            {readers.length === 0 ? (
              <div className="text-[var(--halo-text-secondary)]">No read receipts yet.</div>
            ) : (
              <div className="max-h-32 overflow-y-auto rounded border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
                {readers.map((r) => (
                  <div key={r.userId} className="flex items-center justify-between gap-2 px-2.5 py-1.5">
                    <span className="font-mono truncate">{r.userId}</span>
                    {r.ts && <span className="text-[10px] text-[var(--halo-text-secondary)] shrink-0">{new Date(r.ts).toLocaleTimeString()}</span>}
                  </div>
                ))}
              </div>
            )}
          </div>

          <div className="space-y-1 pt-2 border-t border-[var(--halo-border)]">
            <div className="flex items-center justify-between">
              <span className="font-semibold text-[var(--halo-text-secondary)]">Event ID</span>
              <Button
                size="small"
                variant="ghost"
                className="h-6 px-1.5 text-[10px]"
                onClick={() => void navigator.clipboard?.writeText(item.eventId)}
              >
                <Copy className="h-3 w-3" /> Copy
              </Button>
            </div>
            <code className="block break-all rounded bg-[var(--halo-bg-secondary)] p-2 font-mono text-[10px]">
              {item.eventId}
            </code>
            <div className="text-[var(--halo-text-secondary)] pt-1">Type: <code className="font-mono">{item.type}</code></div>
          </div>

          <div>
            <Button size="small" variant="secondary" onClick={() => setShowRaw((v) => !v)}>
              {showRaw ? 'Hide JSON source' : 'View JSON source'}
            </Button>
            {showRaw && (
              <pre className="mt-2 max-h-48 overflow-auto rounded bg-[var(--halo-bg-secondary)] p-2 font-mono text-[10px]">
                {JSON.stringify(rawEvent?.event ?? item, null, 2)}
              </pre>
            )}
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
