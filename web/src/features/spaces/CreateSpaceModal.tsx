import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';
import { useMatrixStore } from '@/stores/matrixStore';
import * as sdk from 'matrix-js-sdk';

interface CreateSpaceModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function CreateSpaceModal({ open, onOpenChange }: CreateSpaceModalProps) {
  const { refreshRooms, setSelectedSpace } = useMatrixStore();
  const [name, setName] = useState('');
  const [topic, setTopic] = useState('');
  const [isPublic, setIsPublic] = useState(false);
  const [invitesText, setInvitesText] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleCreate() {
    const client = haloMatrix.getClient();
    if (!client || !name.trim()) return;
    setBusy(true);
    setError(null);
    try {
      const invite = invitesText
        .split(/[,\s]+/)
        .map((s) => s.trim())
        .filter((s) => s.startsWith('@') && s.includes(':'));
      const resp = await client.createRoom({
        name: name.trim(),
        topic: topic.trim() || undefined,
        visibility: isPublic ? sdk.Visibility.Public : sdk.Visibility.Private,
        preset: isPublic ? sdk.Preset.PublicChat : sdk.Preset.PrivateChat,
        invite: invite.length > 0 ? invite : undefined,
        creation_content: { type: 'm.space' },
      });
      setName('');
      setTopic('');
      setInvitesText('');
      await refreshRooms();
      setSelectedSpace(resp.room_id);
      onOpenChange(false);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not create space.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,460px)]">
        <DialogHeader>
          <DialogTitle>Create Space</DialogTitle>
          <DialogDescription>Group related rooms and people into a Matrix Space.</DialogDescription>
        </DialogHeader>
        <div className="space-y-3 text-xs">
          <Input value={name} onChange={(e) => setName(e.target.value)} placeholder="Space name" />
          <Input value={topic} onChange={(e) => setTopic(e.target.value)} placeholder="Description (optional)" />
          <div className="flex gap-2">
            <Button size="small" variant={!isPublic ? 'accent' : 'secondary'} onClick={() => setIsPublic(false)}>
              Private
            </Button>
            <Button size="small" variant={isPublic ? 'accent' : 'secondary'} onClick={() => setIsPublic(true)}>
              Public
            </Button>
          </div>
          <Input
            value={invitesText}
            onChange={(e) => setInvitesText(e.target.value)}
            placeholder="Invite @user:server (optional)"
          />
          {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
          <div className="flex justify-end gap-2 pt-2">
            <Button variant="secondary" size="compact" onClick={() => onOpenChange(false)}>Cancel</Button>
            <Button variant="accent" size="compact" disabled={busy || !name.trim()} onClick={() => void handleCreate()}>
              {busy ? 'Creating…' : 'Create Space'}
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
