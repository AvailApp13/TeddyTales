"""Расчёт по паспорту игровой (measure.json): где на трёх экранах окажется каждая
из 56 пар «место × вещь» — срезана ли краем экрана, под какими зонами интерфейса.

Геометрия кадра — как в приложении (RoomFrame.of, room_scene_backdrop.dart):
телефон — кадр по высоте экрана, лишнее по бокам поровну; планшет — по ширине,
лишняя высота уходит сначала вниз (не больше 12 % кадра), остаток срезает верх.
Запуск: python3 tool/ux_test/scenarios/playroom_geometry.py > <UX_OUT>/playroom/analytic/pairs.json
"""
import json, os, sys
REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', '..'))
M = json.load(open(os.path.join(REPO, 'assets_src/rooms/nursery3d/measure.json'), encoding='utf-8'))
FW, FH = 941, 1672
VPS = {'small': (375, 667, False), 'large': (430, 932, False), 'tablet': (820, 1180, True)}


def frame(w, h, tablet):
    s = max(w / FW, h / FH)
    fw, fh = FW * s, FH * s
    drop = min(max(0.0, fh - h), 0.12 * fh) if tablet else 0.0
    return s, (w - fw) / 2, h - fh + drop


def run():
    out = []
    for slot in M['slots']:
        sid = slot['id'].split('.', 1)[1]
        for it in slot['items']:
            row = {'slot': sid, 'item': it['id'], 'size_m': it.get('size_m')}
            for vp, (w, h, tab) in VPS.items():
                s, ox, oy = frame(w, h, tab)
                a0, b0, a1, b1 = it['item_bbox_px']
                x0, y0, x1, y1 = ox + a0 * s, oy + b0 * s, ox + a1 * s, oy + b1 * s
                vis_w = max(0, min(x1, w) - max(x0, 0)); vis_h = max(0, min(y1, h) - max(y0, 0))
                cut = 1 - (vis_w * vis_h) / max(1e-6, (x1 - x0) * (y1 - y0))
                row[vp] = {'item_screen': [round(x0), round(y0), round(x1), round(y1)], 'cut_share': round(cut, 3),
                           'cut_px': {'left': round(max(0, -x0)), 'right': round(max(0, x1 - w)),
                                      'top': round(max(0, -y0)), 'bottom': round(max(0, y1 - h))}}
            out.append(row)
    return out


if __name__ == '__main__':
    rows = run()
    json.dump(rows, sys.stdout, ensure_ascii=False, indent=1)
