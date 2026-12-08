import * as React from 'react';
import { cva, type VariantProps } from 'class-variance-authority';
import { cn } from '@/lib/utils';

const badgeVariants = cva(
  'inline-flex items-center gap-1 rounded-[var(--halo-radius-small)] px-2 py-0.5 text-[11px] font-semibold',
  {
    variants: {
      tone: {
        neutral: 'bg-[var(--halo-secondary-bg)] text-[var(--halo-text-secondary)]',
        accent: 'bg-[var(--halo-accent)]/14 text-[var(--halo-accent)]',
        success: 'bg-[var(--halo-success)]/15 text-[var(--halo-success)]',
        warning: 'bg-[var(--halo-warning)]/18 text-[var(--halo-warning)]',
        danger: 'bg-[var(--halo-danger)]/15 text-[var(--halo-danger)]',
        mention: 'bg-[var(--halo-mention)]/15 text-[var(--halo-mention)]',
      },
    },
    defaultVariants: {
      tone: 'neutral',
    },
  },
);

export interface BadgeProps
  extends React.HTMLAttributes<HTMLSpanElement>,
    VariantProps<typeof badgeVariants> {}

export function HaloPill({ className, tone, ...props }: BadgeProps) {
  return <span className={cn(badgeVariants({ tone }), className)} {...props} />;
}
