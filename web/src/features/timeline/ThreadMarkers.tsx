import { MessagesSquare } from 'lucide-react';

const style = 'flex items-center gap-1 px-1 text-[11px] text-[var(--halo-text-secondary)]';
const interactiveStyle = 'hover:text-[var(--halo-accent)] hover:underline cursor-pointer';

/** Above a message that is a reply in a thread. Opens that thread when `onClick` is provided. */
export function InThread({ onClick }: { onClick?: () => void }) {
  if (onClick) {
    return (
      <button type="button" onClick={onClick} className={`mb-0.5 ${style} ${interactiveStyle}`}>
        <MessagesSquare className="h-3 w-3 shrink-0" aria-hidden /> In thread
      </button>
    );
  }
  return (
    <span className={`mb-0.5 ${style}`}>
      <MessagesSquare className="h-3 w-3 shrink-0" aria-hidden /> In thread
    </span>
  );
}

/** Under the message that started a thread. Opens the thread panel when `onClick` is provided. */
export function ThreadReplies({ count, onClick }: { count: number; onClick?: () => void }) {
  const label = `${count} ${count === 1 ? 'reply' : 'replies'} in thread`;
  if (onClick) {
    return (
      <button type="button" onClick={onClick} className={`mt-1 font-medium ${style} ${interactiveStyle}`}>
        <MessagesSquare className="h-3 w-3 shrink-0" aria-hidden /> {label}
      </button>
    );
  }
  return (
    <span className={`mt-1 font-medium ${style}`}>
      <MessagesSquare className="h-3 w-3 shrink-0" aria-hidden /> {label}
    </span>
  );
}
