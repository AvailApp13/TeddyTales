"""Независимая проверка находок области «Игровая» (06.12, только чтение).

Фазы:
  buy     — свежий гость (large), покупки в магазине: полка, кресло мятное,
            комод, ковёр с сердцем, картина, игрушка «Мишка»; снимок после
            каждой (видно ли купленное над панелью), профиль сохраняется.
  reload  — перезапуск с тем же профилем: что осталось в комнате.
  tapnear — тап по мебели рядом с мишкой (окно вещи или реакция мишки).
  buymore — «Обставить» → «Купить ещё»: куда ведёт.
  small   — 375×667: магазин «Мебель» на полэкрана, «Обставить» → «Пол».
  boy     — мальчик-ребёнок рядом с креслом у окна на трёх экранах.
Кадры — <UX_OUT>/playroom/verify/. Код и сервер не меняет.
"""
from __future__ import annotations

import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault('UX_TESTER', 'playroom-verify')
import ux  # noqa: E402
import playroom as pr  # noqa: E402

V = 'verify'
pr.JOURNAL = ux.out('playroom', V, 'journal.jsonl')
STATE = ux.out('playroom', V, 'state_large.json')


def p(*a):
    return ux.out('playroom', V, *a)


def log(**kw):
    kw['t'] = time.strftime('%H:%M:%S')
    with open(p('journal.jsonl'), 'a', encoding='utf-8') as f:
        f.write(json.dumps(kw, ensure_ascii=False) + '\n')
    print(json.dumps(kw, ensure_ascii=False)[:600], flush=True)


def room_items(u):
    return sorted(n['label'] for n in u.nodes() if n['role'] == 'button' and n['label'] in pr.BY_NAME)


def phase_buy():
    u = ux.open('large')
    try:
        u.start_guest('Тедди')
        uid = u.user_id()
        log(step='account', uid=uid, pressed=u.pressed)
        u.wait_settle(1.0, timeout=10)
        u.shot(p('a0_main_new.jpg'))
        res = {}
        plan = [('Мебель', ['Книжная полка', 'Кресло мятное', 'Комод']),
                ('Декор', ['Ковёр с сердцем', 'Картина мишка']),
                ('Игрушки', ['Мишка'])]
        for tab, names in plan:
            pr.open_shop_tab(u, tab)
            u.sleep(0.6)
            for nm in names:
                r = pr.buy_card(u, nm)
                res[nm] = r
                u.sleep(0.8)
                u.shot(p('a1_buy_%s.jpg' % pr.BY_NAME[nm]))
                log(step='buy', item=nm, r=r, toast=[l for l in u.labels() if 'Куплено' in l][:2])
            u.page.mouse.wheel(0, -4000)
        u.ensure_main()
        u.sleep(2.0)
        before = room_items(u)
        u.shot(p('a2_main_after_buy.jpg'), zones=True)
        u.save_state(STATE)
        log(step='after_buy', uid=uid, res=res, room=before)
    finally:
        u.close()


def phase_reload():
    u = ux.open('large', fresh=False, state=STATE)
    try:
        u.wait_settle(2.0, timeout=30)
        u.ensure_main()
        u.sleep(3.0)
        after = room_items(u)
        u.shot(p('b1_main_after_reload.jpg'), zones=True)
        u.open_furnish()
        u.sleep(1.0)
        ribbon = pr.ribbon_names(u)
        u.shot(p('b2_furnish_after_reload.jpg'))
        log(step='reload', room=after, ribbon=ribbon)
        u.tap_label('Готово', exact=True, role='button', settle=1.0)
        u.save_state(STATE)
    finally:
        u.close()


