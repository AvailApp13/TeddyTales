"""Сценарий области «Игровая: обустройство, магазин, вещи и их размеры» (06.12).

Проходит путь игрока в настоящем приложении (готовая веб-сборка, сервер
настоящий) и снимает доказательства в <UX_OUT>/playroom/:

  newroom  — новый гость на трёх экранах: комната нового игрока, лента
             «Обставить» (вкладки «Интерьер / Стены / Пол»), id учёток
             для проверки сервера (SQL только SELECT).
  shop     — магазин из лапы: высота панели (категории / 0,45 / 0,9),
             покупка, вещь сразу в комнате, магазин остаётся в категории,
             «Назад» на уровень вверх, закрытие крестиком и свайпом, тап мимо.
  buyall   — купить все вещи игровой, у которых есть место (монеты — порог
             тестового кошелька 5000).
  matrix   — все 56 пар «место × вещь»: расстановка по конфигурациям через
             ленту «Обставить», после каждой — снимки с мишкой на трёх экранах
             (окно меняет размер: small 375×667, large 430×932, tablet 820×1180),
             проверка «места над лентой» (furnishLift) для каждой выбранной вещи.
  hit      — нажимается только вещь: тап по тени и прозрачному углу слоя.
  stages   — мишка рядом с мебелью: мальчик «ребёнок / новорождённый / малыш»,
             девочка «ребёнок» (плитки ленты — только инструмент).
  shopclose— крестик, тап по комнате над панелью, куда ведёт «Купить ещё».
  liftcheck— места стартовых вещей относительно ленты «Обставить».
  matrix2  — добор конфигураций 4–7 (крупные вещи, стена, игрушки).
  showcase — обставить всю комнату одним набором (для stages).
  tapnear  — тап по мебели рядом с мишкой: окно вещи или реакция мишка.
  reload   — расстановка сохраняется после перезапуска.
  lift     — покадровая съёмка подъёма комнаты при выборе ковра.
Экран длинного прохода — PLAYROOM_VP (по умолчанию large), профиль —
PLAYROOM_STATE. Расчёт всех 56 пар по паспорту — playroom_geometry.py.

Запуск:  UX_TESTER=playroom python3 tool/ux_test/scenarios/playroom.py [фазы]
Без фаз — все по порядку. Сценарий только читает: код и настройки сервера не
меняет; учётки гостей пишет в журнал учёток стенда.
"""
from __future__ import annotations

import json
import os
import re
import sys
import time
import traceback

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import ux  # noqa: E402

# Горизонтальная прокрутка колесом у левого края ленты не должна уводить
# браузер «назад» (жест истории Chrome) — это не действие игрока на телефоне.
for _a in ('--overscroll-history-navigation=0', '--disable-features=OverscrollHistoryNavigation'):
    if _a not in ux.CHROME_ARGS:
        ux.CHROME_ARGS.append(_a)

AREA = 'playroom'
OUT = ux.out(AREA, '')
REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', '..'))
MEASURE = json.load(open(os.path.join(REPO, 'assets_src/rooms/nursery3d/measure.json'), encoding='utf-8'))
JOURNAL = os.path.join(OUT, 'journal.jsonl')
STATE = os.environ.get('PLAYROOM_STATE') or os.path.join(OUT, 'state_large.json')   # токен — только в папке результатов
MAIN_VP = os.environ.get('PLAYROOM_VP', 'large')   # экран длинного прохода (shop/buyall/matrix…)

NAMES = {
    'armchair': 'Кресло', 'armchair_sage': 'Кресло мятное', 'armchair_bean': 'Кресло-пуф',
    'armchair_flower': 'Кресло-цветок', 'armchair_wing': 'Кресло с ушками',
    'swing': 'Подвесное кресло', 'dresser': 'Комод', 'table': 'Стол', 'plant': 'Растение',
    'plant_ivy': 'Плющ на подставке', 'plant_bear': 'Цветок в кашпо-мишке',
    'flowers_daisy': 'Ромашки в банке', 'flowers_orchid': 'Орхидея', 'flowers_euc': 'Эвкалипт в вазе',
    'dollhouse': 'Кукольный домик', 'house_felt': 'Домик из фетра', 'basket': 'Корзина',
    'basket_star': 'Корзина со звездой', 'pillow_star': 'Подушка звезда', 'teddy': 'Мишка',
    'teddy_cream': 'Мишка кремовый', 'bunny': 'Зайчик', 'bunny_pink': 'Зайчик розовый',
    'cubes': 'Кубики', 'pyramid': 'Пирамидка', 'rug': 'Ковёр', 'rug_cloud': 'Ковёр-облако',
    'rug_heart': 'Ковёр с сердцем', 'pic_bear': 'Картина мишка', 'pic_heart': 'Картина с сердцем',
    'shelf': 'Книжная полка', 'shelf_house': 'Полка-домик', 'shelf_moon': 'Полка-месяц',
}
BY_NAME = {v: k for k, v in NAMES.items()}

