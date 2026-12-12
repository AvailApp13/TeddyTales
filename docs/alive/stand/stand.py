"""Стенд покадровой съёмки настоящего приложения TeddyTales (готовая веб-сборка).

Время страницы — ручное (ttclock.js): каждый кадр приложения получает ровно
1/60 с, снимок делается после шага. Съёмка не зависит от скорости рендера.

    import sys; sys.path.insert(0, '<папка стенда>')
    import stand
    s = stand.open(viewport=(393, 852), hero='boy', face='v2')   # игровая, лента видна
    s.record_idle(2.0, fps=30, out='.../idle')                    # покой
    s.record_face(2, pre=0.5, post=1.5, fps=30, out='.../laugh')  # плитка «2 Смех»
    s.close()

Справка — README.md рядом.
"""
from __future__ import annotations

import base64
import builtins
import datetime as _dt
import hashlib
import json
import math
import os
import time

from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
URL = os.environ.get('TT_URL', 'http://127.0.0.1:8151/TeddyTales/')
CHROME = os.environ.get('TT_CHROME', '/opt/pw-browsers/chromium-1243/chrome-linux64/chrome')
CHROME_ARGS = ['--no-sandbox', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
               '--disable-background-timer-throttling', '--disable-renderer-backgrounding',
               '--disable-backgrounding-occluded-windows']
FONT_CACHE = os.path.join(HERE, 'fontcache')
SIM_FPS = 60  # частота кадров приложения — как на телефоне

_fopen = builtins.open
FACES = json.load(_fopen(os.path.join(HERE, 'faces.json'), encoding='utf-8'))
CLIPS = json.load(_fopen(os.path.join(HERE, 'clips.json'), encoding='utf-8'))

# Лента: отступ слева 16, плитка 84, зазор 8, справа 56 (emotion_test_strip.dart:33–35, 191)
TILE_W, TILE_GAP, STRIP_LEFT, STRIP_RIGHT = 84, 8, 16, 56
TILE_STEP = TILE_W + TILE_GAP
# плитка героя, плитка стадии «Ребёнок / Новорождённый / Малыш» (01.12, без
# номера), плитка «Подрос» (макет анимации роста, 05.12, без номера) и
# эмоции 1–50; номер плитки n — на месте n + 2
TILE_LEAD = 3
TILE_COUNT = len(FACES) + TILE_LEAD
STAGE_TITLES = ('Ребёнок', 'Новорождённый', 'Малыш')

# Области артборда 1024×1024 (приблизительно, по снимку мальчика): вся голова
# с капюшоном и лицо. Точные рамки можно передать clip=('artboard', x0, y0, x1, y1).
ART_BOXES = {
    'head': (230, 0, 795, 580),
    'face': (320, 230, 715, 560),
}

_JS_NODES = """() => [...document.querySelectorAll('flt-semantics')]
  .filter(e => e.childElementCount === 0 && e.textContent)
  .map(e => { const r = e.getBoundingClientRect();
    return {text: e.textContent, role: e.getAttribute('role'), x: r.x, y: r.y, w: r.width, h: r.height}; })"""

_JS_CANVAS = """() => { let best = null;
  for (const c of document.querySelectorAll('canvas')) {
    if (!c.id || !c.id.startsWith('_rr_') || !c.isConnected) continue;
    const r = c.getBoundingClientRect();
    if (r.width < 2 || r.height < 2) continue;
    if (!best || r.width * r.height > best.w * best.h)
      best = {id: c.id, x: r.x, y: r.y, w: r.width, h: r.height, bw: c.width, bh: c.height};
  }
  return best; }"""


class StandError(RuntimeError):
    pass


# Один Playwright на процесс: несколько стендов подряд или сразу — каждый со своим браузером.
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


