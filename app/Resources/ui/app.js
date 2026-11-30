'use strict';
// Taste's interface. Every change goes through call(); the Mac side owns the library files.

const app = document.getElementById('app');
const announcer = document.getElementById('announcer');
const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)');
const inWindow = location.protocol === 'taste:';
const MARK = '<path d="M13 24c30-37 72-21 84 13 11 37 47 40 61 11M11 43c18 33 51 37 76 12 20-21 47-26 66-4M9 62c38-20 51 1 75 11 23 11 53 2 72-13" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="63" cy="36" r="7" fill="currentColor"/>';

async function call(method, params = {}) {
  if (inWindow) return window.webkit.messageHandlers.taste.postMessage({ method, params });
  const res = await fetch('/api/' + method, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(params) });
  const body = await res.json();
  if (!res.ok) throw new Error(body.error || 'Taste could not do that.');
  return body.result;
}

const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
const fileUrl = (u) => (u && !inWindow ? u.replace('taste://app/', '/') : u);
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const say = (s) => { announcer.textContent = s; };
const check = (b) => (b ? ' checked' : '');
const mark = (cls = 'art') => `<svg class="${cls}" viewBox="0 0 168 85" aria-hidden="true">${MARK}</svg>`;
const fmtDate = (iso) => { try { return new Date(iso).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }); } catch (e) { return ''; } };
const fmtTime = (iso) => { try { return new Date(iso).toLocaleString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' }); } catch (e) { return ''; } };
const host = (u) => { try { return new URL(u).hostname.replace(/^www\./, ''); } catch (e) { return u; } };

function toast(text) {
  const t = document.createElement('div');
  t.className = 'toast'; t.textContent = text; t.setAttribute('role', 'status');
  document.body.append(t);
  setTimeout(() => t.remove(), 2600);
}

// ---------- state ----------
const state = {
  page: 'library', id: '', route: [], query: '', filter: { kind: new Set(), trait: new Set(), label: new Set() }, picked: new Set(), tab: 'visible', session: '',
  list: { items: [], total: 0, pills: [], tie: false }, ref: null, saveResult: null, libraryScroll: 0,
  assetPicks: new Set(), assetResult: null, share: null, prepared: null, suggestAsk: '', suggestions: null, suggestPicks: new Set(),
  markRect: null, settings: null, lastOpened: '',
};

function chrome(path, right = '') {
  const logo = `<button type="button" class="library-mark" data-do="home" aria-label="Go to library">${mark('glyph')}</button>`;
  const back = state.route.length ? '<button class="btn" data-do="back" id="back">Back</button>' : '';
  const inGuide = state.page === 'guide' || state.page === 'word';
  const nav = `<nav class="topnav" aria-label="Taste"><button type="button" class="navbtn" data-do="home" id="nav-library"${inGuide ? '' : ' aria-current="page"'}>Library</button><button type="button" class="navbtn" data-do="guide" id="nav-guide"${inGuide ? ' aria-current="page"' : ''}>Guide</button></nav>`;
  return `<header class="chrome"><div class="path">${logo}${back}<span>${path}</span></div><div class="row">${right}${nav}</div></header>`;
}
function lead(eyebrow, title, text, art = true) {
  return `<div class="lead"><div><div class="eyebrow">${esc(eyebrow)}</div><h1 tabindex="-1">${esc(title)}</h1>${text ? `<p>${text}</p>` : ''}</div>${art ? mark() : ''}</div>`;
}

function go(page) {
  if (state.page === 'library') state.libraryScroll = scrollY;
  state.route.push({ page: state.page, id: state.id, tab: state.tab, focus: document.activeElement?.id });
  state.page = page;
  return render({ focusLead: true });
}
async function home() {
  if (state.page === 'library') { focusLibrary(); return; }
  state.route = [];
  state.page = 'library';
  state.id = '';
  await render({});
  window.scrollTo(0, state.libraryScroll);
  focusLibrary();
}
function focusLibrary() { (document.getElementById('q') ?? document.getElementById('manual-paste'))?.focus({ preventScroll: true }); }
function startSave() {
  if (state.page !== 'new') return go('new');
}
async function back() {
  const prev = state.route.pop();
  if (!prev) return state.page === 'library' ? undefined : home();
  state.page = prev.page; state.id = prev.id; state.tab = prev.tab;
  if (prev.word !== undefined) guide.word = prev.word;
  await render({});
  if (state.page === 'library' && prev.scroll === undefined) window.scrollTo(0, state.libraryScroll);
  if (prev.scroll !== undefined) window.scrollTo(0, prev.scroll);
  const el = prev.focus && document.getElementById(prev.focus);
  if (el) {
    el.focus({ preventScroll: prev.scroll !== undefined });
    const r = el.getBoundingClientRect();
    if (r.bottom < 0 || r.top > innerHeight) el.scrollIntoView({ block: 'center' });
  } else if (state.page === 'library') focusLibrary();
}

// ---------- library ----------
let latestList;
function loadList() {
  const f = state.filter;
  const pending = call('list', { query: state.query, filter: { kind: [...f.kind], trait: [...f.trait], label: [...f.label] } });
  const settled = pending.then(list => {
    // Capture updates can overtake a save's list request. Wait for the winning refresh before drawing feedback.
    if (settled === latestList) state.list = list;
    else return latestList;
  });
  latestList = settled;
  return settled;
}

const PLAY_MARK = '<svg viewBox="0 0 16 16" aria-hidden="true"><path class="play" d="M5 3.5v9l7.5-4.5z"/><path class="pause" d="M4.5 3.5h2.5v9H4.5zM9 3.5h2.5v9H9z"/></svg>';
const playToggle = (i) => `<button class="live-toggle" data-live-toggle aria-pressed="false" aria-label="Play ${esc(i.title)}">${PLAY_MARK}</button>`;

// A card shows the thing itself: a clip or moving picture plays, a font sets its own name, a page draws.
function thumb(i) {
  const p = i.preview || { kind: 'none' };
  const src = p.src ? esc(fileUrl(p.src)) : '';
  switch (p.kind) {
    case 'clip':
      return `<div class="thumb live" data-live="clip" data-key="${src}"><video data-src="${src}" muted loop playsinline preload="none" aria-hidden="true" tabindex="-1"></video>${playToggle(i)}</div>`;
    case 'animated':
      return `<div class="thumb contain live" data-live="animated" data-key="${src}"><canvas aria-hidden="true"></canvas><img data-src="${src}" alt="" draggable="false" data-thumb="${i.id}">${playToggle(i)}</div>`;
    case 'page':
      return `<div class="thumb live page" data-live="page" data-key="${src}"><iframe data-src="${src}" sandbox="" tabindex="-1" aria-hidden="true" title=""></iframe>${playToggle(i)}</div>`;
    case 'specimen':
      return `<div class="thumb type-font"><style>@font-face{font-family:"f-${i.id}";src:url("${src}")}</style><span style="font-family:'f-${i.id}'"><span class="family">${esc(p.family)}</span><span class="glyphs">Aa Bb Cc 0123</span></span></div>`;
    case 'excerpt':
      return `<div class="thumb excerpt"><pre aria-hidden="true">${esc(p.text)}</pre></div>`;
    case 'picture':
      return `<div class="thumb${i.kind === 'asset' || i.kind === 'image' ? ' contain' : ''}"><img src="${src}" alt="" loading="lazy" draggable="false" data-thumb="${i.id}"></div>`;
  }
  const text = { repository: i.title, skill: 'Source + version', name: i.title, file: 'File' }[i.kind] || i.title;
  return `<div class="thumb type-text">${esc(text)}</div>`;
}

// ---------- live cards ----------
// Only cards on screen play, so a full library stays smooth. Under Reduce Motion a card holds a still
// until its own play control is pressed.
const live = {
  near: new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) liveLoad(e.target); }), { rootMargin: '300px 0px' }),
  seen: new IntersectionObserver((es) => es.forEach((e) => { e.target.dataset.seen = e.isIntersecting ? '1' : ''; liveSync(e.target); }), { threshold: 0.35 }),
};

function liveLoad(el) {
  if (el.dataset.loaded) return;
  el.dataset.loaded = '1';
  if (el.dataset.live === 'clip') {
    const v = el.querySelector('video');
    v.src = v.dataset.src; v.preload = 'auto';
  } else if (el.dataset.live === 'animated') {
    // The first frame is drawn once, so a paused picture is a true still and not a blank.
    const img = el.querySelector('img'), canvas = el.querySelector('canvas');
    img.onload = () => {
      if (!el.dataset.still) {
        canvas.width = img.naturalWidth || 300; canvas.height = img.naturalHeight || 150;
        canvas.getContext('2d').drawImage(img, 0, 0, canvas.width, canvas.height);
        el.dataset.still = '1';
      }
      liveSync(el);
    };
    img.src = img.dataset.src;
    return;
  }
  liveSync(el);
}

function livePlaying(el) {
  return el.dataset.seen === '1' && !document.hidden && (!reduceMotion.matches || el.dataset.userPlay === '1');
}