# Места и пары — из паспорта (measure.json), как в приложении (RoomSlot.takes).
SLOTS = {s['id'].split('.', 1)[1]: s for s in MEASURE['slots']}
PAIRS = {sid: [it['id'] for it in s['items']] for sid, s in SLOTS.items()}
ITEM = {(sid, it['id']): it for sid, s in SLOTS.items() for it in s['items']}
SLOT_ORDER = ['corner_right', 'floor_right', 'toy_left', 'toy_right', 'floor_left', 'rug',
              'wall_shelf', 'wall_pic_left', 'wall_pic_right']
STARTER_PLACEABLE = {'basket', 'rug', 'plant', 'cubes'}

# Пустые места в обустройстве на large 430×932 (замер 06.12): ширина, высота, x.
# floor_left — после переноса места у окна на 3,40 м (U-24, U-54; было 186, 209, 0).
# 07.12 — сетка размеров, вариант А (замер на стенде): игрушки вглубь и
# меньше (было 137, 137, 10 / 290), полка и картины левее (было 125, 125, 299;
# 76, 76, 131 / 224), floor_right правее и уже — уступает соседям (было
# 174, 174, 242), ковёр ниже (было 362, 217, 45).
EMPTY_SIG = {
    'wall_pic_left': (77, 77, 129), 'wall_pic_right': (77, 77, 207), 'wall_shelf': (126, 126, 285),
    'floor_right': (87, 175, 252), 'floor_left': (156, 174, 0), 'corner_right': (80, 80, 343),
    'toy_left': (80, 80, 9), 'toy_right': (80, 80, 346), 'rug': (363, 165, 46),
}

VPS = ['small', 'large', 'tablet']


def jlog(**kw):
    kw['t'] = time.strftime('%H:%M:%S')
    with open(JOURNAL, 'a', encoding='utf-8') as f:
        f.write(json.dumps(kw, ensure_ascii=False) + '\n')
    print(json.dumps(kw, ensure_ascii=False)[:400], flush=True)


def p(*parts):
    return ux.out(AREA, *parts)


# ----------------------------------------------------------------- помощники
def resize(u, name):
    """Сменить размер окна (только вертикально) — Flutter перестраивает экран."""
    w, h = ux.VIEWPORTS[name]
    u.page.set_viewport_size({'width': w, 'height': h})
    u.cdp.send('Emulation.setDeviceMetricsOverride', {
        'width': w, 'height': h, 'screenWidth': w, 'screenHeight': h,
        'deviceScaleFactor': u.dpr, 'mobile': False})
    u.viewport = (w, h)
    u.vp_name = name
    u.sleep(1.6)
    try:
        u.wait_settle(0.8, timeout=6)
    except Exception:
        pass


def bar_top(u, ns=None):
    """Верх ленты «Обставить» (по строке-подсказке над вкладками)."""
    ns = ns if ns is not None else u.nodes()
    # С обращения на «вы» подсказки — «Выберите…», «Теперь выберите место».
    n = u.find(['Выбери предмет интерьера', 'Теперь выбери место', 'Выбери стены', 'Выбери пол',
                'Выберите предмет интерьера', 'Теперь выберите место', 'Выберите стены', 'Выберите пол'],
               nodes=ns)
    if n is None:
        n = u.find(re.compile(r'^Выбери'), nodes=ns)
    return (n['y'] - 22) if n else None


def room_buttons(u, ns=None):
    """Кнопки мест и вещей в комнате (выше ленты)."""
    ns = ns if ns is not None else u.nodes()
    top = bar_top(u, ns) or u.viewport[1]
    W, H = u.viewport
    out = []
    for n in ns:
        if n['role'] != 'button':
            continue
        if n['w'] >= W - 2 and n['h'] >= H * 0.9:
            continue   # подложка комнаты
        if n['y'] >= top:
            continue
        if n['label'] and n['label'] not in BY_NAME:
            continue
        out.append(n)
    return out


def classify_empty(n):
    best, bd = None, 1e9
    for sid, (w, h, x) in EMPTY_SIG.items():
        d = abs(n['w'] - w) + abs(n['h'] - h) + abs(n['x'] - x) * 0.5
        if d < bd:
            best, bd = sid, d
    return best if bd < 40 else None


def item_tap_point(n, sid, iid):
    """Середина самой вещи (без тени) внутри прямоугольника её слоя."""
    it = ITEM[(sid, iid)]
    u0, v0, u1, v1 = it['layer_rect_px']
    a0, b0, a1, b1 = it['item_bbox_px']
    fx = ((a0 + a1) / 2 - u0) / max(1, (u1 - u0))
    fy = ((b0 + b1) / 2 - v0) / max(1, (v1 - v0))
    return n['x'] + fx * n['w'], n['y'] + fy * n['h']


def ribbon_card(u, name, ns=None):
    ns = ns if ns is not None else u.nodes()
    top = bar_top(u, ns)
    for n in ns:
        if n['role'] == 'button' and n['label'] == name and top is not None and n['y'] > top + 40:
            return n
    return None


