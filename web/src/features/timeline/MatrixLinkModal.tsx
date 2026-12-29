import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import type { MatrixLinkTarget } from '@/domain/matrixLink';
import { haloMatrix } from '@/matrix/client';
import { useMatrixStore } from '@/stores/matrixStore';

interface MatrixLinkModalProps {
  target: MatrixLinkTarget | null;
  onClose: () => void;
}

export function MatrixLinkModal({ target, onClose }: MatrixLinkModalProps) {
  const { refreshRooms, selectRoom } = useMatrixStore();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  if (!target) return null;

  async function handleConfirm() {
    if (!target) return;
    setBusy(true);
    setError(null);
    try {
      if (target.kind === 'room') {
        const roomId = await haloMatrix.joinRoom(target.roomIdOrAlias);
        await refreshRooms();
        await selectRoom(roomId);
      } else {
        const roomId = await haloMatrix.createRoom({ invite: [target.userId], isDirect: true, encrypted: true });
        await refreshRooms();
        await selectRoom(roomId);
      }
      onClose();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not open link.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open onOpenChange={(open) => !open && onClose()}>
      <DialogContent className="w-[min(94vw,420px)]">
        <DialogHeader>
          <DialogTitle>{target.kind === 'room' ? 'Join Room?' : 'Start Direct Chat?'}</DialogTitle>
          <DialogDescription>
            {target.kind === 'room' ? target.roomIdOrAlias : target.userId}
          </DialogDescription>
        </DialogHeader>
        {error && <p role="alert" className="text-xs text-[var(--halo-danger)]">{error}</p>}
        <div className="flex justify-end gap-2 pt-2">
          <Button variant="secondary" size="compact" onClick={onClose}>Cancel</Button>
          <Button variant="accent" size="compact" disabled={busy} onClick={() => void handleConfirm()}>
            {target.kind === 'room' ? 'Join' : 'Start Chat'}
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
