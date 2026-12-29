import { useEffect, useState } from 'react';
import { LogOut, Plus, Trash2, UserPlus } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { HaloPill } from '@/components/ui/badge';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

interface HierarchyRoom {
  room_id: string;
  name?: string;
  topic?: string;
  room_type?: string;
  num_joined_members?: number;
  join_rule?: string;
}

interface SpaceHomeModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  spaceId: string;
}

export function SpaceHomeModal({ open, onOpenChange, spaceId }: SpaceHomeModalProps) {
  const myUserId = useAuthStore((s) => s.session?.userId ?? '');
  const { rooms, refreshRooms, selectRoom, setSelectedSpace } = useMatrixStore();
  const [children, setChildren] = useState<HierarchyRoom[]>([]);
  const [loading, setLoading] = useState(false);
  const [nameDraft, setNameDraft] = useState('');
  const [topicDraft, setTopicDraft] = useState('');
  const [inviteId, setInviteId] = useState('');
  const [addChildId, setAddChildId] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const client = haloMatrix.getClient();
  const spaceRoom = client?.getRoom(spaceId) ?? null;
  const canEdit = Boolean(spaceRoom?.currentState.maySendStateEvent('m.room.name', myUserId));
  const canManageChildren = Boolean(spaceRoom?.currentState.maySendStateEvent('m.space.child', myUserId));
  const canInvite = Boolean(
    spaceRoom?.currentState.hasSufficientPowerLevelFor('invite', spaceRoom.currentState.getMember(myUserId)?.powerLevel ?? 0),
  );

  useEffect(() => {
    if (!open || !client) return;
    let active = true;
    const load = async () => {
      setLoading(true);
      setError(null);
      try {
        const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
        const token = client.getAccessToken();
        const resp = await fetch(
          `${baseUrl}/_matrix/client/v1/rooms/${encodeURIComponent(spaceId)}/hierarchy?limit=50&max_depth=1`,
          { headers: token ? { Authorization: `Bearer ${token}` } : {} },
        );
        if (!resp.ok) throw new Error(`Could not load Space hierarchy (${resp.status}).`);
        const json = (await resp.json()) as { rooms?: HierarchyRoom[] };
        if (!active) return;
        setChildren((json.rooms ?? []).filter((r) => r.room_id !== spaceId));
        setNameDraft(spaceRoom?.name ?? '');
        const topicEv = spaceRoom?.currentState.getStateEvents('m.room.topic', '');
        setTopicDraft(typeof topicEv?.getContent()?.topic === 'string' ? topicEv.getContent().topic : '');
      } catch (err) {
        if (active) setError(err instanceof Error ? err.message : 'Failed to load hierarchy.');
      } finally {
        if (active) setLoading(false);
      }
    };
    void load();
    return () => {
      active = false;
    };
  }, [open, client, spaceId, spaceRoom]);

  async function handleJoinOrOpen(child: HierarchyRoom) {
    const joined = rooms.some((r) => r.roomId === child.room_id && r.membership === 'joined');
    if (joined) {
      await selectRoom(child.room_id);
      onOpenChange(false);
      return;
    }
    setBusy(true);
    try {
      const id = await haloMatrix.joinRoom(child.room_id);
      await refreshRooms();
      await selectRoom(id);
      onOpenChange(false);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not join room.');
    } finally {
      setBusy(false);
    }
  }

  async function handleSaveSpace() {
    if (!client) return;
    setBusy(true);
    try {
      if (nameDraft.trim()) await client.setRoomName(spaceId, nameDraft.trim());
      await client.setRoomTopic(spaceId, topicDraft.trim());
      await refreshRooms();
    } finally {
      setBusy(false);
    }
  }

  async function handleAddChild() {
    if (!client || !addChildId.trim()) return;
    setBusy(true);
    try {
      const domain = client.getDomain() ?? '';
      await client.sendStateEvent(
        spaceId,
        'm.space.child' as never,
        { via: domain ? [domain] : [], suggested: true } as never,
        addChildId.trim(),
      );
      setAddChildId('');
      await refreshRooms();
    } finally {
      setBusy(false);
    }
  }

  async function handleRemoveChild(childId: string) {
    if (!client) return;
    setBusy(true);
    try {
      await client.sendStateEvent(spaceId, 'm.space.child' as never, {} as never, childId);
      setChildren((prev) => prev.filter((c) => c.room_id !== childId));
      await refreshRooms();
    } finally {
      setBusy(false);
    }
  }

  async function handleInvite() {
    if (!client || !inviteId.trim().startsWith('@')) return;
    setBusy(true);
    try {
      await client.invite(spaceId, inviteId.trim());
      setInviteId('');
    } finally {
      setBusy(false);
    }
  }

  async function handleLeaveSpace() {
    if (!window.confirm('Leave this Space?')) return;
    setBusy(true);
    try {
      await haloMatrix.leaveRoom(spaceId);
      setSelectedSpace(null);
      await refreshRooms();
      onOpenChange(false);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,560px)] max-h-[88vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>{spaceRoom?.name || spaceId}</DialogTitle>
          <DialogDescription>Browse rooms, invite people, and manage Space hierarchy.</DialogDescription>
        </DialogHeader>

        <div className="space-y-4 text-xs">
          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}

          {canEdit && (
            <div className="space-y-2 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3">
              <Input value={nameDraft} onChange={(e) => setNameDraft(e.target.value)} placeholder="Space name" className="h-8 text-xs" />
              <Input value={topicDraft} onChange={(e) => setTopicDraft(e.target.value)} placeholder="Topic" className="h-8 text-xs" />
              <div className="flex justify-end">
                <Button size="small" variant="accent" disabled={busy} onClick={() => void handleSaveSpace()}>Save Space</Button>
              </div>
            </div>
          )}

          {canInvite && (
            <div className="flex gap-2">
              <Input value={inviteId} onChange={(e) => setInviteId(e.target.value)} placeholder="Invite @user:server" className="h-8 text-xs" />
              <Button size="small" variant="secondary" disabled={busy} onClick={() => void handleInvite()}>
                <UserPlus className="h-3.5 w-3.5" /> Invite
              </Button>
            </div>
          )}

          {canManageChildren && (
            <div className="flex gap-2">
              <Input value={addChildId} onChange={(e) => setAddChildId(e.target.value)} placeholder="Add child room ID (!room:server)" className="h-8 text-xs" />
              <Button size="small" variant="secondary" disabled={busy} onClick={() => void handleAddChild()}>
                <Plus className="h-3.5 w-3.5" /> Add
              </Button>
            </div>
          )}

          <div className="space-y-1.5">
            <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
              Rooms in Space ({children.length})
            </h4>
            {loading ? (
              <p className="py-4 text-center text-[var(--halo-text-secondary)]">Loading hierarchy…</p>
            ) : children.length === 0 ? (
              <p className="py-4 text-center text-[var(--halo-text-secondary)]">No child rooms yet.</p>
            ) : (
              <div className="divide-y divide-[var(--halo-border)] rounded-lg border border-[var(--halo-border)]">
                {children.map((child) => {
                  const joined = rooms.some((r) => r.roomId === child.room_id && r.membership === 'joined');
                  return (
                    <div key={child.room_id} className="flex items-center justify-between gap-2 px-3 py-2">
                      <div className="min-w-0 flex-1">
                        <div className="font-medium truncate flex items-center gap-1.5">
                          <span>{child.name || child.room_id}</span>
                          {child.room_type === 'm.space' && <HaloPill tone="neutral" className="text-[9px] py-0">Space</HaloPill>}
                        </div>
                        {child.topic && <div className="text-[11px] text-[var(--halo-text-secondary)] truncate">{child.topic}</div>}
                      </div>
                      <div className="flex items-center gap-1 shrink-0">
                        <Button size="small" variant={joined ? 'secondary' : 'accent'} disabled={busy} onClick={() => void handleJoinOrOpen(child)}>
                          {joined ? 'Open' : 'Join'}
                        </Button>
                        {canManageChildren && (
                          <Button size="iconSm" variant="ghost" title="Remove from Space" disabled={busy} onClick={() => void handleRemoveChild(child.room_id)}>
                            <Trash2 className="h-3.5 w-3.5 text-[var(--halo-danger)]" />
                          </Button>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>

          <div className="flex justify-end pt-2 border-t border-[var(--halo-border)]">
            <Button size="compact" variant="danger" disabled={busy} onClick={() => void handleLeaveSpace()}>
              <LogOut className="h-3.5 w-3.5" /> Leave Space
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
