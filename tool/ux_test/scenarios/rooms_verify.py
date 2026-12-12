"""Независимая проверка находок области «Кухня, ванная, спальня» (rooms-01…12).
Повторяет шаги каждой находки на свежем госте, кадры — <UX_OUT>/rooms/verify/<экран>/.
Только смотрит и нажимает — код, сборку и сервер не меняет.

    UX_TESTER=rooms-verify python3 tool/ux_test/scenarios/rooms_verify.py small
    UX_TESTER=rooms-verify python3 tool/ux_test/scenarios/rooms_verify.py tablet --parts girl,child_bath,alarm
"""
import json
import os
import re
import sys
import time

os.environ.setdefault('UX_TESTER', 'rooms-verify')
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..'))
sys.path.insert(0, HERE)
import ux  # noqa: E402
import rooms as R  # noqa: E402

R.AREA = os.path.join('rooms', 'verify')
P = None


def texts_top(u, frac=0.2):
    W, H = u.viewport
    return [n['label'].replace('\n', ' / ') for n in u.nodes() if n['role'] == 'text' and n['y'] < H * frac]


def snap_after(u, name, delays=(0.6,)):
    out = []
    for i, d in enumerate(delays):
        u.sleep(d)
        u.shot(R.P('%s_%d.jpg' % (name, i)))
        out.append(texts_top(u, 0.25))
    return out


def tap_btn(u, label):
    n = u.find(label, role='button')
    if not n:
        R.note('miss_%s' % label, {'labels': u.labels()[:30]})
        return False
    u.tap_node(n)
    return True


def part_girl(u):
    R.set_look(u, 'girl')
    u.shot(R.P('girl_play.jpg'))
    R.note('girl_header', texts_top(u, 0.1))
    R.shoot_room(u, 'kitchen', 'girl')
    R.note('girl_kitchen_btns', [n['label'] for n in R.room_nodes(u)])
    if tap_btn(u, 'Бутылочка'):
        R.note('girl_bottle', snap_after(u, 'girl_bottle', (0.8, 2.0)))
    u.sleep(3)
    R.shoot_room(u, 'bath', 'girl')
    R.note('girl_bath_btns', [n['label'] for n in R.room_nodes(u)])
    if tap_btn(u, 'Искупаться'):
        R.note('girl_wash', snap_after(u, 'girl_wash', (0.8, 3.0)))
    u.sleep(3)
    if tap_btn(u, 'Подгузник'):
        R.note('girl_diaper', snap_after(u, 'girl_diaper', (0.8,)))
    u.sleep(3)


def part_newborn(u):
    R.set_look(u, 'boy', 'newborn')
    R.shoot_room(u, 'bath', 'nb')
    if tap_btn(u, 'Искупаться'):
        R.note('nb_wash', snap_after(u, 'nb_wash', (0.8, 3.0)))
    u.sleep(3)
    R.shoot_room(u, 'kitchen', 'nb')
    if tap_btn(u, 'Бутылочка'):
        u.sleep(2.0)
        u.shot(R.P('nb_bottle.jpg'))
        u.shot(R.P('nb_bottle_bear.jpg'), clip='bear')
    u.sleep(8)


def part_baby(u):
    R.set_look(u, 'boy', 'baby')
    R.shoot_room(u, 'kitchen', 'baby')
    R.shoot_room(u, 'bath', 'baby')
    if tap_btn(u, 'В туалет'):
        R.note('baby_toilet', snap_after(u, 'baby_toilet', (0.8,)))
    u.sleep(3)


def part_child_bath(u):
    R.set_look(u, 'boy', 'child')
    R.shoot_room(u, 'bath', 'child')
    if tap_btn(u, 'В туалет'):
        R.note('child_toilet', snap_after(u, 'child_toilet', (0.8,)))
    u.sleep(3)


def part_cook(u):
    R.set_look(u, 'boy', 'child')
    u.go_room('kitchen')
    R.wait_rings_folded(u)
    u.tap_label('Приготовить', exact=False, role='button')
    u.sleep(2.0)
    c = R.center_plate(u)
    u.tap(c['x'] + c['w'] / 2, c['y'] + c['h'] / 2)
    u.sleep(2.0)
    u.shot(R.P('cook_start_zones.jpg'), zones=True, grid=True)
    u.shot(R.P('cook_start.jpg'))
    u.dump(R.P('cook_start.txt'))
    ing = [[n['label'], n['x'], n['y'], n['w'], n['h']] for n in u.nodes() if n['label'].startswith('Положить')]
    paw = [z for z in u.zones() if z[0] in ('лапа', 'paw')]
    R.note('cook_ingredients', {'ing': ing, 'zones': [list(z[:5]) for z in u.zones()]})
    R.note('cook_cover', [[i[0], u.covered((i[1], i[2], i[3], i[4]))] for i in ing])
    u.try_tap('Не готовить')
    u.sleep(2)


