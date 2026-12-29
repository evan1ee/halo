import { useEffect, useState } from 'react';
import { Image as ImageIcon } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { haloMatrix } from '@/matrix/client';
import { mediaSource, type MediaSource } from '@/matrix/attachments';
import { MediaAttachment } from '@/features/timeline/MediaAttachment';
import { useMatrixStore } from '@/stores/matrixStore';

interface GalleryEntry {
  roomId: string;
  roomName: string;
  eventId: string;
  msgtype: string;
  body: string;
  filename?: string;
  mimetype?: string;
  size?: number;
  media: MediaSource;
  timestamp: number;
}

interface GlobalMediaGalleryModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function GlobalMediaGalleryModal({ open, onOpenChange }: GlobalMediaGalleryModalProps) {
  const { selectRoom } = useMatrixStore();
  const [tab, setTab] = useState<'media' | 'files'>('media');
  const [items, setItems] = useState<GalleryEntry[]>([]);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!open) return;
    const client = haloMatrix.getClient();
    if (!client) return;
    let active = true;
    const collect = () => {
      setLoading(true);
      const found: GalleryEntry[] = [];
      for (const room of client.getRooms()) {
        if (room.getMyMembership() !== 'join') continue;
        const roomName = room.name || room.roomId;
        for (const ev of room.getLiveTimeline().getEvents()) {
          if (ev.getType() !== 'm.room.message' || ev.isRedacted()) continue;
          const content = ev.getContent() as Record<string, unknown>;
          const msgtype = typeof content.msgtype === 'string' ? content.msgtype : '';
          if (!['m.image', 'm.video', 'm.audio', 'm.file'].includes(msgtype)) continue;
          const src = mediaSource(content);
          if (!src || src.kind === 'invalid') continue;
          const info = (content.info && typeof content.info === 'object' ? content.info : {}) as Record<string, unknown>;
          found.push({
            roomId: room.roomId,
            roomName,
            eventId: ev.getId() ?? '',
            msgtype,
            body: typeof content.body === 'string' ? content.body : 'Media',
            filename: typeof content.filename === 'string' ? content.filename : undefined,
            mimetype: typeof info.mimetype === 'string' ? info.mimetype : undefined,
            size: typeof info.size === 'number' ? info.size : undefined,
            media: src,
            timestamp: ev.getTs() || 0,
          });
        }
      }
      found.sort((a, b) => b.timestamp - a.timestamp);
      if (active) {
        setItems(found);
        setLoading(false);
      }
    };
    const timer = window.setTimeout(collect, 0);
    return () => {
      active = false;
      window.clearTimeout(timer);
    };
  }, [open]);

  const filtered = items.filter((it) =>
    tab === 'media' ? it.msgtype === 'm.image' || it.msgtype === 'm.video' : it.msgtype === 'm.file' || it.msgtype === 'm.audio',
  );

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(96vw,680px)] max-h-[88vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <ImageIcon className="h-5 w-5 text-[var(--halo-accent)]" /> Global Media Gallery
          </DialogTitle>
          <DialogDescription>Photos, videos, audio, and files from your loaded chats.</DialogDescription>
        </DialogHeader>

        <div className="flex gap-1.5 mb-3">
          <Button size="small" variant={tab === 'media' ? 'accent' : 'secondary'} onClick={() => setTab('media')}>
            Photos &amp; Videos
          </Button>
          <Button size="small" variant={tab === 'files' ? 'accent' : 'secondary'} onClick={() => setTab('files')}>
            Files &amp; Audio
          </Button>
        </div>

        {loading ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">Loading media…</p>
        ) : filtered.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">No matching items in loaded timelines.</p>
        ) : (
          <div className={tab === 'media' ? 'grid grid-cols-2 sm:grid-cols-3 gap-2.5' : 'space-y-2'}>
            {filtered.slice(0, 60).map((it) => (
              <div key={`${it.roomId}:${it.eventId}`} className="rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-2 space-y-1">
                <MediaAttachment
                  msgtype={it.msgtype}
                  media={it.media}
                  body={it.body}
                  filename={it.filename}
                  mimetype={it.mimetype}
                  size={it.size}
                />
                <button
                  type="button"
                  onClick={() => {
                    void selectRoom(it.roomId);
                    onOpenChange(false);
                  }}
                  className="text-[10px] text-[var(--halo-accent)] hover:underline truncate block w-full text-left cursor-pointer"
                >
                  {it.roomName} · {new Date(it.timestamp).toLocaleDateString()}
                </button>
              </div>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
