/**
 * Mention autocomplete & member matching helpers (matching iOS `Mentions.swift`).
 */

export interface MentionCandidate {
  userId: string;
  displayName: string;
  avatarMxc?: string | null;
}

export function findMentionQuery(text: string, caretPos: number): { start: number; query: string } | null {
  const before = text.slice(0, caretPos);
  const match = /(?:^|\s)@([^\s@]{0,48})$/.exec(before);
  if (!match) return null;
  const query = match[1] ?? '';
  const start = caretPos - query.length - 1;
  return { start, query };
}

export function filterMentionCandidates(
  candidates: readonly MentionCandidate[],
  query: string,
  limit = 8,
): MentionCandidate[] {
  const needle = query.trim().toLowerCase();
  const filtered = needle
    ? candidates.filter(
        (c) =>
          c.displayName.toLowerCase().includes(needle) ||
          c.userId.toLowerCase().includes(needle),
      )
    : [...candidates];
  filtered.sort((a, b) => {
    const aPrefix = needle && a.displayName.toLowerCase().startsWith(needle) ? 0 : 1;
    const bPrefix = needle && b.displayName.toLowerCase().startsWith(needle) ? 0 : 1;
    if (aPrefix !== bPrefix) return aPrefix - bPrefix;
    return a.displayName.localeCompare(b.displayName);
  });
  return filtered.slice(0, limit);
}

export function insertMention(
  text: string,
  start: number,
  caretPos: number,
  userId: string,
): { nextText: string; nextCaret: number } {
  const prefix = text.slice(0, start);
  const suffix = text.slice(caretPos);
  const insert = `${userId} `;
  return {
    nextText: `${prefix}${insert}${suffix}`,
    nextCaret: prefix.length + insert.length,
  };
}
