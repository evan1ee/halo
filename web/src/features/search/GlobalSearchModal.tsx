import { useEffect, useState } from 'react';
import { Search } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { formatRelativeTime } from '@/lib/utils';
import { HaloStorage, type SearchIndexEntry } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

interface GlobalSearchModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function GlobalSearchModal({ open, onOpenChange }: GlobalSearchModalProps) {
  const { session } = useAuthStore();
  const { rooms, selectRoom } = useMatrixStore();
  const [query, setQuery] = useState('');
  const [results, setResults] = useState<SearchIndexEntry[]>([]);

  useEffect(() => {
    if (!open || !session?.userId) return;
    const trimmed = query.trim();
    if (!trimmed) return;
    const timer = setTimeout(() => {
      void HaloStorage.searchMessages(session.userId, trimmed, { limit: 40 }).then(setResults);
    }, 120);
    return () => clearTimeout(timer);
  }, [open, query, session?.userId]);

  const displayedResults = query.trim() ? results : [];
  const roomNameById = new Map(rooms.map((r) => [r.roomId, r.name]));

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,560px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Search className="h-5 w-5 text-[var(--halo-accent)]" /> Search Messages
          </DialogTitle>
          <DialogDescription>
            Client-side search across decrypted messages stored in your local derived index.
          </DialogDescription>
        </DialogHeader>

        <Input
          autoFocus
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          placeholder="Search messages across rooms…"
        />

        <div className="mt-3 max-h-80 overflow-y-auto space-y-1.5">
          {query.trim() && displayedResults.length === 0 && (
            <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">
              No matching messages found in indexed rooms.
            </p>
          )}
          {displayedResults.map((r) => (
            <button
              key={r.key}
              type="button"
              onClick={() => {
                void selectRoom(r.roomId);
                onOpenChange(false);
              }}
              className="w-full rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3.5 py-2.5 text-left hover:border-[var(--halo-accent)] transition-colors cursor-pointer"
            >
              <div className="flex items-center justify-between gap-2 text-[11px] text-[var(--halo-text-secondary)]">
                <span className="font-semibold text-[var(--halo-text-primary)] truncate">
                  {roomNameById.get(r.roomId) ?? r.roomId}
                </span>
                <span>{formatRelativeTime(r.timestamp)}</span>
              </div>
              <div className="text-xs text-[var(--halo-text-secondary)] truncate mt-0.5">
                {r.sender.split(':')[0]}: <span className="text-[var(--halo-text-primary)]">{r.body}</span>
              </div>
            </button>
          ))}
        </div>
      </DialogContent>
    </Dialog>
  );
}
