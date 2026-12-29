import { useEffect, useRef, useState } from 'react';
import { Copy, Smile, Trash2, Upload } from 'lucide-react';
import { HaloAvatar } from '@/components/ui/avatar';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { formatStatusExpiryText } from '@/domain/emojiStatus';
import { haloMatrix } from '@/matrix/client';
import { useAuthStore } from '@/stores/authStore';
import { StatusPickerModal } from './StatusPickerModal';

const MAX_AVATAR_BYTES = 5 * 1024 * 1024;

interface ProfileModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function ProfileModal({ open, onOpenChange }: ProfileModalProps) {
  const userId = useAuthStore((s) => s.session?.userId ?? '');
  const [displayName, setDisplayName] = useState('');
  const [avatarUrl, setAvatarUrl] = useState<string | null>(null);
  const [statusEmoji, setStatusEmoji] = useState<string | null>(null);
  const [ignored, setIgnored] = useState<string[]>([]);
  const [statusPickerOpen, setStatusPickerOpen] = useState(false);
  const [status, setStatus] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    if (!open) return;
    const client = haloMatrix.getClient();
    if (!client || !userId) return;
    let active = true;
    void client.getProfileInfo(userId).then((info) => {
      if (!active) return;
      setDisplayName(info.displayname ?? '');
      setAvatarUrl(typeof info.avatar_url === 'string' && info.avatar_url ? info.avatar_url : null);
      const st = (info as Record<string, unknown>)['org.matrix.msc4426.status'] as { emoji?: string } | undefined;
      setStatusEmoji(st?.emoji ?? null);
    }).catch(() => {});
    const timer = window.setTimeout(() => {
      if (active) setIgnored(client.getIgnoredUsers() ?? []);
    }, 0);
    return () => {
      active = false;
      window.clearTimeout(timer);
    };
  }, [open, userId]);

  async function saveDisplayName() {
    const client = haloMatrix.getClient();
    if (!client) return;
    setBusy(true);
    setError(null);
    try {
      await client.setDisplayName(displayName.trim());
      setStatus('Display name updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update display name.');
    } finally {
      setBusy(false);
    }
  }

  async function handleAvatarUpload(file: File) {
    const client = haloMatrix.getClient();
    if (!client) return;
    if (file.size > MAX_AVATAR_BYTES) {
      setError('Avatar image must be 5 MB or smaller.');
      return;
    }
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      const upload = await client.uploadContent(file, { name: file.name, type: file.type || 'image/png' });
      await client.setAvatarUrl(upload.content_uri);
      setAvatarUrl(upload.content_uri);
      setStatus('Avatar updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not upload avatar.');
    } finally {
      setBusy(false);
    }
  }

  async function handleAvatarRemove() {
    const client = haloMatrix.getClient();
    if (!client) return;
    setBusy(true);
    setError(null);
    setStatus(null);
    try {
      await client.setAvatarUrl('');
      setAvatarUrl(null);
      setStatus('Avatar removed.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not remove avatar.');
    } finally {
      setBusy(false);
    }
  }

  async function saveStatus(emoji: string | null, expiresAtMs: number | null) {
    const client = haloMatrix.getClient();
    if (!client) return;
    setError(null);
    setStatus(null);
    const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
    const token = client.getAccessToken();
    const url = `${baseUrl}/_matrix/client/v3/profile/${encodeURIComponent(userId)}/org.matrix.msc4426.status`;
    try {
      const resp = emoji
        ? await fetch(url, {
            method: 'PUT',
            headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
            body: JSON.stringify({
              'org.matrix.msc4426.status': { emoji, text: formatStatusExpiryText(expiresAtMs) },
            }),
          })
        : await fetch(url, { method: 'DELETE', headers: token ? { Authorization: `Bearer ${token}` } : {} });
      if (!resp.ok) {
        const err = (await resp.json().catch(() => ({}))) as { error?: string };
        setError(err.error || `Could not update mood status (${resp.status}).`);
        return;
      }
      setStatusEmoji(emoji);
      setStatus(emoji ? `Status updated to ${emoji}` : 'Status cleared.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not update mood status.');
    }
  }

  async function unblock(targetId: string) {
    const client = haloMatrix.getClient();
    if (!client) return;
    const next = ignored.filter((id) => id !== targetId);
    await client.setIgnoredUsers(next);
    setIgnored(next);
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,480px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>My Profile</DialogTitle>
          <DialogDescription>Edit your avatar, display name, mood status, and blocked users.</DialogDescription>
        </DialogHeader>

        <div className="space-y-4 text-xs">
          <div className="flex items-center gap-3">
            <HaloAvatar name={displayName || userId} seed={userId} mxcUrl={avatarUrl} size="lg" />
            <div className="flex flex-wrap gap-2">
              <input
                ref={fileRef}
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  e.target.value = '';
                  if (file) void handleAvatarUpload(file);
                }}
              />
              <Button size="small" variant="secondary" disabled={busy} onClick={() => fileRef.current?.click()}>
                <Upload className="h-3.5 w-3.5" /> Upload Avatar
              </Button>
              {avatarUrl && (
                <Button size="small" variant="ghost" disabled={busy} onClick={() => void handleAvatarRemove()}>
                  <Trash2 className="h-3.5 w-3.5 text-[var(--halo-danger)]" /> Remove
                </Button>
              )}
            </div>
          </div>

          <div className="flex items-center justify-between gap-2 rounded-lg bg-[var(--halo-bg-secondary)] px-3 py-2">
            <code className="font-mono truncate">{userId}</code>
            <Button size="small" variant="ghost" onClick={() => void navigator.clipboard?.writeText(userId)}>
              <Copy className="h-3.5 w-3.5" />
            </Button>
          </div>

          <div className="space-y-1.5">
            <label className="font-semibold text-[var(--halo-text-secondary)]">Display Name</label>
            <div className="flex gap-2">
              <Input value={displayName} onChange={(e) => setDisplayName(e.target.value)} className="h-8 flex-1 text-xs" />
              <Button size="small" variant="accent" disabled={busy} onClick={() => void saveDisplayName()}>Save</Button>
            </div>
          </div>

          <div className="space-y-1.5">
            <label className="font-semibold text-[var(--halo-text-secondary)]">Mood Status</label>
            <Button size="compact" variant="secondary" className="w-full justify-start" onClick={() => setStatusPickerOpen(true)}>
              <Smile className="h-4 w-4" />
              {statusEmoji ? `Current: ${statusEmoji}` : 'Set a mood status…'}
            </Button>
          </div>

          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
          {status && <p role="status" className="text-[var(--halo-success)]">{status}</p>}

          <div className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
            <div className="font-semibold text-[var(--halo-text-secondary)]">Blocked Users ({ignored.length})</div>
            {ignored.length === 0 ? (
              <p className="text-[var(--halo-text-secondary)]">No blocked users.</p>
            ) : (
              <div className="space-y-1">
                {ignored.map((id) => (
                  <div key={id} className="flex items-center justify-between gap-2 rounded border border-[var(--halo-border)] px-2.5 py-1.5">
                    <span className="font-mono truncate">{id}</span>
                    <Button size="small" variant="secondary" onClick={() => void unblock(id)}>Unblock</Button>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      </DialogContent>
      <StatusPickerModal
        open={statusPickerOpen}
        onOpenChange={setStatusPickerOpen}
        currentEmoji={statusEmoji}
        onSelect={saveStatus}
      />
    </Dialog>
  );
}
