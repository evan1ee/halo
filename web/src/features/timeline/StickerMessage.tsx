import { Sticker } from 'lucide-react';
import { Button } from '@/components/ui/button';
import type { MediaSource } from '@/matrix/attachments';
import { stickerName } from '@/matrix/timeline';
import { useMedia } from './useMedia';

interface StickerMessageProps {
  media?: MediaSource;
  body: string;
  mimetype?: string;
  size?: number;
}

/** A sticker: its picture, without a bubble. */
export function StickerMessage({ media, ...rest }: StickerMessageProps) {
  if (!media) return <Missing name={stickerName(rest.body)} reason="This sticker can't be shown." />;
  return <LoadedSticker media={media} {...rest} />;
}

function LoadedSticker({ media, body, mimetype, size }: StickerMessageProps & { media: MediaSource }) {
  const { state, load } = useMedia({ source: media, mimetype, size });
  const name = stickerName(body);
  const label = name ? `Sticker: ${name}` : 'Sticker';

  if (!state) {
    return (
      <div role="status" aria-label={`${label}, loading`} className="h-40 w-40 animate-pulse motion-reduce:animate-none rounded-[var(--halo-radius-medium)] bg-[var(--halo-secondary-bg)]" />
    );
  }
  if ('error' in state) {
    if (state.error === 'undecryptable') return <Missing name={name} reason="This sticker couldn't be decrypted." />;
    if (state.error === 'needsConfirmation') {
      return <Missing name={name} reason="This sticker is a large file." action="Load" onAction={() => load({ allowLarge: true })} />;
    }
    return <Missing name={name} reason="This sticker couldn't be loaded." action="Retry" onAction={() => load()} />;
  }
  // The sender picks the type: anything but a known picture type isn't shown (`safeMediaType`).
  if (!state.opened.type.startsWith('image/')) return <Missing name={name} reason="This sticker can't be shown." />;
  return <img src={state.opened.url} alt={label} title={name ?? undefined} className="h-40 w-40 object-contain" />;
}

function Missing({ name, reason, action, onAction }: { name: string | null; reason: string; action?: string; onAction?: () => void }) {
  return (
    <div className="flex items-center gap-2.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] px-3 py-2 text-xs">
      <Sticker className="h-4 w-4 shrink-0 text-[var(--halo-text-secondary)]" aria-hidden />
      <div className="min-w-0 flex-1">
        <div className="truncate font-medium">{name ?? 'Sticker'}</div>
        <div className="text-[11px] text-[var(--halo-text-secondary)]">{reason}</div>
      </div>
      {action && <Button variant="ghost" size="small" onClick={onAction}>{action}</Button>}
    </div>
  );
}
