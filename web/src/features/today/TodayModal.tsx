import { useEffect, useState } from 'react';
import { Bell, Check, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloStorage, type ReminderRecord } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { useMatrixStore } from '@/stores/matrixStore';

interface TodayModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function TodayModal({ open, onOpenChange }: TodayModalProps) {
  const userId = useAuthStore((s) => s.session?.userId ?? '');
  const { rooms, selectRoom } = useMatrixStore();
  const [reminders, setReminders] = useState<ReminderRecord[]>([]);

  useEffect(() => {
    if (!open || !userId) return;
    let active = true;
    void HaloStorage.listReminders(userId).then((rows) => {
      if (active) setReminders(rows);
    });
    return () => {
      active = false;
    };
  }, [open, userId]);

  const mentionRooms = rooms.filter((r) => r.readState.attention);
  const roomNameById = new Map(rooms.map((r) => [r.roomId, r.name]));

  async function dismissReminder(r: ReminderRecord) {
    await HaloStorage.deleteReminder(userId, r.roomId, r.eventId);
    setReminders((prev) => prev.filter((item) => item.key !== r.key));
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,540px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Bell className="h-5 w-5 text-[var(--halo-accent)]" /> Today
          </DialogTitle>
          <DialogDescription>
            Unread attention and local reminders (web reminders notify while a Halo tab is open).
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-4 text-xs">
          <section className="space-y-1.5">
            <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
              Reminders ({reminders.length})
            </h4>
            {reminders.length === 0 ? (
              <p className="text-[var(--halo-text-secondary)] py-2">No saved message reminders.</p>
            ) : (
              <div className="space-y-1.5">
                {reminders.map((r) => (
                  <div key={r.key} className="flex items-start justify-between gap-2 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3">
                    <button
                      type="button"
                      onClick={() => {
                        void selectRoom(r.roomId);
                        onOpenChange(false);
                      }}
                      className="min-w-0 flex-1 text-left cursor-pointer"
                    >
                      <div className="font-semibold truncate">{roomNameById.get(r.roomId) ?? r.roomId}</div>
                      <div className="text-[var(--halo-text-secondary)] truncate">{r.senderName}: {r.preview}</div>
                      <div className="text-[10px] text-[var(--halo-text-secondary)] mt-0.5">
                        Due {new Date(r.fireAt).toLocaleString()}
                      </div>
                    </button>
                    <Button size="iconSm" variant="ghost" title="Done" onClick={() => void dismissReminder(r)}>
                      <Trash2 className="h-3.5 w-3.5 text-[var(--halo-success)]" />
                    </Button>
                  </div>
                ))}
              </div>
            )}
          </section>

          <section className="space-y-1.5 pt-2 border-t border-[var(--halo-border)]">
            <h4 className="font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
              Unread Attention ({mentionRooms.length})
            </h4>
            {mentionRooms.length === 0 ? (
              <p className="text-[var(--halo-text-secondary)] py-2 flex items-center gap-1.5">
                <Check className="h-3.5 w-3.5 text-[var(--halo-success)]" /> You&apos;re all caught up!
              </p>
            ) : (
              <div className="space-y-1.5">
                {mentionRooms.map((r) => (
                  <button
                    key={r.roomId}
                    type="button"
                    onClick={() => {
                      void selectRoom(r.roomId);
                      onOpenChange(false);
                    }}
                    className="w-full flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-border)] px-3 py-2 text-left hover:border-[var(--halo-accent)] cursor-pointer"
                  >
                    <span className="font-medium truncate">{r.name}</span>
                    <span className="font-semibold text-[var(--halo-accent)]">
                      {r.readState.display.kind === 'count' ? r.readState.display.value : '•'}
                    </span>
                  </button>
                ))}
              </div>
            )}
          </section>
        </div>
      </DialogContent>
    </Dialog>
  );
}
