/** What the last action did: a failure interrupts a screen reader, a success doesn't. */
export interface Notice {
  ok: boolean;
  text: string;
}

export const success = (text: string): Notice => ({ ok: true, text });
export const failure = (err: unknown, fallback: string): Notice => ({ ok: false, text: err instanceof Error ? err.message : fallback });
