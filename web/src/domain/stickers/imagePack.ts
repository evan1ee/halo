/**
 * Matrix Image Pack (MSC2545) & Halo Sticker Prefs / Hidden Pack Rooms pure codecs
 * (matching iOS `ImagePackParser.swift`, `StickerPrefs.swift`, `PackCreation.swift`).
 */

export const IMAGE_PACK_STATE_TYPES = ['m.room.image_pack', 'im.ponies.room_emotes'] as const;
export const IMAGE_PACK_REGISTRY_TYPES = ['m.image_pack.rooms', 'im.ponies.emote_rooms'] as const;
export const STICKER_PREFS_ACCOUNT_DATA = 'one.mbm.halo.sticker_prefs';
export const STICKER_ROOMS_ACCOUNT_DATA = 'one.mbm.halo.sticker_rooms';

export interface StickerRef {
  room: string;
  pack: string;
  shortcode: string;
}

export interface ImagePackEntry {
  shortcode: string;
  url: string; // strictly mxc://
  body?: string;
  mimetype?: string;
  width?: number;
  height?: number;
  size?: number;
  usage: Array<'emoticon' | 'sticker'>;
}

export interface ImagePack {
  roomId: string;
  stateKey: string;
  displayName: string;
  avatarMxc?: string;
  entries: ImagePackEntry[];
}

export function parseImagePack(
  roomId: string,
  stateKey: string,
  content: Record<string, unknown>,
): ImagePack | null {
  const images = content.images;
  if (!images || typeof images !== 'object' || Array.isArray(images)) return null;
  const packMeta = (content.pack && typeof content.pack === 'object' ? content.pack : {}) as Record<string, unknown>;
  const packUsage = Array.isArray(packMeta.usage) ? packMeta.usage : ['emoticon', 'sticker'];

  const entries: ImagePackEntry[] = [];
  for (const [shortcode, raw] of Object.entries(images as Record<string, unknown>)) {
    if (!shortcode || !raw || typeof raw !== 'object' || Array.isArray(raw)) continue;
    const item = raw as Record<string, unknown>;
    const url = typeof item.url === 'string' ? item.url : '';
    if (!url.startsWith('mxc://')) continue;
    const info = (item.info && typeof item.info === 'object' ? item.info : {}) as Record<string, unknown>;
    const rawUsage = Array.isArray(item.usage) ? item.usage : packUsage;
    const usage = rawUsage.filter((u): u is 'emoticon' | 'sticker' => u === 'emoticon' || u === 'sticker');
    if (usage.length === 0) continue;
    entries.push({
      shortcode,
      url,
      body: typeof item.body === 'string' ? item.body : undefined,
      mimetype: typeof info.mimetype === 'string' ? info.mimetype : undefined,
      width: typeof info.w === 'number' ? info.w : undefined,
      height: typeof info.h === 'number' ? info.h : undefined,
      size: typeof info.size === 'number' ? info.size : undefined,
      usage,
    });
  }
  if (entries.length === 0) return null;
  return {
    roomId,
    stateKey,
    displayName:
      typeof packMeta.display_name === 'string' && packMeta.display_name.trim()
        ? packMeta.display_name.trim()
        : stateKey || 'Sticker Pack',
    avatarMxc:
      typeof packMeta.avatar_url === 'string' && packMeta.avatar_url.startsWith('mxc://')
        ? packMeta.avatar_url
        : undefined,
    entries,
  };
}

export interface StickerPrefs {
  version: 1;
  favourites: StickerRef[];
  recents: Array<StickerRef & { ts: number }>;
}

export function parseStickerPrefs(content: unknown): StickerPrefs {
  const empty: StickerPrefs = { version: 1, favourites: [], recents: [] };
  if (!content || typeof content !== 'object' || Array.isArray(content)) return empty;
  const obj = content as Record<string, unknown>;
  if (typeof obj.version === 'number' && obj.version > 1) return empty;
  const isRef = (v: unknown): v is StickerRef => {
    if (!v || typeof v !== 'object') return false;
    const r = v as Record<string, unknown>;
    return typeof r.room === 'string' && typeof r.pack === 'string' && typeof r.shortcode === 'string';
  };
  const favourites = Array.isArray(obj.favourites) ? obj.favourites.filter(isRef) : [];
  const recents = Array.isArray(obj.recents)
    ? obj.recents
        .filter((v): v is StickerRef & { ts: number } => isRef(v) && typeof (v as { ts?: unknown }).ts === 'number')
        .sort((a, b) => b.ts - a.ts)
        .slice(0, 30)
    : [];
  return { version: 1, favourites, recents };
}

export function stickerRefEquals(a: StickerRef, b: StickerRef): boolean {
  return a.room === b.room && a.pack === b.pack && a.shortcode === b.shortcode;
}
