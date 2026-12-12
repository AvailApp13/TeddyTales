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
  assets/rooms/bedroom/cradle.webp      колыбель с подушкой, бортиками и
                                        игрушками (RGBA, масштаб источника) и
                                        тенью головы на подушке
  assets/rooms/bedroom/cradle_blanket.webp  одеяльце с отворотом простынки —
                                        поверх головы, с горбиком тельца
Печатает доли кадра для `lib/widgets/cradle_scene.dart`.

Голова малыша — риг (как в игровой), лежит щекой к подушке: поворот 40°
против часовой вокруг шеи (заказчик 02.12, из трёх проб 32/40/50°).
"""
import argparse
import json
import math
import pathlib
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import webp_asset  # noqa: E402  (слои приложения — WebP без потерь, 12.12)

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
# Голова — на прежнем месте и в прежнем размере (172 px, шея (446, 994)):
# капюшон уходит под одеяло. Подъём на 16 px и 92 % (02.12) отменён —
# вылез срез капюшона и кусок подушки слева (заказчик 02.12, IMG_3338–3339).
# Рот при зевке открывает складка отворота (MOUTH_TUCK).
HEAD_LIFT = 0.0
HEAD_SCALE = 1.0
HEAD_NECK = (NECK[0], NECK[1] - HEAD_LIFT)
FEET = (668.0, 1040.0)
HUMP = 54.0
HUMP_ACROSS = 70.0
SHOULDER_SHIFT = 8.0

# Складка под ртом (кадр): при зевке рот уходил под отворот наполовину
# (заказчик 02.12, IMG_3338). Отворот под ртом плавно опускается — будто
# подбородок прижал ткань; скрутка края сохраняется, ниже по простынке
# складка сходит на нет за MOUTH_TUCK_SPAN. Рот при зевке (съёмка
# `?baby_probe=cradle_bare`, телефон и планшет) — x 432–460, y 977–1001;
# срез капюшона (y 1013+) остаётся под одеялом.
MOUTH_TUCK = (446.0, 990.0)
# Подушка под головой (кадр). В картинке ElevenLabs она меньше головы:
# голова закрывала её почти всю, слева у ушка торчал серый пушистый кусок
# (заказчик 02.12, IMG_3339: «кусок подушки что ли? Не понятно»). Подушка
# вырезана матированием и увеличена от левого края (у бортика край на месте):
# уголок виден слева над ушком, край — справа у капюшона. Спереди остаются
# боковой бортик (левее PILLOW_FRONT_X) и отворот (CUFF).
PILLOW = [(298, 930), (330, 918), (420, 914), (440, 930), (452, 984), (420, 998),
          (380, 1012), (330, 1024), (300, 1024)]
PILLOW_ROI = (285, 895, 470, 1040)
PILLOW_SCALE = (1.45, 1.36)         # по x, по y
PILLOW_ANCHOR = (300.0, 985.0)
PILLOW_FRONT_X = 298
# Тень головы на подушке: свет слева сверху, как у самой подушки в картинке.
# Мягче и правее прежней (было 7/9 px, размытие 9, 0,32): левый уголок
# подушки остаётся белым.
SHADOW_OFFSET = (11, 10)
SHADOW_BLUR = 6
SHADOW_STRENGTH = 0.30
MOUTH_TUCK_DEPTH = 17.0
MOUTH_TUCK_SIGMA = 16.0
MOUTH_TUCK_SPAN = 50.0

# Верхняя кромка отворота простынки и одеяла.
CUFF = [(296, 1012), (330, 1003), (370, 995), (410, 990), (450, 985), (500, 979),
        (550, 974), (600, 972), (650, 973), (676, 976)]
CUFF_BOTTOM = [(676, 1215), (296, 1215)]

# Ось качания: середина между точками опоры полозьев (кадр). Колыбель
# качается в плоскости кадра — полозья видны дугами почти анфас.
PIVOT = (450.0, 1300.0)

# Где светлое дерево полозьев лежит на светлом полу, GrabCut и матирование
# брали пол вместе с полозом (при качании он ездил бы с колыбелью). Здесь —
# точно пол (обведено по увеличению ×7 с сеткой 5 px, 02.12).
FLOOR_POCKETS = [
    [(598, 1232), (649, 1232), (649, 1346), (598, 1350)],     # слева от передней правой ножки
    [(877, 1195), (926, 1195), (926, 1227), (908, 1229), (900, 1225), (890, 1225),
     (880, 1226), (877, 1226)],                                # над правым концом правого полоза
    [(118, 1172), (187, 1172), (187, 1203), (160, 1203), (145, 1204), (135, 1207),
     (128, 1212), (118, 1215)],                                # над левым концом левого полоза
]

# А здесь — точно колыбель: нижняя грань правого полоза у передней ножки
# уходит до линии касания (1394–1399 px), тень там мягкая — ни поиск тёмной
# линии, ни матирование её не брали (при подъёме полоза оставалась полоска).
CRADLE_EXTRA = [
    [(645, 1378), (706, 1378), (706, 1391), (695, 1393), (680, 1396), (665, 1398),
     (650, 1399), (645, 1398)],
]

# Верх правого полоза в просвете между правыми ножками: светлое дерево на
# светлом полу, маска давала «полочку» на 5–8 px выше кромки (кусочек пола
# ездил с полозом «ступенькой»). Здесь кромка — плавная кривая через точки,
# надёжно видные на увеличении ×5 (кадр), отклонение ≤ 3 px.
ROCKER_TOP_POINTS = [(720, 1304), (735, 1303), (750, 1297), (760, 1292), (815, 1276),
                     (825, 1270), (835, 1259), (842, 1248)]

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
    # Фон под тканью — пустая комната (подогнанная, empty_matched) внутри
    # CANOPY с мягким краем, снаружи — картинка как есть. Ткань вырезается
    # против именно этого фона: тогда слой поверх него даёт ровно исходник
    # и на мягком краю (раньше там проступала бледная рамка на полу).
    soft = cv2.GaussianBlur(region.astype(np.float32), (0, 0), 6 * scale)
    B = O * (1 - soft[..., None]) + empty * soft[..., None]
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
    a = np.where(soft > 0.01, a, 0)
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
    return layer, np.clip(B, 0, 255).astype(np.uint8)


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


def refine_mask(img, mask, scale):
    """Край колыбели — по самой картинке: матирование (pymatting, closed-form)
    в полосе ±8/12 px вокруг маски, «точно пол» — FLOOR_POCKETS. Потом без
    крапинок: мелкие дырки внутри закрыты, соринки снаружи убраны.

    Заказчик 02.12: «перед ножкой полоска», «нестыковка» — фон под колыбелью
    теперь меняется лишь на 2 px вокруг неё, и любой недобор или перебор
    края виден при качании."""
    from pymatting import estimate_alpha_cf          # python3 -m pip install pymatting
    h, w = mask.shape
    ell = lambda r: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))  # noqa: E731
    pockets = poly_mask((w, h), FLOOR_POCKETS, scale)
    extra = poly_mask((w, h), CRADLE_EXTRA, scale)
    m = (mask | extra) & ~pockets
    m = cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_OPEN, ell(3)) > 0
    fg = cv2.erode(m.astype(np.uint8), ell(int(8 * scale))) > 0
    bg = ~(cv2.dilate(m.astype(np.uint8), ell(int(12 * scale))) > 0) | pockets
    tri = np.full((h, w), 0.5)
    tri[fg | extra] = 1
    tri[bg & ~extra] = 0
    ys, xs = np.nonzero(~bg)
    y0, y1 = max(ys.min() - 8, 0), min(ys.max() + 8, h)
    x0, x1 = max(xs.min() - 8, 0), min(xs.max() + 8, w)
    alpha = np.zeros((h, w))
    alpha[y0:y1, x0:x1] = estimate_alpha_cf(img[y0:y1, x0:x1].astype(np.float64) / 255, tri[y0:y1, x0:x1])
    out = (alpha > 0.5).astype(np.uint8)
    out = cv2.morphologyEx(out, cv2.MORPH_OPEN, ell(2))
    out = cv2.morphologyEx(out, cv2.MORPH_CLOSE, ell(5))
    n, lab, st, _ = cv2.connectedComponentsWithStats((1 - out).astype(np.uint8), connectivity=4)
    for i in range(1, n):
        if st[i, cv2.CC_STAT_AREA] < 1500:
            out[lab == i] = 1
    n, lab, st, _ = cv2.connectedComponentsWithStats(out, connectivity=8)
    keep = np.zeros(out.shape, bool)
    for i in range(1, n):
        if st[i, cv2.CC_STAT_AREA] >= 1500:
            keep |= lab == i
    return (keep | extra) & ~pockets


def bigger_pillow(img, scale):
    """Картинка с подушкой крупнее (PILLOW_SCALE от PILLOW_ANCHOR).

    Подушка тёплая и пушистая, бортики голубые, простынка сиреневая —
    тримап по b − r, край — матирование (pymatting), цвет без фона
    (estimate_foreground_ml). Увеличенная подушка закрывает прежнюю целиком
    (масштаб от точки внутри неё), бортик слева и отворот — поверх."""
    from pymatting import estimate_alpha_cf, estimate_foreground_ml
    h, w = img.shape[:2]
    x0, y0, x1, y1 = [int(v * scale) for v in PILLOW_ROI]
    c = img[y0:y1, x0:x1].astype(np.float64) / 255
    sat = (c[..., 2] - c[..., 0]) * 255
    inside = np.asarray(_poly_img((x1 - x0, y1 - y0), [PILLOW], scale, (PILLOW_ROI[0], PILLOW_ROI[1]))) > 0
    fg = (sat < -16) & inside
    fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    fg = cv2.erode(fg, np.ones((7, 7), np.uint8)) > 0
    near = cv2.dilate(inside.astype(np.uint8), np.ones((15, 15), np.uint8)) > 0
    bg = cv2.erode(((sat > -4) | ~near).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    tri = np.full(c.shape[:2], 0.5)
    tri[fg] = 1
    tri[bg & ~fg] = 0
    alpha = estimate_alpha_cf(c, tri)
    # без соринок: слабое — ноль, только сама подушка (крупнейший кусок)
    alpha[alpha < 0.06] = 0
    n, lab, st, _ = cv2.connectedComponentsWithStats((alpha > 0).astype(np.uint8), connectivity=8)
    if n > 1:
        alpha[lab != 1 + int(np.argmax(st[1:, cv2.CC_STAT_AREA]))] = 0
    F = estimate_foreground_ml(c, alpha)
    sx, sy = PILLOW_SCALE
    ax, ay = PILLOW_ANCHOR[0] * scale - x0, PILLOW_ANCHOR[1] * scale - y0
    M = np.float32([[sx, 0, ax - sx * ax + x0], [0, sy, ay - sy * ay + y0]])
    pm = np.dstack([F * alpha[..., None], alpha]).astype(np.float32)
    big = np.clip(cv2.warpAffine(pm, M, (w, h), flags=cv2.INTER_CUBIC), 0, 1)
    front = np.asarray(_poly_img((w, h), [CUFF + CUFF_BOTTOM], scale), np.float64) / 255
    front[:, :int(PILLOW_FRONT_X * scale)] = 1
    a = big[..., 3] * (1 - front)
    out = img.astype(np.float64) / 255 * (1 - a[..., None]) + big[..., :3] * (1 - front)[..., None]
    return np.clip(out * 255 + 0.5, 0, 255).astype(np.uint8)


def _poly_img(size, polys, scale, origin=(0, 0)):
    im = Image.new('L', size, 0)
    for p in polys:
        ImageDraw.Draw(im).polygon([((x - origin[0]) * scale, (y - origin[1]) * scale) for x, y in p], fill=255)
    return im


def smooth_rocker_top(mask, scale):
    """Верх полоза в просвете — по ROCKER_TOP_POINTS: выше кривой (до 12 px)
    — пол, от кривой вниз до тела полоза — полоз."""
    xs = np.array([p[0] for p in ROCKER_TOP_POINTS], float)
    ys = np.array([p[1] for p in ROCKER_TOP_POINTS], float)
    c = np.polyfit(xs, ys, 3)
    out = mask.copy()
    for xf in np.arange(xs.min(), xs.max(), 1 / scale):
        x = int(round(xf * scale))
        top = int(round(np.polyval(c, xf) * scale))
        out[top - int(12 * scale):top, x] = False
        out[top:top + int(6 * scale), x] = True
    return out


def snap_rocker_bottoms(mask, img, scale):
    """Низ полозьев — до тёмной линии касания с полом включительно.

    GrabCut оставлял затенённую нижнюю кромку полоза (4–12 px) и тёмную
    линию под ней на полу; при качании они лежали на месте полоской
    (заказчик 02.12: «перед ножкой какая-то полоска»). По каждому столбцу
    полоза ищем под краем маски (до 18 px кадра) первую тёмную линию и
    доводим маску до неё."""
    h, w = mask.shape
    lum = img.astype(np.float32).mean(axis=2)
    rockers = poly_mask((w, h), ROCKERS, scale)
    reach = int(18 * scale)
    grow = np.zeros(w, np.int32)
    bottoms = np.full(w, -1, np.int32)
    for x in range(w):
        ys = np.nonzero(mask[:, x] & rockers[:, x])[0]
        if not len(ys):
            continue
        yb = ys.max()
        ref = np.median(lum[max(0, yb - int(6 * scale)):yb + 1, x])
        seg = lum[yb + 1:min(h, yb + 1 + reach), x]
        dark = np.nonzero(seg < 0.6 * ref)[0]
        if len(dark):
            bottoms[x] = yb
            grow[x] = dark[0] + 2                  # линия касания — тоже полоз
    # Без зубцов: длина добавки — медиана по соседним столбцам.
    ok = bottoms >= 0
    g = grow.astype(np.float32)
    k = max(3, int(5 * scale)) | 1
    med = np.array([np.median(g[max(0, x - k):x + k + 1][ok[max(0, x - k):x + k + 1]])
                    if ok[x] else 0 for x in range(w)])
    out = mask.copy()
    for x in np.nonzero(ok)[0]:
        out[bottoms[x] + 1:bottoms[x] + 1 + int(round(med[x])), x] = True
    return out


def toy_mask(img, scale, cradle):
    """Вязаный мишка на полу — по фактуре: петли вязки дают мелкую рябь,
    гладкое дерево — нет (по цвету мишка и пол похожи, GrabCut брал пол).
    Всё тонкое (тень у полоза, швы досок) срезается, у колыбели (ближе
    10 px источника) — тоже: слой мишки лежит поверх колыбели, и кусок пола
    в нём закрыл бы полоз тёмной полоской (заказчик 02.12)."""
    h, w = img.shape[:2]
    poly = poly_mask((w, h), [TOY], scale)
    g = cv2.cvtColor(img, cv2.COLOR_RGB2GRAY).astype(np.float32)
    energy = cv2.GaussianBlur(np.abs(g - cv2.GaussianBlur(g, (0, 0), 1.5)), (0, 0), 2.5)
    ell = lambda r: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))  # noqa: E731
    near = cv2.dilate(poly.astype(np.uint8), ell(12)) > 0
    core = cv2.erode(poly.astype(np.uint8), ell(20)) > 0
    ring = near & ~(cv2.dilate(poly.astype(np.uint8), ell(4)) > 0)
    thr = (np.percentile(energy[core], 10) + np.percentile(energy[ring], 90)) / 2
    m = (energy > thr) & near & ~(cv2.dilate(cradle.astype(np.uint8), ell(10)) > 0)
    m = cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_OPEN, ell(6)) > 0
    n, lab, stats, _ = cv2.connectedComponentsWithStats(m.astype(np.uint8))
    if n > 1:
        m = lab == (1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA])))
    flood = m.astype(np.uint8).copy()
    cv2.floodFill(flood, np.zeros((h + 2, w + 2), np.uint8), (0, 0), 2)
    m = m | (flood == 0)                                     # без дырок внутри
    return cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_CLOSE, ell(4)) > 0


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


def tuck_field(h, w, scale):
    """Насколько опущена ткань у рта (px источника): MOUTH_TUCK."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    gx = np.exp(-((xx - MOUTH_TUCK[0] * scale) / (MOUTH_TUCK_SIGMA * scale)) ** 2)
    wy = np.clip(1 - (yy - MOUTH_TUCK[1] * scale) / (MOUTH_TUCK_SPAN * scale), 0, 1)
    return MOUTH_TUCK_DEPTH * scale * gx * wy


