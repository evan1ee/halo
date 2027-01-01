function startOfDay(ts: number): number {
  const date = new Date(ts);
  date.setHours(0, 0, 0, 0);
  return date.getTime();
}

/** The day to write above a message, or null while it is the same day as the message before. */
export function dayAbove(ts: number, previousTs: number | null, now: number = Date.now()): string | null {
  if (ts <= 0) return null;
  const day = startOfDay(ts);
  if (previousTs !== null && previousTs > 0 && startOfDay(previousTs) === day) return null;
  if (day === startOfDay(now)) return 'Today';
  const yesterday = new Date(now);
  yesterday.setDate(yesterday.getDate() - 1);
  if (day === startOfDay(yesterday.getTime())) return 'Yesterday';
  const sameYear = new Date(ts).getFullYear() === new Date(now).getFullYear();
  return new Date(ts).toLocaleDateString([], {
    weekday: 'long',
    month: 'long',
    day: 'numeric',
    ...(sameYear ? {} : { year: 'numeric' }),
  });
}

export function clockTime(ts: number): string {
  return ts > 0 ? new Date(ts).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) : '';
}
