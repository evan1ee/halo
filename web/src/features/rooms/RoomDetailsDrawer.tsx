import { useEffect, useMemo, useState } from 'react';
import { Copy, Flag, Image as ImageIcon, Lock, LogOut, MessagesSquare, Shield, Star, UserPlus, X } from 'lucide-react';
import { SCENE_BACKGROUNDS } from '@/domain/appearance';
import { buildMatrixToUrl } from '@/domain/matrixLink';
import { UserProfileModal } from '@/features/profile/UserProfileModal';
import { ReportModal } from '@/features/timeline/ReportModal';
import { RoomAdminModal } from './RoomAdminModal';
import { RoomMediaGalleryModal } from './RoomMediaGalleryModal';
import { RoomThreadsModal } from './RoomThreadsModal';
import { HaloAvatar } from '@/components/ui/avatar';
import { HaloPill } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

interface RoomDetailsDrawerProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
}

export function RoomDetailsDrawer({ open, onOpenChange, roomId }: RoomDetailsDrawerProps) {
  const myUserId = useAuthStore((s) => s.session?.userId ?? '');
  const { rooms, refreshRooms, selectRoom } = useMatrixStore();
  const roomSummary = rooms.find((r) => r.roomId === roomId);

  const client = haloMatrix.getClient();
  const sdkRoom = open ? client?.getRoom(roomId) ?? null : null;

  const [editing, setEditing] = useState(false);
  const [nameDraft, setNameDraft] = useState('');
  const [topicDraft, setTopicDraft] = useState('');
  const [inviteId, setInviteId] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [status, setStatus] = useState<string | null>(null);
  const [adminOpen, setAdminOpen] = useState(false);
  const [mediaOpen, setMediaOpen] = useState(false);
  const [threadsOpen, setThreadsOpen] = useState(false);
  const [reportOpen, setReportOpen] = useState(false);
  const [roomNick, setRoomNick] = useState('');
  const [sceneId, setSceneId] = useState<string | null>(null);
  const [selectedMember, setSelectedMember] = useState<{ userId: string; displayName: string; avatarMxc?: string | null } | null>(null);

  useEffect(() => {
    if (!open || !myUserId) return;
    let active = true;
    void HaloStorage.getRoomAppearance(myUserId, roomId).then((rec) => {
      if (active) setSceneId(rec?.background?.kind === 'scene' ? (rec.background.name ?? null) : null);
    });
    return () => {
      active = false;
    };
  }, [open, myUserId, roomId]);

  const permissions = useMemo(() => {
    if (!sdkRoom || !myUserId) {
      return { canEditName: false, canEditTopic: false, canInvite: false };
    }
    const state = sdkRoom.currentState;
    const member = state.getMember(myUserId);
    const powerLevel = member?.powerLevel ?? 0;
    return {
      canEditName: state.maySendStateEvent('m.room.name', myUserId),
      canEditTopic: state.maySendStateEvent('m.room.topic', myUserId),
      canInvite: state.hasSufficientPowerLevelFor('invite', powerLevel),
    };
  }, [sdkRoom, myUserId]);

  const members = useMemo(() => {
    if (!sdkRoom) return [];
    return sdkRoom
      .getMembers()
      .filter((m) => m.membership === 'join' || m.membership === 'invite')
      .map((m) => ({
        userId: m.userId,
        name: m.name || m.userId,
        avatarMxc: m.getMxcAvatarUrl() ?? null,
        membership: m.membership ?? 'join',
        powerLevel: m.powerLevel ?? 0,
      }))
      .sort((a, b) => {
        if (a.membership !== b.membership) return a.membership === 'join' ? -1 : 1;
        if (a.powerLevel !== b.powerLevel) return b.powerLevel - a.powerLevel;
        return a.name.localeCompare(b.name);
      });
  }, [sdkRoom]);

  const canEditAny = permissions.canEditName || permissions.canEditTopic;

  async function handleSaveDetails() {
    if (!client) return;
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      if (permissions.canEditName && nameDraft.trim()) {
        await client.setRoomName(roomId, nameDraft.trim());
      }
      if (permissions.canEditTopic) {
        await client.setRoomTopic(roomId, topicDraft.trim());
      }
      setEditing(false);
      setStatus('Room details updated.');
      await refreshRooms();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update room details.');
    } finally {
      setBusy(false);
    }
  }

  async function handleInvite() {
    if (!client) return;
    const trimmed = inviteId.trim();
    if (!trimmed.startsWith('@') || !trimmed.includes(':')) {
      setError('Enter a full Matrix ID like @user:server.');
      return;
    }
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      await client.invite(roomId, trimmed);
      setInviteId('');
      setStatus(`Invited ${trimmed}.`);
      await refreshRooms();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not invite user.');
    } finally {
      setBusy(false);
    }
  }

  async function handleLeave() {
    if (!window.confirm('Leave this room?')) return;
    setBusy(true);
    setError(null);
    try {
      await haloMatrix.leaveRoom(roomId);
      onOpenChange(false);
      await refreshRooms();
      await selectRoom(null);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not leave room.');
    } finally {
      setBusy(false);
    }
  }

  if (!roomSummary) return null;

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <div className="flex items-center gap-3">
            <HaloAvatar name={roomSummary.name} seed={roomSummary.roomId} mxcUrl={roomSummary.avatarMxc} size="md" />
            <div className="min-w-0 flex-1 text-left">
              <DialogTitle className="truncate">{roomSummary.name}</DialogTitle>
              <DialogDescription className="truncate font-mono text-[11px]">{roomSummary.roomId}</DialogDescription>
            </div>
          </div>
        </DialogHeader>

        <div className="space-y-4 text-sm">
          <div className="flex flex-wrap items-center gap-2 text-xs">
            <HaloPill tone={roomSummary.isEncrypted ? 'success' : 'neutral'}>
              {roomSummary.isEncrypted ? (
                <span className="inline-flex items-center gap-1"><Lock className="h-3 w-3" aria-hidden /> End-to-end encrypted</span>
              ) : (
                'Not encrypted'
              )}
            </HaloPill>
            <HaloPill tone="neutral">
              {roomSummary.memberCount} {roomSummary.memberCount === 1 ? 'member' : 'members'}
            </HaloPill>
          </div>

          <div className="flex flex-wrap gap-1.5">
            <Button
              size="small"
              variant={roomSummary.isFavourite ? 'accent' : 'secondary'}
              onClick={() => {
                if (!client) return;
                const op = roomSummary.isFavourite
                  ? client.deleteRoomTag(roomId, 'm.favourite')
                  : client.setRoomTag(roomId, 'm.favourite', { order: 0.5 });
                void op.then(() => refreshRooms());
              }}
            >
              <Star className="h-3.5 w-3.5" /> {roomSummary.isFavourite ? 'Favourited' : 'Favourite'}
            </Button>
            <Button
              size="small"
              variant="secondary"
              onClick={() => {
                void navigator.clipboard?.writeText(buildMatrixToUrl(roomId));
                setStatus('Room link copied.');
              }}
            >
              <Copy className="h-3.5 w-3.5" /> Copy link
            </Button>
            <Button size="small" variant="secondary" onClick={() => setMediaOpen(true)}>
              <ImageIcon className="h-3.5 w-3.5" /> Media
            </Button>
            <Button size="small" variant="secondary" onClick={() => setThreadsOpen(true)}>
              <MessagesSquare className="h-3.5 w-3.5" /> Threads
            </Button>
            <Button size="small" variant="secondary" onClick={() => setAdminOpen(true)}>
              <Shield className="h-3.5 w-3.5" /> Admin &amp; Export
            </Button>
            <Button size="small" variant="ghost" onClick={() => setReportOpen(true)}>
              <Flag className="h-3.5 w-3.5 text-[var(--halo-danger)]" /> Report
            </Button>
          </div>

          {!roomSummary.isEncrypted && permissions.canEditName && (
            <Button
              size="small"
              variant="secondary"
              disabled={busy}
              onClick={() => {
                if (!client || !window.confirm('Enable end-to-end encryption? This cannot be turned off.')) return;
                void client
                  .sendStateEvent(roomId, 'm.room.encryption' as never, { algorithm: 'm.megolm.v1.aes-sha2' } as never, '')
                  .then(() => {
                    setStatus('End-to-end encryption enabled.');
                    void refreshRooms();
                  });
              }}
            >
              <Lock className="h-3.5 w-3.5" /> Enable Encryption
            </Button>
          )}

          <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
            <label className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
              My nickname in this room
            </label>
            <div className="flex gap-2">
              <Input
                value={roomNick}
                onChange={(e) => setRoomNick(e.target.value)}
                placeholder="Room-specific display name"
                className="h-8 text-xs"
              />
              <Button
                size="small"
                variant="secondary"
                disabled={busy || !roomNick.trim()}
                onClick={() => {
                  if (!client || !sdkRoom) return;
                  const ev = sdkRoom.currentState.getStateEvents('m.room.member', myUserId);
                  const current = (ev?.getContent() ?? { membership: 'join' }) as Record<string, unknown>;
                  void client
                    .sendStateEvent(roomId, 'm.room.member' as never, { ...current, displayname: roomNick.trim() } as never, myUserId)
                    .then(() => {
                      setRoomNick('');
                      setStatus('Per-room display name updated.');
                      void refreshRooms();
                    });
                }}
              >
                Set
              </Button>
            </div>
          </div>

          {error && (
            <div role="alert" className="flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-2 text-xs text-[var(--halo-danger)]">
              <span>{error}</span>
              <button type="button" onClick={() => setError(null)} aria-label="Dismiss room error" className="cursor-pointer">
                <X className="h-3.5 w-3.5" />
              </button>
            </div>
          )}

          {status && (
            <div role="status" className="rounded-lg border border-[var(--halo-accent)]/30 bg-[var(--halo-accent)]/10 px-3 py-2 text-xs">
              {status}
            </div>
          )}

          {editing ? (
            <div className="space-y-2 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3">
              {permissions.canEditName && (
                <Input
                  value={nameDraft}
                  onChange={(e) => setNameDraft(e.target.value)}
                  placeholder="Room name"
                  aria-label="Room name"
                />
              )}
              {permissions.canEditTopic && (
                <Input
                  value={topicDraft}
                  onChange={(e) => setTopicDraft(e.target.value)}
                  placeholder="Room topic"
                  aria-label="Room topic"
                />
              )}
              <div className="flex justify-end gap-2">
                <Button variant="secondary" size="small" disabled={busy} onClick={() => setEditing(false)}>Cancel</Button>
                <Button variant="accent" size="small" disabled={busy} onClick={() => void handleSaveDetails()}>Save</Button>
              </div>
            </div>
          ) : (
            <div className="space-y-1.5">
              {roomSummary.topic && (
                <p className="text-xs text-[var(--halo-text-secondary)] whitespace-pre-wrap">{roomSummary.topic}</p>
              )}
              {canEditAny && (
                <Button
                  variant="secondary"
                  size="small"
                  onClick={() => {
                    setNameDraft(roomSummary.name);
                    setTopicDraft(roomSummary.topic);
                    setEditing(true);
                  }}
                >
                  Edit name &amp; topic
                </Button>
              )}
            </div>
          )}

          {permissions.canInvite && (
            <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
              <label className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
                Invite person
              </label>
              <div className="flex items-center gap-2">
                <Input
                  value={inviteId}
                  onChange={(e) => setInviteId(e.target.value)}
                  placeholder="@alice:server"
                  aria-label="Invite user ID"
                  className="text-xs"
                />
                <Button variant="accent" size="compact" disabled={busy || !inviteId.trim()} onClick={() => void handleInvite()}>
                  <UserPlus className="h-3.5 w-3.5" /> Invite
                </Button>
              </div>
            </div>
          )}

          <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
            <label className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
              Chat Background
            </label>
            <div className="flex flex-wrap gap-1.5">
              <button
                type="button"
                onClick={() => {
                  if (!myUserId) return;
                  setSceneId(null);
                  void HaloStorage.deleteRoomAppearance(myUserId, roomId).then(() => {
                    window.dispatchEvent(new CustomEvent('halo:room-appearance', { detail: { roomId } }));
                  });
                }}
                className={`rounded-full border px-2 py-0.5 text-[11px] cursor-pointer ${
                  sceneId === null ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12 font-medium' : 'border-[var(--halo-border)]'
                }`}
              >
                Default
              </button>
              {SCENE_BACKGROUNDS.map((scene) => (
                <button
                  key={scene.id}
                  type="button"
                  onClick={() => {
                    if (!myUserId) return;
                    setSceneId(scene.id);
                    void HaloStorage.saveRoomAppearance({
                      userId: myUserId,
                      roomId,
                      background: { kind: 'scene', name: scene.id },
                      updatedAt: Date.now(),
                    }).then(() => {
                      window.dispatchEvent(new CustomEvent('halo:room-appearance', { detail: { roomId } }));
                    });
                  }}
                  className={`rounded-full border px-2 py-0.5 text-[11px] cursor-pointer ${
                    sceneId === scene.id ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/12 font-medium' : 'border-[var(--halo-border)]'
                  }`}
                >
                  {scene.label}
                </button>
              ))}
            </div>
          </div>

          <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
            <h4 className="text-xs font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
              Members ({members.length})
            </h4>
            <div className="max-h-48 overflow-y-auto rounded-lg border border-[var(--halo-border)] divide-y divide-[var(--halo-border)]">
              {members.map((m) => (
                <button
                  key={m.userId}
                  type="button"
                  onClick={() => setSelectedMember({ userId: m.userId, displayName: m.name, avatarMxc: m.avatarMxc })}
                  className="flex w-full items-center justify-between gap-2 px-3 py-1.5 text-left text-xs hover:bg-[var(--halo-bg-secondary)] cursor-pointer"
                >
                  <div className="min-w-0">
                    <div className="truncate font-medium">{m.name}</div>
                    <div className="truncate text-[10px] text-[var(--halo-text-secondary)] font-mono">{m.userId}</div>
                  </div>
                  <div className="flex items-center gap-1 shrink-0">
                    {m.membership === 'invite' && <HaloPill tone="warning">Invited</HaloPill>}
                    {m.powerLevel >= 100 && <HaloPill tone="accent">Admin</HaloPill>}
                    {m.powerLevel >= 50 && m.powerLevel < 100 && <HaloPill tone="neutral">Mod</HaloPill>}
                  </div>
                </button>
              ))}
            </div>
          </div>

          <div className="flex justify-end gap-2 pt-2 border-t border-[var(--halo-border)]">
            <Button
              variant="secondary"
              size="compact"
              disabled={busy}
              onClick={() => {
                if (!client || !window.confirm('Leave AND forget this room?')) return;
                void haloMatrix.leaveRoom(roomId).then(() => client.forget(roomId)).then(async () => {
                  onOpenChange(false);
                  await refreshRooms();
                  await selectRoom(null);
                });
              }}
            >
              Leave &amp; Forget
            </Button>
            <Button variant="danger" size="compact" disabled={busy} onClick={() => void handleLeave()}>
              <LogOut className="h-3.5 w-3.5" /> Leave Room
            </Button>
          </div>
        </div>
      </DialogContent>
      <RoomAdminModal open={adminOpen} onOpenChange={setAdminOpen} roomId={roomId} />
      <RoomMediaGalleryModal open={mediaOpen} onOpenChange={setMediaOpen} roomId={roomId} />
      <RoomThreadsModal open={threadsOpen} onOpenChange={setThreadsOpen} roomId={roomId} onOpenThread={() => setThreadsOpen(false)} />
      <ReportModal open={reportOpen} onOpenChange={setReportOpen} roomId={roomId} />
      {selectedMember && (
        <UserProfileModal
          open
          onOpenChange={(isOpen) => {
            if (!isOpen) setSelectedMember(null);
          }}
          userId={selectedMember.userId}
          displayName={selectedMember.displayName}
          avatarMxc={selectedMember.avatarMxc}
        />
      )}
    </Dialog>
  );
}
