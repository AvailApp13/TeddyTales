"""Область «Кухня, ванная, спальня»: мишка за столом, готовые блюда, готовка
пяти рецептов, бутылочка новорождённого; купание (шторка, пена, щётка,
«ура»), подгузник, малыш на коврике; «Уложить спать», сон и облако сна,
будильник «проснёмся вместе», «Разбудить», колыбель новорождённого.
Только смотрит и нажимает как игрок — код, сборку и сервер не меняет.

    UX_TESTER=rooms python3 tool/ux_test/scenarios/rooms.py small                 # всё (≈15–20 мин)
    UX_TESTER=rooms python3 tool/ux_test/scenarios/rooms.py large --parts rooms,girl
    UX_TESTER=rooms python3 tool/ux_test/scenarios/rooms.py tablet --parts rooms,lang

Части (--parts, через запятую):
  rooms   — три комнаты на каждой стадии мальчика (новорождённый / малыш /
            ребёнок): снимок с рамками зон, кнопки комнаты, холст мишки;
  bottle  — бутылочка новорождённого на кухне (раскадровка);
  diaper  — подгузник новорождённого в ванной (раскадровка);
  wash    — купание «ребёнка» и новорождённого (раскадровка), малыш стадии 2;
  sleep   — «Уложить спать» → сон, облако сна, будильник, «Разбудить»
            (ребёнок и колыбель новорождённого, раскадровки);
  dishes  — все готовые блюда по очереди (первое — раскадровкой);
  cook    — пять рецептов: одна ошибка и правильный порядок, итог раскадровкой;
  girl    — девочка: три комнаты, купание, сон;
  lang    — кнопки комнат по-английски и по-китайски (обрезка, квадраты).
  cradle  — только колыбель новорождённого (часть sleep без «ребёнка»);
  girlbtn — девочка стадии 1: «Бутылочка», «Подгузник», «Искупаться» (что отвечают);
По умолчанию: small — все части, large/tablet — rooms,girl,girlbtn,lang.

Кадры — <UX_OUT>/rooms/<экран>/, измерения — results_<экран>.json.
Каждый запуск создаёт одного гостя (журнал accounts.jsonl).
Плитки «Мальчик/Девочка» и «Ребёнок → Новорождённый → Малыш» — только
инструменты, чтобы попасть к нужному герою и стадии (сама лента не предмет теста).
"""
import json
import os
import re
import sys
import time

os.environ.setdefault('UX_TESTER', 'rooms')
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import ux  # noqa: E402

AREA = 'rooms'
RES = {}
VP = 'small'
RUN_TAG = os.environ.get('ROOMS_TAG', '')  # несколько запусков одного экрана параллельно

# Рецепты в правильном порядке (lib/game/food.dart) и «не тот» продукт.
RECIPES = {
    'Печенье': (['Масло', 'Сахар', 'Яйцо', 'Мука', 'Шоколад'], 'Хлеб'),
    'Сэндвич': (['Хлеб', 'Сыр', 'Ветчина', 'Салатный лист', 'Помидор'], 'Мука'),
    'Фруктовый салат': (['Яблоко', 'Банан', 'Клубника', 'Виноград', 'Голубика'], 'Сыр'),
    'Курица с овощами': (['Курица', 'Брокколи', 'Картофель', 'Соус'], 'Сахар'),
    'Паста с грибами': (['Паста', 'Грибы', 'Сметана', 'Перемешать'], 'Яблоко'),
}
ROOM_BUTTONS = {
    'kitchen': ['Бутылочка', 'Готовые блюда', 'Приготовить'],
    'bath': ['Искупаться', 'Подгузник', 'В туалет'],
    'bedroom': ['Уложить спать', 'Разбудить', 'Давай проснёмся вместе'],
}
ROOM_BUTTONS_ALL = ['Бутылочка', 'Готовые блюда', 'Приготовить', 'Искупаться', 'Подгузник',
                    'В туалет', 'Уложить спать', 'Разбудить', 'Давай проснёмся вместе',
                    'Bottle', 'Ready meals', 'Cook', 'Take a bath', 'Bath', 'Diaper', 'Potty',
                    'Toilet', 'Put to bed', 'Wake up', "Let's wake up together"]


