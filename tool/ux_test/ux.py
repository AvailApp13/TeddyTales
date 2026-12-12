"""Стенд пользовательского теста TeddyTales: путь игрока в настоящем приложении.

Открывает готовую веб-сборку (ничего не пересобирает) в Chromium через
Playwright, включает дерево доступности Flutter и нажимает кнопки по их
подписям — как палец игрока. Сервер настоящий (Supabase), сеть — через
прокси сессии. Справка — README.md рядом, карта экранов — screen_map.md.

    import sys; sys.path.insert(0, '/home/user/TeddyTales/tool/ux_test')
    import ux
    u = ux.open('small')                 # 375×667, русский, чистый профиль
    u.start_guest('Тедди')               # «Пропустить…» → имя → главный экран
    u.shot(ux.out('area', 'main.jpg'), zones=True)
    u.open_paw_menu(); u.tap_label('Магазин')
    u.close()

Только чтение: стенд ничего не меняет в коде и в настройках сервера. Учётки
гостей и почты создаются на настоящем сервере — записывайте их
(ux.ACCOUNTS_LOG дописывается сам).
"""
from __future__ import annotations

import base64
import builtins
import datetime as _dt
import hashlib
import json
import math
import os
import random
import re
import time

from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
URL = os.environ.get('UX_URL', 'http://127.0.0.1:8160/TeddyTales/')
CHROME = os.environ.get('UX_CHROME', '/opt/pw-browsers/chromium-1243/chrome-linux64/chrome')
PROXY = os.environ.get('HTTPS_PROXY') or os.environ.get('https_proxy') or ''
CHROME_ARGS = ['--no-sandbox', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
               '--disable-background-timer-throttling', '--disable-renderer-backgrounding',
               '--disable-backgrounding-occluded-windows']
OUT_ROOT = os.environ.get(
    'UX_OUT', '/tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/uxtest')
ACCOUNTS_LOG = os.path.join(OUT_ROOT, 'accounts.jsonl')
TESTER = os.environ.get('UX_TESTER', 'harness')   # кто создаёт учётки (область теста)

VIEWPORTS = {
    'small': (375, 667),    # маленький телефон (iPhone SE)
    'large': (430, 932),    # большой телефон (iPhone Pro Max)
    'tablet': (820, 1180),  # планшет (iPad Air), только вертикально
}
LANGS = {'ru': 'ru-RU', 'en': 'en-US', 'zh': 'zh-CN'}

_fopen = builtins.open

# Узлы доступности Flutter: подпись (aria-label или текст), роль, прямоугольник.
_JS_NODES = r"""() => {
  const out = [];
  for (const e of document.querySelectorAll('flt-semantics')) {
    const r = e.getBoundingClientRect();
    if (r.width < 1 || r.height < 1) continue;
    let label = e.getAttribute('aria-label') || '';
    let isText = false;
    if (!label) {
      let own = '';
      for (const c of e.childNodes) {
        if (c.nodeType === 3) own += c.textContent;
        else if (c.nodeName === 'SPAN') { own += c.textContent; isText = true; }  // обычный текст Flutter
      }
      label = own || (e.childElementCount === 0 ? e.textContent : '');
    }
    const inp = e.querySelector(':scope > input, :scope > textarea');
    const role = e.getAttribute('role') || (inp ? 'textbox' : '') ||
      (e.hasAttribute('flt-tappable') ? 'button' : '') || (isText ? 'text' : '');
    label = (label || '').trim();
    // Flutter дублирует подпись кнопки (aria-label и текст): «Назвать\nНазвать» → «Назвать»
    const ls = label.split('\n').map(s => s.trim()).filter(Boolean);
    const half = ls.length % 2 === 0 ? ls.length / 2 : 0;
    if (half && ls.slice(0, half).join('\n') === ls.slice(half).join('\n')) label = ls.slice(0, half).join('\n');
    else label = ls.filter((s, i) => i === 0 || s !== ls[i - 1]).join('\n');
    if (!label && !role && !inp) continue;
    out.push({label, role, x: r.x, y: r.y, w: r.width, h: r.height,
              checked: e.getAttribute('aria-checked'), selected: e.getAttribute('aria-selected'),
              disabled: e.getAttribute('aria-disabled') === 'true',
              value: inp ? inp.value : null});
  }
  return out; }"""

# Холст Rive с мишкой — самый большой холст `_rr_…` на странице.
_JS_CANVAS = """() => { let best = null;
  for (const c of document.querySelectorAll('canvas')) {
    if (!c.id || !c.id.startsWith('_rr_') || !c.isConnected) continue;
    const r = c.getBoundingClientRect();
    if (r.width < 2 || r.height < 2) continue;
    if (!best || r.width * r.height > best.w * best.h)
      best = {id: c.id, x: r.x, y: r.y, w: r.width, h: r.height, bw: c.width, bh: c.height};
  }
  return best; }"""


class UXError(RuntimeError):
    pass


def out(*parts):
    """Путь в папке результатов (создаёт папки): ux.out('rooms', 'kitchen.jpg')."""
    p = os.path.join(OUT_ROOT, *parts)
    os.makedirs(os.path.dirname(p) if os.path.splitext(p)[1] else p, exist_ok=True)
    return p


def log_account(kind, **kw):
    """Записать созданную учётку в общий журнал (accounts.jsonl)."""
    os.makedirs(OUT_ROOT, exist_ok=True)
    rec = {'kind': kind, 'at': _dt.datetime.now().isoformat(timespec='seconds')}
    rec.update(kw)
    with _fopen(ACCOUNTS_LOG, 'a', encoding='utf-8') as f:
        f.write(json.dumps(rec, ensure_ascii=False) + '\n')
    return rec


_PW = None
_PW_USERS = 0


def _pw_acquire():
    global _PW, _PW_USERS
    if _PW is None:
        _PW = sync_playwright().start()
    _PW_USERS += 1
    return _PW


