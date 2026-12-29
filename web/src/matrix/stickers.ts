import type { MatrixClient } from 'matrix-js-sdk';
import {
  IMAGE_PACK_REGISTRY_TYPES,
  IMAGE_PACK_STATE_TYPES,
  parseImagePack,
  parseStickerPrefs,
  STICKER_PREFS_ACCOUNT_DATA,
  STICKER_ROOMS_ACCOUNT_DATA,
  stickerRefEquals,
  type ImagePack,
  type ImagePackEntry,
  type StickerPrefs,
  type StickerRef,
} from '@/domain/stickers/imagePack';

export function loadImagePacks(client: MatrixClient, activeRoomId?: string): ImagePack[] {
  const packs: ImagePack[] = [];
  const seen = new Set<string>();

  const collectFromRoom = (roomId: string, onlyKey?: string) => {
    const room = client.getRoom(roomId);
    if (!room) return;
    for (const type of IMAGE_PACK_STATE_TYPES) {
      const events = room.currentState.getStateEvents(type);
      for (const ev of events) {
        const key = ev.getStateKey() ?? '';
        if (onlyKey !== undefined && key !== onlyKey) continue;
        const uid = `${roomId}::${key}`;
        if (seen.has(uid)) continue;
        const parsed = parseImagePack(roomId, key, ev.getContent() as Record<string, unknown>);
        if (parsed) {
          seen.add(uid);
          packs.push(parsed);
        }
      }
    }
  };

  if (activeRoomId) collectFromRoom(activeRoomId);

  for (const regType of IMAGE_PACK_REGISTRY_TYPES) {
    const ev = client.getAccountData(regType as never);
    const roomsMap = (ev?.getContent() as { rooms?: Record<string, Record<string, unknown>> } | undefined)?.rooms;
    if (!roomsMap || typeof roomsMap !== 'object') continue;
    for (const [roomId, keysObj] of Object.entries(roomsMap)) {
      if (!keysObj || typeof keysObj !== 'object') continue;
      for (const key of Object.keys(keysObj)) collectFromRoom(roomId, key);
    }
  }

  // Also include any personal hidden sticker pack rooms
  const hiddenEv = client.getAccountData(STICKER_ROOMS_ACCOUNT_DATA as never);
  const hiddenRooms = (hiddenEv?.getContent() as { rooms?: unknown } | undefined)?.rooms;
  if (Array.isArray(hiddenRooms)) {
    for (const id of hiddenRooms) {
      if (typeof id === 'string') collectFromRoom(id);
    }
  }

  return packs;
}

export function loadStickerPrefs(client: MatrixClient): StickerPrefs {
  const ev = client.getAccountData(STICKER_PREFS_ACCOUNT_DATA as never);
  return parseStickerPrefs(ev?.getContent());
}

export async function toggleFavouriteSticker(client: MatrixClient, ref: StickerRef): Promise<StickerPrefs> {
  const prefs = loadStickerPrefs(client);
  const exists = prefs.favourites.some((f) => stickerRefEquals(f, ref));
  const next: StickerPrefs = {
    version: 1,
    favourites: exists ? prefs.favourites.filter((f) => !stickerRefEquals(f, ref)) : [ref, ...prefs.favourites],
    recents: prefs.recents,
  };
  await client.setAccountData(STICKER_PREFS_ACCOUNT_DATA as never, next as never);
  return next;
}

export async function sendSticker(
  client: MatrixClient,
  roomId: string,
  entry: ImagePackEntry,
  ref: StickerRef,
): Promise<string> {
  const resp = await client.sendEvent(
    roomId,
    'm.sticker' as never,
    {
      body: entry.body || entry.shortcode,
      url: entry.url,
      info: {
        mimetype: entry.mimetype || 'image/png',
        ...(entry.width ? { w: entry.width } : {}),
        ...(entry.height ? { h: entry.height } : {}),
        ...(entry.size ? { size: entry.size } : {}),
      },
    } as never,
  );
  const prefs = loadStickerPrefs(client);
  const next: StickerPrefs = {
    version: 1,
    favourites: prefs.favourites,
    recents: [{ ...ref, ts: Date.now() }, ...prefs.recents.filter((r) => !stickerRefEquals(r, ref))].slice(0, 30),
  };
  void client.setAccountData(STICKER_PREFS_ACCOUNT_DATA as never, next as never).catch(() => {});
  return resp.event_id;
}

export async function createStickerPackRoom(client: MatrixClient, name: string): Promise<string> {
  const resp = await client.createRoom({
    name: `Sticker pack: ${name.trim()}`,
    visibility: 'private' as never,
    initial_state: [
      {
        type: 'm.room.image_pack',
        state_key: 'pack',
        content: {
          pack: { display_name: name.trim(), usage: ['sticker', 'emoticon'] },
          images: {},
        },
      },
    ],
  });
  const roomId = resp.room_id;

  const hiddenEv = client.getAccountData(STICKER_ROOMS_ACCOUNT_DATA as never);
  const existingRooms = Array.isArray((hiddenEv?.getContent() as { rooms?: unknown } | undefined)?.rooms)
    ? ((hiddenEv!.getContent() as { rooms: string[] }).rooms)
    : [];
  await client.setAccountData(
    STICKER_ROOMS_ACCOUNT_DATA as never,
    { version: 1, rooms: [...new Set([...existingRooms, roomId])] } as never,
  );

  const regEv = client.getAccountData('m.image_pack.rooms' as never);
  const regContent = (regEv?.getContent() as { rooms?: Record<string, Record<string, object>> } | undefined) ?? {};
  const nextRooms = { ...(regContent.rooms ?? {}), [roomId]: { pack: {} } };
  await client.setAccountData('m.image_pack.rooms' as never, { rooms: nextRooms } as never);
  return roomId;
}