function liveSync(el) {
  if (!el.dataset.loaded) return;
  const play = livePlaying(el);
  el.classList.toggle('playing', play);
  const t = el.querySelector('[data-live-toggle]');
  if (t) { t.setAttribute('aria-pressed', String(el.dataset.userPlay === '1')); t.setAttribute('aria-label', `${el.dataset.userPlay === '1' ? 'Pause' : 'Play'} ${t.getAttribute('aria-label').replace(/^(Play|Pause) /, '')}`); }
  if (el.dataset.live === 'clip') {
    const v = el.querySelector('video');
    if (play) { const p = v.play(); if (p) p.catch(() => {}); } else v.pause();
  } else if (el.dataset.live === 'animated') {
    const img = el.querySelector('img');
    // A GIF cannot be paused, so a paused picture drops its source and shows the drawn first frame.
    if (play && !img.getAttribute('src')) img.src = img.dataset.src;
    if (!play && el.dataset.still && img.getAttribute('src')) img.removeAttribute('src');
  } else if (el.dataset.live === 'page') {
    // A page's own CSS motion cannot be paused from outside its sandbox, so a paused page is reloaded held still.
    const f = el.querySelector('iframe');
    const want = play ? f.dataset.src : `${f.dataset.src}?still`;
    if (f.getAttribute('src') !== want) f.src = want;
  }
}

function liveWatch(root) {
  for (const el of root.querySelectorAll('.thumb[data-live]')) { live.near.observe(el); live.seen.observe(el); }
}
function liveSyncAll() {
  document.documentElement.classList.toggle('calm', reduceMotion.matches);
  document.querySelectorAll('.thumb[data-live]').forEach(liveSync);
}
document.addEventListener('visibilitychange', liveSyncAll);
reduceMotion.addEventListener('change', liveSyncAll);
liveSyncAll();

function tile(i) {
  const why = state.query && i.reasons && i.reasons.length ? `<p class="why">Matched ${esc(i.reasons.join('; '))}</p>` : '';
  return `<article class="card${state.picked.has(i.id) ? ' selected' : ''}" data-ref="${i.id}">${thumb(i)}<div class="cardline"><input type="checkbox" aria-label="Choose ${esc(i.title)} to share" data-pick="${i.id}"${check(state.picked.has(i.id))}><div><button class="open" id="open-${i.id}" data-open="${i.id}">${esc(i.title)}</button><p class="description">${esc(i.kindLabel)} · ${esc(i.status)}${i.crewFind ? ' · Crew find' : ''}</p>${why}</div></div></article>`;
}

function saveButtons() {
  return '<button class="btn primary" type="button" data-do="paste" id="manual-paste" aria-keyshortcuts="Meta+V">Paste <kbd aria-hidden="true">⌘V</kbd></button><button class="btn" type="button" data-do="choose" id="manual-choose">Choose files</button>';
}

function emptyLibrary() {
  return `<section class="empty" id="drop-zone">${mark('first-mark')}<h1 tabindex="-1">Save your first reference</h1><p>Paste links, code or text. Drop screenshots, GIFs or other files anywhere in this window.</p><div class="row">${saveButtons()}</div><div id="save-result" hidden></div></section>`;
}

function syncSaveResult() {
  const box = document.getElementById('save-result'), r = state.saveResult;
  if (!box) return;
  if (!r) { box.hidden = true; return; }
  const count = r.saved.length + r.duplicates.length;
  const one = count === 1 && !r.failed.length && !r.unsupported.length ? (r.saved[0] || r.duplicates[0]) : null;
  const visible = new Set(state.list.items.map(i => i.id));
  const hidden = state.query.trim() || filterCount()
    ? new Set([...r.saved, ...r.duplicates].filter(i => !visible.has(i.id)).map(i => i.id)).size
    : 0;
  const lines = one ? [`${r.saved.length ? 'Saved' : 'Already in Taste'}: ${one.title}`] : [
    r.saved.length ? `${r.saved.length} ${r.saved.length === 1 ? 'reference' : 'references'} saved.` : '',
    r.duplicates.length ? `${r.duplicates.length} already in Taste.` : '',
    r.failed.length ? `Could not save ${r.failed.length}: ${r.failed.join(', ')}.` : '',
    r.unsupported.length ? `Taste keeps files, not folders or special items: ${r.unsupported.join(', ')}.` : '',
  ];
  if (hidden) lines.push(one ? 'Not in the current view.' : `${hidden} not in the current view.`);
  const text = lines.filter(Boolean).join(' ');
  const html = `<p class="${r.failed.length || r.unsupported.length ? 'problem' : 'okay'}">${esc(text)}</p><div class="row">${one ? `<button class="linkbtn" id="open-saved" data-open="${esc(one.id)}">Open reference</button>` : ''}${r.retryToken ? '<button class="linkbtn" id="retry-save" data-do="retry-save">Retry failed items</button>' : ''}</div>`;
  if (box.dataset.rendered !== html) { box.innerHTML = html; box.dataset.rendered = html; }
  box.hidden = false;
  return text;
}

// ---------- filter pills ----------
// Kinds widen the list (a website or a font); details and craft labels narrow it. TasteCore's LibraryFilter owns that rule.
const GROUPS = [
  { key: 'kind', name: 'Kind', join: 'or' },
  { key: 'trait', name: 'Has', join: 'and' },
  { key: 'label', name: 'Craft labels', join: 'and' },
];
// When every copy was captured on one day, the day is said once instead of on each pill.
function shortOptions(opts) {
  const days = new Set(opts.map((o) => (o.label.match(/ · captured (.+)$/) || [])[1]).filter(Boolean));
  if (days.size !== 1) return opts;
  return opts.map((o) => ({ ...o, label: o.label.replace(/ · captured .+$/, '').replace(/^Scroll still at /, 'Still at ') }));
}
// A single choice drawn as pills: real radio buttons, so arrow keys move the choice as they always do.
const radioPill = (name, id, value, label, on, extra) => `<label class="pill choice-pill" for="${id}"><input type="radio" class="sr" name="${esc(name)}" id="${id}" value="${esc(value)}"${extra}${check(on)}><span>${esc(label)}</span></label>`;
const pillId = (p) => `pill-${p.group}-${p.value.toLowerCase().replace(/[^a-z0-9]+/g, '-')}`;
const pillOn = (p) => state.filter[p.group].has(p.value);
const filterCount = () => GROUPS.reduce((n, g) => n + state.filter[g.key].size, 0);
const PILL_MARK = '<svg class="pill-mark" viewBox="0 0 12 12" aria-hidden="true"><path class="plus" d="M6 2v8M2 6h8"/><path class="cross" d="M3 3l6 6M9 3l-6 6"/></svg>';

function pill(p) {
  const on = pillOn(p);
  return `<button type="button" class="pill" id="${pillId(p)}" data-pill="${esc(p.group)}" data-value="${esc(p.value)}" aria-pressed="${on}" aria-label="${esc(p.label)}, ${p.count}">${PILL_MARK}<span>${esc(p.label)}</span><span class="count" aria-hidden="true">${p.count}</span></button>`;
}

function filtersMarkup() {
  const groups = GROUPS.map((g) => {
    const pills = state.list.pills.filter((p) => p.group === g.key);
    if (!pills.length) return '';
    return `<div class="pillgroup" role="group" aria-labelledby="pg-${g.key}"><span class="pg" id="pg-${g.key}">${g.name}</span><div class="pills">${pills.map(pill).join('')}</div></div>`;
  }).join('');
  return `<div class="filters" id="filters" role="group" aria-label="Filter the library">${groups}</div><div class="filterline" id="filterline"></div>`;
}

const KIND_PLURAL = { website: 'websites', image: 'images', video: 'local clips', videoLink: 'video links', font: 'fonts', html: 'HTML pages', code: 'code files', text: 'pasted text', repository: 'GitHub repositories', skill: 'skills', name: 'name-only saves', file: 'files', asset: 'page assets' };
const TRAIT_PHRASE = { crewFind: 'a crew find credit', note: 'a note', markedPart: 'a marked part', keptAssets: 'kept assets' };
function filterSentence() {
  const f = state.filter, parts = [];
  if (f.kind.size) parts.push([...f.kind].map((v) => KIND_PLURAL[v] || v).join(' or '));
  if (f.trait.size) parts.push(`with ${[...f.trait].map((v) => TRAIT_PHRASE[v] || v).join(' and ')}`);
  if (f.label.size) parts.push(`labelled ${[...f.label].join(' and ')}`);
  return parts.join(' · ');
}