def part_dishes(u):
    R.set_look(u, 'boy', 'child')
    u.go_room('kitchen')
    R.wait_rings_folded(u)
    u.tap_label('Готовые блюда', exact=False, role='button')
    u.sleep(2.0)
    u.shot(R.P('dishes_table.jpg'))
    c = R.center_plate(u)
    t0 = R.board_title(u)
    c0 = R.coins(u)
    R.note('dish_before', {'title': t0, 'coins': c0, 'top': texts_top(u, 0.3),
                           'all_text': R.texts(u)[:25]})
    x, y = c['x'] + c['w'] / 2, c['y'] + c['h'] / 2
    R.storyboard(u, 'dish_first', 3.0, 10, action=lambda: u.tap(x, y), cols=6,
                 title='%s · первое блюдо (%s), шаг 0,1 с' % (R.VP, t0))
    u.sleep(0.5)
    R.note('dish_after_1', {'title_now': R.board_title(u), 'coins': R.coins(u), 'texts': R.texts(u)[:25]})
    u.shot(R.P('dish_after_1.jpg'))
    u.sleep(3)
    R.note('dish_after_1_later', {'coins': R.coins(u), 'texts': R.texts(u)[:25]})
    u.shot(R.P('dish_after_1_later.jpg'))
    # второе блюдо
    c = R.center_plate(u)
    if c:
        t1 = R.board_title(u)
        c1 = R.coins(u)
        x, y = c['x'] + c['w'] / 2, c['y'] + c['h'] / 2
        R.storyboard(u, 'dish_second', 3.0, 6, action=lambda: u.tap(x, y), cols=6,
                     title='%s · второе блюдо (%s)' % (R.VP, t1))
        u.sleep(3.0)
        R.note('dish_after_2', {'title': t1, 'coins_before': c1, 'coins_after': R.coins(u), 'texts': R.texts(u)[:25]})
        u.shot(R.P('dish_after_2.jpg'))
    u.try_tap('Убрать блюда со стола')
    u.sleep(1.5)


def part_alarm(u):
    R.set_look(u, 'boy', 'child')
    u.go_room('bedroom')
    R.wait_rings_folded(u)
    tap_btn(u, 'Уложить спать')
    u.sleep(9)
    n = u.find('Давай проснёмся вместе', role='button')
    if not n:
        R.note('alarm_miss', u.labels()[:30])
        return
    u.tap_node(n)
    u.sleep(1.5)
    u.shot(R.P('alarm_zones.jpg'), zones=True, grid=True)
    u.shot(R.P('alarm.jpg'))
    u.dump(R.P('alarm.txt'))
    btns = [[m['label'], m['x'], m['y'], m['w'], m['h']] for m in u.nodes()
            if m['label'] in ('Готово', 'Отмена') or m['label'].startswith(('Готово', 'Отмена'))]
    R.note('alarm_btns', {'btns': btns, 'zones': [list(z[:5]) for z in u.zones()],
                          'cover': [[b[0], u.covered((b[1], b[2], b[3], b[4]))] for b in btns]})
    u.try_tap('Отмена')
    u.sleep(1.0)
    tap_btn(u, 'Разбудить')
    u.sleep(2)


PARTS = {'girl': part_girl, 'newborn': part_newborn, 'baby': part_baby, 'child_bath': part_child_bath,
         'cook': part_cook, 'dishes': part_dishes, 'alarm': part_alarm}


def main(argv):
    args = [a for a in argv if not a.startswith('--')]
    parts = list(PARTS)
    if '--parts' in argv:
        v = argv[argv.index('--parts') + 1]
        parts = v.split(',')
        args = [a for a in args if a != v]
    R.VP = args[0] if args else 'small'
    u = ux.open(R.VP, manual_clock=True)
    R.U = u
    try:
        u.start_guest('Тедди')
        R.note('account', {'user': u.user_id(), 'pressed': u.pressed})
        R.to_play(u)
        R.note('server_look', {'hero': R.hero_now(u), 'stage_tile': R.stage_now(u)})
        u.shot(R.P('00_main.jpg'))
        for p in parts:
            print('== часть', p, flush=True)
            R.safe(p, PARTS[p], u)
    finally:
        R.save()
        u.close()


if __name__ == '__main__':
    main(sys.argv[1:])
