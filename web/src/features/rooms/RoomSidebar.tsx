import { useLayoutEffect, useMemo, useRef, useState } from 'react';
import { useVirtualizer } from '@tanstack/react-virtual';
import {
  Check,
  CheckCheck,
  ChevronDown,
  ChevronRight,
  Compass,
  Ellipsis,
  Grid2x2,
  Layers,
  PanelLeft,
  Search,
  Settings,
  SquarePen,
  X,
} from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Menu, MenuContent, MenuItem, MenuTrigger } from '@/components/ui/menu';
import { cn } from '@/lib/utils';
import { FACE_LIMIT, sidebarSections } from '@/domain/sidebar';
import { collectDescendantRoomIds } from '@/domain/spaces';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore, type RoomFilterTab, type RoomSummary } from '@/stores/matrixStore';
import { RoomFace, RoomRow } from './RoomRow';
import { SidebarSearchResults } from './SidebarSearchResults';

interface RoomSidebarProps {
  onOpenSearch: () => void;
  onOpenServices: () => void;
  onOpenSettings: () => void;
  onOpenCreateSpace: () => void;
  onOpenSpaceHome: (spaceId: string) => void;
  onOpenExplore: () => void;
  onHide: () => void;
}

const FILTERS: Array<{ id: RoomFilterTab; label: string }> = [
  { id: 'all', label: 'All' },
  { id: 'unread', label: 'Unread' },
  { id: 'dm', label: 'Direct' },
  { id: 'groups', label: 'Groups' },
];

const pill = (active: boolean) =>
  cn(
    'inline-flex h-8 items-center gap-1.5 whitespace-nowrap rounded-full px-3 text-[13px] font-semibold transition-colors',
    active
      ? 'bg-[var(--halo-paper-own)] text-white'
      : 'bg-[var(--halo-paper-card)] text-[var(--halo-text-primary)] group-hover:bg-[var(--halo-paper-own-card)]',
  );
const pillTarget = 'group flex h-11 shrink-0 cursor-pointer items-center rounded-full';

