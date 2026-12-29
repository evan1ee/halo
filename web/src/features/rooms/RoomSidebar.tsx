import { useMemo, useRef, useState } from 'react';
import { useVirtualizer } from '@tanstack/react-virtual';
import {
  Check,
  CheckCheck,
  ChevronDown,
  ChevronRight,
  Compass,
  Grid,
  Lock,
  Plus,
  Search,
  Settings,
  Star,
  X,
} from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { UnreadIndicator } from '@/components/ui/unread-indicator';
import { cn, formatRelativeTime } from '@/lib/utils';
import { collectDescendantRoomIds } from '@/domain/spaces';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore, type RoomFilterTab, type RoomSummary } from '@/stores/matrixStore';

interface RoomSidebarProps {
  onOpenSearch: () => void;
  onOpenServices: () => void;
  onOpenSettings: () => void;
  onOpenCreateSpace: () => void;
  onOpenSpaceHome: (spaceId: string) => void;
  onOpenExplore: () => void;
}

const FILTER_TABS: Array<{ id: RoomFilterTab; label: string }> = [
  { id: 'all', label: 'All' },
  { id: 'unread', label: 'Unread' },
  { id: 'favourites', label: 'Favs' },
  { id: 'dm', label: 'DMs' },
  { id: 'groups', label: 'Groups' },
  { id: 'invites', label: 'Invites' },
];

