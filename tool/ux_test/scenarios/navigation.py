"""Область «Главный экран и навигация»: шапка, кольца ухода (они же меню
комнат), лапа и её разделы, переходы между комнатами, уведомления сверху,
реплика мишки, тап и поглаживание. Только смотрит — ничего не меняет.

    UX_TESTER=navigation python3 tool/ux_test/scenarios/navigation.py large            # раскадровки (≈10 мин)
    UX_TESTER=navigation python3 tool/ux_test/scenarios/navigation.py small tablet     # выборочные проверки
    UX_TESTER=navigation python3 tool/ux_test/scenarios/navigation.py large --parts rings,paw

Части (--parts): onboard (всегда), header, rings, touch, paw, sections,
rooms, toast, bubble, stroke, circle, lang. Для large по умолчанию все с
покадровой съёмкой (шаг 0,05 с), для small/tablet — снимки без раскадровок.

Кадры и листы — <UX_OUT>/navigation/<экран>/, измерения — results_<экран>.json.
Каждый запуск создаёт одного гостя (журнал accounts.jsonl).
"""
import json
import os
import re
import sys
import time

os.environ.setdefault('UX_TESTER', 'navigation')
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import ux  # noqa: E402
from PIL import Image, ImageChops, ImageStat  # noqa: E402

AREA = 'navigation'
# текст уведомления «… — в следующем обновлении» (кнопки «Тюль / Потолок · скоро»)
TOAST_RE = re.compile(r'обновлени|скоро|update|soon|更新|即将')
RES = {}


def P(vp, *parts):
    return ux.out(AREA, vp, *parts)


def note(key, val):
    RES[key] = val
    print('  %s: %s' % (key, json.dumps(val, ensure_ascii=False)[:400]), flush=True)


# ---------------------------------------------------------------- рекордер
def rec(u, out_dir, total_ms, every=50, actions=None, dense=None, nodes_at=None):
    """Покадровая съёмка на ручных часах. every — шаг снимков (мс);
    dense — [(от, до, шаг)] участки с другим шагом; actions — {мс: fn} касания
    в заданные моменты (время во время касания стоит); nodes_at — снимать и
    узлы доступности в каждом кадре. Возвращает meta с t_ms каждого кадра."""
    os.makedirs(out_dir, exist_ok=True)
    for f in os.listdir(out_dir):
        if f.endswith('.jpg'):
            os.remove(os.path.join(out_dir, f))
    caps = set()
    t = 0
    while t <= total_ms:
        caps.add(t)
        t += every
    for a, b, s in (dense or []):
        t = a
        while t <= b:
            caps.add(t)
            t += s
    caps = sorted(caps)
    acts = sorted((actions or {}).items())
    W, H = u.viewport
    meta = {'viewport': [W, H], 'frames': [], 'actions': []}
    u.freeze()
    t0 = u.page.evaluate('() => window.__tt.now()')
    vt = 0.0
    started = time.time()
    try:
        ci = 0
        ai = 0
        while ci < len(caps):
            # касания, чьё время пришло
            while ai < len(acts) and acts[ai][0] <= vt + 0.5:
                r = acts[ai][1]()
                meta['actions'].append({'t_ms': round(vt, 1), 'plan_ms': acts[ai][0],
                                        'info': r if isinstance(r, (dict, str)) else None})
                ai += 1
            if caps[ci] <= vt + 0.5:
                name = 'f%04d.jpg' % len(meta['frames'])
                u.shot(os.path.join(out_dir, name))
                fr = {'i': len(meta['frames']), 'file': name, 't_ms': round(vt, 1)}
                if nodes_at:
                    fr['nodes'] = [n for n in u.nodes() if n['label']]
                meta['frames'].append(fr)
                ci += 1
                continue
            nxt = caps[ci]
            if ai < len(acts):
                nxt = min(nxt, acts[ai][0])
            n = max(1, int(round((nxt - vt) / (1000 / 60))))
            u.step(n)
            vt = u.page.evaluate('() => window.__tt.now()') - t0
    finally:
        u.unfreeze()
    meta['real_s'] = round(time.time() - started, 1)
    with open(os.path.join(out_dir, 'meta.json'), 'w', encoding='utf-8') as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    return meta


def frames_of(out_dir, meta):
    return [os.path.join(out_dir, f['file']) for f in meta['frames']]


def crop_diff(a, b, box):
    """Средняя разница двух кадров в прямоугольнике box (x, y, w, h), 0…255."""
    x, y, w, h = [int(round(v)) for v in box]
    ia = Image.open(a).convert('L').crop((x, y, x + w, y + h))
    ib = Image.open(b).convert('L').crop((x, y, x + w, y + h))
    return ImageStat.Stat(ImageChops.difference(ia, ib)).mean[0]


def progress(files, times, box, ref_closed, ref_open):
    """Насколько элемент «открыт» в каждом кадре: 0 — как ref_closed, 1 — как ref_open."""
    full = crop_diff(ref_open, ref_closed, box) or 1
    out = []
    for f, t in zip(files, times):
        d0 = crop_diff(f, ref_closed, box)
        d1 = crop_diff(f, ref_open, box)
        out.append((t, round(d0 / (d0 + d1 + 1e-6), 3), round(d0 / full, 3)))
    return out


def span(prog, lo=0.05, hi=0.95, rising=True, after=0):
    """Когда кривая progress начала и закончила переход (мс) после момента after."""
    start = end = None
    for t, p, _ in prog:
        if t < after:
            continue
        v = p if rising else 1 - p
        if start is None and v > lo:
            start = t
        if start is not None and v >= hi:
            end = t
            break
    return start, end


