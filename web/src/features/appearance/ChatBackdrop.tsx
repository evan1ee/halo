import type { BackgroundStyleSpec } from '@/domain/appearance';

/** The chat's picture, behind the whole window: the panels float over it. */
export function ChatBackdrop({ spec }: { spec: BackgroundStyleSpec }) {
  if (spec.kind === 'plain') return null;
  return (
    <div aria-hidden="true" className="pointer-events-none absolute inset-0 overflow-hidden">
      {spec.kind === 'scene' ? (
        <div className="h-full w-full" style={{ backgroundImage: spec.css }} />
      ) : (
        <>
          <img
            src={spec.dataUrl}
            alt=""
            className="h-full w-full scale-105 object-cover"
            style={{ filter: spec.blurPx > 0 ? `blur(${spec.blurPx}px)` : undefined }}
          />
          {spec.dimOpacity > 0 && <div className="absolute inset-0 bg-black" style={{ opacity: spec.dimOpacity }} />}
        </>
      )}
    </div>
  );
}
