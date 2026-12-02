"""Спальня новорождённого: колыбель с балдахином — слои для качания.

Заказчик 02.12: у новорождённого спальня с колыбелью вместо кровати (со
стадии «малыш» — снова кровать); по «Уложить спать» колыбель качается, малыш
засыпает, как «ребёнок». Картинка — правка нынешней спальни в ElevenLabs
(Gemini 3 Pro Image, flow nTk8Dz0mvPfPGLKm8Zuf, generation
5iDSpfkPTPQ838TmH4r5), источник — `assets_src/rooms/bedroom_cradle/`.

    python3 tool/rooms/cut_cradle_room.py [--check <папка>]

Выход (кадр комнаты 941 × 1672, как у всех комнат):
  assets/rooms/bedroom_cradle.jpg       комната без колыбели: место за ней
                                        заполнено соседними пикселями — при
                                        качании видна лишь узкая полоса у края
  assets/rooms/bedroom/cradle.png       колыбель с подушкой, бортиками и
                                        игрушками (RGBA, масштаб источника) и
                                        тенью головы на подушке
  assets/rooms/bedroom/cradle_blanket.png  одеяльце с отворотом простынки —
                                        поверх головы, с горбиком тельца
Печатает доли кадра для `lib/widgets/cradle_scene.dart`.

Голова малыша — риг (как в игровой), лежит щекой к подушке: поворот 40°
против часовой вокруг шеи (заказчик 02.12, из трёх проб 32/40/50°).
"""
import argparse
import json
import math
import pathlib

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / 'assets_src/rooms/bedroom_cradle'
FW, FH = 941, 1672

# --- контур колыбели (кадр 941 × 1672) ---------------------------------------
# Корпус: изголовье слева (за тюлем), бортик сзади, изножье справа, передняя
# планка. Ниже — ножки и полозья отдельными полосами; пол между ними —
# фон (GrabCut уточняет края).
BODY = [(186, 880), (200, 848), (240, 834), (279, 829), (336, 829), (375, 836),
        (400, 848), (418, 862), (425, 878), (428, 887), (500, 891), (600, 897),
        (680, 903), (700, 905), (721, 901), (755, 895), (786, 894), (815, 897),
        (843, 905), (862, 917), (875, 934), (884, 955), (887, 1000), (886, 1080),
        (883, 1140), (878, 1160), (871, 1168), (840, 1166), (700, 1166),
        (650, 1221), (560, 1200), (450, 1172), (330, 1143), (221, 1114),
        (200, 1110), (188, 1095), (185, 1000)]
LEGS = [
    [(200, 1098), (227, 1100), (227, 1196), (200, 1196)],          # левая передняя
    [(650, 1190), (701, 1184), (703, 1250), (698, 1343), (655, 1346), (650, 1300)],  # правая передняя
    [(839, 1150), (872, 1150), (872, 1250), (841, 1253)],          # правая задняя
    [(700, 1164), (842, 1158), (844, 1186), (704, 1214)],          # нижняя планка под изножьем
    # дальняя ножка в просвете справа: её низ у пола (заказчик 02.12: без
    # неё в колыбели белый кусок оставался на полу и «отрывался» при качании)
    [(705, 1217), (742, 1214), (745, 1240), (736, 1253), (718, 1257), (705, 1255)],
]
ROCKERS = [
    # левый (у изголовья, частью за тюлем)
    [(136, 1200), (150, 1194), (279, 1184), (400, 1173), (418, 1178), (414, 1184),
     (350, 1204), (243, 1219), (150, 1226), (138, 1218)],
    # правый (у изножья): от нижнего кончика слева дугой вверх вправо
    [(604, 1352), (614, 1342), (700, 1324), (814, 1278), (880, 1240), (905, 1218),
     (914, 1226), (911, 1247), (850, 1308), (743, 1365), (621, 1388), (606, 1378)],
]

# Голова: проба 02.12 «a_lie40» (scratch canopy_try2.py) — поворот 40°,
# ширина головы 172 px кадра, шея на (446, 994), горбик тела к изножью.
HEAD_ANGLE = 40.0
HEAD_WIDTH = 172.0
NECK = (446.0, 994.0)
FEET = (668.0, 1040.0)
HUMP = 54.0
HUMP_ACROSS = 70.0
SHOULDER_SHIFT = 8.0

# Верхняя кромка отворота простынки и одеяла.
CUFF = [(296, 1012), (330, 1003), (370, 995), (410, 990), (450, 985), (500, 979),
        (550, 974), (600, 972), (650, 973), (676, 976)]