function syncFilters() {
  const box = document.getElementById('filters');
  if (!box) return;
  const want = state.list.pills.map((p) => `${p.group}:${p.value}:${p.count}`).join('|');
  if (box.dataset.sig !== want) {
    const focus = document.activeElement && document.activeElement.id;
    box.outerHTML = filtersMarkup().replace('<div class="filterline" id="filterline"></div>', '');
    document.getElementById('filters').dataset.sig = want;
    const el = focus && document.getElementById(focus);
    if (el) el.focus();
  }
  for (const b of document.querySelectorAll('#filters .pill')) b.setAttribute('aria-pressed', String(state.filter[b.dataset.pill].has(b.dataset.value)));
  const n = filterCount();
  const line = document.getElementById('filterline');
  line.innerHTML = n ? `<span class="meta">Showing ${esc(filterSentence())}</span><button type="button" class="linkbtn" data-do="clear-filters" id="clear-filters">Clear all ${n}</button>` : '';
  line.classList.toggle('on', n > 0);
}

async function togglePill(b) {
  const set = state.filter[b.dataset.pill];
  const on = !set.has(b.dataset.value);
  on ? set.add(b.dataset.value) : set.delete(b.dataset.value);
  b.setAttribute('aria-pressed', String(on));
  await loadList();
  syncLibrary();
  say(`${b.querySelector('span').textContent} ${on ? 'on' : 'off'}. ${state.list.items.length} shown.`);
}

async function clearFilters() {
  for (const g of GROUPS) state.filter[g.key].clear();
  await loadList();
  syncLibrary();
  const first = document.querySelector('#filters .pill');
  if (first) first.focus();
  say(`Filters cleared. ${state.list.items.length} shown.`);
}

// ---------- listing motion ----------
// When pills or search change the list, cards that stay travel to their new place, new ones arrive and
// leaving ones fade where they stood, so the person sees what the filter kept. Transform and opacity only.
const EASE = 'cubic-bezier(.2,.8,.2,1)', EASE_ENTER = 'cubic-bezier(.22,1,.36,1)', EASE_TRAVEL = 'cubic-bezier(.65,0,.35,1)';
// Positions are kept relative to the listing's lasting wrapper, so a page that shortens and scrolls back
// does not read as cards moving.
function snapshotCards() {
  const out = new Map();
  const wrap = document.getElementById('listing-wrap');
  if (!wrap) return out;
  const w = wrap.getBoundingClientRect();
  for (const c of wrap.querySelectorAll('.card[data-ref]:not([aria-hidden])')) {
    const r = c.getBoundingClientRect();
    out.set(c.dataset.ref, { x: r.left - w.left, y: r.top - w.top, width: r.width, height: r.height, node: c });
  }
  return out;
}
function playListing(before, wrap) {
  if (!before.size || reduceMotion.matches || !wrap) return;
  const w = wrap.getBoundingClientRect();
  const now = new Set();
  let entering = 0;
  for (const c of wrap.querySelectorAll('.card[data-ref]')) {
    now.add(c.dataset.ref);
    const old = before.get(c.dataset.ref);
    const r = c.getBoundingClientRect();
    if (old) {
      const dx = old.x - (r.left - w.left), dy = old.y - (r.top - w.top);
      if (Math.abs(dx) > 1 || Math.abs(dy) > 1) c.animate([{ transform: `translate(${dx}px,${dy}px)` }, { transform: 'none' }], { duration: 240, easing: EASE_TRAVEL });
    } else {
      const delay = Math.min(entering++, 8) * 24;
      c.animate([{ opacity: 0, transform: 'translateY(8px) scale(.985)' }, { opacity: 1, transform: 'none' }], { duration: 220, delay, easing: EASE_ENTER, fill: 'backwards' });
    }
  }
  for (const [id, old] of before) {
    if (now.has(id)) continue;
    const ghost = old.node;
    Object.assign(ghost.style, { position: 'absolute', left: `${old.x}px`, top: `${old.y}px`, width: `${old.width}px`, height: `${old.height}px`, margin: 0, pointerEvents: 'none', zIndex: 0 });
    ghost.setAttribute('aria-hidden', 'true');
    ghost.querySelectorAll('button,input').forEach((x) => { x.tabIndex = -1; });
    wrap.append(ghost);
    const a = ghost.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.97)' }], { duration: 160, easing: EASE, fill: 'forwards' });
    a.onfinish = a.oncancel = () => ghost.remove();
  }
}

function results() {
  const box = document.getElementById('results');
  if (!box) return;
  const { items, total, tie } = state.list;
  if (!total) return;
  if (!box.dataset.built) {
    box.innerHTML = `${filtersMarkup()}<div id="summary"></div><div id="listing-wrap"></div>`;
    box.dataset.built = '1';
  }
  syncFilters();
  const picked = state.picked.size;
  const filtered = filterCount() > 0;
  document.getElementById('summary').innerHTML = `<div class="row spread"><strong>${filtered || state.query ? 'Matching references' : 'All references'}</strong><span class="meta" aria-live="off">${items.length} of ${total} shown${state.query ? ' · Best match first' : ' · Recent first'}</span></div>
  ${picked ? `<div class="statusbar notice${state.pickedShown ? '' : ' rise'}"><strong>${picked} chosen</strong><span class="meta">Only chosen references can be shared.</span><button class="btn" data-do="clear-picks">Clear</button><button class="btn primary" data-do="share-picked" id="share-picked">Share ${picked}</button></div>` : ''}
  ${tie ? '<p class="result-tie" role="status">More than one reference fits equally well. Check the evidence before choosing.</p>' : ''}`;
  state.pickedShown = picked > 0;
  const before = snapshotCards();
  const wrap = document.getElementById('listing-wrap');
  const none = filtered && !state.query ? '<p class="notice">No reference has every pill that is on. Turn one off, or clear all.</p>'
    : `<p class="notice">Nothing matches “${esc(state.query)}”${filtered ? ' with these pills' : ''}. Try a word you would use to describe it, or a part of its link.</p>`;
  // A card that stays keeps its playing preview, so a filter change or a capture update does not restart it.
  const kept = new Map([...wrap.querySelectorAll('.card[data-ref] .thumb[data-live]')].map((t) => [`${t.closest('.card').dataset.ref}|${t.dataset.key}`, t]));
  wrap.innerHTML = items.length ? `<div class="listing" id="listing">${items.map(tile).join('')}</div>` : none;
  for (const t of wrap.querySelectorAll('.thumb[data-live]')) {
    const old = kept.get(`${t.closest('.card').dataset.ref}|${t.dataset.key}`);
    if (old) { live.near.unobserve(old); live.seen.unobserve(old); t.replaceWith(old); }
  }
  liveWatch(wrap);
  playListing(before, wrap);
}

function library() {
  const head = chrome('Library', '<span class="meta">On this Mac</span>');
  if (!state.list.total) return head + emptyLibrary();
  return head + `<div class="content library-content"><h1 class="sr" tabindex="-1">Library</h1>
  <div class="bar library-bar"><label class="sr" for="q">Search your references</label><input type="search" id="q" placeholder="Search your references" value="${esc(state.query)}" autocomplete="off">${saveButtons()}<button class="btn" data-do="suggest" id="suggest-entry">Suggest for a task</button></div>
  <div id="save-result" hidden></div><div id="results"></div></div>`;
}

function syncLibrary() {
  if (state.page !== 'library') return;
  const focus = document.activeElement?.id;
  const y = scrollY;
  if (Boolean(document.getElementById('results')) !== Boolean(state.list.total)) app.innerHTML = library();
  syncSaveResult();
  results();
  if (focus && document.activeElement === document.body) document.getElementById(focus)?.focus({ preventScroll: true });
  document.getElementById('skip-library').hidden = !state.list.total;
  window.scrollTo(0, y);
}

// ---------- detail ----------
function captureSessions(r) {
  const s = new Map();
  for (const c of r.captures) if (c.kind !== 'motion') s.set(c.session, s.get(c.session) || c.takenAt);
  return [...s.entries()].sort((a, b) => (a[1] < b[1] ? 1 : -1));
}

function evidenceTabs(r, caps) {
  const whole = caps.find((c) => c.kind === 'wholePage');
  const stills = caps.filter((c) => c.kind === 'scrollStill');
  const tabs = [['visible', 'Visible screen'], ['whole', whole && whole.state === 'incomplete' ? 'Whole page · incomplete' : whole && whole.state === 'failed' ? 'Whole page · failed' : 'Whole page']];
  if (stills.length) tabs.push(['stills', `Scroll stills · ${stills.length}`]);
  tabs.push(['motion', 'Motion']);
  return `<div class="tabs" role="group" aria-label="Capture evidence">${tabs.map(([k, l]) => `<button class="btn tab" id="tab-${k}" aria-pressed="${state.tab === k}" data-tab="${k}">${esc(l)}</button>`).join('')}</div>`;
}

