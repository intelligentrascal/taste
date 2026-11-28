import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import puppeteer from 'puppeteer-core';

// Arc warned that background scripts require manifest version 2. Chromium must load only a service worker.
test('The Chromium package starts one service worker without declaring background scripts', async () => {
  const addon = await mkdtemp(join(tmpdir(), 'taste-addon-'));
  let browser;
  try {
    execFileSync('sh', [fileURLToPath(new URL('../scripts/package-addon.sh', import.meta.url)), 'chromium', addon]);
    browser = await puppeteer.launch({
      executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      headless: true, pipe: true, enableExtensions: [addon],
    });
    const target = await browser.waitForTarget((t) => t.type() === 'service_worker' && t.url().endsWith('/background.js'), { timeout: 5000 });
    const worker = await target.worker();
    assert.deepEqual(await worker.evaluate(() => chrome.runtime.getManifest().background), { service_worker: 'background.js' });
  } finally {
    await browser?.close();
    await rm(addon, { recursive: true, force: true });
  }
});
