import { useRef, useState, type ReactNode } from 'react';
import { Check, ImagePlus } from 'lucide-react';
import {
  backgroundLabel,
  findGraphic,
  findPalette,
  findScene,
  PHOTO_BLUR_MAX,
  PHOTO_DIM_DEFAULT,
  PHOTO_DIM_MAX,
  resolveBackgroundStyle,
  resolveBubbleTheme,
  type BackgroundConfig,
  type DarkStyle,
  type Intensity,
} from '@/domain/appearance';
import { GRAPHICS, PALETTES, SCENES, type Graphic, type Scene } from '@/domain/backdropCatalogue';
import { SettingsSwitch } from '@/features/settings/SettingsControls';
import { cn } from '@/lib/utils';
import { useAuthStore } from '@/stores/authStore';
import { ChatBackdrop } from './ChatBackdrop';
import { prepareBackgroundPhoto } from './photo';

const FILTERS = [
  ['all', 'All'],
  ['graphic', 'Graphic'],
  ['atmosphere', 'Atmosphere'],
  ['textured', 'Textured'],
  ['illustrated', 'Illustrated'],
  ['photo', 'Photo'],
] as const;
type Filter = (typeof FILTERS)[number][0];

const INTENSITIES: ReadonlyArray<readonly [Intensity, string]> = [
  ['subtle', 'Subtle'],
  ['balanced', 'Balanced'],
  ['vivid', 'Vivid'],
];
const DARK_STYLES: ReadonlyArray<readonly [DarkStyle, string]> = [
  ['oledInk', 'Luminous'],
  ['tintedCanvas', 'Tinted'],
];
/** A drawing repeats too rarely to be recognised in a thumbnail at its full size. */
const THUMBNAIL_SCALE = 0.58;

interface ChatBackgroundPickerProps {
  /** What was chosen here; null is the default. */
  value: BackgroundConfig | null;
  /** For one chat: what it shows while nothing is chosen for it. Left out when choosing for every chat. */
  inherited?: BackgroundConfig | null;
  onChange: (next: BackgroundConfig | null) => void;
}