export async function addImageToStickerPack(
  client: MatrixClient,
  packRoomId: string,
  stateKey: string,
  shortcode: string,
  file: File,
): Promise<void> {
  if (file.size > 5 * 1024 * 1024) throw new Error('Sticker image must be 5 MB or smaller.');
  const upload = await client.uploadContent(file, { name: file.name, type: file.type || 'image/png' });
  const room = client.getRoom(packRoomId);
  const current = room?.currentState.getStateEvents('m.room.image_pack', stateKey)?.getContent() as Record<string, unknown> | undefined;
  const images = { ...((current?.images as Record<string, unknown> | undefined) ?? {}) };
  images[shortcode.replace(/[^a-zA-Z0-9_-]/g, '_')] = {
    url: upload.content_uri,
    body: shortcode,
    info: { mimetype: file.type || 'image/png', size: file.size },
    usage: ['sticker', 'emoticon'],
  };
  await client.sendStateEvent(
    packRoomId,
    'm.room.image_pack' as never,
    {
      pack: (current?.pack as Record<string, unknown> | undefined) ?? { display_name: 'Sticker Pack' },
      images,
    } as never,
    stateKey,
  );
}

export function getPersonalStickerRoomIds(client: MatrixClient): string[] {
  const hiddenEv = client.getAccountData(STICKER_ROOMS_ACCOUNT_DATA as never);
  const rooms = (hiddenEv?.getContent() as { rooms?: unknown } | undefined)?.rooms;
  return Array.isArray(rooms) ? rooms.filter((id): id is string => typeof id === 'string') : [];
}

export async function removeImageFromStickerPack(
  client: MatrixClient,
  packRoomId: string,
  stateKey: string,
  shortcode: string,
): Promise<void> {
  const room = client.getRoom(packRoomId);
  const current = room?.currentState.getStateEvents('m.room.image_pack', stateKey)?.getContent() as Record<string, unknown> | undefined;
  const images = { ...((current?.images as Record<string, unknown> | undefined) ?? {}) };
  delete images[shortcode];
  await client.sendStateEvent(
    packRoomId,
    'm.room.image_pack' as never,
    {
      pack: (current?.pack as Record<string, unknown> | undefined) ?? { display_name: 'Sticker Pack' },
      images,
    } as never,
    stateKey,
  );
}

export async function renameStickerPack(
  client: MatrixClient,
  packRoomId: string,
  stateKey: string,
  newName: string,
): Promise<void> {
  const trimmed = newName.trim();
  if (!trimmed) throw new Error('Pack name cannot be empty.');
  const room = client.getRoom(packRoomId);
  const current = room?.currentState.getStateEvents('m.room.image_pack', stateKey)?.getContent() as Record<string, unknown> | undefined;
  const packMeta = { ...((current?.pack as Record<string, unknown> | undefined) ?? {}) };
  packMeta.display_name = trimmed;
  await client.sendStateEvent(
    packRoomId,
    'm.room.image_pack' as never,
    {
      pack: packMeta,
      images: (current?.images as Record<string, unknown> | undefined) ?? {},
    } as never,
    stateKey,
  );
}

export async function deleteStickerPackRoom(client: MatrixClient, packRoomId: string): Promise<void> {
  const nextHidden = getPersonalStickerRoomIds(client).filter((id) => id !== packRoomId);
  await client.setAccountData(
    STICKER_ROOMS_ACCOUNT_DATA as never,
    { version: 1, rooms: nextHidden } as never,
  );

  const regEv = client.getAccountData('m.image_pack.rooms' as never);
  const regContent = (regEv?.getContent() as { rooms?: Record<string, Record<string, object>> } | undefined) ?? {};
  if (regContent.rooms && packRoomId in regContent.rooms) {
    const nextRooms = { ...regContent.rooms };
    delete nextRooms[packRoomId];
    await client.setAccountData('m.image_pack.rooms' as never, { rooms: nextRooms } as never);
  }
  await client.leave(packRoomId).catch(() => {});
}

export async function saveMxcStickerToPersonalPack(
  client: MatrixClient,
  mxcUrl: string,
  body: string,
  mimetype = 'image/png',
): Promise<string> {
  if (!mxcUrl.startsWith('mxc://')) throw new Error('Only mxc:// stickers can be saved.');
  let packRoomId = getPersonalStickerRoomIds(client)[0];
  if (!packRoomId) {
    packRoomId = await createStickerPackRoom(client, 'Saved Stickers');
  }
  const room = client.getRoom(packRoomId);
  const current = room?.currentState.getStateEvents('m.room.image_pack', 'pack')?.getContent() as Record<string, unknown> | undefined;
  const images = { ...((current?.images as Record<string, unknown> | undefined) ?? {}) };
  const baseCode = (body || 'sticker').replace(/\.[^.]+$/, '').replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 32) || 'sticker';
  let code = baseCode;
  let suffix = 2;
  while (code in images) {
    code = `${baseCode}_${suffix++}`;
  }
  images[code] = {
    url: mxcUrl,
    body: body || code,
    info: { mimetype },
    usage: ['sticker', 'emoticon'],
  };
  await client.sendStateEvent(
    packRoomId,
    'm.room.image_pack' as never,
    {
      pack: (current?.pack as Record<string, unknown> | undefined) ?? { display_name: 'Saved Stickers', usage: ['sticker', 'emoticon'] },
      images,
    } as never,
    'pack',
  );
  return code;
}
