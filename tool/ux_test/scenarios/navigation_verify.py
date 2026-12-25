"""Независимая проверка находок области «Главный экран и навигация».
Только смотрит — ничего не меняет.

    UX_TESTER=navigation-verify python3 tool/ux_test/scenarios/navigation_verify.py large   # раскадровки
    UX_TESTER=navigation-verify python3 tool/ux_test/scenarios/navigation_verify.py phones  # small + tablet, снимки

Кадры — <UX_OUT>/navigation/verify/, замеры — verify_<часть>.json.
"""
import json
import os
import re
import sys
import time

os.environ.setdefault('UX_TESTER', 'navigation-verify')
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..'))
sys.path.insert(0, HERE)
import ux  # noqa: E402
import navigation as nav  # noqa: E402  (рекордер и листы)

RES = {}


def V(*parts):
    return ux.out('navigation', 'verify', *parts)


def note(k, v):
    RES[k] = v
    print('  %s: %s' % (k, json.dumps(v, ensure_ascii=False)[:500]), flush=True)


def box(n):
    return [round(n[k]) for k in ('x', 'y', 'w', 'h')] if n else None


def rings_state(nodes):
    if any(n['label'].startswith(tuple(ux.UX.T_RINGS_HIDE)) for n in nodes):
        return 'open'
    if any(n['label'].startswith(tuple(ux.UX.T_RINGS_SHOW)) for n in nodes):
        return 'closed'
    return None


def fast_onboard(u, name):
    """Гость как быстрый игрок: каждое окно закрываем сразу, как оно появилось.
    Пишем, когда ряд колец появился в дереве и когда он свернулся."""
    t0 = time.time()
    u.wait_for(u.T_SKIP, timeout=60)
    u.tap_label(u.T_SKIP, settle=0.3)
    named = False
    log = []
    first_rings = None
    end = time.time() + 90
    while time.time() < end:
        ns = u.nodes()
        st = rings_state(ns)
        if st and first_rings is None:
            first_rings = round(time.time() - t0, 1)
            log.append((first_rings, 'кольца в дереве: %s' % st))
        if u.find(['Забрать', 'Claim', '领取'], nodes=ns) and u.find(u.T_CLOSE, exact=True, role='button', nodes=ns):
            log.append((round(time.time() - t0, 1), 'окно «Сегодня», кольца: %s' % st))
            break
        fs = [n for n in ns if n['role'] == 'textbox']
        if fs and not named and u.find(['Назвать', 'Name'], exact=True, role='button', nodes=ns):
            u.tap_node(fs[0])
            u.sleep(0.3)
            u.page.keyboard.type(name, delay=20)
            u.sleep(0.3)
            named = True
        for b in ['Дать имя', 'Назвать', 'Пропустить']:
            n = u.find(b, exact=True, role='button', nodes=ns)
            if n and not (b == 'Назвать' and not named):
                u.tap_node(n)
                log.append((round(time.time() - t0, 1), 'нажато «%s», кольца: %s' % (b, st)))
                u.sleep(1.2)
                break
        else:
            u.sleep(0.3)
    u.account = ux.log_account('guest', tester=ux.TESTER, user_id=u.user_id(), name=name,
                               viewport=u.vp_name, lang=u.lang)
    return log


