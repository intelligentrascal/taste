import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import puppeteer from 'puppeteer-core';

// Intent: the approved Guide plan (part 2) - Library and Guide in the top bar, a searchable and browsable
// list of craft words, word pages, the keyboard path through them, and a one-column layout below 700 px.
const taste = process.env.TASTE_CHECK_URL || 'http://127.0.0.1:47811';
let browser;
before(async () => {
  browser = await puppeteer.launch({
    executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  });
});
after(() => browser?.close());

async function inGuide(run, width = 1280) {
  const page = await browser.newPage();
  try {
    await page.setViewport({ width, height: 800 });
    await page.goto(`${taste}/ui/index.html`);
    await page.waitForSelector('#nav-guide');
    await page.click('#nav-guide');
    await page.waitForSelector('.tile');
    await run(page);
  } finally { await page.close(); }
}
const text = (page, sel) => page.$eval(sel, (e) => e.textContent.trim());
const visibleTiles = (page) => page.$$eval('.tile', (ts) => ts.filter((t) => t.offsetParent).map((t) => t.querySelector('b').textContent));

test('Library and Guide in the top bar move between the two', () => inGuide(async (page) => {
  assert.equal(await text(page, 'h1'), 'Guide');
  assert.equal(await page.$eval('#nav-guide', (b) => b.getAttribute('aria-current')), 'page');
  assert.equal(await text(page, '.lead .eyebrow'), 'Craft words, shown');
  assert.equal(await text(page, '#gcount'), '136 words in 15 areas. Open any word to try its example.');
  await page.click('#nav-library');
  await page.waitForSelector('#q');
  assert.equal(await text(page, 'h1'), 'Library');
  assert.equal(await page.$eval('#nav-library', (b) => b.getAttribute('aria-current')), 'page');
}));

test('The guide opens By area, with three opening panels in order', () => inGuide(async (page) => {
  assert.deepEqual(await page.$$eval('#guide-start h3', (hs) => hs.map((h) => h.textContent)),
    ['Design and taste', 'If you want taste, you have to eat', 'Three lenses, one sentence']);
  assert.equal(await page.$eval('[data-browse="areas"]', (b) => b.getAttribute('aria-pressed')), 'true');
  const rail = await page.$$eval('.rail button', (bs) => bs.map((b) => b.textContent));
  assert.equal(rail.length, 15);
  assert.equal(rail[0], 'Type12');
  assert.equal(rail[14], 'The whole feel8');
}));

test('Search explains a match on what to look for, and hides the opening panels', () => inGuide(async (page) => {
  await page.type('#gq', 'gap');
  await page.waitForFunction(() => document.getElementById('guide-start').hidden);
  const why = await page.$eval('#gt-kerning .why', (e) => e.textContent);
  assert.equal(why, 'Look for: The gap in “AV” feels wider than its neighbors despite equal mechanical spacing.');
  assert.match(await text(page, '#gcount'), /^\d+ of 136 words match “gap”\.$/);
}));

test('Search explains a match on another name', () => inGuide(async (page) => {
  await page.type('#gq', 'letter spacing');
  await page.waitForFunction(() => document.getElementById('guide-start').hidden);
  assert.deepEqual(await visibleTiles(page), ['Tracking']);
  assert.equal(await page.$eval('#gt-tracking .why', (e) => e.textContent), 'Also called: Letter spacing');
}));

test('A search with no match suggests plainer words', () => inGuide(async (page) => {
  await page.type('#gq', 'zzqx');
  await page.waitForFunction(() => document.getElementById('gcount').textContent.startsWith('0 of'));
  assert.equal(await text(page, '#gcount'), '0 of 136 words match “zzqx”. Try a plainer word, such as gap, shadow or click.');
}));

test('By lens groups words under Form, Time, Agency and All three with their questions', () => inGuide(async (page) => {
  await page.click('[data-browse="lens"]');
  await page.waitForSelector('#gs-form');
  assert.deepEqual(await page.$$eval('.gsec h2', (hs) => hs.map((h) => h.textContent)), ['Form', 'Time', 'Agency', 'All three']);
  assert.equal(await text(page, '#gs-time header p'), 'What changes, when, and what does that timing make me notice or feel?');
  await page.click('[data-browse="az"]');
  await page.waitForSelector('#gs-az');
  assert.equal(await page.$('.rail'), null, 'A to Z is one list with no side list');
  assert.equal(await page.$eval('#gs-az .tile b', (b) => b.textContent), 'Accent color');
}));

test('An opening button jumps to the area it names', () => inGuide(async (page) => {
  await page.click('#guide-start [data-jump="film-and-story"]');
  await page.waitForFunction(() => document.activeElement.id === 'gh-film-and-story');
  await page.waitForFunction(() => document.querySelector('.rail [aria-current="true"]')?.dataset.jump === 'film-and-story');
}));

test('Enter opens a word with focus on its title; Escape returns to the same place and tile', () => inGuide(async (page) => {
  // Near the top, not centered, so a return that only scrolls the tile into view lands elsewhere.
  await page.evaluate(() => { document.getElementById('gt-easing').scrollIntoView({ block: 'start' }); scrollBy(0, -40); });
  const scroll = await page.evaluate(() => scrollY);
  await page.focus('#gt-easing');
  await page.keyboard.press('Enter');
  await page.waitForFunction(() => document.querySelector('h1')?.textContent === 'Easing');
  assert.equal(await page.evaluate(() => document.activeElement.tagName), 'H1');
  assert.equal(await text(page, '.lead .eyebrow'), 'Motion · Time');
  assert.deepEqual(await page.$$eval('.side h3', (hs) => hs.map((h) => h.textContent)),
    ['What to look for', 'Effect to check', 'Say it', 'Also called', 'Source', 'In your library', 'Related words']);
  assert.match(await text(page, '.side .say'), /\(easing\)/);
  await page.keyboard.press('Escape');
  await page.waitForFunction(() => document.activeElement.id === 'gt-easing');
  assert.equal(await page.evaluate(() => scrollY), scroll);
}));

test('Space opens a word, and next stays in its area', () => inGuide(async (page) => {
  await page.focus('#gt-kerning');
  await page.keyboard.press(' ');
  await page.waitForFunction(() => document.querySelector('h1')?.textContent === 'Kerning');
  assert.equal(await page.$('.pn [data-word]:first-child'), null, 'The first word has no previous');
  await page.click('.pn [data-word="tracking"]');
  await page.waitForFunction(() => document.querySelector('h1')?.textContent === 'Tracking');
  await page.keyboard.press('Escape');
  await page.waitForFunction(() => document.activeElement.id === 'gt-tracking');
}));

test('The slash key focuses guide search', () => inGuide(async (page) => {
  await page.focus('#gt-kerning');
  await page.keyboard.press('/');
  assert.equal(await page.evaluate(() => document.activeElement.id), 'gq');
}));

test('Below 700 px the guide is one column, areas are a row and tiles sit two across', () => inGuide(async (page) => {
  const cols = await page.$eval('.tiles', (t) => getComputedStyle(t).gridTemplateColumns.split(' ').length);
  assert.equal(cols, 2);
  assert.equal(await page.$eval('.gbody', (g) => getComputedStyle(g).gridTemplateColumns.split(' ').length), 1);
  assert.equal(await page.$eval('.rail', (r) => getComputedStyle(r).display), 'flex');
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, 'No sideways scroll');
}, 390));
