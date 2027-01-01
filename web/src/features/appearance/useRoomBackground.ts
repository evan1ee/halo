import { useEffect, useState } from 'react';
import { GLOBAL_APPEARANCE_ROOM_ID, type BackgroundConfig } from '@/domain/appearance';
import { HaloStorage } from '@/storage/haloDb';

interface LoadedBackground {
  key: string;
  background?: BackgroundConfig;
}

const keyOf = (userId: string, roomId: string) => `${userId} ${roomId}`;

/** Only the latest: a photo is large, and each chat is preloaded again when it is opened. */
let preloaded: LoadedBackground | null = null;

async function loadRoomBackground(userId: string, roomId: string): Promise<LoadedBackground> {
  const [roomRec, globalRec] = await Promise.all([
    HaloStorage.getRoomAppearance(userId, roomId),
    HaloStorage.getRoomAppearance(userId, GLOBAL_APPEARANCE_ROOM_ID),
  ]);
  return { key: keyOf(userId, roomId), background: roomRec?.background ?? globalRec?.background };
}

/** Before a chat is opened, so that its first frame already has its background. */
export async function preloadRoomBackground(userId: string, roomId: string): Promise<void> {
  preloaded = await loadRoomBackground(userId, roomId);
}

/** The background chosen for this chat, else the one for every chat. Follows changes made while it is open. */
export function useRoomBackground(userId: string | undefined, roomId: string | null): BackgroundConfig | undefined {
  const key = userId && roomId ? keyOf(userId, roomId) : null;
  const [loaded, setLoaded] = useState<LoadedBackground | null>(null);

  useEffect(() => {
    if (!userId || !roomId) return;
    let active = true;
    const load = () => {
      void loadRoomBackground(userId, roomId).then((next) => {
        if (active) setLoaded(next);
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
  return [loaded, preloaded].find((entry) => entry !== null && entry.key === key)?.background;
}