def P(*parts):
    return ux.out(AREA, VP, *parts)


def note(key, val):
    RES[key] = val
    print('  %s: %s' % (key, json.dumps(val, ensure_ascii=False)[:300]), flush=True)


def save():
    with open(P('results_%s%s.json' % (VP, RUN_TAG)), 'w', encoding='utf-8') as f:
        json.dump(RES, f, ensure_ascii=False, indent=1)


def safe(name, fn, *a, **kw):
    """Часть сценария: ошибка записывается и не обрывает остальные части."""
    t0 = time.time()
    try:
        fn(*a, **kw)
        note('part_%s' % name, {'ok': True, 's': round(time.time() - t0)})
    except Exception as e:  # noqa: BLE001
        note('part_%s' % name, {'ok': False, 'error': repr(e)[:400], 's': round(time.time() - t0)})
        try:
            U.shot(P('ERR_%s.jpg' % name))
            U.dump(P('ERR_%s.txt' % name))
        except Exception:  # noqa: BLE001
            pass
        try:
            U.ensure_main()
        except Exception:  # noqa: BLE001
            pass
    save()


# ---------------------------------------------------------------- помощники
def room_nodes(u):
    return [n for n in u.nodes() if n['role'] == 'button' and
            any(n['label'].startswith(b) for b in ROOM_BUTTONS_ALL)]


def wait_rings_folded(u, timeout=6):
    """После входа в комнату ряд колец виден 3 с — ждём, пока свернётся."""
    end = time.time() + timeout
    while time.time() < end:
        if not u.find(u.T_RINGS_HIDE):
            return True
        u.sleep(0.5)
    return False


def hero_now(u):
    t = u._strip_tile(('Мальчик', 'Девочка'))
    return None if t is None else ('girl' if t['label'].startswith('Девочка') else 'boy')


def stage_now(u):
    t = u._strip_tile(u.STAGE_LOOKS)
    return None if t is None else t['label'].split('\n')[0]


def to_play(u):
    u.ensure_main()
    for attempt in range(4):
        if u._strip_tile(('Мальчик', 'Девочка')):
            if attempt:
                RES.setdefault('to_play_retries', []).append(attempt)
            return
        u.go_room('play')
        u.sleep(1.5)
    u.shot(P('ERR_to_play.jpg'))
    raise ux.UXError('не попал в игровую после 4 попыток; на экране: %s' % u.labels()[:20])


def set_look(u, hero=None, stage=None):
    to_play(u)
    if hero:
        u.set_hero_via_tile(hero)
    if stage:
        u.set_stage_via_tile(stage)
    u.sleep(1.0)


def bear_box(u):
    c = u.bear_canvas()
    if not c:
        return None
    return [round(c['x']), round(c['y']), round(c['w']), round(c['h'])]


def shoot_room(u, room, tag):
    """Снимок комнаты с рамками зон + кнопки + холст мишки + что задевает."""
    u.go_room(room)
    folded = wait_rings_folded(u)
    u.sleep(0.8)
    base = '%s_%s' % (tag, room)
    u.shot(P(base + '.jpg'))
    u.shot(P(base + '_zones.jpg'), zones=True, grid=True, title='%s %s %s' % (VP, tag, room))
    u.dump(P(base + '.txt'))
    btns = room_nodes(u)
    bb = bear_box(u)
    W, H = u.viewport
    info = {
        'buttons': [n['label'].replace('\n', ' / ') for n in btns],
        'button_boxes': [[n['x'], n['y'], n['w'], n['h']] for n in btns],
        'bear_canvas': bb,
        'rings_folded': folded,
        'bear_canvas_outside': bool(bb and (bb[0] < 0 or bb[1] < 0 or bb[0] + bb[2] > W or bb[1] + bb[3] > H)),
        'buttons_clip_edge': [n['label'] for n in btns if n['x'] < 0 or n['x'] + n['w'] > W],
    }
    try:
        u.shot(P(base + '_bear.jpg'), clip='bear')
    except Exception:  # noqa: BLE001
        pass
    note('room_%s' % base, info)
    return info


