import { useState } from 'react';
import { Flag } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { haloMatrix } from '@/matrix/client';

const REASONS = ['Spam', 'Harassment or hate', 'Inappropriate content', 'Other'] as const;

interface ReportModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  roomId: string;
  eventId?: string;
  targetUserId?: string;
  onDone?: () => void;
}

export function ReportModal({ open, onOpenChange, roomId, eventId, targetUserId, onDone }: ReportModalProps) {
  const [reason, setReason] = useState<(typeof REASONS)[number]>('Spam');
  const [details, setDetails] = useState('');
  const [alsoFollowUp, setAlsoFollowUp] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [sent, setSent] = useState(false);

  const isRoomReport = !eventId;
  const serverHost = haloMatrix.getClient()?.getDomain() ?? 'your homeserver';

  async function handleSubmit() {
    const client = haloMatrix.getClient();
    if (!client) return;
    setBusy(true);
    setError(null);
    const fullReason = details.trim() ? `${reason}: ${details.trim()}` : reason;
    try {
      const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
      const token = client.getAccessToken();
      const path = eventId
        ? `/_matrix/client/v3/rooms/${encodeURIComponent(roomId)}/report/${encodeURIComponent(eventId)}`
        : `/_matrix/client/v3/rooms/${encodeURIComponent(roomId)}/report`;
      const resp = await fetch(`${baseUrl}${path}`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
        body: JSON.stringify({ reason: fullReason }),
      });
      if (!resp.ok) throw new Error(`Report failed (${resp.status}).`);

      if (alsoFollowUp) {
        if (isRoomReport) {
          await haloMatrix.leaveRoom(roomId).catch(() => setError('Reported, but could not leave room.'));
        } else if (targetUserId) {
          await client.setIgnoredUsers([...(client.getIgnoredUsers() ?? []), targetUserId]).catch(() => {
            setError('Reported, but could not block user.');
          });
        }
      }
      setSent(true);
      onDone?.();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not send report.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,460px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Flag className="h-4 w-4 text-[var(--halo-danger)]" />
            {isRoomReport ? 'Report Room' : 'Report Message'}
          </DialogTitle>
          <DialogDescription>
            This report is sent to the administrators of <strong>{serverHost}</strong>.
          </DialogDescription>
        </DialogHeader>

        {sent ? (
          <div className="space-y-3 text-xs">
            <p className="rounded-lg bg-[var(--halo-success)]/12 px-3 py-2 text-[var(--halo-success)] font-medium">
              Report submitted to {serverHost}.
            </p>
            {error && <p className="text-[var(--halo-warning)]">{error}</p>}
            <div className="flex justify-end">
              <Button variant="accent" size="compact" onClick={() => onOpenChange(false)}>Done</Button>
            </div>
          </div>
        ) : (
          <div className="space-y-3 text-xs">
            <div className="space-y-1.5">
              {REASONS.map((r) => (
                <label key={r} className="flex items-center gap-2 cursor-pointer">
                  <input type="radio" name="reason" checked={reason === r} onChange={() => setReason(r)} />
                  <span>{r}</span>
                </label>
              ))}
            </div>
            <Input
              value={details}
              onChange={(e) => setDetails(e.target.value)}
              placeholder="Additional details (optional)"
              className="text-xs"
            />
            {(isRoomReport || targetUserId) && (
              <label className="flex items-center gap-2 cursor-pointer">
                <input
                  type="checkbox"
                  checked={alsoFollowUp}
                  onChange={(e) => setAlsoFollowUp(e.target.checked)}
                />
                <span>
                  {isRoomReport ? 'Also leave this room' : `Also block ${targetUserId?.split(':')[0]}`}
                </span>
              </label>
            )}
            {error && <p role="alert" className="text-[var(--halo-danger)]">{error}</p>}
            <div className="flex justify-end gap-2 pt-2">
              <Button variant="secondary" size="compact" onClick={() => onOpenChange(false)}>Cancel</Button>
              <Button variant="danger" size="compact" disabled={busy} onClick={() => void handleSubmit()}>
                Send Report
              </Button>
            </div>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
