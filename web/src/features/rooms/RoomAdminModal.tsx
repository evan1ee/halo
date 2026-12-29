import { useEffect, useState } from 'react';
import { Download, Shield } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import {
  computeRoomAdminCapabilities,
  encryptRoomExport,
  validateServerAcl,
} from '@/domain/roomAdmin';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';

interface RoomAdminModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
}

export function RoomAdminModal({ open, onOpenChange, roomId }: RoomAdminModalProps) {
  const myUserId = useAuthStore((s) => s.session?.userId ?? '');
  const client = haloMatrix.getClient();
  const room = open ? client?.getRoom(roomId) ?? null : null;

  const [aliasInput, setAliasInput] = useState('');
  const [joinRule, setJoinRule] = useState<'invite' | 'knock' | 'public'>('invite');
  const [historyVis, setHistoryVis] = useState<'shared' | 'invited' | 'joined'>('shared');
  const [aclAllow, setAclAllow] = useState('*');
  const [aclDeny, setAclDeny] = useState('');
  const [aclAllowIp, setAclAllowIp] = useState(true);
  const [exportPass, setExportPass] = useState('');
  const [status, setStatus] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const createContent = (room?.currentState.getStateEvents('m.room.create', '')?.getContent() ?? {}) as Record<string, unknown>;
  const powerLevels = (room?.currentState.getStateEvents('m.room.power_levels', '')?.getContent() ?? {}) as Record<string, unknown>;
  const hasTombstone = Boolean(room?.currentState.getStateEvents('m.room.tombstone', ''));
  const isEncrypted = Boolean(client?.isRoomEncrypted(roomId));
  const caps = computeRoomAdminCapabilities({
    userId: myUserId,
    isDirect: false,
    isEncrypted,
    hasTombstone,
    createContent,
    powerLevels,
  });

  const knocks = room?.getMembersWithMembership('knock') ?? [];
  const banned = room?.getMembersWithMembership('ban') ?? [];

  useEffect(() => {
    if (!open || !room) return;
    const timer = window.setTimeout(() => {
      const jr = room.currentState.getStateEvents('m.room.join_rules', '')?.getContent()?.join_rule;
      if (jr === 'invite' || jr === 'knock' || jr === 'public') setJoinRule(jr);
      const hv = room.currentState.getStateEvents('m.room.history_visibility', '')?.getContent()?.history_visibility;
      if (hv === 'shared' || hv === 'invited' || hv === 'joined') setHistoryVis(hv);
      const acl = room.currentState.getStateEvents('m.room.server_acl', '')?.getContent() as Record<string, unknown> | undefined;
      if (acl) {
        if (Array.isArray(acl.allow)) setAclAllow(acl.allow.join(', '));
        if (Array.isArray(acl.deny)) setAclDeny(acl.deny.join(', '));
        if (typeof acl.allow_ip_literals === 'boolean') setAclAllowIp(acl.allow_ip_literals);
      }
    }, 0);
    return () => window.clearTimeout(timer);
  }, [open, room]);

  async function saveJoinRule() {
    if (!client) return;
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      await client.sendStateEvent(roomId, 'm.room.join_rules' as never, { join_rule: joinRule } as never, '');
      setStatus(`Join rule set to ${joinRule}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update join rule.');
    } finally {
      setBusy(false);
    }
  }

  async function saveHistoryVis() {
    if (!client) return;
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      await client.sendStateEvent(
        roomId,
        'm.room.history_visibility' as never,
        { history_visibility: historyVis } as never,
        '',
      );
      setStatus(`History visibility set to ${historyVis}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update history visibility.');
    } finally {
      setBusy(false);
    }
  }

  async function setCanonicalAlias() {
    if (!client || !aliasInput.trim().startsWith('#')) return;
    const alias = aliasInput.trim();
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
      const token = client.getAccessToken();
      const aliasResp = await fetch(`${baseUrl}/_matrix/client/v3/directory/room/${encodeURIComponent(alias)}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
        body: JSON.stringify({ room_id: roomId }),
      });
      if (!aliasResp.ok) {
        const err = (await aliasResp.json().catch(() => ({}))) as { error?: string };
        throw new Error(err.error || `Could not register alias (${aliasResp.status}).`);
      }
      await client.sendStateEvent(roomId, 'm.room.canonical_alias' as never, { alias } as never, '');
      setAliasInput('');
      setStatus(`Canonical alias set to ${alias}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not set alias.');
    } finally {
      setBusy(false);
    }
  }

  async function saveServerAcl() {
    if (!client) return;
    const allow = aclAllow.split(',').map((s) => s.trim()).filter(Boolean);
    const deny = aclDeny.split(',').map((s) => s.trim()).filter(Boolean);
    const ownServer = client.getDomain() ?? '';
    const issues = validateServerAcl({ allow, deny, allowIpLiterals: aclAllowIp }, ownServer);
    if (issues.length > 0) {
      setError(issues.join(' '));
      return;
    }
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      await client.sendStateEvent(
        roomId,
        'm.room.server_acl' as never,
        { allow, deny, allow_ip_literals: aclAllowIp } as never,
        '',
      );
      setStatus('Server ACL updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update server ACL.');
    } finally {
      setBusy(false);
    }
  }

  async function handleExport() {
    if (!room) return;
    if (exportPass.length < 8) {
      setError('Export passphrase must be at least 8 characters.');
      return;
    }
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      const events = room
        .getLiveTimeline()
        .getEvents()
        .slice(-500)
        .filter((e) => e.getType() === 'm.room.message' && !e.isRedacted())
        .map((e) => ({
          event_id: e.getId(),
          sender: e.getSender(),
          origin_server_ts: e.getTs(),
          content: e.getContent(),
        }));
      const doc = JSON.stringify({ version: 1, room_id: roomId, room_name: room.name, exported_at: Date.now(), events });
      const envelope = await encryptRoomExport(doc, exportPass);
      const blob = new Blob([JSON.stringify(envelope, null, 2)], { type: 'application/json' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `${(room.name || 'room').replace(/[^a-zA-Z0-9_-]/g, '_')}.halo-export.json`;
      a.click();
      URL.revokeObjectURL(url);
      setExportPass('');
      setStatus(`Encrypted export downloaded (${events.length} messages).`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Export failed.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,580px)] max-h-[88vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Shield className="h-5 w-5 text-[var(--halo-accent)]" /> Room Administration &amp; Export
          </DialogTitle>
          <DialogDescription>
            Your power level: {caps.ownPowerLevel === 'infinite' ? 'Creator (∞)' : caps.ownPowerLevel}
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-4 text-xs">
          {error && <p role="alert" className="rounded-lg border border-[var(--halo-danger)]/35 bg-[var(--halo-danger)]/10 px-3 py-2 text-[var(--halo-danger)]">{error}</p>}
          {status && <p role="status" className="rounded-lg border border-[var(--halo-accent)]/30 bg-[var(--halo-accent)]/10 px-3 py-2">{status}</p>}

          {caps.canChangeJoinRules && (
            <div className="space-y-1.5">
              <label className="font-semibold text-[var(--halo-text-secondary)]">Join Rule</label>
              <div className="flex gap-2">
                <select value={joinRule} onChange={(e) => setJoinRule(e.target.value as 'invite' | 'knock' | 'public')} className="h-8 flex-1 rounded border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2">
                  <option value="invite">Invite only</option>
                  <option value="knock">Ask to join (knock)</option>
                  <option value="public">Public</option>
                </select>
                <Button size="small" variant="accent" disabled={busy} onClick={() => void saveJoinRule()}>Save</Button>
              </div>
            </div>
          )}

          {caps.canChangeHistoryVisibility && (
            <div className="space-y-1.5">
              <label className="font-semibold text-[var(--halo-text-secondary)]">History Visibility</label>
              <div className="flex gap-2">
                <select value={historyVis} onChange={(e) => setHistoryVis(e.target.value as 'shared' | 'invited' | 'joined')} className="h-8 flex-1 rounded border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-2">
                  <option value="shared">Members since room start</option>
                  <option value="invited">Members since invited</option>
                  <option value="joined">Members since joined</option>
                </select>
                <Button size="small" variant="accent" disabled={busy} onClick={() => void saveHistoryVis()}>Save</Button>
              </div>
            </div>
          )}

          {caps.canChangeAddresses && (
            <div className="space-y-1.5">
              <label className="font-semibold text-[var(--halo-text-secondary)]">Canonical Alias</label>
              <div className="flex gap-2">
                <Input value={aliasInput} onChange={(e) => setAliasInput(e.target.value)} placeholder="#room:server" className="h-8 flex-1 text-xs" />
                <Button size="small" variant="accent" disabled={busy || !aliasInput.trim()} onClick={() => void setCanonicalAlias()}>Set</Button>
              </div>
            </div>
          )}

          {caps.canChangeServerACL && (
            <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
              <label className="font-semibold text-[var(--halo-text-secondary)]">Server ACLs (`m.room.server_acl`)</label>
              <Input value={aclAllow} onChange={(e) => setAclAllow(e.target.value)} placeholder="Allow globs (e.g. *)" className="h-8 text-xs" />
              <Input value={aclDeny} onChange={(e) => setAclDeny(e.target.value)} placeholder="Deny globs (comma separated)" className="h-8 text-xs" />
              <label className="flex items-center gap-2 cursor-pointer">
                <input type="checkbox" checked={aclAllowIp} onChange={(e) => setAclAllowIp(e.target.checked)} />
                Allow IP literal server names
              </label>
              <Button size="small" variant="secondary" disabled={busy} onClick={() => void saveServerAcl()}>Save ACL</Button>
            </div>
          )}

          {knocks.length > 0 && caps.canInvite && (
            <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
              <div className="font-semibold text-[var(--halo-text-secondary)]">Join Requests ({knocks.length})</div>
              {knocks.map((k) => (
                <div key={k.userId} className="flex items-center justify-between gap-2 rounded border border-[var(--halo-border)] px-2.5 py-1.5">
                  <span className="font-mono truncate">{k.userId}</span>
                  <div className="flex gap-1">
                    <Button size="small" variant="accent" disabled={busy} onClick={() => void client?.invite(roomId, k.userId)}>Approve</Button>
                    {caps.canKick && (
                      <Button size="small" variant="danger" disabled={busy} onClick={() => void client?.kick(roomId, k.userId)}>Decline</Button>
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}

          {banned.length > 0 && caps.canUnban && (
            <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
              <div className="font-semibold text-[var(--halo-text-secondary)]">Banned Members ({banned.length})</div>
              {banned.map((b) => (
                <div key={b.userId} className="flex items-center justify-between gap-2 rounded border border-[var(--halo-border)] px-2.5 py-1.5">
                  <span className="font-mono truncate">{b.userId}</span>
                  <Button size="small" variant="secondary" disabled={busy} onClick={() => void client?.unban(roomId, b.userId)}>Unban</Button>
                </div>
              ))}
            </div>
          )}

          <div className="space-y-2 pt-2 border-t border-[var(--halo-border)]">
            <label className="font-semibold text-[var(--halo-text-secondary)]">Encrypted Room Export (`one.mbm.halo.room_export.v1`)</label>
            <div className="flex gap-2">
              <Input
                type="password"
                value={exportPass}
                onChange={(e) => setExportPass(e.target.value)}
                placeholder="Passphrase (min 8 chars)"
                className="h-8 flex-1 text-xs"
              />
              <Button size="small" variant="accent" disabled={busy || exportPass.length < 8} onClick={() => void handleExport()}>
                <Download className="h-3.5 w-3.5" /> Export
              </Button>
            </div>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
