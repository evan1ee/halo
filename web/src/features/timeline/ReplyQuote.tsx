import { cn } from '@/lib/utils';
import type { TimelineItem } from '@/matrix/timeline';

/** The message a reply is to. */
export function ReplyQuote({ preview, className }: { preview: NonNullable<TimelineItem['replyPreview']>; className?: string }) {
  return (
    <div className={cn('max-w-full rounded-lg bg-[var(--halo-bubble-quote)] border-l-2 border-[var(--halo-accent)] px-2.5 py-1 text-xs', className)}>
      <div className="font-semibold text-[11px]">{preview.sender}</div>
      <div className="truncate text-[var(--halo-text-secondary)]">{preview.body}</div>
    </div>
  );
}
