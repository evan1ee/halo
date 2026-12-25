import type { IdentityState } from '@/matrix/identity';

/** Which setup banner each account has closed, in this browser only. */
const key = (userId: string) => `halo.identity.dismissedBanner.${userId}`;

export function isBannerDismissed(userId: string, state: IdentityState): boolean {
  try {
    return window.localStorage.getItem(key(userId)) === state;
  } catch {
    return false;
  }
}

export function dismissBanner(userId: string, state: IdentityState): void {
  try {
    window.localStorage.setItem(key(userId), state);
  } catch {
    // Private browsing: it comes back after a reload.
  }
}

export function forgetDismissedBanner(userId: string): void {
  try {
    window.localStorage.removeItem(key(userId));
  } catch {
    // Nothing was stored.
  }
}
