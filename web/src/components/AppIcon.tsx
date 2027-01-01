import { useAuthStore } from '@/stores/authStore';
import { cn } from '@/lib/utils';

/** The iOS app icon as the Home Screen shows it. Size it with `className`. */
export function AppIcon({ className }: { className?: string }) {
  // The theme is Halo's own setting, so a `prefers-color-scheme` source could pick the wrong picture.
  const isDark = useAuthStore((s) => s.resolvedTheme === 'dark');
  return (
    <img
      src={isDark ? '/app-icon-dark.png' : '/app-icon-light.png'}
      alt="Halo"
      className={cn('drop-shadow-sm', className)}
    />
  );
}