class Stand:
    """Открытая страница приложения в игровой, часы ручные."""

    def __init__(self, viewport=(393, 852), dpr=2, hero='boy', face='v2', seed=20261129,
                 boot='manual', url=URL, epoch='2026-11-29T12:00:00+03:00',
                 calm=6.0, present_frames=0, sim_fps=SIM_FPS, verbose=False):
        self.viewport = tuple(viewport)
        self.dpr = dpr
        self.hero = hero
        self.face = face
        self.seed = seed
        self.boot = boot
        self.url = url
        self.epoch_iso = epoch
        self.epoch_ms = int(_dt.datetime.fromisoformat(epoch).timestamp() * 1000)
        self.calm = calm                      # сколько секунд дать экрану успокоиться после входа
        self.present_frames = present_frames  # настоящих кадров браузера ждать перед снимком
        self.verbose = verbose
        self.sim_fps = sim_fps                # частота кадров приложения (60 — обычный телефон)
        self.dt = 1000.0 / sim_fps
        self.t = 0.0            # виртуальное время страницы, мс
        self.frames_run = 0     # сколько кадров приложения прошло
        self.log = []
        self.console = []
        self.blocked = []
        self._pw = None

    # ------------------------------------------------------------------ запуск
    def _say(self, *a):
        line = ' '.join(str(x) for x in a)
        self.log.append(line)
        if self.verbose:
            print('[stand]', line, flush=True)

    def _route(self, route):
        url = route.request.url
        if url.startswith(self._origin):
            return route.continue_()
        if 'fonts.gstatic.com' in url:
            # запасные шрифты Flutter: один раз скачать, дальше — из папки (без сети)
            os.makedirs(FONT_CACHE, exist_ok=True)
            p = os.path.join(FONT_CACHE, hashlib.md5(url.encode()).hexdigest() + '.woff2')
            try:
                if not os.path.exists(p):
                    r = route.fetch()
                    if r.status != 200:
                        raise StandError(f'шрифт {r.status}')
                    with _fopen(p, 'wb') as f:
                        f.write(r.body())
                with _fopen(p, 'rb') as f:
                    body = f.read()
                return route.fulfill(status=200, body=body, headers={
                    'content-type': 'font/woff2', 'access-control-allow-origin': '*'})
            except Exception as e:  # noqa: BLE001
                self.blocked.append(url + ' (шрифт не скачался: %s)' % e)
                return route.abort()
        self.blocked.append(url)
        return route.abort()

    def open(self):
        t0 = time.time()
        w, h = self.viewport
        self._origin = self.url.split('/', 3)[0] + '//' + self.url.split('/', 3)[2] + '/'
        self._pw = _pw_acquire()
        self.browser = self._pw.chromium.launch(executable_path=CHROME, args=CHROME_ARGS)
        self.ctx = self.browser.new_context(
            viewport={'width': w, 'height': h}, device_scale_factor=self.dpr,
            locale='ru-RU', timezone_id='Europe/Moscow', service_workers='block')
        self.ctx.route('**/*', self._route)
        cfg = {'mode': 'manual' if self.boot == 'manual' else 'auto',
               'seed': self.seed, 'epoch': self.epoch_ms}
        js = _fopen(os.path.join(HERE, 'ttclock.js'), encoding='utf-8').read()
        self.ctx.add_init_script('window.__tt_cfg = %s;\n%s' % (json.dumps(cfg), js))
        self.page = self.ctx.new_page()
        self.page.on('console', lambda m: self.console.append(m.text[:300]))
        self.page.on('pageerror', lambda e: self.console.append('ОШИБКА ' + str(e)[:300]))
        # Свой канал DevTools для быстрых снимков. Ему нужно знать размер экрана и
        # плотность: без этого первый же снимок сбрасывает эмуляцию телефона
        # (страница перестраивается под окно браузера, кадр выходит в CSS-пикселях).
        self.cdp = self.ctx.new_cdp_session(self.page)
        self.cdp.send('Emulation.setDeviceMetricsOverride', {
            'width': w, 'height': h, 'screenWidth': w, 'screenHeight': h,
            'deviceScaleFactor': self.dpr, 'mobile': False})
        try:
            self.page.goto(self.url, wait_until='load')
            if self.boot == 'manual':
                self._enter_manual()
            else:
                self._enter_auto()
            self._choose_hero_face()
        except Exception:
            self.close()
            raise
        self.page.mouse.move(1, 1)   # указатель в угол: не висит над мишкой и плитками
        # Экран успокаивается: приветственная улыбка и реплика «Я тебя ждал.»
        # прошли, кольца ухода свернулись в общий круг (через 3 с без касаний).
        self.advance(self.calm)
        self.boot_seconds = time.time() - t0
        self._say('готово: t=%.0f мс, кадров %d, запуск %.1f с' % (self.t, self.frames_run, self.boot_seconds))
        return self

    # ----------------------------------------------------------- шаг времени
    def _step_raw(self, ms, opts=None):
        r = self.page.evaluate('([ms, o]) => window.__tt.step(ms, o)', [ms, opts or {}])
        self.t = r['t']
        self.frames_run += 1
        return r

    def step(self, n=1, present=True):
        """n кадров приложения по 1/60 с (снимок потом делает shot / _capture)."""
        if n > 1:
            r = self.page.evaluate('([n, ms]) => window.__tt.run(n, ms)', [n - 1, self.dt])
            self.frames_run += n - 1
        r = self._step_raw(self.dt, {'frames': self.present_frames if present else 0})
        return r

    def advance(self, seconds):
        """Перемотка без снимков: seconds секунд кадрами по 1/60 с."""
        n = int(round(seconds * self.sim_fps))
        done = 0
        while done < n:
            k = min(120, n - done)
            r = self.page.evaluate('([n, ms]) => window.__tt.run(n, ms)', [k, self.dt])
            self.t = r['t']
            done += k
            self.frames_run += k
        return self.t

    def info(self):
        return self.page.evaluate('() => window.__tt.info()')

    # ---------------------------------------------------------------- экран
    def nodes(self):
        return self.page.evaluate(_JS_NODES)

    def _find(self, nodes, pred):
        for n in nodes:
            if pred(n['text']):
                return n
        return None

    def _hero_tile(self, nodes):
        return self._find(nodes, lambda t: t.startswith(('Мальчик', 'Девочка')) and 'показать' in t)

    def _stage_tile(self, nodes):
        return self._find(nodes, lambda t: t.startswith(STAGE_TITLES) and ('показать' in t or 'позже' in t))

    def _grow_tile(self, nodes):
        return self._find(nodes, lambda t: t.startswith(('Подрос', 'Подросла')) and 'стадия' in t)

    def grow_next(self):
        """Какой переход сыграет плитка «Подрос»: '1 → 2' … '4 → 5'."""
        tile = self._grow_tile(self.nodes())
        if tile is None:
            raise StandError('нет плитки «Подрос» в ленте')
        return tile['text'].split('стадия', 1)[1].strip()

    def tap_grow(self):
        """Нажать плитку «Подрос» (третья слева, лента не прокручена). Время не
        двигается. Возвращает переход, который она сыграет."""
        tile = self._grow_tile(self.nodes())
        if tile is None:
            raise StandError('нет плитки «Подрос» в ленте')
        step = tile['text'].split('стадия', 1)[1].strip()
        self._click(tile['x'] + tile['w'] / 2, tile['y'] + tile['h'] / 2)
        return step

    def pick_stage(self, want):
        """Плитка стадии — до «Ребёнок» / «Новорождённый» / «Малыш» (лента не
        прокручена: плитка вторая слева). Время идёт, пока грузится голова."""
        for _ in range(4):
            tile = self._stage_tile(self.nodes())
            if tile is None:
                raise StandError('нет плитки стадии в ленте')
            if tile['text'].startswith(want):
                break
            self._click(tile['x'] + tile['w'] / 2, tile['y'] + tile['h'] / 2)
            for _ in range(60):
                self._step_raw(self.dt, self._BOOT)
        else:
            raise StandError('стадия не выбралась: ' + want)
        for _ in range(120):
            self._step_raw(self.dt, self._BOOT)
        self._say('стадия: %s (t=%.0f мс)' % (want, self.t))

    def _click(self, x, y):
        self.page.mouse.click(x, y)

    def _pump(self, cond, max_steps, opts=None, what=''):
        for k in range(max_steps):
            v = cond()
            if v:
                return v
            self._step_raw(self.dt, opts)
        raise StandError('не дождался: %s (кадров %d, t=%.0f мс); консоль: %s'
                         % (what, max_steps, self.t, self.console[-5:]))

    _BOOT = {'quiet': 3, 'gap': 12, 'max': 60000}
    _BUTTONS = ('Пропустить и посмотреть', 'Дать имя', 'Готово', 'Пропустить', 'Позже', 'Закрыть')

    def _enter_manual(self):
        """Заставки — на ручных часах с самого начала (повторяемо от запуска)."""
        page = self.page
        self._pump(lambda: page.evaluate("() => !!document.querySelector('flt-semantics-placeholder')"),
                   600, self._BOOT, 'загрузка приложения')
        self._say('приложение загружено: t=%.0f мс, кадров %d' % (self.t, self.frames_run))
        page.evaluate("() => document.querySelector('flt-semantics-placeholder').click()")
        self._walk_in(lambda: self._step_raw(self.dt, self._BOOT))

    def _enter_auto(self):
        """Запасной вход: заставки в настоящем времени, потом часы — в ручной режим."""
        page = self.page
        page.wait_for_function("() => !!document.querySelector('flt-semantics-placeholder')", timeout=90000)
        page.wait_for_timeout(3000)
        page.evaluate("() => document.querySelector('flt-semantics-placeholder').click()")
        self._walk_in(lambda: page.wait_for_timeout(50))
        page.evaluate("() => window.__tt.setMode('manual')")
        page.evaluate('(s) => window.__tt.reseed(s)', self.seed)
        self.t = self.info()['t']

    def _walk_in(self, tick):
        """Нажимать кнопки заставок, пока не откроется игровая с лентой и мишкой."""
        calm = 0
        pressed = []
        for k in range(3000):
            nodes = self.nodes()
            hero = self._hero_tile(nodes)
            if hero and self.page.evaluate(_JS_CANVAS):
                calm += 1
                if calm >= 45:   # три четверти секунды игровая на экране, окон нет
                    self._say('игровая: t=%.0f мс, кадров %d, нажато: %s' % (self.t, self.frames_run, pressed))
                    return
            else:
                calm = 0
                btn = None
                for name in self._BUTTONS:
                    btn = self._find(nodes, lambda t, name=name: t.startswith(name))
                    if btn:
                        break
                if btn and (not pressed or pressed[-1][0] != btn['text'][:24] or k - pressed[-1][1] > 60):
                    self._click(btn['x'] + btn['w'] / 2, btn['y'] + btn['h'] / 2)
                    pressed.append((btn['text'][:24], k))
            tick()
        raise StandError('не вошёл в игровую; на экране: %s; консоль: %s'
                         % ([n['text'][:30] for n in self.nodes()][:12], self.console[-5:]))

    def _choose_hero_face(self):
        # лицо одно — мимика v2 (утверждено 01.12, прежнее убрано из сборки)
        if self.face != 'v2':
            raise StandError('прежнего лица в приложении нет с 01.12 — только face=\'v2\'')
        want_hero = 'Девочка' if self.hero == 'girl' else 'Мальчик'
        for getter, want, what in ((self._hero_tile, want_hero, 'герой'),):
            tile = getter(self.nodes())
            if tile is None:
                raise StandError('нет плитки «%s» в ленте' % what)
            if tile['text'].startswith(want):
                continue
            self._click(tile['x'] + tile['w'] / 2, tile['y'] + tile['h'] / 2)
            self._pump(lambda: (getter(self.nodes()) or {'text': ''})['text'].startswith(want),
                       240, self._BOOT, 'переключение: ' + what)
            # файл рига грузится не мгновенно: две секунды с ожиданием настоящих дел
            for _ in range(120):
                self._step_raw(self.dt, self._BOOT)
            self._say('переключено: %s → %s (t=%.0f мс)' % (what, want, self.t))

    # --------------------------------------------------------------- мишка
    def bear_canvas(self):
        """Холст Rive с мишкой: место на странице (CSS px) и размер буфера."""
        c = self.page.evaluate(_JS_CANVAS)
        if not c:
            raise StandError('холст мишки не найден')
        return c

    def artboard_map(self):
        """Артборд 1024×1024 → страница (CSS px): x_css = ox + x_art * s."""
        c = self.bear_canvas()
        s = min(c['w'], c['h']) / 1024.0
        return {'s': s, 'ox': c['x'] + (c['w'] - 1024 * s) / 2, 'oy': c['y'] + c['h'] - 1024 * s}

    def _clip_css(self, clip):
        w, h = self.viewport
        if clip in (None, 'full'):
            box = (0, 0, w, h)
        elif clip == 'bear':
            c = self.bear_canvas()
            box = (c['x'], c['y'], c['x'] + c['w'], c['y'] + c['h'])
        elif isinstance(clip, str) and clip in ART_BOXES:
            box = self._art_box(ART_BOXES[clip])
        elif isinstance(clip, (tuple, list)) and len(clip) == 5 and clip[0] == 'artboard':
            box = self._art_box(clip[1:])
        elif isinstance(clip, (tuple, list)) and len(clip) == 4:
            box = (clip[0], clip[1], clip[0] + clip[2], clip[1] + clip[3])
        else:
            raise StandError('clip: full | bear | head | face | (x, y, w, h) в CSS px | (\'artboard\', x0, y0, x1, y1)')
        x0 = max(0, math.floor(box[0]))
        y0 = max(0, math.floor(box[1]))
        x1 = min(w, math.ceil(box[2]))
        y1 = min(h, math.ceil(box[3]))
        if x1 <= x0 or y1 <= y0:
            raise StandError('область съёмки вне экрана: %s' % (box,))
        return (x0, y0, x1 - x0, y1 - y0)

    def _art_box(self, b):
        m = self.artboard_map()
        return (m['ox'] + b[0] * m['s'], m['oy'] + b[1] * m['s'], m['ox'] + b[2] * m['s'], m['oy'] + b[3] * m['s'])

    def shot(self, path=None, clip='full'):
        """Снимок текущего кадра (время не двигается). Возвращает PNG байтами."""
        return self._capture(self._clip_css(clip), path)

    def _capture(self, css, path=None):
        r = self.cdp.send('Page.captureScreenshot', {
            'format': 'png', 'optimizeForSpeed': True, 'captureBeyondViewport': False,
            'clip': {'x': css[0], 'y': css[1], 'width': css[2], 'height': css[3], 'scale': 1}})
        data = base64.b64decode(r['data'])
        if path:
            with _fopen(path, 'wb') as f:
                f.write(data)
        return data

    # --------------------------------------------------------------- лента
    def face_info(self, tile):
        """Плитка по номеру (1…45), имени (laugh) или подписи («Смех»)."""
        for f in FACES:
            if tile == f['n'] or (isinstance(tile, str) and tile.strip().lower() in (
                    str(f['n']), f['name'].lower(), f['label'].lower(), f['label_girl'].lower(),
                    ('%d %s' % (f['n'], f['label'])).lower())):
                return f
        raise StandError('нет такой плитки: %r' % (tile,))

    def _strip(self):
        """Где лента и насколько она прокручена (по видимым плиткам)."""
        nodes = self.nodes()
        best = None
        for n in nodes:
            if abs(n['w'] - TILE_W) > 0.6:
                continue  # срезана краем
            t = n['text']
            if t.startswith(('Мальчик', 'Девочка')) and 'показать' in t:
                idx = 0
            elif t.startswith(STAGE_TITLES) and ('показать' in t or 'позже' in t):
                idx = 1
            elif t.startswith(('Подрос', 'Подросла')) and 'стадия' in t:
                idx = 2
            else:
                head = t.split('\n', 1)[0]
                if not head.isdigit() or not (1 <= int(head) <= len(FACES)):
                    continue
                idx = int(head) + TILE_LEAD - 1
            if 0 <= n['x'] <= self.viewport[0] - TILE_W:
                best = (idx, n)
                break
        if best is None:
            raise StandError('лента эмоций не видна; на экране: %s' % [n['text'][:20] for n in nodes][:12])
        idx, n = best
        return {'offset': STRIP_LEFT + idx * TILE_STEP - n['x'], 'y': n['y'] + n['h'] / 2, 'top': n['y'], 'h': n['h']}

    def tile_rect(self, n):
        """Прямоугольник плитки n на экране (CSS px) или None, если не на экране целиком."""
        key = '%d\n' % n
        for node in self.nodes():
            if node['text'].startswith(key) and abs(node['w'] - TILE_W) < 0.6:
                return node
        return None

    def _drag_strip(self, dx, st):
        """Протащить ленту мышью на dx px (плюс — к следующим плиткам).

        Берёмся за зазор между плитками (не за плитку: нажатие на плитке —
        это тап). Перед отпусканием время идёт 4 кадра без движения — скорость
        ноль, инерции нет, лента встаёт ровно там, где отпустили."""
        w = self.viewport[0]
        lo, hi = 6.0, w - 6.0
        best = None
        for k in range(1, TILE_COUNT):          # середина зазора перед плиткой k
            x0 = STRIP_LEFT + k * TILE_STEP - TILE_GAP / 2 - st['offset']
            x1 = x0 - dx
            if lo <= x0 <= hi and lo <= x1 <= hi:
                score = abs(x0 - w / 2)
                if best is None or score < best[0]:
                    best = (score, x0)
        if best is None:
            raise StandError('не за что взяться в ленте (сдвиг %.0f)' % dx)
        x0, y = best[1], st['y']
        m = self.page.mouse
        m.move(x0, y)
        m.down()
        sign = 1 if dx > 0 else -1
        m.move(x0 - 3 * sign, y)                 # вышли из «мёртвой зоны» — лента взята
        for j in range(1, 5):
            m.move(x0 - 3 * sign - (dx - 3 * sign) * j / 4, y)
        self.step(4)
        m.up()
        self.step(3)

    def scroll_to_tile(self, n):
        """Прокрутить ленту так, чтобы плитка n встала посередине экрана."""
        w = self.viewport[0]
        content = STRIP_LEFT + TILE_COUNT * TILE_W + (TILE_COUNT - 1) * TILE_GAP + STRIP_RIGHT
        want = STRIP_LEFT + (n + TILE_LEAD - 1) * TILE_STEP + TILE_W / 2 - w / 2
        want = max(0.0, min(want, max(0.0, content - w)))
        reach = max(60.0, w - 110.0)             # за один раз — не дальше ширины экрана
        st = None
        for attempt in range(80):
            st = self._strip()
            delta = want - st['offset']
            r = self.tile_rect(n)
            # плитка целиком на экране и не под тающим правым краем ленты (10 % ширины)
            if r is not None and abs(delta) < 12 and r['x'] >= 4 and r['x'] + r['w'] <= w * 0.9:
                return r
            if abs(delta) < 4:
                delta = 4 if delta >= 0 else -4
            self._drag_strip(max(-reach, min(reach, delta)), st)
        raise StandError('плитка %d не выехала на экран (прокрутка %.0f, нужно %.0f)' % (n, st['offset'], want))

    def tap_tile(self, n):
        """Нажать плитку n (она должна быть на экране). Время не двигается."""
        r = self.tile_rect(n)
        if r is None:
            raise StandError('плитка %d не на экране — сначала scroll_to_tile' % n)
        x, y = r['x'] + r['w'] / 2, r['y'] + r['h'] / 2
        c = self.bear_canvas()
        if c['y'] <= y <= c['y'] + c['h'] and c['x'] <= x <= c['x'] + c['w']:
            self._say('внимание: плитка %d лежит поверх холста мишки (y=%.0f)' % (n, y))
        self._click(x, y)
        return {'x': x, 'y': y}

    def tap_bear(self, ax=512, ay=640):
        """Тап по мишке в точке артборда (по умолчанию животик). Время не двигается."""
        m = self.artboard_map()
        x, y = m['ox'] + ax * m['s'], m['oy'] + ay * m['s']
        self._click(x, y)
        return {'x': x, 'y': y}

    # --------------------------------------------------------------- съёмка
    def _sub(self, fps):
        sub = self.sim_fps / fps
        if abs(sub - round(sub)) > 1e-9 or sub < 1:
            raise StandError('fps должен делить %d нацело: 60, 30, 20, 15, 12, 10 …' % self.sim_fps)
        return int(round(sub))

    def _meta_base(self, kind, fps, css, out):
        c = self.bear_canvas()
        m = self.artboard_map()
        d = self.dpr
        return {
            'kind': kind, 'out': out, 'url': self.url,
            'hero': self.hero, 'face': self.face, 'seed': self.seed, 'boot': self.boot,
            'epoch': self.epoch_iso, 'viewport': list(self.viewport), 'dpr': d,
            'fps': fps, 'frame_ms': 1000.0 / fps, 'sim_fps': self.sim_fps, 'app_frames_per_shot': self._sub(fps),
            'clip_css': list(css), 'frame_px': [round(css[2] * d), round(css[3] * d)],
            # холст мишки на кадре, px кадра: [x, y, w, h] (может выходить за края)
            'bear_canvas_css': [c['x'], c['y'], c['w'], c['h']],
            'bear_in_frame_px': [(c['x'] - css[0]) * d, (c['y'] - css[1]) * d, c['w'] * d, c['h'] * d],
            # артборд 1024 → px кадра: x_px = ox + x_art * k
            'artboard_to_frame_px': {'k': m['s'] * d, 'ox': (m['ox'] - css[0]) * d, 'oy': (m['oy'] - css[1]) * d},
            't_start_ms': self.t, 'frames': [],
        }

    def _shoot(self, meta, out, i, css, t_zero):
        name = 'f%04d.png' % i
        t0 = time.perf_counter()
        data = self._capture(css, os.path.join(out, name))
        meta['frames'].append({'i': i, 'file': name, 't_ms': round(self.t, 3),
                               't_rel_ms': round(self.t - t_zero, 3) + 0.0,
                               'md5': hashlib.md5(data).hexdigest()})
        return time.perf_counter() - t0

    def _finish(self, meta, out, started, shot_s):
        n = len(meta['frames'])
        real = time.perf_counter() - started
        meta['real_seconds'] = round(real, 2)
        meta['real_ms_per_frame'] = round(1000 * real / max(1, n), 1)
        meta['real_ms_screenshot'] = round(1000 * shot_s / max(1, n), 1)
        meta['t_end_ms'] = self.t
        with _fopen(os.path.join(out, 'meta.json'), 'w', encoding='utf-8') as f:
            json.dump(meta, f, ensure_ascii=False, indent=1)
        self._say('снято %d кадров в %s: %.0f мс настоящего времени на кадр' % (n, out, meta['real_ms_per_frame']))
        return meta

    def record_idle(self, seconds, fps=30, out=None, clip='bear'):
        """Покой без касаний: seconds секунд, кадр каждые 1/fps с. Кадры и meta.json — в out."""
        out = out or os.path.join(HERE, 'out', 'idle')
        os.makedirs(out, exist_ok=True)
        sub = self._sub(fps)
        css = self._clip_css(clip)
        meta = self._meta_base('idle', fps, css, out)
        t_zero = self.t
        started = time.perf_counter()
        shot_s = self._shoot(meta, out, 0, css, t_zero)   # кадр 0 — как есть, до первого шага
        for i in range(1, int(round(seconds * fps)) + 1):
            self.step(sub)
            shot_s += self._shoot(meta, out, i, css, t_zero)
        return self._finish(meta, out, started, shot_s)

    def face_seconds(self, f):
        """Сколько длится плитка до возврата в покой, с (по длине клипа в файле рига)."""
        table = CLIPS['bear_girl_v2' if self.hero == 'girl' else 'bear_boy_v3']
        if f['clip'] and f['clip'] in table:
            return table[f['clip']]['seconds']
        if f['name'] == 'pet':
            return f['hold'] + table['pet_out']['seconds']          # сценарий ласки и выход
        if f['name'] in ('touch', 'treat'):                         # реакция характера: самый длинный клип
            return max(v['seconds'] for k, v in table.items() if k.endswith('_' + f['name']))
        return 4.0   # настроение и характер держатся до другой кнопки: 4 с на переход

    def record_action(self, action, seconds, pre=0.5, fps=30, out=None, clip='bear', extra=None):
        """Любое действие: pre секунд до него, action() (время стоит), seconds секунд после.

        action — функция без аргументов (например lambda: s.tap_bear()); что она
        вернёт, попадёт в meta['tap']. Время кадров t_rel_ms — от момента действия."""
        out = out or os.path.join(HERE, 'out', 'action')
        os.makedirs(out, exist_ok=True)
        sub = self._sub(fps)
        css = self._clip_css(clip)
        n_pre = int(round(pre * fps))
        n_post = int(math.ceil(seconds * fps - 1e-9))
        meta = self._meta_base('action', fps, css, out)
        meta.update({'pre_s': pre, 'after_s': seconds})
        meta.update(extra or {})
        t_tap = self.t + n_pre * sub * self.dt
        started = time.perf_counter()
        shot_s = self._shoot(meta, out, 0, css, t_tap)
        for i in range(1, n_pre + 1):
            self.step(sub)
            shot_s += self._shoot(meta, out, i, css, t_tap)
        done = action()
        meta['tap'] = {'t_ms': self.t, 'last_frame_before': n_pre, 'first_frame_after': n_pre + 1}
        if isinstance(done, dict):
            meta['tap'].update({'x_css': done.get('x'), 'y_css': done.get('y')})
        for i in range(n_pre + 1, n_pre + n_post + 1):
            self.step(sub)
            shot_s += self._shoot(meta, out, i, css, t_tap)
        return self._finish(meta, out, started, shot_s)

    def record_face(self, tile, pre=0.5, post=1.5, fps=30, out=None, clip='bear', dur=None):
        """Плитка ленты: pre секунд покоя до нажатия, вся эмоция, post секунд после.

        tile — номер (2), имя ('laugh') или подпись ('Смех'). dur — длина эмоции в
        секундах; по умолчанию — длина её клипа в файле рига (face_seconds)."""
        f = self.face_info(tile)
        out = out or os.path.join(HERE, 'out', 'face_%02d_%s' % (f['n'], f['name']))
        self.scroll_to_tile(f['n'])
        self.advance(0.4)        # лента и подпись группы успокоились
        dur = self.face_seconds(f) if dur is None else dur
        return self.record_action(
            lambda: self.tap_tile(f['n']), dur + post, pre=pre, fps=fps, out=out, clip=clip,
            extra={'kind': 'face', 'tile': f['n'], 'name': f['name'], 'label': f['label'],
                   'rive_clip': f['clip'], 'emotion_seconds': dur, 'post_s': post})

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


