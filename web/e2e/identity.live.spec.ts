import { execFile } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { expect, test, type Page } from '@playwright/test';

const script = fileURLToPath(new URL('./support/recoveryAccount.mjs', import.meta.url));
const run = (args: string[], env: Record<string, string> = {}) =>
  promisify(execFile)(process.execPath, [script, ...args], { env: { ...process.env, ...env } });

async function signIn(page: Page, { user, password }: { user: string; password: string }) {
  await page.goto('/');
  await page.getByRole('button', { name: /Local Synapse/i }).click();
  await page.getByLabel(/Username or Matrix ID/i).fill(user);
  await page.getByRole('textbox', { name: 'Password' }).fill(password);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  await expect(page.getByPlaceholder('Search chats and messages')).toBeVisible({ timeout: 25_000 });
}

test.describe('Identity setup against live Synapse', () => {
  test.skip(process.env.HALO_LIVE_SYNAPSE !== '1', 'Set HALO_LIVE_SYNAPSE=1 with local Synapse on :8008 to run live integration tests');
  let account: { user: string; password: string } | undefined;

  test.afterEach(async () => {
    if (account) await run(['deactivate'], { HALO_RECOVERY_USER: account.user, HALO_RECOVERY_PASSWORD: account.password });
    account = undefined;
  });

  test('a web-only account sets up its identity, and the key verifies its next browser', async ({ page, browser }) => {
    test.setTimeout(90_000);
    const { stdout } = await run(['create']);
    ({ account } = JSON.parse(stdout.trim().split('\n').at(-1)!));
    const banner = (target: Page) => target.getByRole('button', { name: 'Set up a recovery key and verify this browser' });
    const status = (target: Page) => target.getByRole('dialog').getByText('This browser', { exact: true }).locator('..');

    await signIn(page, account!);
    await expect(banner(page)).toBeVisible({ timeout: 15_000 });
    await page.getByTitle('Settings & Security').click();
    await page.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    await expect(status(page).getByText('Not verified', { exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Set up recovery key' }).click();

    await expect(page.getByRole('group', { name: 'Recovery key' })).toHaveText(/^(\w{4} ){11}\w{4}$/);
    const download = page.waitForEvent('download');
    await page.getByRole('button', { name: 'Download' }).click();
    const recoveryKey = (await page.getByRole('group', { name: 'Recovery key' }).textContent())!;
    expect(await readFile(await (await download).path(), 'utf8')).toContain(recoveryKey);
    await page.getByRole('button', { name: 'I’ve saved it' }).click();
    await expect(page.getByRole('heading', { name: 'This browser is verified' })).toBeVisible({ timeout: 30_000 });
    await page.getByRole('button', { name: 'Done' }).click();
    await expect(banner(page)).toHaveCount(0);

    // Still true after a reload, from what the server and this browser stored.
    await page.reload();
    await page.getByTitle('Settings & Security').click();
    await page.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    await expect(status(page).getByText('Verified', { exact: true })).toBeVisible({ timeout: 15_000 });
    await expect(page.getByRole('button', { name: 'Set up recovery key' })).toHaveCount(0);

    const context = await browser.newContext();
    const next = await context.newPage();
    await signIn(next, account!);
    await next.getByTitle('Settings & Security').click();
    await next.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    await next.getByLabel('Recovery key').fill(recoveryKey);
    await next.getByRole('button', { name: 'Restore', exact: true }).click();
    await expect(next.getByText(/^This browser is verified\./)).toBeVisible({ timeout: 20_000 });
    await expect(status(next).getByText('Verified', { exact: true })).toBeVisible();
    await expect(next.getByRole('dialog').getByText('Unverified', { exact: true })).toHaveCount(0);
    await context.close();
  });
});
