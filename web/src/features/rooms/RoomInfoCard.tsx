import { useEffect, useMemo, useRef, useState, type ComponentType, type ReactNode } from 'react';
import {
  Award,
  Bell,
  BellOff,
  ChevronRight,
  Coins,
  Copy,
  Flag,
  Image as ImageIcon,
  LayoutDashboard,
  Lock,
  LockOpen,
  LogOut,
  MessagesSquare,
  Palette,
  Pencil,
  Pin,
  Search,
  Shield,
  Star,
  Trash2,
  Upload,
  UserPlus,
  Wallpaper,
  X,
} from 'lucide-react';
import { BUBBLE_THEMES, resolveBubbleTheme, SCENE_BACKGROUNDS, type BackgroundConfig } from '@/domain/appearance';
import { buildMatrixToUrl } from '@/domain/matrixLink';
import { parseRoomNotificationMode, type RoomNotificationMode } from '@/domain/notificationRules';
import { isSoleRoomAdmin } from '@/domain/roomAdmin';
import type { BadgeMaterial, BadgeShape } from '@/domain/badge/protocol';
import { ParametricMedalSvg } from '@/features/badges/BadgesDrawer';
import { UserProfileModal } from '@/features/profile/UserProfileModal';
import { ReportModal } from '@/features/timeline/ReportModal';
import { RoomAdminModal } from './RoomAdminModal';
import { RoomMediaGalleryModal } from './RoomMediaGalleryModal';
import { RoomThreadsModal } from './RoomThreadsModal';
import { HaloAvatar } from '@/components/ui/avatar';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { cn } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';
import { fetchPushRules, setRoomNotificationMode } from '@/matrix/notifications';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

const MAX_ROOM_AVATAR_BYTES = 5 * 1024 * 1024;
const MAX_BACKGROUND_BYTES = 3 * 1024 * 1024;
const MEMBERS_SHOWN = 8;

const NOTIFICATION_LABELS: Record<RoomNotificationMode, string> = {
  default: 'Default',
  allMessages: 'All messages',
  mentionsOnly: 'Mentions only',
  mute: 'Mute',
};

interface RoomInfoCardProps {
  roomId: string;
  pinnedCount: number;
  hasDashboard: boolean;
  needsMe: boolean;
  onClose: () => void;
  onSearch: () => void;
  onOpenThread: (rootEventId: string) => void;
  onOpenPins: () => void;
  onOpenDashboard: () => void;
  onOpenCoin: () => void;
  onOpenBadges: () => void;
}

