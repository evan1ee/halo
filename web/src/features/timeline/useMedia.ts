import { useEffect, useState } from 'react';
import { haloMatrix } from '@/matrix/client';
import { MediaError, type MediaErrorCode, type MediaRequest, type OpenMedia } from '@/matrix/mediaCache';

type MediaState = { opened: OpenMedia } | { error: MediaErrorCode } | null;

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

  return {
    state: loaded.key === key ? loaded.state : null,
    load(options?: { allowLarge: boolean }) {
      setLoaded({ key, state: null });
      setAttempt({ key, count: attempt.count + 1, allowLarge, ...options });
    },
  };
}