/** Every background there is, with the controls of the one that is chosen. Used for all chats and for a single one. */
export function ChatBackgroundPicker({ value, inherited, onChange }: ChatBackgroundPickerProps) {
  const isDark = useAuthStore((s) => s.resolvedTheme === 'dark');
  const bubbleTheme = useAuthStore((s) => s.preferences.bubbleTheme);
  const updatePreferences = useAuthStore((s) => s.updatePreferences);
  const [filter, setFilter] = useState<Filter>('all');
  const [preparing, setPreparing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);

  const forOneChat = inherited !== undefined;
  const shown = value ?? inherited ?? null;
  const shownScene = shown?.kind === 'scene' ? findScene(shown.name) : undefined;
  const shownGraphic = shown?.kind === 'graphic' ? findGraphic(shown.name) : undefined;
  const graphic = value?.kind === 'graphic' ? shownGraphic : undefined;
  const pair = shownScene ?? shownGraphic;
  const scenes = SCENES.filter((scene) => filter === 'all' || filter === scene.category);
  const graphics = filter === 'all' || filter === 'graphic' ? GRAPHICS : [];

  async function choosePhoto(file: File) {
    setError(null);
    setPreparing(true);
    try {
      const photoDataUrl = await prepareBackgroundPhoto(file);
      onChange({
        kind: 'photo',
        photoDataUrl,
        blur: shown?.blur ?? 0,
        dim: shown?.dim ?? PHOTO_DIM_DEFAULT,
        autoDimInDarkMode: shown?.autoDimInDarkMode ?? true,
      });
    } catch {
      setError('This photo couldn’t be opened. Try a JPEG or PNG.');
    } finally {
      setPreparing(false);
    }
  }

  const sceneTile = (scene: Scene) => {
    const config: BackgroundConfig = { kind: 'scene', name: scene.id, showsPattern: shownScene ? shown?.showsPattern : undefined };
    return (
      <Tile
        key={scene.id}
        label={scene.label}
        selected={value?.kind === 'scene' && shownScene?.id === scene.id}
        config={config}
        isDark={isDark}
        onClick={() => onChange(config)}
      />
    );
  };
  const graphicTile = (item: Graphic) => {
    const selected = graphic?.id === item.id;
    const config: BackgroundConfig = selected
      ? value!
      : { kind: 'graphic', name: item.id, intensity: shownGraphic && shown?.intensity, darkStyle: shownGraphic && shown?.darkStyle };
    return <Tile key={item.id} label={item.label} selected={selected} config={config} isDark={isDark} onClick={() => onChange(config)} />;
  };

  return (
    <div role="group" aria-label="Chat background" className="@container space-y-3">
      <div role="group" aria-label="Show" className="flex flex-wrap gap-1.5">
        {FILTERS.map(([id, label]) => (
          <Chip key={id} active={filter === id} onClick={() => setFilter(id)}>{label}</Chip>
        ))}
      </div>

      {shownScene && (
        <SettingsSwitch
          label="Show pattern"
          checked={shown?.showsPattern !== false}
          onChange={(showsPattern) => onChange({ ...shown!, showsPattern })}
        />
      )}
      {graphic && value && <GraphicControls graphic={graphic} value={value} isDark={isDark} onChange={onChange} />}
      {value?.kind === 'photo' && (
        <div>
          <Slider label="Blur" shown={`${value.blur ?? 0} px`} value={value.blur ?? 0} max={PHOTO_BLUR_MAX} step={1} onChange={(blur) => onChange({ ...value, blur })} />
          <Slider
            label="Dim"
            shown={`${Math.round((value.dim ?? PHOTO_DIM_DEFAULT) * 100)}%`}
            value={value.dim ?? PHOTO_DIM_DEFAULT}
            max={PHOTO_DIM_MAX}
            step={0.01}
            onChange={(dim) => onChange({ ...value, dim })}
          />
          <SettingsSwitch
            label="Dim more in dark mode"
            checked={value.autoDimInDarkMode ?? true}
            onChange={(autoDimInDarkMode) => onChange({ ...value, autoDimInDarkMode })}
          />
        </div>
      )}
      {pair && (
        <div className="flex min-h-9 items-center justify-between gap-2 px-1 text-[13px] text-[var(--halo-text-secondary)]">
          <span>Goes well with {resolveBubbleTheme(pair.pairsWith).label} messages</span>
          {resolveBubbleTheme(bubbleTheme).id === pair.pairsWith ? (
            <span className="font-semibold">In use</span>
          ) : (
            <Chip active={false} onClick={() => void updatePreferences({ bubbleTheme: pair.pairsWith })}>
              {forOneChat ? 'Use in every chat' : 'Use'}
            </Chip>
          )}
        </div>
      )}

      {(filter === 'all' || filter === 'photo') && (
        <Grid>
          {forOneChat && filter === 'all' && (
            <Tile label="Default" selected={value === null} config={inherited} isDark={isDark} onClick={() => onChange(null)} />
          )}
          {filter === 'all' && (
            <Tile
              label="Plain"
              selected={forOneChat ? value?.kind === 'plain' : !value || value.kind === 'plain'}
              config={null}
              isDark={isDark}
              onClick={() => onChange(forOneChat ? { kind: 'plain' } : null)}
            />
          )}
          <Tile
            label={preparing ? 'Opening…' : value?.kind === 'photo' ? 'Change photo' : 'Your photo'}
            selected={value?.kind === 'photo'}
            config={value?.kind === 'photo' ? value : null}
            isDark={isDark}
            disabled={preparing}
            icon={value?.kind === 'photo' ? undefined : <ImagePlus className="h-5 w-5 text-[var(--halo-paper-ink)]" />}
            onClick={() => fileRef.current?.click()}
          />
        </Grid>
      )}
      <input
        ref={fileRef}
        type="file"
        accept="image/*"
        aria-label="Background photo"
        className="hidden"
        onChange={(e) => {
          const file = e.target.files?.[0];
          e.target.value = '';
          if (file) void choosePhoto(file);
        }}
      />
      {error && <p role="alert" className="px-1 text-[13px] text-[var(--halo-danger)]">{error}</p>}

      {graphics.length > 0 && (
        <>
          <Section title="Doodles">{graphics.filter((item) => item.family === 'doodle').map(graphicTile)}</Section>
          <Section title="Scenic">{graphics.filter((item) => item.family === 'scenic').map(graphicTile)}</Section>
        </>
      )}
      {filter === 'all' ? <Section title="Color and texture">{scenes.map(sceneTile)}</Section> : scenes.length > 0 && <Grid>{scenes.map(sceneTile)}</Grid>}

      <p className="px-1 text-[13px] leading-[18px] text-[var(--halo-text-secondary)]">
        {forOneChat ? 'For this chat.' : 'For every chat that has no background of its own.'} Kept in this browser; only you see it.
        {' '}A photo is saved without its location.
      </p>
    </div>
  );
}