def storyboard(u, name, seconds, fps, action=None, pre=0.3, cols=6, clip=None, title=None):
    d = P(name)
    meta = u.record(seconds, fps=fps, out_dir=d, action=action, pre=pre, clip=clip)
    frames = [os.path.join(d, f['file']) for f in meta['frames']]
    labels = ['%.2f с' % (f['t_ms'] / 1000.0) for f in meta['frames']]
    ux.contact_sheet(frames, P(name + '_sheet.jpg'), cols=cols, cell_w=180, labels=labels,
                     title=title or ('%s · %s' % (VP, name)))
    note('sb_%s' % name, {'frames': len(frames), 'real_s': meta.get('real_seconds'),
                          'sheet': P(name + '_sheet.jpg')})
    return meta


def tap_xy_of(u, label, exact=False):
    n = u.find(label, exact=exact, role='button')
    if not n:
        raise ux.UXError('нет кнопки «%s»; на экране: %s' % (label, u.labels()[:25]))
    return (n['x'] + n['w'] / 2, n['y'] + n['h'] / 2)


def texts(u):
    return [n['label'].replace('\n', ' / ') for n in u.nodes() if n['role'] == 'text' and n['label']]


def coins(u):
    for n in u.nodes():
        if n['role'] == 'text' and re.fullmatch(r'\d+', n['label'].strip()) and n['y'] < 60 and n['x'] < 120:
            return int(n['label'])
    return None


def center_plate(u):
    """Блюдо перед мишкой: квадратная картинка ближе всех к середине ширины в полосе стола."""
    W, H = u.viewport
    best = None
    for n in u.nodes():
        if n['role'] != 'img' or abs(n['w'] - n['h']) > 6 or n['w'] < 40 or n['w'] > W * 0.5:
            continue
        cx = n['x'] + n['w'] / 2
        if abs(cx - W / 2) > W * 0.12:
            continue
        if best is None or n['w'] > best['w']:
            best = n
    return best


def side_plate(u, right=True):
    W, H = u.viewport
    c = center_plate(u)
    cand = []
    for n in u.nodes():
        if n['role'] != 'img' or abs(n['w'] - n['h']) > 6 or n['w'] < 30 or n['w'] > W * 0.4:
            continue
        cx = n['x'] + n['w'] / 2
        if c and abs(n['y'] - c['y']) > c['h'] * 1.2:
            continue
        if (right and cx > W * 0.62) or (not right and cx < W * 0.38):
            cand.append(n)
    return cand[0] if cand else None


def board_title(u):
    """Надпись табло на скатерти: «Паста  с томатным соусом» / «Сэндвич  5 шагов»."""
    c = center_plate(u)
    for n in u.nodes():
        if n['role'] == 'text' and c and c['y'] + c['h'] - 5 < n['y'] < c['y'] + c['h'] + 60 and n['w'] > 40:
            return n['label'].replace('\n', ' ')
    return None


def toasts(u):
    """Плашки сверху (уведомления) — текст в верхней четверти, не шапка."""
    W, H = u.viewport
    skip = re.compile(r'^\d+$|дней|дня|день|Новорождённый|Малыш|Ребёнок|Игра|Еда|Гигиена|Сон')
    return [n['label'] for n in u.nodes() if n['role'] == 'text' and n['y'] < H * 0.3 and not skip.search(n['label'])]


# ---------------------------------------------------------------- части
def part_rooms(u):
    """Три комнаты на каждой стадии мальчика + игровая для сравнения."""
    for stage in ('newborn', 'baby', 'child'):
        set_look(u, 'boy', stage)
        u.shot(P('boy_%s_play.jpg' % stage), zones=True)
        for room in ('kitchen', 'bath', 'bedroom'):
            shoot_room(u, room, 'boy_%s' % stage)