def sheet(out_dir, meta, out_path, title, cols=6, cell_w=200, pick=None):
    fr = meta['frames'] if pick is None else [f for f in meta['frames'] if pick(f)]
    files = [os.path.join(out_dir, f['file']) for f in fr]
    labels = ['%d · %.0f мс' % (f['i'], f['t_ms']) for f in fr]
    return ux.contact_sheet(files, out_path, cols=cols, cell_w=cell_w, labels=labels, title=title)


def node_box(n):
    return [round(n[k]) for k in ('x', 'y', 'w', 'h')] if n else None


def circle(u):
    return u.find(u.T_RINGS_SHOW) or u.find(u.T_RINGS_HIDE)


def rings_open(u):
    return u.find(u.T_RINGS_HIDE) is not None


# ---------------------------------------------------------------- части
def part_onboard(u, vp, story):
    """Гость до окна «Сегодня»; закрытие окна — съёмкой: виден ли ряд колец после окон."""
    u.wait_for(u.T_SKIP, timeout=60)
    u.shot(P(vp, '00_start.jpg'))
    u.tap_label(u.T_SKIP)
    # проходим окна, пока не появится «Сегодня» (кнопка «Забрать»)
    end = time.time() + 90
    named = False
    seen = []
    while time.time() < end:
        ns = u.nodes()
        if u.find(['Забрать', 'Claim', '领取'], nodes=ns) and u.find(u.T_CLOSE, exact=True, role='button', nodes=ns):
            break
        if len(seen) >= 4 and u.is_main(ns) and not u.find(['Пропустить', 'Назвать', 'Дать имя', 'Позже'],
                                                            exact=True, role='button', nodes=ns):
            break
        fs =[n for n in ns if n['role'] == 'textbox']
        if fs and not named and u.find(['Назвать', 'Name'], exact=True, role='button', nodes=ns):
            u.tap_node(fs[0])
            u.sleep(0.4)
            u.page.keyboard.type(NAME, delay=25)
            u.sleep(0.4)
            named = True
            seen.append('имя')
        for b in ['Дать имя', 'Назвать', 'Пропустить']:
            n = u.find(b, exact=True, role='button', nodes=ns)
            if n and not (b == 'Назвать' and not named):
                u.tap_node(n)
                seen.append(b)
                u.sleep(1.3)
                break
        else:
            u.sleep(0.5)
    u.account = ux.log_account('guest', tester=ux.TESTER, user_id=u.user_id(), name=NAME, viewport=vp, lang=u.lang)
    note('onboard_pressed', seen)
    u.wait_settle(0.8, timeout=10)
    u.shot(P(vp, '01_daily_popup.jpg'), zones=True)
    close = u.find(u.T_CLOSE, exact=True, role='button')
    if story and close:
        d = P(vp, 'rec_after_onboarding')
        meta = rec(u, d, 4600, every=200, dense=[(0, 900, 50), (2800, 4000, 50)],
                   actions={100: lambda: u.tap_node(close)}, nodes_at=True)
        sheet(d, meta, P(vp, 'S01_after_onboarding.jpg'),
              'После окна «Сегодня»: ряд колец (крестик в 100 мс), %s' % vp, cols=8, cell_w=160)
        # открыт ли ряд в каждом кадре — по дереву доступности
        states = [(f['t_ms'], any(n['label'].startswith(tuple(u.T_RINGS_HIDE)) for n in f['nodes'])) for f in meta['frames']]
        flips = [states[0]] + [s for i, s in enumerate(states[1:], 1) if s[1] != states[i - 1][1]]
        note('rings_after_onboarding_flips', flips)
    elif close:
        u.tap_node(close)
        u.sleep(0.3)
        note('rings_open_right_after_onboarding', rings_open(u))
    u.ensure_main()
    u.wait_settle(1.0, timeout=10)


def part_header(u, vp):
    ns = u.nodes()
    top = [n for n in ns if n['y'] < 160 and n['label']]
    note('header_nodes', [(n['label'].replace('\n', ' / ')[:40], n['role'], node_box(n)) for n in top])
    u.shot(P(vp, '02_main_zones.jpg'), zones=True, grid=True)
    u.shot(P(vp, '02_header.png'), clip=(0, 0, u.viewport[0], 170))
    # монеты, имя, кнопки — не выходят за экран
    W = u.viewport[0]
    out = [n['label'][:30] for n in top if n['x'] < 0 or n['x'] + n['w'] > W + 0.5]
    note('header_offscreen', out)


