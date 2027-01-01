import type { ComponentType, ReactNode } from 'react';
import { ChevronRight } from 'lucide-react';
import { cn } from '@/lib/utils';
import type { Notice } from './notice';

export function NoticeText({ notice }: { notice: Notice | null }) {
  if (!notice) return null;
  return (
    <p
      role={notice.ok ? 'status' : 'alert'}
      className={cn(
        'rounded-[16px] px-4 py-3 text-sm',
        notice.ok ? 'bg-[var(--halo-paper-own-card)] text-[var(--halo-text-primary)]' : 'bg-[var(--halo-danger)]/10 text-[var(--halo-danger)]',
      )}
    >
      {notice.text}
    </p>
  );
}

/** A card of rows with its heading above and, when something needs explaining, a note below. */
export function SettingsGroup({ title, note, children }: { title?: string; note?: ReactNode; children: ReactNode }) {
  return (
    <section>
      {title && <h3 className="px-4 pb-1.5 text-[13px] font-semibold text-[var(--halo-text-secondary)]">{title}</h3>}
      <div className="divide-y divide-[var(--halo-border)] overflow-hidden rounded-[20px] bg-[var(--halo-paper-card)]">{children}</div>
      {note && <p className="px-4 pt-1.5 text-[13px] leading-[18px] text-[var(--halo-text-secondary)]">{note}</p>}
    </section>
  );
}

const ROW = 'flex min-h-12 w-full items-center gap-3 px-4 py-2 text-left text-[15px]';

/** A label with something at its end. */
export function SettingsRow({ label, children }: { label: ReactNode; children?: ReactNode }) {
  return (
    <div className={ROW}>
      <span className="min-w-0 flex-1">{label}</span>
      {children}
    </div>
  );
}

export function SettingsSwitch({ label, checked, disabled, onChange }: {
  label: string;
  checked: boolean;
  disabled?: boolean;
  onChange: (checked: boolean) => void;
}) {
  return (
    <label className={cn(ROW, disabled ? 'opacity-50' : 'cursor-pointer')}>
      <span className="min-w-0 flex-1">{label}</span>
      <input
        type="checkbox"
        role="switch"
        checked={checked}
        disabled={disabled}
        onChange={(e) => onChange(e.target.checked)}
        className="relative h-[28px] w-[46px] shrink-0 cursor-[inherit] appearance-none rounded-full border border-[var(--halo-text-secondary)] bg-[var(--halo-bg-secondary)] transition-colors before:absolute before:top-[3px] before:left-[3px] before:h-5 before:w-5 before:rounded-full before:bg-[var(--halo-text-secondary)] before:transition-transform checked:border-[var(--halo-paper-own)] checked:bg-[var(--halo-paper-own)] checked:before:translate-x-[18px] checked:before:bg-white motion-reduce:transition-none motion-reduce:before:transition-none"
      />
    </label>
  );
}

export function SettingsSelect({ label, value, disabled, onChange, children }: {
  label: string;
  value: string;
  disabled?: boolean;
  onChange: (value: string) => void;
  children: ReactNode;
}) {
  return (
    <label className={ROW}>
      <span className="min-w-0 flex-1">{label}</span>
      <select
        disabled={disabled}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className="min-h-9 max-w-[60%] cursor-pointer rounded-full border-r-10 border-transparent bg-[var(--halo-paper-own-card)] bg-clip-border pl-3 text-sm font-medium text-[var(--halo-paper-ink)] disabled:cursor-default disabled:opacity-50"
      >
        {children}
      </select>
    </label>
  );
}

/** A row that does something when it is pressed. */
export function SettingsAction({ label, icon: Icon, danger = false, disabled, expanded, onClick }: {
  label: string;
  icon?: ComponentType<{ className?: string }>;
  danger?: boolean;
  disabled?: boolean;
  /** For a row that opens something below itself. */
  expanded?: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      disabled={disabled}
      aria-expanded={expanded}
      onClick={onClick}
      className={cn(
        ROW,
        'cursor-pointer font-medium hover:bg-[var(--halo-paper-own-card)] disabled:cursor-default disabled:opacity-50',
        danger ? 'text-[var(--halo-danger)]' : 'text-[var(--halo-paper-ink)]',
      )}
    >
      {Icon && <Icon className="h-5 w-5 shrink-0" />}
      <span className="min-w-0 flex-1">{label}</span>
      {expanded !== undefined && <ChevronRight className={cn('h-4 w-4 shrink-0', expanded && 'rotate-90')} />}
    </button>
  );
}