export function RoomSidebar({
  onOpenSearch,
  onOpenServices,
  onOpenSettings,
  onOpenCreateSpace,
  onOpenSpaceHome,
  onOpenExplore,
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

  const filteredRooms = useMemo(() => {
    const q = roomQuery.trim().toLowerCase();
    const spaceRooms = selectedSpaceId ? collectDescendantRoomIds(selectedSpaceId, spaces) : null;
    return rooms.filter((r) => {
      if (spaceRooms && !spaceRooms.has(r.roomId)) return false;
      if (roomFilter === 'unread' && !r.readState.attention && !r.readState.hasUnread) return false;
      if (roomFilter === 'favourites' && !r.isFavourite) return false;
      if (roomFilter === 'dm' && !r.isDirect) return false;
      if (roomFilter === 'groups' && (r.isDirect || r.membership === 'invited')) return false;
      if (roomFilter === 'invites' && r.membership !== 'invited') return false;
      if (q && !r.name.toLowerCase().includes(q) && !r.roomId.toLowerCase().includes(q)) {
        return false;
      }
      return true;
    });
  }, [rooms, spaces, selectedSpaceId, roomFilter, roomQuery]);

  const splitLowPriority = roomFilter === 'all' && !roomQuery.trim();
  const primaryRooms = useMemo(
    () => (splitLowPriority ? filteredRooms.filter((r) => !r.isLowPriority) : filteredRooms),
    [filteredRooms, splitLowPriority],
  );
  const lowPriorityRooms = useMemo(
    () => (splitLowPriority ? filteredRooms.filter((r) => r.isLowPriority) : []),
    [filteredRooms, splitLowPriority],
  );

  const rowVirtualizer = useVirtualizer({
    count: primaryRooms.length,
    getScrollElement: () => listRef.current,
    estimateSize: () => 70,
    overscan: 10,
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

  return (
    <aside className="flex h-full w-full flex-col border-r border-[var(--halo-border)] bg-[var(--halo-bg-secondary)]">
      <div className="flex items-center justify-between px-4 pt-3.5 pb-2.5">
        <div className="flex items-center gap-2.5 min-w-0">
          <img src="/halo-mark.svg" alt="Halo" className="h-7 w-7 rounded-lg shrink-0" />
          <div className="min-w-0">
            <div className="font-semibold text-sm leading-tight truncate">Halo</div>
            <div className="text-[11px] text-[var(--halo-text-secondary)] truncate flex items-center gap-1">
              <span
                role="img"
                aria-label={
                  syncState === 'syncing'
                    ? 'Connected'
                    : syncState === 'connecting' || syncState === 'reconnecting'
                      ? 'Connecting'
                      : 'Connection error'
                }
                className={cn(
                  'inline-block h-1.5 w-1.5 rounded-full',
                  syncState === 'syncing'
                    ? 'bg-[var(--halo-success)]'
                    : syncState === 'connecting' || syncState === 'reconnecting'
                      ? 'bg-[var(--halo-warning)]'
                      : 'bg-[var(--halo-danger)]',
                )}
              />
              {session?.userId}
            </div>
          </div>
        </div>
        <div className="flex items-center gap-0.5">
          <Button variant="ghost" size="iconSm" onClick={onOpenSearch} aria-label="Search messages" title="Quick Switcher / Search (⌘K)">
            <Search className="h-4 w-4" />
          </Button>
          <Button variant="ghost" size="iconSm" onClick={onOpenServices} aria-label="Services Hub" title="Services (Today, Cards, Coin, Badges)">
            <Grid className="h-4 w-4" />
          </Button>
          <Button variant="ghost" size="iconSm" onClick={onOpenExplore} aria-label="Explore public rooms" title="Explore public rooms">
            <Compass className="h-4 w-4" />
          </Button>
          <Button variant="ghost" size="iconSm" onClick={() => setShowNewRoom(true)} aria-label="New Chat" title="New Chat">
            <Plus className="h-4 w-4" />
          </Button>
          <Button
            variant="ghost"
            size="iconSm"
            onClick={() => {
              const readReceipts = useMatrixStore.getState().readReceipts;
              if (!readReceipts) return;
              for (const r of rooms) {
                if (r.readState.hasUnread || r.readState.attention) void readReceipts.readToEnd(r.roomId);
              }
            }}
            aria-label="Mark all read"
            title="Mark all chats read"
          >
            <CheckCheck className="h-4 w-4" />
          </Button>
          <Button variant="ghost" size="iconSm" onClick={onOpenSettings} aria-label="Settings and Security" title="Settings & Security">
            <Settings className="h-4 w-4" />
          </Button>
        </div>
      </div>

      <div className="px-3 pb-2">
        <div className="relative">
          <Search className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-[var(--halo-text-secondary)]" />
          <Input
            value={roomQuery}
            onChange={(e) => setRoomQuery(e.target.value)}
            placeholder="Filter rooms…"
            aria-label="Filter rooms"
            className="h-8 pl-8 pr-8 text-xs bg-[var(--halo-bg-primary)]"
          />
          {roomQuery && (
            <button
              type="button"
              onClick={() => setRoomQuery('')}
              aria-label="Clear room filter"
              className="absolute right-2.5 top-1/2 -translate-y-1/2 text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          )}
        </div>
      </div>

      <div className="flex items-center gap-1 px-3 pb-1.5 overflow-x-auto no-scrollbar" aria-label="Spaces">
        <button
          type="button"
          onClick={() => setSelectedSpace(null)}
          className={cn(
            'px-2.5 py-1 rounded-full text-xs font-medium whitespace-nowrap transition-colors cursor-pointer',
            selectedSpaceId === null
              ? 'bg-[var(--halo-bg-elevated)] text-[var(--halo-text-primary)] border border-[var(--halo-border)]'
              : 'text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)]',
          )}
        >
          All Chats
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
              aria-label={active ? `${space.name} (open Space home)` : space.name}
              title={active ? 'Open Space home' : space.name}
              className={cn(
                'inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-medium whitespace-nowrap transition-colors cursor-pointer',
                active
                  ? 'bg-[var(--halo-bg-elevated)] text-[var(--halo-text-primary)] border border-[var(--halo-border)]'
                  : 'text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)]',
              )}
            >
              <span>{space.name}</span>
              {hasSpaceUnread && <span className="h-1.5 w-1.5 rounded-full bg-[var(--halo-accent)]" />}
            </button>
          );
        })}
        <button
          type="button"
          onClick={onOpenCreateSpace}
          title="Create Space"
          className="px-2 py-1 rounded-full text-xs text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] whitespace-nowrap cursor-pointer"
        >
          + Space
        </button>
      </div>

      <div className="flex items-center gap-1 px-3 pb-2.5 overflow-x-auto no-scrollbar">
        {FILTER_TABS.map((tab) => {
          const active = roomFilter === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              onClick={() => setRoomFilter(tab.id)}
              className={cn(
                'px-2.5 py-1 rounded-full text-xs font-medium whitespace-nowrap transition-colors cursor-pointer',
                active
                  ? 'bg-[var(--halo-accent)] text-[var(--halo-on-accent)]'
                  : 'bg-[var(--halo-secondary-bg)] text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)]',
              )}
            >
              {tab.label}
              {tab.id === 'invites' && inviteCount > 0 && ` (${inviteCount})`}
            </button>
          );
        })}
      </div>

      <div ref={listRef} className="flex-1 overflow-y-auto px-2 pb-3">
        {primaryRooms.length === 0 && lowPriorityRooms.length === 0 ? (
          <div className="py-12 px-4 text-center text-xs text-[var(--halo-text-secondary)]">
            No rooms match this filter.
          </div>
        ) : (
          <>
            {primaryRooms.length > 0 && (
              <div
                style={{
                  height: `${rowVirtualizer.getTotalSize()}px`,
                  width: '100%',
                  position: 'relative',
                }}
              >
                {rowVirtualizer.getVirtualItems().map((vRow) => {
                  const room = primaryRooms[vRow.index]!;
                  return (
                    <div
                      key={room.roomId}
                      style={{
                        position: 'absolute',
                        top: 0,
                        left: 0,
                        width: '100%',
                        height: `${vRow.size}px`,
                        transform: `translateY(${vRow.start}px)`,
                      }}
                    >
                      <RoomRow
                        room={room}
                        selected={room.roomId === activeRoomId}
                        onSelect={() => {
                          if (room.membership === 'invited') openInvitePreview(room);
                          else void selectRoom(room.roomId);
                        }}
                        onAcceptInvite={() => void handleAcceptInvite(room.roomId)}
                        onDeclineInvite={() => void handleDeclineInvite(room.roomId)}
                      />
                    </div>
                  );
                })}
              </div>
            )}

            {lowPriorityRooms.length > 0 && (
              <div className="mt-2 border-t border-[var(--halo-border)] pt-2">
                <button
                  type="button"
                  onClick={() => setLowPriorityOpen((v) => !v)}
                  className="flex w-full items-center gap-1.5 px-2 py-1 text-[11px] font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)] hover:text-[var(--halo-text-primary)] cursor-pointer"
                >
                  {lowPriorityOpen ? <ChevronDown className="h-3.5 w-3.5" /> : <ChevronRight className="h-3.5 w-3.5" />}
                  Low Priority ({lowPriorityRooms.length})
                </button>
                {lowPriorityOpen && (
                  <div className="mt-1 space-y-0.5">
                    {lowPriorityRooms.map((room) => (
                      <RoomRow
                        key={room.roomId}
                        room={room}
                        selected={room.roomId === activeRoomId}
                        onSelect={() => {
                          if (room.membership === 'invited') openInvitePreview(room);
                          else void selectRoom(room.roomId);
                        }}
                        onAcceptInvite={() => void handleAcceptInvite(room.roomId)}
                        onDeclineInvite={() => void handleDeclineInvite(room.roomId)}
                      />
                    ))}
                  </div>
                )}
              </div>
            )}
          </>
        )}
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
    </aside>
  );
}