def lifted_blanket(img, scale, face_center, face_r):
    """Одеяло с отворотом, приподнятое горбиком тельца (RGBA)."""
    h, w = img.shape[:2]
    D = hump_field(h, w, scale, face_center, face_r)
    m0 = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m0).polygon([(x * scale, y * scale) for x, y in CUFF + CUFF_BOTTOM], fill=255)
    m0 = np.asarray(m0.filter(ImageFilter.GaussianBlur(1.0 * scale)), dtype=np.float64) / 255
    yy, xx = np.mgrid[0:h, 0:w]
    # Горбик тельца поднимает ткань, складка у рта опускает отворот.
    sy = np.clip(yy + D - tuck_field(h, w, scale), 0, h - 1.001)
    y0 = np.floor(sy).astype(int)
    f = (sy - y0)[..., None]
    a = img.astype(np.float64)
    lifted = a[y0, xx] * (1 - f) + a[y0 + 1, xx] * f
    m = m0[y0, xx] * (1 - f[..., 0]) + m0[y0 + 1, xx] * f[..., 0]
    gy = np.gradient(D, axis=0)
    gx = np.gradient(D, axis=1)
    top = np.clip(D / (HUMP * scale), 0, 1)
    shade = 1 + 0.08 * top - 0.55 * np.clip(gy, 0, None) / (HUMP * scale) * 12 \
        + 0.25 * np.clip(-gx, 0, None) / (HUMP * scale) * 6
    lifted *= np.clip(shade, 0.72, 1.12)[..., None]
    return np.dstack([np.clip(lifted, 0, 255), m * 255]).astype(np.uint8)