function websiteStage(d, r) {
  const sessions = captureSessions(r);
  const session = state.session && sessions.some(([s]) => s === state.session) ? state.session : (sessions[0] || [''])[0];
  const caps = r.captures.filter((c) => c.session === session);
  const base = fileUrl(d.fileBase);
  const visible = caps.find((c) => c.kind === 'visible');
  const whole = caps.find((c) => c.kind === 'wholePage');
  const stills = caps.filter((c) => c.kind === 'scrollStill').sort((a, b) => a.scrollY - b.scrollY);
  const pending = caps.some((c) => c.state === 'pending');
  let stage = '', note = '';
  if (state.tab === 'motion') {
    stage = '<div class="stage text"><h3>No recording saved</h3><p>A still shows a state, not timing. Taste does not record motion yet.</p></div>';
  } else if (state.tab === 'stills') {
    stage = `<div class="stage"><div class="stills">${stills.map((c) => `<figure><img src="${base}${esc(c.file)}" alt="${esc(r.title)} scrolled to ${c.scrollY} px" loading="lazy"><figcaption class="meta">At ${c.scrollY.toLocaleString('en-US')} px</figcaption></figure>`).join('')}</div></div>`;
    note = '<p class="meta">Captured while scrolling. Each still shows that position, not the timing between them.</p>';
  } else {
    const c = state.tab === 'whole' ? whole : visible;
    if (c && c.file) {
      const crop = state.tab === 'visible' && r.part && r.part.captureId === c.id
        ? `<span class="crop" style="left:${r.part.x * 100}%;top:${r.part.y * 100}%;width:${r.part.width * 100}%;height:${r.part.height * 100}%" aria-label="Marked part: ${esc(r.part.label)}"></span>` : '';
      stage = `<div class="stage${state.tab === 'whole' ? ' long' : ''}" data-stage tabindex="${state.tab === 'whole' ? 0 : -1}" aria-label="${esc(r.title)} ${state.tab === 'whole' ? 'whole page' : 'visible screen'}"><div style="position:relative">${`<img src="${base}${esc(c.file)}" alt="${esc(r.title)}, ${state.tab === 'whole' ? 'whole page' : 'first screen'} captured ${fmtDate(c.takenAt)}" data-stage-img>`}${crop}</div></div>`;
    } else if (pending) {
      stage = '<div class="stage text"><h3>Picture pending</h3><p>The link is saved. Taste is taking the pictures now.</p></div>';
    } else {
      stage = `<div class="stage text"><h3>No picture</h3><p>${esc((c && c.detail) || 'This capture did not produce a picture. The link is kept.')}</p></div>`;
    }
    if (state.tab === 'whole' && whole) {
      if (whole.state === 'incomplete') note = `<p><strong>Incomplete.</strong> ${esc(whole.detail || '')}. Content below that point is not in this picture.</p>`;
      else if (whole.state === 'complete') note = `<p class="meta">Whole page, ${(whole.height || 0).toLocaleString('en-US')} px tall, checked to the bottom of the page.</p>`;
      else if (whole.state === 'failed') note = `<p>${esc(whole.detail || 'No whole-page picture.')}</p>`;
    }
  }
  const viaName = { arc: 'Arc', chrome: 'Chrome', brave: 'Brave', firefox: 'Firefox', taste: 'Taste', chromium: 'a Chromium browser' };
  const sessionSelect = sessions.length > 1 ? `<fieldset class="choices"><legend class="pg">Capture</legend><div class="pills">${sessions.map(([s, t], i) => radioPill('session', `session-${i}`, s, `${fmtTime(t)}${i === 0 ? ' · Latest' : ''}`, s === session, '')).join('')}</div></fieldset>`
    : (sessions.length ? `<span class="meta">Captured ${fmtTime(sessions[0][1])}${caps[0] ? ` by ${viaName[caps[0].via] || caps[0].via}` : ''}</span>` : '');
  const assets = r.pageAssets;
  const kept = d.children.length;
  let info = `<div class="row spread">${sessionSelect}<button class="btn" data-do="capture-again" id="capture-again">Capture again</button></div>`;
  if (visible && visible.file) info += `<div class="row"><button class="btn" data-do="mark" id="mark-part">${r.part ? 'Edit marked part' : 'Mark a part'}</button><span class="meta">${r.part ? esc(r.part.label) : 'Keep the bounds of one detail with the reference.'}</span></div>`;
  if (assets) info += `<div class="row spread"><button class="btn" id="review-assets" data-do="assets">Review page assets</button><span class="meta">${kept} kept from this page</span></div>`;
  return { stage: `${evidenceTabs(r, caps)}${stage}${note}`, info };
}

function stageFor(d) {
  const r = d.reference, base = fileUrl(d.fileBase), o = r.original;
  if (r.kind === 'website' || (r.kind === 'repository' && r.captures.length)) return websiteStage(d, r);
  if (r.kind === 'videoLink') {
    const pic = r.captures.find((c) => c.kind === 'visible' && c.file);
    const t = r.moment ? r.moment.split(':').reduce((a, b) => a * 60 + Number(b), 0) : 0;
    const link = r.url ? (r.url.includes('youtu') || r.url.includes('vimeo') ? r.url : `${r.url.split('#')[0]}#t=${t}`) : '';
    return {
      stage: pic ? `<div class="stage"><img src="${base}${esc(pic.file)}" alt="Picture for ${esc(r.title)}"></div>${pic.detail ? `<p class="meta">${esc(pic.detail)}</p>` : ''}` : '<div class="stage text"><h3>No picture saved</h3><p>The link and moment are kept.</p></div>',
      info: `<div class="row"><label>Moment <input id="moment" size="7" value="${esc(r.moment || '')}" placeholder="1:42"></label><button class="btn" data-do="moment">Set moment</button></div>${link ? `<button class="btn" data-external="${esc(link)}">Open video${r.moment ? ` at ${esc(r.moment)}` : ''}</button>` : ''}`,
    };
  }
  if (!o) {
    if (r.kind === 'skill' && r.skill) {
      const s = r.skill;
      return { stage: `<div class="stage text"><h2>${esc(r.title)}</h2><p>${esc(s.source)}${s.path ? ` / ${esc(s.path)}` : ''}</p></div>`, info: s.commit ? `<p class="meta">Saved version: <code>${esc(s.commit)}</code></p><button class="btn" data-external="${esc(s.pinnedURL)}">Open this exact version</button>` : `<p>The exact version could not be read when saved; <code>${esc(s.ref)}</code> is kept as pasted.</p>` };
    }
    if (r.kind === 'repository') return { stage: `<div class="stage text"><h2>${esc(r.title)}</h2><p>${esc((r.repository && r.repository.description) || 'Picture pending')}</p></div>`, info: '' };
    return { stage: `<div class="stage text"><h2>${esc(r.title)}</h2><p>Kept as typed. No picture or source was guessed.</p></div>`, info: '' };
  }
  const src = `${base}${esc(o.file)}`;
  const type = o.contentType || '';
  let stage;
  if (type.startsWith('image/')) stage = `<div class="stage"><img src="${src}" alt="${esc(r.title)}" style="object-fit:contain"></div>`;
  else if (type.startsWith('video/')) stage = `<div class="stage"><video src="${src}" controls preload="metadata" aria-label="Play ${esc(r.title)}"></video></div>`;
  else if (type.startsWith('font/')) {
    stage = `<div class="stage text"><style>@font-face{font-family:"sample-${r.id}";src:url("${src}")}</style><label for="font-text">Sample text</label><input id="font-text" value="Aa Bb Cc 0123"><p class="specimen" id="specimen" style="font-family:'sample-${r.id}'">Aa Bb Cc 0123</p></div>`;
  } else if (type === 'text/html') stage = `<div class="stage"><iframe sandbox="" src="${src}" title="${esc(r.title)}, shown without scripts or network"></iframe></div><p class="meta">Shown without scripts and without loading anything from the internet.</p>`;
  else if (type.startsWith('text/') || type === 'application/json') stage = `<div class="stage"><pre id="code-view">Loading…</pre></div>`;
  else stage = `<div class="stage text"><h3>${esc(o.name)}</h3><p>${(o.bytes / 1024).toFixed(0)} KB · kept as an ordinary file on this Mac.</p></div>`;
  let info = `<p class="meta">${esc(o.name)} · ${(o.bytes / 1024 / 1024 >= 1 ? (o.bytes / 1048576).toFixed(1) + ' MB' : Math.max(1, Math.round(o.bytes / 1024)) + ' KB')}</p>`;
  if (r.font) info += `<p class="meta">${esc(r.font.family)}${r.font.style ? ' · ' + esc(r.font.style) : ''}. Check the font licence before reusing it.</p>`;
  if (r.parent) info += `<button class="btn" id="asset-parent" data-open="${esc(r.parent)}">Open source reference: ${esc(d.parentTitle || 'page')}</button>`;
  return { stage, info };
}

app.addEventListener('submit', (e) => {
  if (e.target.id !== 'save-name') return;
  e.preventDefault();
  manualAction('saveName', { text: document.getElementById('save-input').value });
});

