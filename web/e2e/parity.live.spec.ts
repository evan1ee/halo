import { expect, test, type Page } from '@playwright/test';
import { createRecoveryAccount, deactivateRecoveryAccount, type RecoverySetup } from './support/recovery';

const runLive = process.env.HALO_LIVE_SYNAPSE === '1';

async function signIn(page: Page, user: string, password: string) {
  await page.goto('/');
  await page.getByRole('button', { name: /Local Synapse/i }).click();
  await page.getByLabel(/Username or Matrix ID/i).fill(user);
  await page.getByRole('textbox', { name: 'Password' }).fill(password);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  await expect(page.getByPlaceholder('Search chats and messages')).toBeVisible({ timeout: 25_000 });
}

test.describe('Halo Web Parity Live E2E', () => {
  test.skip(!runLive, 'Set HALO_LIVE_SYNAPSE=1 with local Synapse on :8008 to run live parity tests');

  let verifiable: RecoverySetup | undefined;
  test.afterEach(async () => {
    if (verifiable) await deactivateRecoveryAccount(verifiable);
    verifiable = undefined;
  });

  test('exercises Services, Spaces, Room Details/Admin, Pins, JPY Ledger, Undisclosed Poll, Settings & Mood Status', async ({ page }) => {
    test.setTimeout(120_000);
    const errors: string[] = [];
    page.on('pageerror', (err) => errors.push(err.message));

    verifiable = await createRecoveryAccount();
    const { user, password } = verifiable.account;
    const stamp = Date.now();
    const spaceName = `Parity Space ${stamp}`;
    const roomName = `Parity Room ${stamp}`;

    await signIn(page, user, password);
    await page.getByTitle('Settings & Security').click();
    await page.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    await page.getByLabel('Recovery key').fill(verifiable.recoveryKey);
    await page.getByRole('button', { name: 'Restore', exact: true }).click();
    await expect(page.getByText(/^This browser is verified\./)).toBeVisible({ timeout: 20_000 });
    await page.keyboard.press('Escape');

    // 1. Services Hub, Today, Cards, Lists, Explore Public Rooms, Quick Switcher
    for (const [label, heading] of [
      ['Today', 'Today'],
      ['Halo Cards', /Cards/i],
      ['Lists & Expenses', /Lists/i],
      ['Explore Rooms', /Explore Public Rooms/i],
    ] as const) {
      await page.getByRole('button', { name: 'More', exact: true }).click();
      await page.getByRole('menuitem', { name: 'Services' }).click();
      await page.getByRole('button', { name: new RegExp(label, 'i') }).click();
      await expect(page.getByRole('dialog').getByRole('heading', { name: heading })).toBeVisible({ timeout: 10_000 });
      await page.keyboard.press('Escape');
    }

    await page.keyboard.press('ControlOrMeta+k');
    await expect(page.getByRole('dialog')).toBeVisible({ timeout: 5_000 });
    await page.keyboard.press('Escape');

    // 2. Create Space & open Space Home
    await page.getByRole('button', { name: 'More', exact: true }).click();
    await page.getByRole('menuitem', { name: 'Create Space' }).click();
    await page.getByPlaceholder('Space name').fill(spaceName);
    await page.getByRole('button', { name: /Create Space/i }).click();
    const spaceBtn = page.getByLabel('Spaces').getByRole('button', { name: new RegExp(spaceName) });
    await expect(spaceBtn).toBeVisible({ timeout: 15_000 });
    await spaceBtn.click();
    await expect(page.getByRole('dialog').getByRole('heading', { name: spaceName })).toBeVisible({ timeout: 10_000 });
    await page.keyboard.press('Escape');
    // Return to All Chats in space rail
    await page.getByLabel('Spaces').getByRole('button', { name: /^All/i }).click();

    // 3. Create encrypted room, send formatted message, pin it, verify pinned modal
    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill(roomName);
    await page.getByRole('button', { name: 'Create', exact: true }).click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });

    const room = page.getByRole('main');
    const composer = room.locator('textarea');
    await composer.fill('**Hello** parity check');
    await composer.press('Enter');
    // Exact: an empty chat says "Say hello".
    const message = room.getByText('Hello', { exact: true });
    await expect(message).toBeVisible({ timeout: 15_000 });
    // A message can only be pinned once the server has it.
    await expect(room.getByText('Sending…')).toHaveCount(0);
    await message.hover();
    await room.getByTitle('More actions').click();
    await page.getByRole('menuitem', { name: 'Pin message' }).click();
    await room.getByRole('button', { name: /^Chat info/ }).click();
    const details = page.getByRole('complementary', { name: 'Chat info' });
    await details.getByRole('button', { name: /^Pinned messages/ }).click({ timeout: 15_000 });
    await expect(page.getByRole('dialog').getByText(/Hello/).first()).toBeVisible({ timeout: 10_000 });
    await page.keyboard.press('Escape');

    // Room Details: Favourite, Notification Mode, Admin & Export, Threads, Media
    const favourite = details.getByRole('button', { name: /^Favourite/ });
    await favourite.click();
    await expect(favourite).toHaveAttribute('aria-pressed', 'true', { timeout: 10_000 });
    // A favourite is a face above the list, and no longer a row in it.
    const chats = page.getByRole('navigation', { name: 'Chats' });
    await expect(chats.getByRole('group', { name: 'Favourites' }).getByRole('button', { name: roomName })).toBeVisible();
    await expect(chats.getByRole('button', { name: roomName })).toHaveCount(1);

    const notifSelect = details.getByLabel('Room notification mode');
    await notifSelect.selectOption('mentionsOnly');
    await expect(details.getByText('Notification mode updated.')).toBeVisible({ timeout: 10_000 });
    await notifSelect.selectOption('default');
    await expect(details.getByText('Notification mode updated.')).toBeVisible({ timeout: 10_000 });

    for (const [btn, heading] of [
      ['Media', /Room Media/i],
      ['Threads', /Threads/i],
      ['Admin & Export', /Room Admin/i],
    ] as const) {
      await details.getByRole('button', { name: btn }).click();
      const child = page.getByRole('dialog').last();
      await expect(child.getByRole('heading', { name: heading })).toBeVisible({ timeout: 10_000 });
      await child.getByRole('button', { name: 'Close' }).click();
    }
    await details.getByRole('button', { name: 'Close chat info' }).click();

    // 4a. Expense Ledger in JPY (0 decimals: 1500 stays 1,500 JPY, never 15.00 JPY)
    await room.getByTitle('Halo Interactive Actions').click();
    await page.getByRole('button', { name: 'Expense', exact: true }).click();
    await page.getByPlaceholder(/Ledger name/i).fill('Tokyo Trip');
    await page.getByPlaceholder(/Currency/i).fill('JPY');
    await page.getByRole('button', { name: 'Create Ledger' }).click();
    await expect(room.getByText('Tokyo Trip')).toBeVisible({ timeout: 15_000 });
    await room.getByRole('button', { name: 'Add Expense' }).click();
    await room.getByPlaceholder(/Description/i).fill('Ramen');
    await room.getByPlaceholder(/Amount/i).fill('1500');
    await room.getByRole('button', { name: 'Add', exact: true }).click();
    await expect(room.getByText(/1,500/).first()).toBeVisible({ timeout: 15_000 });

    // 4b. Undisclosed Poll (results stay hidden after voting until ended)
    await room.getByTitle('Halo Interactive Actions').click();
    await page.getByRole('button', { name: 'Poll', exact: true }).click();
    await page.getByPlaceholder('Ask a question…').fill('Secret Vote');
    const optInputs = page.getByRole('dialog').locator('input[placeholder^="Option"]');
    await optInputs.nth(0).fill('Alpha');
    await optInputs.nth(1).fill('Beta');
    await page.getByLabel(/Undisclosed/i).check();
    await page.getByRole('button', { name: 'Send Poll' }).click();
    await expect(room.getByText('Secret Vote')).toBeVisible({ timeout: 15_000 });
    await room.getByRole('button', { name: 'Alpha' }).click();
    await expect(room.getByText('1 vote')).toBeVisible({ timeout: 10_000 });
    await expect(room.getByText('Secret', { exact: true })).toBeVisible();
    await expect(room.getByText(/\(100%\)|\(0%\)/)).toHaveCount(0);

    // 5. Settings & Security: MSC4380 resolves, Profile mood status, Acknowledgements & What's New
    await page.getByTitle('Settings & Security').click();
    const settings = page.getByRole('dialog');
    const pages = settings.getByRole('navigation', { name: 'Settings' });
    await pages.getByRole('button', { name: 'Privacy' }).click();
    await expect(settings.getByText('Block new invitations')).toBeVisible({ timeout: 10_000 });
    await expect(settings.getByText('Checking…')).toHaveCount(0, { timeout: 15_000 });

    await pages.getByRole('button', { name: 'About' }).click();
    await settings.getByRole('button', { name: /Acknowledgements/i }).click();
    const ack = page.getByRole('dialog').last();
    await expect(ack.getByRole('heading', { name: /Acknowledgements/i })).toBeVisible();
    await ack.getByRole('button', { name: 'Close' }).click();

    await settings.getByRole('button', { name: /What's New/i }).click();
    const whatsNew = page.getByRole('dialog').last();
    await expect(whatsNew.getByRole('heading', { name: /What's New/i })).toBeVisible();
    await whatsNew.getByRole('button', { name: 'Close' }).click();

    await settings.getByRole('button', { name: /^Edit profile/ }).click();
    const profile = page.getByRole('dialog');
    await expect(profile.getByRole('heading', { name: 'My Profile' })).toBeVisible({ timeout: 10_000 });
    await profile.getByRole('button', { name: /mood status|Current:/i }).click();
    await page.getByRole('button', { name: '😎' }).click();
    await expect(profile.getByText('Status updated to 😎')).toBeVisible({ timeout: 10_000 });
    await profile.getByRole('button', { name: /Current:/i }).click();
    await page.getByRole('button', { name: 'Remove Status' }).click();
    await expect(profile.getByText(/Status cleared/i)).toBeVisible({ timeout: 10_000 });

    expect(errors).toEqual([]);
  });
});
