import { ExternalLink, MapPin } from 'lucide-react';
import { formatCoordinates, mapLink, type SharedLocation } from '@/domain/location';
import { cn } from '@/lib/utils';
import type { TimelineItem } from '@/matrix/timeline';

/**
 * A shared place. It shows no map: loading one would tell the map's server where the sender was, and who reads it, before anyone
 * asked for it. Only a click opens one.
 */
export function LocationCard({ location, sendStatus }: { location: SharedLocation; sendStatus: TimelineItem['sendStatus'] }) {
  return (
    <a
      href={mapLink(location)}
      target="_blank"
      rel="noopener noreferrer"
      title="Opens OpenStreetMap in a new tab"
      className={cn(
        'flex w-72 max-w-full items-center gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-3 hover:border-[var(--halo-accent)] transition-colors',
        sendStatus === 'sending' && 'opacity-70 border-dashed',
        sendStatus === 'failed' && 'border-[var(--halo-danger)]',
      )}
    >
      <MapPin className="h-6 w-6 shrink-0 text-[var(--halo-danger)]" aria-hidden />
      <span className="min-w-0 flex-1">
        <span className="block truncate text-sm font-semibold">{location.title}</span>
        <span className="block truncate text-[11px] tabular-nums text-[var(--halo-text-secondary)]">{formatCoordinates(location)}</span>
        <span className="block text-[11px] text-[var(--halo-accent)]">Open in OpenStreetMap</span>
      </span>
      <ExternalLink className="h-3.5 w-3.5 shrink-0 text-[var(--halo-text-secondary)]" aria-hidden />
    </a>
  );
}