CUFF_BOTTOM = [(676, 1215), (296, 1215)]

# Ось качания: середина между точками опоры полозьев (кадр). Колыбель
# качается в плоскости кадра — полозья видны дугами почти анфас.
PIVOT = (450.0, 1300.0)

# Доски пола сходятся к этой точке (кадр; по ориентации досок вокруг
# колыбели, ошибка ~2°). Пол под колыбелью заполняется вдоль лучей из неё —
# доски продолжаются, а не размываются в светлые пятна (заказчик 02.12:
# «белые пробелы» под колыбелью при качании).
PLANKS_VP = (484.0, 872.0)
RAY_REACH = 60.0

# Вязаный мишка на полу у правого полоза лежит перед колыбелью: при
# качании полоз уходит за него, а не наезжает (заказчик 02.12).
TOY = [(733, 1396), (742, 1377), (768, 1362), (800, 1353), (832, 1358), (862, 1352),
       (897, 1360), (918, 1383), (938, 1398), (938, 1428), (906, 1436), (862, 1434),
       (820, 1444), (778, 1444), (742, 1428)]


# Балдахин (корона и тюль с огоньками и звёздочками) — по разности с той же
# спальней без кровати (room_empty.png, правка того же исходника): стены у
# двух картинок совпадают (разница 1–3 из 255), значит, всё, что отличается
# в этой области, — ткань. Заказчик 02.12: «балдахин… если кроватка
# качается, он как-то должен шевелиться, естественно».
CANOPY = [(328, 366), (538, 366), (566, 470), (640, 640), (700, 780), (726, 900),
          (712, 1010), (600, 1010), (430, 900), (260, 905), (240, 1000), (300, 1120),
          (345, 1175), (350, 1245), (84, 1262), (88, 1150), (126, 1000), (190, 870),
          (252, 700), (316, 520)]
CROWN_BOTTOM = 470          # низ короны: выше ткань не качается

# Левое полотнище тюля висит перед стойкой изголовья и касается её: тюль на
# стойке, на углу изголовья с огоньками и перед концом полоза — в самой
# колыбели. Если ткань рядом качается своим ходом, полотнище у колыбели
# рвётся (заказчик 02.12: «отрывается, надрезы какие-то, прям часть угла»).
# Поэтому у левой части колыбели ткань идёт вместе с ней, а к короне и к
# полу плавно переходит в своё колыхание: вес в узлах сетки балдахина
# пишется в lib/widgets/cradle_canopy_follow.dart.
FOLLOW_LEFT_X = 260          # левая часть колыбели — левее этого x (кадр)
FOLLOW_REACH = 170           # спад веса от неё, px кадра (шире — ткань не тянется резиной)
FOLLOW_FLOOR = (1195, 1240)  # у пола ткань лежит на месте: вес гаснет
FOLLOW_GRID = (24, 48)       # сетка ткани в приложении: столбцы, строки


