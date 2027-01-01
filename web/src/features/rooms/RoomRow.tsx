import { Check, LockOpen, Star, X } from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { Button } from '@/components/ui/button';
import { UnreadIndicator } from '@/components/ui/unread-indicator';
import { cn, formatRelativeTime } from '@/lib/utils';
import type { RoomSummary } from '@/stores/matrixStore';

const surface = (selected: boolean) =>
  selected ? 'bg-[var(--halo-paper-own-card)]' : 'hover:bg-[var(--halo-paper-card)]';

interface RoomRowProps {
  room: RoomSummary;
  selected: boolean;
  onSelect: () => void;
  onAcceptInvite: () => void;
  onDeclineInvite: () => void;
}

export function RoomRow({ room, selected, onSelect, onAcceptInvite, onDeclineInvite }: RoomRowProps) {
  const isInvite = room.membership === 'invited';

  return (
    <div className={cn('relative flex items-center gap-3 rounded-2xl px-2.5 py-[9px] transition-colors select-none', surface(selected))}>
      <button
        type="button"
        onClick={onSelect}
        aria-label={room.name}
        aria-current={selected ? 'true' : undefined}
        className="absolute inset-0 rounded-2xl cursor-pointer"
      />
      <HaloAvatar name={room.name} seed={room.roomId} mxcUrl={room.avatarMxc} size="row" className="relative z-10 pointer-events-none" />
      <div className="relative z-10 min-w-0 flex-1 pointer-events-none">
        <div className="flex items-center justify-between gap-2">
          <span
            className={cn(
              'flex min-w-0 items-center gap-1 text-[15px] leading-5 text-[var(--halo-text-primary)]',
              room.readState.hasUnread ? 'font-bold' : 'font-semibold',
            )}
          >
            {room.isFavourite && (
              <Star className="h-3 w-3 shrink-0 text-[var(--halo-warning)] fill-[var(--halo-warning)]" aria-label="Favourite" />
            )}
            <span className="truncate">{room.name}</span>
            {!room.isEncrypted && !isInvite && (
              <LockOpen className="h-3 w-3 shrink-0 text-[var(--halo-text-secondary)]" aria-label="Not encrypted" />
            )}
          </span>
          <span className="shrink-0 text-xs text-[var(--halo-text-secondary)]">{formatRelativeTime(room.lastEventTs)}</span>
        </div>

        <div className="mt-0.5 flex min-h-5 items-center justify-between gap-2">
          {isInvite ? (
            <div className="flex items-center gap-1.5 pointer-events-auto">
              <Button size="small" variant="accent" onClick={onAcceptInvite} className="h-6 min-h-6 px-2 text-[11px]">
                <Check className="h-3 w-3" /> Accept
              </Button>
              <Button size="small" variant="danger" onClick={onDeclineInvite} className="h-6 min-h-6 px-2 text-[11px]">
                <X className="h-3 w-3" /> Decline
              </Button>
            </div>
          ) : (
            <p className="truncate text-sm leading-5 text-[var(--halo-text-secondary)]">
              {room.typingUsers.length > 0 ? (
                <span className="font-medium text-[var(--halo-paper-ink)]">{room.typingUsers.join(', ')} typing…</span>
              ) : (
                room.lastMessagePreview || 'No messages yet'
              )}
            </p>
          )}
          <UnreadIndicator display={room.readState.display} confidence={room.readState.confidence} className="shrink-0" />
        </div>
      </div>
    </div>
  );
}

/** A favourite, large above the list: its picture, what is new in it, and its name. */
export function RoomFace({ room, selected, onSelect }: { room: RoomSummary; selected: boolean; onSelect: () => void }) {
  return (
    <div className={cn('relative flex min-w-0 flex-col items-center gap-2 rounded-[18px] px-1 pt-2.5 pb-2 transition-colors', surface(selected))}>
      <button
        type="button"
        onClick={onSelect}
        aria-label={room.name}
        aria-current={selected ? 'true' : undefined}
        className="absolute inset-0 rounded-[18px] cursor-pointer"
      />
      <span className="pointer-events-none relative">
        <HaloAvatar name={room.name} seed={room.roomId} mxcUrl={room.avatarMxc} size="face" />
        <UnreadIndicator
          display={room.readState.display}
          confidence={room.readState.confidence}
          className="absolute -top-0.5 -right-1"
        />
      </span>
      <span className={cn('pointer-events-none max-w-full truncate px-1 text-[13px] leading-[18px]', selected || room.readState.hasUnread ? 'font-semibold' : 'font-medium')}>
        {room.typingUsers.length > 0 ? <span className="text-[var(--halo-paper-ink)]">typing…</span> : room.name}
      </span>
    </div>
  );
}
