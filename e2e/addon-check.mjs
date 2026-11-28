// Checks the Save to Taste add-on in a throwaway profile of a real browser against a running Taste.
//
//   node e2e/addon-check.mjs <chrome|brave|firefox> <public page url> <scratch folder>
//
// Taste must already be running (any library; a disposable one in TASTE_HOME is best). The browser opens with a
// new empty profile inside the scratch folder, without taking over the desktop or using an existing profile.
//
// The copy asks for every site because automation cannot grant activeTab. The check invokes the real save
// handler; the shortcut and toolbar gesture are checked by hand (docs/testing.md).
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import puppeteer from 'puppeteer-core';

const [browserName, pageUrl, scratch] = process.argv.slice(2);
const apps = {
  chrome: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  brave: '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser',
  firefox: '/Applications/Firefox.app/Contents/MacOS/firefox',
};
if (!apps[browserName] || !pageUrl || !scratch) {
  console.error('Usage: node e2e/addon-check.mjs <chrome|brave|firefox> <public page url> <scratch folder>');
  process.exit(2);
}
const TASTE = 'http://127.0.0.1:47811';
const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

async function hello() {
  const res = await fetch(`${TASTE}/v1/hello`).catch(() => null);
  if (!res || !res.ok) throw new Error('Taste is not running on this Mac.');
}

function addonCopy() {
  const dir = path.join(scratch, `addon-${browserName}`);
  fs.rmSync(dir, { recursive: true, force: true });
  execFileSync('sh', [path.join(repo, 'scripts', 'package-addon.sh'), browserName === 'firefox' ? 'firefox' : 'chromium', dir]);
  const manifest = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8'));
  manifest.host_permissions = [...manifest.host_permissions, '<all_urls>'];
  manifest.permissions = [...new Set([...manifest.permissions, 'tabs'])];
  fs.writeFileSync(path.join(dir, 'manifest.json'), JSON.stringify(manifest, null, 2));
  // Firefox’s automation cannot evaluate in the add-on’s background document.
  if (browserName === 'firefox') fs.appendFileSync(path.join(dir, 'background.js'), `
// A page can report that it finished loading more than once; one check makes one save.
const tasteChecked = new Set();
api.tabs.onUpdated.addListener((tabId, info, tab) => {
  if (info.status !== 'complete' || !tab.url || !tab.url.endsWith('#taste-check') || tasteChecked.has(tabId)) return;
  tasteChecked.add(tabId);
  saveTab(tab);
});
`);
  return dir;
}

// Reads Taste's library through the add-on's own door: a save session's answers are the evidence.
async function findSave(url, since) {
  const deadline = Date.now() + 180000;
  while (Date.now() < deadline) {
    const res = await fetch(`${TASTE}/api/list`, { method: 'POST', body: JSON.stringify({ query: '' }) }).catch(() => null);
    if (!res || !res.ok) throw new Error('Taste is not running in check mode (TASTE_DEV=1), so its library cannot be read.');
    const { result } = await res.json();
    const item = result.items.find((i) => i.url === url && i.savedAt >= since);
    if (item) {
      const got = await (await fetch(`${TASTE}/api/get`, { method: 'POST', body: JSON.stringify({ id: item.id }) })).json();
      const r = got.result.reference;
      if (!r.captures.some((c) => c.state === 'pending')) return r;
    }
    await new Promise((ok) => setTimeout(ok, 1000));
  }
  throw new Error('No finished save reached Taste within three minutes.');
}

await hello();
const addon = addonCopy();
const profile = path.join(scratch, `profile-${browserName}`);
fs.rmSync(profile, { recursive: true, force: true });
fs.mkdirSync(profile, { recursive: true });
const since = new Date().toISOString();
const isFirefox = browserName === 'firefox';
const browser = await puppeteer.launch({
  browser: isFirefox ? 'firefox' : 'chrome',
  executablePath: apps[browserName],
  headless: true,
  userDataDir: profile,
  pipe: !isFirefox,
  enableExtensions: isFirefox ? undefined : [addon],
  defaultViewport: null,
  args: isFirefox ? ['--width=1280', '--height=900'] : ['--window-size=1280,900', '--no-first-run', '--no-default-browser-check'],
});
try {
  if (isFirefox) await browser.installExtension(addon);
  const page = await browser.newPage();
  const target = `${pageUrl}#taste-check`;
  await page.goto(target, { waitUntil: 'load', timeout: 60000 });
  if (!isFirefox) {
    const service = await browser.waitForTarget((t) => t.type() === 'service_worker' && t.url().endsWith('/background.js'), { timeout: 5000 });
    const worker = await service.worker();
    const started = await worker.evaluate(async (url) => {
      const tab = (await api.tabs.query({})).find((tab) => tab.url === url);
      return tab ? saveTab(tab) : { ok: false, error: 'The test page is not open.' };
    }, target);
    if (!started.ok) throw new Error(started.error);
  }
  const r = await findSave(target, since);
  const visible = r.captures.find((c) => c.kind === 'visible');
  const whole = r.captures.find((c) => c.kind === 'wholePage');
  const summary = {
    browser: browserName, savedFrom: r.savedFrom, title: r.title, url: r.url,
    visible: visible && { state: visible.state, width: visible.width, height: visible.height, detail: visible.detail },
    wholePage: whole && { state: whole.state, width: whole.width, height: whole.height, detail: whole.detail },
    assets: r.pageAssets ? `${r.pageAssets.state}, ${r.pageAssets.candidates.length} listed` : 'none',
  };
  console.log(JSON.stringify(summary, null, 2));
  const ok = r.savedFrom === browserName && visible && visible.state === 'complete' && whole && ['complete', 'incomplete'].includes(whole.state);
  process.exitCode = ok ? 0 : 1;
} finally {
  await browser.close();
}
