import type { MatrixClient } from 'matrix-js-sdk';
import { parseLinkPreviewResponse, type LinkPreviewData } from '@/domain/linkPreview';

const MAX_CACHE_ENTRIES = 200;
const FAILURE_BACKOFF_MS = 60_000;

interface CacheEntry {
  data: LinkPreviewData | null;
  retryAfterMs?: number;
}

const cache = new Map<string, CacheEntry>();
const inflight = new Map<string, Promise<LinkPreviewData | null>>();

function setCache(url: string, entry: CacheEntry) {
  if (cache.has(url)) cache.delete(url);
  cache.set(url, entry);
  while (cache.size > MAX_CACHE_ENTRIES) {
    const oldest = cache.keys().next().value;
    if (oldest !== undefined) cache.delete(oldest);
    else break;
  }
}

export async function fetchLinkPreview(
  client: MatrixClient,
  url: string,
  ts?: number,
): Promise<LinkPreviewData | null> {
  const existing = cache.get(url);
  if (existing) {
    if (existing.data !== null) return existing.data;
    if (existing.retryAfterMs && Date.now() < existing.retryAfterMs) return null;
  }

  const pending = inflight.get(url);
  if (pending) return pending;

  const task = (async () => {
    try {
      const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
      const token = client.getAccessToken();
      const qs = new URLSearchParams({ url });
      if (ts) qs.set('ts', String(ts));

      const headers: HeadersInit = token ? { Authorization: `Bearer ${token}` } : {};
      let resp = await fetch(`${baseUrl}/_matrix/client/v1/media/preview_url?${qs.toString()}`, { headers });
      if (resp.status === 404 || resp.status === 405) {
        resp = await fetch(`${baseUrl}/_matrix/client/r0/media/preview_url?${qs.toString()}`, { headers });
      }
      if (!resp.ok) {
        setCache(url, { data: null, retryAfterMs: Date.now() + FAILURE_BACKOFF_MS });
        return null;
      }
      const json: unknown = await resp.json();
      const parsed = parseLinkPreviewResponse(url, json);
      setCache(url, { data: parsed, retryAfterMs: parsed ? undefined : Date.now() + FAILURE_BACKOFF_MS });
      return parsed;
    } catch {
      setCache(url, { data: null, retryAfterMs: Date.now() + FAILURE_BACKOFF_MS });
      return null;
    } finally {
      inflight.delete(url);
    }
  })();

  inflight.set(url, task);
  return task;
}

export function clearLinkPreviewCache(): void {
  cache.clear();
  inflight.clear();
}