def ribbon_tap(u, name, tries=26):
    """Найти карточку своей вещи в ленте (листая её вбок) и нажать."""
    W, H = u.viewport
    went_left = False
    for i in range(tries):
        ns = u.nodes()
        n = ribbon_card(u, name, ns)
        top = bar_top(u, ns) or H - 190
        ry = top + 140
        if n and n['x'] >= 0 and n['x'] + n['w'] <= W:
            u.tap(n['x'] + n['w'] / 2, n['y'] + n['h'] / 2)
            u.sleep(0.8)
            if name == 'Купить ещё' or u.find(['Теперь выбери место', 'Теперь выберите место']):
                return True
            continue
        u.page.mouse.move(W / 2, ry)
        if n:
            u.page.mouse.wheel(n['x'] - W / 2 + n['w'] / 2, 0)
        elif i < 12 and not ribbon_card(u, 'Купить ещё', ns):
            u.page.mouse.wheel(300, 0)
        else:
            ribbon_home(u)
        u.sleep(0.5)
    return False


def ribbon_names(u):
    """Все карточки ленты (листает от начала до конца)."""
    W, H = u.viewport
    ns = u.nodes()
    top = bar_top(u, ns) or H - 190
    u.page.mouse.move(W / 2, top + 140)
    seen = []
    for _ in range(25):
        ns = u.nodes()
        for n in ns:
            if n['role'] == 'button' and n['y'] > top + 40 and n['label'] and n['label'] not in seen \
                    and n['label'] not in ('Готово',):
                seen.append(n['label'])
        if 'Купить ещё' in seen:
            break
        u.page.mouse.wheel(300, 0)
        u.sleep(0.45)
    ribbon_home(u)
    return seen


def ribbon_home(u):
    """Пролистать ленту к началу, не заходя за левый край (жест «назад» браузера)."""
    W, H = u.viewport
    for _ in range(15):
        ns = u.nodes()
        top = bar_top(u, ns) or H - 190
        cards = [n for n in ns if n['role'] == 'button' and n['y'] > top + 40 and n['label'] != 'Готово']
        if not cards or min(c['x'] for c in cards) >= 8:
            return
        lo = min(c['x'] for c in cards)
        u.page.mouse.move(W / 2, top + 140)
        u.page.mouse.wheel(max(lo - 4, -300), 0)
        u.sleep(0.45)


def lift_check(u, picked, tag):
    """Выбрана вещь: все подсвеченные места (пустые и занятые-заменяемые) над лентой?"""
    ns = u.nodes()
    top = bar_top(u, ns)
    rows = []
    for n in room_buttons(u, ns):
        cy = n['y'] + n['h'] / 2
        rows.append({'label': n['label'] or classify_empty(n), 'cy': round(cy), 'y': n['y'], 'h': n['h'],
                     'above_bar': (top is not None and cy + 28 <= top + 0.5), 'bottom_cut': n['y'] + n['h'] > (top or 9e9)})
    jlog(step='lift', picked=picked, tag=tag, vp=u.vp_name, bar_top=top, slots=rows)
    return rows


# ------------------------------------------------------------------ фазы
def phase_newroom(vps=VPS):
    res = {}
    for vp in vps:
        u = ux.open(vp)
        try:
            u.start_guest('Тедди')
            uid = u.user_id()
            u.wait_settle(1.0, timeout=10)
            u.shot(p('newroom', '%s_1_main.jpg' % vp), zones=True)
            u.dump(p('newroom', '%s_1_main.txt' % vp))
            u.open_furnish()
            u.sleep(1.0)
            u.shot(p('newroom', '%s_2_furnish.jpg' % vp))
            u.dump(p('newroom', '%s_2_furnish.txt' % vp))
            names = ribbon_names(u)
            for tab, key in (('Стены', 'walls'), ('Пол', 'floor')):
                u.tap_label(tab, exact=True, role='button', settle=0.8)
                u.shot(p('newroom', '%s_3_%s.jpg' % (vp, key)))
            u.tap_label('Интерьер', exact=True, role='button', settle=0.8)
            # пустое место вне обустройства: «Свободное место»
            u.tap_label('Готово', exact=True, role='button', settle=1.0)
            u.ensure_main()
            res[vp] = {'user_id': uid, 'ribbon': names, 'pressed': u.pressed, 'coins': [n['label'] for n in u.nodes() if re.fullmatch(r'\d{3,5}', n['label'] or '')][:2]}
            jlog(step='newroom', vp=vp, **res[vp])
        except Exception as e:
            jlog(step='newroom', vp=vp, error=repr(e), tb=traceback.format_exc()[-800:])
            u.shot(p('newroom', '%s_err.jpg' % vp))
        finally:
            u.close()
    return res


def sheet_top(u):
    """Верх панели магазина: по ручке/шапке (подпись «Магазин»/«Мебель»/… с кошельком)."""
    best = None
    for n in u.nodes():
        if n['label'] and re.search(r'(Магазин|Мебель|Декор|Игрушки)\n\d+', n['label']):
            best = n if best is None or n['y'] < best['y'] else best
    if best is None:
        n = u.find('Назад', exact=True, role='button') or u.find('Закрыть', exact=True, role='button')
        return (n['y'] - 25) if n else None
    return best['y'] - 19


def header_y(u):
    """Точка, за которую тянуть панель: строка заголовка (ниже ручки)."""
    t = sheet_top(u)
    return None if t is None else t + 19 + 14


def shop_frac(u):
    t = sheet_top(u)
    H = u.viewport[1]
    return None if t is None else round((H - t) / H, 3)


