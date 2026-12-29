import { useMemo, useState } from 'react';
import { Image as ImageIcon } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { haloMatrix } from '@/matrix/client';
import { mediaSource } from '@/matrix/attachments';
import { MediaAttachment } from '@/features/timeline/MediaAttachment';

interface RoomMediaGalleryModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
}

export function RoomMediaGalleryModal({ open, onOpenChange, roomId }: RoomMediaGalleryModalProps) {
  const [tab, setTab] = useState<'media' | 'files' | 'audio'>('media');

  const items = useMemo(() => {
    if (!open) return [];
    const room = haloMatrix.getClient()?.getRoom(roomId);
    if (!room) return [];
    return room
      .getLiveTimeline()
      .getEvents()
      .filter((ev) => ev.getType() === 'm.room.message' && !ev.isRedacted())
      .flatMap((ev) => {
        const content = ev.getContent() as Record<string, unknown>;
        const msgtype = typeof content.msgtype === 'string' ? content.msgtype : '';
        if (!['m.image', 'm.video', 'm.audio', 'm.file'].includes(msgtype)) return [];
        const src = mediaSource(content);
        if (!src || src.kind === 'invalid') return [];
        const info = (content.info && typeof content.info === 'object' ? content.info : {}) as Record<string, unknown>;
        return [
          {
            eventId: ev.getId() ?? '',
            msgtype,
            body: typeof content.body === 'string' ? content.body : 'Media',
            filename: typeof content.filename === 'string' ? content.filename : undefined,
            mimetype: typeof info.mimetype === 'string' ? info.mimetype : undefined,
            size: typeof info.size === 'number' ? info.size : undefined,
            media: src,
            ts: ev.getTs() || 0,
          },
        ];
      })
      .reverse();
  }, [open, roomId]);

  const filtered = items.filter((it) => {
    if (tab === 'media') return it.msgtype === 'm.image' || it.msgtype === 'm.video';
    if (tab === 'audio') return it.msgtype === 'm.audio';
    return it.msgtype === 'm.file';
  });

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,640px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <ImageIcon className="h-4 w-4 text-[var(--halo-accent)]" /> Room Media &amp; Files
          </DialogTitle>
          <DialogDescription>Shared attachments in this room.</DialogDescription>
        </DialogHeader>

        <div className="flex gap-1.5 mb-3">
          <Button size="small" variant={tab === 'media' ? 'accent' : 'secondary'} onClick={() => setTab('media')}>Photos &amp; Videos</Button>
          <Button size="small" variant={tab === 'files' ? 'accent' : 'secondary'} onClick={() => setTab('files')}>Files</Button>
          <Button size="small" variant={tab === 'audio' ? 'accent' : 'secondary'} onClick={() => setTab('audio')}>Audio</Button>
        </div>

        {filtered.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">No items in this tab yet.</p>
        ) : (
          <div className={tab === 'media' ? 'grid grid-cols-2 sm:grid-cols-3 gap-2.5' : 'space-y-2'}>
            {filtered.map((it) => (
              <div key={it.eventId} className="rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-2">
                <MediaAttachment
                  msgtype={it.msgtype}
                  media={it.media}
                  body={it.body}
                  filename={it.filename}
                  mimetype={it.mimetype}
                  size={it.size}
                />
              </div>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
