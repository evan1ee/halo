import { expect, test, type Page } from '@playwright/test';
import { createRecoveryAccount, deactivateRecoveryAccount, type RecoverySetup } from './support/recovery';

const runLive = process.env.HALO_LIVE_SYNAPSE === '1';
const ROOM = 'Weekend plans';

test.describe('Paper layout', () => {
  test.skip(!runLive, 'Set HALO_LIVE_SYNAPSE=1 with local Synapse on :8008 to run live layout tests');

  let setup: RecoverySetup | undefined;
  test.afterEach(async () => {
    if (setup) await deactivateRecoveryAccount(setup);
    setup = undefined;
  });

  async function openRoomWithMessages(page: Page) {
    setup = await createRecoveryAccount();
    await page.goto('/');
    await page.getByRole('button', { name: /Local Synapse/i }).click();
    await page.getByLabel(/Username or Matrix ID/i).fill(setup.account.user);
    await page.getByRole('textbox', { name: 'Password' }).fill(setup.account.password);
    const login = page.waitForResponse((r) => r.url().endsWith('/login') && r.request().method() === 'POST' && r.ok());
    await page.getByRole('button', { name: 'Sign in', exact: true }).click();
    const { access_token: token } = (await (await login).json()) as { access_token: string };
    const api = 'http://127.0.0.1:8008/_matrix/client/v3';
    const headers = { Authorization: `Bearer ${token}` };
    const created = await page.request.post(`${api}/createRoom`, { headers, data: { name: ROOM } });
    const { room_id: roomId } = (await created.json()) as { room_id: string };
    for (let i = 1; i <= 40; i += 1) {
      const sent = await page.request.put(`${api}/rooms/${encodeURIComponent(roomId)}/send/m.room.message/layout-${i}`, {
        headers,
        data: { msgtype: 'm.text', body: i % 7 === 0 ? `Plan ${i}\nwith\nseveral\nlines` : `Plan ${i}` },
      });
      expect(sent.ok()).toBe(true);
    }
    // Reloaded so the messages come as history: every row's height is unknown when the chat opens.
    await expect(page.getByRole('navigation', { name: 'Chats' }).getByRole('button', { name: ROOM })).toBeVisible({ timeout: 25_000 });
    // The second sync is asked for once the first is applied; until then the SDK may reset the chat under the test.
    let syncs = 0;
    const caughtUp = page.waitForRequest((r) => r.url().includes('/_matrix/client/v3/sync?') && (syncs += 1) === 2, { timeout: 25_000 });
    await page.reload();
    await page.getByRole('navigation', { name: 'Chats' }).getByRole('button', { name: ROOM }).click({ timeout: 25_000 });
    await caughtUp;
    return { api, headers };
  }

  test('opens at the newest message, and info and thread share one card', async ({ page }) => {
    test.setTimeout(90_000);
    await openRoomWithMessages(page);
    const room = page.getByRole('main');
    await expect(room.getByText('Plan 40', { exact: true })).toBeInViewport();

    const phone = (page.viewportSize()?.width ?? 0) < 768;
    const chats = page.getByRole('navigation', { name: 'Chats' });
    await expect(chats).toBeVisible({ visible: !phone });

    await room.getByRole('button', { name: /^Chat info/ }).click();
    const info = page.getByRole('complementary', { name: 'Chat info' });
    await expect(info).toBeVisible();
    await expect(room.getByText('Plan 40', { exact: true })).toBeInViewport();
    if (!phone) {
      const card = (await info.boundingBox())!;
      const message = (await room.getByText('Plan 40', { exact: true }).boundingBox())!;
      expect(message.x + message.width).toBeLessThanOrEqual(card.x);
    }
    await info.getByRole('button', { name: 'Close chat info' }).click();

    const last = room.getByText('Plan 40', { exact: true });
    if (phone) await last.tap();
    else await last.hover();
    await room.getByRole('button', { name: 'More actions' }).last().click();
    await page.getByRole('menuitem', { name: 'Reply in thread' }).click();
    const thread = page.getByRole('complementary', { name: 'Thread' });
    await expect(thread).toBeVisible();
    await thread.getByRole('textbox', { name: 'Reply in thread' }).fill('I am in');
    await thread.getByRole('button', { name: 'Send thread reply' }).click();
    await expect(room.getByRole('button', { name: '1 reply in thread' })).toBeVisible({ timeout: 15_000 });
    await expect(info).toHaveCount(0);

    expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)).toBeLessThanOrEqual(0);
    if (phone) {
      await thread.getByRole('button', { name: 'Close thread' }).click();
      await room.getByRole('button', { name: 'Back to chats' }).click();
      await expect(chats).toBeVisible();
      await expect(room).toBeHidden();
    } else {
      await chats.getByRole('button', { name: 'Hide sidebar' }).click();
      await expect(chats).toBeHidden();
      await room.getByRole('button', { name: 'Show sidebar' }).click();
      await expect(chats).toBeVisible();
    }
  });

  test('a message found in the sidebar opens its chat at that message', async ({ page }) => {
    test.setTimeout(90_000);
    await openRoomWithMessages(page);
    const room = page.getByRole('main');
    await expect(room.getByText('Plan 40', { exact: true })).toBeInViewport();
    if ((page.viewportSize()?.width ?? 0) < 768) await room.getByRole('button', { name: 'Back to chats' }).click();

    const chats = page.getByRole('navigation', { name: 'Chats' });
    await chats.getByRole('searchbox').fill('Plan 2');
    await expect(chats.getByRole('group', { name: 'Show' })).toHaveCount(0);
    await chats.getByRole('region', { name: 'Messages' }).getByRole('button', { name: /Plan 26$/ }).click();
    await expect(room.getByText('Plan 26', { exact: true })).toBeInViewport();
  });

  test('settings show one page at a time, and a background reaches the open chat', async ({ page }) => {
    test.setTimeout(90_000);
    await openRoomWithMessages(page);
    const phone = (page.viewportSize()?.width ?? 0) < 768;
    if (phone) await page.getByRole('button', { name: 'Back to chats' }).click();
    await page.getByTitle('Settings & Security').click();
    const settings = page.getByRole('dialog', { name: 'Settings' });
    const pages = settings.getByRole('navigation', { name: 'Settings' });
    await expect(settings.getByRole('heading', { name: 'Appearance' })).toBeVisible({ visible: !phone });

    for (const name of ['Chats', 'Notifications', 'Privacy', 'Security', /^Devices/, 'Storage & Search', 'About', 'Appearance']) {
      await pages.getByRole('button', { name }).click();
      await expect(settings.getByRole('heading', { level: 2, name })).toBeVisible();
      expect(await settings.evaluate((el) => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(0);
      if (phone) {
        await expect(pages).toBeHidden();
        if (name !== 'Appearance') await settings.getByRole('button', { name: 'Back to Settings' }).click();
      }
    }

    await settings.getByRole('group', { name: 'Chat background' }).getByRole('button', { name: 'Lagoon' }).click();
    await page.keyboard.press('Escape');
    await expect(settings).toBeHidden();
    if (phone) await page.getByRole('navigation', { name: 'Chats' }).getByRole('button', { name: ROOM }).click();
    const behind = page.locator('[data-over-picture]');
    await expect(behind).toHaveAttribute('data-over-picture', 'true');

    await page.getByRole('main').getByRole('button', { name: /^Chat info/ }).click();
    const info = page.getByRole('complementary', { name: 'Chat info' });
    await info.getByRole('button', { name: /^Background/ }).click();
    await info.getByRole('button', { name: 'Plain', exact: true }).click();
    await expect(behind).toHaveAttribute('data-over-picture', 'false');
    await info.getByRole('button', { name: 'Default: Lagoon' }).click();
    await expect(behind).toHaveAttribute('data-over-picture', 'true');

    const photo = await page.evaluate(async () => {
      const canvas = document.createElement('canvas');
      canvas.width = 3000;
      canvas.height = 1500;
      canvas.getContext('2d')!.fillRect(0, 0, 3000, 1500);
      return canvas.toDataURL('image/jpeg').split(',')[1]!;
    });
    const jpeg = Buffer.from(photo, 'base64');
    const place = Buffer.from('Exif\0\0taken at home');
    const tagged = Buffer.concat([jpeg.subarray(0, 2), Buffer.from([0xff, 0xe1, 0, place.length + 2]), place, jpeg.subarray(2)]);
    await info.getByLabel('Background photo').setInputFiles({ name: 'home.jpg', mimeType: 'image/jpeg', buffer: tagged });
    const picture = behind.locator('> div > img');
    await expect(picture).toHaveJSProperty('naturalWidth', 2048);
    const kept = Buffer.from((await picture.getAttribute('src'))!.split(',')[1]!, 'base64');
    expect(kept.includes('taken at home')).toBe(false);
  });

  test('a message’s menu stays open when its send finishes', async ({ page }) => {
    test.setTimeout(90_000);
    await openRoomWithMessages(page);
    let release = () => {};
    const held = new Promise<void>((resolve) => (release = resolve));
    await page.route('**/send/m.room.message/**', async (route) => {
      await held;
      await route.continue();
    });
    const room = page.getByRole('main');
    await room.getByRole('textbox', { name: /message/i }).fill('On my way');
    await page.keyboard.press('Enter');
    await expect(room.getByText('Sending…')).toBeVisible();
    await room.getByText('On my way', { exact: true }).click();
    await room.getByTitle('More actions').last().click();
    const edit = page.getByRole('menuitem', { name: 'Edit' });
    await expect(edit).toBeDisabled();

    release();
    await expect(edit).toBeEnabled();
    await expect(room.getByText('Sending…')).toHaveCount(0);
    await expect(edit).toBeVisible();
  });

  test('switching chats never shows an empty chat or lets the messages jump', async ({ page }) => {
    test.setTimeout(120_000);
    test.skip((page.viewportSize()?.width ?? 0) < 768, 'The list and the chat take turns on a phone');
    const { api, headers } = await openRoomWithMessages(page);
    const room = page.getByRole('main');
    const chats = page.getByRole('navigation', { name: 'Chats' });
    const other = 'Book club';
    const created = await page.request.post(`${api}/createRoom`, { headers, data: { name: other } });
    const { room_id: otherId } = (await created.json()) as { room_id: string };
    await expect(chats.getByRole('button', { name: other })).toBeVisible();
    const send = (i: number) =>
      page.request.put(`${api}/rooms/${encodeURIComponent(otherId)}/send/m.room.message/book-${i}`, {
        headers,
        data: { msgtype: 'm.text', body: i % 3 === 0 ? `Book ${i}\nby\nsomebody` : `Book ${i}` },
      });
    await Promise.all(Array.from({ length: 39 }, (_, i) => send(i + 1)));
    await send(40);
    await expect(chats.getByText('Book 40')).toBeVisible();
    await expect(room.getByText('Plan 40', { exact: true })).toBeInViewport();
    // Long enough to scroll, with rows of several heights.
    await room.getByRole('button', { name: 'Load earlier messages' }).click();
    await expect.poll(() => room.getByTestId('messages').evaluate((el) => el.scrollHeight)).toBeGreaterThan(1_500);
    await room.getByRole('button', { name: /^Chat info/ }).click();
    await page.getByRole('button', { name: /^Background/ }).click();
    await page.getByRole('button', { name: 'Lagoon', exact: true }).click();
    await page.getByRole('button', { name: 'Close chat info' }).click();

    /** What each painted frame showed, from just before the click. */
    const switchTo = async (name: string) => {
      await page.evaluate(() => {
        const frames: string[] = [];
        Object.assign(window, { frames });
        const started = performance.now();
        const sample = () => {
          const messages = document.querySelector('[data-testid="messages"]');
          const box = messages?.getBoundingClientRect();
          const visible = [...(messages?.querySelectorAll('[data-index]') ?? [])].flatMap((row) => {
            const { top, bottom } = row.getBoundingClientRect();
            return box && bottom > box.top && top < box.bottom ? [`${row.textContent} @${Math.round(top)}`] : [];
          });
          frames.push(JSON.stringify({
            chat: document.querySelector('main section')?.getAttribute('aria-label'),
            picture: document.querySelector('[data-over-picture]')?.getAttribute('data-over-picture'),
            text: visible.length === 0 ? messages?.textContent : null,
            visible,
          }));
          if (performance.now() - started < 700) next();
        };
        // A task queued in a frame runs once that frame is painted, so this sees what the person saw.
        const next = () => requestAnimationFrame(() => {
          const { port1, port2 } = new MessageChannel();
          port1.onmessage = sample;
          port2.postMessage(null);
        });
        next();
      });
      await chats.getByRole('button', { name }).first().click();
      await page.waitForTimeout(900);
      const frames = await page.evaluate(() => (window as unknown as { frames: string[] }).frames);
      return frames.filter((frame, i) => frame !== frames[i - 1]).map((frame) => JSON.parse(frame) as unknown);
    };

    for (const name of [other, ROOM, other, ROOM]) {
      const frames = await switchTo(name);
      expect(frames, JSON.stringify(frames, null, 1)).toEqual([expect.anything(), expect.objectContaining({ chat: name, picture: String(name === ROOM) })]);
    }
    await expect(room.getByText('Plan 40', { exact: true })).toBeInViewport();
  });
});
