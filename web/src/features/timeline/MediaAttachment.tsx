import { useEffect, useState } from 'react';
import { Download, FileText, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { cn } from '@/lib/utils';
import type { MediaSource } from '@/matrix/attachments';
import { haloMatrix } from '@/matrix/client';
import { MediaError, type MediaErrorCode, type MediaRequest, type OpenMedia } from '@/matrix/mediaCache';

const formatSize = (bytes: number) =>
  bytes >= 1024 * 1024 ? `${(bytes / (1024 * 1024)).toFixed(1)} MB` : `${(bytes / 1024).toFixed(1)} KB`;

interface MediaAttachmentProps {
  msgtype: string;
  media?: MediaSource;
  body: string;
  mimetype?: string;
  size?: number;
}

type MediaState = { opened: OpenMedia } | { error: MediaErrorCode } | null;

function useMedia(request: MediaRequest) {
  // The timeline rebuilds its items on every event: compare what they say, not the objects.
  const key = JSON.stringify(request);
  const [attempt, setAttempt] = useState({ key, count: 0, allowLarge: false });
  const [loaded, setLoaded] = useState<{ key: string; state: MediaState }>({ key, state: null });
  const allowLarge = attempt.key === key && attempt.allowLarge;

  useEffect(() => {
    let cancelled = false;
    let release: (() => void) | undefined;
    haloMatrix.openMedia({ ...(JSON.parse(key) as MediaRequest), allowLarge }).then(
      (opened) => {
        if (cancelled) return opened.release();
        release = opened.release;
        setLoaded({ key, state: { opened } });
      },
      (err: unknown) => {
        if (!cancelled) setLoaded({ key, state: { error: err instanceof MediaError ? err.code : 'unavailable' } });
      },
    );
    return () => {
      cancelled = true;
      release?.();
    };
  }, [key, allowLarge, attempt.count]);

  return {
    state: loaded.key === key ? loaded.state : null,
    load(options?: { allowLarge: boolean }) {
      setLoaded({ key, state: null });
      setAttempt({ key, count: attempt.count + 1, allowLarge, ...options });
    },
  };
}

export function MediaAttachment({ media, ...rest }: MediaAttachmentProps) {
  if (!media) return <span className="text-sm">{rest.body}</span>;
  return <LoadedAttachment media={media} {...rest} />;
}

function LoadedAttachment({ msgtype, media, body, mimetype, size }: MediaAttachmentProps & { media: MediaSource }) {
  const { state, load } = useMedia({ source: media, mimetype, size });
  const [lightbox, setLightbox] = useState(false);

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
            <div className="h-36 w-48 animate-pulse rounded-[var(--halo-radius-medium)] bg-[var(--halo-secondary-bg)] flex items-center justify-center text-xs text-[var(--halo-text-secondary)]">
              Loading image…
            </div>
          )}
        </div>
        {lightbox && blobUrl && (
          <div
            role="dialog"
            aria-label={body}
            onClick={() => setLightbox(false)}
            className="fixed inset-0 z-50 flex items-center justify-center bg-[var(--halo-media-backdrop)]/92 p-4"
          >
            <button
              type="button"
              onClick={() => setLightbox(false)}
              aria-label="Close image preview"
              className="absolute top-4 right-4 rounded-full bg-[var(--halo-media-overlay-bg)] p-2 text-[var(--halo-media-overlay-fg)] cursor-pointer"
            >
              <X className="h-5 w-5" />
            </button>
            <img
              src={blobUrl}
              alt={body}
              className="max-h-[90vh] max-w-[92vw] object-contain rounded-lg"
              onClick={(e) => e.stopPropagation()}
            />
          </div>
        )}
      </>
    );
  }

  if (shows('video') && blobUrl) {
    return (
      <video
        src={blobUrl}
        controls
        className="mt-1 max-h-72 max-w-full rounded-[var(--halo-radius-medium)] bg-black"
      />
    );
  }

  if (shows('audio') && blobUrl) {
    return <audio src={blobUrl} controls className="mt-1 max-w-full" />;
  }

  const sizeLabel = size ? formatSize(size) : mimetype ?? 'File';
  const card =
    'mt-1 flex items-center gap-2.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-3 py-2 text-xs';

  if (blobUrl) {
    return (
      <a href={blobUrl} download={body} className={cn(card, 'hover:border-[var(--halo-accent)] transition-colors')}>
        <FileText className="h-4 w-4 shrink-0 text-[var(--halo-accent)]" />
        <div className="min-w-0 flex-1">
          <div className="truncate font-medium">{body}</div>
          <div className="text-[11px] text-[var(--halo-text-secondary)]">{sizeLabel}</div>
        </div>
        <Download className="h-3.5 w-3.5 shrink-0 text-[var(--halo-text-secondary)]" />
      </a>
    );
  }

  return (
    <div className={card}>
      <FileText className="h-4 w-4 shrink-0 text-[var(--halo-text-secondary)]" />
      <div className="min-w-0 flex-1">
        <div className="truncate font-medium">{body}</div>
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
  );
}
