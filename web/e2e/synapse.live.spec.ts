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

    // Wait for workspace sidebar
    await expect(page.getByPlaceholder('Filter rooms…')).toBeVisible({ timeout: 25_000 });

    // Create an encrypted room
    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill('Halo Web Live Test');
    await page.getByRole('button', { name: 'Create', exact: true }).click();

    await expect(page.getByRole('heading', { name: 'Halo Web Live Test' })).toBeVisible({ timeout: 15_000 });

    // Send a real encrypted text message
    const composer = page.getByPlaceholder(/Message Halo Web Live Test/i);
    await composer.fill('Hello from Halo Web E2EE!');
    await composer.press('Enter');
    await expect(page.getByText('Hello from Halo Web E2EE!').first()).toBeVisible({ timeout: 15_000 });

    // Send a Shared Todo (`organize.list`)
    await page.getByTitle('Halo Interactive Actions').click();
    await page.getByRole('button', { name: 'Todo', exact: true }).click();
    await page.getByPlaceholder('List title…').fill('Launch Checklist');
    await page.getByPlaceholder(/Initial items/i).fill('Verify E2EE\nShip Web');
    await page.getByRole('button', { name: 'Create List' }).click();
    await expect(page.getByText('Launch Checklist', { exact: true })).toBeVisible({ timeout: 15_000 });
    await expect(page.getByText('Verify E2EE', { exact: true })).toBeVisible();

    // Send a Coin Flip (`play.wheel` preset) and spin it
    await page.getByTitle('Halo Interactive Actions').click();
    await page.getByRole('button', { name: 'Wheel / Flip' }).click();
    await page.getByRole('button', { name: /Coin Flip/i }).click();
    await expect(page.getByText('Coin Flip', { exact: true })).toBeVisible({ timeout: 15_000 });
    await page.getByRole('button', { name: 'Spin', exact: true }).click();
    await expect(page.getByText(/Latest:/)).toBeVisible({ timeout: 15_000 });

    // Verify Rust Crypto WASM is active in Settings
    await page.getByTitle('Settings & Security').click();
    await expect(page.getByText('Rust Crypto WASM')).toBeVisible();
    await expect(page.getByText('Active', { exact: true })).toBeVisible({ timeout: 10_000 });

    expect(errors).toEqual([]);
  });
});