def run_large():
    u = ux.open('large', manual_clock=True)
    nav.patch_ensure_main(u)
    try:
        log = fast_onboard(u, 'Тедди')
        note('onboard_log', log)
        close = u.find(u.T_CLOSE, exact=True, role='button')
        u.shot(V('L01_daily_popup.jpg'), zones=True)
        # 1) закрываем «Сегодня» сразу, как оно появилось
        d = V('rec_L01_after_daily')
        meta = nav.rec(u, d, 1600, every=100, actions={100: lambda: u.tap_node(close)}, nodes_at=True)
        st = [(f['t_ms'], rings_state(f['nodes'])) for f in meta['frames']]
        note('rings_after_daily', st)
        bub = [(f['t_ms'], [n['label'][:40] for n in f['nodes'] if n['role'] == 'text' and 150 < n['y'] < 600])
               for f in meta['frames']]
        note('bubble_after_daily', bub)
        nav.sheet(d, meta, V('V01_after_daily.jpg'), 'Проверка: крестик «Сегодня» в 100 мс (быстрый игрок), large',
                  cols=6, cell_w=180)
        u.ensure_main()
        u.sleep(4.0)
        # 2) раскрытие ряда колец
        circ = u.find(u.T_RINGS_SHOW)
        note('circle_before', box(circ))
        d = V('rec_L02_rings_open')
        meta = nav.rec(u, d, 900, every=50, actions={100: lambda: u.tap_node(circ)})
        W, H = u.viewport
        nav.crop_sheet(d, meta, (0, 0, W, 150), V('V02_rings_open.jpg'), 'Проверка: раскрытие колец (тап 100 мс), large',
                       cols=2)
        u.sleep(4.0)
        # 3) раскрытие меню лапы
        paw = u.find(u.T_PAW, exact=True, role='button')
        d = V('rec_L03_paw_open')
        meta = nav.rec(u, d, 900, every=50, actions={100: lambda: u.tap_node(paw)})
        nav.sheet(d, meta, V('V03_paw_open.jpg'), 'Проверка: раскрытие меню лапы (тап 100 мс), large', cols=6, cell_w=160)
        u.sleep(0.5)
        u.shot(V('L03_paw_zones.jpg'), zones=True, grid=True)
        ns = u.nodes()
        cov = {}
        for k in ('learning', 'catalog', 'shop', 'furnish'):
            n = u.find(u.T_SECTION[k], exact=True, role='button', nodes=ns)
            cov[k] = [box(n), u.covered((n['x'], n['y'], n['w'], n['h']), nodes=ns) if n else None]
        note('paw_cover_large', cov)
        u.tap_node(paw)
        u.sleep(1.0)
        # 4) реплика: печать по кадрам
        u.ensure_main()
        u.sleep(5.0)
        d = V('rec_L04_bubble')
        meta = nav.rec(u, d, 2400, every=50, actions={100: lambda: u.tap_bear(512, 640)}, nodes_at=True)
        seq = []
        for f in meta['frames']:
            t = [n['label'][:50] for n in f['nodes'] if n['role'] == 'text' and 150 < n['y'] < H * 0.55]
            seq.append((f['t_ms'], t))
        note('bubble_seq', [s for i, s in enumerate(seq) if i == 0 or s[1] != seq[i - 1][1]])
        nav.sheet(d, meta, V('V04_bubble.jpg'), 'Проверка: печать реплики (тап 100 мс), large', cols=8, cell_w=150)
        u.sleep(5.0)
        # 5) переход в кухню
        u.ensure_main()
        u.open_room_menu()
        u.sleep(0.8)
        food = u.find([re.compile(r'^%s\b' % re.escape(v)) for v in u.T_ROOM['kitchen']])
        d = V('rec_L05_room')
        meta = nav.rec(u, d, 700, every=50, actions={100: lambda: u.tap_node(food)})
        fr = nav.frames_of(d, meta)
        diffs = [round(nav.crop_diff(fr[i - 1], fr[i], (0, 160, W, H - 320)), 1) for i in range(1, len(fr))]
        note('room_diffs', list(zip([f['t_ms'] for f in meta['frames'][1:]], diffs)))
        nav.sheet(d, meta, V('V05_room_play_kitchen.jpg'), 'Проверка: игровая → кухня (тап «Еда» 100 мс), large',
                  cols=5, cell_w=170)
        u.sleep(1.0)
        u.go_room('play')
        u.sleep(1.0)
        # 6) уведомления: «Тюль», «Потолок», «Тюль»
        u.open_furnish()
        u.sleep(1.0)
        chip = u.find(re.compile(r'^(Тюль|Tulle|纱帘)'))
        chip2 = u.find(re.compile(r'^(Потолок|Ceiling|天花板)'))
        d = V('rec_L06_toasts')
        meta = nav.rec(u, d, 7000, every=250, actions={100: lambda: u.tap_node(chip), 350: lambda: u.tap_node(chip2),
                                                     600: lambda: u.tap_node(chip)}, nodes_at=True)
        st = [(f['t_ms'], [n['label'][:45] for n in f['nodes'] if n['y'] < 160 and nav.TOAST_RE.search(n['label'])])
              for f in meta['frames']]
        note('toast_seq', [s for i, s in enumerate(st) if i == 0 or s[1] != st[i - 1][1]])
        nav.crop_sheet(d, meta, (0, 0, W, 120), V('V06_toasts.jpg'),
                       'Проверка: «Тюль» 100 мс, «Потолок» 350 мс, «Тюль» 600 мс — верх экрана, large', cols=2)
        u.ensure_main()
        # 7) «Обучение»
        u.open_learning()
        u.sleep(1.0)
        u.shot(V('L07_learning.jpg'))
        note('learning_labels', u.labels()[:20])
        u.ensure_main()
    finally:
        with open(V('verify_large.json'), 'w', encoding='utf-8') as f:
            json.dump(RES, f, ensure_ascii=False, indent=1)
        u.close()


