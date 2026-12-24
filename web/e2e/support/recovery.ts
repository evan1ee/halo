import { execFile } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

const script = fileURLToPath(new URL('./recoveryAccount.mjs', import.meta.url));
const run = (args: string[], env: Record<string, string> = {}) =>
  promisify(execFile)(process.execPath, [script, ...args], { env: { ...process.env, ...env }, maxBuffer: 16 * 1024 * 1024 });

export interface RecoverySetup {
  account: { user: string; password: string };
  recoveryKey: string;
  roomName: string;
}

/** A new local account with an identity, recovery and a backup: a browser that restores it is verified. */
export async function createRecoveryAccount(): Promise<RecoverySetup> {
  const { stdout } = await run([]);
  return JSON.parse(stdout.trim().split('\n').at(-1)!) as RecoverySetup;
}

export async function deactivateRecoveryAccount({ account }: RecoverySetup): Promise<void> {
  await run(['deactivate'], { HALO_RECOVERY_USER: account.user, HALO_RECOVERY_PASSWORD: account.password });
}