def canopy_layer(src, empty, scale, cradle):
    """Слой балдахина (RGBA) и фон без него: O = a·T + (1 − a)·B."""
    h, w = src.shape[:2]
    region = poly_mask((w, h), [CANOPY], scale)
    O = src.astype(np.float64)
    B = empty                                  # уже подогнана: empty_matched()
    # Тюль — белая ткань поверх стены: цвет лежит на отрезке «стена → белый»,
    # прозрачность — доля пути по нему. Что с отрезка сходит (дерево короны,
    # тёплые огоньки), — непрозрачное: прозрачность 1, цвет как на картинке.
    # Так слой поверх стены даёт ровно исходную картинку (корона не розовеет,
    # тюль не сереет — проверка 02.12).
    W = np.full_like(B, 255.0)
    dv = O - B
    span = W - B
    span2 = np.maximum((span * span).sum(axis=2), 1.0)
    a_line = np.clip((dv * span).sum(axis=2) / span2, 0, 1)
    resid = np.linalg.norm(dv - a_line[..., None] * span, axis=2)
    # Тюль светлее «белого поверх стены» (сиреневый отсвет огоньков): по
    # одной проекции прозрачность выходила мала, цвет ткани вылезал за 255 и
    # обрезался по каналам — ткань серела и становилась «стеклянной»
    # (заказчик 02.12: «как будто невидимка»). Поэтому прозрачность не ниже
    # той, при которой цвет ткани помещается в 0…255 по каждому каналу:
    # тогда слой поверх фона даёт ровно исходную картинку.
    up = np.where(dv > 0, dv / np.maximum(255 - B, 1), 0)
    down = np.where(dv < 0, -dv / np.maximum(B, 1), 0)
    noise = np.linalg.norm(dv, axis=2) < 6                   # шум стены — не ткань
    a_fit = np.where(noise, 0, np.clip(np.maximum(up, down).max(axis=2), 0, 1))
    a = np.maximum(a_fit, np.clip((resid - 15) / 30, 0, 1))
    a = np.where(noise, 0, a)
    a = cv2.GaussianBlur(a.astype(np.float32), (0, 0), 0.8 * scale)
    a = np.maximum(a, a_fit)                     # размытие не опускает ниже
    soft = cv2.GaussianBlur(region.astype(np.float32), (0, 0), 6 * scale)
    a = a * soft
    T = B + (O - B) / np.maximum(a, 1e-3)[..., None]
    T = np.clip(T, 0, 255)
    # Под колыбелью ткани не видно — дорисовываем её продолжение, чтобы при
    # качании у верхнего края колыбели не открывалась голая стена.
    under = cradle.astype(np.uint8)
    pre = np.dstack([T * a[..., None], a * 255]).astype(np.float32)
    pre8 = np.clip(pre, 0, 255).astype(np.uint8)
    filled = np.dstack([cv2.inpaint(pre8[..., :3], under, int(8 * scale), cv2.INPAINT_TELEA),
                        cv2.inpaint(pre8[..., 3], under, int(8 * scale), cv2.INPAINT_TELEA)])
    filled = filled.astype(np.float64)
    a2 = filled[..., 3] / 255
    rgb = filled[..., :3] / np.maximum(a2, 1e-3)[..., None]
    layer = np.dstack([np.clip(rgb, 0, 255), a2 * 255 * (soft > 0.01)]).astype(np.uint8)
    layer[layer[..., 3] == 0, :3] = 0
    # Фон: в области балдахина — пустая комната (подогнанная), вне — как есть.
    room = O * (1 - soft[..., None]) + B * soft[..., None]
    return layer, room.astype(np.uint8)


def follow_weights(cradle, scale, box):
    """Вес «ткань идёт за колыбелью» в узлах сетки слоя балдахина.

    1 — на левой части колыбели, косинусный спад на FOLLOW_REACH px кадра,
    у пола гаснет. Узлы — по рамке слоя [box] (px источника), строками.
    """
    left = cradle.copy()
    left[:, int(FOLLOW_LEFT_X * scale):] = False
    dist = cv2.distanceTransform((~left).astype(np.uint8), cv2.DIST_L2, 5) / scale
    x0, y0, x1, y1 = box
    cols, rows = FOLLOW_GRID
    out = []
    for r in range(rows + 1):
        y = y0 + (y1 - y0) * r / rows
        floor = 1 - min(1.0, max(0.0, (y / scale - FOLLOW_FLOOR[0]) / (FOLLOW_FLOOR[1] - FOLLOW_FLOOR[0])))
        for c in range(cols + 1):
            x = x0 + (x1 - x0) * c / cols
            d = dist[min(int(round(y)), dist.shape[0] - 1), min(int(round(x)), dist.shape[1] - 1)]
            w = 0.5 * (1 + math.cos(math.pi * d / FOLLOW_REACH)) if d < FOLLOW_REACH else 0.0
            out.append(round(w * floor, 3))
    return out


def write_follow_dart(weights):
    cols, rows = FOLLOW_GRID
    lines = ['// Создано tool/rooms/cut_cradle_room.py — руками не править.', '',
             '/// Вес «ткань идёт за колыбелью» в узлах сетки балдахина '
             '(строками,', '/// `(kCanopyCols + 1) × (kCanopyRows + 1)`): 1 — '
             'ткань смещается вместе', '/// с колыбелью (левое полотнище у '
             'изголовья), 0 — своим колыханием.', '/// Заказчик 02.12: полотнище '
             'у колыбели не должно отрываться.',
             f'const int kCanopyCols = {cols};', f'const int kCanopyRows = {rows};', '',
             '// dart format off', 'const List<double> kCanopyFollow = [']
    for r in range(rows + 1):
        row = weights[r * (cols + 1):(r + 1) * (cols + 1)]
        lines.append('  ' + ', '.join(f'{v:g}' if v else '0' for v in row) + ',')
    lines += ['];', '// dart format on']
    (ROOT / 'lib/widgets/cradle_canopy_follow.dart').write_text('\n'.join(lines) + '\n')


def poly_mask(size, polys, scale):
    m = Image.new('L', size, 0)
    d = ImageDraw.Draw(m)
    for p in polys:
        d.polygon([(x * scale, y * scale) for x, y in p], fill=255)
    return np.asarray(m) > 0