def part_bottle(u):
    set_look(u, 'boy', 'newborn')
    u.go_room('kitchen')
    wait_rings_folded(u)
    x, y = tap_xy_of(u, 'Бутылочка')
    c0 = coins(u)
    storyboard(u, 'bottle_newborn', 8.0, 5, action=lambda: u.tap(x, y), title='%s · бутылочка новорождённого' % VP)
    u.sleep(1.0)
    note('bottle_after', {'coins_before': c0, 'coins_after': coins(u), 'toasts': toasts(u),
                          'buttons': [n['label'] for n in room_nodes(u)]})
    u.shot(P('bottle_after.jpg'))
    # второй раз подряд
    u.tap(x, y)
    u.sleep(1.5)
    u.shot(P('bottle_second.jpg'))
    note('bottle_second', {'toasts': toasts(u)})
    u.sleep(6)


def part_diaper(u):
    set_look(u, 'boy', 'newborn')
    u.go_room('bath')
    wait_rings_folded(u)
    x, y = tap_xy_of(u, 'Подгузник')
    storyboard(u, 'diaper_newborn', 9.0, 4, action=lambda: u.tap(x, y), title='%s · подгузник новорождённого' % VP)
    u.sleep(1.0)
    u.shot(P('diaper_after.jpg'))
    note('diaper_after', {'toasts': toasts(u), 'buttons': [n['label'] for n in room_nodes(u)]})
    u.sleep(4)


def part_wash(u):
    for stage in ('child', 'newborn'):
        set_look(u, 'boy', stage)
        u.go_room('bath')
        wait_rings_folded(u)
        x, y = tap_xy_of(u, 'Искупаться')
        storyboard(u, 'wash_boy_%s' % stage, 12.0, 4, action=lambda: u.tap(x, y), cols=8,
                   title='%s · купание, мальчик %s' % (VP, stage))
        u.sleep(1.5)
        u.shot(P('wash_boy_%s_after.jpg' % stage))
        note('wash_boy_%s_after' % stage, {'toasts': toasts(u), 'buttons': [n['label'] for n in room_nodes(u)]})
        # повторное нажатие сразу после купания
        try:
            u.tap(x, y)
            u.sleep(1.0)
            u.shot(P('wash_boy_%s_again.jpg' % stage))
            note('wash_boy_%s_again' % stage, {'toasts': toasts(u)})
            u.sleep(12)
        except Exception:  # noqa: BLE001
            pass
    # малыш стадии 2: «купание малыша — скоро»
    set_look(u, 'boy', 'baby')
    u.go_room('bath')
    wait_rings_folded(u)
    x, y = tap_xy_of(u, 'Искупаться')
    u.tap(x, y)
    u.sleep(0.8)
    u.shot(P('wash_boy_baby.jpg'))
    note('wash_boy_baby', {'toasts': toasts(u)})
    u.sleep(3)
    try:
        x, y = tap_xy_of(u, 'В туалет')
        u.tap(x, y)
        u.sleep(0.8)
        u.shot(P('toilet_boy_baby.jpg'))
        note('toilet_boy_baby', {'toasts': toasts(u)})
    except Exception as e:  # noqa: BLE001
        note('toilet_boy_baby', {'error': repr(e)[:200]})


