/**
 * Opt-in link preview URL extraction & safety rules (matching iOS `LinkPreview.swift`).
 * Never extracts credentialed URLs, `matrix.to` links, or inline Klipy GIF links.
 */
import { extractKlipyMediaUrl } from './klipy';

const URL_REGEX = /https?:\/\/[^\s<>()"']+/gi;
const TRAILING_PUNCT_REGEX = /[.,;:!?\]})]+$/;

export interface LinkPreviewData {
  url: string;
  title?: string;
  description?: string;
  siteName?: string;
  imageMxc?: string;
  imageWidth?: number;
  imageHeight?: number;
}

export function extractPreviewableUrl(text: string): string | null {
  if (!text || extractKlipyMediaUrl(text)) return null;
  URL_REGEX.lastIndex = 0;
  let match: RegExpExecArray | null;
  while ((match = URL_REGEX.exec(text)) !== null) {
    const cleaned = match[0].replace(TRAILING_PUNCT_REGEX, '');
    try {
      const parsed = new URL(cleaned);
      if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') continue;
      if (parsed.username || parsed.password) continue;
      const host = parsed.hostname.toLowerCase();
      if (host === 'matrix.to' || host.endsWith('.matrix.to')) continue;
      if (extractKlipyMediaUrl(cleaned)) continue;
      parsed.hash = '';
      return parsed.toString();
    } catch {
      continue;
    }
  }
  return null;
}

export function shouldFetchLinkPreview(params: {
  enabled: boolean;
  inEncryptedChats: boolean;
  isRoomEncrypted: boolean;
}): boolean {
  if (!params.enabled) return false;
  if (params.isRoomEncrypted && !params.inEncryptedChats) return false;
  return true;
}

export function parseLinkPreviewResponse(url: string, raw: unknown): LinkPreviewData | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const r = raw as Record<string, unknown>;
  const title = typeof r['og:title'] === 'string' ? r['og:title'].trim() : undefined;
  const description = typeof r['og:description'] === 'string' ? r['og:description'].trim() : undefined;
  const siteName = typeof r['og:site_name'] === 'string' ? r['og:site_name'].trim() : undefined;
  const rawImg = typeof r['og:image'] === 'string' ? r['og:image'] : undefined;
  const imageMxc = rawImg && rawImg.startsWith('mxc://') ? rawImg : undefined;
  const imageWidth = typeof r['og:image:width'] === 'number' ? r['og:image:width'] : undefined;
  const imageHeight = typeof r['og:image:height'] === 'number' ? r['og:image:height'] : undefined;
  if (!title && !description && !imageMxc) return null;
  return { url, title, description, siteName, imageMxc, imageWidth, imageHeight };
}