/** The chat's card: it floats beside the messages instead of covering them, so both stay usable. */
export function RoomInfoCard({
  roomId,
  pinnedCount,
  hasDashboard,
  needsMe,
  onClose,
  onSearch,
  onOpenThread,
  onOpenPins,
  onOpenDashboard,
  onOpenCoin,
  onOpenBadges,
}: RoomInfoCardProps) {
  const myUserId = useAuthStore((s) => s.session?.userId ?? '');
  const bubbleTheme = useAuthStore((s) => s.preferences.bubbleTheme);
  const updatePreferences = useAuthStore((s) => s.updatePreferences);
  const { rooms, activeRoomId, activeBadges, refreshRooms, selectRoom } = useMatrixStore();
  const roomSummary = rooms.find((r) => r.roomId === roomId);

  const client = haloMatrix.getClient();
  const sdkRoom = client?.getRoom(roomId) ?? null;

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
  const [roomBg, setRoomBg] = useState<BackgroundConfig | null>(null);
  /** Null until the server has said which one it is. */
  const [notifMode, setNotifMode] = useState<RoomNotificationMode | null>(null);
  const [inviting, setInviting] = useState(false);
  const [allMembers, setAllMembers] = useState(false);
  const [section, setSection] = useState<'background' | 'colors' | null>(null);
  const inviteRef = useRef<HTMLInputElement>(null);
  const [selectedMember, setSelectedMember] = useState<{ userId: string; displayName: string; avatarMxc?: string | null } | null>(null);
  const avatarFileRef = useRef<HTMLInputElement>(null);
  const bgFileRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    if (!myUserId) return;
    let active = true;
    void HaloStorage.getRoomAppearance(myUserId, roomId).then((rec) => {
      if (active) setRoomBg((rec?.background as BackgroundConfig | undefined) ?? null);
    });
    if (client) {
      void fetchPushRules(client)
        .then((doc) => {
          if (active) setNotifMode(parseRoomNotificationMode(doc, roomId));
        })
        .catch(() => {});
    }
    return () => {
      active = false;
    };
  }, [myUserId, roomId, client]);

  const permissions = useMemo(() => {
    if (!sdkRoom || !myUserId) {
      return { canEditName: false, canEditTopic: false, canEditAvatar: false, canInvite: false };
    }
    const state = sdkRoom.currentState;
    const member = state.getMember(myUserId);
    const powerLevel = member?.powerLevel ?? 0;
    return {
      canEditName: state.maySendStateEvent('m.room.name', myUserId),
      canEditTopic: state.maySendStateEvent('m.room.topic', myUserId),
      canEditAvatar: state.maySendStateEvent('m.room.avatar', myUserId),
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

  const isSoleAdmin = useMemo(() => {
    if (!sdkRoom || !myUserId) return false;
    const createEv = sdkRoom.currentState.getStateEvents('m.room.create', '');
    const createContent = (createEv?.getContent() ?? {}) as Record<string, unknown>;
    return isSoleRoomAdmin(members, myUserId, createContent, createEv?.getSender());
  }, [sdkRoom, members, myUserId]);

  const badgesByMember = useMemo(() => {
    const map = new Map<string, Array<{ id: string; shape: BadgeShape; material: BadgeMaterial; symbol?: string; title: string }>>();
    if (activeRoomId !== roomId || !activeBadges) return map;
    for (const grant of activeBadges.grants) {
      if (grant.status !== 'accepted') continue;
      const def = grant.definition;
      const list = map.get(grant.recipient) ?? [];
      if (list.length >= 4) continue;
      list.push({
        id: grant.awardId,
        shape: def.artwork.shape,
        material: def.artwork.material,
        symbol: def.artwork.symbol,
        title: def.name,
      });
      map.set(grant.recipient, list);
    }
    return map;
  }, [activeRoomId, roomId, activeBadges]);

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

  async function handleRoomAvatarUpload(file: File) {
    if (!client) return;
    if (file.size > MAX_ROOM_AVATAR_BYTES) {
      setError('Room avatar image must be 5 MB or smaller.');
      return;
    }
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      const upload = await client.uploadContent(file, { name: file.name, type: file.type || 'image/png' });
      await client.sendStateEvent(roomId, 'm.room.avatar' as never, { url: upload.content_uri } as never, '');
      setStatus('Room avatar updated.');
      await refreshRooms();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update room avatar.');
    } finally {
      setBusy(false);
    }
  }

  async function handleRoomAvatarRemove() {
    if (!client) return;
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      await client.sendStateEvent(roomId, 'm.room.avatar' as never, {} as never, '');
      setStatus('Room avatar removed.');
      await refreshRooms();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not remove room avatar.');
    } finally {
      setBusy(false);
    }
  }

  function saveBackground(next: BackgroundConfig | null) {
    if (!myUserId) return;
    setRoomBg(next);
    const saved = next
      ? HaloStorage.saveRoomAppearance({ userId: myUserId, roomId, background: next, updatedAt: Date.now() })
      : HaloStorage.deleteRoomAppearance(myUserId, roomId);
    void saved.then(() => window.dispatchEvent(new CustomEvent('halo:room-appearance', { detail: { roomId } })));
  }

  async function handleNotifModeChange(next: RoomNotificationMode) {
    if (!client) return;
    setBusy(true);
    setError(null);
    try {
      await setRoomNotificationMode(client, roomId, next);
      setNotifMode(next);
      setStatus('Notification mode updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update notification mode.');
    } finally {
      setBusy(false);
    }
  }

  async function handleLeave() {
    const prompt = isSoleAdmin
      ? 'Warning: You are the only admin in this room. If you leave now, no one else will be able to manage it. Leave anyway?'
      : 'Leave this room?';
    if (!window.confirm(prompt)) return;
    setBusy(true);
    setError(null);
    try {
      await haloMatrix.leaveRoom(roomId);
      onClose();
      await refreshRooms();
      await selectRoom(null);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not leave room.');
    } finally {
      setBusy(false);
    }
  }

  if (!roomSummary) return null;

  const muted = notifMode === 'mute';
  const backgroundName =
    roomBg === null
      ? 'Default'
      : roomBg.kind === 'photo'
        ? 'Photo'
        : (SCENE_BACKGROUNDS.find((scene) => scene.id === roomBg.name)?.label ?? 'Plain');

  return (
    <aside
      aria-label="Chat info"
      onKeyDown={(e) => {
        // A dialog opened from here sends its keys up through React too; its Escape is its own.
        if (e.key === 'Escape' && e.currentTarget.contains(e.target as Node)) onClose();
      }}
      className="halo-panel absolute top-[70px] right-3.5 left-3.5 z-20 flex max-h-[calc(100%-150px)] flex-col gap-4 overflow-y-auto rounded-[var(--halo-radius-panel)] px-4 pt-5 pb-4 text-[15px] text-[var(--halo-text-primary)] md:left-auto md:w-[340px]"
    >
      <Button variant="ghost" size="iconLg" onClick={onClose} aria-label="Close chat info" className="absolute top-2 right-2">
        <X className="h-5 w-5" />
      </Button>

      <div className="flex flex-col items-center text-center">
        <HaloAvatar name={roomSummary.name} seed={roomSummary.roomId} mxcUrl={roomSummary.avatarMxc} size="hero" />
        <h3 className="mt-3 max-w-full text-[22px] leading-7 font-bold tracking-tight break-words">{roomSummary.name}</h3>
        <p className="mt-0.5 flex items-center gap-1.5 text-sm text-[var(--halo-text-secondary)]">
          {roomSummary.isEncrypted ? <Lock className="h-3.5 w-3.5" aria-hidden /> : <LockOpen className="h-3.5 w-3.5" aria-hidden />}
          {roomSummary.isEncrypted ? 'Encrypted' : 'Not encrypted'}, {roomSummary.memberCount}{' '}
          {roomSummary.memberCount === 1 ? 'member' : 'members'}
        </p>
        {roomSummary.topic && (
          <p className="mt-2 max-w-full text-sm break-words whitespace-pre-wrap text-[var(--halo-text-secondary)]">{roomSummary.topic}</p>
        )}
      </div>

      <div className="flex justify-around">
        <RoundAction icon={Search} label="Search" onClick={onSearch} />
        <RoundAction
          icon={muted ? BellOff : Bell}
          label={muted ? 'Unmute' : 'Mute'}
          disabled={busy || notifMode === null}
          onClick={() => void handleNotifModeChange(muted ? 'default' : 'mute')}
        />
        {permissions.canInvite && (
          <RoundAction
            icon={UserPlus}
            label="Invite"
            expanded={inviting}
            onClick={() => {
              setInviting((v) => !v);
              requestAnimationFrame(() => inviteRef.current?.focus());
            }}
          />
        )}
      </div>

      {inviting && permissions.canInvite && (
        <form
          className="flex items-center gap-2"
          onSubmit={(e) => {
            e.preventDefault();
            void handleInvite();
          }}
        >
          <Input
            ref={inviteRef}
            value={inviteId}
            onChange={(e) => setInviteId(e.target.value)}
            placeholder="@alice:server"
            aria-label="Invite user ID"
          />
          <Button type="submit" variant="accent" size="compact" disabled={busy || !inviteId.trim()}>Invite</Button>
        </form>
      )}

      {error && (
        <div role="alert" className="flex items-center justify-between gap-2 rounded-2xl bg-[var(--halo-danger)]/10 px-3.5 py-2 text-[13px] text-[var(--halo-danger)]">
          <span>{error}</span>
          <button type="button" onClick={() => setError(null)} aria-label="Dismiss room error" className="cursor-pointer p-1">
            <X className="h-3.5 w-3.5" />
          </button>
        </div>
      )}
      {status && (
        <div role="status" className="rounded-2xl bg-[var(--halo-paper-own-card)] px-3.5 py-2 text-[13px]">{status}</div>
      )}

      <Group>
        <label className={cn(ROW, 'relative')}>
          <Bell className={ROW_ICON} aria-hidden />
          <span className="flex-1">Notifications</span>
          <select
            aria-label="Room notification mode"
            disabled={busy || notifMode === null}
            value={notifMode ?? ''}
            onChange={(e) => void handleNotifModeChange(e.target.value as RoomNotificationMode)}
            className="max-w-36 cursor-pointer rounded-md bg-transparent py-1 text-right text-sm text-[var(--halo-text-secondary)]"
          >
            {notifMode === null && <option value="">Unknown</option>}
            {Object.entries(NOTIFICATION_LABELS).map(([mode, label]) => (
              <option key={mode} value={mode} className="bg-[var(--halo-bg-elevated)] text-[var(--halo-text-primary)]">{label}</option>
            ))}
          </select>
        </label>
        <Row
          icon={Wallpaper}
          label="Background"
          value={backgroundName}
          expanded={section === 'background'}
          onClick={() => setSection(section === 'background' ? null : 'background')}
        />
        {section === 'background' && (
          <div className="space-y-2.5 px-3.5 py-3">
            <div className="flex flex-wrap gap-1.5">
              <Choice active={roomBg === null} onClick={() => saveBackground(null)}>Default</Choice>
              <Choice active={roomBg?.kind === 'plain'} onClick={() => saveBackground({ kind: 'plain' })}>Plain</Choice>
              {SCENE_BACKGROUNDS.map((scene) => (
                <Choice
                  key={scene.id}
                  active={roomBg?.kind === 'scene' && roomBg.name === scene.id}
                  onClick={() => saveBackground({ kind: 'scene', name: scene.id })}
                >
                  {scene.label}
                </Choice>
              ))}
            </div>
            <input
              ref={bgFileRef}
              type="file"
              accept="image/*"
              className="hidden"
              onChange={(e) => {
                const file = e.target.files?.[0];
                e.target.value = '';
                if (!file || !myUserId) return;
                if (file.size > MAX_BACKGROUND_BYTES) {
                  setError('Background photo must be 3 MB or smaller.');
                  return;
                }
                const reader = new FileReader();
                reader.onload = () => {
                  if (typeof reader.result !== 'string') return;
                  saveBackground({
                    kind: 'photo',
                    photoDataUrl: reader.result,
                    blur: roomBg?.blur ?? 0,
                    dim: roomBg?.dim ?? 0.2,
                    autoDimInDarkMode: roomBg?.autoDimInDarkMode ?? true,
                  });
                };
                reader.readAsDataURL(file);
              }}
            />
            <Button size="small" variant="secondary" onClick={() => bgFileRef.current?.click()}>
              <Upload className="h-3 w-3" /> Photo Background
            </Button>
            {roomBg?.kind === 'photo' && (
              <div className="space-y-2 text-[13px]">
                <label className="flex items-center justify-between gap-2">
                  <span>Blur ({roomBg.blur ?? 0}px)</span>
                  <input type="range" min={0} max={16} step={1} value={roomBg.blur ?? 0} onChange={(e) => saveBackground({ ...roomBg, blur: Number(e.target.value) })} />
                </label>
                <label className="flex items-center justify-between gap-2">
                  <span>Dim ({Math.round((roomBg.dim ?? 0) * 100)}%)</span>
                  <input type="range" min={0} max={0.8} step={0.05} value={roomBg.dim ?? 0} onChange={(e) => saveBackground({ ...roomBg, dim: Number(e.target.value) })} />
                </label>
                <label className="flex cursor-pointer items-center gap-2">
                  <input type="checkbox" checked={roomBg.autoDimInDarkMode ?? true} onChange={(e) => saveBackground({ ...roomBg, autoDimInDarkMode: e.target.checked })} />
                  Auto-dim in dark mode
                </label>
              </div>
            )}
          </div>
        )}
        <Row
          icon={Palette}
          label="Message colors"
          value={resolveBubbleTheme(bubbleTheme).label}
          expanded={section === 'colors'}
          onClick={() => setSection(section === 'colors' ? null : 'colors')}
        />
        {section === 'colors' && (
          <div className="space-y-2 px-3.5 py-3">
            <div className="flex flex-wrap gap-1.5">
              {BUBBLE_THEMES.map((t) => (
                <Choice key={t.id} active={resolveBubbleTheme(bubbleTheme).id === t.id} onClick={() => void updatePreferences({ bubbleTheme: t.id })}>
                  {t.label}
                </Choice>
              ))}
            </div>
            <p className="text-[13px] text-[var(--halo-text-secondary)]">Used in every chat.</p>
          </div>
        )}
        <Row icon={MessagesSquare} label="Threads" onClick={() => setThreadsOpen(true)} />
      </Group>

      <Group>
        {pinnedCount > 0 && <Row icon={Pin} label="Pinned messages" value={String(pinnedCount)} onClick={onOpenPins} />}
        {hasDashboard && <Row icon={LayoutDashboard} label="Dashboard" value={needsMe ? 'Needs you' : undefined} onClick={onOpenDashboard} />}
        <Row icon={ImageIcon} label="Media" onClick={() => setMediaOpen(true)} />
        <Row icon={Coins} label="Halo Coin" onClick={onOpenCoin} />
        <Row icon={Award} label="Badges" onClick={onOpenBadges} />
      </Group>

      <section aria-label="Members">
        <h4 className={HEADING}>Members ({members.length})</h4>
        <Group>
          {members.slice(0, allMembers ? members.length : MEMBERS_SHOWN).map((m) => (
            <button
              key={m.userId}
              type="button"
              title={m.userId}
              onClick={() => setSelectedMember({ userId: m.userId, displayName: m.name, avatarMxc: m.avatarMxc })}
              className={ROW}
            >
              <HaloAvatar name={m.name} seed={m.userId} mxcUrl={m.avatarMxc} size="sm" />
              <span className="min-w-0 flex-1 truncate">{m.name}</span>
              {(badgesByMember.get(m.userId) ?? []).map((b) => (
                <span key={b.id} title={b.title} className="inline-flex shrink-0">
                  <ParametricMedalSvg shape={b.shape} material={b.material} symbol={b.symbol} label={b.title} size={16} />
                </span>
              ))}
              <span className="shrink-0 text-[13px] text-[var(--halo-text-secondary)]">
                {m.membership === 'invite' ? 'Invited' : m.powerLevel >= 100 ? 'Admin' : m.powerLevel >= 50 ? 'Mod' : ''}
              </span>
            </button>
          ))}
          {!allMembers && members.length > MEMBERS_SHOWN && (
            <button type="button" onClick={() => setAllMembers(true)} className={cn(ROW, 'font-semibold text-[var(--halo-paper-ink)]')}>
              Show all {members.length} members
            </button>
          )}
        </Group>
      </section>

      <Group>
        <Row
          icon={Star}
          label="Favourite"
          value={roomSummary.isFavourite ? 'On' : 'Off'}
          pressed={roomSummary.isFavourite}
          onClick={() => {
            if (!client) return;
            const change = roomSummary.isFavourite
              ? client.deleteRoomTag(roomId, 'm.favourite')
              : client.setRoomTag(roomId, 'm.favourite', { order: 0.5 });
            change.then(
              () => refreshRooms(),
              () => setError('Could not change the favourite.'),
            );
          }}
        />
        <Row
          icon={Copy}
          label="Copy link"
          onClick={() => {
            void navigator.clipboard?.writeText(buildMatrixToUrl(roomId)).then(() => setStatus('Room link copied.'));
          }}
        />
        {canEditAny && (
          <Row
            icon={Pencil}
            label="Edit name & topic"
            expanded={editing}
            onClick={() => {
              setNameDraft(roomSummary.name);
              setTopicDraft(roomSummary.topic);
              setEditing((v) => !v);
            }}
          />
        )}
        {editing && (
          <div className="space-y-2 px-3.5 py-3">
            {permissions.canEditName && (
              <Input value={nameDraft} onChange={(e) => setNameDraft(e.target.value)} placeholder="Room name" aria-label="Room name" />
            )}
            {permissions.canEditTopic && (
              <Input value={topicDraft} onChange={(e) => setTopicDraft(e.target.value)} placeholder="Room topic" aria-label="Room topic" />
            )}
            <div className="flex justify-end gap-2">
              <Button variant="secondary" size="small" disabled={busy} onClick={() => setEditing(false)}>Cancel</Button>
              <Button variant="accent" size="small" disabled={busy} onClick={() => void handleSaveDetails()}>Save</Button>
            </div>
          </div>
        )}
        {permissions.canEditAvatar && (
          <>
            <input
              ref={avatarFileRef}
              type="file"
              accept="image/*"
              className="hidden"
              onChange={(e) => {
                const file = e.target.files?.[0];
                e.target.value = '';
                if (file) void handleRoomAvatarUpload(file);
              }}
            />
            <Row icon={Upload} label="Change picture" disabled={busy} onClick={() => avatarFileRef.current?.click()} />
            {roomSummary.avatarMxc && (
              <Row icon={Trash2} label="Remove picture" danger disabled={busy} onClick={() => void handleRoomAvatarRemove()} />
            )}
          </>
        )}
        {!roomSummary.isEncrypted && permissions.canEditName && (
          <Row
            icon={Lock}
            label="Turn on encryption"
            disabled={busy}
            onClick={() => {
              if (!client || !window.confirm('Enable end-to-end encryption? This cannot be turned off.')) return;
              client
                .sendStateEvent(roomId, 'm.room.encryption' as never, { algorithm: 'm.megolm.v1.aes-sha2' } as never, '')
                .then(
                  () => {
                    setStatus('End-to-end encryption enabled.');
                    void refreshRooms();
                  },
                  () => setError('Could not turn on encryption.'),
                );
            }}
          />
        )}
        <Row icon={Shield} label="Admin & Export" onClick={() => setAdminOpen(true)} />
      </Group>

      <div>
        <h4 className={HEADING}>My name in this chat</h4>
        <div className="flex items-center gap-2">
          <Input
            value={roomNick}
            onChange={(e) => setRoomNick(e.target.value)}
            placeholder="Only shown here"
            aria-label="My name in this chat"
          />
          <Button
            size="compact"
            variant="secondary"
            disabled={busy || !roomNick.trim()}
            onClick={() => {
              if (!client || !sdkRoom) return;
              const ev = sdkRoom.currentState.getStateEvents('m.room.member', myUserId);
              const current = (ev?.getContent() ?? { membership: 'join' }) as Record<string, unknown>;
              client
                .sendStateEvent(roomId, 'm.room.member' as never, { ...current, displayname: roomNick.trim() } as never, myUserId)
                .then(
                  () => {
                    setRoomNick('');
                    setStatus('Per-room display name updated.');
                    void refreshRooms();
                  },
                  () => setError('Could not change your name here.'),
                );
            }}
          >
            Set
          </Button>
        </div>
      </div>

      <Group>
        <Row icon={Flag} label="Report" danger onClick={() => setReportOpen(true)} />
        <Row icon={LogOut} label="Leave chat" danger disabled={busy} onClick={() => void handleLeave()} />
        <Row
          icon={Trash2}
          label="Leave and forget"
          danger
          disabled={busy}
          onClick={() => {
            const prompt = isSoleAdmin
              ? 'Warning: You are the only admin in this room. If you leave and forget it, no one else can manage it. Continue?'
              : 'Leave AND forget this room?';
            if (!client || !window.confirm(prompt)) return;
            haloMatrix
              .leaveRoom(roomId)
              .then(() => client.forget(roomId))
              .then(
                async () => {
                  onClose();
                  await refreshRooms();
                  await selectRoom(null);
                },
                () => setError('Could not leave and forget this chat.'),
              );
          }}
        />
      </Group>

      <RoomAdminModal open={adminOpen} onOpenChange={setAdminOpen} roomId={roomId} />
      <RoomMediaGalleryModal open={mediaOpen} onOpenChange={setMediaOpen} roomId={roomId} />
      <RoomThreadsModal open={threadsOpen} onOpenChange={setThreadsOpen} roomId={roomId} onOpenThread={onOpenThread} />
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
    </aside>
  );
}

