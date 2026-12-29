/**
 * Due date helper for `organize.list` items (matching iOS `DueDay.swift`).
 * A Gregorian calendar day without a time zone so "Friday" is Friday for everyone in the chat.
 */

const ISO_DATE_REGEX = /^(\d{4})-(\d{2})-(\d{2})$/;

export interface DueDay {
  year: number;
  month: number; // 1..12
  day: number; // 1..31
}

export function parseDueDay(wire: string | undefined): DueDay | null {
  if (!wire) return null;
  const match = ISO_DATE_REGEX.exec(wire.trim());
  if (!match) return null;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) return null;
  const check = new Date(Date.UTC(year, month - 1, day));
  if (
    check.getUTCFullYear() !== year ||
    check.getUTCMonth() !== month - 1 ||
    check.getUTCDate() !== day
  ) {
    return null;
  }
  return { year, month, day };
}

export function todayDueDay(now: Date = new Date()): DueDay {
  return {
    year: now.getFullYear(),
    month: now.getMonth() + 1,
    day: now.getDate(),
  };
}

export function formatDueDayWire(d: DueDay): string {
  return `${String(d.year).padStart(4, '0')}-${String(d.month).padStart(2, '0')}-${String(d.day).padStart(2, '0')}`;
}

export function compareDueDay(a: DueDay, b: DueDay): number {
  if (a.year !== b.year) return a.year - b.year;
  if (a.month !== b.month) return a.month - b.month;
  return a.day - b.day;
}

export function addDays(d: DueDay, days: number): DueDay {
  const dt = new Date(Date.UTC(d.year, d.month - 1, d.day + days));
  return {
    year: dt.getUTCFullYear(),
    month: dt.getUTCMonth() + 1,
    day: dt.getUTCDate(),
  };
}

export function isDueDayOverdue(wire: string | undefined, checked: boolean, now: Date = new Date()): boolean {
  if (checked) return false;
  const day = parseDueDay(wire);
  if (!day) return false;
  return compareDueDay(day, todayDueDay(now)) < 0;
}

export function formatDueDayLabel(
  wire: string | undefined,
  options: { isDone?: boolean; now?: Date } = {},
): string | null {
  const day = parseDueDay(wire);
  if (!day) return null;
  const today = todayDueDay(options.now);
  let label: string;
  const diffToday = compareDueDay(day, today);
  if (diffToday === 0) {
    label = 'Today';
  } else if (compareDueDay(day, addDays(today, 1)) === 0) {
    label = 'Tomorrow';
  } else if (compareDueDay(day, addDays(today, -1)) === 0) {
    label = 'Yesterday';
  } else {
    const dt = new Date(Date.UTC(day.year, day.month - 1, day.day, 12));
    label = dt.toLocaleDateString(undefined, {
      timeZone: 'UTC',
      weekday: day.year === today.year ? 'short' : undefined,
      month: 'short',
      day: 'numeric',
      year: day.year === today.year ? undefined : 'numeric',
    });
  }
  return diffToday < 0 && !options.isDone ? `Overdue: ${label}` : label;
}