def sleep_cycle(u, tag):
    u.go_room('bedroom')
    wait_rings_folded(u)
    x, y = tap_xy_of(u, 'Уложить спать')
    storyboard(u, 'sleep_%s' % tag, 7.0, 4, action=lambda: u.tap(x, y), cols=7,
               title='%s · уложить спать, %s' % (VP, tag))
    u.sleep(3.0)
    u.shot(P('sleep_%s_asleep.jpg' % tag), zones=True)
    u.dump(P('sleep_%s_asleep.txt' % tag))
    note('sleep_%s_asleep' % tag, {'buttons': [n['label'].replace('\n', ' / ') for n in room_nodes(u)],
                                   'bear_canvas': bear_box(u)})
    u.sleep(4.0)
    u.shot(P('sleep_%s_asleep_later.jpg' % tag))
    # будильник «Давай проснёмся вместе»
    n = u.find('Давай проснёмся вместе', role='button')
    if n:
        u.tap_node(n)
        u.sleep(1.2)
        u.shot(P('sleep_%s_alarm.jpg' % tag), zones=True)
        u.dump(P('sleep_%s_alarm.txt' % tag))
        if u.try_tap('Готово'):
            u.sleep(0.8)
            u.shot(P('sleep_%s_alarm_done.jpg' % tag))
            note('sleep_%s_alarm_done' % tag, {'toasts': toasts(u)})
            u.sleep(5.5)
    else:
        note('sleep_%s_alarm' % tag, {'error': 'нет кнопки «Давай проснёмся вместе»', 'labels': u.labels()[:30]})
    # уйти в другую комнату, пока спит
    u.go_room('kitchen')
    u.sleep(1.5)
    u.shot(P('sleep_%s_kitchen_while_asleep.jpg' % tag))
    note('sleep_%s_kitchen_while_asleep' % tag, {'texts': texts(u)[:20]})
    u.ensure_main()
    u.go_room('bedroom')
    wait_rings_folded(u)
    n = u.find('Разбудить', role='button')
    if n:
        x, y = n['x'] + n['w'] / 2, n['y'] + n['h'] / 2
        storyboard(u, 'wake_%s' % tag, 4.0, 5, action=lambda: u.tap(x, y), cols=7,
                   title='%s · разбудить, %s' % (VP, tag))
        u.sleep(1.0)
        u.shot(P('wake_%s_after.jpg' % tag))
        note('wake_%s_after' % tag, {'buttons': [n['label'] for n in room_nodes(u)], 'toasts': toasts(u)})
    else:
        note('wake_%s' % tag, {'error': 'нет «Разбудить»', 'labels': u.labels()[:30]})


def part_sleep(u):
    set_look(u, 'boy', 'child')
    sleep_cycle(u, 'boy_child')
    set_look(u, 'boy', 'newborn')
    sleep_cycle(u, 'boy_newborn')


def part_cradle(u):
    """Только колыбель новорождённого: уложить, сон, будильник, разбудить."""
    set_look(u, 'boy', 'newborn')
    sleep_cycle(u, 'boy_newborn')


def part_dishes(u):
    set_look(u, 'boy', 'child')
    u.go_room('kitchen')
    wait_rings_folded(u)
    u.tap_label('Готовые блюда', exact=False, role='button')
    u.sleep(2.0)
    u.shot(P('dishes_table.jpg'), zones=True, grid=True)
    u.dump(P('dishes_table.txt'))
    eaten = []
    for i in range(14):
        if not u.find('Убрать блюда со стола', role='button'):
            if not u.try_tap('Готовые блюда'):
                break
            u.sleep(2.0)
        c = center_plate(u)
        if not c:
            note('dishes_end', {'i': i, 'labels': u.labels()[:30]})
            u.shot(P('dishes_end_%02d.jpg' % i))
            break
        title = board_title(u)
        c0 = coins(u)
        x, y = c['x'] + c['w'] / 2, c['y'] + c['h'] / 2
        if i == 0:
            storyboard(u, 'dish_eat_first', 4.0, 6, action=lambda: u.tap(x, y), cols=6,
                       title='%s · готовое блюдо: %s' % (VP, title))
        else:
            u.tap(x, y)
            u.sleep(1.0)
            u.shot(P('dish_%02d_eating.jpg' % i))
        u.sleep(3.5)
        eaten.append({'dish': title, 'coins_before': c0, 'coins_after': coins(u), 'toasts': toasts(u)})
        u.shot(P('dish_%02d_after.jpg' % i))
        print('   блюдо', i, title, c0, coins(u), flush=True)
    note('dishes_eaten', eaten)
    u.shot(P('dishes_final.jpg'))
    u.dump(P('dishes_final.txt'))
    if u.find('Убрать блюда со стола', role='button'):
        u.tap_label('Убрать блюда со стола', role='button')
        u.sleep(1.5)
        u.shot(P('dishes_closed.jpg'))


