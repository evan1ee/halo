import { useEffect, useState } from 'react';
import { ExternalLink } from 'lucide-react';
import type { LinkPreviewData } from '@/domain/linkPreview';
import { fetchLinkPreview } from '@/matrix/linkPreview';
import { haloMatrix } from '@/matrix/client';
import { useMedia } from './useMedia';

interface LinkPreviewCardProps {
  url: string;
  ts?: number;
}

export function LinkPreviewCard({ url, ts }: LinkPreviewCardProps) {
  const [preview, setPreview] = useState<LinkPreviewData | null>(null);

  useEffect(() => {
    const client = haloMatrix.getClient();
    if (!client) return;
    let active = true;
    void fetchLinkPreview(client, url, ts).then((data) => {
      if (active) setPreview(data);
    });
    return () => {
      active = false;
    };
  }, [url, ts]);

  if (!preview) return null;

  return (
    <a
      href={preview.url}
      target="_blank"
      rel="noopener noreferrer"
      className="mt-1.5 flex overflow-hidden rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] hover:border-[var(--halo-accent)] transition-colors max-w-[340px]"
    >
      {preview.imageMxc && <PreviewThumb mxcUrl={preview.imageMxc} />}
      <div className="min-w-0 flex-1 p-2.5 space-y-0.5 text-left">
        {preview.siteName && (
          <div className="text-[10px] font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] truncate flex items-center gap-1">
            {preview.siteName} <ExternalLink className="h-2.5 w-2.5 shrink-0" />
          </div>
        )}
        {preview.title && <div className="text-xs font-semibold line-clamp-2">{preview.title}</div>}
        {preview.description && (
          <div className="text-[11px] text-[var(--halo-text-secondary)] line-clamp-2">{preview.description}</div>
        )}
      </div>
    </a>
  );
}

function PreviewThumb({ mxcUrl }: { mxcUrl: string }) {
  const { state } = useMedia({ source: { kind: 'plain', url: mxcUrl } });
  const blobUrl = state && 'opened' in state ? state.opened.url : null;
  if (!blobUrl) return null;
  return <img src={blobUrl} alt="" className="h-20 w-20 shrink-0 object-cover" loading="lazy" />;
}
