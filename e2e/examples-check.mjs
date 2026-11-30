// Checks the Guide's drawn examples on the real Taste page, under its own content rules and styles.
// Intent: part 3 of the approved Guide plan - one drawn example per craft word in a 360 by 200 box,
// with versions, sliders, Play, synthesized sounds on a press only, two draggable examples, Reduce Motion
// cutting to the end with a line that says so, and the bundled Great Wave.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { after, before, test } from 'node:test';
import puppeteer from 'puppeteer-core';

const taste = process.env.TASTE_CHECK_URL || 'http://127.0.0.1:47811';
const vocabulary = new URL('../docs/craft-vocabulary.md', import.meta.url);
const ids = fs.readFileSync(vocabulary, 'utf8').split('\n')
  .map((l) => l.split('|').map((c) => c.trim()))
  .filter((c) => c.length > 9 && c[1] !== 'Word' && !c[1].startsWith('---'))
  .map((c) => c[8]);

let browser, page, data;
before(async () => {
  browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
  page = await browser.newPage();
  await page.setViewport({ width: 900, height: 700, deviceScaleFactor: 1 });
  // Counts every sound the page schedules, so a check can tell a press from arrival.
  await page.evaluateOnNewDocument(() => {
    window.soundStarts = 0;
    for (const C of [OscillatorNode, AudioBufferSourceNode]) {
      const start = C.prototype.start;
      C.prototype.start = function (...a) { window.soundStarts++; return start.apply(this, a); };
    }
  });
  await page.goto(`${taste}/ui/index.html`);
  await page.waitForFunction(() => window.TasteExamples);
  // A harness beside the Guide: one figure at a time on a 362 px stage. The frame's 1 px border sits outside the
  // drawing, so the drawing is 360 px wide and one drawn unit is one pixel.
  // The first check below opens the same examples through the Guide itself.
  data = await page.evaluate(async () => {
    document.getElementById('app').hidden = true;
    const stage = document.createElement('div');
    stage.id = 'stage';
    stage.style.cssText = 'width:362px;padding:0;margin:0';
    document.body.prepend(stage);
    window.stop = TasteExamples.mount(stage);
    return TasteExamples.load();
  });
});
after(() => browser?.close());

// Shows one example as a word page would, with its drawing 360 px wide.
async function show(id) {
  await page.evaluate((i) => {
    document.getElementById('stage').innerHTML = TasteExamples.figure(i);
    TasteExamples.fit(document.getElementById('stage'));
  }, id);
  return page.$('#stage [data-ex]');
}
const shot = async (host) => Buffer.from(await host.screenshot());
// The drawing alone, inside the frame's 1 px border, so the frame is never counted as drawn ink.
const drawn = async (host) => {
  const b = await host.boundingBox();
  return Buffer.from(await page.screenshot({ clip: { x: b.x + 1, y: b.y + 1, width: b.width - 2, height: b.height - 2 } }));
};
const press = (sel) => page.click(`#stage ${sel}`);
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
// Reads a photograph's pixels in the page (Node has no PNG reader here).
const pixels = (png) => `(async () => {
  const bytes = Uint8Array.from(atob('${png.toString('base64')}'), (ch) => ch.charCodeAt(0));
  const bmp = await createImageBitmap(new Blob([bytes], { type: 'image/png' }));
  const c = new OffscreenCanvas(bmp.width, bmp.height), g = c.getContext('2d');
  g.drawImage(bmp, 0, 0);
  return g.getImageData(0, 0, bmp.width, bmp.height).data;
})()`;
// A pixel counts when its red, green and blue together move by more than 40 of 765, so antialiasing noise
// between two identical frames (at most 1) never counts.
const far = 'const far = (p, i, r, g, b) => Math.abs(p[i] - r) + Math.abs(p[i + 1] - g) + Math.abs(p[i + 2] - b) > 40;';
// Pixels that differ clearly from the example's panel color (#fffaf0).
const inked = (png) => page.evaluate(`(async () => { ${far} const p = await ${pixels(png)}; let n = 0;
  for (let i = 0; i < p.length; i += 4) if (far(p, i, 255, 250, 240)) n++; return n; })()`);
