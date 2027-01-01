import { readFile } from 'node:fs/promises';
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

test.describe('Halo Web Live Synapse E2EE Integration', () => {
  test.skip(!runLive, 'Set HALO_LIVE_SYNAPSE=1 with local Synapse on :8008 to run live integration tests');

  test('logs in, initializes Rust Crypto WASM, creates encrypted room, sends message + Todo + Coin Flip', async ({ page }) => {
    test.setTimeout(90_000);
    const errors: string[] = [];
    page.on('pageerror', (err) => errors.push(err.message));

    // Verified browser required to author Halo interactive widgets (Todo / Wheel).
    verifiable = await createRecoveryAccount();
    await signIn(page, verifiable.account.user, verifiable.account.password);
    await page.getByTitle('Settings & Security').click();
    await page.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    await page.getByLabel('Recovery key').fill(verifiable.recoveryKey);
    await page.getByRole('button', { name: 'Restore', exact: true }).click();
    await expect(page.getByText(/^This browser is verified\./)).toBeVisible({ timeout: 20_000 });
    await page.keyboard.press('Escape');

    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill('Halo Web Live Test');
    await page.getByRole('button', { name: 'Create', exact: true }).click();

    await expect(page.getByRole('heading', { name: 'Halo Web Live Test' })).toBeVisible({ timeout: 15_000 });

    const composer = page.getByLabel('Message Halo Web Live Test');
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
    await page.getByRole('button', { name: /^Spin\b/ }).click();
    await expect(page.getByText(/Latest:/)).toBeVisible({ timeout: 15_000 });

    await page.getByTitle('Settings & Security').click();
    await page.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    await expect(page.getByText('Message encryption')).toBeVisible();
    await expect(page.getByText('Active', { exact: true })).toBeVisible({ timeout: 10_000 });

    expect(errors).toEqual([]);
  });

  test('uploads only ciphertext to an encrypted room, and Retry sends a file that failed', async ({ page, request }) => {
    test.setTimeout(60_000);
    const roomName = `Encrypted files ${Date.now()}`;
    await page.goto('/');
    await page.getByRole('button', { name: /Local Synapse/i }).click();
    await page.getByLabel(/Username or Matrix ID/i).fill(process.env.HALO_TEST_USER ?? 'halowebtest');
    await page.getByRole('textbox', { name: 'Password' }).fill(process.env.HALO_TEST_PASS ?? 'halo-web-test-pass');
    await page.getByRole('button', { name: 'Sign in', exact: true }).click();
    await page.getByTitle('New Chat').click({ timeout: 25_000 });
    await page.getByPlaceholder(/Design Team/i).fill(roomName);
    await page.getByRole('button', { name: 'Create', exact: true }).click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });

    const secret = 'readable only by the people in this room';
    const uploads = '**/_matrix/media/v3/upload*';
    await page.route(uploads, (route) => route.abort());
    await page.locator('input[type=file]').setInputFiles({ name: 'passport.txt', mimeType: 'text/plain', buffer: Buffer.from(secret) });
    await page.getByRole('button', { name: 'Send', exact: true }).click();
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

  test('another person sees an encrypted image and file, and nothing of a tampered one', async ({ page, browser }) => {
    test.setTimeout(90_000);
    const password = process.env.HALO_TEST_PASS ?? 'halo-web-test-pass';
    const receiver = process.env.HALO_TEST_RECEIVER ?? 'halowebtest2';
    const receiverContext = await browser.newContext();
    const receiverPage = await receiverContext.newPage();
    // Both devices exist before the room does, so its keys reach the receiver.
    await Promise.all([
      signIn(page, process.env.HALO_TEST_USER ?? 'halowebtest', password),
      signIn(receiverPage, receiver, password),
    ]);

    const roomName = `Received files ${Date.now()}`;
    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill(roomName);
    await page.getByPlaceholder('@bob:halo.localhost').fill(`@${receiver}:halo.localhost`);
    await page.getByRole('button', { name: 'Create', exact: true }).click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });

    await receiverPage.getByPlaceholder('Search chats and messages').fill(roomName);
    await receiverPage.getByRole('button', { name: 'Accept', exact: true }).click({ timeout: 15_000 });
    await expect(receiverPage.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });

    const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');
    const picker = page.locator('input[type=file]');
    await picker.setInputFiles({ name: 'cat.png', mimeType: 'image/png', buffer: png });
    await page.getByRole('button', { name: 'Send', exact: true }).click();
    for (const viewer of [page, receiverPage]) {
      const image = viewer.getByRole('img', { name: 'cat.png' });
      await expect(image).toBeVisible({ timeout: 15_000 });
      await expect.poll(() => image.evaluate((img: HTMLImageElement) => img.naturalWidth)).toBe(1);
    }

    // HTML can never open in Halo's origin: it arrives as a download with the original content.
    const html = '<script>alert(1)</script>';
    await picker.setInputFiles({ name: 'page.html', mimeType: 'text/html', buffer: Buffer.from(html) });
    await page.getByRole('button', { name: 'Send', exact: true }).click();
    const link = receiverPage.getByRole('link', { name: /page\.html/ });
    await expect(link).toBeVisible({ timeout: 15_000 });
    const type = await link.evaluate(async (a: HTMLAnchorElement) => (await (await fetch(a.href)).blob()).type);
    expect(type).toBe('application/octet-stream');
    const downloading = receiverPage.waitForEvent('download');
    await link.click();
    const download = await downloading;
    expect(download.suggestedFilename()).toBe('page.html');
    expect(await readFile(await download.path(), 'utf8')).toBe(html);

    // A homeserver that changes the stored bytes.
    await receiverPage.route('**/_matrix/client/v1/media/download/**', async (route) => {
      const response = await route.fetch();
      const body = await response.body();
      body[0]! ^= 1;
      await route.fulfill({ response, body });
    });
    await picker.setInputFiles({ name: 'tampered.png', mimeType: 'image/png', buffer: png });
    await page.getByRole('button', { name: 'Send', exact: true }).click();
    await expect(receiverPage.getByText("This file couldn't be decrypted.")).toBeVisible({ timeout: 15_000 });
    await expect(receiverPage.getByRole('img', { name: 'tampered.png' })).toHaveCount(0);
    await receiverContext.close();
  });

  let verifiable: RecoverySetup | undefined;
  test.afterEach(async () => {
    if (verifiable) await deactivateRecoveryAccount(verifiable);
    verifiable = undefined;
  });

  test('reads a points ledger to its end, and never confirms one it cannot read', async ({ page, browser, request }) => {
    test.setTimeout(120_000);
    // Only a verified browser may write to a ledger.
    verifiable = await createRecoveryAccount();
    const roomName = `Points ${Date.now()}`;
    const { user, password } = verifiable.account;
    const openLedger = async (target: Page) => {
      const row = target.getByRole('complementary', { name: 'Chat info' }).getByRole('button', { name: 'Halo Coin' });
      if (!(await row.isVisible())) await target.getByRole('button', { name: /^Chat info/ }).click();
      await row.click();
    };

    await signIn(page, user, password);
    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill(roomName);
    await page.getByRole('button', { name: 'Create', exact: true }).click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });

    await openLedger(page);
    const verifyFirst = page.getByRole('dialog').getByRole('note');
    await expect(verifyFirst).toHaveText(/Verify this device first/);
    await page.getByRole('button', { name: /Initialize/ }).click();
    await expect(page.getByRole('dialog').getByText(/Verify this device first/)).toHaveCount(2);
    await page.keyboard.press('Escape');
    await page.getByTitle('Settings & Security').click();
    await page.getByRole('navigation', { name: 'Settings' }).getByRole('button', { name: 'Security' }).click();
    await page.getByLabel('Recovery key').fill(verifiable.recoveryKey);
    await page.getByRole('button', { name: 'Restore', exact: true }).click();
    await expect(page.getByText(/^This browser is verified\./)).toBeVisible({ timeout: 20_000 });
    await page.keyboard.press('Escape');

    await openLedger(page);
    await expect(verifyFirst).toHaveCount(0);
    await page.getByRole('button', { name: /Initialize/ }).click();
    await expect(page.getByText('Up to date')).toBeVisible({ timeout: 15_000 });
    let lastEntry = '';
    let headers: Record<string, string> = {};
    for (const [index, amount] of ['10', '2.5'].entries()) {
      await page.getByPlaceholder(/^Amount/).fill(amount);
      const sent = page.waitForResponse((r) => r.url().includes('/send/m.room.encrypted/') && r.ok());
      await page.getByRole('button', { name: 'Mint to User' }).click();
      const response = await sent;
      lastEntry = ((await response.json()) as { event_id: string }).event_id;
      headers = { Authorization: (await response.request().allHeaders())['authorization']! };
      await expect(page.getByText(`Head #${index + 1}`)).toBeVisible({ timeout: 15_000 });
    }
    await expect(page.getByText('Supply: 12.50 HALO')).toBeVisible();

    // Push the ledger out of what a new page load gets from the server.
    const roomId = decodeURIComponent(new URL(page.url()).pathname.split('/').pop()!);
    const api = `http://localhost:8008/_matrix/client/v3/rooms/${encodeURIComponent(roomId)}`;
    for (let index = 0; index < 70; index += 1) {
      const message = await request.put(`${api}/send/m.room.message/filler-${Date.now()}-${index}`, {
        headers,
        data: { msgtype: 'm.text', body: `Message ${index}` },
      });
      expect(message.ok()).toBe(true);
    }
    await page.reload();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 25_000 });
    await openLedger(page);
    await expect(page.getByText('Up to date')).toBeVisible({ timeout: 15_000 });
    await expect(page.getByText('Supply: 12.50 HALO')).toBeVisible();

    // The same person on a device that never got the keys.
    const other = await (await browser.newContext()).newPage();
    await signIn(other, user, password);
    await other.getByPlaceholder('Search chats and messages').fill(roomName);
    await other.getByRole('button', { name: roomName }).first().click();
    await openLedger(other);
    await expect(other.getByText(/can't read how it started/)).toBeVisible({ timeout: 15_000 });
    await expect(other.getByRole('button', { name: /Initialize/ })).toHaveCount(0);
    await other.context().close();

    const redaction = await request.put(`${api}/redact/${encodeURIComponent(lastEntry)}/redact-${Date.now()}`, { headers, data: {} });
    expect(redaction.ok()).toBe(true);
    await expect(page.getByText('Some entries were deleted')).toBeVisible({ timeout: 15_000 });
    await expect(page.getByText('Verified Balances', { exact: true })).toHaveCount(0);
  });

  test('keeps a read position that could not be sent, and sends it after a reload', async ({ page }) => {
    test.setTimeout(90_000);
    const roomName = `Receipts ${Date.now()}`;
    const receiptUrl = /\/rooms\/[^/]+\/receipt\/m\.read\//;
    const confirmed = (eventId: string) =>
      page.evaluate(
        (id) =>
          new Promise<boolean | undefined>((resolve, reject) => {
            const open = indexedDB.open('halo-web-derived');
            open.onerror = () => reject(open.error);
            open.onsuccess = () => {
              const all = open.result.transaction('readIntents').objectStore('readIntents').getAll();
              all.onsuccess = () => {
                open.result.close();
                resolve((all.result as Array<{ eventId: string; confirmed: boolean }>).find((row) => row.eventId === id)?.confirmed);
              };
            };
          }),
        eventId,
      );

    await signIn(page, process.env.HALO_TEST_USER ?? 'halowebtest', process.env.HALO_TEST_PASS ?? 'halo-web-test-pass');
    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill(roomName);
    await page.getByRole('button', { name: 'Create', exact: true }).click();
    await expect(page.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });
    const sent = page.waitForResponse((response) => /\/send\/m\.room\.encrypted\//.test(response.url()) && response.ok());
    await page.getByLabel(`Message ${roomName}`).fill('Read me');
    await page.keyboard.press('Enter');
    const eventId = ((await (await sent).json()) as { event_id: string }).event_id;

    await page.route(receiptUrl, (route) => route.abort());
    const isForMessage = (url: string) => receiptUrl.test(url) && decodeURIComponent(url).endsWith(eventId);
    const failed = page.waitForEvent('requestfailed', (request) => isForMessage(request.url()));
    await page.getByPlaceholder('Search chats and messages').fill(roomName);
    // Opening the room again reads it to the end; repeated until the server's copy of the message has arrived.
    await expect(async () => {
      await page.getByRole('button', { name: new RegExp(roomName) }).first().click();
      expect(await confirmed(eventId)).toBe(false);
    }).toPass({ timeout: 15_000 });
    await failed;

    // Still blocked while the page reloads, or the old page could send it in between. The browser's own OPTIONS check is no receipt.
    await page.reload();
    const accepted = page.waitForResponse(
      (response) => isForMessage(response.url()) && response.request().method() === 'POST' && response.ok(),
      { timeout: 40_000 },
    );
    await page.unroute(receiptUrl);
    // Unthreaded: no thread_id in the request.
    expect((await accepted).request().postDataJSON()).toEqual({});
    await expect.poll(() => confirmed(eventId), { timeout: 45_000 }).toBe(true);
  });

  test('shows an edit in place of its message and what a reply is about, also after a reload', async ({ page }) => {
    test.setTimeout(60_000);
    const roomName = `Edits ${Date.now()}`;
    await signIn(page, process.env.HALO_TEST_USER ?? 'halowebtest', process.env.HALO_TEST_PASS ?? 'halo-web-test-pass');
    await page.getByTitle('New Chat').click();
    await page.getByPlaceholder(/Design Team/i).fill(roomName);
    await page.getByRole('button', { name: 'Create', exact: true }).click();
    const room = page.getByRole('main');
    await expect(room.getByRole('heading', { name: roomName })).toBeVisible({ timeout: 15_000 });
    const composer = room.locator('textarea');
    const send = async (text: string) => {
      const sent = page.waitForResponse((response) => response.url().includes('/send/m.room.encrypted/') && response.ok());
      await composer.fill(text);
      await composer.press('Enter');
      await sent;
    };

    await send('Lunch at noon');
    // A tap where there is no pointer to hover with.
    await room.getByText('Lunch at noon', { exact: true }).click();
    await room.getByTitle('More actions').click();
    await page.getByRole('menuitem', { name: 'Edit' }).click();
    await send('Lunch at one');
    await expect(room.getByText('Lunch at one', { exact: true })).toBeVisible({ timeout: 15_000 });
    await room.getByText('Lunch at one', { exact: true }).click();
    await room.getByTitle('Reply', { exact: true }).click();
    await send('See you there');

    for (const step of ['live', 'reloaded']) {
      if (step === 'reloaded') await page.reload();
      await expect(room.getByText('See you there', { exact: true })).toBeVisible({ timeout: 25_000 });
      // Once as the message, once in the reply.
      await expect(room.getByText('Lunch at one')).toHaveCount(2);
      await expect(room.getByText('· edited')).toHaveCount(1);
      await expect(room.getByText('Lunch at noon')).toHaveCount(0);
    }
  });
});
