import { expect, test } from '@playwright/test';

const runLive = process.env.HALO_LIVE_SYNAPSE === '1';

test.describe('Halo Web Live Synapse E2EE Integration', () => {
  test.skip(!runLive, 'Set HALO_LIVE_SYNAPSE=1 with local Synapse on :8008 to run live integration tests');

  test('logs in, initializes Rust Crypto WASM, creates encrypted room, sends message + Todo + Coin Flip', async ({ page }) => {
    test.setTimeout(60_000);
    const errors: string[] = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto('/');
    await page.getByRole('button', { name: /Local Synapse/i }).click();
    await page.getByLabel(/Username or Matrix ID/i).fill(process.env.HALO_TEST_USER ?? 'halowebtest');
    await page.getByLabel(/Password/i).fill(process.env.HALO_TEST_PASS ?? 'halo-web-test-pass');
    await page.getByRole('button', { name: 'Sign in', exact: true }).click();

    await expect(page.getByPlaceholder('Filter rooms…')).toBeVisible({ timeout: 25_000 });

    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill('Halo Web Live Test');
    await page.getByRole('button', { name: 'Create', exact: true }).click();

    await expect(page.getByRole('heading', { name: 'Halo Web Live Test' })).toBeVisible({ timeout: 15_000 });

    const composer = page.getByPlaceholder(/Message Halo Web Live Test/i);
    await composer.fill('Hello from Halo Web E2EE!');
    await composer.press('Enter');
    await expect(page.getByText('Hello from Halo Web E2EE!').first()).toBeVisible({ timeout: 15_000 });

    await page.getByTitle('Halo Interactive Actions').click();
    await page.getByRole('button', { name: 'Todo', exact: true }).click();
    await page.getByPlaceholder('List title…').fill('Launch Checklist');
    await page.getByPlaceholder(/Initial items/i).fill('Verify E2EE\nShip Web');
    await page.getByRole('button', { name: 'Create List' }).click();
    await expect(page.getByText('Launch Checklist', { exact: true })).toBeVisible({ timeout: 15_000 });
    await expect(page.getByText('Verify E2EE', { exact: true })).toBeVisible();

    await page.getByTitle('Halo Interactive Actions').click();
    await page.getByRole('button', { name: 'Wheel / Flip' }).click();
    await page.getByRole('button', { name: /Coin Flip/i }).click();
    await expect(page.getByText('Coin Flip', { exact: true })).toBeVisible({ timeout: 15_000 });
    await page.getByRole('button', { name: 'Spin', exact: true }).click();
    await expect(page.getByText(/Latest:/)).toBeVisible({ timeout: 15_000 });

    await page.getByTitle('Settings & Security').click();
    await expect(page.getByText('Rust Crypto WASM')).toBeVisible();
    await expect(page.getByText('Active', { exact: true })).toBeVisible({ timeout: 10_000 });

    expect(errors).toEqual([]);
  });

  test('uploads only ciphertext to an encrypted room, and Retry sends a file that failed', async ({ page, request }) => {
    test.setTimeout(60_000);
    const roomName = `Encrypted files ${Date.now()}`;
    await page.goto('/');
    await page.getByRole('button', { name: /Local Synapse/i }).click();
    await page.getByLabel(/Username or Matrix ID/i).fill(process.env.HALO_TEST_USER ?? 'halowebtest');
    await page.getByLabel(/Password/i).fill(process.env.HALO_TEST_PASS ?? 'halo-web-test-pass');
    await page.getByRole('button', { name: 'Sign in', exact: true }).click();
    await page.getByTitle('New Chat').click({ timeout: 25_000 });
    await page.getByPlaceholder(/Design Team/i).fill(roomName);
    await page.getByRole('button', { name: 'Create', exact: true }).click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });

    const secret = 'readable only by the people in this room';
    const uploads = '**/_matrix/media/v3/upload*';
    await page.route(uploads, (route) => route.abort());
    await page.locator('input[type=file]').setInputFiles({ name: 'passport.txt', mimeType: 'text/plain', buffer: Buffer.from(secret) });
    await expect(page.getByRole('alert')).toHaveText("This file couldn't be sent.");
    await page.unroute(uploads);

    const uploaded = page.waitForResponse((r) => r.url().includes('/_matrix/media/v3/upload') && r.request().method() === 'POST');
    const sent = page.waitForResponse((r) => r.url().includes('/send/') && r.request().method() === 'PUT' && r.ok());
    await page.getByRole('button', { name: 'Retry' }).click();
    const upload = await uploaded;
    const headers = await upload.request().allHeaders();
    expect(upload.url()).not.toContain('passport');
    expect(headers['content-type']).toBe('application/octet-stream');

    // What the homeserver now stores and would serve to anyone it chose to.
    const { content_uri: uri } = (await upload.json()) as { content_uri: string };
    const download = await request.get(
      `${new URL(upload.url()).origin}/_matrix/client/v1/media/download/${uri.replace('mxc://', '')}`,
      { headers: { Authorization: headers['authorization']! } },
    );
    expect(download.ok()).toBe(true);
    const stored = await download.body();
    expect(stored.length).toBe(secret.length);
    expect(stored.toString('latin1')).not.toContain('readable');

    const event = await sent;
    expect(event.url()).toContain('/m.room.encrypted/');
    expect(event.request().postData()).not.toContain(uri);
    await expect(page.getByRole('list', { name: 'Files being sent' })).toHaveCount(0);
    await expect(page.getByText('passport.txt').first()).toBeVisible();
  });
});