def part_cook(u):
    set_look(u, 'boy', 'child')
    u.go_room('kitchen')
    wait_rings_folded(u)
    done = []
    tried = 0
    while len(done) < 5 and tried < 9:
        tried += 1
        if not u.find('Не готовить', role='button'):
            u.tap_label('Приготовить', exact=False, role='button')
            u.sleep(2.0)
        title = board_title(u) or ''
        name = next((k for k in RECIPES if title.startswith(k)), None)
        u.shot(P('cook_pick_%d.jpg' % tried))
        if name is None or name in [d['recipe'] for d in done]:
            sp = side_plate(u, right=True)
            if not sp:
                note('cook_no_side', {'title': title, 'labels': u.labels()[:30]})
                break
            u.tap(sp['x'] + sp['w'] / 2, sp['y'] + sp['h'] / 2)
            u.sleep(1.6)
            continue
        steps, wrong = RECIPES[name]
        c = center_plate(u)
        u.tap(c['x'] + c['w'] / 2, c['y'] + c['h'] / 2)
        u.sleep(1.8)
        tag = 'cook_%d' % (len(done) + 1)
        u.shot(P(tag + '_start.jpg'), zones=True)
        u.dump(P(tag + '_start.txt'))
        rec = {'recipe': name, 'board': title, 'ingredients': [n['label'] for n in u.nodes()
                                                               if n['label'].startswith('Положить')]}
        # ошибка: «не тот» продукт
        wn = u.find('Положить: %s' % wrong, exact=True)
        if wn:
            u.tap_node(wn)
            u.sleep(0.5)
            u.shot(P(tag + '_wrong.jpg'))
            rec['wrong_toasts'] = toasts(u)
            u.sleep(1.2)
        else:
            rec['wrong_missing'] = wrong
        c0 = coins(u)
        for k, s in enumerate(steps):
            n = u.find('Положить: %s' % s, exact=True)
            if not n:
                rec.setdefault('missing', []).append(s)
                continue
            if k == len(steps) - 1:
                x, y = n['x'] + n['w'] / 2, n['y'] + n['h'] / 2
                storyboard(u, tag + '_finish', 6.0, 4, action=lambda: u.tap(x, y), cols=6,
                           title='%s · готовка «%s»: последний шаг и еда' % (VP, name))
            else:
                u.tap_node(n)
                u.sleep(1.0)
                if k == 1:
                    u.shot(P(tag + '_step2.jpg'))
        u.sleep(3.0)
        rec['coins_before'] = c0
        rec['coins_after'] = coins(u)
        rec['toasts_after'] = toasts(u)
        u.shot(P(tag + '_after.jpg'))
        done.append(rec)
        print('   рецепт', name, rec.get('missing'), c0, rec['coins_after'], flush=True)
        u.sleep(2.0)
    note('cooked', done)
    # бросить готовку крестиком
    if u.find('Не готовить', role='button'):
        u.tap_label('Не готовить', role='button')
    else:
        u.tap_label('Приготовить', exact=False, role='button')
        u.sleep(2.0)
        c = center_plate(u)
        if c:
            u.tap(c['x'] + c['w'] / 2, c['y'] + c['h'] / 2)
            u.sleep(1.5)
            u.shot(P('cook_abort_before.jpg'))
            u.try_tap('Не готовить')
    u.sleep(1.5)
    u.shot(P('cook_abort.jpg'))


def part_girl(u):
    set_look(u, 'girl')
    u.shot(P('girl_play.jpg'), zones=True)
    st = stage_now(u)
    note('girl_stage_tile', st)
    for room in ('kitchen', 'bath', 'bedroom'):
        shoot_room(u, room, 'girl')
    if VP == 'small':
        u.go_room('bath')
        wait_rings_folded(u)
        x, y = tap_xy_of(u, 'Искупаться')
        storyboard(u, 'wash_girl', 12.0, 4, action=lambda: u.tap(x, y), cols=8, title='%s · купание, девочка' % VP)
        u.sleep(2)
        sleep_cycle(u, 'girl')