def cradle_mask(img, scale):
    """Маска колыбели: многоугольники → GrabCut уточняет края."""
    h, w = img.shape[:2]
    body = poly_mask((w, h), [BODY], scale)
    parts = poly_mask((w, h), LEGS + ROCKERS, scale)
    k = lambda r: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))  # noqa: E731
    r = max(2, int(6 * scale))
    gc = np.full((h, w), cv2.GC_BGD, np.uint8)
    near = cv2.dilate((body | parts).astype(np.uint8), k(int(26 * scale))) > 0
    gc[near] = cv2.GC_PR_BGD
    gc[cv2.dilate((body | parts).astype(np.uint8), k(r)) > 0] = cv2.GC_PR_FGD
    gc[cv2.erode(body.astype(np.uint8), k(r * 2)) > 0] = cv2.GC_FGD
    gc[cv2.erode(parts.astype(np.uint8), k(max(1, r // 2))) > 0] = cv2.GC_FGD
    bgd = np.zeros((1, 65), np.float64)
    fgd = np.zeros((1, 65), np.float64)
    cv2.grabCut(cv2.cvtColor(img, cv2.COLOR_RGB2BGR), gc, None, bgd, fgd, 6, cv2.GC_INIT_WITH_MASK)
    fg = (gc == cv2.GC_FGD) | (gc == cv2.GC_PR_FGD)
    # Не дальше чем на полоску от разметки: тюль и стена — не колыбель.
    fg &= cv2.dilate((body | parts).astype(np.uint8), k(r)) > 0
    # Без дырочек внутри и без крошек снаружи.
    fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_CLOSE, k(r)) > 0
    n, lab, stats, _ = cv2.connectedComponentsWithStats(fg.astype(np.uint8))
    keep = np.zeros_like(fg)
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_AREA] > 400 * scale * scale:
            keep |= lab == i
    return keep


def empty_matched(src, empty, cradle):
    """Пустая комната, подогнанная по цвету к картинке (по стене и полу вне колыбели)."""
    O = src.astype(np.float64)
    B = empty.astype(np.float64)
    keep = ~(cv2.dilate(cradle.astype(np.uint8), np.ones((60, 60), np.uint8)) > 0)
    d = np.linalg.norm(O - B, axis=2)
    ok = keep & (d < 12)
    ratio = np.median(O[ok], axis=0) / np.maximum(np.median(B[ok], axis=0), 1)
    return np.clip(B * ratio, 0, 255)


def toy_mask(img, scale):
    """Вязаный мишка на полу: разметка TOY → GrabCut уточняет края."""
    h, w = img.shape[:2]
    poly = poly_mask((w, h), [TOY], scale)
    k = lambda r: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))  # noqa: E731
    gc = np.full((h, w), cv2.GC_BGD, np.uint8)
    gc[cv2.dilate(poly.astype(np.uint8), k(int(10 * scale))) > 0] = cv2.GC_PR_BGD
    gc[poly] = cv2.GC_PR_FGD
    gc[cv2.erode(poly.astype(np.uint8), k(int(9 * scale))) > 0] = cv2.GC_FGD
    bgd = np.zeros((1, 65), np.float64)
    fgd = np.zeros((1, 65), np.float64)
    cv2.grabCut(cv2.cvtColor(img, cv2.COLOR_RGB2BGR), gc, None, bgd, fgd, 6, cv2.GC_INIT_WITH_MASK)
    fg = ((gc == cv2.GC_FGD) | (gc == cv2.GC_PR_FGD)) & (cv2.dilate(poly.astype(np.uint8), k(int(4 * scale))) > 0)
    fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_CLOSE, k(int(2 * scale))) > 0
    n, lab, stats, _ = cv2.connectedComponentsWithStats(fg.astype(np.uint8))
    if n > 1:
        fg = lab == (1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA])))
    return fg


