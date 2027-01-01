import { useEffect, useState } from 'react';
import { GLOBAL_APPEARANCE_ROOM_ID, type BackgroundConfig } from '@/domain/appearance';
import { HaloStorage } from '@/storage/haloDb';

/** The background chosen for this chat, else the one for every chat. Follows changes made while it is open. */
export function useRoomBackground(userId: string | undefined, roomId: string | null): BackgroundConfig | undefined {
  const key = userId && roomId ? `${userId} ${roomId}` : null;
  const [loaded, setLoaded] = useState<{ key: string; background?: BackgroundConfig } | null>(null);

  useEffect(() => {
    if (!userId || !roomId) return;
    let active = true;
    const load = () => {
      void Promise.all([
        HaloStorage.getRoomAppearance(userId, roomId),
        HaloStorage.getRoomAppearance(userId, GLOBAL_APPEARANCE_ROOM_ID),
      ]).then(([roomRec, globalRec]) => {
        if (active) setLoaded({ key: `${userId} ${roomId}`, background: (roomRec?.background ?? globalRec?.background) as BackgroundConfig | undefined });
      });
    };
    load();
    const onChange = (e: Event) => {
      const changed = (e as CustomEvent<{ roomId?: string }>).detail?.roomId;
      if (!changed || changed === roomId || changed === GLOBAL_APPEARANCE_ROOM_ID) load();
    };
    window.addEventListener('halo:room-appearance', onChange);
    return () => {
      active = false;
      window.removeEventListener('halo:room-appearance', onChange);
    };
  }, [userId, roomId]);

  // The last chat's picture is never shown behind this one while its own loads.
  return loaded !== null && loaded.key === key ? loaded.background : undefined;
}
