import { MessagesSquare } from 'lucide-react';
import { cn } from '@/lib/utils';

const style = 'flex items-center gap-1.5 text-[13px] text-[var(--halo-text-secondary)]';
const interactiveStyle = 'font-semibold text-[var(--halo-paper-ink)] hover:underline cursor-pointer';

/** Above a message that is a reply in a thread. Opens that thread when `onClick` is provided. */
export function InThread({ onClick, className }: { onClick?: () => void; className?: string }) {
  if (onClick) {
    return (
      <button type="button" onClick={onClick} className={cn('mb-0.5', style, interactiveStyle, className)}>
        <MessagesSquare className="h-4 w-4 shrink-0" aria-hidden /> In thread
      </button>
    );
  }
  return (
    <span className={cn('mb-0.5', style, className)}>
      <MessagesSquare className="h-4 w-4 shrink-0" aria-hidden /> In thread
    </span>
  );
}

/** Under the message that started a thread. Opens the thread panel when `onClick` is provided. */
export function ThreadReplies({ count, onClick, className }: { count: number; onClick?: () => void; className?: string }) {
  const label = `${count} ${count === 1 ? 'reply' : 'replies'} in thread`;
  if (onClick) {
    return (
      <button type="button" onClick={onClick} className={cn('mt-1.5', style, interactiveStyle, className)}>
        <MessagesSquare className="h-4 w-4 shrink-0" aria-hidden /> {label}
      </button>
    );
  }
  return (
    <span className={cn('mt-1.5 font-medium', style, className)}>
      <MessagesSquare className="h-4 w-4 shrink-0" aria-hidden /> {label}
    </span>
  );
}