def buy_card(u, name, confirm=True, shot=None):
    """Нажать карточку вещи в витрине (листая) и подтвердить «Купить»."""
    W, H = u.viewport
    for i in range(26):
        ns = u.nodes()
        top = (sheet_top(u) or 0) + 150
        cand = [n for n in ns if n['label'] and n['label'].split('\n')[0] == name and n['h'] > 60
                and n['y'] + n['h'] * 0.25 > top and n['y'] + n['h'] * 0.55 < H - 4]
        if cand:
            n = cand[0]
            if 'Куплено' in n['label']:
                return 'owned'
            ty = min(max(n['y'] + n['h'] * 0.45, top + 20), H - 20)
            u.tap(n['x'] + n['w'] / 2, ty)
            u.sleep(1.0)
            if shot:
                u.shot(shot)
            if not confirm:
                return 'dialog'
            ok = u.try_tap('Купить', exact=True, role='button', timeout=4)
            u.sleep(1.4)
            return 'bought' if ok else 'nodialog'
        u.page.mouse.move(W / 2, H * 0.8)
        u.page.mouse.wheel(0, 150 if i < 22 else -3000)
        u.sleep(0.5)
    return 'notfound'


def open_shop_tab(u, tab):
    if not (u.find('Назад', exact=True, role='button') and u.find(tab, exact=True, role='button')):
        if not u.find(re.compile(r'^Магазин\n\d+')):
            u.ensure_main()
            u.open_shop()
            u.sleep(0.8)
        n = u.find(re.compile(r'^%s\n' % tab))
        u.tap_node(n)
        u.sleep(1.2)
    else:
        u.tap_label(tab, exact=True, role='button', settle=1.0)


def phase_shop(u):
    d = 'shop'
    u.ensure_main()
    u.open_shop()
    u.sleep(1.0)
    u.shot(p(d, '01_categories.jpg'), zones=True)
    u.dump(p(d, '01_categories.txt'))
    f_cat = shop_frac(u)
    # тап мимо панели не закрывает
    u.tap(u.viewport[0] / 2, u.viewport[1] * 0.15)
    u.sleep(1.0)
    still = bool(u.find(re.compile(r'^Магазин\n\d+')))
    u.shot(p(d, '02_tap_outside.jpg'))
    n = u.find(re.compile(r'^Мебель\n'))
    u.tap_node(n)
    u.sleep(1.4)
    u.shot(p(d, '03_furniture_half.jpg'), zones=True)
    u.dump(p(d, '03_furniture_half.txt'))
    f_half = shop_frac(u)
    # вверх за шапку — до 0,9
    t = header_y(u) or u.viewport[1] * 0.55
    u.swipe(u.viewport[0] * 0.3, t, u.viewport[0] * 0.3, u.viewport[1] * 0.05, ms=600)
    u.sleep(1.2)
    u.shot(p(d, '04_furniture_full.jpg'))
    f_full = shop_frac(u)
    # обратно до половины
    t = header_y(u) or 100
    u.swipe(u.viewport[0] * 0.3, t, u.viewport[0] * 0.3, u.viewport[1] * 0.55, ms=600)
    u.sleep(1.2)
    f_back_half = shop_frac(u)
    # покупка: Комод
    r = buy_card(u, 'Комод', shot=p(d, '05_confirm.jpg'))
    u.sleep(0.3)
    u.shot(p(d, '06_after_buy.jpg'))
    u.dump(p(d, '06_after_buy.txt'))
    in_cat = bool(u.find('Назад', exact=True, role='button'))
    f_after = shop_frac(u)
    # «Назад» — к списку категорий
    u.tap_label('Назад', exact=True, role='button', settle=1.0)
    u.sleep(0.6)
    u.shot(p(d, '07_back_to_categories.jpg'))
    back_ok = bool(u.find(re.compile(r'^Магазин\n\d+'))) and bool(u.find(re.compile(r'^Мебель\n')))
    # свайп вниз за шапку закрывает
    t = header_y(u) or u.viewport[1] * 0.7
    u.swipe(u.viewport[0] * 0.3, t, u.viewport[0] * 0.3, u.viewport[1] - 5, ms=350)
    u.sleep(1.5)
    u.shot(p(d, '08_swipe_closed.jpg'))
    swipe_closed = u.is_main() and not u.find(re.compile(r'^Магазин\n\d+'))
    # крестик
    u.open_shop()
    u.sleep(0.8)
    u.tap_label('Закрыть', exact=True, role='button', settle=1.0)
    u.sleep(0.8)
    cross_closed = not u.find(re.compile(r'^Магазин\n\d+'))
    u.shot(p(d, '09_cross_closed.jpg'), zones=True)
    # Escape (системное «назад») из категории — к списку
    u.open_shop()
    u.tap_node(u.find(re.compile(r'^Декор\n')))
    u.sleep(1.2)
    u.shot(p(d, '10_decor.jpg'))
    u.page.keyboard.press('Escape')
    u.sleep(1.2)
    esc_up = bool(u.find(re.compile(r'^Магазин\n\d+'))) and bool(u.find(re.compile(r'^Декор\n')))
    u.shot(p(d, '11_escape.jpg'))
    jlog(step='shop', vp=u.vp_name, frac_categories=f_cat, frac_half=f_half, frac_full=f_full,
         frac_back_half=f_back_half, tap_outside_keeps=still, buy=r, after_buy_in_category=in_cat,
         frac_after_buy=f_after, back_to_categories=back_ok, swipe_closed=swipe_closed,
         cross_closed=cross_closed, escape_goes_up=esc_up)
    u.ensure_main()