def run_phones():
    # small: длинное имя, кнопка профиля у девочки и мальчика, веер лапы
    u = ux.open('small')
    try:
        u.start_guest('Ваня-Медвежонок')
        u.wait_settle(1.0, timeout=10)
        u.shot(V('S01_header_long_name.png'), clip=(0, 0, 375, 170))
        note('small_header_nodes', [(n['label'][:60], box(n)) for n in u.nodes() if n['y'] < 60 and n['label']])
        for hero in ('girl', 'boy'):
            try:
                u.set_hero_via_tile(hero)
                u.sleep(1.5)
                u.shot(V('S02_header_%s.png' % hero), clip=(0, 0, 375, 170))
            except Exception as e:  # noqa: BLE001
                note('hero_%s_err' % hero, str(e)[:200])
        u.open_paw_menu()
        u.sleep(0.8)
        u.shot(V('S03_paw_zones_small.jpg'), zones=True, grid=True)
        ns = u.nodes()
        cov = {}
        for k in ('learning', 'catalog'):
            n = u.find(u.T_SECTION[k], exact=True, role='button', nodes=ns)
            cov[k] = [box(n), u.covered((n['x'], n['y'], n['w'], n['h']), nodes=ns) if n else None]
        note('paw_cover_small', cov)
        u.ensure_main()
    finally:
        u.close()
    # tablet: новорождённый лежит — где реплика; веер лапы
    u = ux.open('tablet')
    try:
        u.start_guest('Тедди')
        u.wait_settle(1.0, timeout=10)
        u.open_paw_menu()
        u.sleep(0.8)
        u.shot(V('T01_paw_zones_tablet.jpg'), zones=True, grid=True)
        u.ensure_main()
        try:
            u.set_hero_via_tile('boy')
            u.set_stage_via_tile('newborn')
        except Exception as e:  # noqa: BLE001
            note('tablet_stage_err', str(e)[:200])
        u.sleep(5.0)
        u.tap_bear(512, 640)
        u.sleep(1.3)
        u.shot(V('T02_newborn_bubble_tablet.jpg'), zones=True, grid=True)
        note('tablet_bubble_nodes', [(n['label'][:50], box(n)) for n in u.nodes()
                                     if n['role'] == 'text' and 150 < n['y'] < 900 and n['label']])
        note('tablet_bear_canvas', box(u.bear_canvas()))
    finally:
        with open(V('verify_phones.json'), 'w', encoding='utf-8') as f:
            json.dump(RES, f, ensure_ascii=False, indent=1)
        u.close()


def run_toast2():
    """Двойное касание одной кнопки «Тюль · скоро»: одинаковая плашка дважды подряд?"""
    u = ux.open('small', manual_clock=True)
    nav.patch_ensure_main(u)
    try:
        u.start_guest('Тедди')
        u.wait_settle(1.0, timeout=10)
        u.shot(V('X01_header_small.png'), clip=(0, 0, 375, 170))
        u.open_furnish()
        u.sleep(1.0)
        chip = u.find(re.compile(r'^(Тюль|Tulle|纱帘)'))
        d = V('rec_X02_toast_double')
        meta = nav.rec(u, d, 5000, every=250, actions={100: lambda: u.tap_node(chip), 400: lambda: u.tap_node(chip)},
                       nodes_at=True)
        st = [(f['t_ms'], [n['label'][:45] for n in f['nodes'] if n['y'] < 160 and nav.TOAST_RE.search(n['label'])])
              for f in meta['frames']]
        note('toast_double_seq', [s for i, s in enumerate(st) if i == 0 or s[1] != st[i - 1][1]])
        W, H = u.viewport
        nav.crop_sheet(d, meta, (0, 0, W, 110), V('V07_toast_double.jpg'),
                       'Проверка: «Тюль» дважды (100 и 400 мс) — верх экрана, small', cols=2)
        u.ensure_main()
    finally:
        with open(V('verify_toast2.json'), 'w', encoding='utf-8') as f:
            json.dump(RES, f, ensure_ascii=False, indent=1)
        u.close()


if __name__ == '__main__':
    what = sys.argv[1] if len(sys.argv) > 1 else 'large'
    {'large': run_large, 'phones': run_phones, 'toast2': lambda: run_toast2()}[what]()
