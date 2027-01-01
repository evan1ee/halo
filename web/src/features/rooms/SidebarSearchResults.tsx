import { useEffect, useMemo, useState, type ReactNode } from 'react';
import { HaloAvatar } from '@/components/ui/avatar';
import { searchRooms } from '@/domain/sidebar';
import { formatRelativeTime } from '@/lib/utils';
import { HaloStorage, type SearchIndexEntry } from '@/storage/haloDb';
import type { RoomSummary } from '@/stores/matrixStore';

const MESSAGE_LIMIT = 40;

interface SidebarSearchResultsProps {
  userId: string;
  query: string;
  rooms: RoomSummary[];
  renderRoom: (room: RoomSummary) => ReactNode;
  onOpenMessage: (roomId: string, eventId: string) => void;
}

export function SidebarSearchResults({ userId, query, rooms, renderRoom, onOpenMessage }: SidebarSearchResultsProps) {
  const words = query.trim();
  const [found, setFound] = useState<{ words: string; messages: SearchIndexEntry[]; failed: boolean } | null>(null);

  useEffect(() => {
    let active = true;
    const timer = window.setTimeout(() => {
      HaloStorage.searchMessages(userId, words, { limit: MESSAGE_LIMIT }).then(
        (messages) => { if (active) setFound({ words, messages, failed: false }); },
        () => { if (active) setFound({ words, messages: [], failed: true }); },
      );
    }, 120);
    return () => {
      active = false;
      window.clearTimeout(timer);
    };
  }, [userId, words]);

  const chats = useMemo(() => searchRooms(rooms, words), [rooms, words]);
  const roomById = useMemo(() => new Map(rooms.map((r) => [r.roomId, r])), [rooms]);
  const settled = found?.words === words;
  // The index can still hold messages of a chat the person has left.
  const messages = settled ? found.messages.filter((m) => roomById.has(m.roomId)) : [];
  const nothing = settled && !found.failed && chats.length === 0 && messages.length === 0;

  return (
    <div className="flex flex-col gap-1">
      {chats.length > 0 && (
        <section aria-label="Chats">
          <Heading>Chats</Heading>
          {chats.map((room) => <div key={room.roomId}>{renderRoom(room)}</div>)}
        </section>
      )}
      {messages.length > 0 && (
        <section aria-label="Messages">
          <Heading>Messages</Heading>
          {messages.map((m) => {
            const room = roomById.get(m.roomId)!;
            return (
              <button
                key={m.key}
                type="button"
                onClick={() => onOpenMessage(m.roomId, m.eventId)}
                className="flex w-full items-center gap-3 rounded-2xl px-2.5 py-[9px] text-left transition-colors hover:bg-[var(--halo-paper-card)] cursor-pointer"
              >
                <HaloAvatar name={room.name} seed={room.roomId} mxcUrl={room.avatarMxc} size="row" />
                <span className="min-w-0 flex-1">
                  <span className="flex items-center justify-between gap-2">
                    <span className="truncate text-[15px] leading-5 font-semibold">{room.name}</span>
                    <span className="shrink-0 text-xs text-[var(--halo-text-secondary)]">{formatRelativeTime(m.timestamp)}</span>
                  </span>
                  <span className="mt-0.5 block truncate text-sm leading-5 text-[var(--halo-text-secondary)]">
                    {m.sender === userId ? 'You' : m.sender.split(':')[0]!.replace(/^@/, '')}: {m.body}
                  </span>
                </span>
              </button>
            );
          })}
        </section>
      )}
      <p role="status" className="px-2.5 py-2 text-sm text-[var(--halo-text-secondary)] empty:hidden">
        {!settled && 'Searching messages…'}
        {settled && found.failed && 'Messages couldn’t be searched in this browser.'}
        {nothing && 'No chat or message with those words.'}
      </p>
    </div>
  );
}

function Heading({ children }: { children: string }) {
  return <h2 className="px-2.5 pt-1 pb-0.5 text-[13px] leading-[18px] font-semibold text-[var(--halo-text-secondary)]">{children}</h2>;
}
