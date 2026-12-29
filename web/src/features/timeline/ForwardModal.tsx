import { useState } from 'react';
import { Forward, ShieldAlert } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { willDowngradeEncryption } from '@/domain/forwarding';
import { haloMatrix } from '@/matrix/client';
import type { TimelineItem } from '@/matrix/timeline';
import { useMatrixStore } from '@/stores/matrixStore';

interface ForwardModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  sourceIsEncrypted: boolean;
  items: TimelineItem[];
  onDone?: () => void;
}

export function ForwardModal({ open, onOpenChange, sourceIsEncrypted, items, onDone }: ForwardModalProps) {
  const rooms = useMatrixStore((s) => s.rooms).filter((r) => r.membership === 'joined');
  const [query, setQuery] = useState('');
  const [selectedRoomIds, setSelectedRoomIds] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [failures, setFailures] = useState<string[]>([]);

  const filtered = query.trim()
    ? rooms.filter((r) => r.name.toLowerCase().includes(query.trim().toLowerCase()))
    : rooms;
  const targetRooms = rooms.filter((r) => selectedRoomIds.includes(r.roomId));
  const downgrades = willDowngradeEncryption(sourceIsEncrypted, targetRooms);

  async function forwardItem(targetRoomId: string, item: TimelineItem) {
    if (item.location) {
      await haloMatrix.sendLocation(targetRoomId, {
        latitude: item.location.latitude,
        longitude: item.location.longitude,
        label: item.location.title,
      });
      return;
    }

    if (item.isSticker && item.media?.kind === 'plain') {
      const client = haloMatrix.getClient();
      if (!client) throw new Error('Matrix client is not connected.');
      await client.sendEvent(
        targetRoomId,
        'm.sticker' as never,
        {
          body: item.body,
          url: item.media.url,
          info: {
            mimetype: item.mediaMimetype || 'image/png',
            ...(item.mediaSize ? { size: item.mediaSize } : {}),
          },
        } as never,
      );
      return;
    }

    const isMediaItem =
      item.media &&
      item.media.kind !== 'invalid' &&
      (item.isSticker || (item.msgtype !== undefined && ['m.image', 'm.video', 'm.audio', 'm.file'].includes(item.msgtype)));

    if (isMediaItem && item.media) {
      const opened = await haloMatrix.openMedia({
        source: item.media,
        mimetype: item.mediaMimetype,
        size: item.mediaSize,
        allowLarge: true,
      });
      try {
        const blob = await (await fetch(opened.url)).blob();
        const filename = item.mediaFilename || item.body || 'attachment';
        const caption = item.mediaFilename && item.body && item.body !== item.mediaFilename ? item.body : undefined;
        const file = new File([blob], filename, { type: item.mediaMimetype || opened.type || blob.type });
        await haloMatrix.createAttachmentSend(targetRoomId, file, caption).send();
      } finally {
        opened.release();
      }
      return;
    }

    await haloMatrix.sendTextMessage(targetRoomId, item.body);
  }

  async function handleForward() {
    if (selectedRoomIds.length === 0 || items.length === 0) return;
    setBusy(true);
    const failed: string[] = [];
    for (const targetRoomId of selectedRoomIds) {
      try {
        for (const item of items) {
          await forwardItem(targetRoomId, item);
        }
      } catch {
        failed.push(targetRoomId);
      }
    }
    setBusy(false);
    setFailures(failed);
    if (failed.length === 0) {
      setSelectedRoomIds([]);
      onOpenChange(false);
      onDone?.();
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,480px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Forward className="h-4 w-4 text-[var(--halo-accent)]" />
            Forward {items.length === 1 ? 'Message' : `${items.length} Messages`}
          </DialogTitle>
          <DialogDescription>Select one or more chats to forward to.</DialogDescription>
        </DialogHeader>

        <div className="space-y-3 text-xs">
          <Input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Search rooms…" className="h-8 text-xs" />

          {downgrades && (
            <div className="flex items-start gap-2 rounded-lg border border-[var(--halo-warning)]/40 bg-[var(--halo-warning)]/10 px-3 py-2 text-[var(--halo-warning)]">
              <ShieldAlert className="h-4 w-4 shrink-0 mt-0.5" />
              <span>One or more selected rooms are unencrypted. Forwarded messages will be visible to their homeservers.</span>
            </div>
          )}

          <div className="max-h-56 overflow-y-auto rounded-lg border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
            {filtered.map((room) => {
              const checked = selectedRoomIds.includes(room.roomId);
              return (
                <label key={room.roomId} className="flex items-center justify-between gap-2 px-3 py-2 cursor-pointer hover:bg-[var(--halo-bg-secondary)]">
                  <span className="flex items-center gap-2 min-w-0">
                    <input
                      type="checkbox"
                      checked={checked}
                      onChange={() =>
                        setSelectedRoomIds((prev) =>
                          prev.includes(room.roomId) ? prev.filter((id) => id !== room.roomId) : [...prev, room.roomId],
                        )
                      }
                    />
                    <span className="truncate font-medium">{room.name}</span>
                  </span>
                  <span className="text-[10px] text-[var(--halo-text-secondary)]">{room.isEncrypted ? 'E2EE' : 'Plain'}</span>
                </label>
              );
            })}
          </div>

          {failures.length > 0 && (
            <p role="alert" className="text-[var(--halo-danger)]">
              Failed to forward to {failures.length} room(s). Retry to send again.
            </p>
          )}

          <div className="flex justify-end gap-2">
            <Button variant="secondary" size="compact" onClick={() => onOpenChange(false)}>Cancel</Button>
            <Button variant="accent" size="compact" disabled={busy || selectedRoomIds.length === 0} onClick={() => void handleForward()}>
              {busy ? 'Forwarding…' : `Forward (${selectedRoomIds.length})`}
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
