import { useEffect, useState } from 'react';
import { avatarColorFor, cn, initialsFor } from '@/lib/utils';
import { haloMatrix } from '@/matrix/client';

interface HaloAvatarProps {
  name: string;
  seed?: string;
  mxcUrl?: string | null;
  size?: 'xs' | 'sm' | 'md' | 'row' | 'lg' | 'face' | 'hero';
  className?: string;
}

const SIZE_CLASSES = {
  xs: 'h-6 w-6 text-[10px]',
  sm: 'h-8 w-8 text-xs',
  md: 'h-10 w-10 text-sm',
  row: 'h-11 w-11 text-base',
  lg: 'h-12 w-12 text-base',
  face: 'h-16 w-16 text-2xl',
  hero: 'h-21 w-21 text-3xl',
};

export function HaloAvatar({ name, seed, mxcUrl, size = 'md', className }: HaloAvatarProps) {
  const [imgUrl, setImgUrl] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    if (!mxcUrl) return;
    let release: (() => void) | undefined;
    haloMatrix.openMedia({ source: { kind: 'plain', url: mxcUrl } }).then(
      (opened) => {
        if (cancelled) return opened.release();
        release = opened.release;
        setImgUrl(opened.url);
      },
      () => {
        if (!cancelled) setImgUrl(null);
      },
    );
    return () => {
      cancelled = true;
      release?.();
    };
  }, [mxcUrl]);

  const effectiveImgUrl = mxcUrl ? imgUrl : null;
  const tint = avatarColorFor(seed || name);

  if (effectiveImgUrl) {
    return (
      <img
        src={effectiveImgUrl}
        alt={name}
        onError={() => setImgUrl(null)}
        className={cn(
          'shrink-0 rounded-full object-cover border border-[var(--halo-border)]',
          SIZE_CLASSES[size],
          className,
        )}
      />
    );
  }

  return (
    <div
      aria-hidden="true"
      className={cn(
        'shrink-0 rounded-full flex items-center justify-center font-semibold select-none halo-avatar-tint',
        SIZE_CLASSES[size],
        className,
      )}
      style={
        {
          '--avatar-light': tint.light,
          '--avatar-dark': tint.dark,
        } as React.CSSProperties
      }
    >
      {initialsFor(name)}
    </div>
  );
}