def fill_floor_rays(img, hole, source, scale):
    """Пол в дыре — вдоль лучей из точки схода досок: на каждом луче цвет
    берётся с ближайшего пола по обе стороны дыры (линейно), с одной — как
    есть. Возвращает (картинка, где заполнено)."""
    h, w = hole.shape
    vp = (PLANKS_VP[0] * scale, PLANKS_VP[1] * scale)
    rmax = float(math.hypot(max(vp[0], w - vp[0]), max(vp[1], h - vp[1])))
    nr, na = int(rmax), 7200
    flags = cv2.WARP_POLAR_LINEAR | cv2.INTER_LINEAR
    pol = cv2.warpPolar(img.astype(np.float32), (nr, na), vp, rmax, flags)
    ph = cv2.warpPolar(hole.astype(np.uint8) * 255, (nr, na), vp, rmax,
                       cv2.WARP_POLAR_LINEAR | cv2.INTER_NEAREST) > 127
    ps = cv2.warpPolar(source.astype(np.uint8) * 255, (nr, na), vp, rmax,
                       cv2.WARP_POLAR_LINEAR | cv2.INTER_NEAREST) > 127
    idx = np.arange(nr)[None, :].repeat(na, 0)
    left = np.where(ps, idx, -1)
    left = np.maximum.accumulate(left, axis=1)
    right = np.where(ps, idx, nr)
    right = np.minimum.accumulate(right[:, ::-1], axis=1)[:, ::-1]
    rows = np.arange(na)[:, None].repeat(nr, 1)
    # Пол берём не дальше RAY_REACH px кадра по лучу: дальше — уже другие
    # доски и свет (сквозь мишку на полу лучи доставали светлый пол за ним).
    reach = RAY_REACH * scale * nr / rmax
    has_l = (left >= 0) & (idx - left <= reach)
    has_r = (right < nr) & (right - idx <= reach)
    lv = pol[rows, np.clip(left, 0, nr - 1)]
    rv = pol[rows, np.clip(right, 0, nr - 1)]
    t = ((idx - left) / np.maximum(right - left, 1)).astype(np.float32)[..., None]
    both = (has_l & has_r)[..., None]
    fill = np.where(both, lv * (1 - t) + rv * t, np.where(has_l[..., None], lv, rv))
    done_p = ph & (has_l | has_r)
    out_p = np.where(done_p[..., None], fill, pol).astype(np.float32)
    inv = cv2.WARP_POLAR_LINEAR | cv2.WARP_INVERSE_MAP | cv2.INTER_LINEAR
    back = cv2.warpPolar(out_p, (w, h), vp, rmax, inv)
    done = cv2.warpPolar(done_p.astype(np.uint8) * 255, (w, h), vp, rmax,
                         cv2.WARP_POLAR_LINEAR | cv2.WARP_INVERSE_MAP | cv2.INTER_NEAREST) > 127
    return back, done & hole


def fill_hole(room, wall_src, hole, scale, keep_out=None):
    """Стена — из пустой комнаты, пол — нормированное размытие соседнего пола."""
    h, w = hole.shape
    img = room.astype(np.float64)
    # Линия пола у задней стены: где синяя стена сменяется тёплым полом.
    B = wall_src
    cols = range(int(300 * scale), int(700 * scale), int(10 * scale))
    ys = []
    for x in cols:
        col = B[int(950 * scale):int(1250 * scale), x]
        warm = np.nonzero(col[:, 0] > col[:, 2] + 6)[0]
        if len(warm):
            ys.append(int(950 * scale) + warm[0])
    floor_y = int(np.median(ys)) if ys else int(1080 * scale)
    yy = np.arange(h)[:, None]
    wall = hole & (yy < floor_y - int(4 * scale))
    img[wall] = B[wall]
    floor = hole & ~wall
    # Доски — вдоль лучей из точки схода; что не дотянулось — размытием.
    source = ~hole & (yy >= floor_y + int(6 * scale))
    if keep_out is not None:
        source &= ~keep_out
    rays, done = fill_floor_rays(img, floor, source, scale)
    img[done] = rays[done]
    floor &= ~done
    valid = (~floor).astype(np.float64)
    out = img.copy()
    todo = floor.copy()
    for sig in (3, 6, 12, 24, 48, 96):
        sg = sig * scale
        den = cv2.GaussianBlur(valid, (0, 0), sg)
        num = np.dstack([cv2.GaussianBlur(img[..., c] * valid, (0, 0), sg) for c in range(3)])
        est = num / np.maximum(den, 1e-6)[..., None]
        take = todo & (den > 0.25)
        out[take] = est[take]
        todo &= ~take
    # Шов между стеной и полом в дыре смягчаем.
    out = out.astype(np.float32)
    soft = cv2.GaussianBlur(out, (0, 0), 1.2 * scale)
    band = hole & (np.abs(yy - floor_y) < int(5 * scale))
    out[band] = soft[band]
    return np.clip(out, 0, 255).astype(np.uint8)


def body_profile(t):
    keys = [(0.0, 0.0), (0.05, 0.35), (0.16, 1.0), (0.30, 0.95), (0.52, 0.70),
            (0.72, 0.82), (0.88, 0.55), (1.0, 0.0)]
    if t <= 0 or t >= 1:
        return 0.0
    for (t0, h0), (t1, h1) in zip(keys, keys[1:]):
        if t <= t1:
            q = (t - t0) / (t1 - t0)
            q = q * q * (3 - 2 * q)
            return h0 + (h1 - h0) * q
    return 0.0


