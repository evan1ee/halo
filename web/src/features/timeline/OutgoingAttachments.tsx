import { AlertCircle, Loader2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { useOutgoingAttachments } from '@/stores/outgoingAttachments';

/** Files on their way to this room, above the composer: visibly unconfirmed until the server has them. */
export function OutgoingAttachments({ roomId }: { roomId: string }) {
  const { items, retry, dismiss } = useOutgoingAttachments();
  const own = items.filter((item) => item.roomId === roomId);
  if (own.length === 0) return null;

  return (
    <ul className="mb-2 space-y-1.5" aria-label="Files being sent">
      {own.map((item) => (
        <li
          key={item.id}
          className="flex items-center gap-2 rounded-lg border border-dashed border-[var(--halo-border-strong)] bg-[var(--halo-bg-primary)] px-3 py-1.5 text-xs"
        >
          {item.error ? (
            <AlertCircle className="h-3.5 w-3.5 shrink-0 text-[var(--halo-danger)]" aria-hidden />
          ) : (
            <Loader2 className="h-3.5 w-3.5 shrink-0 animate-spin motion-reduce:animate-none text-[var(--halo-text-secondary)]" aria-hidden />
          )}
          <div className="min-w-0 flex-1">
            <div className="truncate font-medium">{item.name}</div>
            {item.error ? (
              <div role="alert" className="text-[var(--halo-danger)]">{item.error}</div>
            ) : (
              <div role="status" className="text-[var(--halo-text-secondary)]">Sending…</div>
            )}
          </div>
          {item.error && (
            <>
              {item.canRetry && (
                <Button variant="ghost" size="small" onClick={() => retry(item.id)}>Retry</Button>
              )}
              <Button variant="ghost" size="small" onClick={() => dismiss(item.id)}>Dismiss</Button>
            </>
          )}
        </li>
      ))}
    </ul>
  );
}