// Whether two photographs differ by more than 20 clearly changed pixels.
const differ = (x, y) => page.evaluate(`(async () => { ${far} const p = await ${pixels(x)}, q = await ${pixels(y)}; let n = 0;
  for (let i = 0; i < p.length; i += 4) if (far(p, i, q[i], q[i + 1], q[i + 2])) n++; return n > 20; })()`);
const with_ = (k) => ids.filter((id) => data[id][k]);
// What one state of an example shows: its picture at rest and, for a Play example, what pressing Play starts -
// each animation's keyframes and timing, and how many notes it schedules. Versions and sliders of motion and
// sound examples often look the same at rest and differ only in what Play does.
async function state(id, setup) {
  const host = await show(id);
  await setup();
  const rest = await shot(host);
  let trigger = data[id].p ? await page.$('#stage [data-ex-play]') : null;
  // Examples without Play answer a press on a control drawn inside them.
  if (!trigger) trigger = await page.evaluateHandle(() => [...document.querySelector('#stage [data-ex]').shadowRoot.querySelectorAll('[data-t],[data-on]')].find((el) => el.getClientRects().length) || null);
  if (!trigger.asElement()) {
    // A drawn button with no action of its own shows only how it looks while pointed at and held down.
    const button = await page.evaluateHandle(() => [...document.querySelector('#stage [data-ex]').shadowRoot.querySelectorAll('button')].find((el) => el.getClientRects().length) || null);
    if (!button.asElement()) return [rest];
    const b = await button.boundingBox();
    await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2);
    await page.mouse.down();
    await wait(250);
    const held = await shot(host);
    await page.mouse.up();
    await page.mouse.move(0, 0);
    return [rest, '', 0, held];
  }
  const notes = await page.evaluate(() => window.soundStarts);
  await trigger.click();
  const played = await page.evaluate(() => JSON.stringify(document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.d')
    .getAnimations({ subtree: true }).map((an) => [an.animationName || an.transitionProperty, an.effect.getTiming(), an.effect.getKeyframes()])));
  // With nothing running, the press has already settled, so its result can be photographed.
  return [rest, played, (await page.evaluate(() => window.soundStarts)) - notes, played === '[]' ? await shot(host) : null];
}
async function same(x, y) {
  if (x.length !== y.length || x[1] !== y[1] || x[2] !== y[2] || await differ(x[0], y[0])) return false;
  return !x[3] || !y[3] || !(await differ(x[3], y[3]));
}
const drawing = () => page.evaluateHandle(() => document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.d'));
const slide = (to) => page.$eval('#stage [data-ex-v]', (r, v) => { r.value = v; r.dispatchEvent(new Event('input', { bubbles: true })); }, String(to));

test('the Guide paints a tile, and its word page answers the slider', async () => {
  const guide = await browser.newPage();
  try {
    await guide.setViewport({ width: 1280, height: 800, deviceScaleFactor: 1 });
    await guide.goto(`${taste}/ui/index.html`);
    await guide.waitForSelector('#nav-guide');
    await guide.click('#nav-guide');
    await guide.waitForFunction(() => document.querySelector('#gt-kerning [data-ex]')?.shadowRoot?.querySelector('.d'));
    // The Guide settles in when it arrives, so its tiles are photographed once that has finished.
    const settled = () => guide.waitForFunction(() => document.getAnimations().every((a) => a.playState !== 'running'));
    await settled();
    const tile = await guide.$('#gt-kerning [data-ex]');
    assert.ok(await inked(Buffer.from(await tile.screenshot())) > 200, 'the Kerning tile is painted');
    // A tile drawn while a search hides it has no width yet; once the search is cleared it must take the tile's width.
    await guide.type('#gq', 'zzqx');
    await guide.click('[data-browse="az"]');
    await guide.waitForSelector('#gs-az');
    await guide.$eval('#gq', (q) => { q.value = ''; q.dispatchEvent(new Event('input', { bubbles: true })); });
    await guide.waitForFunction(() => {
      const h = document.querySelector('#gt-kerning [data-ex]');
      return h.offsetParent && Math.abs(h.shadowRoot.querySelector('.d').getBoundingClientRect().width - h.clientWidth) < 0.5;
    });
    await guide.click('#gt-kerning');
    await guide.waitForFunction(() => document.querySelector('[data-ex-figure="kerning"] [data-ex]')?.shadowRoot?.querySelector('.d'));
    await settled();
    const host = await guide.$('[data-ex-figure="kerning"] [data-ex]');
    const before = Buffer.from(await host.screenshot());
    await guide.$eval('[data-ex-figure="kerning"] [data-ex-v]', (r) => { r.value = '0.08'; r.dispatchEvent(new Event('input', { bubbles: true })); });
    assert.equal(await guide.$eval('[data-ex-figure="kerning"] output', (o) => o.textContent), '0.08em');
    assert.ok(await differ(before, Buffer.from(await host.screenshot())), 'the word page drawing follows its slider');
  } finally { await guide.close(); }
});

test('without its stylesheet the Guide has no examples, so tiles show the word', async () => {
  const bare = await browser.newPage();
  try {
    await bare.setRequestInterception(true);
    bare.on('request', (r) => (r.url().endsWith('/guide/examples.css') ? r.respond({ status: 404, body: '' }) : r.continue()));
    await bare.goto(`${taste}/ui/index.html`);
    await bare.waitForFunction(() => window.TasteExamples);
    assert.deepEqual(await bare.evaluate(() => TasteExamples.load()), {});
    await bare.click('#nav-guide');
    await bare.waitForSelector('#gt-kerning');
    assert.equal(await bare.$eval('#gt-kerning .ex-none', (e) => e.textContent), 'Kerning');
    assert.equal(await bare.$('#gt-kerning [data-ex]'), null);
  } finally { await bare.close(); }
});

test('every craft word draws its example in every version, inside a 360 by 200 box', async () => {
  for (const id of ids) {
    const host = await show(id);
    assert.deepEqual(await host.evaluate((h) => [h.clientWidth, h.clientHeight]), [360, 200], id);
    const versions = data[id].o ? data[id].o.length : 1;
    for (let v = 0; v < versions; v++) {
      if (data[id].o) await press(`[data-ex-o="${v}"]`);
      // The sparest drawing, Touch target's outlined star in its dashed square, is about 350 clearly drawn pixels.
      assert.ok(await inked(await drawn(host)) > 200, `${id} version ${v} draws something`);
    }
  }
});

test('each version button changes the example and is marked pressed', async () => {
  for (const id of with_('o')) {
    const seen = [];
    for (let v = 0; v < data[id].o.length; v++) {
      seen.push(await state(id, () => press(`[data-ex-o="${v}"]`)));
      assert.equal(await page.$eval(`#stage [data-ex-o="${v}"]`, (b) => b.getAttribute('aria-pressed')), 'true', id);
    }
    for (let v = 1; v < seen.length; v++) assert.ok(!(await same(seen[v], seen[v - 1])), `${id}: version ${v} differs from version ${v - 1}`);
  }
});

test('each slider changes the example and its live value', async () => {
  for (const id of with_('v')) {
    const [, min, max, step, start] = data[id].v;
    const start_ = await state(id, async () => {}), value = await page.$eval('#stage output', (o) => o.textContent);
    // A hue slider comes back round to its start at the far end, so the middle of the range is tried as well.
    const ends = [max, min, min + Math.round((max - min) / 2 / step) * step].filter((x) => x !== start);
    let follows = false;
    for (const end of ends) {
      const moved = await state(id, () => slide(end));
      if (!(await same(start_, moved))) follows = true;
      const shown = await page.$eval('#stage output', (o) => o.textContent);
      // The contrast readout is owned by the check below; every other readout is the value and its unit.
      if (data[id].v[7] === 'cr') assert.notEqual(shown, value, `${id}: the readout follows the slider to ${end}`);
      else assert.equal(shown, `${end}${data[id].v[7] ?? data[id].v[5]}`, `${id}: the readout at ${end}`);
    }
    assert.ok(follows, `${id}: the example follows the slider`);
  }
});

test('the contrast slider reads the WCAG ratio of its text against the panel', async () => {
  await show('value-contrast');
  // Worked by hand from the WCAG luminance formula: text at 20 % lightness on the light panel is about 12.1 : 1.
  assert.equal(await page.$eval('#stage output', (o) => o.textContent), '12.1 : 1, passes 4.5 : 1');
  await page.$eval('#stage [data-ex-v]', (r) => { r.value = '92'; r.dispatchEvent(new Event('input', { bubbles: true })); });
  assert.equal(await page.$eval('#stage output', (o) => o.textContent), '1.1 : 1, fails 4.5 : 1');
});

test('Play examples stay still until pressed, then move or sound', async () => {
  for (const id of with_('p')) {
    const host = await show(id);
    const still = await shot(host);
    await wait(250);
    assert.ok(!(await differ(await shot(host), still)), `${id}: nothing moves before Play`);
    const notes = await page.evaluate(() => window.soundStarts);
    // Pressed in the page, so the animations it starts are read before any can finish.
    const started = await page.evaluate(() => {
      document.querySelector('#stage [data-ex-play]').click();
      return document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.d').getAnimations({ subtree: true }).length;
    });
    let changed = started > 0 || (await page.evaluate(() => window.soundStarts)) > notes;
    // A replayed example can end where it began, so it is watched while it plays.
    for (const ms of [120, 300, 600, 1000]) { if (changed) break; await wait(ms); changed = await differ(await shot(host), still); }
    assert.ok(changed, `${id}: Play moves the drawing or sounds`);
  }
});

test('the twelve sound examples sound only on Play, and no other example makes a sound', async () => {
  const sounding = ['diegetic-sound', 'sound-bridge', 'attack-and-decay', 'earcon', 'pitch', 'timbre', 'silence', 'ambience',
    'game-feel', 'reward-schedule', 'pacing', 'delight'];
  assert.deepEqual(with_('snd').sort(), [...sounding].sort());
  for (const id of with_('p')) {
    const before = await page.evaluate(() => window.soundStarts);
    await show(id);
    await wait(200);
    assert.equal(await page.evaluate(() => window.soundStarts), before, `${id}: no sound before Play`);
    await press('[data-ex-play]');
    const notes = (await page.evaluate(() => window.soundStarts)) - before;
    if (sounding.includes(id)) assert.ok(notes > 0, `${id}: Play schedules its sound`);
    else assert.equal(notes, 0, `${id}: Play is silent`);
  }
});

test('Affordance and Direct manipulation follow the pointer and the arrow keys, within their bounds', async () => {
  for (const id of ['affordance', 'direct-manipulation']) {
    await show(id);
    const handle = await page.evaluateHandle(() => document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.dg'));
    const offset = () => page.evaluate(() => {
      const d = document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.d');
      return [parseFloat(d.style.getPropertyValue('--dx')) || 0, parseFloat(d.style.getPropertyValue('--dy')) || 0];
    });
    const bounds = await handle.evaluate((h) => h.dataset.b.split(',').map(Number));
    const b = await handle.boundingBox();
    await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2);
    await page.mouse.down();
    await page.mouse.move(b.x + b.width / 2 + 30, b.y + b.height / 2, { steps: 4 });
    await page.mouse.up();
    assert.equal(Math.round((await offset())[0]), 30, `${id}: a 30 px drag at full size moves it 30 units`);
    const c = await handle.boundingBox();
    await page.mouse.move(c.x + c.width / 2, c.y + c.height / 2);
    await page.mouse.down();
    await page.mouse.move(c.x + c.width / 2 + 900, c.y + c.height / 2, { steps: 4 });
    await page.mouse.up();
    assert.equal((await offset())[0], bounds[1], `${id}: it stops at its edge`);
    // Straight after the drag, with no focus set by the check: the press that grabbed the handle gave it focus.
    await page.keyboard.press('ArrowLeft');
    assert.equal((await offset())[0], bounds[1] - 12, `${id}: the left arrow moves it back`);
  }
});

test('with Reduce Motion on, Play lands on the end at once and a line says so', async () => {
  const line = 'Reduce motion is on, so this example jumps to its end.';
  // The end pose is where Easing's mover lands with motion allowed, once its 0.9 s move has finished.
  let host = await show('easing');
  assert.equal(await page.$eval('#stage [data-ex-rm]', (p) => p.hidden), true, 'the line is hidden while motion is allowed');
  const rest = await shot(host);
  await press('[data-ex-play]');
  await wait(1500);
  const end = await shot(host);
  assert.ok(await differ(end, rest), 'the end pose is not the rest pose');
  await page.emulateMediaFeatures([{ name: 'prefers-reduced-motion', value: 'reduce' }]);
  try {
    host = await show('easing');
    assert.equal(await page.$eval('#stage [data-ex-rm]', (p) => (p.hidden ? '' : p.textContent)), line);
    await press('[data-ex-play]');
    // Two animation frames: the press is styled in the first and painted by the second.
    await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
    assert.ok(!(await differ(await shot(host), end)), 'the first frame after Play is already the end pose');
    // Repeating keyframes, such as Loop's three beats and Squash and stretch's two, must not run at all.
    for (const id of with_('p')) {
      await show(id);
      const running = await page.evaluate(() => {
        document.querySelector('#stage [data-ex-play]').click();
        return document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.d').getAnimations({ subtree: true })
          .filter((a) => a.playState === 'running').map((a) => a.animationName || a.transitionProperty);
      });
      assert.deepEqual(running, [], `${id}: nothing runs after Play`);
    }
  } finally {
    await page.emulateMediaFeatures([{ name: 'prefers-reduced-motion', value: 'no-preference' }]);
  }
});

test('the five Great Wave examples show the bundled picture', async () => {
  const wave = ['visual-weight', 'framing', 'crop', 'color-grade', 'aspect-ratio'];
  for (const id of wave) {
    await show(id);
    const url = await page.evaluate(() => getComputedStyle(document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.wv')).backgroundImage);
    assert.match(url, /\/ui\/guide\/great-wave\.jpg"\)$/, id);
  }
  const loaded = await page.evaluate(() => performance.getEntriesByType('resource').filter((e) => e.name.endsWith('/great-wave.jpg')).map((e) => e.responseStatus));
  assert.ok(loaded.length > 0 && loaded.every((s) => s === 200), 'the picture loads from the app');
});

test('the framed example shows its whole drawing inside the frame', async () => {
  const host = await show('kerning');
  const [inner, drawn] = await host.evaluate((h) => [h.clientHeight, h.shadowRoot.querySelector('.d').getBoundingClientRect().height]);
  assert.ok(drawn <= inner + 0.01, `the 9:5 drawing (${drawn} px) fits the frame's inside (${inner} px)`);
});

test('a tile draws the same example scaled to its width', async () => {
  const sizes = await page.evaluate(async () => {
    const stage = document.getElementById('stage');
    stage.innerHTML = `<div style="width:176px">${TasteExamples.tile('kerning')}</div><div style="width:600px">${TasteExamples.tile('kerning')}</div>`;
    TasteExamples.fit(stage);
    await new Promise(requestAnimationFrame);
    return [...stage.querySelectorAll('[data-ex]')].map((h) => {
      const d = h.shadowRoot.querySelector('.d').getBoundingClientRect(), r = h.getBoundingClientRect();
      return [Math.round(r.width), Math.round(r.height), Math.round(d.width), Math.round(d.height), h.inert];
    });
  });
  assert.deepEqual(sizes, [[176, 98, 176, 98, true], [600, 333, 600, 333, true]]);
});

test('choosing another version puts a played example back at rest', async () => {
  const host = await show('easing');
  await press('[data-ex-o="2"]');
  const rest = await shot(host);
  await press('[data-ex-o="1"]');
  await press('[data-ex-play]');
  await wait(1500);
  await press('[data-ex-o="2"]');
  // Photographed straight after the press: Easing's move takes 0.9 s, so a return that moved would show mid-way.
  assert.ok(!(await differ(await shot(host), rest)), 'Ease in and out is at rest at once');
});

test('Must finish first keeps its panel moving when pressed again midway', async () => {
  await show('interruptible-animation');
  await press('[data-ex-o="0"]');
  await press('[data-ex-play]');
  await wait(300);
  await press('[data-ex-play]');
  const running = await (await drawing()).evaluate((d) => d.getAnimations({ subtree: true }).map((a) => [a.animationName, a.playState]));
  assert.deepEqual(running, [['ia-o', 'running']], 'the opening animation carries on');
  await wait(1200);
  assert.equal(await (await drawing()).evaluate((d) => new DOMMatrix(getComputedStyle(d.querySelector('.pn')).transform).m41), 0, 'the panel finishes open');
});

test('Undo takes focus from Delete, and Delete gets it back', async () => {
  await show('undo');
  const focused = () => page.evaluate(() => document.querySelector('#stage [data-ex]').shadowRoot.activeElement?.textContent ?? '');
  await (await drawing()).evaluate((d) => d.querySelector('[data-on]').focus());
  await page.keyboard.press('Enter');
  assert.equal(await focused(), 'Undo');
  assert.equal(await (await drawing()).evaluate((d) => d.querySelector('.rw').inert), true, 'the deleted row cannot be reached while it fades');
  await page.keyboard.press('Enter');
  assert.equal(await focused(), 'Delete');
  assert.equal(await (await drawing()).evaluate((d) => d.querySelector('.rw').inert), false);
});

test('Whole print shows the whole Great Wave once, with the panel either side', async () => {
  const host = await show('framing');
  await press('[data-ex-o="1"]');
  await wait(700);
  const columns = await page.evaluate(`(async () => { ${far} const p = await ${pixels(await shot(host))}, w = 362;
    // The photograph includes the 1 px frame, so the drawing's x and y are one pixel in.
    const inkedAt = (x) => { let n = 0; for (let y = 3; y < 199; y++) if (far(p, (y * w + x + 1) * 4, 255, 250, 240)) n++; return n; };
    return [inkedAt(20), inkedAt(180), inkedAt(340)]; })()`);
  // 720 x 494 fitted to a 200 px height is 291 px wide, so 34 px of panel shows at each side.
  assert.deepEqual([columns[0], columns[2]], [0, 0], 'no repeat or crop reaches the sides');
  assert.ok(columns[1] > 150, 'the print fills the middle from top to bottom');
});

test('a drag lets go when the drawing loses the pointer', async () => {
  await show('affordance');
  const handle = await page.evaluateHandle(() => document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.dg'));
  const dx = () => page.evaluate(() => parseFloat(document.querySelector('#stage [data-ex]').shadowRoot.querySelector('.d').style.getPropertyValue('--dx')) || 0);
  const b = await handle.boundingBox(), x = b.x + b.width / 2, y = b.y + b.height / 2;
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x + 30, y, { steps: 3 });
  const held = await dx();
  // The page can take the pointer away, as a system gesture does; the drawing must stop following it.
  await handle.evaluate((h) => h.releasePointerCapture(1));
  await page.mouse.move(x + 60, y, { steps: 3 });
  await page.mouse.up();
  assert.equal(await dx(), held, 'moving after the pointer is lost does not drag');
  assert.equal(await (await drawing()).evaluate((d) => d.classList.contains('dr')), false);
});