def _pw_release():
    global _PW, _PW_USERS
    _PW_USERS -= 1
    if _PW_USERS <= 0 and _PW is not None:
        _PW.stop()
        _PW = None
        _PW_USERS = 0


class UX:
    """Открытая страница приложения. Время настоящее; с manual_clock=True его
    можно останавливать для покадровой съёмки (record)."""

    def __init__(self, viewport='small', lang='ru', dpr=1, fresh=True, manual_clock=False,
                 state=None, seed=None, url=URL, verbose=False, offline=False):
        self.vp_name = viewport if isinstance(viewport, str) else '%dx%d' % tuple(viewport)
        self.viewport = VIEWPORTS[viewport] if isinstance(viewport, str) else tuple(viewport)
        self.lang = lang
        self.dpr = dpr
        self.fresh = fresh
        self.manual_clock = manual_clock
        self.state = state
        self.seed = seed if seed is not None else random.randrange(1, 2 ** 31)
        self.url = url
        self.verbose = verbose
        self.offline = offline
        self.console = []
        self.errors = []
        self.requests = []
        self.failed = []
        self.log = []
        self._pw = None

    # ------------------------------------------------------------- запуск
    def say(self, *a):
        line = '[%s %s] ' % (time.strftime('%H:%M:%S'), self.vp_name) + ' '.join(str(x) for x in a)
        self.log.append(line)
        if self.verbose:
            print(line, flush=True)

    def _route(self, route):
        u = route.request.url
        if self.offline and not u.startswith(self._origin) and 'fonts.gstatic.com' not in u:
            self.failed.append(u)
            return route.abort()
        return route.continue_()

    def open(self):
        t0 = time.time()
        w, h = self.viewport
        self._origin = '/'.join(self.url.split('/', 3)[:3]) + '/'
        self._pw = _pw_acquire()
        kw = {'executable_path': CHROME, 'args': CHROME_ARGS}
        if PROXY:
            kw['proxy'] = {'server': PROXY, 'bypass': '127.0.0.1,localhost'}
        self.browser = self._pw.chromium.launch(**kw)
        ckw = dict(viewport={'width': w, 'height': h}, device_scale_factor=self.dpr,
                   locale=LANGS.get(self.lang, self.lang), timezone_id='Europe/Moscow',
                   service_workers='block', has_touch=False, is_mobile=False)
        if self.state and not self.fresh:
            ckw['storage_state'] = self.state
        self.ctx = self.browser.new_context(**ckw)
        self.ctx.route('**/*', self._route)
        if self.manual_clock:
            # Часы идут сами (auto), пока не понадобится покадровая съёмка.
            # Настенное время — настоящее (сервер настоящий); crypto не трогаем.
            cfg = {'mode': 'auto', 'seed': self.seed, 'epoch': int(time.time() * 1000), 'crypto': False}
            js = _fopen(os.path.join(HERE, 'ttclock.js'), encoding='utf-8').read()
            self.ctx.add_init_script('window.__tt_cfg = %s;\n%s' % (json.dumps(cfg), js))
        self.page = self.ctx.new_page()
        self.page.on('console', lambda m: self.console.append(m.text[:300]))
        self.page.on('pageerror', lambda e: self.errors.append(str(e)[:300]))
        self.page.on('requestfinished', lambda r: self._note_req(r, True))
        self.page.on('requestfailed', lambda r: self._note_req(r, False))
        self.cdp = self.ctx.new_cdp_session(self.page)
        self.cdp.send('Emulation.setDeviceMetricsOverride', {
            'width': w, 'height': h, 'screenWidth': w, 'screenHeight': h,
            'deviceScaleFactor': self.dpr, 'mobile': False})
        self.page.goto(self.url, wait_until='load')
        self.page.wait_for_function(
            "() => !!document.querySelector('flt-semantics-placeholder, flt-semantics')", timeout=120000)
        self.enable_semantics()
        self.boot_seconds = time.time() - t0
        self.say('загружено за %.1f с' % self.boot_seconds)
        return self

    def _note_req(self, r, ok):
        u = r.url
        if u.startswith(self._origin):
            return
        if ok:
            self.requests.append(u[:160])
        else:
            self.failed.append('%s (%s)' % (u[:160], r.failure))

    def enable_semantics(self, timeout=30):
        """Включить дерево доступности Flutter (нажать скрытую кнопку)."""
        end = time.time() + timeout
        while time.time() < end:
            if self.page.evaluate("() => document.querySelectorAll('flt-semantics').length") > 1:
                return True
            self.page.evaluate(
                "() => { const e = document.querySelector('flt-semantics-placeholder'); if (e) e.click(); }")
            time.sleep(0.4)
        raise UXError('дерево доступности не включилось')

    def close(self):
        if not self._pw:
            return
        try:
            self.browser.close()
        finally:
            self._pw = None
            _pw_release()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()

    def save_state(self, path):
        """Сохранить профиль (вход, localStorage) — потом open(..., fresh=False, state=path).
        В файле токен входа тестовой учётки: класть только в папку результатов
        (scratchpad), никогда в репозиторий."""
        self.ctx.storage_state(path=path)
        return path

    def user_id(self):
        """id игрока на сервере (из сохранённого входа Supabase в localStorage) или None."""
        raw = self.page.evaluate("""() => { for (let i = 0; i < localStorage.length; i++) {
            const k = localStorage.key(i); if (k.startsWith('sb-') && k.endsWith('-auth-token')) return localStorage.getItem(k); }
            return null; }""")
        if not raw:
            return None
        try:
            return json.loads(raw).get('user', {}).get('id')
        except Exception:  # noqa: BLE001
            return None

    # ------------------------------------------------------------- экран
    def nodes(self):
        return self.page.evaluate(_JS_NODES)

    def labels(self):
        return [n['label'] for n in self.nodes() if n['label']]

    def find(self, text, exact=False, role=None, nodes=None, index=0, visible=True):
        """Узел по подписи: подстрока (или точное совпадение), регистр не важен.
        text может быть списком вариантов (ru/en/zh) или регулярным выражением re.Pattern."""
        nodes = nodes if nodes is not None else self.nodes()
        variants = text if isinstance(text, (list, tuple)) else [text]
        hits = []
        W, H = self.viewport
        for n in nodes:
            lab = n['label']
            if not lab:
                continue
            if role and n['role'] != role:
                continue
            if visible and (n['x'] + n['w'] <= 0 or n['y'] + n['h'] <= 0 or n['x'] >= W or n['y'] >= H):
                continue
            for v in variants:
                if isinstance(v, re.Pattern):
                    ok = bool(v.search(lab))
                elif exact:
                    ok = lab.strip().lower() == v.lower() or lab.split('\n')[0].strip().lower() == v.lower()
                else:
                    ok = v.lower() in lab.lower()
                if ok:
                    hits.append(n)
                    break
        # самые маленькие узлы — самые точные (кнопка, а не вся панель)
        hits.sort(key=lambda n: n['w'] * n['h'])
        if index < len(hits):
            return hits[index]
        return None

    def has(self, text, **kw):
        return self.find(text, **kw) is not None

    def wait_for(self, text, timeout=20, gone=False, **kw):
        """Ждать появления (или исчезновения при gone=True) подписи на экране."""
        end = time.time() + timeout
        while time.time() < end:
            n = self.find(text, **kw)
            if (n is not None) != gone:
                return n or True
            self.sleep(0.25)
        raise UXError('не дождался %s«%s» за %d с; на экране: %s'
                      % ('исчезновения ' if gone else '', text, timeout, self.labels()[:25]))

    def wait_any(self, texts, timeout=20):
        """Ждать любую из подписей; вернуть (подпись, узел)."""
        end = time.time() + timeout
        while time.time() < end:
            ns = self.nodes()
            for t in texts:
                n = self.find(t, nodes=ns)
                if n:
                    return t, n
            self.sleep(0.25)
        raise UXError('ни одна из %s не появилась; на экране: %s' % (texts, self.labels()[:25]))

    def sleep(self, s):
        """Пауза в настоящем времени (часы страницы идут)."""
        self.page.wait_for_timeout(int(s * 1000))

    def wait_settle(self, quiet=1.0, timeout=15, net=True):
        """Ждать, пока экран успокоится: набор подписей не меняется quiet секунд
        и (net=True) нет сетевых запросов в полёте. Мишка дышит всегда — по
        картинке «тишины» не бывает, поэтому смотрим на дерево доступности."""
        end = time.time() + timeout
        last, since = None, time.time()
        nreq = len(self.requests) + len(self.failed)
        while time.time() < end:
            sig = tuple((n['label'], round(n['x']), round(n['y'])) for n in self.nodes())
            k = len(self.requests) + len(self.failed)
            if sig != last or (net and k != nreq):
                last, since, nreq = sig, time.time(), k
            elif time.time() - since >= quiet:
                return True
            self.sleep(0.2)
        return False

    # ------------------------------------------------------------- касания
    def tap(self, x, y, hold=0.0):
        """Нажатие в точке (CSS px)."""
        m = self.page.mouse
        m.move(x, y)
        m.down()
        if hold:
            self.sleep(hold)
        m.up()
        return {'x': x, 'y': y}

    def tap_node(self, n, dx=0.5, dy=0.5):
        return self.tap(n['x'] + n['w'] * dx, n['y'] + n['h'] * dy)

    def tap_label(self, text, timeout=15, settle=0.6, **kw):
        """Найти подпись (ждать до timeout) и нажать её середину."""
        n = self.wait_for(text, timeout=timeout, **kw)
        self.say('нажал «%s»' % n['label'].replace('\n', ' / ')[:60])
        r = self.tap_node(n)
        if settle:
            self.sleep(settle)
        return n

    def try_tap(self, text, timeout=2.0, **kw):
        """Нажать, если подпись есть (за timeout), иначе вернуть None."""
        try:
            return self.tap_label(text, timeout=timeout, **kw)
        except UXError:
            return None

    def swipe(self, x0, y0, x1, y1, ms=300, steps=12, hold_end=0.0):
        """Протянуть пальцем (мышью) от (x0, y0) к (x1, y1) за ms миллисекунд."""
        m = self.page.mouse
        m.move(x0, y0)
        m.down()
        for i in range(1, steps + 1):
            m.move(x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps)
            self.page.wait_for_timeout(max(1, int(ms / steps)))
        if hold_end:
            self.sleep(hold_end)
        m.up()

    def type_text(self, text, field=None, clear=True):
        """Ввести текст: field — подпись поля (нажмём его), иначе в поле в фокусе."""
        if field is not None:
            self.tap_label(field, settle=0.4)
        if clear:
            self.page.keyboard.press('Control+A')
            self.page.keyboard.press('Backspace')
        self.page.keyboard.type(text, delay=20)
        self.sleep(0.3)

    def fields(self):
        """Поля ввода на экране (узлы с role=textbox)."""
        return [n for n in self.nodes() if n['role'] == 'textbox']

    def fill_field(self, i, text):
        """Ввести текст в i-е поле ввода сверху."""
        fs = sorted(self.fields(), key=lambda n: (n['y'], n['x']))
        if i >= len(fs):
            raise UXError('нет поля №%d (полей %d)' % (i, len(fs)))
        self.tap_node(fs[i])
        self.sleep(0.4)
        self.page.keyboard.press('Control+A')
        self.page.keyboard.press('Backspace')
        self.page.keyboard.type(text, delay=20)
        self.sleep(0.3)

    def back(self):
        """«Назад» приложения: кнопка «Назад» на экране, иначе Escape.
        Стрелку браузера (page.go_back) НЕ использовать — она выходит из
        приложения на пустую страницу."""
        n = self.find(self.T_BACK, exact=True, role='button')
        if n:
            self.tap_node(n)
        else:
            self.page.keyboard.press('Escape')
        self.sleep(0.6)

    def check_alive(self):
        """Приложение на месте (страница не ушла, Flutter жив) — иначе UXError."""
        if not self.page.url.startswith(self.url) or not self.page.evaluate(
                "() => !!document.querySelector('flutter-view, flt-glass-pane')"):
            raise UXError('приложение потеряно: страница %s' % self.page.url)

    # ------------------------------------------------------------- мишка
    def bear_canvas(self):
        """Холст Rive с мишкой (CSS px) или None."""
        return self.page.evaluate(_JS_CANVAS)

    def bear_ok(self, min_frac=0.02):
        """Мишка нарисован: холст есть и на нём заметная доля непрозрачных точек."""
        c = self.bear_canvas()
        if not c:
            return False
        png = self.shot(None, clip=(c['x'], c['y'], c['w'], c['h']), fmt='png')
        from PIL import Image
        import io
        im = Image.open(io.BytesIO(png)).convert('RGB').resize((64, 64))
        # сравниваем с тем же местом без мишки нельзя — смотрим, что картинка не однотонная
        px = list(im.getdata())
        mean = [sum(p[i] for p in px) / len(px) for i in range(3)]
        var = sum(sum((p[i] - mean[i]) ** 2 for i in range(3)) for p in px) / len(px)
        return var > 50

    def tap_bear(self, ax=512, ay=640):
        """Тап по мишке в точке артборда 1024×1024 (по умолчанию животик)."""
        c = self.bear_canvas()
        if not c:
            raise UXError('мишки на экране нет')
        s = min(c['w'], c['h']) / 1024.0
        ox, oy = c['x'] + (c['w'] - 1024 * s) / 2, c['y'] + c['h'] - 1024 * s
        return self.tap(ox + ax * s, oy + ay * s)

    # ------------------------------------------------------------- снимки
    def _clip(self, clip):
        W, H = self.viewport
        if clip in (None, 'full'):
            return (0, 0, W, H)
        if clip == 'bear':
            c = self.bear_canvas()
            if not c:
                raise UXError('мишки на экране нет')
            clip = (c['x'], c['y'], c['w'], c['h'])
        x0, y0 = max(0, math.floor(clip[0])), max(0, math.floor(clip[1]))
        x1, y1 = min(W, math.ceil(clip[0] + clip[2])), min(H, math.ceil(clip[1] + clip[3]))
        return (x0, y0, x1 - x0, y1 - y0)

    def shot(self, path=None, clip=None, fmt=None, quality=80, zones=False, grid=False, title=None):
        """Снимок экрана (время не останавливается). path .jpg/.png; clip — 'bear'
        или (x, y, w, h) в CSS px; zones=True — рамки лапы, ленты и колец;
        grid=True — размерная сетка. Возвращает байты."""
        css = self._clip(clip)
        fmt = fmt or ('png' if path and path.lower().endswith('.png') else 'jpeg')
        p = {'format': fmt, 'captureBeyondViewport': False,
             'clip': {'x': css[0], 'y': css[1], 'width': css[2], 'height': css[3], 'scale': 1}}
        if fmt == 'jpeg':
            p['quality'] = quality
        data = base64.b64decode(self.cdp.send('Page.captureScreenshot', p)['data'])
        if zones or grid or title:
            import io
            from PIL import Image
            import grid as _grid
            im = Image.open(io.BytesIO(data))
            zs = self.zones() if zones else None
            res = _grid.overlay(im, dpr=self.dpr, origin=(css[0], css[1]), zones=zs, title=title,
                                draw_grid=grid)
            buf = io.BytesIO()
            res.save(buf, format='JPEG' if fmt == 'jpeg' else 'PNG', quality=quality)
            data = buf.getvalue()
        if path:
            os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
            with _fopen(path, 'wb') as f:
                f.write(data)
        return data

    def zones(self, nodes=None):
        """Рамки «нельзя закрывать» (CSS px): лапа, лента эмоций, кольца ухода,
        кнопки комнаты — по подписям дерева доступности. [(имя, x, y, w, h, цвет)]."""
        import grid as _grid
        return _grid.zones_from_nodes(nodes if nodes is not None else self.nodes())

    def covered(self, box, nodes=None):
        """Какие зоны пересекает прямоугольник box=(x, y, w, h) — для проверки «ничего поверх лапы»."""
        hit = []
        for z in self.zones(nodes):
            name, zx, zy, zw, zh = z[:5]
            ix = min(box[0] + box[2], zx + zw) - max(box[0], zx)
            iy = min(box[1] + box[3], zy + zh) - max(box[1], zy)
            if ix > 0 and iy > 0:
                hit.append((name, round(ix * iy)))
        return hit

    def dump(self, path=None):
        """Подписи и места узлов экрана (для карты экранов)."""
        ns = self.nodes()
        rows = ['%-8s %4d,%4d %4dx%-4d %s' % (n['role'] or '-', n['x'], n['y'], n['w'], n['h'],
                                             n['label'].replace('\n', ' / ')[:80]) for n in ns if n['label'] or n['role']]
        txt = '\n'.join(rows)
        if path:
            with _fopen(path, 'w', encoding='utf-8') as f:
                f.write(txt + '\n')
        return txt

    # ------------------------------------------------------ покадровая съёмка
    def _need_clock(self):
        if not self.manual_clock:
            raise UXError('покадровая съёмка: откройте с manual_clock=True')

    def freeze(self):
        """Остановить время страницы (ручные часы)."""
        self._need_clock()
        self.page.evaluate("() => window.__tt.setMode('manual')")

    def unfreeze(self):
        """Пустить время страницы снова (вровень с настоящим)."""
        self._need_clock()
        self.page.evaluate("() => window.__tt.setMode('auto')")

    def step(self, n=1, ms=1000 / 60):
        """n кадров приложения по 1/60 с (часы должны стоять)."""
        r = None
        if n > 1:
            r = self.page.evaluate('([n, ms]) => window.__tt.run(n, ms)', [n - 1, ms])
        r = self.page.evaluate('([ms]) => window.__tt.step(ms, {})', [ms])
        return r

    def record(self, seconds, fps=30, out_dir=None, clip=None, action=None, pre=0.0, quality=80):
        """Покадровая съёмка: время останавливается, каждый кадр приложения —
        ровно 1/60 с, снимок после каждого 60/fps-го. action() — касание в
        момент pre (время во время него стоит). Кадры f0000.jpg… и meta.json в
        out_dir; после съёмки время снова идёт. Возвращает meta."""
        self._need_clock()
        sub = 60 / fps
        if abs(sub - round(sub)) > 1e-9:
            raise UXError('fps: 60, 30, 20, 15, 12, 10…')
        sub = int(round(sub))
        out_dir = out_dir or out('record', time.strftime('%H%M%S'))
        os.makedirs(out_dir, exist_ok=True)
        css = self._clip(clip)
        self.freeze()
        meta = {'viewport': list(self.viewport), 'dpr': self.dpr, 'fps': fps, 'clip_css': list(css),
                'lang': self.lang, 'frames': [], 'tap': None}
        t0 = self.page.evaluate('() => window.__tt.now()')
        started = time.time()
        n_pre = int(round(pre * fps))
        n_total = n_pre + int(math.ceil(seconds * fps))
        try:
            for i in range(n_total + 1):
                if i > 0:
                    self.step(sub)
                if i == n_pre and action is not None:
                    done = action()
                    meta['tap'] = {'frame': i, 'info': done if isinstance(done, dict) else None}
                t = self.page.evaluate('() => window.__tt.now()')
                name = 'f%04d.jpg' % i
                p = {'format': 'jpeg', 'quality': quality, 'captureBeyondViewport': False,
                     'clip': {'x': css[0], 'y': css[1], 'width': css[2], 'height': css[3], 'scale': 1}}
                data = base64.b64decode(self.cdp.send('Page.captureScreenshot', p)['data'])
                with _fopen(os.path.join(out_dir, name), 'wb') as f:
                    f.write(data)
                meta['frames'].append({'i': i, 'file': name, 't_ms': round(t - t0, 2),
                                       'md5': hashlib.md5(data).hexdigest()})
        finally:
            self.unfreeze()
        meta['real_seconds'] = round(time.time() - started, 1)
        with _fopen(os.path.join(out_dir, 'meta.json'), 'w', encoding='utf-8') as f:
            json.dump(meta, f, ensure_ascii=False, indent=1)
        self.say('снято %d кадров в %s' % (len(meta['frames']), out_dir))
        return meta

    # ------------------------------------------------------ вход и регистрация
    T_SKIP = ['Пропустить и посмотреть', 'Skip and explore', 'Skip', '跳过']
    T_EMAIL = ['Регистрация по почте', 'Sign up with email', 'email', '邮箱']

    def start_guest(self, name='Тедди', to_main=True, timeout=90):
        """Стартовая страница → «Пропустить и посмотреть приложение» → дать имя →
        главный экран (окна поверх закрываются). Создаёт гостя на сервере."""
        self.wait_for(self.T_SKIP, timeout=60)
        self.tap_label(self.T_SKIP)
        try:
            self._onboard(name, timeout=timeout, to_main=to_main)
        finally:
            self.account = log_account('guest', tester=TESTER, user_id=self.user_id(), name=name,
                                       viewport=self.vp_name, lang=self.lang)
        return self

    def register_email(self, email, password, name='Тедди', to_main=True, timeout=90):
        """Стартовая → «Регистрация по почте» → почта и пароль → имя → главный экран."""
        self.wait_for(self.T_EMAIL, timeout=60)
        self.tap_label(self.T_EMAIL)
        self.wait_settle(0.8)
        self._fill_email_form(email, password, register=True)
        res = self._after_submit(timeout=40)
        self.sleep(1.0)
        self.account = log_account('email', tester=TESTER, email=email, password=password,
                                   user_id=self.user_id(), name=name, viewport=self.vp_name,
                                   lang=self.lang, result=res)
        if res != 'ok':
            return res
        self._onboard(name, timeout=timeout, to_main=to_main)
        return 'ok'

    def login_email(self, email, password, to_main=True, timeout=60, name='Тедди'):
        """Стартовая → «Регистрация по почте» → вкладка «Вход» → почта, пароль →
        «Войти» → главный экран. Возвращает 'ok' или текст ошибки с экрана."""
        self.wait_for(self.T_EMAIL, timeout=60)
        self.tap_label(self.T_EMAIL)
        self.wait_settle(0.8)
        tab = self._pick(['Вход', 'Sign in', '登录'], top=True)
        if tab:
            self.tap_node(tab)
            self.sleep(0.6)
        self._fill_email_form(email, password, register=False)
        res = self._after_submit(timeout=40)
        if res == 'ok' and to_main:
            self._onboard(name, timeout=timeout, to_main=True)   # имя — если малыш ещё без имени
        return res

    def _pick(self, variants, top=False):
        """Кнопка с точной подписью: верхняя (вкладка) или нижняя (кнопка отправки) —
        по-китайски у вкладки и кнопки одна подпись «注册»."""
        hits = [n for n in self.nodes() if n['role'] == 'button' and
                any(n['label'].split('\n')[0].strip().lower() == v.lower() for v in variants)]
        if not hits:
            return None
        return min(hits, key=lambda n: n['y']) if top else max(hits, key=lambda n: n['y'])

    def _fill_email_form(self, email, password, register):
        """Экран почты: поле 0 — почта, поле 1 — пароль (кнопка-глаз справа)."""
        fs = sorted(self.fields(), key=lambda n: (n['y'], n['x']))
        if len(fs) < 2:
            raise UXError('на экране почты нет двух полей: %s' % self.labels()[:20])
        self.fill_field(0, email)
        self.fill_field(1, password)
        btn = self._pick(['Зарегистрироваться', 'Create account', '注册'] if register
                         else ['Войти', 'Sign in', '登录'])
        if not btn:
            raise UXError('нет кнопки отправки формы: %s' % self.labels()[:20])
        self.tap_node(btn)

    def _after_submit(self, timeout=40):
        """После отправки формы почты: 'ok' (пошли дальше) или текст ошибки на экране."""
        end = time.time() + timeout
        before = set(self.labels())
        while time.time() < end:
            self.sleep(0.5)
            labs = self.labels()
            for l in labs:
                low = l.lower()
                if any(k in low for k in ('ошибк', 'неверн', 'не удалось', 'invalid', 'error', 'failed',
                                          'уже зарегистр', 'already', '错误', '失败', 'подтверд', 'confirm')):
                    if l not in before:
                        return l
            if self.find(self.T_SKIP) is None and not self.fields():
                return 'ok'
        return 'timeout: %s' % self.labels()[:15]

    # кнопки заставок и окон, которые закрываем по пути к главному экрану
    ONBOARD_BUTTONS = ['Дать имя', 'Назвать', 'Готово', 'Продолжить', 'Начать', 'Далее', 'Позже', 'Не сейчас',
                       'Закрыть', 'Понятно', 'Хорошо', 'Пропустить',
                       'Give a name', 'Name', 'Done', 'Continue', 'Start', 'Next', 'Later', 'Not now', 'Close',
                       'Got it', 'OK', 'Skip', '取名', '完成', '继续', '开始', '下一步', '稍后', '关闭', '好的', '跳过']

    def _onboard(self, name, timeout=90, to_main=True):
        """Пройти заставки до главного экрана: ввести имя, нажимать кнопки окон."""
        end = time.time() + timeout
        pressed = []
        named = False
        calm = 0
        while time.time() < end:
            ns = self.nodes()
            if self.is_main(ns) and not self._dialog_open(ns):
                calm += 1
                if calm >= 3:
                    self.say('главный экран; нажато: %s' % pressed)
                    self.pressed = pressed
                    return True
                self.sleep(0.4)
                continue
            calm = 0
            fs = [n for n in ns if n['role'] == 'textbox']
            if fs and name and not named:
                self.tap_node(fs[0])
                self.sleep(0.4)
                self.page.keyboard.press('Control+A')
                self.page.keyboard.press('Backspace')
                self.page.keyboard.type(name, delay=25)
                self.sleep(0.4)
                named = True
                pressed.append('имя=' + name)
            btn = None
            stuck = len(pressed) >= 3 and len(set(pressed[-3:])) == 1   # жмём одно и то же — не помогает
            for b in (['Позже', 'Later', '稍后', 'Пропустить', 'Skip', '跳过', 'Закрыть', 'Close', '关闭']
                      if stuck else []) + self.ONBOARD_BUTTONS:
                btn = self.find(b, exact=True, role='button', nodes=ns)
                if btn and not (stuck and btn['label'] == pressed[-1]):
                    break
                btn = None
            if btn and (not pressed or pressed[-1] != btn['label'] or len(pressed) > 0 and time.time() - getattr(self, '_last_press', 0) > 3):
                self.tap_node(btn)
                self._last_press = time.time()
                pressed.append(btn['label'])
                self.say('заставка: «%s»' % btn['label'].replace('\n', ' ')[:40])
                # окно закрывается с анимацией: его кнопки ещё в дереве — не жать их второй раз
                self.sleep(1.2)
                continue
            self.sleep(0.6)
        raise UXError('не дошёл до главного экрана; нажато %s; на экране: %s' % (pressed, self.labels()[:25]))

    # ------------------------------------------------------ главный экран
    # Подписи на трёх языках (lib/l10n/app_*.arb). Плитки ленты — только по-русски.
    T_PAW = ['Главная', 'Home', '首页']
    T_SECTION = {
        'furnish': ['Обставить', 'Decorate', '布置'],
        'shop': ['Магазин', 'Shop', '商店'],
        'learning': ['Обучение', 'Learning', '学习'],
        'catalog': ['Мишки', 'Bears', '小熊'],
    }
    # кольца ухода → комнаты (заказчик 27.09: кольца только переключают комнаты)
    T_ROOM = {
        'play': ['Игра', 'Play', '玩耍'],        # игровая (детская)
        'kitchen': ['Еда', 'Food', '食物'],      # кухня
        'bath': ['Гигиена', 'Hygiene', '卫生'],  # ванная
        'bedroom': ['Сон', 'Sleep', '睡眠'],     # спальня
    }
    ROOM_ALIASES = {'nursery': 'play', 'игровая': 'play', 'детская': 'play', 'кухня': 'kitchen',
                    'ванная': 'bath', 'спальня': 'bedroom', 'сон': 'bedroom', 'еда': 'kitchen',
                    'гигиена': 'bath', 'игра': 'play'}
    T_RINGS_SHOW = ['Показать уход', 'Show care', '显示照顾']
    T_RINGS_HIDE = ['Свернуть уход', 'Hide care', '收起照顾']
    T_PROFILE = ['Профиль', 'Profile', '档案', '我的']
    T_SETTINGS = ['Настройки', 'Settings', '设置']
    T_CLOSE = ['Закрыть', 'Close', '关闭']
    T_BACK = ['Назад', 'Back', '返回']
    LANG_NAMES = {'ru': 'Русский', 'en': 'English', 'zh': '中文'}

    def is_main(self, nodes=None):
        """Главный экран: лапа внизу (кнопка «Главная») доступна — окон поверх нет."""
        ns = nodes if nodes is not None else self.nodes()
        return self.find(self.T_PAW, exact=True, role='button', nodes=ns) is not None

    def _dialog_open(self, nodes):
        return any(n['role'] in ('dialog', 'alertdialog') for n in nodes)

    def ensure_main(self, timeout=25):
        """Вернуться на главный экран: закрыть окна, листы и разделы
        («Закрыть», «Пропустить», «Позже», «Назад», системная «Назад»)."""
        end = time.time() + timeout
        tries = 0
        while time.time() < end:
            ns = self.nodes()
            if self.is_main(ns) and not self._dialog_open(ns):
                # открытое меню лапы закрываем той же лапой
                if self.find(self.T_SECTION['furnish'], exact=True, role='button', nodes=ns) and \
                        self.find(self.T_SECTION['shop'], exact=True, role='button', nodes=ns):
                    self.tap_node(self.find(self.T_PAW, exact=True, role='button', nodes=ns))
                    self.sleep(0.6)
                    continue
                return True
            self.check_alive()
            btn = None
            for group in (self.T_CLOSE, ['Готово', 'Done', '完成'], ['Пропустить', 'Skip', '跳过'],
                          ['Позже', 'Later', '稍后'], ['Не сейчас', 'Not now'], ['Отмена', 'Cancel', '取消'],
                          self.T_BACK):
                btn = self.find(group, exact=True, role='button', nodes=ns)
                if btn:
                    break
            if btn:
                self.tap_node(btn)
            elif tries % 2 == 0:
                self.page.keyboard.press('Escape')
            else:
                # лист без кнопки закрытия: нажать затемнение над ним
                self.tap(self.viewport[0] / 2, self.viewport[1] * 0.12)
            tries += 1
            self.sleep(0.7)
        raise UXError('не вернулся на главный экран; на экране: %s' % self.labels()[:20])

    def open_paw_menu(self):
        """Раскрыть меню лапы (Обставить, Магазин, Обучение, Мишки)."""
        if self.find(self.T_SECTION['shop'], exact=True, role='button') and \
                self.find(self.T_SECTION['furnish'], exact=True, role='button'):
            return True
        self.tap_label(self.T_PAW, exact=True, role='button', settle=0.9)
        self.wait_for(self.T_SECTION['shop'], exact=True, role='button', timeout=5)
        return True

    def open_section(self, key):
        """Раздел из меню лапы: 'furnish' | 'shop' | 'learning' | 'catalog'."""
        self.open_paw_menu()
        self.tap_label(self.T_SECTION[key], exact=True, role='button', settle=1.0)
        self.wait_settle(0.8, timeout=10)
        return self

    def open_shop(self):
        return self.open_section('shop')

    def open_furnish(self):
        return self.open_section('furnish')

    def open_learning(self):
        return self.open_section('learning')

    def open_catalog(self):
        return self.open_section('catalog')

    def open_room_menu(self):
        """Раскрыть кольца ухода (они же переключатель комнат). Через 3 с без
        касаний ряд сворачивается сам — сразу после вызова нажимайте кольцо."""
        if self.find(self.T_RINGS_HIDE):
            return True
        self.tap_label(self.T_RINGS_SHOW, settle=0.5)
        return True

    def go_room(self, name):
        """Перейти в комнату: 'play' (игровая) | 'kitchen' | 'bath' | 'bedroom'
        (или по-русски: игровая, кухня, ванная, спальня)."""
        key = self.ROOM_ALIASES.get(str(name).lower(), name)
        if key not in self.T_ROOM:
            raise UXError('комнаты %r нет: play | kitchen | bath | bedroom' % name)
        for attempt in range(3):
            self.open_room_menu()
            n = self.find([re.compile(r'^%s\b' % re.escape(v)) for v in self.T_ROOM[key]])
            if n:
                self.tap_node(n)
                self.sleep(1.2)
                self.wait_settle(0.8, timeout=8)
                self.room = key
                return self
            self.sleep(0.5)
        raise UXError('кольцо комнаты %s не нашлось; на экране: %s' % (key, self.labels()[:20]))

    def open_profile(self):
        """Профиль — круглая кнопка справа вверху."""
        self.tap_label(self.T_PROFILE, exact=True, role='button', settle=1.0)
        self.wait_settle(0.8, timeout=10)
        return self

    def scroll_to(self, text, max_swipes=8, x=None, dy=None, **kw):
        """Листать экран вверх, пока подпись не окажется на экране целиком."""
        W, H = self.viewport
        x = x if x is not None else W / 2
        dy = dy or H * 0.45
        for _ in range(max_swipes + 1):
            n = self.find(text, **kw)
            if n and n['y'] >= 0 and n['y'] + n['h'] <= H - 10:
                return n
            self.page.mouse.move(x, H * 0.6)
            self.page.mouse.wheel(0, dy)
            self.sleep(0.6)
        raise UXError('не долистал до «%s»; на экране: %s' % (text, self.labels()[:20]))

    T_IN_SETTINGS = ['Звуки в игре', 'Game sounds', '游戏音效', 'Тихие часы', 'Quiet hours', '免打扰']

    def open_settings(self):
        """Профиль → «Настройки» (в профиле это ссылка «Настройки / язык и
        уведомления»; сам экран настроек узнаём по «Звуки в игре» / «Тихие часы»)."""
        if not self.find(self.T_IN_SETTINGS, visible=False):
            # в пролистанном профиле «Изменить имя» за краем экрана — ищем и невидимые
            if not self.find(['Изменить имя', 'Change the name', '修改名字'], visible=False):
                self.open_profile()
            n = self.scroll_to([re.compile(r'^(Настройки|Settings|设置)\n')], role='button')
            self.tap_node(n)
            self.sleep(1.0)
            self.wait_for(self.T_IN_SETTINGS, timeout=10)
        self.wait_settle(0.8, timeout=10)
        return self

    def set_language(self, code):
        """Сменить язык в настройках: 'ru' | 'en' | 'zh'. Возвращает на главный экран."""
        self.open_settings()
        n = self.scroll_to(self.LANG_NAMES[code], exact=True)
        self.tap_node(n)
        self.sleep(1.2)
        self.lang = code
        self.ensure_main()
        return self

    # ---------------------------------------------- плитки-инструменты ленты
    # Лента эмоций — не предмет теста. Две первые плитки и «Повзрослеть» в
    # профиле — только инструменты, чтобы попасть к нужному герою и стадии.
    # С 08.12 плитка — по кругу пять стадий мальчика; с 12.12 у девочки так
    # же (её малышка), названия у неё в женском роде.
    STAGE_LOOKS = ('Ребёнок', 'Новорождённый', 'Новорождённая', 'Малыш',
                   'Первые шаги', 'Подрастающий', 'Подрастающая', 'Взрослый',
                   'Взрослая')
    STAGE_TILE = {'newborn': ('Новорождённый', 'Новорождённая'), 'baby': ('Малыш',),
                  'steps': ('Первые шаги',), 'growing': ('Подрастающий', 'Подрастающая'),
                  'adult': ('Взрослый', 'Взрослая'),
                  # «ребёнок» — любая из стадий 3–5 (как до 08.12)
                  'child': ('Ребёнок', 'Первые шаги', 'Подрастающий', 'Подрастающая',
                            'Взрослый', 'Взрослая')}

    def _strip_tile(self, starts):
        for n in self.nodes():
            if n['role'] == 'button' and n['label'].startswith(starts) and \
                    ('показать' in n['label'] or 'позже' in n['label']):
                return n
        return None

    def set_hero_via_tile(self, hero):
        """Плитка «Мальчик / Девочка» (первая в ленте): показать героя до
        перезапуска (на сервер не уходит). hero: 'boy' | 'girl'."""
        want = 'Девочка' if hero in ('girl', 'Девочка', 'девочка') else 'Мальчик'
        for _ in range(3):
            t = self._strip_tile(('Мальчик', 'Девочка'))
            if t is None:
                raise UXError('плитки героя нет (лента видна только в игровой на главном экране)')
            if t['label'].startswith(want):
                self.sleep(1.5)   # риг грузится не мгновенно
                return self
            self.tap_node(t)
            self.sleep(2.0)
        raise UXError('герой не переключился на %s' % want)

    def set_stage_via_tile(self, stage):
        """Плитка стадии (вторая в ленте): «Новорождённый → Малыш → Первые
        шаги → Подрастающий → Взрослый» по кругу (с 08.12), до перезапуска.
        stage: 'newborn' | 'baby' | 'steps' | 'growing' | 'adult' | 'child'
        (любая из 3–5) или подпись по-русски. С 12.12 у девочки так же (её
        малышка); у неё новорождённая — «Новорождённая»."""
        want = self.STAGE_TILE.get(stage, (stage,))
        for _ in range(6):
            t = self._strip_tile(self.STAGE_LOOKS)
            if t is None:
                raise UXError('плитки стадии нет (лента видна в игровой на главном экране)')
            if t['label'].startswith(want):
                self.sleep(1.5)
                return self
            if 'позже' in t['label']:
                raise UXError('у девочки малыша нет: плитка «%s»' % t['label'].replace('\n', ' '))
            self.tap_node(t)
            self.sleep(2.0)
        raise UXError('стадия не выбралась: %s' % (want,))

    def grow_up_via_profile(self):
        """Профиль → «Рост и развитие» → «Повзрослеть» (только на телефоне,
        следующий ответ сервера откатывает стадию). Инструмент, не предмет теста."""
        self.open_profile()
        n = self.scroll_to(['Рост и развитие', 'Growth & development', '成长与发育'])
        self.tap_node(n)
        self.sleep(1.0)
        self.tap_label(['Повзрослеть', 'Grow up', '长大一步'], settle=1.0)
        return self


