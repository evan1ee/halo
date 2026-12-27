import { MessagesSquare } from 'lucide-react';

const style = 'flex items-center gap-1 px-1 text-[11px] text-[var(--halo-text-secondary)]';

/** Above a message that is a reply in a thread. No link: Halo Web has no view of one thread. */
export function InThread() {
  return (
    <span className={`mb-0.5 ${style}`}>
      <MessagesSquare className="h-3 w-3 shrink-0" aria-hidden /> In thread
    </span>
  );
}

/** Under the message that started a thread. */
export function ThreadReplies({ count }: { count: number }) {
  return (
    <span className={`mt-1 font-medium ${style}`}>
      <MessagesSquare className="h-3 w-3 shrink-0" aria-hidden /> {count} {count === 1 ? 'reply' : 'replies'} in thread
    </span>
  );
}
