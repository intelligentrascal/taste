import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import puppeteer from 'puppeteer-core';

const taste = process.env.TASTE_CHECK_URL || 'http://127.0.0.1:47811';
let browser;
before(async () => {
  browser = await puppeteer.launch({
    executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  });
});
after(() => browser?.close());

async function fromLibrary(run) {
  const page = await browser.newPage();
  try {
    await page.goto(`${taste}/ui/index.html`);
    await page.waitForSelector('#save-entry');
    await page.click('#save-entry');
    await page.waitForSelector('#save-input');
    await run(page);
  } finally { await page.close(); }
}

const menuSave = (page) => page.evaluate(() => window.tasteMenu('new'));
const cancel = (page) => page.click('::-p-aria(Cancel[role="button"])');

// Captain's report: one Cancel should leave Save, even when File > Save a Reference was opened again.
test('Cancel leaves Save after the menu command is used again', () => fromLibrary(async (page) => {
  await menuSave(page);
  await cancel(page);
  assert.ok(await page.waitForSelector('#q', { timeout: 2000 }), 'Library search is visible again');
}));

// Captain's report: the top-left logo opens Library, rather than stepping back through save history.
test('The logo opens Library from Save', () => fromLibrary(async (page) => {
  const logo = await page.$('header ::-p-aria(Go to library[role="button"])');
  assert.ok(logo, 'The top-left mark is an accessible control');
  await logo.click();
  await page.waitForSelector('#q', { timeout: 2000 });
  assert.equal(await page.$eval('h1', (h) => h.textContent), 'Library');
}));

// Captain's report: leaving the result of a save should not reopen the completed form.
test('Back from a save receipt returns to the originating view', () => fromLibrary(async (page) => {
  await page.type('#save-input', 'CleanShot X');
  await page.click('#save-off');
  await page.click('#save-button');
  await page.waitForSelector('#to-library', { timeout: 2000 });
  await page.click('#back');
  await page.waitForSelector('#q', { timeout: 2000 });
  assert.ok(await page.waitForSelector('::-p-aria(CleanShot X[role="button"])'), 'The reference is kept');
}));
