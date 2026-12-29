/**
 * Klipy GIF / Sticker URL detector & room list summary helper (matching iOS `KlipyModels.swift`).
 */

const KLIPY_MEDIA_REGEX = /^https:\/\/static[a-z0-9-]*\.klipy\.com\/[^\s]+?\.(gif|webp|png|jpe?g)(?:\?[^\s]*)?$/i;

export function extractKlipyMediaUrl(body: string | undefined): { url: string; kind: 'gif' | 'sticker' } | null {
  if (!body) return null;
  const trimmed = body.trim();
  if (!KLIPY_MEDIA_REGEX.test(trimmed)) return null;
  const isSticker = /\/stickers?\//i.test(trimmed) || /\.webp(?:\?|$)/i.test(trimmed);
  return { url: trimmed, kind: isSticker ? 'sticker' : 'gif' };
}

export function klipySummaryLabel(body: string | undefined): string | null {
  const match = extractKlipyMediaUrl(body);
  if (!match) return null;
  return match.kind === 'sticker' ? 'Sticker' : 'GIF';
}
