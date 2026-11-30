'use strict';
// The Guide: every craft word with a plain meaning and an example you can try. Word text comes from the
// bundled craft vocabulary through the `guide` call, the same list the labeller reads; the drawn examples
// come from guide/examples.js (window.TasteExamples). Without the examples, tiles show the word and meaning.

const EX = () => window.TasteExamples;
const LENSES = [
  { id: 'form', n: 'Form', q: 'What directs my attention or gives this its character?' },
  { id: 'time', n: 'Time', q: 'What changes, when, and what does that timing make me notice or feel?' },
  { id: 'agency', n: 'Agency', q: 'What can I do, what tells me I can do it, and what happens next?' },
  { id: 'whole', n: 'All three', q: 'How do the parts add up to one thing?' },
];
const BROWSE = [['areas', 'By area'], ['lens', 'By lens'], ['az', 'A to Z']];
// The five places to look, from the captain's second slide, each opening the area it trains.
const EAT = [['Play', 'Play games'], ['Interaction', 'Try other tools'], ['Objects', 'Look at beautiful things'], ['Motion', 'Learn motion design'], ['Film and story', 'Watch more movies']];

const guide = { areas: [], words: [], byName: new Map(), byId: new Map(), q: '', browse: 'areas', word: '', mine: [] };

async function guideLoad() {
  if (!guide.words.length) {
    const areas = await call('guide');
    guide.areas = areas.map((a) => ({ ...a, id: slug(a.name) }));
    guide.words = guide.areas.flatMap((a) => a.words.map((w) => ({ ...w, area: a })));
    for (const w of guide.words) { guide.byName.set(w.word.toLowerCase(), w); guide.byId.set(w.example, w); }
  }
}

async function guidePrepare() {
  await guideLoad();
  if (EX()) await EX().load();
  if (state.page === 'word') {
    const w = guide.byId.get(guide.word);
    const r = w ? await call('list', { query: '', filter: { kind: [], trait: [], label: [w.word] } }) : { items: [] };
    guide.mine = r.items;
  }
}

const hasExample = (w) => EX() && EX().has(w.example);
const tileArt = (w) => (hasExample(w) ? EX().tile(w.example) : `<div class="ex-none" aria-hidden="true">${esc(w.word)}</div>`);
const guideTile = (w) => `<div class="tile" role="link" tabindex="0" id="gt-${w.example}" data-word="${w.example}">${tileArt(w)}<b>${esc(w.word)}</b><span class="m">${esc(w.meaning)}</span><span class="why"></span></div>`;
const guideSection = ([id, name, blurb, words]) => `<section class="gsec" id="gs-${id}" aria-labelledby="gh-${id}"><header><div><h2 id="gh-${id}">${esc(name)}</h2><span class="meta">${words.length} words</span></div><p>${esc(blurb)}</p></header><div class="tiles">${words.map(guideTile).join('')}</div></section>`;

function guideGroups() {
  if (guide.browse === 'az') return [['az', 'A to Z', 'Every word in one list.', [...guide.words].sort((a, b) => a.word.localeCompare(b.word))]];
  if (guide.browse === 'lens') return LENSES.map((l) => [l.id, l.n, l.q, guide.words.filter((w) => w.area.lens === l.n)]);
  return guide.areas.map((a) => [a.id, a.name, a.blurb, a.words.map((w) => guide.byId.get(w.example))]);
}

const opening = () => `<section class="start" id="guide-start" aria-label="Start here">
<div class="panel"><h3>Design and taste</h3><p><b>Design</b> is the deliberate choice of form, behavior or sequence to create an experience under constraints.</p><p><b>Taste</b> is the cultivated ability to notice and compare choices, explain which effect works for you and why, and judge where that preference applies.</p></div>
<div class="panel"><h3>If you want taste, you have to eat</h3><div class="pills">${EAT.map(([area, label]) => `<button type="button" class="pill" data-jump="${slug(area)}">${esc(label)}</button>`).join('')}</div><p>Then ask: am I able to describe what I like?</p></div>
<div class="panel"><h3>Three lenses, one sentence</h3><p><b>Form</b> is what directs my attention. <b>Time</b> is what changes, and when. <b>Agency</b> is what I can do, and what happens next.</p><p class="say">At <mark>the part or moment</mark>, I saw <mark>a plain cue</mark> (<mark>craft word</mark>). It may <mark>have this effect</mark> here.</p></div>
</section>`;