function detail() {
  const d = state.ref;
  if (!d) return library();
  const r = d.reference;
  const { stage, info } = stageFor(d);
  const labels = r.keepOffClaude ? '<p>Kept off Claude. Nothing from this reference is sent.</p>'
    : r.labels.length ? `<div class="labels">${r.labels.map((l) => `<span class="labelchip"><button type="button" class="labelword" id="label-${slug(l.word)}" data-guide-word="${esc(l.word)}" aria-label="${esc(l.word)}, open in the Guide">${esc(l.word)}</button><button type="button" class="labelremove" data-remove-label="${esc(l.word)}" aria-label="Remove craft word ${esc(l.word)}">×</button></span>`).join('')}</div>`
      : `<p class="meta">${esc(r.labelState || 'No craft words yet.')}</p>`;
  const labelAction = !r.keepOffClaude && r.kind !== 'name' ? '<button class="btn" data-do="label-now" id="label-now">Ask Claude for craft words</button>' : '';
  const source = r.url ? `<button class="btn" data-external="${esc(r.url)}">${esc(host(r.url))} · Open source</button>` : '<p>No source added.</p>';
  const repo = r.repository && r.repository.description ? `<p>${esc(r.repository.description)}</p>` : '';
  return chrome(`Taste / Library / ${esc(r.title)}`, '<button id="item-share" class="btn primary" data-do="item-share">Share reference</button>') + `<div class="content">${lead(d.kindLabel, r.title, esc(d.status) + (r.crewFind ? ` · Crew find from ${esc(r.crewFind.from)}` : ''), false)}
  <div class="split"><section class="panel" aria-label="Evidence">${stage}${info}</section>
  <aside class="panel"><h3>Source</h3>${source}${repo}<p class="meta">Saved ${fmtTime(r.savedAt)} from ${esc(r.savedFrom)}</p>
  <div class="line"><h3>Description</h3><p>${esc(r.description || 'No description.')}</p></div>
  <div class="line"><label for="edit-note"><strong>Your note</strong></label><textarea id="edit-note" placeholder="Add a note">${esc(r.note)}</textarea></div>
  <div class="line"><label for="crew-from"><strong>Crew credit</strong></label><input id="crew-from" value="${esc(r.crewFind?.from)}" placeholder="Found by"></div>
  <div class="line"><h3>Craft labels</h3>${labels}${labelAction}<label class="choice"><input type="checkbox" id="item-private"${check(r.keepOffClaude)}>Keep off Claude</label><p class="meta">Craft words are suggestions you can remove. They are not your preferences.</p></div>
  <div class="line row spread"><button class="btn danger" data-do="delete" id="delete">Remove from Taste</button></div></aside></div></div>`;
}

// ---------- saving ----------
function saveName() {
  return chrome('Taste / Save a reference') + `<div class="content sheet">${lead('Name only', 'Save a reference by name', 'Taste keeps the name without guessing a source.', false)}
  <form id="save-name" class="panel"><label for="save-input">Reference name</label><input type="text" id="save-input" required>
  <div class="row spread"><button type="button" class="btn" data-do="back">Cancel</button><button type="submit" class="btn primary">Save name</button></div></form></div>`;
}

async function receiveSave(r, previous = null) {
  if (r.cancelled) return;
  if (r.problem) { toast(r.problem); return; }
  state.saveResult = previous ? { ...r, saved: [...previous.saved, ...r.saved], duplicates: [...previous.duplicates, ...r.duplicates], unsupported: [...previous.unsupported, ...r.unsupported] } : r;
  if (state.page !== 'library') await home();
  else { await loadList(); syncLibrary(); }
  say(syncSaveResult() || '');
  if (previous) (document.getElementById('retry-save') ?? document.getElementById('open-saved') ?? document.getElementById('manual-paste'))?.focus({ preventScroll: true });
}

let saving = false;
async function manualAction(method, params, previous) {
  if (saving) return;
  saving = true;
  try { await receiveSave(await call(method, params), previous); }
  catch (err) { toast(err.message); }
  finally { saving = false; }
}

// ---------- page assets ----------
function assets() {
  const d = state.ref; const r = d.reference; const pa = r.pageAssets || { state: 'notChecked', candidates: [] };
  const keptUrls = new Set(d.children.map((c) => c.url));
  const picked = state.assetPicks.size;
  const head = { found: `${pa.candidates.length} assets found`, none: 'No assets found', blocked: 'Asset discovery blocked', notChecked: 'Not checked yet' }[pa.state];
  const status = pa.state === 'found'
    ? (state.assetResult ? esc(state.assetResult) : picked ? `${picked} picked. Only these will become library items.` : 'Nothing picked yet. Choose any assets you want to keep.')
    : pa.state === 'none' ? 'This page showed no pictures, graphics, videos or fonts Taste could list. The page capture stays in your library.'
      : pa.state === 'blocked' ? `${esc(pa.detail || 'This page did not let Taste list its assets.')} The page capture stays in your library.` : 'Capture the page again to list its assets.';
  const cut = pageCut(d);
  const seen = (a) => (a.url.startsWith('data:image/svg') || inCut(a.box, cut) ? 0 : 1);
  const ordered = pa.candidates.slice().sort((a, b) => seen(a) - seen(b));
  const tiles = pa.state === 'found' ? `<div class="listing asset-tiles">${ordered.map((a) => {
    const kept = keptUrls.has(a.url);
    const prev = assetPreview(a, cut, r.id);
    return `<article class="card${state.assetPicks.has(a.id) ? ' selected' : ''}">${prev}<div class="cardline"><input type="checkbox" id="pick-${a.id}" data-asset="${a.id}"${check(state.assetPicks.has(a.id) || kept)}${kept ? ' disabled' : ''}><label for="pick-${a.id}"><strong style="overflow-wrap:anywhere">${esc(a.title)}</strong><span class="meta" style="display:block">${esc(a.kind[0].toUpperCase() + a.kind.slice(1))} · ${esc(a.format)}${a.width ? ` · ${a.width}×${a.height}` : ''}${kept ? ' · Kept' : ''}</span></label></div></article>`;
  }).join('')}</div><p class="meta">This list shows what the page made available when it was captured; it may not be every asset.</p>` : '';
  const keptList = d.children.length ? `<section class="manifest"><h2>Kept from this page</h2><div class="listing">${d.children.map((c) => `<div class="panel"><button class="open" style="font-size:14px" data-open="${c.id}" id="kept-${c.id}">${esc(c.title)}</button><p class="meta">${esc(c.status)}</p></div>`).join('')}</div></section>` : '';
  return chrome(`Taste / ${esc(r.title)} / Page assets`) + `<div class="content">${lead('After page capture', 'Page assets', `Choose individual assets from ${esc(r.title)}. This does not change your page capture.`, false)}
  <section class="panel"><div class="row spread"><strong>${head}</strong><span class="meta">${d.children.length} kept · Private on this Mac</span></div><p id="asset-status" role="status" tabindex="-1">${status}</p></section>
  ${tiles}<p class="meta">Keeping a copy is not permission to reuse it. Check the source's rights before sharing a copy.</p>
  <div class="statusbar"><button class="btn" data-do="back">Back to page capture</button>${pa.state === 'found' ? `<button class="btn primary" id="keep-assets" data-do="keep-assets"${picked ? '' : ' disabled'} style="margin-left:auto">${picked ? `Keep ${picked} asset${picked === 1 ? '' : 's'}` : 'Keep picked assets'}</button>` : ''}</div>${keptList}</div>`;
}

// Previews come from the saved page capture, cut at the spot where each asset was drawn, so picking needs no download.
function pageCut(d) {
  const r = d.reference;
  const whole = r.captures.filter((c) => c.kind === 'wholePage' && c.file).sort((a, b) => (a.takenAt < b.takenAt ? 1 : -1))[0];
  const still = whole && r.captures.find((c) => c.kind === 'scrollStill' && c.session === whole.session && c.width);
  if (!whole || !still) return null;
  const ratio = whole.width / still.width;
  return { src: `${fileUrl(d.fileBase)}${whole.file}`, cssWidth: still.width, ratio, cssHeight: whole.height / ratio };
}

// A box off the left or right edge belongs to something scrolled sideways (a logo strip); the capture never shows it.
const inCut = (b, cut) => Boolean(cut && b && b.x >= 0 && b.y >= 0 && b.x + b.w <= cut.cssWidth && b.y + b.h <= cut.cssHeight);

function assetPreview(a, cut, refId) {
  if (a.url.startsWith('data:image/svg')) return `<div class="thumb contain"><img src="${esc(a.url)}" alt=""></div>`;
  if (a.kind !== 'font' && a.kind !== 'video') {
    return `<div class="thumb contain" data-cut="${esc(JSON.stringify({ a, cut }))}"><img src="${fileUrl(`taste://app/preview/${refId}/${a.id}`)}" alt="" loading="lazy" data-preview></div>`;
  }
  return assetCut(a, cut);
}

// When Taste cannot fetch the asset (a signed-in page, a removed file), the preview falls back to the spot on
// the page capture where it was drawn.
function assetCut(a, cut) {
  const b = a.box;
  if (inCut(b, cut)) {
    const s = Math.min(260 / b.w, 96 / b.h, 3);
    return `<div class="thumb"><div class="asset-cut" style="width:${Math.round(b.w * s)}px;height:${Math.round(b.h * s)}px"><img src="${esc(cut.src)}" alt="" loading="lazy" style="width:${Math.round(cut.cssWidth * s)}px;left:${-Math.round(b.x * s)}px;top:${-Math.round(b.y * s)}px"></div></div>`;
  }
  const what = { font: 'font', video: 'video' }[a.kind] || 'asset';
  return `<div class="thumb type-text"><span>${esc(a.format)} ${what}<br><span class="meta">Not visible in the page capture</span></span></div>`;
}

