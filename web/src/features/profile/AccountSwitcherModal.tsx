import { Check, LogOut, Users } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';

interface AccountSwitcherModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export function AccountSwitcherModal({ open, onOpenChange }: AccountSwitcherModalProps) {
  const { session, sessions, switchAccount, logout } = useAuthStore();

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,440px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Users className="h-4 w-4 text-[var(--halo-accent)]" /> Accounts
          </DialogTitle>
          <DialogDescription>Switch between saved accounts in this browser.</DialogDescription>
        </DialogHeader>

        <div className="space-y-2 text-xs">
          {sessions.map((s) => {
            const active = s.userId === session?.userId;
            return (
              <div
                key={s.userId}
                className="flex items-center justify-between gap-2 rounded-lg border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] px-3 py-2"
              >
                <button
                  type="button"
                  onClick={() => {
                    if (!active) void switchAccount(s.userId);
                    onOpenChange(false);
                  }}
                  className="min-w-0 flex-1 text-left cursor-pointer"
                >
                  <div className="font-semibold truncate flex items-center gap-1.5">
                    <span>{s.userId}</span>
                    {active && <Check className="h-3.5 w-3.5 text-[var(--halo-success)]" />}
                  </div>
                  <div className="text-[10px] text-[var(--halo-text-secondary)] truncate">{s.homeserverUrl}</div>
                </button>
                {!active && (
                  <Button
                    size="iconSm"
                    variant="ghost"
                    title="Remove account"
                    onClick={() => {
                      if (!window.confirm(`Remove ${s.userId} from this browser?`)) return;
                      void HaloStorage.deleteSession(s.userId).then(async () => {
                        const remaining = await HaloStorage.listSessions();
                        useAuthStore.setState({ sessions: remaining });
                      });
                    }}
                  >
                    <LogOut className="h-3.5 w-3.5 text-[var(--halo-danger)]" />
                  </Button>
                )}
              </div>
            );
          })}
          <div className="flex justify-end pt-2 border-t border-[var(--halo-border)]">
            <Button size="compact" variant="danger" onClick={() => void logout().then(() => onOpenChange(false))}>
              Sign out current account
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
