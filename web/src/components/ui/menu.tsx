import * as React from 'react';
import * as MenuPrimitive from '@radix-ui/react-dropdown-menu';
import { cn } from '@/lib/utils';

/** Not modal: a modal menu that opens a dialog leaves the page unclickable once the dialog closes. */
export function Menu(props: React.ComponentPropsWithoutRef<typeof MenuPrimitive.Root>) {
  return <MenuPrimitive.Root modal={false} {...props} />;
}

export const MenuTrigger = MenuPrimitive.Trigger;

export function MenuContent({ className, ...props }: React.ComponentPropsWithoutRef<typeof MenuPrimitive.Content>) {
  return (
    <MenuPrimitive.Portal>
      <MenuPrimitive.Content
        sideOffset={6}
        collisionPadding={10}
        className={cn(
          'z-50 min-w-52 max-h-[var(--radix-dropdown-menu-content-available-height)] overflow-y-auto rounded-[18px] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-1.5 text-sm text-[var(--halo-text-primary)] shadow-[var(--halo-panel-shadow)]',
          className,
        )}
        {...props}
      />
    </MenuPrimitive.Portal>
  );
}

export function MenuItem({
  icon: Icon,
  danger = false,
  className,
  children,
  ...props
}: React.ComponentPropsWithoutRef<typeof MenuPrimitive.Item> & {
  icon: React.ComponentType<{ className?: string }>;
  danger?: boolean;
}) {
  return (
    <MenuPrimitive.Item
      className={cn(
        'flex min-h-9 cursor-pointer items-center gap-2.5 rounded-xl px-2.5 py-1.5 outline-none select-none data-[highlighted]:bg-[var(--halo-paper-own-card)] data-[disabled]:cursor-default data-[disabled]:opacity-45',
        danger && 'text-[var(--halo-danger)]',
        className,
      )}
      {...props}
    >
      <Icon className={cn('h-4 w-4 shrink-0', !danger && 'text-[var(--halo-paper-ink)]')} />
      {children}
    </MenuPrimitive.Item>
  );
}

export function MenuEmoji({ emoji, onSelect }: { emoji: string; onSelect: () => void }) {
  return (
    <MenuPrimitive.Item
      aria-label={`React with ${emoji}`}
      onSelect={onSelect}
      className="flex h-9 w-9 cursor-pointer items-center justify-center rounded-full text-lg outline-none data-[highlighted]:bg-[var(--halo-paper-own-card)]"
    >
      {emoji}
    </MenuPrimitive.Item>
  );
}