// ---------- marking a part ----------
function markView() {
  const d = state.ref, r = d.reference;
  const sessions = captureSessions(r);
  const caps = r.captures.filter((c) => c.session === (state.session || (sessions[0] || [''])[0]));
  const visible = caps.find((c) => c.kind === 'visible' && c.file) || r.captures.find((c) => c.kind === 'visible' && c.file);
  const rect = state.markRect || (r.part && r.part.captureId === visible.id ? r.part : null);
  return chrome(`Taste / ${esc(r.title)} / Mark a part`) + `<div class="content">${lead('Keep a visible detail', 'Mark a part', 'Drag across the picture around the part to study. Sharing decides whether a recipient sees only the part or the surrounding screen.', false)}
  <div class="split"><div class="stage marker" id="marker" data-capture="${visible.id}"><img src="${fileUrl(d.fileBase)}${esc(visible.file)}" alt="${esc(r.title)} first screen" draggable="false">${rect ? `<span class="crop" id="crop" style="left:${rect.x * 100}%;top:${rect.y * 100}%;width:${rect.width * 100}%;height:${rect.height * 100}%"></span>` : ''}</div>
  <section class="panel"><label for="part-label"><strong>What is this part?</strong></label><input id="part-label" value="${esc((r.part && r.part.label) || '')}" placeholder="Funnel above the headline"><p class="meta">${rect ? 'Marked. Drag again to change it.' : 'Nothing marked yet.'}</p><p id="mark-problem" class="problem" role="alert"></p><div class="row"><button class="btn primary" data-do="keep-mark" id="keep-mark">Keep marked part</button>${r.part ? '<button class="btn" data-do="clear-mark">Remove mark</button>' : ''}</div></section></div></div>`;
}

// ---------- sharing ----------
function shareRequest() {
  const s = state.share;
  return { items: s.items.map((i) => ({ id: i.id, scope: i.scope, copy: i.copy || null, viewed: i.viewed || null })), includeNotes: s.includeNotes, message: s.message, permissionConfirmed: s.permission };
}

async function openShare(ids, viewedTab) {
  const items = [];
  for (const id of ids) {
    const d = await call('get', { id });
    items.push({ id, title: d.title, d, scope: d.reference.part ? 'part' : 'whole', copy: '', viewed: viewedTab || '' });
  }
  state.share = { items, includeNotes: false, message: '', permission: false };
  state.preview = await call('sharePreview', { request: shareRequest() });
  return go('share');
}

function viewedOption(item) {
  if (!item.viewed) return null;
  const caps = item.d.reference.captures.filter((c) => c.file);
  const kind = { visible: 'visible', whole: 'wholePage', stills: 'scrollStill' }[item.viewed];
  const c = caps.filter((x) => x.kind === kind).sort((a, b) => (a.takenAt < b.takenAt ? 1 : -1))[0];
  return c ? item.d.copyOptions.find((o) => o.id === c.id) : null;
}

function shareView() {
  const s = state.share, p = state.preview;
  const blocks = s.items.map((i, idx) => {
    const opts = i.d.copyOptions;
    const viewed = viewedOption(i);
    const scope = i.d.reference.part ? `<fieldset class="choices"><legend>Scope</legend><div class="pills">${radioPill(`scope-${idx}`, `scope-${idx}-whole`, 'whole', 'Whole reference', i.scope === 'whole', ` data-scope="${idx}"`)}${radioPill(`scope-${idx}`, `scope-${idx}-part`, 'part', `Only this part: ${i.d.reference.part.label}`, i.scope === 'part', ` data-scope="${idx}"`)}</div></fieldset>` : '<p>Scope: whole reference</p>';
    const copy = opts.length ? `<fieldset class="choices"><legend>Copy to include${(() => { const d = new Set(opts.map((o) => (o.label.match(/ · captured (.+)$/) || [])[1]).filter(Boolean)); return d.size === 1 ? ` <span class="meta">· all captured ${esc([...d][0])}</span>` : ''; })()}</legend><div class="pills">${[{ id: '', label: 'No copy · link only' }, ...shortOptions(opts)].map((o, n) => radioPill(`copy-${idx}`, `copy-${idx}-${n}`, o.id, o.label, (o.id || '') === (i.copy || ''), ` data-copy="${idx}"`)).join('')}</div></fieldset>${viewed ? `<p class="meta">You were viewing: ${esc(viewed.label)}.</p>` : ''}` : '<p class="meta">Nothing to copy; the recipient gets the text.</p>';
    return `<section class="panel"><h3>${esc(i.title)}</h3>${scope}${copy}</section>`;
  }).join('');
  const copies = p.copies.length ? p.copies.map((c) => `<div class="panel"><strong>Copy ${esc(c.letter)} · ${esc(c.fileName)}</strong><span class="meta">${esc(c.label)}</span></div>`).join('') : '<p class="panel">No copies included. The recipient gets the text only.</p>';
  return chrome('Taste / Review share', `<span>${s.items.length} selected</span>`) + `<div class="content">${lead('Selected references only', 'Review share', 'Choose the scope and any copies, then check exactly what the recipient will get. Nothing is sent from Taste.', false)}
  <div class="split even"><section class="manifest"><h2>What to share</h2>${blocks}<section class="panel"><label class="choice"><input type="checkbox" id="share-notes"${check(s.includeNotes)}>Include saved notes</label><label class="choice"><input type="checkbox" id="share-permission"${check(s.permission)}>I have permission to pass on the copies I chose</label><label for="share-message">Message for this share</label><textarea id="share-message" placeholder="Optional">${esc(s.message)}</textarea></section></section>
  <section class="manifest"><h2>What the recipient gets</h2><div class="panel"><pre class="outgoing" id="outgoing">${esc(p.text)}</pre></div><h3>Copies</h3>${copies}${p.problems.map((x) => `<p class="problem">${esc(x)}</p>`).join('')}<div class="row"><button class="btn primary" data-do="prepare" id="prepare"${p.problems.length ? ' disabled' : ''}>Prepare share</button></div><p class="meta">Prepare writes the text and only these copies to a new folder. Nothing is sent.</p></section></div></div>`;
}

function prepared() {
  const p = state.prepared;
  return chrome('Taste / Share prepared', '<span>Nothing sent</span>') + `<div class="content">${lead('Selected references only', 'Share prepared', 'Copy the text and take only the files shown here. Nothing has been sent.', false)}
  <div class="split even"><section class="panel"><h2>Text to paste</h2><pre class="outgoing" id="outgoing">${esc(p.text)}</pre><button class="btn primary" data-do="copy-text" id="copy-text">Copy text</button></section>
  <section class="manifest"><h2>Selected copies</h2>${p.copies.length ? p.copies.map((c) => `<div class="panel"><strong>Copy ${esc(c.letter)} · ${esc(c.fileName)}</strong><span class="meta">${esc(c.label)} · ${(c.bytes / 1024).toFixed(0)} KB · SHA-256 ${esc(c.sha256.slice(0, 12))}</span></div>`).join('') : '<p class="panel">No copies included.</p>'}<button class="btn" data-do="reveal-share" id="reveal-share">Show share folder in Finder</button></section></div>
  <p class="line">No recipient can browse Taste.</p></div>`;
}

// ---------- suggest ----------
function suggest() {
  const s = state.suggestions;
  const list = s ? (s.items.length ? `<section class="panel"><div class="row spread"><h3>Suggestions</h3><span class="meta">None are chosen until you choose them.</span></div>${s.items.map((i) => `<label class="choice"><input type="checkbox" data-suggest="${i.id}"${check(state.suggestPicks.has(i.id))}><span><strong>${esc(i.title)}</strong> <span class="meta">${esc(i.kindLabel)} · ${esc(i.status)}</span><br><span class="why">Matched ${esc(i.reasons.join('; '))}</span></span></label>`).join('')}<div class="row"><button class="btn primary" data-do="share-suggested" id="share-suggested"${state.suggestPicks.size ? '' : ' disabled'}>Share ${state.suggestPicks.size || ''} chosen</button></div></section>` : '<p class="notice">Nothing in the library matches these words yet.</p>') : '';
  return chrome('Taste / Suggest for a task') + `<div class="content sheet">${lead('Choose what to share', 'Suggest for a task', 'Paste the design ask. Taste suggests saves by their words; you choose what to share.', false)}
  <section class="panel"><label for="task-ask">The design ask</label><textarea id="task-ask" placeholder="A settings screen that feels warm and handmade">${esc(state.suggestAsk)}</textarea><div class="row"><button class="btn primary" data-do="run-suggest" id="run-suggest">Suggest</button></div><p class="meta">Suggestions come from the words Taste keeps on this Mac. Nothing is sent.</p></section>${list}</div>`;
}

