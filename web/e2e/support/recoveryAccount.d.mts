import type { MatrixClient } from 'matrix-js-sdk';
import type { CryptoCallbacks } from 'matrix-js-sdk/lib/crypto-api/index.js';

export interface RecoveryAccount {
  user: string;
  password: string;
}

export const OLD_MESSAGE: string;
/** An account that nothing has been set up on. */
export function createAccount(): RecoveryAccount;
export function signInDevice(account: RecoveryAccount, cryptoCallbacks: CryptoCallbacks): Promise<MatrixClient>;
export function deactivate(account: RecoveryAccount): Promise<void>;
export function setUpRecovery(): Promise<{ account: RecoveryAccount; client: MatrixClient; recoveryKey: string; roomName: string }>;