function guideHome() {
  const groups = guideGroups();
  const rail = guide.browse === 'az' ? '' : `<nav class="rail" aria-label="Jump to">${groups.map((g) => `<button type="button" data-jump="${g[0]}"><span>${esc(g[1])}</span><span class="count">${g[3].length}</span></button>`).join('')}</nav>`;
  return chrome('Taste / Guide') + `<div class="content guide${reduceMotion.matches ? ' rm' : ''}">${lead('Craft words, shown', 'Guide', 'Everything that shapes how a design looks, moves, sounds and responds. Each word has a plain meaning and an example you can try.')}
  ${opening()}
  <div class="bar"><label class="sr" for="gq">Search the guide</label><input type="search" id="gq" placeholder="Search a word or what you noticed" value="${esc(guide.q)}" autocomplete="off"><div class="pills" role="group" aria-label="Browse">${BROWSE.map(([k, l]) => `<button type="button" class="pill" data-browse="${k}" aria-pressed="${guide.browse === k}">${l}</button>`).join('')}</div></div>
  <p class="meta" id="gcount" role="status"></p>
  <div class="gbody${rail ? '' : ' one'}">${rail}<div id="gsecs">${groups.map(guideSection).join('')}</div></div></div>`;
}

// Search reads the word, its meaning, its other names and what to look for, and says why a tile matched
// when the match is not in the text the tile already shows.
function guideFilter() {
  const q = guide.q.trim().toLowerCase();
  let shown = 0;
  for (const sec of document.querySelectorAll('.gsec')) {
    let n = 0;
    for (const t of sec.querySelectorAll('.tile')) {
      const w = guide.byId.get(t.dataset.word);
      let ok = !q || `${w.word} ${w.meaning}`.toLowerCase().includes(q), why = '';
      if (!ok && w.alsoCalled.toLowerCase().includes(q)) { ok = true; why = `Also called: ${w.alsoCalled}`; }
      if (!ok && w.cue.toLowerCase().includes(q)) { ok = true; why = `Look for: ${w.cue}`; }
      t.hidden = !ok;
      t.querySelector('.why').textContent = why;
      if (ok) n++;
    }
    sec.hidden = !n;
    const all = sec.querySelectorAll('.tile').length;
    sec.querySelector('header .meta').textContent = q ? `${n} of ${all} words` : `${all} words`;
    const jump = document.querySelector(`.rail [data-jump="${sec.id.slice(3)}"]`);
    if (jump) { jump.hidden = !n; jump.querySelector('.count').textContent = n; }
    shown += n;
  }
  document.getElementById('guide-start').hidden = Boolean(q);
  const total = guide.words.length;
  document.getElementById('gcount').textContent = q
    ? `${shown} of ${total} words match “${guide.q.trim()}”.${shown ? '' : ' Try a plainer word, such as gap, shadow or click.'}`
    : `${total} words in ${guide.areas.length} areas. Open any word to try its example.`;
  guideMark();
}

// The side list marks the section whose heading has passed the top of the window.
function guideMark() {
  const rail = document.querySelector('.rail');
  if (!rail) return;
  let cur = null;
  for (const s of document.querySelectorAll('.gsec:not([hidden])')) { if (!cur || s.getBoundingClientRect().top <= 120) cur = s.id.slice(3); }
  for (const b of rail.querySelectorAll('button')) b.setAttribute('aria-current', String(b.dataset.jump === cur));
}
let markTick = 0;
window.addEventListener('scroll', () => { if (state.page === 'guide' && !markTick) markTick = requestAnimationFrame(() => { markTick = 0; guideMark(); }); }, { passive: true });

