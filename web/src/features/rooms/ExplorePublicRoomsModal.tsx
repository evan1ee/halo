import { useState } from 'react';
import { Compass, Search } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { useMatrixStore } from '@/stores/matrixStore';

interface PublicRoomChunk {
  room_id: string;
  name?: string;
  topic?: string;
  canonical_alias?: string;
  num_joined_members: number;
  room_type?: string;
}

interface ExplorePublicRoomsModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function ExplorePublicRoomsModal({ open, onOpenChange }: ExplorePublicRoomsModalProps) {
  const { refreshRooms, selectRoom } = useMatrixStore();
  const [term, setTerm] = useState('');
  const [server, setServer] = useState('');
  const [results, setResults] = useState<PublicRoomChunk[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSearch() {
    const client = haloMatrix.getClient();
    if (!client) return;
    setBusy(true);
    setError(null);
    try {
      const resp = await client.publicRooms({
        server: server.trim() || undefined,
        limit: 30,
        filter: term.trim() ? { generic_search_term: term.trim() } : undefined,
      });
      setResults((resp.chunk as PublicRoomChunk[]).filter((r) => r.room_type !== 'm.space'));
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not fetch public rooms.');
    } finally {
      setBusy(false);
    }
  }

  async function handleJoin(roomIdOrAlias: string) {
    setBusy(true);
    try {
      const id = await haloMatrix.joinRoom(roomIdOrAlias);
      await refreshRooms();
      await selectRoom(id);
      onOpenChange(false);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not join room.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,560px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Compass className="h-5 w-5 text-[var(--halo-accent)]" /> Explore Public Rooms
          </DialogTitle>
          <DialogDescription>Search your homeserver or another federated Matrix server.</DialogDescription>
        </DialogHeader>

        <div className="space-y-3 text-xs">
          <div className="flex gap-2">
            <Input
              value={term}
              onChange={(e) => setTerm(e.target.value)}
              onKeyDown={(e) => e.key === 'Enter' && void handleSearch()}
              placeholder="Search public rooms…"
              className="flex-1 text-xs"
            />
            <Input
              value={server}
              onChange={(e) => setServer(e.target.value)}
              placeholder="Server (optional)"
              className="w-36 text-xs"
            />
            <Button variant="accent" size="compact" disabled={busy} onClick={() => void handleSearch()}>
              <Search className="h-3.5 w-3.5" />
            </Button>
          </div>
          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
          <div className="divide-y divide-[var(--halo-border)] rounded-lg border border-[var(--halo-border)] max-h-80 overflow-y-auto">
            {results.length === 0 ? (
              <p className="py-8 text-center text-[var(--halo-text-secondary)]">Search to browse public rooms.</p>
            ) : (
              results.map((r) => (
                <div key={r.room_id} className="flex items-center justify-between gap-2 px-3 py-2.5">
                  <div className="min-w-0 flex-1">
                    <div className="font-semibold truncate">{r.name || r.canonical_alias || r.room_id}</div>
                    {r.topic && <div className="text-[11px] text-[var(--halo-text-secondary)] truncate">{r.topic}</div>}
                    <div className="text-[10px] text-[var(--halo-text-secondary)]">
                      {r.num_joined_members.toLocaleString()} members
                    </div>
                  </div>
                  <Button size="small" variant="accent" disabled={busy} onClick={() => void handleJoin(r.canonical_alias ?? r.room_id)}>
                    Join
                  </Button>
                </div>
              ))
            )}
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
