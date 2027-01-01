import { useEffect, useState } from 'react';
import { haloMatrix } from '@/matrix/client';
import { MediaError, type MediaErrorCode, type MediaRequest, type OpenMedia } from '@/matrix/mediaCache';

type MediaState = { opened: Pick<OpenMedia, 'url' | 'type'> } | { error: MediaErrorCode } | null;

/** A file of a message, for as long as it is on screen. */
export function useMedia(request: MediaRequest) {
  // The timeline rebuilds its items on every event: compare what they say, not the objects.
  const key = JSON.stringify(request);
  const [attempt, setAttempt] = useState({ key, count: 0, allowLarge: false });
  const [loaded, setLoaded] = useState<{ key: string; state: MediaState }>({ key, state: null });
  const allowLarge = attempt.key === key && attempt.allowLarge;

  useEffect(() => {
    let cancelled = false;
    let release: (() => void) | undefined;
    haloMatrix.openMedia({ ...(JSON.parse(key) as MediaRequest), allowLarge }).then(
      (opened) => {
        if (cancelled) return opened.release();
        release = opened.release;
        setLoaded({ key, state: { opened } });
      },
      (err: unknown) => {
        if (!cancelled) setLoaded({ key, state: { error: err instanceof MediaError ? err.code : 'unavailable' } });
      },
    );
    return () => {
      cancelled = true;
      release?.();
    };
  }, [key, allowLarge, attempt.count]);

  const state = loaded.key === key ? loaded.state : null;
  // A file seen before shows at once, without a moment of "Loading…" each time its chat is opened.
  const known = state ? null : haloMatrix.peekMedia(request);

  return {
    state: state ?? (known && { opened: known }),
    load(options?: { allowLarge: boolean }) {
      setLoaded({ key, state: null });
      setAttempt({ key, count: attempt.count + 1, allowLarge, ...options });
    },
  };
}
