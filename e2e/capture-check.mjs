import assert from 'node:assert/strict';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import puppeteer from 'puppeteer-core';

async function bannerPixel(page) {
  const png = await page.screenshot({ encoding: 'base64' });
  return page.evaluate(async (base64) => {
    const image = new Image();
    image.src = `data:image/png;base64,${base64}`;
    await image.decode();
    const canvas = document.createElement('canvas');
    canvas.width = 1;
    canvas.height = 1;
    const ctx = canvas.getContext('2d');
    ctx.drawImage(image, 850, 716, 1, 1, 0, 0, 1, 1);
    return Array.from(ctx.getImageData(0, 0, 1, 1).data);
  }, png);
}

// Arc's Clay save repeated its cookie notice on each scroll still. Check the painted pixels, not DOM attributes.
test('The capture probe hides Clay’s root-mounted notice on later screens and restores it', async () => {
  const browser = await puppeteer.launch({
    executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    headless: true, defaultViewport: { width: 1200, height: 750, deviceScaleFactor: 1 },
  });
  try {
    const page = (await browser.pages())[0];
    await page.goto(new URL('./fixtures/clay-consent.html', import.meta.url).href);
    await page.addScriptTag({ path: fileURLToPath(new URL('../extension/probe.js', import.meta.url)) });
    const notice = [255, 250, 240, 255];
    assert.deepEqual(await bannerPixel(page), notice, 'The first screen shows the cookie notice');
    await page.evaluate(async () => { await tasteScrollTo(750); tasteHideFixed(); });
    assert.deepEqual(await bannerPixel(page), [237, 246, 253, 255], 'Later screens show the page behind the notice');
    await page.evaluate(() => tasteRestore(0));
    assert.equal(await page.evaluate(() => scrollY), 0);
    assert.deepEqual(await bannerPixel(page), notice, 'The browser tab shows the notice again after capture');
  } finally { await browser.close(); }
});
