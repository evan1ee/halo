// Usage: node effects-lab/capture.mjs <out.png> "<query string>"   (Vite dev server must be running on :5173)
import { chromium } from '@playwright/test';
const [out, query] = process.argv.slice(2);
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1 });
await page.goto(`http://localhost:5173/effects-lab/index.html?${query}`);
await page.waitForSelector('body[data-ready="1"]', { timeout: 120000, state: 'attached' });
const perf = await page.evaluate(() => window.__perf);
if (perf) console.log(JSON.stringify(perf));
if (out !== '-') await page.screenshot({ path: out, fullPage: true });
await browser.close();
