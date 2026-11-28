// Page functions shared by the browser add-on and Taste's own capture. Each runs inside the saved page and
// must stay self-contained, because browsers serialize the function body into the page.

/* exported tasteProbe, tasteScrollTo, tasteHideFixed, tasteRestore */

function tasteProbe() {
  const abs = (u) => { try { return new URL(u, location.href).href; } catch (e) { return null; } };
  const meta = (n) => (document.querySelector(`meta[property="${n}"],meta[name="${n}"]`) || {}).content || '';
  const fileName = (u) => { try { return decodeURIComponent(new URL(u).pathname.split('/').pop() || ''); } catch (e) { return ''; } };
  const format = (u, fallback) => {
    if (u.startsWith('data:image/svg')) return 'SVG';
    const m = /\.([a-z0-9]{2,5})$/i.exec(fileName(u));
    return m ? m[1].toUpperCase().replace('JPEG', 'JPG') : fallback;
  };
  const found = new Map();
  // Where the asset sat on the page, in page pixels, so Taste can preview it from the page capture without
  // fetching anything.
  // An element inside a running animation (a logo marquee, a carousel) is somewhere else by the time the
  // screen is captured, so it gets no position rather than a wrong preview.
  const moving = (el) => {
    for (let n = el, i = 0; n && n !== document.body && i < 8; n = n.parentElement, i++) {
      if (n.getAnimations && n.getAnimations().some((a) => a.playState === 'running')) return true;
    }
    return false;
  };
  const at = (el) => {
    if (!el || moving(el)) return null;
    const b = el.getBoundingClientRect();
    if (b.width < 8 || b.height < 8) return null;
    return { x: Math.round(b.left + scrollX), y: Math.round(b.top + scrollY), w: Math.round(b.width), h: Math.round(b.height) };
  };
  const add = (raw, kind, title, w, h, el) => {
    const url = raw && raw.startsWith('data:image/svg') ? raw : abs(raw);
    if (!url || found.has(url)) return;
    if (!/^https?:/.test(url) && !url.startsWith('data:image/svg')) return;
    if (url.length > 300000) return;
    // Hosted files often carry a long content hash before the real name: 6a0ccb…e_stripe.svg reads as stripe.
    const plain = fileName(url).replace(/^[0-9a-f]{16,}[_-]/i, '').replace(/\.[a-z0-9]{2,5}$/i, '');
    const name = (title || '').trim() || plain || kind;
    found.set(url, { url, kind, format: format(url, kind === 'font' ? 'Font' : 'Image'), title: name.slice(0, 90), width: w || null, height: h || null, box: at(el) });
  };

  for (const img of Array.from(document.images)) {
    const src = img.currentSrc || img.src;
    if (!src) continue;
    const w = img.naturalWidth, h = img.naturalHeight;
    if (w && h && (w < 24 || h < 24)) continue;
    const kind = /\.svg(\?|#|$)/i.test(src) ? 'graphic' : (w && w <= 128 && h <= 128 ? 'icon' : 'image');
    add(src, kind, img.alt, w, h, img);
  }
  for (const link of Array.from(document.querySelectorAll('link[rel~="icon"],link[rel="apple-touch-icon"]'))) add(link.href, 'icon', 'Site icon');
  for (const v of Array.from(document.querySelectorAll('video'))) {
    const src = v.currentSrc || v.src || (v.querySelector('source[src]') || {}).src;
    if (src && !src.startsWith('blob:')) add(src, 'video', v.getAttribute('aria-label') || v.title, v.videoWidth, v.videoHeight, v);
  }
  let inline = 0;
  for (const svg of Array.from(document.querySelectorAll('svg'))) {
    const box = svg.getBoundingClientRect();
    if (box.width < 24 || box.height < 24 || inline >= 30) continue;
    const copy = svg.cloneNode(true);
    copy.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
    for (const s of Array.from(copy.querySelectorAll('script,foreignObject'))) s.remove();
    add('data:image/svg+xml;charset=utf-8,' + encodeURIComponent(copy.outerHTML), 'graphic', svg.getAttribute('aria-label') || 'Inline SVG ' + (++inline), Math.round(box.width), Math.round(box.height), svg);
  }
  const all = Array.from(document.querySelectorAll('body *')).slice(0, 2500);
  for (const el of all) {
    const bg = getComputedStyle(el).backgroundImage;
    if (!bg || bg === 'none') continue;
    for (const m of bg.matchAll(/url\(["']?([^"')]+)["']?\)/g)) {
      const box = el.getBoundingClientRect();
      if (box.width >= 48 && box.height >= 48) add(m[1], 'image', el.getAttribute('aria-label') || '', Math.round(box.width), Math.round(box.height), el);
    }
  }
  for (const entry of performance.getEntriesByType('resource')) {
    if (/\.(woff2?|ttf|otf)(\?|$)/i.test(entry.name)) add(entry.name, 'font', fileName(entry.name));
  }
  const height = Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0);
  return {
    url: location.href,
    title: document.title || meta('og:title'),
    description: meta('og:description') || meta('description'),
    scrollY: Math.round(scrollY),
    viewportWidth: innerWidth,
    viewportHeight: innerHeight,
    pageHeight: height,
    dpr: devicePixelRatio,
    assets: Array.from(found.values()).slice(0, 120),
  };
}

async function tasteScrollTo(y) {
  // Waits for a painted frame; a hidden window stops requestAnimationFrame, so a timer ends the wait too.
  const frame = () => new Promise((resolve) => {
    let done = false;
    const end = () => { if (!done) { done = true; resolve(); } };
    requestAnimationFrame(end);
    setTimeout(end, 120);
  });
  window.scrollTo({ top: y, left: 0, behavior: 'instant' });
  await frame();
  await frame();
  await new Promise((resolve) => setTimeout(resolve, 300));
  return {
    y: Math.round(scrollY),
    pageHeight: Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0),
    viewportHeight: innerHeight,
  };
}

function tasteHideFixed() {
  const hidden = globalThis[Symbol.for('taste.capture.fixed')] ??= new Map();
  // Consent managers can mount beside the body. Opacity also hides their shadow content, even if it sets visibility.
  // Sticky elements stay visible for pages that tell a story as you scroll.
  for (const el of document.querySelectorAll(':root > :not(head, body), body *')) {
    if (!el.style || getComputedStyle(el).position !== 'fixed') continue;
    const style = el.style;
    if (!hidden.has(el)) hidden.set(el, [style.getPropertyValue('opacity'), style.getPropertyPriority('opacity')]);
    style.setProperty('opacity', '0', 'important');
  }
}

function tasteRestore(y) {
  const key = Symbol.for('taste.capture.fixed');
  for (const [el, [value, priority]] of globalThis[key] ?? []) {
    el.style.setProperty('opacity', value, priority);
  }
  delete globalThis[key];
  window.scrollTo({ top: y, left: 0, behavior: 'instant' });
  return true;
}