WANT_TABS = {'Мебель': ['Кресло', 'Кресло мятное', 'Кресло-пуф', 'Кресло-цветок', 'Кресло с ушками',
                        'Подвесное кресло', 'Комод', 'Стол', 'Корзина со звездой', 'Книжная полка',
                        'Полка-домик', 'Полка-месяц'],
             'Декор': ['Ковёр-облако', 'Ковёр с сердцем', 'Картина мишка', 'Картина с сердцем',
                       'Плющ на подставке', 'Цветок в кашпо-мишке', 'Ромашки в банке', 'Орхидея',
                       'Эвкалипт в вазе', 'Подушка звезда'],
             'Игрушки': ['Мишка', 'Мишка кремовый', 'Зайчик', 'Зайчик розовый', 'Пирамидка',
                         'Кукольный домик', 'Домик из фетра']}


def phase_buyall(u):
    res = {}
    for tab, names in WANT_TABS.items():
        open_shop_tab(u, tab)
        u.sleep(0.6)
        for nm in names:
            if nm in res and res[nm] in ('bought', 'owned'):
                continue
            r = buy_card(u, nm)
            res[nm] = r
            if r == 'bought':
                u.shot(p('buy', 'buy_%s.jpg' % re.sub(r'\W+', '_', BY_NAME.get(nm, nm))))
        u.page.mouse.wheel(0, -4000)
    # вещи, не найденные во «своей» вкладке, — во всех вкладках
    for nm in [k for k, v in res.items() if v == 'notfound']:
        for tab in WANT_TABS:
            open_shop_tab(u, tab)
            r = buy_card(u, nm)
            if r != 'notfound':
                res[nm] = r
                break
    u.ensure_main()
    jlog(step='buyall', result=res)
    u.save_state(STATE)
    return res


def schedule():
    left = {s: list(PAIRS[s]) for s in SLOT_ORDER}
    cfgs = []
    while any(left.values()):
        cfg, used = {}, set()
        for s in SLOT_ORDER:
            pick = next((i for i in left[s] if i not in used), None)
            if pick:
                cfg[s] = pick
                used.add(pick)
                left[s].remove(pick)
        cfgs.append(cfg)
    return cfgs


class Room:
    """Модель комнаты в обустройстве: что в каком месте стоит."""

    def __init__(self, u):
        self.u = u
        self.cur = {s: None for s in SLOT_ORDER}

    def clear_all(self):
        """Убрать всё (тап по вещи без вещи в руках) — по подписям кнопок вещей."""
        u = self.u
        for _ in range(30):
            items = [n for n in room_buttons(u) if n['label']]
            if not items:
                break
            n = items[0]
            iid = BY_NAME[n['label']]
            sid = next((s for s in SLOT_ORDER if (s, iid) in ITEM and _fits_layer(n, s, iid, u)), None)
            x, y = item_tap_point(n, sid, iid) if sid else (n['x'] + n['w'] / 2, n['y'] + n['h'] / 2)
            u.tap(x, y)
            u.sleep(0.9)
        self.cur = {s: None for s in SLOT_ORDER}

    def where(self, iid):
        return next((s for s, v in self.cur.items() if v == iid), None)

    def node_of(self, iid, ns=None):
        """Вещь в комнате (не карточка ленты с той же подписью)."""
        ns = ns if ns is not None else self.u.nodes()
        for n in room_buttons(self.u, ns):
            if n['label'] == NAMES[iid]:
                return n
        return None

    def remove(self, sid):
        iid = self.cur[sid]
        n = self.node_of(iid)
        if n:
            self.u.tap(*item_tap_point(n, sid, iid))
            self.u.sleep(0.9)
        self.cur[sid] = None

    def place(self, sid, iid, tag=''):
        u = self.u
        if self.cur[sid] == iid:
            return True
        s2 = self.where(iid)
        if s2:
            self.remove(s2)
        if not ribbon_tap(u, NAMES[iid]):
            jlog(step='place', error='нет в ленте', item=iid, slot=sid)
            return False
        lift_check(u, iid, tag)
        ns = u.nodes()
        target = None
        if self.cur[sid]:
            n = self.node_of(self.cur[sid], ns)
            if n:
                target = item_tap_point(n, sid, self.cur[sid])
        else:
            for n in room_buttons(u, ns):
                if not n['label'] and classify_empty(n) == sid:
                    target = (n['x'] + n['w'] / 2, n['y'] + n['h'] / 2)
                    break
        if target is None:
            jlog(step='place', error='место не найдено', item=iid, slot=sid,
                 buttons=[(n['label'], n['x'], n['y'], n['w'], n['h']) for n in room_buttons(u, ns)])
            u.shot(p('matrix', 'err_%s_%s.jpg' % (sid, iid)))
            ribbon_tap(u, NAMES[iid])   # снять выбор
            return False
        u.tap(*target)
        u.sleep(1.0)
        ok = bool(self.node_of(iid))
        if ok:
            old = self.cur[sid]
            self.cur[sid] = iid
        else:
            jlog(step='place', error='не встала', item=iid, slot=sid)
            u.shot(p('matrix', 'err_place_%s_%s.jpg' % (sid, iid)))
        return ok