function RoomRow({
  room,
  selected,
  onSelect,
  onAcceptInvite,
  onDeclineInvite,
}: {
  room: RoomSummary;
  selected: boolean;
  onSelect: () => void;
  onAcceptInvite: () => void;
  onDeclineInvite: () => void;
}) {
  const isInvite = room.membership === 'invited';

  return (
    <div
      className={cn(
        'relative flex items-center gap-3 rounded-[var(--halo-radius-medium)] px-2.5 py-2 transition-colors select-none',
        selected
          ? 'bg-[var(--halo-bg-elevated)] shadow-xs border border-[var(--halo-border)]'
          : 'hover:bg-[var(--halo-bg-primary)]/70 border border-transparent',
      )}
    >
      <button
        type="button"
        onClick={onSelect}
        aria-label={room.name}
        className="absolute inset-0 rounded-[var(--halo-radius-medium)] cursor-pointer"
      />
      <HaloAvatar name={room.name} seed={room.roomId} mxcUrl={room.avatarMxc} size="md" className="relative z-10 pointer-events-none" />
      <div className="relative z-10 min-w-0 flex-1 pointer-events-none">
        <div className="flex items-center justify-between gap-2">
          <span
            className={cn(
              'truncate text-sm flex items-center gap-1',
              room.readState.hasUnread ? 'font-semibold text-[var(--halo-text-primary)]' : 'font-medium text-[var(--halo-text-primary)]',
            )}
          >
            {room.isFavourite && (
              <Star className="h-3 w-3 shrink-0 text-[var(--halo-warning)] fill-[var(--halo-warning)]" aria-label="Favourite" />
            )}
            {room.isEncrypted && (
              <Lock className="h-3 w-3 shrink-0 text-[var(--halo-text-secondary)]" aria-label="Encrypted" />
            )}
            <span className="truncate">{room.name}</span>
          </span>
          <span className="shrink-0 text-[11px] text-[var(--halo-text-secondary)]">
            {formatRelativeTime(room.lastEventTs)}
          </span>
        </div>

        <div className="flex items-center justify-between gap-2 mt-0.5">
          {isInvite ? (
            <div className="flex items-center gap-1.5 pointer-events-auto">
              <Button size="small" variant="accent" onClick={onAcceptInvite} className="h-6 px-2 text-[11px]">
                <Check className="h-3 w-3" /> Accept
              </Button>
              <Button size="small" variant="danger" onClick={onDeclineInvite} className="h-6 px-2 text-[11px]">
                <X className="h-3 w-3" /> Decline
              </Button>
            </div>
          ) : (
            <p className="truncate text-xs text-[var(--halo-text-secondary)]">
              {room.typingUsers.length > 0 ? (
                <span className="text-[var(--halo-accent)] font-medium">
                  {room.typingUsers.join(', ')} typing…
                </span>
              ) : (
                room.lastMessagePreview || 'No messages yet'
              )}
            </p>
          )}
          <UnreadIndicator display={room.readState.display} confidence={room.readState.confidence} />
        </div>
      </div>
    </div>
  );
}
