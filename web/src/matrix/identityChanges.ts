import type { MatrixClient } from 'matrix-js-sdk';
import { CryptoEvent, type UserVerificationStatus } from 'matrix-js-sdk/lib/crypto-api';

type IdentityClient = Pick<MatrixClient, 'getCrypto' | 'getDeviceId' | 'getUserId' | 'off' | 'on'>;

/**
 * Whose cryptographic identity changed without this person accepting it. The SDK only tells the current state, and a server that
 * swapped an identity can swap it back, so every change seen is remembered until it is accepted (iOS `MatrixIdentityWatch`).
 */
export class IdentityChanges {
  private readonly changed: Set<string>;

  constructor(
    private readonly client: IdentityClient,
    private readonly onChange: () => void,
  ) {
    this.changed = new Set(load(client.getUserId()));
    client.on(CryptoEvent.UserTrustStatusChanged, this.onTrustChange);
    client.on(CryptoEvent.DevicesUpdated, this.onDevices);
  }

  dispose(): void {
    this.client.off(CryptoEvent.UserTrustStatusChanged, this.onTrustChange);
    this.client.off(CryptoEvent.DevicesUpdated, this.onDevices);
  }

  /** Those of `users` nothing may count from now. Whoever can't be checked is among them. */
  async unaccepted(users: Iterable<string>): Promise<Set<string>> {
    const me = this.client.getUserId();
    const asked = await Promise.all(
      [...new Set(users)].map(async (user) => {
        if (user === me) return (await this.isThisDeviceVerified()) ? [] : [user];
        try {
          const status = await this.client.getCrypto()?.getUserVerificationStatus(user);
          if (status?.needsUserApproval) this.remember(user);
          return status && !this.changed.has(user) ? [] : [user];
        } catch {
          return [user];
        }
      }),
    );
    return new Set(asked.flat());
  }

  /** Those of `users` whose change waits for this person's decision. */
  waiting(users: Iterable<string>): string[] {
    return [...new Set(users)].filter((user) => this.changed.has(user)).sort();
  }

  /** Whether this account's identity is confirmed here and has signed this device. */
  isThisDeviceVerified(): Promise<boolean> {
    return isThisDeviceVerified(this.client);
  }

  /** This person accepts the identity `user` has now. */
  async accept(user: string): Promise<void> {
    const crypto = this.client.getCrypto();
    if (!crypto) throw new Error('Encryption is not ready');
    const status = await crypto.getUserVerificationStatus(user);
    // Somebody verified before stays refused until that is taken back too.
    if (status.wasCrossSigningVerified() && !status.isCrossSigningVerified()) await crypto.withdrawVerificationRequirement(user);
    await crypto.pinCurrentUserIdentity(user);
    this.changed.delete(user);
    this.save();
    this.onChange();
  }

  private readonly onTrustChange = (user: string, status: UserVerificationStatus): void => {
    if (status.needsUserApproval) this.remember(user);
    this.onChange();
  };

  private readonly onDevices = (users: string[]): void => {
    if (users.includes(this.client.getUserId() ?? '')) this.onChange();
  };

  private remember(user: string): void {
    if (user === this.client.getUserId() || this.changed.has(user)) return;
    this.changed.add(user);
    this.save();
  }

  private save(): void {
    const user = this.client.getUserId();
    if (!user) return;
    try {
      if (this.changed.size === 0) window.localStorage.removeItem(key(user));
      else window.localStorage.setItem(key(user), JSON.stringify([...this.changed]));
    } catch {
      // Without storage a change is remembered for as long as the page is open.
    }
  }
}

/** Whether the client's account has its identity confirmed on this device, and that identity has signed it. */
export async function isThisDeviceVerified(client: Pick<MatrixClient, 'getCrypto' | 'getDeviceId' | 'getUserId'>): Promise<boolean> {
  const user = client.getUserId();
  const device = client.getDeviceId();
  if (!user || !device) return false;
  try {
    const status = await client.getCrypto()?.getDeviceVerificationStatus(user, device);
    return status?.crossSigningVerified ?? false;
  } catch {
    return false;
  }
}

/** Forgets what was remembered for an account that signs out: its next session starts with no known identities. */
export function forgetIdentityChanges(user: string): void {
  try {
    window.localStorage.removeItem(key(user));
  } catch {
    // Nothing was stored then.
  }
}

const key = (user: string) => `halo.identityChanges.${user}`;

function load(user: string | null): string[] {
  if (!user) return [];
  try {
    const stored: unknown = JSON.parse(window.localStorage.getItem(key(user)) ?? '[]');
    return Array.isArray(stored) ? stored.filter((entry): entry is string => typeof entry === 'string') : [];
  } catch {
    return [];
  }
}
