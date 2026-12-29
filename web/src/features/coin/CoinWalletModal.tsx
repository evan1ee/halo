import { useEffect, useState } from 'react';
import { Coins, Lock } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import { COIN_EVENT_TYPES, formatCoinAmount } from '@/domain/coin/protocol';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

interface CoinWalletRow {
  roomId: string;
  roomName: string;
  code: string;
  myBalance: string | null;
  status: string;
  isEncrypted: boolean;
}

interface CoinWalletModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function CoinWalletModal({ open, onOpenChange }: CoinWalletModalProps) {
  const myUserId = useAuthStore((s) => s.session?.userId ?? '');
  const { coinHistory, selectRoom } = useMatrixStore();
  const [rows, setRows] = useState<CoinWalletRow[]>([]);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!open) return;
    const client = haloMatrix.getClient();
    if (!client) return;
    let active = true;
    const load = async () => {
      setLoading(true);
      try {
        const discovered: CoinWalletRow[] = [];
        for (const room of client.getRooms()) {
          if (room.getMyMembership() !== 'join') continue;
          const markers = room.currentState.getStateEvents(COIN_EVENT_TYPES.ledgerMarker);
          if (markers.length === 0) continue;
          const isEncrypted = client.isRoomEncrypted(room.roomId);
          let code = 'COIN';
          let status = 'Discovered';
          let myBalance: string | null = null;
          if (isEncrypted && coinHistory) {
            const view = await coinHistory.view(room.roomId).catch(() => null);
            if (view?.ledger) {
              code = view.ledger.currency.code;
              status = view.ledger.status;
              if (view.ledger.status !== 'incomplete' && view.ledger.status !== 'rebuilding') {
                const bal = view.ledger.balances.get(myUserId) ?? 0;
                myBalance = formatCoinAmount(bal, view.ledger.currency);
              }
            }
          }
          discovered.push({
            roomId: room.roomId,
            roomName: room.name || room.roomId,
            code,
            myBalance,
            status,
            isEncrypted,
          });
        }
        if (active) setRows(discovered);
      } finally {
        if (active) setLoading(false);
      }
    };
    void load();
    return () => {
      active = false;
    };
  }, [open, coinHistory, myUserId]);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,540px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Coins className="h-5 w-5 text-[var(--halo-warning)]" /> Halo Coin Wallet
          </DialogTitle>
          <DialogDescription>
            Every encrypted chat with a discovered Halo Coin ledger (`one.mbm.halo.coin.ledger`).
          </DialogDescription>
        </DialogHeader>

        {loading ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">Scanning encrypted rooms…</p>
        ) : rows.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">
            No Halo Coin ledgers found across your chats yet. Open any encrypted chat and tap Coin to initialize one.
          </p>
        ) : (
          <div className="space-y-2">
            {rows.map((row) => (
              <button
                key={row.roomId}
                type="button"
                onClick={() => {
                  void selectRoom(row.roomId);
                  onOpenChange(false);
                }}
                className="w-full flex items-center justify-between gap-3 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3.5 py-2.5 text-left hover:border-[var(--halo-accent)] transition-colors cursor-pointer"
              >
                <div className="min-w-0">
                  <div className="font-semibold text-sm flex items-center gap-1.5 truncate">
                    {row.isEncrypted && <Lock className="h-3 w-3 text-[var(--halo-success)] shrink-0" />}
                    <span className="truncate">{row.roomName}</span>
                  </div>
                  <div className="text-[11px] text-[var(--halo-text-secondary)] capitalize">
                    {row.code} · {row.status}
                  </div>
                </div>
                <div className="shrink-0 text-right">
                  {row.myBalance ? (
                    <span className="font-semibold text-sm tabular-nums">{row.myBalance}</span>
                  ) : (
                    <HaloPill tone="warning">Open to sync</HaloPill>
                  )}
                </div>
              </button>
            ))}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