def open(viewport='small', lang='ru', dpr=1, fresh=True, manual_clock=False, **kw):  # noqa: A001
    """Открыть приложение на стартовой странице (чистый профиль при fresh=True).
    viewport: 'small' 375×667 | 'large' 430×932 | 'tablet' 820×1180 | (w, h)."""
    return UX(viewport=viewport, lang=lang, dpr=dpr, fresh=fresh, manual_clock=manual_clock, **kw).open()


def contact_sheet(frames, out_path, cols=4, cell_w=300, labels=None, title=None, quality=80):
    """Лист кадров (раскадровка): frames — пути к картинкам или папка съёмки
    record() (берётся каждый кадр из meta.json; подпись — время в мс).
    labels — подписи под кадрами. Сохраняет JPEG, возвращает путь."""
    from PIL import Image, ImageDraw
    import grid as _grid
    if isinstance(frames, str) and os.path.isdir(frames):
        meta = json.load(_fopen(os.path.join(frames, 'meta.json'), encoding='utf-8'))
        labels = labels or ['%d · %+.0f мс' % (f['i'], f['t_ms']) for f in meta['frames']]
        frames = [os.path.join(frames, f['file']) for f in meta['frames']]
    if not frames:
        raise UXError('нет кадров для листа')
    font = _grid._font(14)
    cells = []
    for i, p in enumerate(frames):
        im = Image.open(p).convert('RGB')
        k = cell_w / im.width
        im = im.resize((cell_w, max(1, int(im.height * k))), Image.LANCZOS)
        lab = (labels[i] if labels and i < len(labels) else os.path.basename(p))
        cell = Image.new('RGB', (cell_w, im.height + 22), (24, 24, 26))
        cell.paste(im, (0, 0))
        ImageDraw.Draw(cell).text((6, im.height + 3), str(lab)[:48], font=font, fill=(235, 235, 235))
        cells.append(cell)
    ch = max(c.height for c in cells)
    rows = (len(cells) + cols - 1) // cols
    head = 30 if title else 0
    page = Image.new('RGB', (cols * (cell_w + 6) + 6, head + rows * (ch + 6) + 6), (14, 14, 16))
    if title:
        ImageDraw.Draw(page).text((8, 6), title, font=_grid._font(18), fill=(240, 240, 240))
    for i, c in enumerate(cells):
        page.paste(c, (6 + (i % cols) * (cell_w + 6), head + 6 + (i // cols) * (ch + 6)))
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    page.save(out_path, quality=quality)
    return out_path


def overlay_zones(src, out_path, zones, dpr=1, origin=(0, 0), grid=True, title=None):
    """Рамки «нельзя закрывать» и размерная сетка поверх готового снимка.
    zones — u.zones() того же момента (CSS px)."""
    import grid as _grid
    return _grid.overlay(src, out_path, dpr=dpr, origin=origin, zones=zones, title=title, draw_grid=grid)
