import { useEffect, useRef, useState } from 'react';
import { Check, Upload } from 'lucide-react';
import { ChatBackdrop } from '@/features/appearance/ChatBackdrop';
import {
  BUBBLE_THEMES,
  GLOBAL_APPEARANCE_ROOM_ID,
  resolveBackgroundStyle,
  resolveBubbleTheme,
  SCENE_BACKGROUNDS,
  type BackgroundConfig,
} from '@/domain/appearance';
import { cn } from '@/lib/utils';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import type { Notice } from './notice';
import { NoticeText, SettingsAction, SettingsGroup, SettingsSwitch } from './SettingsControls';

const MAX_PHOTO_BYTES = 3 * 1024 * 1024;
const THEMES = [
  ['system', 'Automatic'],
  ['light', 'Light'],
  ['dark', 'Dark'],
] as const;

export function AppearancePage() {
  const { session, preferences, updatePreferences, resolvedTheme } = useAuthStore();
  const userId = session?.userId ?? '';
  const isDark = resolvedTheme === 'dark';
  const [background, setBackground] = useState<BackgroundConfig | null>(null);
  const [notice, setNotice] = useState<Notice | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    if (!userId) return;
    let active = true;
    void HaloStorage.getRoomAppearance(userId, GLOBAL_APPEARANCE_ROOM_ID).then((rec) => {
      if (active) setBackground((rec?.background as BackgroundConfig | undefined) ?? null);
    });
    return () => {
      active = false;
    };
  }, [userId]);

  function save(next: BackgroundConfig | null) {
    if (!userId) return;
    setBackground(next);
    setNotice(null);
    const saved = next
      ? HaloStorage.saveRoomAppearance({ userId, roomId: GLOBAL_APPEARANCE_ROOM_ID, background: next, updatedAt: Date.now() })
      : HaloStorage.deleteRoomAppearance(userId, GLOBAL_APPEARANCE_ROOM_ID);
    saved.then(
      () => window.dispatchEvent(new CustomEvent('halo:room-appearance', { detail: { roomId: GLOBAL_APPEARANCE_ROOM_ID } })),
      () => setNotice({ ok: false, text: 'The background couldn’t be saved in this browser.' }),
    );
  }

  function choosePhoto(file: File) {
    if (file.size > MAX_PHOTO_BYTES) {
      setNotice({ ok: false, text: 'Background photo must be 3 MB or smaller.' });
      return;
    }
    const reader = new FileReader();
    reader.onload = () => {
      if (typeof reader.result !== 'string') return;
      save({
        kind: 'photo',
        photoDataUrl: reader.result,
        blur: background?.blur ?? 0,
        dim: background?.dim ?? 0.2,
        autoDimInDarkMode: background?.autoDimInDarkMode ?? true,
      });
    };
    reader.readAsDataURL(file);
  }

  const spec = resolveBackgroundStyle(background ?? undefined, isDark);
  const bubbles = resolveBubbleTheme(preferences.bubbleTheme);
  const isPlain = !background || background.kind === 'plain';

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
        <div role="group" aria-label="Message colors" className="grid grid-cols-3 gap-1 rounded-[20px] bg-[var(--halo-paper-card)] p-2 sm:grid-cols-6">
          {BUBBLE_THEMES.map((theme) => (
            <Swatch
              key={theme.id}
              label={theme.label}
              selected={bubbles.id === theme.id}
              round
              // Tints are laid on the page's colour, as in a chat.
              css={`linear-gradient(${isDark ? theme.ownDark : theme.ownLight}, ${isDark ? theme.ownDark : theme.ownLight}), var(--halo-bg-primary)`}
              onClick={() => void updatePreferences({ bubbleTheme: theme.id })}
            />
          ))}
        </div>
      </section>

      <section>
        <h3 className="px-4 pb-1.5 text-[13px] font-semibold text-[var(--halo-text-secondary)]">Chat background</h3>
        <div role="group" aria-label="Chat background" className="grid grid-cols-3 gap-1 rounded-[20px] bg-[var(--halo-paper-card)] p-2 sm:grid-cols-5">
          <Swatch label="Plain" selected={isPlain} css="var(--halo-bg-primary)" onClick={() => save(null)} />
          {SCENE_BACKGROUNDS.map((scene) => (
            <Swatch
              key={scene.id}
              label={scene.label}
              selected={background?.kind === 'scene' && background.name === scene.id}
              css={isDark ? scene.darkCss : scene.lightCss}
              onClick={() => save({ kind: 'scene', name: scene.id })}
            />
          ))}
          {background?.kind === 'photo' && (
            <Swatch label="Your photo" selected css={`url("${background.photoDataUrl}") center / cover`} onClick={() => {}} />
          )}
        </div>
        <p className="px-4 pt-1.5 text-[13px] leading-[18px] text-[var(--halo-text-secondary)]">
          For every chat that has no background of its own. Kept in this browser.
        </p>
      </section>

      <input
        ref={fileRef}
        type="file"
        accept="image/*"
        aria-label="Background photo"
        className="hidden"
        onChange={(e) => {
          const file = e.target.files?.[0];
          e.target.value = '';
          if (file) choosePhoto(file);
        }}
      />
      <SettingsGroup>
        <SettingsAction icon={Upload} label={background?.kind === 'photo' ? 'Choose another photo' : 'Use your own photo'} onClick={() => fileRef.current?.click()} />
        {background?.kind === 'photo' && (
          <>
            <Slider label="Blur" shown={`${background.blur ?? 0} px`} value={background.blur ?? 0} max={16} step={1} onChange={(blur) => save({ ...background, blur })} />
            <Slider
              label="Dim"
              shown={`${Math.round((background.dim ?? 0) * 100)}%`}
              value={background.dim ?? 0}
              max={0.8}
              step={0.05}
              onChange={(dim) => save({ ...background, dim })}
            />
            <SettingsSwitch
              label="Dim more in dark mode"
              checked={background.autoDimInDarkMode ?? true}
              onChange={(autoDimInDarkMode) => save({ ...background, autoDimInDarkMode })}
            />
          </>
        )}
      </SettingsGroup>
      <NoticeText notice={notice} />
    </>
  );
}

function Swatch({ label, css, selected, round = false, onClick }: { label: string; css: string; selected: boolean; round?: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      aria-pressed={selected}
      onClick={onClick}
      className="flex min-w-0 cursor-pointer flex-col items-center gap-1.5 rounded-[14px] px-1 py-2 text-xs hover:bg-[var(--halo-paper-own-card)]"
    >
      <span
        className={cn(
          'flex h-11 items-center justify-center border border-[var(--halo-border-strong)]',
          round ? 'w-11 rounded-full' : 'w-full max-w-20 rounded-[12px]',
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

function Slider({ label, shown, value, max, step, onChange }: {
  label: string;
  shown: string;
  value: number;
  max: number;
  step: number;
  onChange: (value: number) => void;
}) {
  return (
    <label className="flex min-h-12 items-center gap-3 px-4 py-2 text-[15px]">
      <span className="w-14">{label}</span>
      <input
        type="range"
        min={0}
        max={max}
        step={step}
        value={value}
        onChange={(e) => onChange(Number(e.target.value))}
        className="min-w-0 flex-1 accent-[var(--halo-paper-own)]"
      />
      <span className="w-12 text-right text-sm text-[var(--halo-text-secondary)]">{shown}</span>
    </label>
  );
}