def _fits_layer(n, sid, iid, u):
    """Совпадает ли прямоугольник узла с слоем пары (по пропорции)."""
    u0, v0, u1, v1 = ITEM[(sid, iid)]['layer_rect_px']
    r = (u1 - u0) / max(1, (v1 - v0))
    return abs(n['w'] / max(1, n['h']) - r) < 0.04 * max(1, r)


def scene_numbers(u):
    """Масштаб кадра комнаты по узлу ковра и рост мишки на экране."""
    c = u.bear_canvas()
    return {'vp': u.vp_name, 'bear_canvas': c}


def shots_all_vps(u, name, title=None, zones=True):
    res = {}
    for vp in VPS:
        resize(u, vp)
        path = p('matrix', vp, name + '.jpg')
        u.shot(path, zones=zones, title=title)
        ns = u.nodes()
        res[vp] = {'path': path, 'items': [(n['label'], n['x'], n['y'], n['w'], n['h'])
                                           for n in ns if n['role'] == 'button' and n['label'] in BY_NAME],
                   'bear': u.bear_canvas(),
                   'zones': [z[:5] for z in u.zones(ns)]}
    resize(u, 'large')
    return res


# Добор после первых трёх конфигураций schedule(): крупные вещи и стена — в
# реальном приложении; мелочь в углу и у задней стены — расчётом
# (playroom_geometry.py) и конфигурациями 1–3.
EXTRA_CFGS = [
    {'floor_left': 'armchair_bean', 'floor_right': 'dollhouse', 'corner_right': 'pillow_star', 'toy_left': 'cubes',
     'toy_right': 'pyramid', 'wall_shelf': 'shelf_house', 'wall_pic_left': 'pic_heart', 'wall_pic_right': 'pic_bear',
     'rug': 'rug_cloud'},
    {'floor_left': 'armchair_flower', 'floor_right': 'house_felt', 'corner_right': 'plant_ivy', 'toy_left': 'pyramid',
     'toy_right': 'cubes', 'wall_shelf': 'shelf_moon', 'wall_pic_left': 'pic_bear', 'wall_pic_right': 'pic_heart'},
    {'floor_left': 'armchair_wing', 'floor_right': 'flowers_daisy', 'corner_right': 'plant_bear', 'toy_left': 'bunny_pink',
     'toy_right': 'bunny'},
    {'floor_left': 'swing', 'floor_right': 'flowers_orchid', 'corner_right': 'flowers_euc', 'toy_left': 'teddy_cream',
     'toy_right': 'teddy'},
]


def phase_matrix2(u):
    return phase_matrix(u, EXTRA_CFGS, start=4)


def phase_matrix(u, cfgs=None, start=1):
    cfgs = cfgs or schedule()
    jlog(step='schedule', n=len(cfgs), cfgs=cfgs)
    room = Room(u)
    u.ensure_main()
    u.open_furnish()
    u.sleep(1.0)
    room.clear_all()
    u.shot(p('matrix', 'large_empty_furnish.jpg'))
    for k, cfg in enumerate(cfgs, start):
        t0 = time.time()
        if k > start:
            u.ensure_main()
            u.open_furnish()
            u.sleep(0.8)
        # сначала убрать то, что не нужно или нужно в другом месте
        for s in SLOT_ORDER:
            c = room.cur[s]
            if c and cfg.get(s) != c and c in cfg.values():
                room.remove(s)
        placed = {}
        for s in SLOT_ORDER:
            if s in cfg:
                placed[s] = room.place(s, cfg[s], tag='cfg%02d' % k)
        u.shot(p('matrix', 'large_cfg%02d_furnish.jpg' % k))
        u.tap_label('Готово', exact=True, role='button', settle=1.0)
        u.sleep(1.2)
        info = shots_all_vps(u, 'cfg%02d' % k, title='cfg%02d: ' % k + ', '.join('%s=%s' % (s, room.cur[s]) for s in SLOT_ORDER if room.cur[s]))
        jlog(step='cfg', k=k, cfg=cfg, placed=placed, cur=dict(room.cur), sec=round(time.time() - t0), shots=info)
    u.save_state(STATE)
    return room


SHOWCASE = {'floor_left': 'armchair_sage', 'floor_right': 'dresser', 'corner_right': 'plant',
            'rug': 'rug_heart', 'toy_left': 'teddy', 'toy_right': 'cubes', 'wall_shelf': 'shelf',
            'wall_pic_left': 'pic_bear', 'wall_pic_right': 'pic_heart'}


def phase_showcase(u):
    """Обставить всю комнату одним набором (для снимков мишки рядом с мебелью)."""
    u.ensure_main()
    u.open_furnish()
    u.sleep(1.0)
    room = Room(u)
    room.clear_all()
    for s in SLOT_ORDER:
        room.place(s, SHOWCASE[s], tag='showcase')
    u.tap_label('Готово', exact=True, role='button', settle=1.0)
    u.sleep(1.2)
    jlog(step='showcase', cur=dict(room.cur))


