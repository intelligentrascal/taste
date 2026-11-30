/* Draws the Guide's craft-word examples and makes them playable. The page owns the words around them;
   this file owns the drawings and their controls. Loaded as a plain script, so it needs no module support
   and keeps to the page's script-src 'self' rule. */
(() => {
  const base = document.currentScript.src;
  const at = (file) => new URL(file, base).href;
  const motionQuery = matchMedia('(prefers-reduced-motion: reduce)');
  const RM_LINE = 'Reduce motion is on, so this example jumps to its end.';
  let data = null, loading = null, sheet = null, audio = null;

  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  // The version shown first: the one named by oi, else the last, which is the better one in a weaker/better pair.
  const first = (e) => (e.oi != null ? e.oi : e.o ? e.o.length - 1 : 1);

  function load() {
    if (!loading) {
      loading = Promise.all([
        // Either file missing leaves the Guide without examples, so its tiles fall back to the word, never to unstyled drawings.
        fetch(at('examples.json')).then((r) => (r.ok ? r.json() : Promise.reject(r.status))),
        fetch(at('examples.css')).then((r) => (r.ok ? r.text() : Promise.reject(r.status))),
      ]).then(([json, css]) => {
        sheet = new CSSStyleSheet();
        // A constructed sheet resolves url() against the page, not against examples.css, so the picture is named in full.
        sheet.replaceSync(css.replaceAll('url("great-wave.jpg")', `url("${at('great-wave.jpg')}")`));
        data = json;
        return data;
      }).catch(() => { data = {}; return data; });
    }
    return loading;
  }

  const has = (id) => !!(data && data[id]);

  function tile(id) {
    return `<span class="ex-fit" data-ex="${esc(id)}" aria-hidden="true" inert></span>`;
  }

  // The contrast of text at this lightness (in percent) against the example's light panel, with the 4.5 : 1 body-text rule.
  function contrast(lightness) {
    const c = lightness / 100, l = c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4, r = 1.0085 / (l + 0.05);
    return `${r.toFixed(1)} : 1, ${r >= 4.5 ? 'passes' : 'fails'} 4.5 : 1`;
  }
  const readout = (v, value) => (v[7] === 'cr' ? contrast(+value) : value + (v[7] != null ? v[7] : v[5]));

  function figure(id) {
    const e = has(id) && data[id];
    if (!e) return '';
    const ctl = [];
    if (e.o) ctl.push(`<span class="pills" role="group" aria-label="Version">${e.o.map((o, i) => `<button type="button" class="pill" data-ex-o="${i}" aria-pressed="${i === first(e)}">${esc(o)}</button>`).join('')}</span>`);
    if (e.p) ctl.push(`<button type="button" class="btn primary" data-ex-play="${e.p[0]}">${esc(e.p[1])}</button>`);
    if (e.v) ctl.push(`<label>${esc(e.v[6])}<input type="range" data-ex-v min="${e.v[1]}" max="${e.v[2]}" step="${e.v[3]}" value="${e.v[4]}"><output>${esc(readout(e.v, e.v[4]))}</output></label>`);
    return `<div class="ex-figure" data-ex-figure="${esc(id)}"><span class="ex-fit" data-ex="${esc(id)}" data-ex-live role="group" aria-label="Example"></span>`
      + `<div class="ex-ctl">${ctl.join('')}</div>${e.n ? `<p class="ex-note">${e.n}</p>` : ''}`
      + (e.p ? `<p class="ex-note" data-ex-rm${motionQuery.matches ? '' : ' hidden'}>${RM_LINE}</p>` : '') + '</div>';
  }

  const sizer = new ResizeObserver((entries) => {
    for (const en of entries) {
      if (!en.target.isConnected) sizer.unobserve(en.target);
      else en.target.style.setProperty('--k', en.target.clientWidth / 360);
    }
  });

  function draw(host) {
    const id = host.dataset.ex, e = has(id) && data[id];
    if (!e || host.shadowRoot) return;
    const root = host.attachShadow({ mode: 'open' });
    root.adoptedStyleSheets = [sheet];
    root.innerHTML = `<div class="d d-${id}" data-s="${first(e)}"${e.v ? ` style="${e.v[0]}:${e.v[4]}${e.v[5]}"` : ''}>${e.h}</div>`;
    host.style.setProperty('--k', host.clientWidth / 360);
    sizer.observe(host);
    if (host.hasAttribute('data-ex-live')) live(root);
  }

  // Draws the examples new since the last call. A drawn example keeps its scale through the ResizeObserver,
  // including when a hidden tile is shown again.
  function fit(scope = document) {
    scope.querySelectorAll('[data-ex]').forEach(draw);
  }

  function sound(notes) {
    try {
      audio = audio || new (window.AudioContext || window.webkitAudioContext)();
      audio.resume();
      const t = audio.currentTime + 0.03;
      // Each note is [type, frequency, start, attack, decay, gain]; type 0-3 is an oscillator, above 3 is filtered noise.
      notes.forEach(([type, freq, start, attack, decay, gain]) => {
        const g = audio.createGain();
        let src;
        if (type > 3) {
          const buf = audio.createBuffer(1, Math.ceil(audio.sampleRate * (attack + decay)), audio.sampleRate), ch = buf.getChannelData(0);
          for (let i = 0; i < ch.length; i++) ch[i] = Math.random() * 2 - 1;
          src = audio.createBufferSource();
          src.buffer = buf;
          const f = audio.createBiquadFilter();
          f.type = 'lowpass';
          f.frequency.value = freq;
          src.connect(f);
          f.connect(g);
        } else {
          src = audio.createOscillator();
          src.type = ['sine', 'triangle', 'square', 'sawtooth'][type];
          src.frequency.value = freq;
          src.connect(g);
        }
        // An exponential ramp cannot start or end at zero, so silence is 0.0001.
        g.gain.setValueAtTime(0.0001, t + start);
        g.gain.linearRampToValueAtTime(gain, t + start + attack);
        g.gain.exponentialRampToValueAtTime(0.0001, t + start + attack + decay);
        g.connect(audio.destination);
        src.start(t + start);
        src.stop(t + start + attack + decay + 0.05);
      });
    } catch (err) {
      // Without audio the drawing still shows what the sound does; nothing else depends on it.
    }
  }

  const px = (d, prop) => parseFloat(d.style.getPropertyValue(prop)) || 0;
  function nudge(d, handle, dx, dy) {
    const b = (handle.dataset.b || '-150,150,0,0').split(',').map(Number), clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
    const x = clamp(dx, b[0], b[1]), y = clamp(dy, b[2], b[3]);
    d.style.setProperty('--dx', x + 'px');
    d.style.setProperty('--dy', y + 'px');
    if (handle.getAttribute('role') === 'slider') handle.setAttribute('aria-valuenow', String(Math.round(x)));
  }

  // Wires what can be pressed or dragged inside one large example's drawing.
  function live(root) {
    const d = root.querySelector('.d');
    root.querySelectorAll('.dg[role=slider]').forEach((h) => {
      const b = (h.dataset.b || '-150,150').split(',');
      h.setAttribute('aria-valuemin', b[0]);
      h.setAttribute('aria-valuemax', b[1]);
      h.setAttribute('aria-valuenow', '0');
    });
    root.addEventListener('click', (ev) => {
      const t = ev.target.closest('[data-t],[data-on],[data-off],[data-st]');
      if (!t) return;
      if (t.dataset.t != null) d.classList.toggle('go');
      else if (t.dataset.on != null) d.classList.add('go');
      else if (t.dataset.off != null) d.classList.remove('go');
      else d.dataset.s = t.dataset.st;
      d.classList.add('u');
      // A control that hides its row makes the row inert at once, while it fades, and hands focus to the control that
      // undoes it; undoing frees the row before focus goes back, since an inert element cannot take focus.
      if (t.dataset.on != null) {
        t.parentElement.inert = true;
        root.querySelector('[data-off]')?.focus();
      } else if (t.dataset.off != null) {
        const on = root.querySelector('[data-on]');
        if (on) { on.parentElement.inert = false; on.focus(); }
      }
    });
    root.addEventListener('keydown', (ev) => {
      const h = ev.target.closest('.dg'), k = ev.key;
      if (!h || !k.startsWith('Arrow')) return;
      ev.preventDefault();
      ev.stopPropagation();
      const step = 12;
      nudge(d, h, px(d, '--dx') + (k === 'ArrowRight' ? step : k === 'ArrowLeft' ? -step : 0), px(d, '--dy') + (k === 'ArrowDown' ? step : k === 'ArrowUp' ? -step : 0));
    });
    // One pointer drags at a time; a second finger or button is ignored until the first lets go.
    let active = null;
    root.addEventListener('pointerdown', (ev) => {
      const h = ev.target.closest('.dg');
      if (!h || active != null) return;
      active = ev.pointerId;
      // In WebKit the mouse press behind a pointer drag still starts a text selection across the page; Chrome does not.
      // Cancelling the press also cancels its focus, so the handle takes focus itself and the arrow keys carry on.
      ev.preventDefault();
      h.focus({ preventScroll: true });
      // The drawing is scaled, so pointer movement is divided by the scale to stay in the 360 x 200 units of data-b.
      const k = d.getBoundingClientRect().width / 360, x0 = ev.clientX, y0 = ev.clientY, bx = px(d, '--dx'), by = px(d, '--dy');
      h.setPointerCapture(ev.pointerId);
      d.classList.add('dr');
      const mine = (m) => m.pointerId === active;
      const move = (m) => { if (mine(m)) nudge(d, h, bx + (m.clientX - x0) / k, by + (m.clientY - y0) / k); };
      const end = (m) => {
        if (!mine(m)) return;
        active = null;
        d.classList.remove('dr');
        for (const [type, fn] of handlers) h.removeEventListener(type, fn);
        if (h.hasPointerCapture(m.pointerId)) h.releasePointerCapture(m.pointerId);
        if (h.dataset.back != null) nudge(d, h, 0, 0);
      };
      const handlers = [['pointermove', move], ['pointerup', end], ['pointercancel', end], ['lostpointercapture', end]];
      for (const [type, fn] of handlers) h.addEventListener(type, fn);
    });
  }

  function drawingOf(control) {
    const fig = control.closest('[data-ex-figure]'), host = fig && fig.querySelector('[data-ex]');
    return host && host.shadowRoot ? [data[fig.dataset.exFigure], host.shadowRoot.querySelector('.d'), fig] : [];
  }

  // Wires the controls around every figure in scope. Drawing is the page's call: it calls fit after each render,
  // and a drawn example keeps its scale through the ResizeObserver.
  function mount(scope = document) {
    const onClick = (ev) => {
      const t = ev.target.closest('[data-ex-o],[data-ex-play]');
      if (!t) return;
      const [e, d, fig] = drawingOf(t);
      if (!d) return;
      if (t.dataset.exO != null) {
        // A new version starts unplayed and cuts straight to rest, so only Play moves it.
        const played = d.classList.contains('go') || d.classList.contains('u');
        if (played) d.classList.add('cut');
        d.dataset.s = t.dataset.exO;
        d.classList.remove('go', 'u');
        if (played) { void d.offsetWidth; d.classList.remove('cut'); }
        fig.querySelectorAll('[data-ex-o]').forEach((b) => b.setAttribute('aria-pressed', String(b === t)));
      } else {
        // A keyframe animation cannot turn back midway, so a toggle waits for one still running to finish.
        if (t.dataset.exPlay === '1' && d.getAnimations({ subtree: true }).some((a) => a.animationName && a.playState === 'running')) return;
        d.classList.add('u');
        if (t.dataset.exPlay === '2') { d.classList.remove('go'); void d.offsetWidth; d.classList.add('go'); } else d.classList.toggle('go');
        if (e.snd) sound(e.snd[d.dataset.s] || e.snd[0]);
      }
    };
    const onInput = (ev) => {
      const t = ev.target;
      if (!t.matches || !t.matches('[data-ex-v]')) return;
      const [e, d] = drawingOf(t);
      if (!d) return;
      d.style.setProperty(e.v[0], t.value + e.v[5]);
      t.nextElementSibling.textContent = readout(e.v, t.value);
    };
    const onMotion = () => document.querySelectorAll('[data-ex-rm]').forEach((p) => { p.hidden = !motionQuery.matches; });
    scope.addEventListener('click', onClick);
    scope.addEventListener('input', onInput);
    motionQuery.addEventListener('change', onMotion);
    return () => {
      scope.removeEventListener('click', onClick);
      scope.removeEventListener('input', onInput);
      motionQuery.removeEventListener('change', onMotion);
    };
  }

  window.TasteExamples = { load, has, tile, figure, mount, fit, get reducedMotion() { return motionQuery.matches; } };
})();
