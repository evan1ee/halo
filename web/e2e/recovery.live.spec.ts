import { expect, test } from '@playwright/test';
import { createRecoveryAccount, deactivateRecoveryAccount, type RecoverySetup } from './support/recovery';

test.describe('Recovery key against live Synapse', () => {
  test.skip(process.env.HALO_LIVE_SYNAPSE !== '1', 'Set HALO_LIVE_SYNAPSE=1 with local Synapse on :8008 to run live integration tests');
  let setup: RecoverySetup | undefined;

  test.afterEach(async () => {
    if (!setup) return;
    await deactivateRecoveryAccount(setup);
    setup = undefined;
  });

  test('a wrong key changes nothing; the right one verifies the browser and shows older messages', async ({ page }) => {
    test.setTimeout(90_000);
    setup = await createRecoveryAccount();
    const { account, recoveryKey, roomName } = setup;

    await page.goto('/');
    await page.getByRole('button', { name: /Local Synapse/i }).click();
    await page.getByLabel(/Username or Matrix ID/i).fill(account.user);
    await page.getByRole('textbox', { name: 'Password' }).fill(account.password);
    await page.getByRole('button', { name: 'Sign in', exact: true }).click();
    await page.getByPlaceholder('Search chats and messages').fill(roomName);
    await page.getByRole('button', { name: roomName }).first().click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible();
    const undecryptable = page.getByText(/Unable to decrypt message/);
    await expect(undecryptable.first()).toBeVisible();

    await page.getByTitle('Settings & Security').click();
    await page.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    const field = page.getByLabel('Recovery key');
    const restore = page.getByRole('button', { name: 'Restore', exact: true });
    const verified = page.getByRole('dialog').getByText('This browser', { exact: true }).locator('..').getByText('Verified', { exact: true });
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
