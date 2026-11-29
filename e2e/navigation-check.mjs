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
    await page.waitForSelector('#manual-paste');
    await menuSave(page);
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
  assert.ok(await page.waitForSelector('#manual-paste', { timeout: 2000 }), 'The Library save controls are visible again');
  assert.equal(await page.$('#save-name'), null);
}));

// Captain's report: the top-left logo opens Library, rather than stepping back through save history.
test('The logo opens Library from Save', () => fromLibrary(async (page) => {
  const logo = await page.$('header ::-p-aria(Go to library[role="button"])');
  assert.ok(logo, 'The top-left mark is an accessible control');
  await logo.click();
  await page.waitForSelector('#manual-paste', { timeout: 2000 });
  assert.equal(await page.$('#save-name'), null);
  assert.match(await page.$eval('h1', h => h.textContent), /^(Library|Save your first reference)$/);
}));

// Captain's report: leaving the result of a save should not reopen the completed form.
test('Back from an opened save result returns to Library, not the completed form', () => fromLibrary(async (page) => {
  await page.type('#save-input', 'CleanShot X');
  await page.click('#save-name button[type=submit]');
  await page.waitForSelector('#open-saved', { timeout: 2000 });
  await page.click('#open-saved');
  await page.waitForFunction(() => document.querySelector('h1')?.textContent === 'CleanShot X');
  await page.click('#back');
  await page.waitForSelector('#q', { timeout: 2000 });
  assert.equal(await page.$('#save-name'), null);
  assert.equal(await page.evaluate(() => document.activeElement.id), 'open-saved');
  assert.ok(await page.waitForSelector('::-p-aria(CleanShot X[role="button"])'), 'The reference is kept');
}));

// The approved inline result drops removed items without changing where removal returns the user.
test('Removing the only entry clears the save result and focuses the Library heading', () => fromLibrary(async (page) => {
  await page.type('#save-input', 'CleanShot X scrolling capture');
  await page.click('#save-name button[type=submit]');
  await page.waitForSelector('#open-saved');
  await page.click('#open-saved');
  await page.waitForSelector('#delete');
  page.once('dialog', dialog => dialog.accept());
  await page.click('#delete');
  await page.waitForSelector('#manual-paste');
  assert.equal(await page.$('#open-saved'), null);
  assert.equal(await page.$eval('#save-result', el => el.hidden), true);
  assert.equal(await page.evaluate(() => document.activeElement === document.querySelector('main h1')), true);
}));
