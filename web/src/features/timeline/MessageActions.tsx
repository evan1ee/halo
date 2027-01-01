import { Bell, CheckSquare, Edit3, Ellipsis, Flag, Forward, Info, MessagesSquare, Pin, Plus, Reply, Trash2 } from 'lucide-react';
import { Menu, MenuContent, MenuEmoji, MenuItem, MenuTrigger } from '@/components/ui/menu';
import { cn } from '@/lib/utils';
import type { TimelineItem } from '@/matrix/timeline';

const QUICK_REACTIONS = ['👍', '❤️', '😂'];
const MORE_REACTIONS = ['🎉', '🔥', '👀'];
const button =
  'flex h-9 w-9 cursor-pointer items-center justify-center rounded-full text-lg hover:bg-[var(--halo-paper-own-card)]';

interface MessageActionsProps {
  item: TimelineItem;
  selected: boolean;
  onReact: (emoji: string) => void;
  onReply: () => void;
  onThread: () => void;
  onEdit: () => void;
  onDelete: () => void;
  onForward: () => void;
  onPin: () => void;
  onRemind: () => void;
  onInfo: () => void;
  onReport: () => void;
  onToggleSelected: () => void;
  onSaveSticker?: () => void;
}

/** What can be done with a message, in a pill at its top edge. Its parent is the `group` that shows it. */
export function MessageActions({ item, selected, ...on }: MessageActionsProps) {
  // Domain invariant (AGENTS.md §3): never react to a todo-list message.
  const canReact = item.interactive?.kind !== 'list';
  const canEdit = item.isOwn && !item.interactive && !item.poll && !item.isSticker && !item.location;
  const isSent = item.eventId.startsWith('$');

  return (
    <div
      role="group"
      aria-label="Message actions"
      className={cn(
        'pointer-events-none absolute -top-9 z-10 flex h-10 items-center rounded-full border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] px-0.5 opacity-0 shadow-[var(--halo-panel-shadow)] transition-opacity',
        'group-hover:pointer-events-auto group-hover:opacity-100 group-focus-within:pointer-events-auto group-focus-within:opacity-100',
        'has-[[data-state=open]]:pointer-events-auto has-[[data-state=open]]:opacity-100',
        // At the message's right edge, but never past the left edge of a short one.
        item.isOwn ? 'right-0' : canReact ? 'left-[max(0px,calc(100%-186px))]' : 'left-[max(0px,calc(100%-78px))]',
      )}
    >
      {canReact &&
        QUICK_REACTIONS.map((emoji) => (
          <button key={emoji} type="button" aria-label={`React with ${emoji}`} onClick={() => on.onReact(emoji)} className={button}>
            {emoji}
          </button>
        ))}
      <button type="button" title="Reply" aria-label="Reply" onClick={on.onReply} className={button}>
        <Reply className="h-4 w-4" />
      </button>
      <Menu>
        <MenuTrigger asChild>
          <button type="button" title="More actions" aria-label="More actions" className={button}>
            <Ellipsis className="h-4 w-4" />
          </button>
        </MenuTrigger>
        <MenuContent align={item.isOwn ? 'end' : 'start'}>
          {canReact && (
            <div className="flex gap-1 px-1 pb-1">
              {MORE_REACTIONS.map((emoji) => (
                <MenuEmoji key={emoji} emoji={emoji} onSelect={() => on.onReact(emoji)} />
              ))}
            </div>
          )}
          <MenuItem icon={MessagesSquare} onSelect={on.onThread}>{item.threadRoot ? 'Open thread' : 'Reply in thread'}</MenuItem>
          {canEdit && <MenuItem icon={Edit3} disabled={!isSent} onSelect={on.onEdit}>Edit</MenuItem>}
          <MenuItem icon={Forward} onSelect={on.onForward}>Forward</MenuItem>
          <MenuItem icon={Pin} disabled={!isSent} onSelect={on.onPin}>Pin message</MenuItem>
          <MenuItem icon={Bell} onSelect={on.onRemind}>Remind me in 1 hour</MenuItem>
          {on.onSaveSticker && <MenuItem icon={Plus} onSelect={on.onSaveSticker}>Save to stickers</MenuItem>}
          <MenuItem icon={CheckSquare} onSelect={on.onToggleSelected}>{selected ? 'Deselect' : 'Select'}</MenuItem>
          <MenuItem icon={Info} onSelect={on.onInfo}>Message info</MenuItem>
          {!item.isOwn && <MenuItem icon={Flag} danger onSelect={on.onReport}>Report message</MenuItem>}
          {item.isOwn && <MenuItem icon={Trash2} danger onSelect={on.onDelete}>Delete message</MenuItem>}
        </MenuContent>
      </Menu>
    </div>
  );
}