def part_rings(u, vp, story):
    """Тап по общему кругу: раскрытие, подсветка самого низкого, сворачивание через 3 с."""
    u.ensure_main()
    if rings_open(u):
        u.sleep(3.6)
    c = circle(u)
    note('circle_box_collapsed', node_box(c))
    u.shot(P(vp, '03_rings_collapsed.jpg'), zones=True)
    if not story:
        u.tap_node(c)
        u.sleep(0.6)
        u.shot(P(vp, '03_rings_open.jpg'), zones=True, grid=True)
        rs = [(n['label'].replace('\n', ' '), node_box(n)) for n in u.nodes() if n['y'] < 170 and n['label']]
        note('rings_open_nodes', rs)
        u.sleep(3.8)
        note('rings_open_after_4s', rings_open(u))
        return
    d = P(vp, 'rec_rings_tap')
    meta = rec(u, d, 4400, every=100, dense=[(0, 800, 50), (3000, 3900, 50)],
               actions={100: lambda: u.tap_node(c)}, nodes_at=True)
    files = frames_of(d, meta)
    times = [f['t_ms'] for f in meta['frames']]
    box = (0, c['y'] - 4, c['x'] - 2, c['h'] + 8)          # полоса слева от круга — там едет ряд
    i_open = min(range(len(times)), key=lambda i: abs(times[i] - 1600))
    prog = progress(files, times, box, files[0], files[i_open])
    note('rings_progress', prog)
    s0, s1 = span(prog, rising=True, after=100)
    c0, c1 = span(prog, rising=False, after=2000)
    note('rings_expand_ms', [s0, s1, (s1 - s0) if s0 is not None and s1 is not None else None])
    note('rings_collapse_ms', [c0, c1, (c1 - c0) if c0 is not None and c1 is not None else None,
                               'после касания', (c0 - 100) if c0 is not None else None])
    # подсветка самого низкого — по картинке открытого ряда
    labs = [n['label'].replace('\n', ' ') for n in meta['frames'][i_open]['nodes'] if n['y'] < 170]
    note('rings_open_labels', labs)
    Image.open(files[i_open]).crop((0, 0, u.viewport[0], int(c['y'] + c['h'] + 30))).save(P(vp, '03_rings_open_crop.png'))
    sheet(d, meta, P(vp, 'S02_rings_tap.jpg'), 'Тап по кругу ухода (100 мс): раскрытие и сворачивание, %s' % vp,
          cols=8, cell_w=160, pick=lambda f: f['t_ms'] <= 900 or 2950 <= f['t_ms'] <= 3900)
    # крупно: только полоса колец
    crop_sheet(d, meta, (0, max(0, c['y'] - 10), u.viewport[0], c['h'] + 40), P(vp, 'S02b_rings_strip.jpg'),
               'Полоса колец крупно, 0–900 мс и 3000–3900 мс', pick=lambda f: f['t_ms'] <= 900 or 2950 <= f['t_ms'] <= 3900)


