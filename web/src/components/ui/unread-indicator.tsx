import type { Confidence, DisplayCount } from '@/domain/readState';
import { cn } from '@/lib/utils';

interface UnreadIndicatorProps {
  display: DisplayCount;
  confidence: Confidence;
  className?: string;
}

/**
 * Honest UI unread indicator matching iOS HaloDesignSystem:
 * - Mention badge (`@n`): magenta-rose (`--halo-mention`)
 * - Exact count: burnt orange (`--halo-attention`)
 * - Approximate unread: dot with outer ring so unconfirmed/approximate state is visually distinct
 */
export function UnreadIndicator({ display, confidence, className }: UnreadIndicatorProps) {
  if (display.kind === 'none') return null;

  if (display.kind === 'mentions') {
    return (
      <span
        title={`${display.value} mention${display.value === 1 ? '' : 's'}`}
        className={cn(
          'inline-flex min-w-[20px] h-5 items-center justify-center rounded-full px-1.5 text-[11px] font-semibold bg-[var(--halo-mention)] text-[var(--halo-on-mention)]',
          confidence === 'approximate' && 'ring-2 ring-[var(--halo-mention)]/35',
          className,
        )}
      >
        @{display.value > 99 ? '99+' : display.value}
      </span>
    );
  }

  if (display.kind === 'count') {
    return (
      <span
        title={`${display.value} unread`}
        className={cn(
          'inline-flex min-w-[20px] h-5 items-center justify-center rounded-full px-1.5 text-[11px] font-semibold bg-[var(--halo-attention)] text-[var(--halo-on-attention)]',
          className,
        )}
      >
        {display.value > 99 ? '99+' : display.value}
      </span>
    );
  }

  return (
    <span
      title={confidence === 'approximate' ? 'Approximate unread messages' : 'Unread'}
      className={cn(
        'inline-block h-2.5 w-2.5 rounded-full bg-[var(--halo-attention)]',
        confidence === 'approximate' && 'ring-3 ring-[var(--halo-attention)]/30',
        className,
      )}
    />
  );
}