// ---------- settings ----------
function settings() {
  const s = state.settings;
  const l = s.labels;
  return chrome('Taste / Settings') + `<div class="content sheet">${lead('This Mac', 'Settings', '', false)}
  <section class="panel"><h3>Craft words from Claude</h3><label class="choice"><input type="checkbox" id="labels-on"${check(l.enabled)}>Add craft words after browser add-on saves</label><label for="labels-limit">Requests per day</label><input id="labels-limit" type="number" min="0" max="200" value="${l.dailyLimit}"><p class="meta">${l.usedToday} used today. Each request sends the title, link, description and first-screen picture of one reference, never one kept off Claude. Saving and search never wait for it.</p><button class="btn" data-do="save-settings">Save settings</button></section>
  <section class="panel"><h3>Library</h3><p>Kept as ordinary files on this Mac. ${s.count} references.</p><p class="mono">${esc(s.libraryPath)}</p><div class="row"><button class="btn" data-do="export">Export library</button><button class="btn" data-do="restore">Restore from export</button></div></section>
  <section class="panel"><h3>Browser saving</h3><p>Taste listens for the Save to Taste add-on on this Mac only, at port ${s.port}. Press <kbd>⌃</kbd><kbd>⇧</kbd><kbd>S</kbd> in Arc, Chrome, Brave or Firefox.</p></section></div>`;
}

// ---------- rendering ----------
const views = { library, detail, new: saveName, assets, mark: markView, share: shareView, prepared, suggest, settings, guide: () => guideHome(), word: () => guideWord() };

async function render({ focusLead = false, carry = null } = {}) {
  if (state.page === 'library') await loadList();
  if (['detail', 'assets', 'mark'].includes(state.page) && state.id) {
    try { state.ref = await call('get', { id: state.id }); } catch (e) { state.page = 'library'; state.route = []; await loadList(); }
  }
  if (state.page === 'settings') state.settings = await call('state');
  if (state.page === 'guide' || state.page === 'word') await guidePrepare();
  app.innerHTML = (views[state.page] || library)();
  // The first screen at launch stands still; only a screen the person moved to settles in.
  const arrived = state.shownPage !== undefined && (state.shownPage !== state.page || state.shownId !== state.id);
  state.shownPage = state.page; state.shownId = state.id;
  document.getElementById('skip-library').hidden = state.page !== 'library';
  if (state.page === 'library') syncLibrary();
  if (state.page === 'detail') afterDetail(carry);
  if (state.page === 'guide' || state.page === 'word') guideAfter();
  if (arrived) enterView(Boolean(carry));
  if (focusLead) { const h = state.page === 'new' ? document.getElementById('save-input') : app.querySelector('h1'); if (h) h.focus({ preventScroll: true }); }
  if ((state.page !== 'library' && state.page !== 'guide') || focusLead) window.scrollTo(0, 0);
}

// A new screen settles in from the top, the title first, so the eye starts where the screen begins.
// Re-renders of the same screen stay still; the carried thumbnail already moves the detail's picture.
function enterView(carried) {
  if (reduceMotion.matches) return;
  const parts = [...app.querySelectorAll('.content > *')].slice(0, 5);
  parts.forEach((el, i) => {
    const still = carried && el.querySelector('[data-stage-img]');
    el.animate(still ? [{ opacity: 0.4 }, { opacity: 1 }] : [{ opacity: 0, transform: 'translateY(10px)' }, { opacity: 1, transform: 'none' }],
      { duration: 280, delay: i * 40, easing: EASE_ENTER, fill: 'backwards' });
  });
}

async function afterDetail(carry) {
  const pre = document.getElementById('code-view');
  if (pre) {
    const r = state.ref.reference;
    try { const res = await fetch(`${fileUrl(state.ref.fileBase)}${r.original.file}`); if (!res.ok) throw new Error(); pre.textContent = await res.text(); } catch (e) { pre.textContent = 'This file could not be shown.'; }
  }
  // Carry the chosen thumbnail into the evidence stage once, so the detail reads as the item that was chosen.
  const img = document.querySelector('[data-stage-img]');
  if (!carry || !img || reduceMotion.matches) return;
  const to = img.getBoundingClientRect();
  if (!to.width || !to.height) return;
  const dx = carry.left - to.left, dy = carry.top - to.top, sx = carry.width / to.width, sy = carry.height / to.height;
  img.style.transformOrigin = '0 0';
  state.carry = img.animate([{ transform: `translate(${dx}px,${dy}px) scale(${sx},${sy})`, opacity: 0.6 }, { transform: 'none', opacity: 1 }], { duration: 235, easing: 'cubic-bezier(.2,.78,.28,1)' });
}

async function open(id, from) {
  if (state.page === 'library') state.libraryScroll = scrollY;
  const thumbEl = from && from.closest('.card') && from.closest('.card').querySelector('img[data-thumb]');
  const carry = thumbEl ? thumbEl.getBoundingClientRect() : null;
  state.route.push({ page: state.page, id: state.id, tab: state.tab, focus: from && from.id });
  state.page = 'detail'; state.id = id; state.tab = 'visible'; state.session = ''; state.lastOpened = id;
  await render({ focusLead: true, carry: carry && carry.width ? carry : null });
}

// ---------- events ----------
let searchTimer = 0;
app.addEventListener('input', (e) => {
  const t = e.target;
  if (t.id === 'q') { state.query = t.value; clearTimeout(searchTimer); searchTimer = setTimeout(async () => { await loadList(); syncLibrary(); }, 120); }
  if (t.id === 'task-ask') state.suggestAsk = t.value;
  if (t.id === 'font-text') document.getElementById('specimen').textContent = t.value;
  if (t.id === 'share-message') { state.share.message = t.value; refreshPreview(); }
});

let previewTimer = 0;
function refreshPreview(now = false) {
  clearTimeout(previewTimer);
  previewTimer = setTimeout(async () => {
    state.preview = await call('sharePreview', { request: shareRequest() });
    const focus = document.activeElement && document.activeElement.id;
    const sel = document.activeElement && document.activeElement.selectionStart;
    app.innerHTML = shareView();
    const el = focus && document.getElementById(focus);
    if (el) { el.focus(); if (sel != null && el.setSelectionRange) el.setSelectionRange(sel, sel); }
  }, now ? 0 : 200);
}

app.addEventListener('change', async (e) => {
  const t = e.target;
  if (t.dataset.pick) { t.checked ? state.picked.add(t.dataset.pick) : state.picked.delete(t.dataset.pick); results(); const el = app.querySelector(`[data-pick="${t.dataset.pick}"]`); if (el) el.focus(); }
  if (t.id === 'crew-from') { await call('update', { id: state.id, crewFrom: t.value }); say('Crew credit updated.'); }
  if (t.id === 'item-private') { await call('update', { id: state.id, keepOffClaude: t.checked }); say(t.checked ? 'Kept off Claude.' : 'Claude may add craft words.'); await render({}); document.getElementById('item-private').focus(); }
  if (t.id === 'edit-note') { await call('update', { id: state.id, note: t.value }); say('Note saved.'); }
  if (t.name === 'session') { const id = t.id; state.session = t.value; await render({}); document.getElementById(id).focus(); }
  if (t.dataset.asset) { t.checked ? state.assetPicks.add(t.dataset.asset) : state.assetPicks.delete(t.dataset.asset); state.assetResult = null; app.innerHTML = assets(); document.getElementById(t.id).focus(); }
  if (t.dataset.scope) { state.share.items[t.dataset.scope].scope = t.value; refreshPreview(true); }
  if (t.dataset.copy) { state.share.items[t.dataset.copy].copy = t.value; refreshPreview(true); }
  if (t.id === 'share-notes') { state.share.includeNotes = t.checked; refreshPreview(true); }
  if (t.id === 'share-permission') { state.share.permission = t.checked; refreshPreview(true); }
  if (t.dataset.suggest) { t.checked ? state.suggestPicks.add(t.dataset.suggest) : state.suggestPicks.delete(t.dataset.suggest); app.innerHTML = suggest(); document.querySelector(`[data-suggest="${t.dataset.suggest}"]`).focus(); }
});

