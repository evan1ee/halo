import { useEffect, useState } from 'react';
import { Copy, MessageSquare, Share2 } from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { formatStatusExpiryText } from '@/domain/emojiStatus';
import { buildMatrixToUrl } from '@/domain/matrixLink';
import { haloMatrix } from '@/matrix/client';
import { fetchUserMoodStatus, type UserMoodStatus } from '@/matrix/userStatus';
import { useMatrixStore } from '@/stores/matrixStore';

interface UserProfileModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  userId: string;
  displayName: string;
  avatarMxc?: string | null;
}

export function UserProfileModal({ open, onOpenChange, userId, displayName, avatarMxc }: UserProfileModalProps) {
  const { refreshRooms, selectRoom } = useMatrixStore();
  const [busy, setBusy] = useState(false);
  const [mood, setMood] = useState<UserMoodStatus | null>(null);

  const client = haloMatrix.getClient();
  const isBlocked = Boolean(client?.getIgnoredUsers()?.includes(userId));

  useEffect(() => {
    if (!open || !client) return;
    let active = true;
    void fetchUserMoodStatus(client, userId).then((res) => {
      if (active) setMood(res);
    });
    return () => {
      active = false;
    };
  }, [open, client, userId]);

  async function startDm() {
    setBusy(true);
    try {
      const roomId = await haloMatrix.createRoom({ invite: [userId], isDirect: true, encrypted: true });
      await refreshRooms();
      await selectRoom(roomId);
      onOpenChange(false);
    } finally {
      setBusy(false);
    }
  }

  async function toggleBlock() {
    if (!client) return;
    const current = client.getIgnoredUsers() ?? [];
    const next = isBlocked ? current.filter((u) => u !== userId) : [...current, userId];
    await client.setIgnoredUsers(next);
    onOpenChange(false);
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,400px)]">
        <DialogHeader>
          <div className="flex flex-col items-center gap-2 pt-2 text-center">
            <HaloAvatar name={displayName} seed={userId} mxcUrl={avatarMxc ?? null} size="lg" />
            <DialogTitle className="flex items-center gap-1.5">
              <span>{displayName}</span>
              {mood && <span className="text-lg" aria-label="Mood status">{mood.emoji}</span>}
            </DialogTitle>
            {mood?.expiresAtMs && (
              <p className="text-[11px] text-[var(--halo-text-secondary)]">
                {formatStatusExpiryText(mood.expiresAtMs)}
              </p>
            )}
            <DialogDescription className="font-mono text-[11px]">{userId}</DialogDescription>
          </div>
        </DialogHeader>
        <div className="flex flex-wrap justify-center gap-2 pt-2">
          <Button size="compact" variant="accent" disabled={busy} onClick={() => void startDm()}>
            <MessageSquare className="h-3.5 w-3.5" /> Message
          </Button>
          <Button size="compact" variant="secondary" onClick={() => void navigator.clipboard?.writeText(userId)}>
            <Copy className="h-3.5 w-3.5" /> Copy ID
          </Button>
          <Button size="compact" variant="secondary" onClick={() => void navigator.clipboard?.writeText(buildMatrixToUrl(userId))}>
            <Share2 className="h-3.5 w-3.5" /> Share
          </Button>
          <Button size="compact" variant="danger" onClick={() => void toggleBlock()}>
            {isBlocked ? 'Unblock' : 'Block'}
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
