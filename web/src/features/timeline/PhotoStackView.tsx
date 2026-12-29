import { useState } from 'react';
import { PHOTO_STACK_MAX_VISIBLE_SLICES } from '@/domain/photoStack';
import type { TimelineItem } from '@/matrix/timeline';
import { MediaAttachment } from './MediaAttachment';
import { cn } from '@/lib/utils';

interface PhotoStackViewProps {
  items: TimelineItem[];
}

export function PhotoStackView({ items }: PhotoStackViewProps) {
  const [activeIndex, setActiveIndex] = useState(0);
  const clamped = Math.min(activeIndex, items.length - 1);
  const half = Math.floor(PHOTO_STACK_MAX_VISIBLE_SLICES / 2);
  let start = Math.max(0, clamped - half);
  const end = Math.min(items.length, start + PHOTO_STACK_MAX_VISIBLE_SLICES);
  if (end - start < PHOTO_STACK_MAX_VISIBLE_SLICES) {
    start = Math.max(0, end - PHOTO_STACK_MAX_VISIBLE_SLICES);
  }
  const visible = items.slice(start, end);
  const hiddenLeft = start;
  const hiddenRight = items.length - end;

  return (
    <div className="relative flex h-56 w-full max-w-[360px] gap-1 overflow-hidden rounded-[var(--halo-radius-bubble)]">
      {visible.map((item, localIdx) => {
        const idx = start + localIdx;
        const expanded = idx === clamped;
        const showLeftMore = localIdx === 0 && hiddenLeft > 0;
        const showRightMore = localIdx === visible.length - 1 && hiddenRight > 0;

        return (
          <div
            key={item.eventId}
            onClick={() => !expanded && setActiveIndex(idx)}
            className={cn(
              'relative overflow-hidden rounded-xl transition-all duration-300 ease-out bg-[var(--halo-bg-secondary)]',
              expanded ? 'flex-[5]' : 'flex-[0.6] min-w-[26px] cursor-pointer hover:flex-[0.9]',
            )}
          >
            <div className={cn('h-full w-full', !expanded && 'pointer-events-none opacity-80')}>
              <MediaAttachment
                msgtype="m.image"
                media={item.media}
                body={item.body}
                filename={item.mediaFilename}
                mimetype={item.mediaMimetype}
                size={item.mediaSize}
              />
            </div>
            {(showLeftMore || showRightMore) && !expanded && (
              <div className="absolute inset-0 flex items-center justify-center bg-black/45 text-[11px] font-bold text-white">
                +{showLeftMore ? hiddenLeft : hiddenRight}
              </div>
            )}
          </div>
        );
      })}
      <div className="pointer-events-none absolute bottom-2 right-2 rounded-full bg-black/60 px-2 py-0.5 text-[10px] font-semibold text-white">
        {clamped + 1}/{items.length}
      </div>
    </div>
  );
}
