import { Award, Bell, CheckSquare, Coins, Compass, CreditCard, Grid, Image as ImageIcon } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';

interface ServicesModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onOpenToday: () => void;
  onOpenCards: () => void;
  onOpenLists: () => void;
  onOpenMedia: () => void;
  onOpenCoinWallet: () => void;
  onOpenBadges: () => void;
  onOpenExplore: () => void;
}

export function ServicesModal({
  open,
  onOpenChange,
  onOpenToday,
  onOpenCards,
  onOpenLists,
  onOpenMedia,
  onOpenCoinWallet,
  onOpenBadges,
  onOpenExplore,
}: ServicesModalProps) {
  const tiles = [
    { label: 'Today', desc: 'Reminders & attention', icon: Bell, action: onOpenToday },
    { label: 'Media Gallery', desc: 'Photos, videos & files', icon: ImageIcon, action: onOpenMedia },
    { label: 'Lists & Expenses', desc: 'To-dos & shared ledgers', icon: CheckSquare, action: onOpenLists },
    { label: 'Halo Cards', desc: 'Received & sent cards', icon: CreditCard, action: onOpenCards },
    { label: 'Coin Wallet', desc: 'Encrypted room ledgers', icon: Coins, action: onOpenCoinWallet },
    { label: 'Halo Badges', desc: 'Pending & collected honors', icon: Award, action: onOpenBadges },
    { label: 'Explore Rooms', desc: 'Public Matrix directory', icon: Compass, action: onOpenExplore },
  ];

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,520px)]">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Grid className="h-5 w-5 text-[var(--halo-accent)]" /> Services
          </DialogTitle>
          <DialogDescription>Cross-room collections and discovery across Halo.</DialogDescription>
        </DialogHeader>

        <div className="grid grid-cols-2 sm:grid-cols-3 gap-2.5">
          {tiles.map(({ label, desc, icon: Icon, action }) => (
            <button
              key={label}
              type="button"
              onClick={() => {
                onOpenChange(false);
                action();
              }}
              className="flex flex-col items-start gap-1.5 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3.5 text-left hover:border-[var(--halo-accent)] transition-colors cursor-pointer"
            >
              <Icon className="h-5 w-5 text-[var(--halo-accent)]" />
              <div className="font-semibold text-sm">{label}</div>
              <div className="text-[11px] text-[var(--halo-text-secondary)]">{desc}</div>
            </button>
          ))}
        </div>
      </DialogContent>
    </Dialog>
  );
}
