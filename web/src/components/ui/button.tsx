import * as React from 'react';
import { Slot } from '@radix-ui/react-slot';
import { cva, type VariantProps } from 'class-variance-authority';
import { cn } from '@/lib/utils';

const buttonVariants = cva(
  'inline-flex items-center justify-center gap-2 whitespace-nowrap font-medium transition-all motion-reduce:transition-none focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--halo-accent)] disabled:pointer-events-none disabled:opacity-45 cursor-pointer select-none',
  {
    variants: {
      variant: {
        // Halo Liquid Glass primary capsule (parity with iOS HaloGlassButtonStyle .haloPrimary)
        primary:
          'halo-glass text-[var(--halo-text-primary)] rounded-full hover:brightness-97 dark:hover:brightness-115 active:scale-[0.98] motion-reduce:active:scale-100',
        accent:
          'bg-[var(--halo-accent)] text-[var(--halo-on-accent)] rounded-full hover:opacity-92 active:scale-[0.98] motion-reduce:active:scale-100',
        secondary:
          'bg-[var(--halo-secondary-bg)] border border-[var(--halo-secondary-border)] text-[var(--halo-text-primary)] rounded-full hover:brightness-95 dark:hover:brightness-115 active:scale-[0.98] motion-reduce:active:scale-100',
        ghost:
          'bg-transparent text-[var(--halo-text-primary)] rounded-lg hover:bg-[var(--halo-secondary-bg)]',
        danger:
          'bg-[var(--halo-danger)] text-[var(--halo-on-danger)] rounded-full hover:opacity-92 active:scale-[0.98] motion-reduce:active:scale-100',
        outline:
          'border border-[var(--halo-border-strong)] bg-transparent text-[var(--halo-text-primary)] rounded-xl hover:bg-[var(--halo-secondary-bg)]',
      },
      size: {
        regular: 'min-h-[40px] px-5 py-2 text-sm',
        compact: 'min-h-[36px] px-3.5 py-1.5 text-sm',
        small: 'min-h-[30px] px-3 py-1 text-xs',
        icon: 'h-9 w-9 p-0 rounded-full',
        iconSm: 'h-7 w-7 p-0 rounded-full',
        iconLg: 'h-11 w-11 shrink-0 p-0 rounded-full',
      },
    },
    defaultVariants: {
      variant: 'primary',
      size: 'regular',
    },
  },
);

export interface ButtonProps
  extends React.ButtonHTMLAttributes<HTMLButtonElement>,
    VariantProps<typeof buttonVariants> {
  asChild?: boolean;
}

export const Button = React.forwardRef<HTMLButtonElement, ButtonProps>(
  ({ className, variant, size, asChild = false, ...props }, ref) => {
    const Comp = asChild ? Slot : 'button';
    return <Comp className={cn(buttonVariants({ variant, size, className }))} ref={ref} {...props} />;
  },
);
Button.displayName = 'Button';