def phase_hit(u):
    """Тап по тени и прозрачному углу слоя кресла и ковра вне обустройства — вещь не должна откликаться."""
    res = []
    u.ensure_main()
    ns = u.nodes()
    for n in ns:
        if n['role'] != 'button' or n['label'] not in BY_NAME:
            continue
        iid = BY_NAME[n['label']]
        sid = next((s for s in SLOT_ORDER if (s, iid) in ITEM and _fits_layer(n, s, iid, u)), None)
        if not sid:
            continue
        it = ITEM[(sid, iid)]
        u0, v0, u1, v1 = it['layer_rect_px']
        a0, b0, a1, b1 = it['item_bbox_px']
        sx, sy = n['w'] / (u1 - u0), n['h'] / (v1 - v0)
        pts = {'угол_слоя': (n['x'] + 3, n['y'] + 3)}
        # тень: ниже/правее самой вещи, внутри слоя
        if v1 - b1 > 20:
            pts['тень_снизу'] = (n['x'] + ((a0 + a1) / 2 - u0) * sx, n['y'] + (b1 + (v1 - b1) * 0.5 - v0) * sy)
        for k, (x, y) in pts.items():
            if not (0 < x < u.viewport[0] and 0 < y < u.viewport[1]):
                continue
            before = set(u.labels())
            u.tap(x, y)
            u.sleep(1.2)
            after = set(u.labels())
            new = sorted(after - before)[:8]
            path = p('hit', '%s_%s_%s.jpg' % (sid, iid, k))
            u.shot(path)
            res.append({'slot': sid, 'item': iid, 'where': k, 'x': round(x), 'y': round(y), 'new_labels': new, 'path': path})
            u.ensure_main()
    jlog(step='hit', res=res)
    return res


def phase_stages(u):
    res = {}
    u.ensure_main()
    combos = [('boy', 'child'), ('boy', 'newborn'), ('boy', 'baby'), ('girl', 'child')]
    for hero, stage in combos:
        try:
            u.set_hero_via_tile(hero)
            if hero == 'boy':
                u.set_stage_via_tile(stage)
            u.sleep(2.0)
            res['%s_%s' % (hero, stage)] = shots_all_vps(u, 'stage_%s_%s' % (hero, stage),
                                                        title='%s / %s' % (hero, stage))
        except Exception as e:
            res['%s_%s' % (hero, stage)] = {'error': repr(e)}
    jlog(step='stages', res=res)
    return res


def phase_reload(u):
    """Расстановка сохраняется после перезапуска: вещи в комнате до и после."""
    u.ensure_main()
    before = sorted(n['label'] for n in u.nodes() if n['role'] == 'button' and n['label'] in BY_NAME)
    u.shot(p('reload', 'before.jpg'))
    u.save_state(STATE)
    u2 = ux.open(u.vp_name, fresh=False, state=STATE)
    try:
        u2.wait_settle(2.0, timeout=30)
        u2.ensure_main()
        u2.sleep(3.0)
        after = sorted(n['label'] for n in u2.nodes() if n['role'] == 'button' and n['label'] in BY_NAME)
        u2.shot(p('reload', 'after.jpg'))
        u2.open_furnish()
        u2.sleep(1.0)
        ribbon = ribbon_names(u2)
        u2.shot(p('reload', 'after_furnish.jpg'))
    finally:
        u2.close()
    jlog(step='reload', before=before, after=after, ribbon_after=ribbon, user_id=u.user_id())


def phase_tapnear(u):
    """Вне обустройства: тап по мебели рядом с мишкой (комод, растение, кресло) и по
    картине. Вещь должна открыть своё окно («Убрать из комнаты»), а не реакцию мишки."""
    from PIL import Image, ImageDraw
    u.ensure_main()
    u.sleep(4)
    W, H = u.viewport
    sc = H / 1672.0
    ox = (W - 941 * sc) / 2
    res = []
    tests = [('комод_справа', (795, 840)), ('растение_в_углу', (772, 860)),
             ('кресло_слева_подлокотник', (110, 930)), ('комод_у_банта', (700, 700)),
             ('картина_мишка', (390, 414)), ('пустая_стена_над_комодом', (700, 560))]
    for name, (uu, vv) in tests:
        x, y = ox + uu * sc, vv * sc
        u.sleep(4.5)   # пузырь прошлой реплики успевает растаять
        before = set(u.labels())
        u.tap(x, y)
        u.sleep(1.0)
        labs = u.labels()
        path = p('hit', 't3_%s_%s.jpg' % (u.vp_name, name))
        u.shot(path)
        im = Image.open(path).convert('RGB')
        ImageDraw.Draw(im).ellipse((x - 9, y - 9, x + 9, y + 9), outline=(255, 0, 0), width=3)
        im.save(path, quality=85)
        res.append({'test': name, 'x': round(x), 'y': round(y),
                    'item_window': any('Убрать из комнаты' in l for l in labs),
                    'new': sorted(set(labs) - before)[:6], 'path': path})
        u.ensure_main()
    jlog(step='tapnear', vp=u.vp_name, res=res)


