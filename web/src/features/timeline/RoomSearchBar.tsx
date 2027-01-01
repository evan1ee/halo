import { useEffect, useState } from 'react';
import { ChevronDown, ChevronUp, Search, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { HaloStorage, type SearchIndexEntry } from '@/storage/haloDb';

interface RoomSearchBarProps {
  userId: string;
  roomId: string;
  onJump: (eventId: string) => void;
  onClose: () => void;
}

export function RoomSearchBar({ userId, roomId, onJump, onClose }: RoomSearchBarProps) {
  const [query, setQuery] = useState('');
  const [matches, setMatches] = useState<SearchIndexEntry[]>([]);
  const [index, setIndex] = useState(0);

  useEffect(() => {
    const trimmed = query.trim();
    if (!trimmed) return;
    let active = true;
    const timer = window.setTimeout(() => {
      void HaloStorage.searchMessages(userId, trimmed, { roomId, limit: 100 }).then((rows) => {
        if (!active) return;
        setMatches(rows);
        setIndex(0);
        if (rows[0]) onJump(rows[0].eventId);
      });
    }, 120);
    return () => {
      active = false;
      window.clearTimeout(timer);
    };
  }, [userId, roomId, query, onJump]);

  const activeMatches = query.trim() ? matches : [];

  function step(delta: number) {
    if (activeMatches.length === 0) return;
    const next = (index + delta + activeMatches.length) % activeMatches.length;
    setIndex(next);
    const hit = activeMatches[next];
    if (hit) onJump(hit.eventId);
  }

  return (
    <div className="halo-panel flex items-center gap-2 rounded-full py-1.5 pr-2 pl-4">
      <Search className="h-3.5 w-3.5 text-[var(--halo-text-secondary)] shrink-0" />
      <Input
        autoFocus
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Escape') onClose();
          if (e.key === 'Enter') step(e.shiftKey ? -1 : 1);
        }}
        placeholder="Search in this chat…"
        aria-label="Search in this chat"
        className="h-8 min-w-0 flex-1 rounded-full border-transparent bg-transparent px-1 text-base md:text-sm"
      />
      {query.trim() && (
        <span className="text-[11px] text-[var(--halo-text-secondary)] tabular-nums shrink-0">
          {activeMatches.length === 0 ? '0' : `${index + 1}/${activeMatches.length}`}
        </span>
      )}
      <Button size="iconSm" variant="ghost" disabled={activeMatches.length === 0} onClick={() => step(1)} title="Older match" aria-label="Older match">
        <ChevronUp className="h-3.5 w-3.5" />
      </Button>
      <Button size="iconSm" variant="ghost" disabled={activeMatches.length === 0} onClick={() => step(-1)} title="Newer match" aria-label="Newer match">
        <ChevronDown className="h-3.5 w-3.5" />
      </Button>
      <Button size="iconSm" variant="ghost" onClick={onClose} aria-label="Close search">
        <X className="h-3.5 w-3.5" />
      </Button>
    </div>
  );
}
