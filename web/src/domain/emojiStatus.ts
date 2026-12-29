/**
 * MSC4426 Mood / Emoji Status catalog & UTC expiry codec (exact port of iOS `EmojiStatus.swift`).
 */

export const STATUS_EMOJI_CATALOG_VERSION = 1;

export type StatusEmojiCategory = 'mood' | 'energy' | 'work' | 'activities' | 'social' | 'travel';

export const STATUS_EMOJI_CATEGORIES: ReadonlyArray<{
  id: StatusEmojiCategory;
  label: string;
  emoji: readonly string[];
}> = [
  { id: 'mood', label: 'Mood', emoji: ['😊', '😁', '🥰', '😍', '😎', '🤩', '😌', '🥳'] },
  { id: 'energy', label: 'Energy', emoji: ['😴', '🥱', '😮‍💨', '😔', '😢', '🤒', '💪', '🧘'] },
  { id: 'work', label: 'Work', emoji: ['💻', '📚', '🎧', '✍️', '🧠', '📞', '🔬', '🛠️'] },
  { id: 'activities', label: 'Activities', emoji: ['🎮', '🏃', '🚴', '🏋️', '⚽', '🎨', '🎵', '📷'] },
  { id: 'social', label: 'Social', emoji: ['👋', '🤝', '💬', '🚫', '🔕', '❤️', '🥂', '🎉'] },
  { id: 'travel', label: 'Travel', emoji: ['🏖️', '✈️', '🚗', '🏕️', '🌴', '🍽️', '☕', '🏠'] },
];

function stripVariationSelector(emoji: string): string {
  return emoji.replace(/\uFE0F/g, '');
}

const BY_BARE_FORM = new Map<string, string>();
for (const cat of STATUS_EMOJI_CATEGORIES) {
  for (const em of cat.emoji) {
    BY_BARE_FORM.set(stripVariationSelector(em), em);
  }
}

export function canonicalStatusEmoji(raw: string | undefined | null): string | null {
  if (!raw) return null;
  return BY_BARE_FORM.get(stripVariationSelector(raw)) ?? null;
}

const UNTIL_REGEX = /^Until (\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}) UTC$/;

export function formatStatusExpiryText(expiresAtMs: number | null | undefined): string {
  if (!expiresAtMs || !Number.isFinite(expiresAtMs)) return '';
  const roundedMs = Math.ceil(expiresAtMs / 60_000) * 60_000;
  const d = new Date(roundedMs);
  const yyyy = String(d.getUTCFullYear()).padStart(4, '0');
  const mm = String(d.getUTCMonth() + 1).padStart(2, '0');
  const dd = String(d.getUTCDate()).padStart(2, '0');
  const hh = String(d.getUTCHours()).padStart(2, '0');
  const min = String(d.getUTCMinutes()).padStart(2, '0');
  return `Until ${yyyy}-${mm}-${dd} ${hh}:${min} UTC`;
}

export function parseStatusExpiryText(text: string | undefined | null): number | null {
  if (!text) return null;
  const match = UNTIL_REGEX.exec(text);
  if (!match) return null;
  const [, y, m, d, hh, mm] = match;
  const ms = Date.UTC(Number(y), Number(m) - 1, Number(d), Number(hh), Number(mm), 0, 0);
  if (formatStatusExpiryText(ms) !== text) return null;
  return ms;
}

export interface EmojiStatus {
  emoji: string;
  expiresAtMs: number | null;
}

export function parseEmojiStatus(emoji: string | undefined | null, statusText: string | undefined | null): EmojiStatus | null {
  if (!emoji) return null;
  const expiresAtMs = parseStatusExpiryText(statusText);
  return {
    emoji: canonicalStatusEmoji(emoji) ?? emoji,
    expiresAtMs,
  };
}

export function shownStatusEmoji(status: EmojiStatus | null | undefined, nowMs: number): string | null {
  if (!status) return null;
  if (status.expiresAtMs !== null && status.expiresAtMs <= nowMs) return null;
  return canonicalStatusEmoji(status.emoji);
}

export function statusExpiryForPreset(preset: 'never' | '30m' | '1h' | 'today', now: Date = new Date()): number | null {
  if (preset === 'never') return null;
  if (preset === '30m') return now.getTime() + 30 * 60_000;
  if (preset === '1h') return now.getTime() + 60 * 60_000;
  const endOfDay = new Date(now);
  endOfDay.setHours(24, 0, 0, 0);
  return endOfDay.getTime();
}