function guideWord() {
  const w = guide.byId.get(guide.word);
  if (!w) return guideHome();
  const a = w.area, i = a.words.findIndex((x) => x.example === w.example);
  const prev = a.words[i - 1], next = a.words[i + 1];
  const figure = hasExample(w) ? EX().figure(w.example, { word: w.word }) : '<div class="ex-none big" role="img" aria-label="No example in this copy of Taste">The drawn example for this word is not in this copy of Taste.</div>';
  const related = w.related.map((r) => guide.byName.get(r.toLowerCase())).filter(Boolean);
  const mine = guide.mine.length
    ? `<ul class="mine">${guide.mine.map((m) => `<li><button class="linkbtn" id="mine-${esc(m.id)}" data-open="${esc(m.id)}">${esc(m.title)}</button> <span class="meta">${esc(m.kindLabel)}</span></li>`).join('')}</ul>`
    : 'None of your saves carry this word yet.';
  const source = w.source ? (w.source.url ? `<a href="${esc(w.source.url)}" data-external="${esc(w.source.url)}">${esc(w.source.label)}</a>` : esc(w.source.label)) : '';
  const side = [
    ['What to look for', esc(w.cue)],
    ['Effect to check', esc(w.effect)],
    ['Say it', `<span class="say">At <mark>the part or moment</mark>, I saw <mark>what you noticed</mark> (${esc(w.word.toLowerCase())}). It may <mark>have this effect</mark> here.</span>`],
    w.alsoCalled && ['Also called', esc(w.alsoCalled)],
    source && ['Source', source],
    ['In your library', mine],
    related.length && ['Related words', `<div class="pills">${related.map((r) => `<button type="button" class="pill" data-word="${r.example}">${esc(r.word)}</button>`).join('')}</div>`],
  ].filter(Boolean).map(([h, b]) => `<div><h3 class="eyebrow">${h}</h3><div>${b}</div></div>`).join('');
  return chrome(`Taste / Guide / ${esc(a.name)} / ${esc(w.word)}`) + `<div class="content guide${reduceMotion.matches ? ' rm' : ''}">${lead(`${a.name} · ${a.lens}`, w.word, esc(w.meaning), false)}
  <div class="split"><section class="panel example" aria-label="Example">${figure}</section><aside class="panel side" aria-label="About ${esc(w.word)}">${side}</aside></div>
  <nav class="pn" aria-label="More in ${esc(a.name)}">${prev ? `<button type="button" class="btn" data-word="${prev.example}" data-step="1">‹ ${esc(prev.word)}</button>` : '<span></span>'}${next ? `<button type="button" class="btn" data-word="${next.example}" data-step="1">${esc(next.word)} ›</button>` : ''}</nav></div>`;
}

function guideAfter() {
  if (state.page === 'guide') guideFilter();
  if (EX()) EX().fit(app);
}

// Opening a word from the list remembers the list's scroll and the tile, so Escape or Back lands there.
// Moving between words (previous, next, related) replaces the word, so one Escape still returns to the list.
function openWord(id, from) {
  if (state.page === 'word') {
    const top = state.route[state.route.length - 1];
    if (top && top.page === 'guide') top.focus = `gt-${id}`;
    guide.word = id;
    return render({ focusLead: true });
  }
  state.route.push({ page: state.page, id: state.id, tab: state.tab, word: guide.word, focus: from && from.id, scroll: window.scrollY });
  state.page = 'word'; guide.word = id;
  return render({ focusLead: true });
}

// A craft label on a save opens its word; labels are only ever words from the same bundled list.
async function openWordNamed(name, from) {
  await guideLoad();
  const w = guide.byName.get(name.toLowerCase());
  if (w) return openWord(w.example, from);
}

function openGuide() {
  state.route = []; state.page = 'guide'; state.id = '';
  return render({ focusLead: true });
}

function guideJump(id) {
  const go = () => {
    const s = document.getElementById('gs-' + id);
    if (!s) return;
    s.scrollIntoView({ behavior: reduceMotion.matches ? 'auto' : 'smooth', block: 'start' });
    const h = s.querySelector('h2'); h.tabIndex = -1; h.focus({ preventScroll: true });
  };
  if (!document.getElementById('gs-' + id) || guide.q) {
    guide.browse = 'areas'; guide.q = '';
    return render({}).then(go);
  }
  go();
}

app.addEventListener('click', (e) => {
  if (!['guide', 'word'].includes(state.page)) return;
  const t = e.target.closest('[data-word],[data-jump],[data-browse]');
  if (!t || t.closest('.ex-fit')) return;
  if (t.dataset.word) return openWord(t.dataset.word, t);
  if (t.dataset.jump) return guideJump(t.dataset.jump);
  if (t.dataset.browse) {
    guide.browse = t.dataset.browse;
    return render({}).then(() => { window.scrollTo(0, document.querySelector('.guide .bar').offsetTop - 16); document.querySelector(`[data-browse="${guide.browse}"]`).focus({ preventScroll: true }); });
  }
});
app.addEventListener('input', (e) => {
  if (e.target.id === 'gq') { guide.q = e.target.value; guideFilter(); if (EX()) EX().fit(app); }
});
app.addEventListener('keydown', (e) => {
  const t = e.target;
  if ((e.key === 'Enter' || e.key === ' ') && t.classList && t.classList.contains('tile')) { e.preventDefault(); openWord(t.dataset.word, t); }
});
if (EX()) EX().mount(app);
