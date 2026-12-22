import { expect, test } from '@playwright/test';

test.describe('Halo Web App', () => {
  test('renders sign-in screen, supports homeserver presets, theme toggle, and honest validation', async ({ page }) => {
    const errors: string[] = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto('/');
    await expect(page.getByRole('heading', { name: 'Sign in to Halo' })).toBeVisible();

    await page.getByRole('button', { name: /Local Synapse/i }).click();
    await expect(page.getByLabel('Homeserver')).toHaveValue('http://127.0.0.1:8008');

    await page.getByRole('button', { name: 'Sign in', exact: true }).click();
    await expect(page.getByRole('alert')).toContainText('Please fill in');

    const themeBtn = page.getByRole('button', { name: 'Toggle theme' });
    await themeBtn.click();
    await expect(page.locator('html')).toHaveClass(/dark/);

    expect(errors).toEqual([]);
  });
});