const ROW =
  'flex min-h-[46px] w-full cursor-pointer items-center gap-3 border-b border-[var(--halo-border)] px-3.5 text-left last:border-b-0 hover:bg-[var(--halo-paper-own-card)] disabled:cursor-default disabled:opacity-50';
const ROW_ICON = 'h-5 w-5 shrink-0 text-[var(--halo-paper-ink)]';
const HEADING = 'px-1 pb-1.5 text-[13px] font-semibold text-[var(--halo-text-secondary)]';

function Group({ children }: { children: ReactNode }) {
  return <div className="shrink-0 overflow-hidden rounded-[20px] bg-[var(--halo-paper-card)]">{children}</div>;
}

interface RowProps {
  icon: ComponentType<{ className?: string }>;
  label: string;
  value?: string;
  danger?: boolean;
  disabled?: boolean;
  /** For a row that opens something below itself. */
  expanded?: boolean;
  /** For a row that is a switch. */
  pressed?: boolean;
  onClick: () => void;
}

function Row({ icon: Icon, label, value, danger = false, disabled, expanded, pressed, onClick }: RowProps) {
  return (
    <button type="button" disabled={disabled} aria-expanded={expanded} aria-pressed={pressed} onClick={onClick} className={cn(ROW, danger && 'text-[var(--halo-danger)]')}>
      <Icon className={cn(ROW_ICON, danger && 'text-[var(--halo-danger)]')} />
      <span className="flex-1">{label}</span>
      {value && <span className="text-sm text-[var(--halo-text-secondary)]">{value}</span>}
      {!danger && pressed === undefined && (
        <ChevronRight className={cn('h-4 w-4 shrink-0 text-[var(--halo-text-secondary)]', expanded && 'rotate-90')} />
      )}
    </button>
  );
}

function RoundAction({ icon: Icon, label, disabled, expanded, onClick }: {
  icon: ComponentType<{ className?: string }>;
  label: string;
  disabled?: boolean;
  expanded?: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      disabled={disabled}
      aria-expanded={expanded}
      onClick={onClick}
      className="group flex w-20 cursor-pointer flex-col items-center gap-1.5 text-[13px] font-semibold text-[var(--halo-paper-ink)] disabled:cursor-default disabled:opacity-50"
    >
      <span className="flex h-12 w-12 items-center justify-center rounded-full bg-[var(--halo-paper-own-card)] group-hover:brightness-95 dark:group-hover:brightness-125">
        <Icon className="h-[21px] w-[21px]" />
      </span>
      {label}
    </button>
  );
}

function Choice({ active, onClick, children }: { active: boolean; onClick: () => void; children: ReactNode }) {
  return (
    <button
      type="button"
      aria-pressed={active}
      onClick={onClick}
      className={cn(
        'min-h-7 cursor-pointer rounded-full px-2.5 text-[13px]',
        active ? 'bg-[var(--halo-paper-own)] font-semibold text-white' : 'bg-[var(--halo-paper-own-card)]',
      )}
    >
      {children}
    </button>
  );
}