def hump_field(h, w, scale, face_center, face_r):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    n0 = ((NECK[0] + SHOULDER_SHIFT) * scale, NECK[1] * scale)
    f0 = (FEET[0] * scale, FEET[1] * scale)
    ax, ay = f0[0] - n0[0], f0[1] - n0[1]
    L = math.hypot(ax, ay)
    ux, uy = ax / L, ay / L
    t = ((xx - n0[0]) * ux + (yy - n0[1]) * uy) / L
    d = np.abs(-(xx - n0[0]) * uy + (yy - n0[1]) * ux)
    prof = np.vectorize(body_profile)(np.clip(t, -0.01, 1.01))
    D = HUMP * scale * prof * np.exp(-(d / (HUMP_ACROSS * scale)) ** 2)
    # Мордочка открыта: над ней ткань не поднимается.
    r = np.hypot(xx - face_center[0], yy - face_center[1]) / (face_r * 1.25)
    return D * (1 - np.clip(1.6 - r, 0, 1))


def lifted_blanket(img, scale, face_center, face_r):
    """Одеяло с отворотом, приподнятое горбиком тельца (RGBA)."""
    h, w = img.shape[:2]
    D = hump_field(h, w, scale, face_center, face_r)
    m0 = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m0).polygon([(x * scale, y * scale) for x, y in CUFF + CUFF_BOTTOM], fill=255)
    m0 = np.asarray(m0.filter(ImageFilter.GaussianBlur(1.0 * scale)), dtype=np.float64) / 255
    yy, xx = np.mgrid[0:h, 0:w]
    sy = np.clip(yy + D, 0, h - 1.001)
    y0 = np.floor(sy).astype(int)
    f = (sy - y0)[..., None]
    a = img.astype(np.float64)
    lifted = a[y0, xx] * (1 - f) + a[y0 + 1, xx] * f
    m = m0[np.clip(sy, 0, h - 1).astype(int), xx]
    gy = np.gradient(D, axis=0)
    gx = np.gradient(D, axis=1)
    top = np.clip(D / (HUMP * scale), 0, 1)
    shade = 1 + 0.08 * top - 0.55 * np.clip(gy, 0, None) / (HUMP * scale) * 12 \
        + 0.25 * np.clip(-gx, 0, None) / (HUMP * scale) * 6
    lifted *= np.clip(shade, 0.72, 1.12)[..., None]
    return np.dstack([np.clip(lifted, 0, 255), m * 255]).astype(np.uint8)


def head_geometry():
    """Коробка артборда рига (1024) и шея — из съёмки головы малыша.

    Съёмка `?baby_probe=head` (телефон 393 × 852, dpr 3): артборд рисуется
    в (0, 110) pt, сторона 393 pt. Голова вырезана по пурпурному фону —
    рамка головы и шея считаются так же, как в пробе.
    """
    probe = SRC / 'probe_head.png'
    im = np.asarray(Image.open(probe).convert('RGB'), dtype=np.float64)[300:1050, 0:880]
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    a = np.clip(1 - (np.minimum(r, b) - g) / 255.0, 0, 1)
    ys, xs = np.nonzero(a > 8 / 255)
    x0, y0 = xs.min(), ys.min() + 300
    wcrop = xs.max() - xs.min() + 1
    hcrop = ys.max() - ys.min() + 1
    s = HEAD_WIDTH / wcrop                    # px кадра на px съёмки
    am = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1] > 0.5
    rows = np.nonzero(am.any(axis=1))[0]
    bottom = rows.max()
    band = am[bottom - max(3, int(0.04 * hcrop)):bottom + 1]
    neck_crop = (np.nonzero(band.any(axis=0))[0].mean(), bottom - 0.06 * hcrop)
    side = 1179 * s                            # артборд, px кадра
    # шея относительно левого верхнего угла артборда (px кадра)
    neck_box = ((neck_crop[0] + x0) * s, (neck_crop[1] + y0 - 330) * s)
    # нос — центр мордочки (для «мордочка открыта»)
    nose = (r < 120) & (g < 80) & (b < 80) & (a > 0.9) & (r > g + 8)
    nose[: int(0.6 * im.shape[0])] = False
    ny, nx = np.nonzero(nose)
    face_box = ((nx.mean()) * s, (ny.mean() + 300 - 330 - 0.05 * hcrop) * s)
    return dict(side=side, neck_box=neck_box, face_box=face_box, face_r=0.30 * wcrop * s)


