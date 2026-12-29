import { useState } from 'react';
import { Download, FileText } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogTitle } from '@/components/ui/dialog';
import { cn } from '@/lib/utils';
import type { MediaSource } from '@/matrix/attachments';
import { AudioPlayer } from './AudioPlayer';
import { useMedia } from './useMedia';

const formatSize = (bytes: number) =>
  bytes >= 1024 * 1024 ? `${(bytes / (1024 * 1024)).toFixed(1)} MB` : `${(bytes / 1024).toFixed(1)} KB`;

interface MediaAttachmentProps {
  msgtype: string;
  media?: MediaSource;
  body: string;
  filename?: string;
  mimetype?: string;
  size?: number;
}

export function MediaAttachment({ media, ...rest }: MediaAttachmentProps) {
  if (!media) return <span className="text-sm">{rest.body}</span>;
  return <LoadedAttachment media={media} {...rest} />;
}

function LoadedAttachment({ msgtype, media, body, filename, mimetype, size }: MediaAttachmentProps & { media: MediaSource }) {
  const { state, load } = useMedia({ source: media, mimetype, size });
  const [lightbox, setLightbox] = useState(false);

  const caption = filename && body && body !== filename ? body : null;
  const downloadName = filename || body;
  const opened = state && 'opened' in state ? state.opened : null;
  const error = state && 'error' in state ? state.error : null;
  const blobUrl = opened?.url;
  // A file whose type isn't safe to show is offered as a download, whatever the message calls it.
  const shows = (kind: string) => !error && msgtype === `m.${kind}` && (!opened || opened.type.startsWith(`${kind}/`));

  if (shows('image')) {
    return (
      <>
        <div className="mt-1">
          {blobUrl ? (
            <button
              type="button"
              onClick={() => setLightbox(true)}
              className="block overflow-hidden rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] cursor-zoom-in"
            >
              <img
                src={blobUrl}
                alt={body}
                className="max-h-72 max-w-full object-contain bg-[var(--halo-bg-primary)]"
                loading="lazy"
              />
            </button>
          ) : (
            <div className="h-36 w-48 animate-pulse motion-reduce:animate-none rounded-[var(--halo-radius-medium)] bg-[var(--halo-secondary-bg)] flex items-center justify-center text-xs text-[var(--halo-text-secondary)]">
              Loading image…
            </div>
          )}
          {caption && <p className="mt-1.5 text-sm break-words">{caption}</p>}
        </div>
        <Dialog open={lightbox && Boolean(blobUrl)} onOpenChange={setLightbox}>
          <DialogContent className="max-w-[94vw] w-auto bg-[var(--halo-media-backdrop)] border-[var(--halo-border)] p-2">
            <DialogTitle className="sr-only">{body}</DialogTitle>
            {blobUrl && (
              <img
                src={blobUrl}
                alt={body}
                className="max-h-[85vh] max-w-[90vw] object-contain rounded-lg"
              />
            )}
          </DialogContent>
        </Dialog>
      </>
    );
  }

  if (shows('video') && blobUrl) {
    return (
      <div className="mt-1">
        <video
          src={blobUrl}
          controls
          className="max-h-72 max-w-full rounded-[var(--halo-radius-medium)] bg-black"
        />
        {caption && <p className="mt-1.5 text-sm break-words">{caption}</p>}
      </div>
    );
  }

  if (shows('audio') && blobUrl) {
    return (
      <div className="mt-1">
        <AudioPlayer src={blobUrl} seed={downloadName} />
        {caption && <p className="mt-1.5 text-sm break-words">{caption}</p>}
      </div>
    );
  }

  const sizeLabel = size ? formatSize(size) : mimetype ?? 'File';
  const card =
    'mt-1 flex items-center gap-2.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-3 py-2 text-xs';

  if (blobUrl) {
    return (
      <div>
        <a href={blobUrl} download={downloadName} className={cn(card, 'hover:border-[var(--halo-accent)] transition-colors')}>
          <FileText className="h-4 w-4 shrink-0 text-[var(--halo-accent)]" />
          <div className="min-w-0 flex-1">
            <div className="truncate font-medium">{downloadName}</div>
            <div className="text-[11px] text-[var(--halo-text-secondary)]">{sizeLabel}</div>
          </div>
          <Download className="h-3.5 w-3.5 shrink-0 text-[var(--halo-text-secondary)]" />
        </a>
        {caption && <p className="mt-1.5 text-sm break-words">{caption}</p>}
      </div>
    );
  }

  return (
    <div>
      <div className={card}>
        <FileText className="h-4 w-4 shrink-0 text-[var(--halo-text-secondary)]" />
        <div className="min-w-0 flex-1">
          <div className="truncate font-medium">{downloadName}</div>
          {error === 'undecryptable' || error === 'unavailable' ? (
            <div className="text-[11px] text-[var(--halo-danger)]">
              {error === 'undecryptable' ? "This file couldn't be decrypted." : "This file couldn't be loaded."}
            </div>
          ) : (
            <div className="text-[11px] text-[var(--halo-text-secondary)]">
              {error ? `Large file · ${sizeLabel}` : `Loading… · ${sizeLabel}`}
            </div>
          )}
        </div>
        {error === 'unavailable' && (
          <Button variant="ghost" size="small" onClick={() => load()}>Retry</Button>
        )}
        {error === 'needsConfirmation' && (
          <Button variant="ghost" size="small" onClick={() => load({ allowLarge: true })}>Load file</Button>
        )}
      </div>
      {caption && <p className="mt-1.5 text-sm break-words">{caption}</p>}
    </div>
  );
}