app.addEventListener('click', async (e) => {
  const t = e.target.closest('button,a');
  if (!t) return;
  try {
    if (t.dataset.open) { e.preventDefault(); return open(t.dataset.open, t); }
    if (t.dataset.pill) return togglePill(t);
    if (t.hasAttribute('data-live-toggle')) { const el = t.closest('.thumb'); el.dataset.userPlay = el.dataset.userPlay === '1' ? '' : '1'; return liveSync(el); }
    if (t.dataset.external) { e.preventDefault(); return call('openExternal', { url: t.dataset.external }); }
    if (t.dataset.tab) { if (state.carry) state.carry.cancel(); state.tab = t.dataset.tab; await render({}); document.getElementById('tab-' + state.tab).focus(); return; }
    if (t.dataset.guideWord) return openWordNamed(t.dataset.guideWord, t);
    if (t.dataset.removeLabel) { await call('update', { id: state.id, removeLabel: t.dataset.removeLabel }); say(`Removed ${t.dataset.removeLabel}.`); await render({}); return; }
    switch (t.dataset.do) {
      case 'back': return back();
      case 'home': return home();
      case 'guide':
        if (state.page === 'library') state.libraryScroll = scrollY;
        return openGuide();
      case 'paste': return manualAction('paste');
      case 'choose': return manualAction('chooseFiles');
      case 'retry-save': return manualAction('retryManualSave', { token: state.saveResult.retryToken }, state.saveResult);
      case 'label-now': await call('labelNow', { id: state.id }); toast('Craft words requested.'); return;
      case 'suggest': state.suggestions = null; state.suggestPicks = new Set(); return go('suggest');
      case 'run-suggest': state.suggestions = await call('suggest', { ask: state.suggestAsk }); state.suggestPicks = new Set(); app.innerHTML = suggest(); say(`${state.suggestions.items.length} suggestions. None chosen.`); return;
      case 'share-suggested': return openShare([...state.suggestPicks]);
      case 'clear-picks': state.picked.clear(); return results();
      case 'clear-filters': return clearFilters();
      case 'share-picked': return openShare([...state.picked]);
      case 'item-share': return openShare([state.id], state.ref.reference.kind === 'website' ? state.tab : '');
      case 'capture-again': await call('captureAgain', { id: state.id }); toast('Capturing again. The earlier capture stays.'); return;
      case 'assets': state.assetPicks = new Set(); state.assetResult = null; await go('assets'); return;
      case 'keep-assets': {
        t.disabled = true; t.textContent = 'Keeping…';
        const r = await call('keepAssets', { id: state.id, ids: [...state.assetPicks] });
        state.assetPicks = new Set();
        state.assetResult = `${r.kept.length} asset${r.kept.length === 1 ? '' : 's'} kept on this Mac.${r.failed.length ? ` Could not download: ${r.failed.join(', ')}.` : ''}`;
        await render({}); document.getElementById('asset-status').focus(); return;
      }
      case 'mark': state.markRect = null; return go('mark');
      case 'keep-mark': {
        const rect = state.markRect || state.ref.reference.part;
        if (!rect) { document.getElementById('mark-problem').textContent = 'Drag across the picture to mark a part.'; return; }
        await call('markPart', { id: state.id, captureId: document.getElementById('marker').dataset.capture, label: document.getElementById('part-label').value, x: rect.x, y: rect.y, width: rect.width, height: rect.height });
        say('Part marked.'); return back();
      }
      case 'clear-mark': await call('update', { id: state.id, clearPart: true }); return back();
      case 'moment': await call('update', { id: state.id, moment: document.getElementById('moment').value.trim() }); return render({});
      case 'delete': {
        if (!confirm(`Remove ${state.ref.title} and its files from Taste?`)) return;
        const id = state.id;
        await call('delete', { id });
        state.picked.delete(id);
        const result = state.saveResult;
        if (result) {
          result.saved = result.saved.filter(item => item.id !== id);
          result.duplicates = result.duplicates.filter(item => item.id !== id);
          if (!result.saved.length && !result.duplicates.length && !result.failed.length && !result.unsupported.length) state.saveResult = null;
        }
        state.route = [];
        state.page = 'library';
        return render({ focusLead: true });
      }
      case 'prepare': state.prepared = await call('sharePrepare', { request: shareRequest() }); return go('prepared');
      case 'copy-text': await call('copyText', { text: state.prepared.text }); toast('Text copied'); return;
      case 'reveal-share': return call('reveal', { path: state.prepared.textFile });
      case 'save-settings': {
        const r = await call('labelSettings', { enabled: document.getElementById('labels-on').checked, dailyLimit: Number(document.getElementById('labels-limit').value) });
        toast(`Saved: ${r.enabled ? `up to ${r.dailyLimit} requests a day` : 'craft words off'}`); return;
      }
      case 'export': { const r = await call('export'); if (!r.cancelled) toast(`Exported ${r.references} references`); return; }
      case 'restore': { const r = await call('restore'); if (!r.cancelled) toast(r.mismatched && r.mismatched.length ? 'Export damaged; nothing restored' : `Restored ${r.references} references`); return; }
      default:
    }
  } catch (err) {
    toast(err.message || String(err));
  }
});

document.addEventListener('error', (e) => {
  const img = e.target;
  if (!(img instanceof HTMLImageElement) || !img.hasAttribute('data-preview')) return;
  const box = img.closest('[data-cut]');
  const { a, cut } = JSON.parse(box.dataset.cut);
  box.outerHTML = assetCut(a, cut);
}, true);

// Marking a part: drag on the picture.
let dragStart = null;
app.addEventListener('pointerdown', (e) => {
  const m = e.target.closest('#marker');
  if (!m) return;
  const b = m.getBoundingClientRect();
  dragStart = { b, x: (e.clientX - b.left) / b.width, y: (e.clientY - b.top) / b.height };
  m.setPointerCapture(e.pointerId);
});
app.addEventListener('pointermove', (e) => {
  if (!dragStart) return;
  const { b } = dragStart;
  const x = Math.min(1, Math.max(0, (e.clientX - b.left) / b.width)), y = Math.min(1, Math.max(0, (e.clientY - b.top) / b.height));
  state.markRect = { x: Math.min(x, dragStart.x), y: Math.min(y, dragStart.y), width: Math.abs(x - dragStart.x), height: Math.abs(y - dragStart.y) };
  let crop = document.getElementById('crop');
  if (!crop) { crop = document.createElement('span'); crop.id = 'crop'; crop.className = 'crop'; document.getElementById('marker').append(crop); }
  Object.assign(crop.style, { left: state.markRect.x * 100 + '%', top: state.markRect.y * 100 + '%', width: state.markRect.width * 100 + '%', height: state.markRect.height * 100 + '%' });
});
app.addEventListener('pointerup', () => { dragStart = null; });

document.addEventListener('keydown', async (e) => {
  const typing = isEditable(e.target) || e.target.matches('select');
  if (e.key === 'Escape' && state.route.length) {
    e.preventDefault();
    if (state.carry) state.carry.cancel();
    return back();
  }
  if (e.key === 'Enter' && e.target.id === 'q') {
    const first = app.querySelector('#results [data-open]');
    if (first) { e.preventDefault(); return open(first.dataset.open, first); }
  }
  if (e.key === '/' && !typing && state.page === 'library') { e.preventDefault(); focusLibrary(); }
  if (e.key === '/' && !typing && state.page === 'guide') { e.preventDefault(); document.getElementById('gq').focus(); }
  const p = e.target.closest && e.target.closest('#filters .pill');
  if (p && ['ArrowRight', 'ArrowLeft', 'Home', 'End'].includes(e.key)) {
    const all = [...document.querySelectorAll('#filters .pill')], i = all.indexOf(p);
    const to = { ArrowRight: i + 1, ArrowLeft: i - 1, Home: 0, End: all.length - 1 }[e.key];
    if (all[to]) { e.preventDefault(); all[to].focus(); }
  }
  if (p && (e.key === 'Backspace' || e.key === 'Delete') && p.getAttribute('aria-pressed') === 'true') { e.preventDefault(); return togglePill(p); }
});

function isEditable(element) {
  return element?.isContentEditable || element?.matches?.('textarea, input:not([type=checkbox],[type=radio],[type=button],[type=file])');
}
window.tasteIsEditing = () => Boolean(isEditable(document.activeElement));

document.getElementById('skip-library').addEventListener('click', (e) => { e.preventDefault(); const q = document.getElementById('q'); if (q) q.focus(); });

// Calls from the Mac side.
window.tasteEvent = async (ev) => {
  if (ev.type === 'dropped') return receiveSave(ev.result);
  if (ev.type === 'changed') {
    if (state.page === 'library') { await loadList(); syncLibrary(); }
    else if (['detail', 'assets'].includes(state.page) && (!ev.id || ev.id === state.id || (state.ref && state.ref.children.some((c) => c.id === ev.id)))) {
      const focus = document.activeElement && document.activeElement.id;
      if (focus === 'edit-note' || focus === 'moment' || focus === 'part-label' || focus === 'crew-from') return;
      await render({});
      const el = focus && document.getElementById(focus);
      if (el) el.focus();
    }
  }
};
window.tasteDrag = (on) => { document.getElementById('drop-feedback').hidden = !on; };
window.tasteMenu = async (what) => {
  if (what === 'find') return home();
  if (what === 'new') return startSave();
  if (what === 'settings') return go('settings');
  if (what === 'choose') return manualAction('chooseFiles');
  if (what === 'paste') return manualAction('paste');
  if (what === 'export') return call('export').then((r) => { if (!r.cancelled) toast(`Exported ${r.references} references`); }).catch((e) => toast(e.message));
  if (what === 'restore') return call('restore').then(async (r) => { if (!r.cancelled) { toast(`Restored ${r.references} references`); await render({}); } }).catch((e) => toast(e.message));
};

render({});
