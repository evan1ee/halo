import { useEffect, useState } from 'react';
import type { BackgroundConfig } from '@/domain/appearance';
import { HaloStorage } from '@/storage/haloDb';

/** What was chosen for one chat, or for all of them (`GLOBAL_APPEARANCE_ROOM_ID`); null when nothing was. */
export function useSavedBackground(userId: string, roomId: string) {
  const [background, setBackground] = useState<BackgroundConfig | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (!userId) return;
    let active = true;
    void HaloStorage.getRoomAppearance(userId, roomId).then((rec) => {
      if (active) setBackground(rec?.background ?? null);
    });
    return () => {
      active = false;
    };
  }, [userId, roomId]);

  function save(next: BackgroundConfig | null) {
    if (!userId) return;
    setBackground(next);
    setError(null);
    const saved = next
      ? HaloStorage.saveRoomAppearance({ userId, roomId, background: next, updatedAt: Date.now() })
      : HaloStorage.deleteRoomAppearance(userId, roomId);
    saved.then(
      () => window.dispatchEvent(new CustomEvent('halo:room-appearance', { detail: { roomId } })),
      () => setError('The background couldn’t be saved in this browser.'),
    );
  }

  return { background, save, error };
}
