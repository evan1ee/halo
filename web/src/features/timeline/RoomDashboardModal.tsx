import { Award, BarChart3, CheckSquare, Gift, Receipt } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { HaloPill } from '@/components/ui/badge';
import type { RoomDashboardSnapshot } from '@/domain/roomDashboard';

interface RoomDashboardModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  snapshot: RoomDashboardSnapshot;
  onOpenBadges: () => void;
  onJump: (eventId: string) => void;
}

export function RoomDashboardModal({
  open,
  onOpenChange,
  snapshot,
  onOpenBadges,
  onJump,
}: RoomDashboardModalProps) {
  const sections = [
    { label: 'Open To-dos', count: snapshot.openTodosCount, icon: CheckSquare },
    { label: 'Unsettled Expenses', count: snapshot.unsettledLedgersCount, icon: Receipt },
    { label: 'Open Polls', count: snapshot.openPollsCount, icon: BarChart3 },
    { label: 'Active Cards', count: snapshot.activeCardsCount, icon: Gift },
    { label: 'Pending Badges', count: snapshot.pendingBadgesCount, icon: Award },
  ];

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)] max-h-[82vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>Room Dashboard</DialogTitle>
          <DialogDescription>Everything active right now in this chat.</DialogDescription>
        </DialogHeader>

        <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">
          {sections.map(({ label, count, icon: Icon }) => (
            <div key={label} className="rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 space-y-1">
              <div className="flex items-center justify-between">
                <Icon className="h-4 w-4 text-[var(--halo-accent)]" />
                <HaloPill tone={count > 0 ? 'accent' : 'neutral'}>{count}</HaloPill>
              </div>
              <div className="text-[11px] font-medium">{label}</div>
            </div>
          ))}
        </div>

        <div className="space-y-3 pt-2 text-xs">
          {snapshot.pendingBadges.length > 0 && (
            <button
              type="button"
              onClick={() => {
                onOpenChange(false);
                onOpenBadges();
              }}
              className="w-full rounded-lg border border-[var(--halo-warning)]/40 bg-[var(--halo-warning)]/10 px-3 py-2 text-left font-medium cursor-pointer"
            >
              You have {snapshot.pendingBadges.length} pending badge{snapshot.pendingBadges.length === 1 ? '' : 's'} awaiting your response →
            </button>
          )}
          {snapshot.lists.map((l) => (
            <button
              key={l.eventId}
              type="button"
              onClick={() => {
                onJump(l.eventId);
                onOpenChange(false);
              }}
              className="w-full flex items-center justify-between rounded-lg border border-[var(--halo-border)] px-3 py-2 text-left hover:border-[var(--halo-accent)] cursor-pointer"
            >
              <span className="font-medium truncate">📋 {l.title}</span>
              <span className="text-[var(--halo-text-secondary)] shrink-0">
                {l.items.filter((i) => !i.checked).length} open
              </span>
            </button>
          ))}
          {snapshot.polls.map((p) => (
            <button
              key={p.eventId}
              type="button"
              onClick={() => {
                onJump(p.eventId);
                onOpenChange(false);
              }}
              className="w-full flex items-center justify-between rounded-lg border border-[var(--halo-border)] px-3 py-2 text-left hover:border-[var(--halo-accent)] cursor-pointer"
            >
              <span className="font-medium truncate">📊 {p.question}</span>
              <span className="text-[var(--halo-text-secondary)] shrink-0">{p.totalVoters} votes</span>
            </button>
          ))}
          {snapshot.cards.map((c) => (
            <button
              key={c.eventId}
              type="button"
              onClick={() => {
                onJump(c.eventId);
                onOpenChange(false);
              }}
              className="w-full flex items-center justify-between rounded-lg border border-[var(--halo-border)] px-3 py-2 text-left hover:border-[var(--halo-accent)] cursor-pointer"
            >
              <span className="font-medium truncate">{c.art.emoji ?? '🎁'} {c.title}</span>
              <HaloPill tone="accent" className="capitalize">{c.phase}</HaloPill>
            </button>
          ))}
        </div>
      </DialogContent>
    </Dialog>
  );
}