def part_girlbtn(u):
    """Девочка на стадии сервера 1: что делают «Бутылочка» и «Подгузник»."""
    set_look(u, 'girl')
    for room, label in (('kitchen', 'Бутылочка'), ('bath', 'Подгузник'), ('bath', 'Искупаться')):
        u.go_room(room)
        wait_rings_folded(u)
        n = u.find(label, role='button')
        if not n:
            note('girlbtn_%s' % label, {'error': 'нет кнопки', 'buttons': [m['label'] for m in room_nodes(u)]})
            continue
        u.tap_node(n)
        u.sleep(0.9)
        u.shot(P('girlbtn_%s_%s.jpg' % (room, label)))
        note('girlbtn_%s' % label, {'toasts': toasts(u)})
        u.sleep(4.0 if label != 'Искупаться' else 12.0)


def part_lang(u):
    set_look(u, 'boy', 'child')
    for code in ('en', 'zh'):
        u.set_language(code)
        u.sleep(1.5)
        for room in ('kitchen', 'bath', 'bedroom'):
            u.go_room(room)
            wait_rings_folded(u)
            u.sleep(1.5)
            u.shot(P('lang_%s_%s.jpg' % (code, room)), zones=True)
            btn = [n for n in u.nodes() if n['role'] == 'button' and n['y'] > u.viewport[1] * 0.75
                   and n['label'] and n['label'] not in ('Главная', 'Home', '主页')]
            note('lang_%s_%s' % (code, room), [[n['label'].replace('\n', ' / '), n['x'], n['y'], n['w'], n['h']]
                                                for n in btn])
        # кнопка будильника по-английски/по-китайски — длинный текст
        u.go_room('bedroom')
        wait_rings_folded(u)
        n = [n for n in u.nodes() if n['role'] == 'button' and n['y'] > u.viewport[1] * 0.75
             and n['label'] not in ('Главная', 'Home', '主页')]
        if n:
            u.tap_node(n[0])
            u.sleep(3.5)
            u.shot(P('lang_%s_bedroom_asleep.jpg' % code), zones=True)
            note('lang_%s_bedroom_asleep' % code, [[m['label'].replace('\n', ' / '), m['x'], m['y'], m['w'], m['h']]
                                                   for m in u.nodes() if m['role'] == 'button' and m['y'] > u.viewport[1] * 0.75])
            m = [m for m in u.nodes() if m['role'] == 'button' and m['y'] > u.viewport[1] * 0.75
                 and m['label'] not in ('Главная', 'Home', '主页')]
            # «Разбудить» — нижняя кнопка ряда (над ней — «Давай проснёмся вместе»)
            if m:
                u.tap_node(max(m, key=lambda b: b['y']))
                u.sleep(2.0)
        to_play(u)
    u.set_language('ru')


PARTS = {
    'rooms': part_rooms, 'bottle': part_bottle, 'diaper': part_diaper, 'wash': part_wash,
    'sleep': part_sleep, 'dishes': part_dishes, 'cook': part_cook, 'girl': part_girl,
    'girlbtn': part_girlbtn, 'lang': part_lang, 'cradle': part_cradle,
}
U = None


def main(argv):
    global VP, U, RES
    args = [a for a in argv if not a.startswith('--')]
    parts = None
    if '--parts' in argv:
        parts = argv[argv.index('--parts') + 1].split(',')
        args = [a for a in args if a != argv[argv.index('--parts') + 1]]
    VP = args[0] if args else 'small'
    if parts is None:
        parts = list(PARTS) if VP == 'small' else ['rooms', 'girl', 'girlbtn', 'lang']
    path = P('results_%s%s.json' % (VP, RUN_TAG))
    if os.path.exists(path):
        try:
            RES = json.load(open(path, encoding='utf-8'))
        except Exception:  # noqa: BLE001
            RES = {}
    U = ux.open(VP, manual_clock=True)
    try:
        U.start_guest('Тедди')
        note('account', {'user': U.user_id(), 'pressed': U.pressed})
        to_play(U)
        note('server_look', {'hero': hero_now(U), 'stage_tile': stage_now(U)})
        U.shot(P('00_main.jpg'), zones=True)
        for p in parts:
            print('== часть', p, flush=True)
            safe(p, PARTS[p], U)
    finally:
        save()
        U.close()


if __name__ == '__main__':
    main(sys.argv[1:])