def phase_shopclose(u):
    """Крестик на списке категорий и в категории, тап по комнате над панелью,
    «Купить ещё» в ленте обустройства (куда ведёт)."""
    d = 'shop'
    res = {}
    u.ensure_main()
    u.open_shop()
    u.sleep(1)
    g = u.find(re.compile(r'^Магазин\n\d+'))
    u.tap(g['x'] + g['w'] - 36, g['y'] + 16)   # крестик слит с шапкой в дереве доступности
    u.sleep(1.2)
    res['cross_closed_categories'] = not u.find(re.compile(r'^Магазин\n\d+'))
    u.shot(p(d, '09_cross_closed_%s.jpg' % u.vp_name), zones=True)
    u.ensure_main()
    u.open_shop()
    u.sleep(0.8)
    u.tap_node(u.find(re.compile(r'^Декор\n')))
    u.sleep(1.3)
    u.tap(u.viewport[0] / 2, u.viewport[1] * 0.18)
    u.sleep(1.0)
    res['tap_room_keeps_open'] = bool(u.find('Назад', exact=True, role='button'))
    u.tap_label('Закрыть', exact=True, role='button', settle=1.0)
    u.sleep(0.8)
    res['cross_closed_category'] = u.is_main()
    u.ensure_main()
    u.open_furnish()
    u.sleep(1)
    ribbon_tap(u, 'Купить ещё')
    u.sleep(1.5)
    u.shot(p(d, '12_buy_more_%s.jpg' % u.vp_name))
    res['buy_more_opens'] = 'категории' if u.find(re.compile(r'^Мебель\n\d+ вещ')) else 'раздел'
    res['furnish_still_open'] = bool(bar_top(u))
    jlog(step='shopclose', vp=u.vp_name, **res)
    try:
        g = u.find(re.compile(r'^Магазин\n\d+'))
        if g:
            u.tap(g['x'] + g['w'] - 36, g['y'] + 16)
            u.sleep(1.0)
    except Exception:
        pass


def phase_liftcheck(u):
    """Обставить: где места каждой стартовой вещи относительно ленты (furnishLift)."""
    u.ensure_main()
    u.open_furnish()
    u.sleep(1)
    lift_check(u, None, 'nothing_picked')
    u.shot(p('lift', '%s_0_nothing.jpg' % u.vp_name))
    for nm in ['Корзина', 'Ковёр', 'Растение', 'Кубики']:
        if not ribbon_tap(u, nm):
            continue
        u.sleep(0.8)
        lift_check(u, nm, 'starter')
        u.shot(p('lift', '%s_%s.jpg' % (u.vp_name, BY_NAME[nm])))
        ribbon_tap(u, nm)   # снять выбор
        u.sleep(0.6)
    u.tap_label('Готово', exact=True, role='button', settle=1.0)


def phase_lift(u_vp='large'):
    """Покадровая съёмка: выбор «Ковра» поднимает комнату над лентой."""
    u = ux.open(u_vp, fresh=False, state=STATE, manual_clock=True) if os.path.exists(STATE) else None
    if u is None:
        return
    try:
        u.enter_after_state = True
        u.wait_settle(1.5, timeout=25)
        u.ensure_main()
        u.open_furnish()
        u.sleep(1.0)
        Room(u).clear_all()
        meta = u.record(0.8, fps=30, out_dir=p('lift', 'frames'), pre=0.1,
                        action=lambda: ribbon_tap(u, 'Ковёр'))
        ux.contact_sheet(p('lift', 'frames'), p('lift', 'lift_rug_sheet.jpg'), cols=6, cell_w=160,
                         title='Выбор «Ковра»: подъём комнаты, кадры через 1/30 с')
        jlog(step='lift_record', meta=str(meta)[:300])
    finally:
        u.close()


def main(argv):
    phases = argv or ['newroom', 'shop', 'shopclose', 'liftcheck', 'buyall', 'matrix', 'matrix2', 'showcase',
                      'hit', 'tapnear', 'stages', 'reload']
    if 'newroom' in phases:
        phase_newroom()
    big = [x for x in phases if x in ('shop', 'buyall', 'matrix', 'matrix2', 'showcase', 'hit', 'stages', 'reload',
                                      'tapnear', 'shopclose', 'liftcheck')]
    if big:
        if os.path.exists(STATE) and 'shop' not in big:
            u = ux.open(MAIN_VP, fresh=False, state=STATE)
            u.wait_settle(1.5, timeout=25)
        else:
            u = ux.open(MAIN_VP)
            u.start_guest('Тедди')
            u.save_state(STATE)
            jlog(step='account', user_id=u.user_id())
        try:
            for ph in big:
                t0 = time.time()
                try:
                    {'shop': phase_shop, 'buyall': phase_buyall, 'matrix': phase_matrix,
                     'hit': phase_hit, 'stages': phase_stages, 'reload': phase_reload,
                     'showcase': phase_showcase, 'matrix2': phase_matrix2, 'tapnear': phase_tapnear,
                     'shopclose': phase_shopclose, 'liftcheck': phase_liftcheck}[ph](u)
                except Exception as e:
                    jlog(step=ph, error=repr(e), tb=traceback.format_exc()[-1500:])
                    try:
                        u.shot(p('err_%s.jpg' % ph))
                    except Exception:
                        pass
                jlog(step='phase_done', phase=ph, sec=round(time.time() - t0))
        finally:
            try:
                u.save_state(STATE)
            except Exception:
                pass
            u.close()
    if 'lift' in phases:
        phase_lift()


if __name__ == '__main__':
    main(sys.argv[1:])
