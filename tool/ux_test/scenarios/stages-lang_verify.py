"""Перепроверка находок области stages-lang (независимый проверяющий).

Запуск:
  UX_TESTER=stages-lang-verify python3 tool/ux_test/scenarios/stages-lang_verify.py en small
  UX_TESTER=stages-lang-verify python3 tool/ux_test/scenarios/stages-lang_verify.py zhfirst tablet
  UX_TESTER=stages-lang-verify python3 tool/ux_test/scenarios/stages-lang_verify.py stages large

Кадры — в <UX_OUT>/stages-lang/verify/<прогон>/, журнал — log.json там же.
Только смотрит: ничего на сервере не меняет, кроме создания гостей.
"""
import json
import os
import sys
import time
import traceback

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))
import ux  # noqa: E402

RUN = {}
LOG = {}
OUT = None


def P(name):
    return os.path.join(OUT, name)


def snap(u, name, **kw):
    path = P(name + '.jpg')
    try:
        u.shot(path, **kw)
    except Exception as e:  # noqa: BLE001
        LOG.setdefault('errors', []).append('%s: %r' % (name, e))
    LOG.setdefault('labels', {})[name] = [l.replace('\n', ' / ') for l in u.labels()][:80]
    save()
    return path


def save():
    with open(P('log.json'), 'w', encoding='utf-8') as f:
        json.dump(LOG, f, ensure_ascii=False, indent=1)


def step(name, fn, *a, **kw):
    try:
        return fn(*a, **kw)
    except Exception as e:  # noqa: BLE001
        LOG.setdefault('errors', []).append('%s: %s' % (name, traceback.format_exc()[-600:]))
        save()
        return None


def wheel(u, dy):
    u.page.mouse.move(u.viewport[0] / 2, u.viewport[1] * 0.6)
    u.page.mouse.wheel(0, dy)
    u.sleep(0.8)


def open_profile_link(u, variants, name, wait=3.0):
    u.ensure_main()
    u.open_profile()
    n = u.scroll_to(variants, max_swipes=8)
    u.tap_node(n)
    u.sleep(wait)
    u.wait_settle(0.8, timeout=8)
    return snap(u, name)


def first_entry(u, prefix):
    """Стартовая на языке браузера → «Пропустить» → карточка рождения (сразу и через 3 с)."""
    u.wait_for(u.T_SKIP, timeout=60)
    u.sleep(1.5)
    snap(u, prefix + '00_start')
    u.tap_label(u.T_SKIP)
    t0 = time.time()
    for i in range(30):
        if u.find(['Дать имя', 'Give a name', '取名', '起名']):
            break
        u.sleep(0.3)
    LOG['birth_card_after_s'] = round(time.time() - t0, 1)
    snap(u, prefix + '01_birth_card_now')
    u.sleep(3.0)
    snap(u, prefix + '02_birth_card_3s')
    u.save_state(P('state_raw.json'))


