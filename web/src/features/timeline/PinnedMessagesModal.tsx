import { Pin, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import type { TimelineItem } from '@/matrix/timeline';

interface PinnedMessagesModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomPins: string[];
  personalPins: string[];
  timeline: TimelineItem[];
  onJump: (eventId: string) => void;
  onUnpin: (eventId: string) => Promise<void>;
}

export function PinnedMessagesModal({
  open,
  onOpenChange,
  roomPins,
  personalPins,
  timeline,
  onJump,
  onUnpin,
}: PinnedMessagesModalProps) {
  const byId = new Map(timeline.map((t) => [t.eventId, t]));
  const merged = [...new Set([...roomPins, ...personalPins])];

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)] max-h-[82vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Pin className="h-4 w-4 text-[var(--halo-accent)]" /> Pinned Messages ({merged.length})
          </DialogTitle>
          <DialogDescription>
            Room pins are shared with everyone; personal pins stay in your account across devices.
          </DialogDescription>
        </DialogHeader>

        {merged.length === 0 ? (
          <p className="py-8 text-center text-xs text-[var(--halo-text-secondary)]">No pinned messages yet.</p>
        ) : (
          <div className="space-y-2">
            {merged.map((eventId) => {
              const item = byId.get(eventId);
              const isRoomPin = roomPins.includes(eventId);
              return (
                <div
                  key={eventId}
                  className="flex items-start justify-between gap-2 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3"
                >
                  <button
                    type="button"
                    onClick={() => {
                      onJump(eventId);
                      onOpenChange(false);
                    }}
                    className="min-w-0 flex-1 text-left cursor-pointer"
                  >
                    <div className="flex items-center gap-1.5 text-[11px] text-[var(--halo-text-secondary)]">
                      <span className="font-semibold text-[var(--halo-text-primary)] truncate">
                        {item?.senderName ?? 'Pinned message'}
                      </span>
                      <HaloPill tone={isRoomPin ? 'accent' : 'neutral'} className="text-[9px] py-0 px-1.5">
                        {isRoomPin ? 'Room' : 'Personal'}
                      </HaloPill>
                    </div>
                    <p className="text-xs line-clamp-2 mt-0.5">{item?.body ?? eventId}</p>
                  </button>
                  <Button
                    size="iconSm"
                    variant="ghost"
                    title="Unpin"
                    onClick={() => void onUnpin(eventId)}
                  >
                    <X className="h-3.5 w-3.5" />
                  </Button>
                </div>
              );
            })}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
