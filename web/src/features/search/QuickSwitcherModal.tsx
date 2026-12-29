import { useMemo, useState } from 'react';
import { Grid, Search, Settings } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { useMatrixStore } from '@/stores/matrixStore';

interface QuickSwitcherModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onOpenSearch: () => void;
  onOpenServices: () => void;
  onOpenSettings: () => void;
}

export function QuickSwitcherModal({
  open,
  onOpenChange,
  onOpenSearch,
  onOpenServices,
  onOpenSettings,
}: QuickSwitcherModalProps) {
  const { rooms, selectRoom } = useMatrixStore();
  const [query, setQuery] = useState('');

  const matchingRooms = useMemo(() => {
    const q = query.trim().toLowerCase();
    const joined = rooms.filter((r) => r.membership === 'joined');
    if (!q) return joined.slice(0, 8);
    return joined.filter((r) => r.name.toLowerCase().includes(q) || r.roomId.toLowerCase().includes(q)).slice(0, 12);
  }, [rooms, query]);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)]">
        <DialogHeader>
          <DialogTitle>Quick Switcher</DialogTitle>
          <DialogDescription>Jump to any chat, Services, Settings, or message search.</DialogDescription>
        </DialogHeader>

        <Input
          autoFocus
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          placeholder="Type a room name or action…"
          className="text-sm"
        />

        <div className="mt-2 space-y-1 max-h-72 overflow-y-auto text-xs">
          <button
            type="button"
            onClick={() => {
              onOpenChange(false);
              onOpenSearch();
            }}
            className="w-full flex items-center gap-2.5 rounded-lg px-3 py-2 text-left hover:bg-[var(--halo-secondary-bg)] cursor-pointer"
          >
            <Search className="h-4 w-4 text-[var(--halo-accent)]" /> Search all messages…
          </button>
          <button
            type="button"
            onClick={() => {
              onOpenChange(false);
              onOpenServices();
            }}
            className="w-full flex items-center gap-2.5 rounded-lg px-3 py-2 text-left hover:bg-[var(--halo-secondary-bg)] cursor-pointer"
          >
            <Grid className="h-4 w-4 text-[var(--halo-accent)]" /> Open Services Hub
          </button>
          <button
            type="button"
            onClick={() => {
              onOpenChange(false);
              onOpenSettings();
            }}
            className="w-full flex items-center gap-2.5 rounded-lg px-3 py-2 text-left hover:bg-[var(--halo-secondary-bg)] cursor-pointer"
          >
            <Settings className="h-4 w-4 text-[var(--halo-accent)]" /> Settings &amp; Security
          </button>

          {matchingRooms.length > 0 && (
            <div className="pt-2 border-t border-[var(--halo-border)] space-y-0.5">
              <div className="px-3 pb-1 text-[10px] font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
                Chats
              </div>
              {matchingRooms.map((r) => (
                <button
                  key={r.roomId}
                  type="button"
                  onClick={() => {
                    void selectRoom(r.roomId);
                    onOpenChange(false);
                  }}
                  className="w-full flex items-center justify-between gap-2 rounded-lg px-3 py-2 text-left hover:bg-[var(--halo-secondary-bg)] cursor-pointer"
                >
                  <span className="font-medium truncate">{r.name}</span>
                  {r.readState.hasUnread && <span className="h-2 w-2 rounded-full bg-[var(--halo-accent)]" />}
                </button>
              ))}
            </div>
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}