def run_en(vp):
    u = ux.open(vp, lang='en')
    try:
        first_entry(u, 'A')
        try:
            u._onboard('Teddy', timeout=90)
        finally:
            u.account = ux.log_account('guest', tester=ux.TESTER, user_id=u.user_id(), name='Teddy',
                                       viewport=u.vp_name, lang='en', note='verify stages-lang: en first entry')
        LOG['user_id'] = u.user_id()
        LOG['onboard_pressed'] = getattr(u, 'pressed', None)
        u.sleep(1.0)
        snap(u, 'A03_main_first')
        # язык вручную
        step('set_language', u.set_language, 'en')
        u.sleep(1.0)
        snap(u, 'A04_main_en')
        # кольца
        def rings():
            u.open_room_menu()
            u.sleep(0.6)
            snap(u, 'A05_rings')
        step('rings', rings)
        u.sleep(3.5)
        # дневник
        step('diary', open_profile_link, u, ['Diary', 'Дневник'], 'A06_diary')
        # подарок и задания
        step('daily', open_profile_link, u, ['Daily gift', 'Gift', 'Подарок'], 'A07_daily')
        # настройки
        def settings():
            u.ensure_main()
            u.open_settings()
            u.sleep(3.0)
            snap(u, 'A08_settings')
            wheel(u, u.viewport[1] * 0.5)
            u.sleep(2.0)
            snap(u, 'A09_settings_p2')
        step('settings', settings)
        # обустройство → пол
        def furnish():
            u.ensure_main()
            u.open_furnish()
            u.sleep(1.0)
            if u.try_tap(['Floor', 'Пол'], exact=True, role='button'):
                u.sleep(1.5)
                snap(u, 'A10_furnish_floor')
                W, H = u.viewport
                ns = [n for n in u.nodes() if n['y'] > H * 0.6]
                LOG['furnish_floor_nodes'] = [(n['label'].replace('\n', ' / '), n['role'], n['x'], n['y']) for n in ns][:60]
                u.swipe(W * 0.85, H - 150, W * 0.15, H - 150, ms=400)
                u.sleep(1.2)
                snap(u, 'A11_furnish_floor_swiped')
                LOG['furnish_floor_nodes2'] = [(n['label'].replace('\n', ' / '), n['role'], n['x'], n['y'])
                                               for n in u.nodes() if n['y'] > H * 0.6][:60]
            if u.try_tap(['Walls', 'Стены'], exact=True, role='button'):
                u.sleep(1.5)
                snap(u, 'A12_furnish_walls')
                LOG['furnish_walls_nodes'] = [(n['label'].replace('\n', ' / '), n['role'], n['x'], n['y'])
                                              for n in u.nodes() if n['y'] > u.viewport[1] * 0.6][:60]
        step('furnish', furnish)
        # поделиться: сначала с героем сервера, потом с девочкой из плитки
        def share(tag):
            u.ensure_main()
            if u.try_tap(['Share', 'Поделиться', '分享'], exact=True, role='button'):
                u.sleep(2.0)
                snap(u, 'A13_share_' + tag)
            u.ensure_main()
        step('share_server', share, 'server')
        def girl_share():
            u.ensure_main()
            u.set_hero_via_tile('girl')
            u.sleep(1.5)
            snap(u, 'A14_girl_tile_main')
            share('girl_tile')
        step('girl_share', girl_share)
        # стадия «ребёнок»: кухня → Ready meals; ванная → Potty
        def child():
            u.ensure_main()
            u.set_hero_via_tile('boy')
            u.set_stage_via_tile('child')
            u.sleep(1.0)
            u.go_room('kitchen')
            u.sleep(1.0)
            snap(u, 'A15_kitchen_child')
            if u.try_tap(['Ready meals', 'Готовые блюда'], exact=True, role='button'):
                u.sleep(2.5)
                snap(u, 'A16_kitchen_ready')
                LOG['kitchen_ready_labels'] = [l.replace('\n', ' / ') for l in u.labels()]
            u.ensure_main()
            u.go_room('bath')
            u.sleep(1.0)
            snap(u, 'A17_bath_child')
            if u.try_tap(['Potty', 'В туалет'], exact=True, role='button'):
                u.sleep(0.8)
                snap(u, 'A18_bath_potty')
        step('child', child)
        u.save_state(P('state.json'))
    finally:
        save()
        u.close()


def run_zhfirst(vp):
    u = ux.open(vp, lang='zh')
    try:
        first_entry(u, 'Z')
        try:
            u._onboard('泰迪', timeout=90)
        finally:
            u.account = ux.log_account('guest', tester=ux.TESTER, user_id=u.user_id(), name='泰迪',
                                       viewport=u.vp_name, lang='zh', note='verify stages-lang: zh first entry')
        LOG['user_id'] = u.user_id()
        LOG['onboard_pressed'] = getattr(u, 'pressed', None)
        u.sleep(1.0)
        snap(u, 'Z03_main_first')
        step('daily', open_profile_link, u, ['Подарок', '礼物', '每日', 'Daily gift'], 'Z04_daily')
    finally:
        save()
        u.close()


def run_stages(vp):
    """Мальчик на стадиях 3–5: рост по «Повзрослеть», снимок игровой сразу после роста."""
    u = ux.open(vp, lang='ru')
    try:
        u.start_guest('Тедди')
        LOG['user_id'] = u.user_id()
        u.ensure_main()
        step('boy', u.set_hero_via_tile, 'boy')
        snap(u, 'S1_main')
        for st in (2, 3, 4, 5):
            def grow():
                u.grow_up_via_profile()
                u.sleep(1.0)
                snap(u, 'S%d_growth_screen' % st)
                u.ensure_main()
                u.sleep(2.5)
                snap(u, 'S%d_main' % st)
                snap(u, 'S%d_bear' % st, clip='bear')
            step('grow%d' % st, grow)
    finally:
        save()
        u.close()


def main(argv):
    global OUT
    mode = argv[1] if len(argv) > 1 else 'en'
    vp = argv[2] if len(argv) > 2 else 'small'
    OUT = ux.out('stages-lang', 'verify', '%s_%s' % (mode, vp), 'x')[:-2]
    os.makedirs(OUT, exist_ok=True)
    LOG['mode'] = mode
    LOG['vp'] = vp
    LOG['started'] = time.strftime('%H:%M:%S')
    {'en': run_en, 'zhfirst': run_zhfirst, 'stages': run_stages}[mode](vp)
    LOG['finished'] = time.strftime('%H:%M:%S')
    save()


if __name__ == '__main__':
    main(sys.argv)