def open(viewport=(393, 852), hero='boy', face='v2', dpr=2, **kw):  # noqa: A001
    """Открыть приложение в игровой: заставки пройдены, лента видна, часы ручные."""
    return Stand(viewport=viewport, dpr=dpr, hero=hero, face=face, **kw).open()


def _main():
    import argparse
    ap = argparse.ArgumentParser(description='Покадровая съёмка приложения TeddyTales (ручные часы).')
    ap.add_argument('what', choices=['idle', 'face'], help='idle — покой; face — плитка ленты')
    ap.add_argument('arg', help='idle: сколько секунд; face: номер или название плитки')
    ap.add_argument('--out', required=True, help='папка для кадров и meta.json')
    ap.add_argument('--fps', type=int, default=30)
    ap.add_argument('--hero', default='boy', choices=['boy', 'girl'])
    ap.add_argument('--face', default='v2', choices=['v2'])   # прежнее лицо убрано 01.12
    ap.add_argument('--viewport', default='393x852')
    ap.add_argument('--dpr', type=float, default=2)
    ap.add_argument('--clip', default='bear', help='bear | full | head | face | x,y,w,h (CSS px)')
    ap.add_argument('--pre', type=float, default=0.5)
    ap.add_argument('--post', type=float, default=1.5)
    ap.add_argument('--dur', type=float, default=None, help='длина эмоции, с (по умолчанию — длина клипа)')
    ap.add_argument('--skip', type=float, default=0.0, help='сколько секунд перемотать перед съёмкой')
    ap.add_argument('--seed', type=int, default=20261129)
    a = ap.parse_args()
    clip = tuple(float(v) for v in a.clip.split(',')) if ',' in a.clip else a.clip
    vp = tuple(int(v) for v in a.viewport.lower().split('x'))
    s = open(viewport=vp, hero=a.hero, face=a.face, dpr=a.dpr, seed=a.seed, verbose=True)
    try:
        if a.skip:
            s.advance(a.skip)
        if a.what == 'idle':
            m = s.record_idle(float(a.arg), fps=a.fps, out=a.out, clip=clip)
        else:
            tile = int(a.arg) if a.arg.isdigit() else a.arg
            m = s.record_face(tile, pre=a.pre, post=a.post, fps=a.fps, out=a.out, clip=clip, dur=a.dur)
        print(json.dumps({k: v for k, v in m.items() if k != 'frames'}, ensure_ascii=False, indent=1))
    finally:
        s.close()


if __name__ == '__main__':
    _main()