def head_geometry(width=HEAD_WIDTH):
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
    s = width / wcrop                         # px кадра на px съёмки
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
    hg = head_geometry(HEAD_WIDTH * HEAD_SCALE)
    # Центр мордочки для горбика одеяла — от прежней головы: одеяло и
    # тельце под ним не меняются.
    hb = head_geometry(HEAD_WIDTH)
    fv = rot((hb['face_box'][0] - hb['neck_box'][0], hb['face_box'][1] - hb['neck_box'][1]), HEAD_ANGLE)
    face = ((NECK[0] + fv[0]) * scale, (NECK[1] + fv[1]) * scale)

    mask = smooth_rocker_top(refine_mask(src, snap_rocker_bottoms(cradle_mask(src, scale), src, scale), scale), scale)
    # Край колыбели — чёткий: в покое слой даёт ровно исходник (смешанные
    # пиксели края — уже в нём), при повороте приложение само сглаживает край
    # на пиксель. Размытый край смешивался с заливкой под ним — тонкий контур.
    alpha = mask.astype(np.float32)

    # Балдахин — свой слой; фон за ним — пустая комната.
    empty = np.asarray(Image.open(SRC / 'room_empty.png').convert('RGB'))
    bm = empty_matched(src, empty, mask)
    canopy, room0 = canopy_layer(src, bm, scale, mask)
    cys, cxs = np.nonzero(canopy[..., 3] > 2)
    kx0, ky0, kx1, ky1 = cxs.min(), cys.min(), cxs.max() + 1, cys.max() + 1
    webp_asset.save(Image.fromarray(canopy).crop((kx0, ky0, kx1, ky1)),
                    ROOT / 'assets/rooms/bedroom/canopy.webp')
    write_follow_dart(follow_weights(mask, scale, (kx0, ky0, kx1, ky1)))
    # Комната без колыбели (видна только узкой полосой у края при качании).
    # Дыра — колыбель и 2 px вокруг: в покое всё вокруг —
    # исходная картинка, с настоящими досками и тенями (заказчик 02.12:
    # «за ножкой нестыковка плитки» — полоса 14 px вокруг колыбели была
    # заливкой и видна даже в покое). Стена в дыре — из пустой комнаты, пол —
    # вдоль досок.
    hole = cv2.dilate(mask.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    toy = toy_mask(src, scale, mask)
    room = fill_hole(room0, bm, hole, scale, keep_out=cv2.dilate(toy.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0)
    # Картинка ElevenLabs чуть выше кадра 9:16 (1536 × 2752): фон в том же
    # масштабе, что и слои (px источника / scale), лишнее снизу (14 px кадра
    # ковра) отрезается. Раньше фон сжимался по высоте отдельно и у пола
    # съезжал от колыбели и мишки на ~11 px — край полоза и тень на фоне
    # лежали не под ними (заказчик 02.12: «полоска», «нестыковка»).
    Image.fromarray(room).resize((FW, round(H / scale)), Image.LANCZOS).crop((0, 0, FW, FH)).save(
        ROOT / 'assets/rooms/bedroom_cradle.jpg', quality=90, optimize=True, progressive=True)

    # Слои колыбели — одна рамка (кадр): колыбель и одеяльце.
    ys, xs = np.nonzero(alpha > 0.01)
    bx0, by0 = max(xs.min() - 4, 0), max(ys.min() - 4, 0)
    bx1, by1 = min(xs.max() + 5, W), min(ys.max() + 5, H)
    # Слой колыбели и одеяльце — с подушкой крупнее (фон и балдахин — по исходнику).
    csrc = bigger_pillow(src, scale)
    cradle = np.dstack([csrc, (alpha * 255).astype(np.uint8)])
    cradle[alpha <= 0.002, :3] = 0              # прозрачное — без цвета: файл меньше
    # Тень головы на подушке — в слое колыбели (голова от колыбели не отходит).
    shadow = head_shadow(src.shape, scale, hg)
    sa = np.asarray(shadow.getchannel('A')).astype(np.float32) * alpha
    shadow.putalpha(Image.fromarray(sa.astype(np.uint8)))
    cradle_img = Image.fromarray(cradle)
    cradle_img = Image.alpha_composite(cradle_img, shadow)
    webp_asset.save(cradle_img.crop((bx0, by0, bx1, by1)), ROOT / 'assets/rooms/bedroom/cradle.webp')
    blanket = lifted_blanket(csrc, scale, face, hb['face_r'] * scale)
    blanket[..., 3] = (blanket[..., 3].astype(np.float32) * np.clip(alpha * 1.0, 0, 1)).astype(np.uint8)
    blanket[blanket[..., 3] == 0, :3] = 0
    webp_asset.save(Image.fromarray(blanket).crop((bx0, by0, bx1, by1)),
                    ROOT / 'assets/rooms/bedroom/cradle_blanket.webp')

    # Мишка на полу — поверх колыбели: полоз при качании уходит за него.
    ta = cv2.GaussianBlur(toy.astype(np.float32), (0, 0), 0.7 * scale)
    tys, txs = np.nonzero(ta > 0.01)
    tx0, ty0, tx1, ty1 = txs.min() - 2, tys.min() - 2, txs.max() + 3, tys.max() + 3
    toy_img = np.dstack([src, (ta * 255).astype(np.uint8)])
    toy_img[ta <= 0.002, :3] = 0
    webp_asset.save(Image.fromarray(toy_img).crop((tx0, ty0, tx1, ty1)),
                    ROOT / 'assets/rooms/bedroom/cradle_toy.webp')

    box = (bx0 / scale / FW, by0 / scale / FH, (bx1 - bx0) / scale / FW, (by1 - by0) / scale / FH)
    side = hg['side']
    head_left = HEAD_NECK[0] - hg['neck_box'][0]
    head_top = HEAD_NECK[1] - hg['neck_box'][1]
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
        # Рот (складка у рта) — в долях слоя одеяльца: здесь одеяльце не дышит.
        'mouth_in_cradle': [round((MOUTH_TUCK[0] * scale - bx0) / (bx1 - bx0), 5),
                            round((MOUTH_TUCK[1] * scale - by0) / (by1 - by0), 5)],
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
    left = HEAD_NECK[0] * scale - nb[0]
    top = HEAD_NECK[1] * scale - nb[1]
    big.paste(sil, (int(round(left)), int(round(top))))
    big = big.rotate(HEAD_ANGLE, resample=Image.BICUBIC, center=(HEAD_NECK[0] * scale, HEAD_NECK[1] * scale))
    big = ImageChops_offset(big, int(SHADOW_OFFSET[0] * scale), int(SHADOW_OFFSET[1] * scale))
    big = big.filter(ImageFilter.GaussianBlur(SHADOW_BLUR * scale)).point(lambda v: int(v * SHADOW_STRENGTH))
    sh = Image.new('RGBA', (W, H), (40, 45, 70, 0))
    sh.putalpha(big)
    return sh


def ImageChops_offset(im, dx, dy):  # noqa: N802
    out = Image.new(im.mode, im.size, 0)
    out.paste(im, (dx, dy))
    return out


if __name__ == '__main__':
    main()
