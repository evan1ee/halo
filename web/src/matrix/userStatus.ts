import type { MatrixClient } from 'matrix-js-sdk';
import { parseEmojiStatus, shownStatusEmoji } from '@/domain/emojiStatus';

export interface UserMoodStatus {
  emoji: string;
  expiresAtMs: number | null;
}

interface CacheEntry {
  status: UserMoodStatus | null;
  fetchedAtMs: number;
}

const CACHE_TTL_MS = 5 * 60_000;
const MAX_ROOM_MEMBERS = 25;
const CONCURRENCY = 4;

const cache = new Map<string, CacheEntry>();

export async function fetchUserMoodStatus(
  client: MatrixClient,
  userId: string,
  nowMs: number = Date.now(),
): Promise<UserMoodStatus | null> {
  const existing = cache.get(userId);
  if (existing && nowMs - existing.fetchedAtMs < CACHE_TTL_MS) {
    if (!existing.status) return null;
    const shown = shownStatusEmoji(existing.status, nowMs);
    return shown ? { emoji: shown, expiresAtMs: existing.status.expiresAtMs } : null;
  }

  const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
  const token = client.getAccessToken();
  try {
    const resp = await fetch(
      `${baseUrl}/_matrix/client/v3/profile/${encodeURIComponent(userId)}/org.matrix.msc4426.status`,
      { headers: token ? { Authorization: `Bearer ${token}` } : {} },
    );
    if (!resp.ok) {
      cache.set(userId, { status: null, fetchedAtMs: nowMs });
      return null;
    }
    const json = (await resp.json()) as {
      'org.matrix.msc4426.status'?: { emoji?: string; text?: string };
      emoji?: string;
      text?: string;
    };
    const payload = json['org.matrix.msc4426.status'] ?? json;
    const parsed = parseEmojiStatus(payload.emoji, payload.text);
    cache.set(userId, { status: parsed, fetchedAtMs: nowMs });
    const shown = shownStatusEmoji(parsed, nowMs);
    return shown && parsed ? { emoji: shown, expiresAtMs: parsed.expiresAtMs } : null;
  } catch {
    cache.set(userId, { status: null, fetchedAtMs: nowMs });
    return null;
  }
}

export async function fetchRoomMemberStatuses(
  client: MatrixClient,
  userIds: string[],
  nowMs: number = Date.now(),
): Promise<Record<string, UserMoodStatus>> {
  const unique = [...new Set(userIds)].slice(0, MAX_ROOM_MEMBERS);
  const result: Record<string, UserMoodStatus> = {};
  let index = 0;

  async function worker() {
    while (index < unique.length) {
      const target = unique[index++]!;
      const status = await fetchUserMoodStatus(client, target, nowMs);
      if (status) result[target] = status;
    }
  }

  const workers = Array.from({ length: Math.min(CONCURRENCY, unique.length) }, () => worker());
  await Promise.all(workers);
  return result;
}
