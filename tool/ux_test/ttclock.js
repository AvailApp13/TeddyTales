// Ручные часы страницы для покадровой съёмки (стенд TeddyTales).
// Вставляется до загрузки приложения (page.add_init_script). Подменяет:
//   requestAnimationFrame / cancelAnimationFrame, setTimeout / setInterval / clear*,
//   performance.now, Date.now / new Date(), Math.random, crypto.getRandomValues.
// Два режима:
//   manual — время стоит; двигает его только __tt.step(ms): по порядку срабатывают
//            созревшие таймеры, затем один раз — накопленные rAF с отметкой
//            виртуального времени (один «кадр» приложения);
//   auto   — часы идут сами, вровень с настоящим временем (таймеры и rAF — настоящие).
// Каждый таймер и каждый rAF выполняется отдельной задачей браузера (между ними
// проходят микрозадачи, как в обычной жизни) — порядок событий приложения прежний.
(() => {
  'use strict';
  const W = window;
  if (W.__tt || W.top !== W) return;
  const CFG = Object.assign(
    { mode: 'manual', seed: 20261129, epoch: 1795942800000, crypto: true },
    W.__tt_cfg || {});

  const real = {
    setTimeout: W.setTimeout.bind(W),
    clearTimeout: W.clearTimeout.bind(W),
    clearInterval: W.clearInterval.bind(W),
    raf: W.requestAnimationFrame.bind(W),
    caf: W.cancelAnimationFrame.bind(W),
    perfNow: W.performance.now.bind(W.performance),
    Date: W.Date,
    random: Math.random,
  };

  // ---- часы -------------------------------------------------------------
  let mode = 'manual';
  let vnow = 0;                 // виртуальные миллисекунды (performance.now)
  let autoV0 = 0, autoBase = 0; // auto: vnow = autoV0 + (настоящее − autoBase)
  const now = () => (mode === 'auto' ? autoV0 + (real.perfNow() - autoBase) : vnow);

  const stat = { timersSet: 0, timersFired: 0, rafSet: 0, rafFired: 0, steps: 0, errors: 0 };
  let activity = 0;   // счётчик «что-то происходило» — для ожидания тишины
  let inflight = 0;   // настоящие асинхронные дела в полёте (сеть, wasm, картинки)
  const errors = [];

  function fail(e) {
    stat.errors++;
    errors.push(String(e && e.stack || e).slice(0, 600));
    real.setTimeout(() => { throw e; }, 0);
  }

  // ---- таймеры ----------------------------------------------------------
  let seq = 0;
  let nextId = 1000001;
  const timers = new Map();   // id → {id, due, fn, args, every, seq, h}
  const rafs = new Map();     // id → {id, fn, h}

  function arm(t) {
    t.h = real.setTimeout(() => fire(t), Math.max(0, t.due - now()));
  }

  function fire(t) {
    if (timers.get(t.id) !== t) return;
    if (t.every == null) {
      timers.delete(t.id);
    } else {
      t.due += t.every;
      t.seq = seq++;
      if (mode === 'auto') arm(t);
    }
    stat.timersFired++;
    activity++;
    try {
      if (typeof t.fn === 'function') t.fn.apply(W, t.args);
      else (0, eval)(String(t.fn));
    } catch (e) { fail(e); }
  }

  function addTimer(fn, delay, args, repeat) {
    let d = Number(delay);
    if (!(d > 0)) d = 0;
    const t = {
      id: nextId++, due: now() + d, fn, args,
      every: repeat ? Math.max(d, 1) : null, seq: seq++, h: null,
    };
    if (repeat) t.due = now() + t.every;
    timers.set(t.id, t);
    stat.timersSet++;
    activity++;
    if (mode === 'auto') arm(t);
    return t.id;
  }

  function dropTimer(id) {
    const t = timers.get(id);
    if (t) {
      timers.delete(id);
      if (t.h != null) real.clearTimeout(t.h);
      activity++;
    } else if (id != null) {
      real.clearTimeout(id);
    }
  }

  W.setTimeout = function (fn, delay, ...args) { return addTimer(fn, delay, args, false); };
  W.setInterval = function (fn, delay, ...args) { return addTimer(fn, delay, args, true); };
  W.clearTimeout = dropTimer;
  W.clearInterval = dropTimer;

  function armRaf(r) {
    r.h = real.raf((ts) => {
      if (rafs.get(r.id) !== r) return;
      rafs.delete(r.id);
      stat.rafFired++;
      activity++;
      try { r.fn(autoV0 + (ts - autoBase)); } catch (e) { fail(e); }
    });
  }

  W.requestAnimationFrame = function (fn) {
    const r = { id: nextId++, fn, h: null };
    rafs.set(r.id, r);
    stat.rafSet++;
    activity++;
    if (mode === 'auto') armRaf(r);
    return r.id;
  };
  W.cancelAnimationFrame = function (id) {
    const r = rafs.get(id);
    if (r) {
      rafs.delete(id);
      if (r.h != null) real.caf(r.h);
      activity++;
    }
  };

  // ---- время ------------------------------------------------------------
  try {
    Object.defineProperty(W.performance, 'now', { value: () => now(), configurable: true, writable: true });
  } catch (e) { W.performance.now = () => now(); }

  const wall = () => Math.floor(CFG.epoch + now());
  const RDate = real.Date;
  const FDate = new Proxy(RDate, {
    construct(target, args, newTarget) {
      const nt = newTarget === FDate ? target : newTarget;
      return Reflect.construct(target, args.length === 0 ? [wall()] : args, nt);
    },
    apply(target) { return new target(wall()).toString(); },
    get(target, prop) {
      if (prop === 'now') return wall;
      return Reflect.get(target, prop);
    },
  });
  W.Date = FDate;

  // ---- случайность с зерном (mulberry32) --------------------------------
  function prng(seed) {
    let a = seed >>> 0;
    return () => {
      a = (a + 0x6D2B79F5) >>> 0;
      let t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }
  let rnd = prng(CFG.seed);
  let rndCalls = 0;
  if (CFG.seed != null) {
    Math.random = () => { rndCalls++; return rnd(); };
  }
  if (CFG.crypto && CFG.seed != null && W.crypto && W.crypto.getRandomValues) {
    const crnd = prng((CFG.seed ^ 0x9E3779B9) >>> 0);
    const fill = (arr) => {
      const u8 = new Uint8Array(arr.buffer, arr.byteOffset, arr.byteLength);
      for (let i = 0; i < u8.length; i++) u8[i] = Math.floor(crnd() * 256);
      return arr;
    };
    try { W.crypto.getRandomValues = fill; } catch (e) { /* оставить настоящую */ }
    if (W.crypto.randomUUID) {
      try {
        W.crypto.randomUUID = () => {
          const b = fill(new Uint8Array(16));
          b[6] = (b[6] & 0x0f) | 0x40; b[8] = (b[8] & 0x3f) | 0x80;
          const h = [...b].map((x) => x.toString(16).padStart(2, '0')).join('');
          return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
        };
      } catch (e) { /* оставить настоящую */ }
    }
  }

  // ---- настоящие асинхронные дела: считаем, чтобы дождаться их конца ------
  function track(p) {
    if (!p || typeof p.then !== 'function') return p;
    inflight++; activity++;
    const done = () => { inflight--; activity++; };
    p.then(done, done);
    return p;
  }
  function wrap(obj, name) {
    const orig = obj && obj[name];
    if (typeof orig !== 'function') return;
    const f = function (...a) { return track(orig.apply(this, a)); };
    try { Object.defineProperty(obj, name, { value: f, configurable: true, writable: true }); } catch (e) { /* нет */ }
  }
  wrap(W, 'fetch');
  wrap(W, 'createImageBitmap');
  if (W.Response) for (const m of ['arrayBuffer', 'blob', 'text', 'json', 'formData', 'bytes']) wrap(W.Response.prototype, m);
  if (W.Blob) for (const m of ['arrayBuffer', 'text']) wrap(W.Blob.prototype, m);
  if (W.ReadableStreamDefaultReader) wrap(W.ReadableStreamDefaultReader.prototype, 'read');
  if (W.WebAssembly) for (const m of ['instantiate', 'instantiateStreaming', 'compile', 'compileStreaming']) wrap(W.WebAssembly, m);
  if (W.ImageDecoder) wrap(W.ImageDecoder.prototype, 'decode');
  if (W.HTMLImageElement) wrap(W.HTMLImageElement.prototype, 'decode');
  if (W.FontFace) wrap(W.FontFace.prototype, 'load');
  if (W.XMLHttpRequest) {
    const send = W.XMLHttpRequest.prototype.send;
    W.XMLHttpRequest.prototype.send = function (...a) {
      inflight++; activity++;
      this.addEventListener('loadend', () => { inflight--; activity++; }, { once: true });
      return send.apply(this, a);
    };
  }
  // <script src> и <img>, вставленные в страницу: ждём load / error
  try {
    new MutationObserver((list) => {
      for (const m of list) for (const n of m.addedNodes) {
        if ((n instanceof HTMLScriptElement && n.src) || (n instanceof HTMLImageElement && n.src && !n.complete)) {
          inflight++; activity++;
          const done = () => { inflight--; activity++; n.removeEventListener('load', done); n.removeEventListener('error', done); };
          n.addEventListener('load', done); n.addEventListener('error', done);
        }
      }
    }).observe(document, { childList: true, subtree: true });
  } catch (e) { /* нет */ }

  // ---- настоящая «следующая задача браузера» -----------------------------
  const mc = new MessageChannel();
  const waiters = [];
  mc.port1.onmessage = () => { const r = waiters.shift(); if (r) r(); };
  const nextTask = () => new Promise((r) => { waiters.push(r); mc.port2.postMessage(0); });
  const realSleep = (ms) => new Promise((r) => real.setTimeout(r, ms));
  const realFrame = () => new Promise((r) => real.raf(() => r()));

  function nextDue(limit) {
    let best = null;
    for (const t of timers.values()) {
      if (t.due <= limit && (best === null || t.due < best.due || (t.due === best.due && t.seq < best.seq))) best = t;
    }
    return best;
  }

  async function runDue(limit) {
    let n = 0;
    for (;;) {
      const t = nextDue(limit);
      if (!t) break;
      if (t.due > vnow) vnow = t.due;
      fire(t);
      n++;
      await nextTask();
      if (n >= 20000) { errors.push('runDue: больше 20000 таймеров за шаг'); break; }
    }
    return n;
  }

  let busy = false;
  async function guard(f) {
    if (mode !== 'manual') throw new Error('ttclock: часы не в ручном режиме');
    if (busy) throw new Error('ttclock: предыдущий шаг ещё идёт');
    busy = true;
    try { return await f(); } finally { busy = false; }
  }

  // Ждать тишины: созревшие (нулевые) таймеры выполнены, настоящих дел в полёте
  // нет, новых событий не появлялось `quiet` проверок подряд с паузой `gap` мс.
  async function settleInner(quiet, gap, maxMs) {
    const t0 = real.perfNow();
    let calm = 0, ran = 0, loops = 0;
    while (calm < quiet) {
      const a0 = activity;
      const n = await runDue(vnow);
      ran += n;
      if (gap > 0) await realSleep(gap); else await nextTask();
      loops++;
      if (n === 0 && inflight === 0 && activity === a0) calm++; else calm = 0;
      if (real.perfNow() - t0 > maxMs) break;
    }
    return { ran, loops, calm, inflight, ms: real.perfNow() - t0 };
  }

  // Один кадр приложения: время вперёд на ms, таймеры по порядку, затем rAF.
  async function stepInner(ms) {
    const target = vnow + ms;
    const nt = await runDue(target);
    vnow = target;
    const batch = [...rafs.values()];
    rafs.clear();
    for (const r of batch) {
      stat.rafFired++;
      activity++;
      try { r.fn(vnow); } catch (e) { fail(e); }
      await nextTask();
    }
    stat.steps++;
    return { t: vnow, timers: nt, rafs: batch.length };
  }

  const api = {
    cfg: CFG,
    real,
    get mode() { return mode; },
    now,
    wall,
    setMode(m) {
      if (m === mode) return mode;
      if (busy) throw new Error('ttclock: идёт шаг');
      if (m === 'manual') {
        vnow = now();
        mode = 'manual';
        for (const t of timers.values()) { if (t.h != null) real.clearTimeout(t.h); t.h = null; }
        for (const r of rafs.values()) { if (r.h != null) real.caf(r.h); r.h = null; }
      } else {
        autoV0 = vnow; autoBase = real.perfNow();
        mode = 'auto';
        for (const t of timers.values()) arm(t);
        for (const r of rafs.values()) armRaf(r);
      }
      return mode;
    },
    // шаг + ожидание тишины; opts: {quiet, gap, max, frames} — frames настоящих
    // кадров браузера подождать в конце (чтобы холсты дошли до экрана)
    step(ms, opts) {
      const o = Object.assign({ quiet: 2, gap: 0, max: 20000, frames: 0 }, opts || {});
      return guard(async () => {
        const s = await stepInner(ms);
        const q = await settleInner(o.quiet, o.gap, o.max);
        for (let i = 0; i < o.frames; i++) await realFrame();
        return Object.assign(s, { settle: q, pendingRaf: rafs.size, timersLeft: timers.size, rnd: rndCalls });
      });
    },
    // несколько кадров подряд без снимков (перемотка)
    run(n, ms, opts) {
      const o = Object.assign({ quiet: 2, gap: 0, max: 20000 }, opts || {});
      return guard(async () => {
        let last = null;
        for (let i = 0; i < n; i++) {
          last = await stepInner(ms);
          await settleInner(o.quiet, o.gap, o.max);
        }
        return Object.assign(last || { t: vnow }, { pendingRaf: rafs.size, timersLeft: timers.size, rnd: rndCalls });
      });
    },
    settle(opts) {
      const o = Object.assign({ quiet: 2, gap: 0, max: 20000, frames: 0 }, opts || {});
      return guard(async () => {
        const q = await settleInner(o.quiet, o.gap, o.max);
        for (let i = 0; i < o.frames; i++) await realFrame();
        return Object.assign(q, { t: vnow, pendingRaf: rafs.size, timersLeft: timers.size, rnd: rndCalls });
      });
    },
    reseed(seed) { rnd = prng(seed); rndCalls = 0; },
    info() {
      return {
        mode, t: now(), wall: wall(), timers: timers.size, rafs: rafs.size, inflight, activity,
        rnd: rndCalls, stat: Object.assign({}, stat), errors: errors.slice(-5),
        due: [...timers.values()].map((t) => [Math.round((t.due - now()) * 10) / 10, t.every]).sort((a, b) => a[0] - b[0]).slice(0, 12),
      };
    },
  };
  Object.defineProperty(W, '__tt', { value: api, configurable: false, writable: false });
  W.__tt_step = (ms, opts) => api.step(ms, opts);

  if (CFG.mode === 'auto') api.setMode('auto');
})();
