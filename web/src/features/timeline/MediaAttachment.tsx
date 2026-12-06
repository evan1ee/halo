import { useEffect, useState } from 'react';
import { Download, FileText, X } from 'lucide-react';
import { haloMatrix } from '@/matrix/client';

interface MediaAttachmentProps {
  msgtype: string;
  mxcUrl?: string;
  body: string;
  mimetype?: string;
  size?: number;
}

export function MediaAttachment({ msgtype, mxcUrl, body, mimetype, size }: MediaAttachmentProps) {
  const [blobUrl, setBlobUrl] = useState<string | null>(null);
  const [lightbox, setLightbox] = useState(false);

  useEffect(() => {
    let cancelled = false;
    if (!mxcUrl) return;
    void haloMatrix.fetchAuthenticatedMedia(mxcUrl).then((url) => {
      if (!cancelled) setBlobUrl(url);
    });
    return () => {
      cancelled = true;
    };
  }, [mxcUrl]);

  if (!mxcUrl) return <span className="text-sm">{body}</span>;

  if (msgtype === 'm.image') {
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

  if (msgtype === 'm.video' && blobUrl) {
    return (
      <video
        src={blobUrl}
        controls
        className="mt-1 max-h-72 max-w-full rounded-[var(--halo-radius-medium)] bg-black"
      />
    );
  }

  if (msgtype === 'm.audio' && blobUrl) {
    return <audio src={blobUrl} controls className="mt-1 max-w-full" />;
  }

  const sizeLabel = size ? `${(size / 1024).toFixed(1)} KB` : mimetype ?? 'File';

  return (
    <a
      href={blobUrl ?? '#'}
      download={body}
      className="mt-1 flex items-center gap-2.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-3 py-2 text-xs hover:border-[var(--halo-accent)] transition-colors"
    >
      <FileText className="h-4 w-4 shrink-0 text-[var(--halo-accent)]" />
      <div className="min-w-0 flex-1">
        <div className="truncate font-medium">{body}</div>
        <div className="text-[11px] text-[var(--halo-text-secondary)]">{sizeLabel}</div>
      </div>
      <Download className="h-3.5 w-3.5 shrink-0 text-[var(--halo-text-secondary)]" />
    </a>
  );
}
