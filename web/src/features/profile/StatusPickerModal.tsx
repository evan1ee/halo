import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { STATUS_EMOJI_CATEGORIES, statusExpiryForPreset } from '@/domain/emojiStatus';

interface StatusPickerModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  currentEmoji: string | null;
  onSelect: (emoji: string | null, expiresAtMs: number | null) => Promise<void>;
}

export function StatusPickerModal({ open, onOpenChange, currentEmoji, onSelect }: StatusPickerModalProps) {
  const [preset, setPreset] = useState<'never' | '30m' | '1h' | 'today'>('1h');
  const [busy, setBusy] = useState(false);

  async function apply(emoji: string | null) {
    setBusy(true);
    try {
      await onSelect(emoji, emoji ? statusExpiryForPreset(preset) : null);
      onOpenChange(false);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(94vw,480px)] max-h-[85vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>Mood Status (MSC4426)</DialogTitle>
          <DialogDescription>Pick a status emoji and how long to show it.</DialogDescription>
        </DialogHeader>

        <div className="space-y-4 text-xs">
          <div className="flex flex-wrap gap-1.5">
            {([
              ['never', 'Never'],
              ['30m', '30 min'],
              ['1h', '1 hour'],
              ['today', 'Today'],
            ] as const).map(([id, label]) => (
              <Button key={id} size="small" variant={preset === id ? 'accent' : 'secondary'} onClick={() => setPreset(id)}>
                {label}
              </Button>
            ))}
          </div>

          <div className="space-y-3">
            {STATUS_EMOJI_CATEGORIES.map((cat) => (
              <div key={cat.id} className="space-y-1">
                <div className="text-[10px] font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
                  {cat.label}
                </div>
                <div className="grid grid-cols-8 gap-1">
                  {cat.emoji.map((em) => (
                    <button
                      key={em}
                      type="button"
                      disabled={busy}
                      onClick={() => void apply(em)}
                      className={`h-9 w-9 rounded-lg border text-xl flex items-center justify-center cursor-pointer ${
                        currentEmoji === em
                          ? 'border-[var(--halo-accent)] bg-[var(--halo-accent)]/15'
                          : 'border-[var(--halo-border)] hover:bg-[var(--halo-bg-secondary)]'
                      }`}
                    >
                      {em}
                    </button>
                  ))}
                </div>
              </div>
            ))}
          </div>

          {currentEmoji && (
            <div className="flex justify-end pt-2 border-t border-[var(--halo-border)]">
              <Button variant="secondary" size="compact" disabled={busy} onClick={() => void apply(null)}>
                Remove Status
              </Button>
            </div>
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}
