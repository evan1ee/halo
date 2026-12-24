import { execFile } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { expect, test } from '@playwright/test';

const script = fileURLToPath(new URL('./support/recoveryAccount.mjs', import.meta.url));
const run = (args: string[], env: Record<string, string> = {}) =>
  promisify(execFile)(process.execPath, [script, ...args], { env: { ...process.env, ...env }, maxBuffer: 16 * 1024 * 1024 });

interface Setup {
  account: { user: string; password: string };
  recoveryKey: string;
  roomName: string;
}

test.describe('Recovery key against live Synapse', () => {
  test.skip(process.env.HALO_LIVE_SYNAPSE !== '1', 'Set HALO_LIVE_SYNAPSE=1 with local Synapse on :8008 to run live integration tests');
  let setup: Setup | undefined;

  test.afterEach(async () => {
    if (!setup) return;
    await run(['deactivate'], { HALO_RECOVERY_USER: setup.account.user, HALO_RECOVERY_PASSWORD: setup.account.password });
    setup = undefined;
  });

  test('a wrong key changes nothing; the right one verifies the browser and shows older messages', async ({ page }) => {
    test.setTimeout(90_000);
    const { stdout } = await run([]);
    setup = JSON.parse(stdout.trim().split('\n').at(-1)!) as Setup;
    const { account, recoveryKey, roomName } = setup;

    await page.goto('/');
    await page.getByRole('button', { name: /Local Synapse/i }).click();
    await page.getByLabel(/Username or Matrix ID/i).fill(account.user);
    await page.getByLabel(/Password/i).fill(account.password);
    await page.getByRole('button', { name: 'Sign in', exact: true }).click();
    await page.getByPlaceholder('Filter rooms…').fill(roomName);
    await page.getByText(roomName).first().click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible();
    const undecryptable = page.getByText(/Unable to decrypt message/);
    await expect(undecryptable.first()).toBeVisible();

    await page.getByTitle('Settings & Security').click();
    const field = page.getByLabel('Recovery key');
    const restore = page.getByRole('button', { name: 'Restore', exact: true });
    const verified = page.getByRole('dialog').getByText('Cross-Signing').locator('..').getByText('Verified', { exact: true });
    // Well formed, but not this account's: 32 bytes of 7.
    await field.fill('EsT3 4kza y1Xs efFA tKyi HVwT kdEP 4UEk rvNr dFvy 8nGq AkqP');
    await restore.click();
    await expect(page.getByRole('alert')).toHaveText('That recovery key doesn’t match. Check it and try again.');
    await expect(verified).toHaveCount(0);

    await field.fill(recoveryKey);
    await restore.click();
    await expect(page.getByText(/^This browser is verified\. Restored \d+ message keys?\.$/)).toBeVisible({ timeout: 20_000 });
    await expect(verified).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(page.getByText('Sent before this browser existed').first()).toBeVisible();
    await expect(undecryptable).toHaveCount(0);
  });
});
