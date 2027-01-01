import { Check } from 'lucide-react';
import { ChatBackdrop } from '@/features/appearance/ChatBackdrop';
import { ChatBackgroundPicker } from '@/features/appearance/ChatBackgroundPicker';
import { useSavedBackground } from '@/features/appearance/useSavedBackground';
import { BUBBLE_THEMES, GLOBAL_APPEARANCE_ROOM_ID, resolveBackgroundStyle, resolveBubbleTheme } from '@/domain/appearance';
import { cn } from '@/lib/utils';
import { useAuthStore } from '@/stores/authStore';
import { NoticeText } from './SettingsControls';

const THEMES = [
  ['system', 'Automatic'],
  ['light', 'Light'],
  ['dark', 'Dark'],
] as const;

export function AppearancePage() {
  const { session, preferences, updatePreferences, resolvedTheme } = useAuthStore();
  const isDark = resolvedTheme === 'dark';
  const { background, save, error } = useSavedBackground(session?.userId ?? '', GLOBAL_APPEARANCE_ROOM_ID);

  const spec = resolveBackgroundStyle(background ?? undefined, isDark);
  const bubbles = resolveBubbleTheme(preferences.bubbleTheme);

  return (
    <>
      <div
        aria-hidden="true"
        className="relative flex flex-col gap-2 overflow-hidden rounded-[20px] border border-[var(--halo-border)] bg-[var(--halo-bg-primary)] p-4 text-[15px]"
      >
        <ChatBackdrop spec={spec} />
        <span className={cn('relative self-start py-2', spec.kind !== 'plain' && 'rounded-[21px] bg-[var(--halo-paper-over)] px-4')}>
          Are you coming on Saturday?
        </span>
        <span
          className="halo-own-bubble relative self-end rounded-[21px] px-4 py-2"
          data-solid={bubbles.solid ? 'true' : undefined}
          style={{ '--halo-bubble-own': isDark ? bubbles.ownDark : bubbles.ownLight } as React.CSSProperties}
        >
          Yes, see you there
        </span>
      </div>

      <section>
        <h3 className="px-4 pb-1.5 text-[13px] font-semibold text-[var(--halo-text-secondary)]">Theme</h3>
        <div role="group" aria-label="Theme" className="flex rounded-full bg-[var(--halo-paper-card)] p-1">
          {THEMES.map(([mode, label]) => (
            <button
              key={mode}
              type="button"
              aria-pressed={preferences.theme === mode}
              onClick={() => void updatePreferences({ theme: mode })}
              className={cn(
                'min-h-10 flex-1 cursor-pointer rounded-full text-sm font-semibold',
                preferences.theme === mode ? 'bg-[var(--halo-paper-own)] text-white' : 'hover:bg-[var(--halo-paper-own-card)]',
              )}
            >
              {label}
            </button>
          ))}
        </div>
      </section>

      <section>
        <h3 className="px-4 pb-1.5 text-[13px] font-semibold text-[var(--halo-text-secondary)]">Message colors</h3>
        <div role="group" aria-label="Message colors" className="grid grid-cols-3 gap-1 rounded-[20px] bg-[var(--halo-paper-card)] p-2 sm:grid-cols-5">
          {BUBBLE_THEMES.map((theme) => (
            <Swatch
              key={theme.id}
              label={theme.label}
              selected={bubbles.id === theme.id}
              css={isDark ? theme.ownDark : theme.ownLight}
              onClick={() => void updatePreferences({ bubbleTheme: theme.id })}
            />
          ))}
        </div>
      </section>

      <section>
        <h3 className="px-4 pb-1.5 text-[13px] font-semibold text-[var(--halo-text-secondary)]">Chat background</h3>
        <div className="rounded-[20px] bg-[var(--halo-paper-card)] p-3">
          <ChatBackgroundPicker value={background} onChange={save} />
        </div>
      </section>
      <NoticeText notice={error ? { ok: false, text: error } : null} />
    </>
  );
}

function Swatch({ label, css, selected, onClick }: { label: string; css: string; selected: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      aria-pressed={selected}
      onClick={onClick}
      className="flex min-w-0 cursor-pointer flex-col items-center gap-1.5 rounded-[14px] px-1 py-2 text-xs hover:bg-[var(--halo-paper-own-card)]"
    >
      <span
        className={cn(
          'flex h-11 w-11 items-center justify-center rounded-full border border-[var(--halo-border-strong)]',
          selected && 'outline-2 outline-offset-2 outline-[var(--halo-paper-own)]',
        )}
        style={{ background: css }}
      >
        {selected && (
          <span className="flex h-5 w-5 items-center justify-center rounded-full bg-[var(--halo-paper-own)] text-white">
            <Check className="h-3.5 w-3.5" strokeWidth={3} />
          </span>
        )}
      </span>
      <span className={cn('max-w-full truncate', selected && 'font-semibold')}>{label}</span>
    </button>
  );
}
