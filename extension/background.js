// Saves the active tab to Taste. The link is sent first so a failed picture never loses it.
/* global tasteProbe, tasteScrollTo, tasteHideFixed, tasteRestore */
if (typeof importScripts === 'function' && typeof tasteProbe === 'undefined') importScripts('probe.js');

const api = typeof browser !== 'undefined' ? browser : chrome;
const TASTE = 'http://127.0.0.1:47811';
// Chrome allows two visible-tab captures per second.
const CAPTURE_GAP_MS = 560;
const MAX_SCREENS = 24;
const MAX_HEIGHT = 16000;

function browserName() {
  const ua = navigator.userAgent;
  if (typeof browser !== 'undefined' && /Firefox\//.test(ua)) return 'firefox';
  if (navigator.brave) return 'brave';
  const brands = ((navigator.userAgentData && navigator.userAgentData.brands) || []).map((b) => b.brand);
  if (brands.includes('Google Chrome')) return 'chrome';
  // Arc reports only the Chromium brand; Taste names it from the browser that is frontmost.
  return 'chromium';
}

async function post(path, body) {
  const res = await fetch(TASTE + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  if (!res.ok) throw new Error(`Taste answered ${res.status}`);
  return res.json();
}

async function run(tabId, func, args = []) {
  const [result] = await api.scripting.executeScript({ target: { tabId }, func, args });
  return result ? result.result : undefined;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function badge(tabId, text, title) {
  try {
    await api.action.setBadgeText({ tabId, text });
    await api.action.setBadgeBackgroundColor({ tabId, color: text === 'OK' ? '#4d6b3c' : '#8c391e' });
    if (title) await api.action.setTitle({ tabId, title });
  } catch (e) { /* the tab may have closed */ }
}

async function saveTab(tab, browserHint) {
  const via = browserHint || browserName();
  const savedAt = new Date().toISOString();
  let probe = null;
  try { probe = await run(tab.id, tasteProbe); } catch (e) { probe = null; }
  let save;
  try {
    save = await post('/v1/saves', {
      url: tab.url, title: (probe && probe.title) || tab.title || '', description: probe ? probe.description : '',
      via, savedAt,
      assets: probe ? { state: probe.assets.length ? 'found' : 'none', candidates: probe.assets } : { state: 'blocked', detail: 'This page did not let the add-on read it.', candidates: [] },
    });
  } catch (e) {
    await badge(tab.id, 'OFF', 'Taste is not open. Open Taste, then press Control-Shift-S again.');
    return { ok: false, error: String(e) };
  }
  await badge(tab.id, '…', 'Saving to Taste');
  const { id, session } = save;
  let visibleOk = false;
  try {
    const shot = await api.tabs.captureVisibleTab(tab.windowId, { format: 'png' });
    await post(`/v1/saves/${id}/visible`, { session, dataUrl: shot, scrollY: probe ? probe.scrollY : 0 });
    visibleOk = true;
  } catch (e) {
    await post(`/v1/saves/${id}/visible`, { session, error: String(e && e.message || e) }).catch(() => {});
  }
  if (!probe) {
    await post(`/v1/saves/${id}/finish`, { session, error: 'The page could not be scrolled by the add-on, so no whole-page picture was taken.' }).catch(() => {});
    await badge(tab.id, visibleOk ? 'OK' : '!', visibleOk ? 'Saved to Taste: link and visible screen' : 'Saved the link only');
    return { ok: true, id, wholePage: false };
  }
  let failed = 0, screens = 0, pageHeight = probe.pageHeight, y = 0;
  const step = probe.viewportHeight;
  try {
    while (y < Math.min(pageHeight, MAX_HEIGHT) && screens < MAX_SCREENS) {
      const at = await run(tab.id, tasteScrollTo, [y]);
      if (screens === 1) await run(tab.id, tasteHideFixed);
      pageHeight = Math.max(pageHeight, at.pageHeight);
      await sleep(CAPTURE_GAP_MS);
      try {
        const shot = await api.tabs.captureVisibleTab(tab.windowId, { format: 'png' });
        await post(`/v1/saves/${id}/slice`, { session, y: at.y, dataUrl: shot });
      } catch (e) { failed++; }
      screens++;
      if (at.y + at.viewportHeight >= at.pageHeight) break;
      y = at.y + step;
    }
  } finally {
    await run(tab.id, tasteRestore, [probe.scrollY]).catch(() => {});
  }
  const done = await post(`/v1/saves/${id}/finish`, { session, cssWidth: probe.viewportWidth, pageHeight, failedSlices: failed });
  await badge(tab.id, done.state === 'complete' ? 'OK' : '!', `Saved to Taste: ${done.summary || done.state}`);
  return { ok: true, id, wholePage: done.state };
}

async function saveActive() {
  const [tab] = await api.tabs.query({ active: true, currentWindow: true });
  if (tab) return saveTab(tab);
  return { ok: false, error: 'No active tab' };
}

api.commands.onCommand.addListener((command) => { if (command === 'save-page') saveActive(); });
api.action.onClicked.addListener((tab) => { saveTab(tab); });