export function RoomSidebar({
  onOpenSearch,
  onOpenServices,
  onOpenSettings,
  onOpenCreateSpace,
  onOpenSpaceHome,
  onOpenExplore,
  onHide,
}: RoomSidebarProps) {
  const { session, syncState } = useAuthStore();
  const {
    rooms,
    spaces,
    selectedSpaceId,
    activeRoomId,
    roomFilter,
    roomQuery,
    setRoomFilter,
    setSelectedSpace,
    setRoomQuery,
    selectRoom,
    openMessage,
    refreshRooms,
  } = useMatrixStore();

  const [showNewRoom, setShowNewRoom] = useState(false);
  const [newRoomMode, setNewRoomMode] = useState<'group' | 'dm' | 'join'>('group');
  const [newRoomName, setNewRoomName] = useState('');
  const [newRoomInvite, setNewRoomInvite] = useState('');
  const [joinAddress, setJoinAddress] = useState('');
  const [newRoomEncrypted, setNewRoomEncrypted] = useState(true);
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);
  const [lowPriorityOpen, setLowPriorityOpen] = useState(false);
  const [invitePreview, setInvitePreview] = useState<{
    room: RoomSummary;
    name: string;
    topic: string;
    memberCount: number;
    isEncrypted: boolean;
    loading: boolean;
  } | null>(null);

  const listRef = useRef<HTMLDivElement>(null);

  const rowsRef = useRef<HTMLDivElement>(null);
  const [rowsTop, setRowsTop] = useState(0);

  const searching = roomQuery.trim().length > 0;
  const { faces, rows: primaryRooms, lowPriority: lowPriorityRooms } = useMemo(
    () => sidebarSections(rooms, roomFilter, selectedSpaceId ? collectDescendantRoomIds(selectedSpaceId, spaces) : null),
    [rooms, spaces, selectedSpaceId, roomFilter],
  );

  // The faces scroll away with the rows, so the virtual list starts below them.
  useLayoutEffect(() => {
    setRowsTop(rowsRef.current?.offsetTop ?? 0);
  }, [searching, spaces.length, faces.length, primaryRooms.length]);

  const rowVirtualizer = useVirtualizer({
    count: primaryRooms.length,
    getScrollElement: () => listRef.current,
    estimateSize: () => 65,
    overscan: 10,
    scrollMargin: rowsTop,
  });

  function openInvitePreview(room: RoomSummary) {
    setInvitePreview({
      room,
      name: room.name,
      topic: room.topic,
      memberCount: room.memberCount,
      isEncrypted: room.isEncrypted,
      loading: true,
    });
    const client = haloMatrix.getClient();
    if (!client) {
      setInvitePreview((cur) => (cur && cur.room.roomId === room.roomId ? { ...cur, loading: false } : cur));
      return;
    }
    const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
    const token = client.getAccessToken();
    void fetch(`${baseUrl}/_matrix/client/v1/rooms/${encodeURIComponent(room.roomId)}/summary`, {
      headers: token ? { Authorization: `Bearer ${token}` } : {},
    })
      .then(async (resp) => {
        if (!resp.ok) return null;
        return (await resp.json()) as {
          name?: string;
          topic?: string;
          num_joined_members?: number;
          encryption?: string;
        };
      })
      .then((summary) => {
        setInvitePreview((cur) => {
          if (!cur || cur.room.roomId !== room.roomId) return cur;
          return {
            ...cur,
            name: summary?.name || cur.name,
            topic: summary?.topic ?? cur.topic,
            memberCount: typeof summary?.num_joined_members === 'number' ? summary.num_joined_members : cur.memberCount,
            isEncrypted: Boolean(summary?.encryption) || cur.isEncrypted,
            loading: false,
          };
        });
      })
      .catch(() => {
        setInvitePreview((cur) => (cur && cur.room.roomId === room.roomId ? { ...cur, loading: false } : cur));
      });
  }

  async function handleCreateRoom() {
    setCreateError(null);
    setCreating(true);
    try {
      let roomId: string;
      if (newRoomMode === 'join') {
        const address = joinAddress.trim();
        if (!address || (!address.startsWith('#') && !address.startsWith('!'))) {
          setCreateError('Enter a room alias (#room:server) or room ID (!id:server).');
          return;
        }
        roomId = await haloMatrix.joinRoom(address);
        setJoinAddress('');
      } else {
        const invites = newRoomInvite
          .split(/[,\s]+/)
          .map((s) => s.trim())
          .filter((s) => s.startsWith('@'));
        const isDirect = newRoomMode === 'dm';
        roomId = await haloMatrix.createRoom({
          name: isDirect ? undefined : newRoomName.trim() || 'New Room',
          invite: invites.length > 0 ? invites : undefined,
          isDirect,
          encrypted: newRoomEncrypted,
        });
        setNewRoomName('');
        setNewRoomInvite('');
      }
      setShowNewRoom(false);
      await refreshRooms();
      await selectRoom(roomId);
    } catch (err) {
      setCreateError(err instanceof Error ? err.message : newRoomMode === 'join' ? 'Failed to join room' : 'Failed to create room');
    } finally {
      setCreating(false);
    }
  }

  async function handleAcceptInvite(roomId: string) {
    await haloMatrix.joinRoom(roomId);
    await refreshRooms();
    await selectRoom(roomId);
  }

  async function handleDeclineInvite(roomId: string) {
    await haloMatrix.leaveRoom(roomId);
    await refreshRooms();
  }

  const inviteCount = rooms.filter((r) => r.membership === 'invited').length;
  // Favourites that don't fit as faces can still be listed together.
  const favouriteCount = rooms.filter((r) => r.isFavourite).length;
  const filters = [
    ...FILTERS,
    ...(favouriteCount > FACE_LIMIT || roomFilter === 'favourites' ? [{ id: 'favourites' as const, label: 'Favourites' }] : []),
    ...(inviteCount > 0 || roomFilter === 'invites' ? [{ id: 'invites' as const, label: `Invites (${inviteCount})` }] : []),
  ];
  const connection =
    syncState === 'syncing'
      ? { label: 'Connected', tone: 'bg-[var(--halo-success)]' }
      : syncState === 'connecting' || syncState === 'reconnecting'
        ? { label: 'Connecting', tone: 'bg-[var(--halo-warning)]' }
        : { label: 'Connection error', tone: 'bg-[var(--halo-danger)]' };

  function markAllRead() {
    const readReceipts = useMatrixStore.getState().readReceipts;
    if (!readReceipts) return;
    for (const r of rooms) {
      if (r.readState.hasUnread || r.readState.attention) void readReceipts.readToEnd(r.roomId);
    }
  }

  function openRoom(room: RoomSummary) {
    if (room.membership === 'invited') openInvitePreview(room);
    else void selectRoom(room.roomId);
  }

  const renderRow = (room: RoomSummary) => (
    <RoomRow
      room={room}
      selected={room.roomId === activeRoomId}
      onSelect={() => openRoom(room)}
      onAcceptInvite={() => void handleAcceptInvite(room.roomId)}
      onDeclineInvite={() => void handleDeclineInvite(room.roomId)}
    />
  );

  return (
    <nav aria-label="Chats" className="flex h-full w-full flex-col">
      <div className="flex h-14 shrink-0 items-center gap-2.5 pt-2 pr-2.5 pl-4.5">
        <img src="/halo-mark.svg" alt="" className="h-[30px] w-[30px] shrink-0" />
        <span className="flex-1 text-lg font-bold tracking-tight">Halo</span>
        <Button variant="ghost" size="iconLg" onClick={() => setShowNewRoom(true)} aria-label="New Chat" title="New Chat">
          <SquarePen className="h-5 w-5" />
        </Button>
        <Button variant="ghost" size="iconLg" onClick={onHide} aria-label="Hide sidebar" title="Hide sidebar" className="hidden md:inline-flex">
          <PanelLeft className="h-5 w-5" />
        </Button>
      </div>

      <div className="relative mx-3 mt-2 shrink-0">
        <Search className="pointer-events-none absolute left-3.5 top-1/2 h-[18px] w-[18px] -translate-y-1/2 text-[var(--halo-text-secondary)]" />
        <input
          type="text"
          role="searchbox"
          value={roomQuery}
          onChange={(e) => setRoomQuery(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Escape') setRoomQuery('');
          }}
          placeholder="Search chats and messages"
          aria-label="Search chats and messages"
          className="h-11 w-full rounded-full bg-[var(--halo-paper-card)] pr-11 pl-10.5 text-base text-[var(--halo-text-primary)] placeholder:text-[var(--halo-text-secondary)] md:text-[15px]"
        />
        {roomQuery && (
          <button
            type="button"
            onClick={() => setRoomQuery('')}
            aria-label="Clear search"
            className="absolute right-0 top-0 flex h-11 w-11 cursor-pointer items-center justify-center rounded-full text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)]"
          >
            <X className="h-4 w-4" />
          </button>
        )}
      </div>

      <div ref={listRef} className="relative mt-2.5 min-h-0 flex-1 overflow-y-auto px-3 pb-3">
        {searching && session ? (
          <SidebarSearchResults
            userId={session.userId}
            query={roomQuery}
            rooms={rooms}
            renderRoom={renderRow}
            onOpenMessage={openMessage}
          />
        ) : (
          <>
            {spaces.length > 0 && (
              <div role="group" aria-label="Spaces" className="no-scrollbar flex gap-1.5 overflow-x-auto">
                <button type="button" onClick={() => setSelectedSpace(null)} aria-pressed={selectedSpaceId === null} className={pillTarget}>
                  <span className={pill(selectedSpaceId === null)}>All Chats</span>
                </button>
                {spaces.map((space) => {
                  const active = selectedSpaceId === space.roomId;
                  const descIds = collectDescendantRoomIds(space.roomId, spaces);
                  const hasSpaceUnread = rooms.some((r) => descIds.has(r.roomId) && !r.isLowPriority && r.readState.hasUnread);
                  return (
                    <button
                      key={space.roomId}
                      type="button"
                      onClick={() => (active ? onOpenSpaceHome(space.roomId) : setSelectedSpace(space.roomId))}
                      aria-pressed={active}
                      aria-label={active ? `${space.name} (open Space home)` : space.name}
                      title={active ? 'Open Space home' : space.name}
                      className={pillTarget}
                    >
                      <span className={pill(active)}>
                        {space.name}
                        {hasSpaceUnread && <span className="h-1.5 w-1.5 rounded-full bg-[var(--halo-attention)]" />}
                      </span>
                    </button>
                  );
                })}
              </div>
            )}

            {faces.length > 0 && (
              <div role="group" aria-label="Favourites" className="grid grid-cols-3 gap-1">
                {faces.map((room) => (
                  <RoomFace key={room.roomId} room={room} selected={room.roomId === activeRoomId} onSelect={() => openRoom(room)} />
                ))}
              </div>
            )}

            <div role="group" aria-label="Show" className="no-scrollbar my-1 flex gap-1.5 overflow-x-auto px-0.5">
              {filters.map(({ id, label }) => (
                <button key={id} type="button" aria-pressed={roomFilter === id} onClick={() => setRoomFilter(id)} className={pillTarget}>
                  <span className={pill(roomFilter === id)}>{label}</span>
                </button>
              ))}
            </div>

            {faces.length === 0 && primaryRooms.length === 0 && lowPriorityRooms.length === 0 && (
              <p className="px-2.5 py-2 text-sm text-[var(--halo-text-secondary)]">
                {rooms.length === 0 ? 'No chats yet. Start one with the pencil above.' : 'Nothing here.'}
              </p>
            )}

            <div ref={rowsRef} className="relative w-full" style={{ height: `${rowVirtualizer.getTotalSize()}px` }}>
              {rowVirtualizer.getVirtualItems().map((vRow) => {
                const room = primaryRooms[vRow.index]!;
                return (
                  <div
                    key={room.roomId}
                    className="absolute top-0 left-0 w-full"
                    style={{ height: `${vRow.size}px`, transform: `translateY(${vRow.start - rowsTop}px)` }}
                  >
                    {renderRow(room)}
                  </div>
                );
              })}
            </div>

            {lowPriorityRooms.length > 0 && (
              <div className="mt-2 border-t border-[var(--halo-border)] pt-1">
                <button
                  type="button"
                  aria-expanded={lowPriorityOpen}
                  onClick={() => setLowPriorityOpen((v) => !v)}
                  className="flex min-h-9 w-full cursor-pointer items-center gap-1.5 px-2 text-[13px] font-semibold text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)]"
                >
                  {lowPriorityOpen ? <ChevronDown className="h-3.5 w-3.5" /> : <ChevronRight className="h-3.5 w-3.5" />}
                  Low priority ({lowPriorityRooms.length})
                </button>
                {lowPriorityOpen && lowPriorityRooms.map((room) => <div key={room.roomId}>{renderRow(room)}</div>)}
              </div>
            )}
          </>
        )}
      </div>

      <div className="flex shrink-0 items-center gap-2.5 pt-1 pr-2.5 pb-[max(0.5rem,env(safe-area-inset-bottom))] pl-4.5">
        {session && <HaloAvatar name={session.userId} seed={session.userId} size="sm" />}
        <div className="min-w-0 flex-1">
          <div className="text-[15px] leading-5 font-semibold">You</div>
          <div className="flex items-center gap-1.5 text-xs text-[var(--halo-text-secondary)]">
            <span role="img" aria-label={connection.label} title={connection.label} className={cn('h-1.5 w-1.5 shrink-0 rounded-full', connection.tone)} />
            <span className="truncate">{session?.userId}</span>
          </div>
        </div>
        <Button variant="ghost" size="iconLg" onClick={onOpenSettings} aria-label="Settings and Security" title="Settings & Security">
          <Settings className="h-5 w-5" />
        </Button>
        <Menu>
          <MenuTrigger asChild>
            <Button variant="ghost" size="iconLg" aria-label="More" title="More">
              <Ellipsis className="h-5 w-5" />
            </Button>
          </MenuTrigger>
          <MenuContent side="top" align="end">
            <MenuItem icon={Search} onSelect={onOpenSearch}>Go to a chat <span className="ml-auto pl-3 text-xs text-[var(--halo-text-secondary)]">⌘K</span></MenuItem>
            <MenuItem icon={Grid2x2} onSelect={onOpenServices}>Services</MenuItem>
            <MenuItem icon={Compass} onSelect={onOpenExplore}>Explore public rooms</MenuItem>
            <MenuItem icon={Layers} onSelect={onOpenCreateSpace}>Create Space</MenuItem>
            <MenuItem icon={CheckCheck} onSelect={markAllRead}>Mark all chats read</MenuItem>
          </MenuContent>
        </Menu>
      </div>

      <Dialog open={invitePreview !== null} onOpenChange={(isOpen) => !isOpen && setInvitePreview(null)}>
        <DialogContent className="w-[min(94vw,420px)]">
          {invitePreview && (
            <>
              <DialogHeader>
                <div className="flex items-center gap-3">
                  <HaloAvatar name={invitePreview.name} seed={invitePreview.room.roomId} mxcUrl={invitePreview.room.avatarMxc} size="md" />
                  <div className="min-w-0 text-left">
                    <DialogTitle className="truncate">{invitePreview.name}</DialogTitle>
                    <DialogDescription className="font-mono text-[11px] truncate">{invitePreview.room.roomId}</DialogDescription>
                  </div>
                </div>
              </DialogHeader>
              <div className="space-y-3 text-xs">
                <div className="flex flex-wrap gap-1.5">
                  <HaloPill tone={invitePreview.isEncrypted ? 'success' : 'neutral'}>
                    {invitePreview.isEncrypted ? 'Encrypted' : 'Unencrypted'}
                  </HaloPill>
                  <HaloPill tone="neutral">{invitePreview.memberCount} members</HaloPill>
                  {invitePreview.loading && <HaloPill tone="neutral">Loading summary…</HaloPill>}
                </div>
                {invitePreview.room.inviter && (
                  <p className="text-[var(--halo-text-secondary)]">
                    Invited by <span className="font-mono text-[var(--halo-text-primary)]">{invitePreview.room.inviter}</span>
                  </p>
                )}
                {invitePreview.topic && <p className="whitespace-pre-wrap text-[var(--halo-text-secondary)]">{invitePreview.topic}</p>}
                <div className="flex justify-end gap-2 pt-2 border-t border-[var(--halo-border)]">
                  <Button
                    size="compact"
                    variant="danger"
                    onClick={() => {
                      const id = invitePreview.room.roomId;
                      setInvitePreview(null);
                      void handleDeclineInvite(id);
                    }}
                  >
                    <X className="h-3.5 w-3.5" /> Decline
                  </Button>
                  <Button
                    size="compact"
                    variant="accent"
                    onClick={() => {
                      const id = invitePreview.room.roomId;
                      setInvitePreview(null);
                      void handleAcceptInvite(id);
                    }}
                  >
                    <Check className="h-3.5 w-3.5" /> Accept Invite
                  </Button>
                </div>
              </div>
            </>
          )}
        </DialogContent>
      </Dialog>

      <Dialog open={showNewRoom} onOpenChange={setShowNewRoom}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>{newRoomMode === 'join' ? 'Join Room' : 'New Conversation'}</DialogTitle>
            <DialogDescription>
              {newRoomMode === 'join'
                ? 'Join a public or invited room by alias (#room:server) or room ID (!id:server).'
                : 'Create an encrypted direct message or group room on your Matrix homeserver.'}
            </DialogDescription>
          </DialogHeader>
          <div className="space-y-4">
            <div className="flex flex-wrap gap-2">
              <Button
                type="button"
                size="compact"
                variant={newRoomMode === 'group' ? 'accent' : 'secondary'}
                onClick={() => setNewRoomMode('group')}
              >
                Group Room
              </Button>
              <Button
                type="button"
                size="compact"
                variant={newRoomMode === 'dm' ? 'accent' : 'secondary'}
                onClick={() => setNewRoomMode('dm')}
              >
                Direct Message
              </Button>
              <Button
                type="button"
                size="compact"
                variant={newRoomMode === 'join' ? 'accent' : 'secondary'}
                onClick={() => setNewRoomMode('join')}
              >
                Join Room
              </Button>
            </div>

            {newRoomMode === 'join' ? (
              <div className="space-y-1.5">
                <label className="text-xs font-medium text-[var(--halo-text-secondary)]">
                  Room Alias or ID
                </label>
                <Input
                  value={joinAddress}
                  onChange={(e) => setJoinAddress(e.target.value)}
                  placeholder="#general:matrix.org or !roomid:server"
                  aria-label="Room alias or ID"
                />
              </div>
            ) : (
              <>
                {newRoomMode === 'group' && (
                  <div className="space-y-1.5">
                    <label className="text-xs font-medium text-[var(--halo-text-secondary)]">Room Name</label>
                    <Input
                      value={newRoomName}
                      onChange={(e) => setNewRoomName(e.target.value)}
                      placeholder="Design Team, Weekend Trip…"
                    />
                  </div>
                )}

                <div className="space-y-1.5">
                  <label className="text-xs font-medium text-[var(--halo-text-secondary)]">
                    Invite Matrix IDs (comma or space separated)
                  </label>
                  <Input
                    value={newRoomInvite}
                    onChange={(e) => setNewRoomInvite(e.target.value)}
                    placeholder="@bob:halo.localhost"
                  />
                </div>

                <label className="flex items-center gap-2 text-xs text-[var(--halo-text-primary)] cursor-pointer">
                  <input
                    type="checkbox"
                    checked={newRoomEncrypted}
                    onChange={(e) => setNewRoomEncrypted(e.target.checked)}
                    className="rounded accent-[var(--halo-accent)]"
                  />
                  Enable End-to-End Encryption (required for Halo Coin)
                </label>
              </>
            )}

            {createError && (
              <p role="alert" className="text-xs text-[var(--halo-danger)]">{createError}</p>
            )}

            <div className="flex justify-end gap-2 pt-2">
              <Button variant="secondary" size="compact" onClick={() => setShowNewRoom(false)}>
                Cancel
              </Button>
              <Button variant="accent" size="compact" onClick={() => void handleCreateRoom()} disabled={creating}>
                {creating
                  ? (newRoomMode === 'join' ? 'Joining…' : 'Creating…')
                  : (newRoomMode === 'join' ? 'Join' : 'Create')}
              </Button>
            </div>
          </div>
        </DialogContent>
      </Dialog>
    </nav>
  );
}