def phase_tapnear():
    """Тапы по точкам кадра комнаты (u, v в пикселях кадра 941×1672)."""
    from PIL import Image, ImageDraw
    u = ux.open('large', fresh=False, state=STATE)
    try:
        u.wait_settle(2.0, timeout=30)
        u.ensure_main()
        # кресло у окна и растение в углу — через «Обставить»
        u.open_furnish()
        u.sleep(1.0)
        room = pr.Room(u)
        okc = room.place('floor_left', 'armchair_sage', tag='verify')
        okp = room.place('corner_right', 'plant', tag='verify')
        log(step='tapnear_place', armchair=okc, plant=okp)
        u.tap_label('Готово', exact=True, role='button', settle=1.0)
        u.ensure_main()
        u.sleep(3.0)
        W, H = u.viewport
        sc = H / 1672.0
        ox = (W - 941 * sc) / 2
        items = {n['label']: n for n in u.nodes() if n['role'] == 'button' and n['label'] in pr.BY_NAME}
        log(step='tapnear_items', items={k: (v['x'], v['y'], v['w'], v['h']) for k, v in items.items()})
        tests = [('комод_правый_край', (795, 840)), ('растение_в_углу', (772, 860)),
                 ('кресло_подлокотник', (110, 930)), ('пустая_стена', (700, 560)),
                 ('картина', (390, 414))]
        for variant in ('as_is', 'child'):
            if variant == 'child':
                u.set_hero_via_tile('girl')
                u.sleep(2.0)
            res = []
            for name, (uu, vv) in tests:
                x, y = ox + uu * sc, vv * sc
                u.sleep(4.5)
                u.tap(x, y)
                u.sleep(1.0)
                labs = u.labels()
                path = p('c_tap_%s_%s.jpg' % (variant, name))
                u.shot(path)
                im = Image.open(path).convert('RGB')
                ImageDraw.Draw(im).ellipse((x - 9, y - 9, x + 9, y + 9), outline=(255, 0, 0), width=3)
                im.save(path, quality=85)
                res.append({'test': name, 'path': path, 'x': round(x), 'y': round(y),
                            'item_window': any('Убрать из комнаты' in l for l in labs),
                            'bubble': [l for l in labs if len(l) < 40 and l.endswith(('.', '!', '…'))][:3]})
                u.ensure_main()
            log(step='tapnear', variant=variant, res=res)
            ux.contact_sheet([r_['path'] for r_ in res], p('c_tap_sheet_%s.jpg' % variant), cols=5, cell_w=240,
                             labels=['%s: %s' % (r_['test'], 'окно вещи' if r_['item_window'] else 'нет окна')
                                     for r_ in res],
                             title='Тап по мебели рядом с мишкой (красный круг), 430x932, %s' % variant)
    finally:
        u.close()


def phase_buymore():
    u = ux.open('large', fresh=False, state=STATE)
    try:
        u.wait_settle(2.0, timeout=30)
        u.ensure_main()
        u.open_furnish()
        u.sleep(1.0)
        u.shot(p('d1_furnish.jpg'))
        ok = pr.ribbon_tap(u, 'Купить ещё')
        u.sleep(1.5)
        u.shot(p('d2_after_buy_more.jpg'))
        labs = u.labels()
        log(step='buymore', tapped=ok, furnish_open=bool(pr.bar_top(u)),
            categories=bool(u.find(re.compile(r'^Мебель\n\d+ вещ'))), labels=labs[:30])
        # закрыть магазин — что видно дальше
        g = u.find(re.compile(r'^Магазин\n\d+'))
        if g:
            u.tap(g['x'] + g['w'] - 36, g['y'] + 16)
        else:
            u.try_tap('Закрыть', exact=True, role='button')
        u.sleep(1.5)
        u.shot(p('d3_after_close.jpg'))
        log(step='buymore_close', furnish_open=bool(pr.bar_top(u)), main=u.is_main())
    finally:
        u.close()


def phase_small():
    u = ux.open('small', fresh=False, state=STATE)
    try:
        u.wait_settle(2.0, timeout=30)
        u.ensure_main()
        u.open_shop()
        u.sleep(1.0)
        u.tap_node(u.find(re.compile(r'^Мебель\n')))
        u.sleep(1.5)
        u.shot(p('e1_small_shop_furniture.jpg'), zones=True)
        u.dump(p('e1_small_shop_furniture.txt'))
        u.ensure_main()
        u.open_furnish()
        u.sleep(1.0)
        u.shot(p('e2_small_furnish.jpg'))
        u.tap_label('Пол', exact=True, role='button', settle=0.8)
        u.shot(p('e3_small_floor.jpg'))
        u.dump(p('e3_small_floor.txt'))
        u.tap_label('Стены', exact=True, role='button', settle=0.8)
        u.shot(p('e4_small_walls.jpg'))
        u.tap_label('Интерьер', exact=True, role='button', settle=0.8)
        for nm in ['Ковёр', 'Кубики']:
            if pr.ribbon_tap(u, nm):
                u.sleep(0.8)
                u.shot(p('e5_small_pick_%s.jpg' % pr.BY_NAME[nm]))
                pr.lift_check(u, nm, 'verify')
                pr.ribbon_tap(u, nm)
                u.sleep(0.6)
        u.tap_label('Готово', exact=True, role='button', settle=1.0)
    finally:
        u.close()


def phase_boy():
    u = ux.open('large', fresh=False, state=STATE)
    try:
        u.wait_settle(2.0, timeout=30)
        u.ensure_main()
        u.set_hero_via_tile('boy')
        u.set_stage_via_tile('child')
        u.sleep(2.0)
        for vp in ['small', 'large', 'tablet']:
            pr.resize(u, vp)
            u.sleep(1.5)
            u.shot(p('f_boy_child_%s.jpg' % vp), zones=True)
        pr.resize(u, 'large')
        u.set_hero_via_tile('girl')
        u.sleep(2.0)
        u.shot(p('f_girl_child_large.jpg'), zones=True)
        log(step='boy', labels=[l for l in u.labels() if 'Новорожд' in l or 'дней' in l][:4])
    finally:
        u.close()


