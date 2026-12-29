import { useEffect, useState } from 'react';
import { CheckSquare, Receipt } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import { HaloStorage, type IndexedListLedgerEntry } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

interface ListsCollectionModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function ListsCollectionModal({ open, onOpenChange }: ListsCollectionModalProps) {
  const userId = useAuthStore((s) => s.session?.userId ?? '');
  const { rooms, selectRoom } = useMatrixStore();
  const [entries, setEntries] = useState<IndexedListLedgerEntry[]>([]);
  const [filter, setFilter] = useState<'all' | 'list' | 'ledger'>('all');

  useEffect(() => {
    if (!open || !userId) return;
    let active = true;
    void HaloStorage.listListLedgers(userId).then((rows) => {
      if (active) setEntries(rows);
    });
    return () => {
      active = false;
    };
  }, [open, userId]);

  const roomNameById = new Map(rooms.map((r) => [r.roomId, r.name]));
  const filtered = entries.filter((e) => filter === 'all' || e.kind === filter);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,540px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <CheckSquare className="h-5 w-5 text-[var(--halo-accent)]" /> Lists &amp; Expenses
          </DialogTitle>
          <DialogDescription>Shared to-dos, checklists, and expense ledgers across opened chats.</DialogDescription>
        </DialogHeader>

        <div className="flex gap-1.5 mb-3">
          {(['all', 'list', 'ledger'] as const).map((f) => (
            <Button key={f} size="small" variant={filter === f ? 'accent' : 'secondary'} onClick={() => setFilter(f)} className="capitalize">
              {f === 'all' ? 'All' : f === 'list' ? 'To-dos' : 'Expenses'}
            </Button>
          ))}
        </div>

        {filtered.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">
            No lists or ledgers indexed yet. Open rooms containing shared lists or ledgers.
          </p>
        ) : (
          <div className="space-y-2">
            {filtered.map((e) => (
              <button
                key={e.key}
                type="button"
                onClick={() => {
                  void selectRoom(e.roomId);
                  onOpenChange(false);
                }}
                className="w-full flex items-center justify-between gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3.5 py-2.5 text-left hover:border-[var(--halo-accent)] cursor-pointer"
              >
                <div className="min-w-0">
                  <div className="font-semibold text-sm flex items-center gap-1.5 truncate">
                    {e.kind === 'list' ? (
                      <CheckSquare className="h-3.5 w-3.5 text-[var(--halo-accent)] shrink-0" />
                    ) : (
                      <Receipt className="h-3.5 w-3.5 text-[var(--halo-warning)] shrink-0" />
                    )}
                    <span className="truncate">{e.title}</span>
                  </div>
                  <div className="text-[11px] text-[var(--halo-text-secondary)] truncate">
                    {roomNameById.get(e.roomId) ?? e.roomId}
                  </div>
                </div>
                <HaloPill tone={e.closed ? 'neutral' : 'accent'}>
                  {e.kind === 'list'
                    ? `${e.openItemCount} open`
                    : `${e.totalItemCount} entr${e.totalItemCount === 1 ? 'y' : 'ies'}`}
                </HaloPill>
              </button>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