def rot(v, deg):
    t = math.radians(deg)
    return (v[0] * math.cos(t) + v[1] * math.sin(t), -v[0] * math.sin(t) + v[1] * math.cos(t))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', help='папка для проверочных кадров')
    a = ap.parse_args()
    src = np.asarray(Image.open(SRC / 'cradle_canopy.png').convert('RGB'))
    H, W = src.shape[:2]
    scale = W / FW                              # px источника на px кадра
    hg = head_geometry()
    # Центр мордочки в кадре (после поворота вокруг шеи).
    fv = rot((hg['face_box'][0] - hg['neck_box'][0], hg['face_box'][1] - hg['neck_box'][1]), HEAD_ANGLE)
    face = ((NECK[0] + fv[0]) * scale, (NECK[1] + fv[1]) * scale)

    mask = cradle_mask(src, scale)
    alpha = cv2.GaussianBlur(mask.astype(np.float32), (0, 0), 0.9 * scale)

    # Балдахин — свой слой; фон за ним — пустая комната.
    empty = np.asarray(Image.open(SRC / 'room_empty.png').convert('RGB'))
    bm = empty_matched(src, empty, mask)
    canopy, room0 = canopy_layer(src, bm, scale, mask)
    cys, cxs = np.nonzero(canopy[..., 3] > 2)
    kx0, ky0, kx1, ky1 = cxs.min(), cys.min(), cxs.max() + 1, cys.max() + 1
    Image.fromarray(canopy).crop((kx0, ky0, kx1, ky1)).save(
        ROOT / 'assets/rooms/bedroom/canopy.png', optimize=True)
    write_follow_dart(follow_weights(mask, scale, (kx0, ky0, kx1, ky1)))
    # Комната без колыбели (видна только узкой полосой у края при качании).
    # Дыра шире колыбели на 14 px: края планок и тень по их кромке тоже
    # уходят, иначе при качании под планкой оставалась бы её «тень-призрак».
    # Стена в дыре — из пустой комнаты, пол — плавная заливка соседним полом
    # (без полос и швов, которые даёт обычная дорисовка).
    hole = cv2.dilate(mask.astype(np.uint8), np.ones((int(14 * scale),) * 2, np.uint8)) > 0
    toy = toy_mask(src, scale)
    room = fill_hole(room0, bm, hole, scale, keep_out=cv2.dilate(toy.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0)
    Image.fromarray(room).resize((FW, FH), Image.LANCZOS).save(
        ROOT / 'assets/rooms/bedroom_cradle.jpg', quality=90, optimize=True, progressive=True)

    # Слои колыбели — одна рамка (кадр): колыбель и одеяльце.
    ys, xs = np.nonzero(alpha > 0.01)
    bx0, by0 = max(xs.min() - 4, 0), max(ys.min() - 4, 0)
    bx1, by1 = min(xs.max() + 5, W), min(ys.max() + 5, H)
    cradle = np.dstack([src, (alpha * 255).astype(np.uint8)])
    cradle[alpha <= 0.002, :3] = 0              # прозрачное — без цвета: файл меньше
    # Тень головы на подушке — в слое колыбели (голова от колыбели не отходит).
    shadow = head_shadow(src.shape, scale, hg)
    sa = np.asarray(shadow.getchannel('A')).astype(np.float32) * alpha
    shadow.putalpha(Image.fromarray(sa.astype(np.uint8)))
    cradle_img = Image.fromarray(cradle)
    cradle_img = Image.alpha_composite(cradle_img, shadow)
    cradle_img.crop((bx0, by0, bx1, by1)).save(ROOT / 'assets/rooms/bedroom/cradle.png', optimize=True)
    blanket = lifted_blanket(src, scale, face, hg['face_r'] * scale)
    blanket[..., 3] = (blanket[..., 3].astype(np.float32) * np.clip(alpha * 1.0, 0, 1)).astype(np.uint8)
    blanket[blanket[..., 3] == 0, :3] = 0
    Image.fromarray(blanket).crop((bx0, by0, bx1, by1)).save(
        ROOT / 'assets/rooms/bedroom/cradle_blanket.png', optimize=True)

    # Мишка на полу — поверх колыбели: полоз при качании уходит за него.
    ta = cv2.GaussianBlur(toy.astype(np.float32), (0, 0), 0.7 * scale)
    tys, txs = np.nonzero(ta > 0.01)
    tx0, ty0, tx1, ty1 = txs.min() - 2, tys.min() - 2, txs.max() + 3, tys.max() + 3
    toy_img = np.dstack([src, (ta * 255).astype(np.uint8)])
    toy_img[ta <= 0.002, :3] = 0
    Image.fromarray(toy_img).crop((tx0, ty0, tx1, ty1)).save(
        ROOT / 'assets/rooms/bedroom/cradle_toy.png', optimize=True)

    box = (bx0 / scale / FW, by0 / scale / FH, (bx1 - bx0) / scale / FW, (by1 - by0) / scale / FH)
    side = hg['side']
    head_left = NECK[0] - hg['neck_box'][0]
    head_top = NECK[1] - hg['neck_box'][1]
    out = {
        'cradle': [round(v, 6) for v in box],
        'head_box': [round(head_left / FW, 6), round(head_top / FH, 6), round(side / FW, 6)],
        'neck_in_box': [round(hg['neck_box'][0] / side, 5), round(hg['neck_box'][1] / side, 5)],
        'head_angle_deg': HEAD_ANGLE,
        'pivot': [round(PIVOT[0] / FW, 6), round(PIVOT[1] / FH, 6)],
        'canopy': [round(kx0 / scale / FW, 6), round(ky0 / scale / FH, 6),
                   round((kx1 - kx0) / scale / FW, 6), round((ky1 - ky0) / scale / FH, 6)],
        'crown_bottom': round(CROWN_BOTTOM / FH, 6),
        'toy': [round(tx0 / scale / FW, 6), round(ty0 / scale / FH, 6),
                round((tx1 - tx0) / scale / FW, 6), round((ty1 - ty0) / scale / FH, 6)],
        'face': [round(face[0] / scale / FW, 6), round(face[1] / scale / FH, 6)],
        'hump_chest': [round((NECK[0] + 0.2 * (FEET[0] - NECK[0])) / FW, 6),
                       round((NECK[1] + 0.2 * (FEET[1] - NECK[1]) - 0.6 * HUMP) / FH, 6)],
    }
    print(json.dumps(out, ensure_ascii=False, indent=1))
    # Числа для Dart — рядом с источником: тест сверяет их с CradleScene.
    json.dump(out, open(SRC / 'geometry.json', 'w'), ensure_ascii=False, indent=1)
    if a.check:
        chk = pathlib.Path(a.check)
        chk.mkdir(parents=True, exist_ok=True)
        ov = src.copy().astype(np.float64)
        ov[mask] = ov[mask] * 0.55 + np.array([255, 60, 60]) * 0.45
        Image.fromarray(ov.astype(np.uint8)).resize((FW, FH)).save(chk / 'mask_overlay.jpg', quality=88)
        json.dump(out, open(chk / 'geometry.json', 'w'), indent=1)


def head_shadow(shape, scale, hg):
    """Мягкая тень головы на подушке — по силуэту головы из съёмки."""
    H, W = shape[:2]
    probe = np.asarray(Image.open(SRC / 'probe_head.png').convert('RGB'), dtype=np.float64)
    r, g, b = probe[..., 0], probe[..., 1], probe[..., 2]
    a = np.clip(1 - (np.minimum(r, b) - g) / 255.0, 0, 1)
    a[:300] = 0
    a[1050:] = 0
    a[:, 880:] = 0
    s = hg['side'] / 1179 * scale              # px источника на px съёмки
    sil = Image.fromarray((a * 255).astype(np.uint8)).crop((0, 330, 1179, 330 + 1179))
    side = int(round(1179 * s))
    sil = sil.resize((side, side), Image.LANCZOS)
    # Поворот вокруг шеи: как у головы в приложении.
    nb = (hg['neck_box'][0] * scale, hg['neck_box'][1] * scale)
    big = Image.new('L', (W, H), 0)
    left = NECK[0] * scale - nb[0]
    top = NECK[1] * scale - nb[1]
    big.paste(sil, (int(round(left)), int(round(top))))
    big = big.rotate(HEAD_ANGLE, resample=Image.BICUBIC, center=(NECK[0] * scale, NECK[1] * scale))
    big = ImageChops_offset(big, int(7 * scale), int(9 * scale))
    big = big.filter(ImageFilter.GaussianBlur(9 * scale)).point(lambda v: int(v * 0.32))
    sh = Image.new('RGBA', (W, H), (40, 45, 70, 0))
    sh.putalpha(big)
    return sh


def ImageChops_offset(im, dx, dy):  # noqa: N802
    out = Image.new(im.mode, im.size, 0)
    out.paste(im, (dx, dy))
    return out


if __name__ == '__main__':
    main()