def crop_sheet(d, meta, box, out_path, title, pick=None, cols=2):
    from PIL import ImageDraw
    import grid as _grid
    fr = [f for f in meta['frames'] if pick is None or pick(f)]
    x, y, w, h = [int(round(v)) for v in box]
    rows = []
    font = _grid._font(13)
    for f in fr:
        im = Image.open(os.path.join(d, f['file'])).convert('RGB').crop((x, y, x + w, y + h))
        cell = Image.new('RGB', (w + 70, h), (20, 20, 22))
        cell.paste(im, (70, 0))
        ImageDraw.Draw(cell).text((4, 4), '%.0f мс' % f['t_ms'], font=font, fill=(240, 240, 240))
        rows.append(cell)
    per = (len(rows) + cols - 1) // cols
    page = Image.new('RGB', (cols * (w + 76), 28 + per * (h + 4)), (10, 10, 12))
    ImageDraw.Draw(page).text((6, 6), title, font=_grid._font(15), fill=(240, 240, 240))
    for i, r in enumerate(rows):
        page.paste(r, ((i // per) * (w + 76), 28 + (i % per) * (h + 4)))
    page.save(out_path, quality=82)
    return out_path


def part_touch(u, vp, story):
    """Любое касание откладывает сворачивание: круг (0 мс), касание стены через 2 с."""
    u.ensure_main()
    if rings_open(u):
        u.sleep(3.6)
    c = circle(u)
    W, H = u.viewport
    wall = (W * 0.12, H * 0.30)   # стена слева от мишки, без кнопок
    if not story:
        u.tap_node(c)
        u.sleep(2.0)
        u.tap(*wall)
        u.sleep(2.2)
        note('touch_open_at_4_2s', rings_open(u))
        u.sleep(1.6)
        note('touch_open_at_5_8s', rings_open(u))
        return
    d = P(vp, 'rec_rings_touch')
    meta = rec(u, d, 6200, every=100, actions={0: lambda: u.tap_node(c), 2000: lambda: u.tap(*wall)}, nodes_at=True)
    st = [(f['t_ms'], any(n['label'].startswith(tuple(u.T_RINGS_HIDE)) for n in f['nodes'])) for f in meta['frames']]
    flips = [st[0]] + [s for i, s in enumerate(st[1:], 1) if s[1] != st[i - 1][1]]
    note('touch_flips', flips)
    sheet(d, meta, P(vp, 'S03_rings_touch.jpg'), 'Круг (0 мс), касание стены (2000 мс): когда свернётся, %s' % vp,
          cols=8, cell_w=150, pick=lambda f: int(f['t_ms']) % 500 < 60 or 2900 < f['t_ms'] < 3400 or 4900 < f['t_ms'] < 5400)


def part_paw(u, vp, story):
    """Лапа: раскрытие веера, что он закрывает, сам сворачивается через 5 с."""
    u.ensure_main()
    paw = u.find(u.T_PAW, exact=True, role='button')
    note('paw_box', node_box(paw))
    if not story:
        u.open_paw_menu()
        u.sleep(0.8)
        fan = [n for n in u.nodes() if n['role'] == 'button' and
               n['label'] in sum(u.T_SECTION.values(), [])]
        note('paw_fan', [(n['label'], node_box(n), u.covered((n['x'], n['y'], n['w'], n['h']))) for n in fan])
        u.shot(P(vp, '04_paw_open_zones.jpg'), zones=True, grid=True)
        u.sleep(5.0)
        note('paw_open_after_5_8s', bool(u.find(u.T_SECTION['shop'], exact=True, role='button')))
        u.ensure_main()
        return
    d = P(vp, 'rec_paw')
    zs = u.zones()
    meta = rec(u, d, 6600, every=250, dense=[(0, 900, 50), (5000, 5900, 50)],
               actions={100: lambda: u.tap_node(paw)}, nodes_at=True)
    files = frames_of(d, meta)
    times = [f['t_ms'] for f in meta['frames']]
    i_open = min(range(len(times)), key=lambda i: abs(times[i] - 1500))
    fan = [n for n in meta['frames'][i_open]['nodes'] if n['role'] == 'button' and n['label'] in sum(u.T_SECTION.values(), [])]
    note('paw_fan', [(n['label'], node_box(n), u.covered((n['x'], n['y'], n['w'], n['h']), nodes=meta['frames'][0]['nodes'])) for n in fan])
    if fan:
        x0 = min(n['x'] for n in fan)
        y0 = min(n['y'] for n in fan)
        x1 = max(n['x'] + n['w'] for n in fan)
        y1 = max(n['y'] + n['h'] for n in fan)
        box = (x0, y0, x1 - x0, y1 - y0)
        prog = progress(files, times, box, files[0], files[i_open])
        note('paw_progress', prog)
        s0, s1 = span(prog, rising=True, after=100)
        c0, c1 = span(prog, rising=False, after=2000)
        note('paw_open_ms', [s0, s1, (s1 - s0) if None not in (s0, s1) else None])
        note('paw_autoclose_ms', [c0, c1, (c1 - c0) if None not in (c0, c1) else None, 'после касания',
                                  (c0 - 100) if c0 is not None else None])
        # пиковое «перелётывание» (пружина) — прогресс больше 1
        note('paw_overshoot_max', max(p[2] for p in prog))
    ux.overlay_zones(files[i_open], P(vp, '04_paw_open_zones.jpg'), zs, dpr=u.dpr, grid=True,
                     title='Веер лапы открыт; рамки — лапа, лента, кольца')
    sheet(d, meta, P(vp, 'S04_paw.jpg'), 'Лапа (100 мс): веер и самосворачивание, %s' % vp, cols=8, cell_w=150,
          pick=lambda f: f['t_ms'] <= 900 or 4950 <= f['t_ms'] <= 5900)


def part_sections(u, vp):
    """Каждый пункт лапы открывается и закрывается; после закрытия — главный экран, ничего не висит."""
    res = []
    for key in ('furnish', 'shop', 'learning', 'catalog'):
        r = {'section': key}
        try:
            u.ensure_main()
            u.open_section(key)
            u.sleep(0.8)
            u.shot(P(vp, '05_%s_open.jpg' % key), zones=True)
            ns = u.nodes()
            r['labels'] = [n['label'].replace('\n', ' / ')[:40] for n in ns if n['label']][:30]
            r['paw_visible'] = bool(u.find(u.T_PAW, exact=True, role='button', nodes=ns))
            r['strip_visible'] = bool(u.find(re.compile(r'^\d+\n'), nodes=ns, role='button'))
            # закрытие: «Назад»/«Закрыть»/«Готово» по очереди, как игрок
            how = None
            if close_shop_x(u, ns):
                how = 'крестик магазина'
            for grp in ([] if how else (u.T_CLOSE, ['Готово', 'Done', '完成'], u.T_BACK)):
                b = u.find(grp, exact=True, role='button', nodes=ns)
                if b:
                    how = b['label']
                    u.tap_node(b)
                    break
            if how is None:
                how = 'Escape'
                u.page.keyboard.press('Escape')
            u.sleep(1.0)
            ns2 = u.nodes()
            r['close_with'] = how
            r['main_after_close'] = u.is_main(ns2)
            # после «Назад» из категории — должны оказаться уровнем выше, а не на главном
            r['after_close_labels'] = [n['label'].replace('\n', ' / ')[:30] for n in ns2 if n['label']][:14]
            u.shot(P(vp, '05_%s_after_close.jpg' % key))
            if not r['main_after_close']:
                u.ensure_main()
                r['needed_more_to_main'] = True
            u.sleep(0.5)
            ns3 = u.nodes()
            r['fan_left_open'] = bool(u.find(u.T_SECTION['shop'], exact=True, role='button', nodes=ns3))
        except Exception as e:  # noqa: BLE001
            r['error'] = '%s: %s' % (type(e).__name__, str(e)[:300])
            u.shot(P(vp, '05_%s_error.jpg' % key))
            try:
                u.ensure_main()
            except Exception:  # noqa: BLE001
                pass
        res.append(r)
    note('sections', res)
    # магазин: «Назад» из категории — уровень вверх; лапа под открытым магазином
    try:
        u.ensure_main()
        u.open_shop()
        cat = u.find(re.compile(r'^(Мебель|Furniture|家具)'))
        if cat:
            u.tap_node(cat)
            u.sleep(1.2)
            u.shot(P(vp, '05_shop_category.jpg'), zones=True)
            b = u.find(u.T_BACK, exact=True, role='button')
            if b:
                u.tap_node(b)
                u.sleep(1.0)
                note('shop_back_from_category', [n['label'].replace('\n', ' / ')[:30] for n in u.nodes() if n['label']][:12])
                u.shot(P(vp, '05_shop_back.jpg'))
        u.ensure_main()
    except Exception as e:  # noqa: BLE001
        note('shop_back_error', str(e)[:300])


ROOMS = [('play', 'kitchen'), ('kitchen', 'bath'), ('bath', 'bedroom'), ('bedroom', 'play')]


def part_rooms(u, vp, story):
    """Переходы между комнатами: вспышки, два мишки, скачки; кольца при входе; круг на месте."""
    out = []
    u.ensure_main()
    if getattr(u, 'room', 'play') != 'play':
        u.go_room('play')
    for a, b in ROOMS:
        r = {'from': a, 'to': b}
        try:
            u.ensure_main()
            u.open_room_menu()
            u.sleep(0.5)
            ring = u.find([re.compile(r'^%s\b' % re.escape(v)) for v in u.T_ROOM[b]])
            if ring is None:
                u.open_room_menu()
                ring = u.find([re.compile(r'^%s\b' % re.escape(v)) for v in u.T_ROOM[b]])
            if story:
                d = P(vp, 'rec_room_%s_%s' % (a, b))
                meta = rec(u, d, 4400, every=250, dense=[(0, 1300, 50), (3000, 3800, 50)],
                           actions={100: lambda ring=ring: u.tap_node(ring)}, nodes_at=True)
                files = frames_of(d, meta)
                lum = [round(ImageStat.Stat(Image.open(f).convert('L')).mean[0], 1) for f in files]
                diffs = [0] + [round(crop_diff(files[i - 1], files[i], (0, 0) + tuple(u.viewport)), 2)
                               for i in range(1, len(files))]
                r['lum'] = list(zip([f['t_ms'] for f in meta['frames']], lum))
                r['diffs'] = list(zip([f['t_ms'] for f in meta['frames']], diffs))
                st = [(f['t_ms'], any(n['label'].startswith(tuple(u.T_RINGS_HIDE)) for n in f['nodes']))
                      for f in meta['frames']]
                r['rings_flips'] = [st[0]] + [s for i, s in enumerate(st[1:], 1) if s[1] != st[i - 1][1]]
                cs = [node_box(next((n for n in f['nodes'] if n['label'].startswith(tuple(u.T_RINGS_SHOW + u.T_RINGS_HIDE))), None))
                      for f in meta['frames']]
                r['circle_boxes'] = sorted({tuple(x) for x in cs if x})
                sheet(d, meta, P(vp, 'S05_room_%s_%s.jpg' % (a, b)),
                      'Переход %s → %s (тап в 100 мс), шаг 50 мс, %s' % (a, b, vp), cols=7, cell_w=170,
                      pick=lambda f: f['t_ms'] <= 1300)
                u.room = b
            else:
                u.tap_node(ring)
                u.sleep(1.5)
                u.room = b
            u.wait_settle(0.8, timeout=8)
            u.shot(P(vp, '06_room_%s.jpg' % b), zones=True)
            c = u.bear_canvas()
            r['bear_canvas'] = node_box(c) if c else None
            r['circle'] = node_box(circle(u))
            r['buttons'] = [(n['label'][:30], node_box(n)) for n in u.nodes()
                            if n['role'] == 'button' and n['y'] > u.viewport[1] * 0.75 and n['label']]
        except Exception as e:  # noqa: BLE001
            r['error'] = '%s: %s' % (type(e).__name__, str(e)[:300])
            u.shot(P(vp, '06_room_%s_error.jpg' % b))
        out.append({k: v for k, v in r.items() if k not in ('lum', 'diffs')})
        if story:
            # в журнал — только выбросы яркости и разницы
            lum = [x[1] for x in r.get('lum', [])]
            if lum:
                out[-1]['lum_min_max'] = [min(lum), max(lum)]
                big = [x for x in r['diffs'] if x[1] > 12]
                out[-1]['big_frame_diffs'] = big
    note('rooms', out)


def part_toast(u, vp, story):
    """Уведомления сверху: место, ~2 с, очередь из трёх, свайп вверх."""
    u.ensure_main()
    if getattr(u, 'room', 'play') != 'play':
        u.go_room('play')
    u.open_furnish()
    u.sleep(1.0)
    chip = u.find(re.compile(r'^(Тюль|Tulle|纱帘)'), role='button') or u.find(re.compile(r'^(Тюль|Tulle|纱帘)'))
    chip2 = u.find(re.compile(r'^(Потолок|Ceiling|天花板)'), role='button') or u.find(re.compile(r'^(Потолок|Ceiling|天花板)'))
    note('toast_chips', [node_box(chip), node_box(chip2)])
    if chip is None:
        u.ensure_main()
        return
    if not story:
        u.tap_node(chip)
        u.sleep(0.5)
        u.shot(P(vp, '07_toast.jpg'), zones=True, grid=True)
        tn = [(n['label'][:60], node_box(n)) for n in u.nodes() if n['y'] < 160 and n['label']]
        note('toast_nodes', tn)
        u.sleep(2.5)
        u.ensure_main()
        return
    d = P(vp, 'rec_toast_single')
    meta = rec(u, d, 3400, every=100, dense=[(0, 600, 50), (2100, 2900, 50)],
               actions={100: lambda: u.tap_node(chip)}, nodes_at=True)
    st = [(f['t_ms'], [n['label'][:50] for n in f['nodes'] if n['y'] < 140 and TOAST_RE.search(n['label'])]) for f in meta['frames']]
    note('toast_single_nodes', [s for i, s in enumerate(st) if i == 0 or s[1] != st[i - 1][1]])
    sheet(d, meta, P(vp, 'S06_toast_single.jpg'), 'Одно уведомление (тап «Тюль · скоро» в 100 мс), %s' % vp,
          cols=8, cell_w=150)
    crop_sheet(d, meta, (0, 0, u.viewport[0], 150), P(vp, 'S06b_toast_strip.jpg'), 'Верх экрана: уведомление',
               pick=lambda f: f['t_ms'] <= 600 or 2050 <= f['t_ms'] <= 2900)
    u.sleep(1.5)
    # очередь: три касания подряд
    d = P(vp, 'rec_toast_queue')
    meta = rec(u, d, 6600, every=100, actions={100: lambda: u.tap_node(chip), 300: lambda: u.tap_node(chip2),
                                               500: lambda: u.tap_node(chip)}, nodes_at=True)
    st = [(f['t_ms'], [n['label'][:40] for n in f['nodes'] if n['y'] < 160 and TOAST_RE.search(n['label'])]) for f in meta['frames']]
    note('toast_queue_nodes', [s for i, s in enumerate(st) if i == 0 or s[1] != st[i - 1][1]])
    sheet(d, meta, P(vp, 'S07_toast_queue.jpg'), 'Очередь: три касания (100, 300, 500 мс), %s' % vp, cols=8, cell_w=150,
          pick=lambda f: int(f['t_ms']) % 300 < 60)
    u.sleep(1.0)
    # свайп вверх убирает
    u.tap_node(chip)
    u.sleep(0.6)
    tn = [n for n in u.nodes() if n['y'] < 160 and TOAST_RE.search(n['label'])]
    if tn:
        n = tn[0]
        x = n['x'] + n['w'] / 2
        y = n['y'] + n['h'] / 2
        t0 = time.time()
        u.swipe(x, y, x, max(1, y - 120), ms=180)
        u.sleep(0.5)
        gone = not any(TOAST_RE.search(m['label']) for m in u.nodes() if m['y'] < 160)
        note('toast_swipe_up_gone_in_0_7s', [gone, round(time.time() - t0, 2)])
        u.shot(P(vp, '07_toast_after_swipe.jpg'))
    u.ensure_main()


def part_bubble(u, vp, story):
    """Тап по мишке: реплика слева у головы, печать по буквам, тает ~3,5 с после печати."""
    u.ensure_main()
    if getattr(u, 'room', 'play') != 'play':
        u.go_room('play')
    u.sleep(4.5)   # ряд колец свернётся, прошлая реплика уйдёт
    c = u.bear_canvas()
    note('bear_canvas_play', node_box(c))
    if not story:
        u.tap_bear(512, 640)
        u.sleep(1.2)
        u.shot(P(vp, '08_bubble.jpg'), zones=True, grid=True)
        bub = [(n['label'][:60], node_box(n)) for n in u.nodes() if n['label'] and n['role'] in ('text', '') and
               c and n['y'] < c['y'] + c['h'] and n['x'] < c['x'] + c['w'] and n['y'] > 140]
        note('bubble_nodes', bub)
        return
    d = P(vp, 'rec_bubble')
    meta = rec(u, d, 7600, every=200, dense=[(0, 1600, 50), (4000, 7600, 100)],
               actions={100: lambda: u.tap_bear(512, 640)}, nodes_at=True)
    W, H = u.viewport
    seen = []
    for f in meta['frames']:
        b = [(n['label'][:70], node_box(n)) for n in f['nodes'] if n['label'] and n['role'] in ('text', '') and
             140 < n['y'] < H * 0.8 and not re.match(r'^\d+\n', n['label'])]
        seen.append((f['t_ms'], b))
    note('bubble_nodes_changes', [s for i, s in enumerate(seen) if i == 0 or s[1] != seen[i - 1][1]][:20])
    sheet(d, meta, P(vp, 'S08_bubble.jpg'), 'Тап по мишке (100 мс): реплика, %s' % vp, cols=8, cell_w=150,
          pick=lambda f: f['t_ms'] <= 1600 and int(f['t_ms']) % 100 < 60 or f['t_ms'] > 1600 and int(f['t_ms']) % 400 < 60)


def part_stroke(u, vp, story):
    """Погладить по голове (медленно ведём пальцем) и пощекотать живот."""
    u.ensure_main()
    c = u.bear_canvas()
    if not c:
        note('stroke', 'мишки нет')
        return
    s = min(c['w'], c['h']) / 1024.0
    ox, oy = c['x'] + (c['w'] - 1024 * s) / 2, c['y'] + c['h'] - 1024 * s

    def pt(ax, ay):
        return ox + ax * s, oy + ay * s

    def stroke():
        x0, y0 = pt(380, 250)
        x1, y1 = pt(640, 250)
        u.swipe(x0, y0, x1, y1, ms=900, steps=18)
        return {'from': [round(x0), round(y0)], 'to': [round(x1), round(y1)]}

    if not story:
        stroke()
        u.sleep(0.8)
        u.shot(P(vp, '09_stroke.jpg'))
        return
    d = P(vp, 'rec_stroke')
    meta = rec(u, d, 3600, every=100, actions={100: stroke})
    sheet(d, meta, P(vp, 'S09_stroke.jpg'), 'Погладить по голове (ведём 0,9 с с 100 мс), %s' % vp, cols=8, cell_w=150)


def part_circle(u, vp):
    """Общий круг: то же место и размер во всех комнатах и в обоих состояниях."""
    rows = []
    for room in ('play', 'kitchen', 'bath', 'bedroom', 'play'):
        u.ensure_main()
        u.go_room(room)
        rows.append((room, 'open' if rings_open(u) else 'closed', node_box(circle(u))))
        u.sleep(3.8)
        rows.append((room, 'open' if rings_open(u) else 'closed', node_box(circle(u))))
        c = circle(u)
        if c:
            x, y, w, h = node_box(c)
            u.shot(P(vp, '10_circle_%s.png' % room), clip=(x - 10, y - 10, w + 20, h + 20))
    note('circle_boxes_by_room', rows)


def part_lang(u, vp):
    """Шапка, кольца и веер лапы на английском и китайском (обрезка, квадраты)."""
    for code in ('en', 'zh'):
        try:
            u.set_language(code)
            u.wait_settle(1.5, timeout=12)
            u.sleep(1.5)
            u.shot(P(vp, '11_%s_main.jpg' % code), zones=True)
            c = circle(u)
            if c and not rings_open(u):
                u.tap_node(c)
                u.sleep(0.8)
            u.shot(P(vp, '11_%s_rings.png' % code), clip=(0, 0, u.viewport[0], 180))
            note('lang_%s_top' % code, [(n['label'].replace('\n', ' / ')[:40], node_box(n)) for n in u.nodes()
                                        if n['y'] < 170 and n['label']])
            u.sleep(3.8)
            u.open_paw_menu()
            u.sleep(0.8)
            u.shot(P(vp, '11_%s_paw.jpg' % code))
            u.ensure_main()
        except Exception as e:  # noqa: BLE001
            note('lang_%s_error' % code, str(e)[:300])
            try:
                u.ensure_main()
            except Exception:  # noqa: BLE001
                pass
    try:
        u.set_language('ru')
    except Exception as e:  # noqa: BLE001
        note('lang_back_error', str(e)[:200])


def part_child(u, vp, story):
    """Сидящий мишка («Ребёнок» — плиткой-инструментом): реплика у головы, оба героя."""
    u.ensure_main()
    if getattr(u, 'room', 'play') != 'play':
        u.go_room('play')
    rows = []
    for hero in ('boy', 'girl'):
        try:
            u.set_hero_via_tile(hero)
            try:
                u.set_stage_via_tile('child')
            except ux.UXError:
                pass   # плитка уже на «ребёнке» (с 12.12 у девочки — тоже стадии)
            u.sleep(4.5)
            c = u.bear_canvas()
            u.shot(P(vp, '12_child_%s.jpg' % hero), zones=True)
            if story:
                d = P(vp, 'rec_bubble_child_%s' % hero)
                meta = rec(u, d, 6000, every=250, dense=[(0, 1500, 50)],
                           actions={100: lambda: u.tap_bear(512, 640)}, nodes_at=True)
                sheet(d, meta, P(vp, 'S10_bubble_child_%s.jpg' % hero),
                      'Тап по сидящему мишке (%s, 100 мс): реплика, %s' % (hero, vp), cols=8, cell_w=150,
                      pick=lambda f: int(f['t_ms']) % 100 < 60 or f['t_ms'] > 1500)
                fr = min(meta['frames'], key=lambda f: abs(f['t_ms'] - 1500))
                ns = fr['nodes']
            else:
                u.tap_bear(512, 640)
                u.sleep(1.4)
                u.shot(P(vp, '12_child_%s_bubble.jpg' % hero), zones=True, grid=True)
                ns = u.nodes()
            bub = [(n['label'][:60], node_box(n)) for n in ns if n['label'] and n['role'] in ('text', '') and
                   140 < n['y'] < u.viewport[1] * 0.8 and not re.match(r'^\d+\n', n['label'])]
            rows.append({'hero': hero, 'bear_canvas': node_box(c), 'bubble': bub})
        except Exception as e:  # noqa: BLE001
            rows.append({'hero': hero, 'error': str(e)[:300]})
    note('child_bubbles', rows)


def part_relaunch(u, vp, story):
    """Повторный запуск (тот же профиль): окно «Сегодня» снова — виден ли ряд колец после него."""
    st = P(vp, 'state_%s.json' % vp)
    u.save_state(st)
    u2 = ux.open(vp, manual_clock=True, fresh=False, state=st)
    try:
        u2.wait_any([['Забрать', 'Claim'], u2.T_PAW], timeout=60)
        u2.wait_settle(1.0, timeout=12)
        u2.shot(P(vp, '13_relaunch_first.jpg'), zones=True)
        close = u2.find(u2.T_CLOSE, exact=True, role='button')
        note('relaunch_popup', bool(close))
        if close:
            if story:
                d = P(vp, 'rec_relaunch')
                meta = rec(u2, d, 1500, every=100, actions={100: lambda: u2.tap_node(close)}, nodes_at=True)
                st2 = [(f['t_ms'], any(n['label'].startswith(tuple(u2.T_RINGS_HIDE)) for n in f['nodes'])) for f in meta['frames']]
                note('relaunch_rings_flips', [st2[0]] + [s for i, s in enumerate(st2[1:], 1) if s[1] != st2[i - 1][1]])
                sheet(d, meta, P(vp, 'S11_relaunch.jpg'), 'Повторный запуск: крестик окна «Сегодня» (100 мс), %s' % vp,
                      cols=8, cell_w=150)
            else:
                u2.tap_node(close)
                u2.sleep(0.6)
                note('relaunch_rings_open_after_popup', rings_open(u2))
                u2.shot(P(vp, '13_relaunch_after_popup.jpg'), zones=True)
    finally:
        u2.close()


def part_topbuttons(u, vp, story=False):
    """Кнопки справа вверху: «Поделиться» и «Профиль» открываются и закрываются, возврат на главный."""
    rows = []
    for key, lab in (('share', ['Поделиться', 'Share', '分享']), ('profile', u.T_PROFILE)):
        r = {'button': key}
        try:
            u.ensure_main()
            u.tap_label(lab, exact=True, role='button', settle=1.2)
            u.wait_settle(0.8, timeout=8)
            u.shot(P(vp, '15_%s_open.jpg' % key))
            ns = u.nodes()
            r['labels'] = [n['label'].replace('\n', ' / ')[:40] for n in ns if n['label']][:16]
            b = u.find(u.T_CLOSE, exact=True, role='button', nodes=ns) or u.find(u.T_BACK, exact=True, role='button', nodes=ns)
            r['close_button'] = b['label'] if b else None
            if b:
                u.tap_node(b)
            else:
                u.page.keyboard.press('Escape')
            u.sleep(1.0)
            r['main_after_close'] = u.is_main()
            u.shot(P(vp, '15_%s_after_close.jpg' % key))
        except Exception as e:  # noqa: BLE001
            r['error'] = str(e)[:300]
        rows.append(r)
    note('topbuttons', rows)


def part_low(u, vp, story):
    """Показатель ниже 30 %: перемотка часов страницы на 12 ч (сеть отключаем, чтобы
    не дёргать сервер), круг окрашен и покачивается раз в 4 с, тап — подсвечен самый низкий.
    Запускать последней частью: время страницы после неё сдвинуто."""
    u.ensure_main()
    if rings_open(u):
        u.sleep(3.6)
    before = circle(u)['label'].replace('\n', ' / ')
    u.offline = True
    u.freeze()
    try:
        for _ in range(24):
            u.page.evaluate('() => window.__tt.step(1800000, {quiet: 1})')
        u.step(30)
    finally:
        u.unfreeze()
    u.sleep(1.5)
    c = circle(u)
    note('low_circle_label', [before, c['label'].replace('\n', ' / ') if c else None])
    u.shot(P(vp, '14_low_main.jpg'), zones=True)
    x, y, w, h = node_box(c)
    box = (x - 14, y - 14, w + 28, h + 28)
    if story:
        d = P(vp, 'rec_low_wiggle')
        meta = rec(u, d, 9000, every=100)
        files = frames_of(d, meta)
        ds = [(f['t_ms'], round(crop_diff(files[0], p, box), 2)) for f, p in zip(meta['frames'], files)]
        note('low_wiggle_diffs', [t for t in ds if t[1] > 1.5])
        crop_sheet(d, meta, box, P(vp, 'S12_low_wiggle.jpg'), 'Круг при показателе ниже 30 %: покачивание',
                   pick=lambda f: int(f['t_ms']) % 200 < 60, cols=6)
    else:
        u.sleep(4.5)
    u.tap_node(c)
    u.sleep(0.9)
    u.shot(P(vp, '14_low_rings_open.png'), clip=(0, 0, u.viewport[0], y + h + 30))
    note('low_rings_labels', [n['label'].replace('\n', ' ') for n in u.nodes() if n['y'] < y + h and n['label']])


NAME = 'Тедди'
PARTS_ALL = ['header', 'rings', 'touch', 'paw', 'sections', 'topbuttons', 'rooms', 'toast', 'bubble', 'stroke',
             'circle', 'child', 'relaunch', 'lang', 'low']   # low — всегда последней: сдвигает часы страницы


def close_shop_x(u, nodes=None):
    """Крестик магазина: у шапки магазина одна общая кнопка доступности
    «Магазин / монеты / Закрыть» — крестик на её правом краю. Нажать его."""
    ns = nodes if nodes is not None else u.nodes()
    for n in ns:
        lab = n['label'].split('\n')
        if n['role'] == 'button' and len(lab) >= 2 and lab[-1].strip() in u.T_CLOSE and n['w'] > 200:
            u.tap(n['x'] + n['w'] - 32, n['y'] + n['h'] / 2)
            return n
    return None


def patch_ensure_main(u):
    """ux.ensure_main не находит крестик магазина (см. close_shop_x) — сначала он."""
    orig = u.ensure_main

    def ensure_main(timeout=25):
        for _ in range(3):
            if close_shop_x(u):
                u.sleep(1.0)
            else:
                break
        return orig(timeout=timeout)
    u.ensure_main = ensure_main


def run(vp, parts, story):
    global RES
    RES = {'viewport': vp, 'story': story, 'started': time.strftime('%H:%M:%S')}
    t0 = time.time()
    u = ux.open(vp, manual_clock=True)
    patch_ensure_main(u)
    try:
        part_onboard(u, vp, story)
        RES['user_id'] = u.user_id()
        for p in parts:
            print('== %s %s' % (vp, p), flush=True)
            fn = globals()['part_' + p]
            try:
                if p in ('header', 'sections', 'circle', 'lang'):
                    fn(u, vp)
                else:
                    fn(u, vp, story)
            except Exception as e:  # noqa: BLE001
                note('error_' + p, '%s: %s' % (type(e).__name__, str(e)[:400]))
                try:
                    u.shot(P(vp, 'error_%s.jpg' % p))
                    u.unfreeze()
                    u.ensure_main()
                except Exception:  # noqa: BLE001
                    pass
    finally:
        RES['seconds'] = round(time.time() - t0)
        RES['page_errors'] = u.errors[:10]
        with open(P(vp, 'results_%s.json' % vp), 'w', encoding='utf-8') as f:
            json.dump(RES, f, ensure_ascii=False, indent=1)
        u.close()


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    parts = None
    for a in sys.argv[1:]:
        if a.startswith('--parts'):
            parts = a.split('=', 1)[1].split(',') if '=' in a else None
    if '--parts' in sys.argv:
        parts = sys.argv[sys.argv.index('--parts') + 1].split(',')
        args = [a for a in args if a != sys.argv[sys.argv.index('--parts') + 1]]
    if '--name' in sys.argv:
        NAME = sys.argv[sys.argv.index('--name') + 1]
        args = [a for a in args if a != NAME]
    for vp in (args or ['large']):
        story = vp == 'large' and '--nostory' not in sys.argv
        run(vp, parts or PARTS_ALL, story)