function GraphicControls({ graphic, value, isDark, onChange }: {
  graphic: Graphic;
  value: BackgroundConfig;
  isDark: boolean;
  onChange: (next: BackgroundConfig) => void;
}) {
  const darkStyle = value.darkStyle ?? 'oledInk';
  const active = findPalette(value.palette, graphic).id;
  return (
    <div className="space-y-3 px-1">
      <Options title="Intensity" options={INTENSITIES} value={value.intensity ?? 'balanced'} onChange={(intensity) => onChange({ ...value, intensity })} />
      {graphic.tiled && (
        <>
          <div role="group" aria-label="Palette">
            <h4 className="pb-1.5 text-[13px] text-[var(--halo-text-secondary)]">Palette</h4>
            <div className="grid grid-cols-4 gap-2 @md:grid-cols-8">
              {PALETTES.map((palette) => {
                const colors = isDark ? (darkStyle === 'oledInk' ? palette.glow : palette.dark) : palette.light;
                return (
                  <button
                    key={palette.id}
                    type="button"
                    aria-label={palette.label}
                    title={palette.label}
                    aria-pressed={active === palette.id}
                    onClick={() => onChange({ ...value, palette: palette.id === graphic.palette ? undefined : palette.id })}
                    className={cn(
                      'flex h-9 cursor-pointer items-center justify-center rounded-full border border-[var(--halo-border-strong)]',
                      active === palette.id && 'outline-2 outline-offset-2 outline-[var(--halo-paper-own)]',
                    )}
                    style={{ background: `linear-gradient(135deg, ${colors.join(', ')})` }}
                  >
                    {active === palette.id && <Selected />}
                  </button>
                );
              })}
            </div>
          </div>
          <Options title="In dark mode" options={DARK_STYLES} value={darkStyle} onChange={(next) => onChange({ ...value, darkStyle: next })} />
        </>
      )}
    </div>
  );
}

function Options<T extends string>({ title, options, value, onChange }: {
  title: string;
  options: ReadonlyArray<readonly [T, string]>;
  value: T;
  onChange: (next: T) => void;
}) {
  return (
    <div role="group" aria-label={title} className="flex flex-wrap items-center gap-1.5">
      <span className="mr-auto text-[13px] text-[var(--halo-text-secondary)]">{title}</span>
      {options.map(([id, label]) => (
        <Chip key={id} active={value === id} onClick={() => onChange(id)}>{label}</Chip>
      ))}
    </div>
  );
}

function Chip({ active, onClick, children }: { active: boolean; onClick: () => void; children: ReactNode }) {
  return (
    <button
      type="button"
      aria-pressed={active}
      onClick={onClick}
      className={cn(
        'min-h-8 cursor-pointer rounded-full px-3 text-[13px]',
        active ? 'bg-[var(--halo-paper-own)] font-semibold text-white' : 'bg-[var(--halo-paper-own-card)] text-[var(--halo-paper-ink)]',
      )}
    >
      {children}
    </button>
  );
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div>
      <h4 className="px-1 pb-1 text-[13px] font-semibold text-[var(--halo-text-secondary)]">{title}</h4>
      <Grid>{children}</Grid>
    </div>
  );
}

function Grid({ children }: { children: ReactNode }) {
  return <div className="grid grid-cols-3 gap-1 @md:grid-cols-5">{children}</div>;
}

function Tile({ label, selected, config, isDark, icon, disabled, onClick }: {
  label: string;
  selected: boolean;
  config: BackgroundConfig | null | undefined;
  isDark: boolean;
  icon?: ReactNode;
  disabled?: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      aria-pressed={selected}
      aria-label={label === 'Default' && config ? `Default: ${backgroundLabel(config)}` : undefined}
      disabled={disabled}
      onClick={onClick}
      className="flex min-w-0 cursor-pointer flex-col items-center gap-1.5 rounded-[14px] p-1.5 text-xs hover:bg-[var(--halo-paper-own-card)] disabled:cursor-default"
    >
      <span
        className={cn(
          'relative flex h-16 w-full items-center justify-center overflow-hidden rounded-[12px] border border-[var(--halo-border-strong)] bg-[var(--halo-bg-primary)]',
          selected && 'outline-2 outline-offset-2 outline-[var(--halo-paper-own)]',
        )}
      >
        <ChatBackdrop spec={resolveBackgroundStyle(config ?? undefined, isDark)} tileScale={THUMBNAIL_SCALE} />
        {icon}
        {selected && <Selected />}
      </span>
      <span className={cn('max-w-full truncate', selected && 'font-semibold')}>{label}</span>
    </button>
  );
}

function Selected() {
  return (
    <span className="relative flex h-5 w-5 items-center justify-center rounded-full bg-[var(--halo-paper-own)] text-white">
      <Check className="h-3.5 w-3.5" strokeWidth={3} />
    </span>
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
      <span className="w-10">{label}</span>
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