def _uv(u, uu, vv):
    W, H = u.viewport
    sc = H / 1672.0
    return (W - 941 * sc) / 2 + uu * sc, vv * sc


def phase_window():
    """Окно вещи (кресло: «Заменить на» × 5) поверх ленты эмоций и лапы; затем
    замена на розовое «Кресло» и снимки на трёх экранах."""
    u = ux.open('small', fresh=False, state=STATE)
    try:
        u.wait_settle(2.0, timeout=30)
        u.ensure_main()
        u.sleep(4.0)
        res = {}
        for vp in ['small', 'large', 'tablet']:
            pr.resize(u, vp)
            u.sleep(4.5)
            x, y = _uv(u, 110, 930)
            u.tap(x, y)
            u.sleep(1.2)
            ns = u.nodes()
            win = u.find('Убрать из комнаты', nodes=ns)
            close = u.find('Закрыть', exact=True, role='button', nodes=ns)
            last = [n for n in ns if n['label'] and n['label'].startswith('Подвесное кресло')]
            box = None
            if win and last:
                l = last[-1]
                box = (min(win['x'], l['x']) - 16, (close or win)['y'] - 16, max(win['w'], l['w']) + 32,
                       l['y'] + l['h'] + 16 - ((close or win)['y'] - 16))
            res[vp] = {'window': bool(win), 'box': box, 'covers': u.covered(box, ns) if box else None,
                       'zones': [z[:5] for z in u.zones(ns)]}
            u.shot(p('g_window_%s.jpg' % vp), zones=True)
            u.ensure_main()
        log(step='window', res=res)
        # заменить на розовое «Кресло» (покупка из окна вещи)
        pr.resize(u, 'large')
        u.sleep(4.5)
        u.tap(*_uv(u, 110, 930))
        u.sleep(1.2)
        n = u.find(re.compile(r'^Кресло\n?\s*130|^Кресло$'), role='button') or u.find('Кресло', exact=True)
        log(step='replace_btn', node=n)
        if n:
            u.tap_node(n)
            u.sleep(1.2)
            u.shot(p('g_replace_confirm.jpg'))
            u.try_tap('Купить', exact=True, role='button', timeout=4)
            u.sleep(2.0)
        u.ensure_main()
        u.set_hero_via_tile('girl')
        u.sleep(2.0)
        for vp in ['small', 'large', 'tablet']:
            pr.resize(u, vp)
            u.sleep(1.5)
            u.shot(p('g_pink_%s.jpg' % vp), zones=True)
        log(step='pink', items=room_items(u))
    finally:
        u.close()


def phase_zh():
    """Китайский: лента «Обставить» (интерьер, стены, пол) и магазин на маленьком экране."""
    u = ux.open('small', fresh=False, state=STATE)
    try:
        u.wait_settle(2.0, timeout=30)
        u.ensure_main()
        u.set_language('zh')
        u.ensure_main()
        u.sleep(2.0)
        u.wait_settle(1.5, timeout=15)
        u.shot(p('h_zh_main.jpg'))
        u.open_furnish()
        u.sleep(2.0)
        u.shot(p('h_zh_furnish.jpg'))
        u.dump(p('h_zh_furnish.txt'))
        labs = u.labels()
        log(step='zh_furnish', labels=labs[:40])
        for tab in ['墙', '地板', '墙面', '墙壁']:
            n = u.find(tab, exact=True, role='button')
            if n:
                u.tap_node(n)
                u.sleep(1.5)
                u.shot(p('h_zh_tab_%s.jpg' % tab))
                u.dump(p('h_zh_tab_%s.txt' % tab))
        u.ensure_main()
        u.open_shop()
        u.sleep(1.5)
        u.shot(p('h_zh_shop.jpg'))
        cats = [n for n in u.nodes() if n['label'] and '\n' in n['label'] and n['role'] in ('button', 'group')]
        log(step='zh_shop', cats=[c['label'] for c in cats][:10])
        if len(cats) >= 2:
            u.tap_node(sorted(cats, key=lambda c: (c['y'], c['x']))[1])
            u.sleep(1.5)
            u.shot(p('h_zh_shop_cat.jpg'))
            u.dump(p('h_zh_shop_cat.txt'))
        u.ensure_main()
        u.set_language('ru')
    finally:
        u.close()


if __name__ == '__main__':
    fns = {'buy': phase_buy, 'reload': phase_reload, 'tapnear': phase_tapnear,
           'buymore': phase_buymore, 'small': phase_small, 'boy': phase_boy,
           'window': phase_window, 'zh': phase_zh}
    for ph in sys.argv[1:]:
        t0 = time.time()
        try:
            fns[ph]()
        except Exception as e:
            import traceback
            log(step=ph, error=repr(e), tb=traceback.format_exc()[-1200:])
        log(step='done', phase=ph, sec=round(time.time() - t0))
