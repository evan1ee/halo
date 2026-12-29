/**
 * Photo stack grouping (matching iOS `PhotoStack.swift`):
 * Groups consecutive plain `m.image` messages from the same sender with no caption, reply, or thread marker.
 */

export const PHOTO_STACK_MAX_VISIBLE_SLICES = 6;

export interface StackableItem {
  eventId: string;
  sender: string;
  msgtype?: string;
  body: string;
  mediaFilename?: string;
  media?: unknown;
  isRedacted: boolean;
  isSticker: boolean;
  replyToEventId?: string;
  threadRoot?: string;
  interactive?: unknown;
  poll?: unknown;
  lifeShare?: unknown;
  location?: unknown;
}

export function isStackablePhoto(item: StackableItem): boolean {
  if (item.isRedacted || item.isSticker) return false;
  if (item.msgtype !== 'm.image' || !item.media) return false;
  if (item.replyToEventId || item.threadRoot) return false;
  if (item.interactive || item.poll || item.lifeShare || item.location) return false;
  const caption = item.body.trim();
  const filename = (item.mediaFilename ?? '').trim();
  // Plain photos have empty body, body matching filename, or generic image filename.
  if (caption.length > 0 && caption !== filename && !/\.(jpe?g|png|gif|webp|heic|heif)$/i.test(caption)) {
    return false;
  }
  return true;
}

export type TimelineRowGroup<T extends StackableItem> =
  | { kind: 'single'; item: T; index: number }
  | { kind: 'photoStack'; items: T[]; startIndex: number };

export function groupTimelineRows<T extends StackableItem>(items: readonly T[]): TimelineRowGroup<T>[] {
  const groups: TimelineRowGroup<T>[] = [];
  let i = 0;
  while (i < items.length) {
    const item = items[i]!;
    if (!isStackablePhoto(item)) {
      groups.push({ kind: 'single', item, index: i });
      i += 1;
      continue;
    }
    const run: T[] = [item];
    let j = i + 1;
    while (j < items.length) {
      const next = items[j]!;
      if (!isStackablePhoto(next) || next.sender !== item.sender) break;
      run.push(next);
      j += 1;
    }
    if (run.length >= 2) {
      groups.push({ kind: 'photoStack', items: run, startIndex: i });
    } else {
      groups.push({ kind: 'single', item, index: i });
    }
    i = j;
  }
  return groups;
}
