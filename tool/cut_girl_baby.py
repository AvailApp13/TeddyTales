"""Малышка девочки (стадии 1–2) под головой Rive-рига: тело и лапки с
бутылочкой из листа ElevenLabs, вариант №1 (заказчик 12.12: «Вариант №1»).

    UX_URL=http://127.0.0.1:8160/TeddyTales/ \
        python3 tool/cut_girl_baby.py capture <папка кадров>   # замер головы рига
    python3 -I tool/cut_girl_baby.py measure <папка кадров>
    python3 -I tool/cut_girl_baby.py matte   # вырезка фигур из ячеек листа
    python3 -I tool/cut_girl_baby.py cut     # картинки приложения

Лист: ElevenLabs, схема `VJPCB3tlIZnGwBFh5tER`, Gemini 3 Pro Image, 21:9,
4K, генерация `LFMzS0vSUKbMfgLW1m4C` (образцы — оригинал девочки IMG_3218
и листы мальчика D №4, B №2 как образец позы). Сам лист (17 МБ) в
репозиторий не кладём — он в истории ElevenLabs; здесь две его ячейки
(1267 × 1344, ряд 1): `v1_sit_front.png` (сидит анфас) и
`v1_bottle_at_mouth.png` (бутылочка у рта) — `assets_src/rive/girl/baby/`.

Приём — как у малыша мальчика (`tool/cut_baby_body.py`, `docs/baby-stage.md`):
голова — риг девочки без тела, под ней — тело из листа, своя голова листа
убрана, под подбородком — ворот кофточки, цвет подогнан под риг.

capture — голова рига девочки без тела в готовой веб-сборке: девочка-
«ребёнок» на кухне — это голова рига без тела (`KitchenBear`, headOnly), как
у малыша. Стенд `tool/ux_test` (новый гость, плитка «Мальчик / Девочка»)
снимает пиксели холста Rive (`toDataURL`, с прозрачностью — без фона и без
кофточки под головой): 45 кадров покоя и 45 кадров с реакциями на касание.

measure — кадры → артборд 1024 (артборд вписан в холст по меньшей стороне,
прижат к низу): глаза, рот, низ головы по x (самое высокое положение — в
покое и во всех кадрах), «закрывает всегда» в покое, объединение, мех →
`rig_head_girl.json`, `rig_always_girl.png`, `rig_union_girl.png`. Замер
12.12 (веб-сборка основной ветки): глаза (455; 416) и (567; 414) — там же,
где у мальчика; низ головы посередине 544–547; объединение x 268–761,
y 162–551.

matte — фигура без фона. Фон ячейки — студийный градиент (сверху
серо-сиреневый, снизу почти белый пол), мех белый, поэтому по яркости их у
пола не разделить: фон и пол — холодные (синий больше красного), мех,
кофточка, юбка, подошвы — тёплые или цветные. Модель фона — по строкам, по
полям ячейки слева и справа; ядро фигуры — по отличию от фона и по цвету;
GrabCut уточняет маску, край — матирование (pymatting, closed form) в
полосе ±6 px, цвет края — без примеси фона (`estimate_foreground_ml`).
Контактная тень у пола — отдельной картинкой (насколько пол под фигурой
темнее фона в той же строке).

cut — картинки в рамки Dart (как у мальчика, числа там общие):

1. Ячейка → артборд головы: середина глаз листа — на середину глаз рига,
   без поворота. Масштаб — такой, чтобы ступни встали туда же, где у
   малыша мальчика (`BabyBody.sitFeet`, артборд y 941): у сидящей девочки
   на листе ноги длиннее в мерах глаз (5,15 расстояния между глазами от
   глаз до ступней против 4,72 у мальчика на листе D), по глазам тело
   вышло бы на 4 % крупнее и ниже — и места малыша (пар, подгузник,
   облачко) разошлись бы с мальчиком. Голова рига по ТЗ у малыша и так
   крупная.
2. Своя голова листа убрана — всё выше линии шеи (дуга подбородка над
   воротом кофточки, снята по увеличенным кадрам).
3. Под подбородком — ворот кофточки: от ворота листа вверх до самого
   высокого положения низа головы рига (замер `rig_head_girl.json`) и ещё
   на запас — ткань кофточки (цвет столбца у ворота, мелкое зерно); по
   бокам — наискось, линией плеча. Голова рига закрывает его целиком; если
   голова приподнимется, под ней — ворот, а не просвет.
4. Цвет: мех — к меху рига (замер в браузере, без света кухни), кофточка —
   к кофточке «ребёнка» девочки, юбка и подошвы — как на листе.
5. Лапки с бутылочкой (ячейка «бутылочка у рта») — в рамку бутылочки
   мальчика (`KitchenBaby.bottleBox`, начало — соска), в тот же наклон
   (`KitchenBaby.sheetTilt`): бутылочка у девочки та же, что у мальчика
   (`bottle.webp`), лапки — её собственные (заказчик 14.10: лапы девочки —
   только её, не перекрашенные мальчиковые). Левая лапка — за бутылочкой
   (где её закрывала бутылочка листа — мех), правая — перед ней; рукава
   продолжены вниз — уходят за кромку стола.

Только своя обработка (numpy, OpenCV, SciPy, pymatting), без генераций.
"""
import json
import math
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import webp_asset  # noqa: E402  (слои приложения — WebP без потерь, 12.12)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'assets_src/rive/girl/baby')
NURSERY = os.path.join(ROOT, 'assets/rooms/nursery')
KITCHEN = os.path.join(ROOT, 'assets/rooms/kitchen')
SIT_CELL = os.path.join(SRC, 'v1_sit_front.png')
BOTTLE_CELL = os.path.join(SRC, 'v1_bottle_at_mouth.png')
RIG_JSON = os.path.join(SRC, 'rig_head_girl.json')

UP = 1.1  # пикселей картинки на единицу артборда (как у мальчика)
SIT_BOX = (180, 430, 980, 1020)          # BabyBody.sitBox
BOTTLE_BOX = (-230, -90, 230, 380)       # KitchenBaby.bottleBox
SIT_FEET = 941                           # BabyBody.sitFeet
SHEET_TILT = 22.0                        # KitchenBaby.sheetTilt, °

# --- ячейки листа (px ячейки 1267 × 1344) -----------------------------------
SIT_EYES = ((564, 574), (689, 572))
BOTTLE_EYES = ((562, 567), (686, 568))
FIG_BOX = (230, 60, 1060, 1260)          # где фигура (с запасом)
MARGIN = 140                             # поля ячейки слева и справа — фон
# Пол на листе: ниже этой линии — пол и тень (снята по увеличенным кадрам с
# контрастом: низ стоп — тёмная линия касания, между стопами — тень под
# телом, по бокам — пол под подолом). y по x, px ячейки.
SIT_FLOOR = [(200, 1095), (364, 1095), (370, 1125), (377, 1155), (390, 1175), (410, 1183),
             (450, 1189), (500, 1189), (540, 1184), (565, 1172), (578, 1156), (590, 1147),
             (680, 1147), (690, 1156), (705, 1172), (730, 1182), (780, 1187), (830, 1186),
             (860, 1178), (876, 1163), (884, 1140), (890, 1112), (895, 1095), (1067, 1095)]
SIT_FEET_Y = 1189                        # низ ступней на листе

# Линия шеи сидящей: ниже — тело, выше — голова листа (убирается); y по x.
SIT_NECK = [(250, 694), (467, 694), (505, 717), (555, 728), (605, 731),
            (655, 732), (705, 726), (742, 712), (780, 694), (1050, 694)]

# Лапки ячейки «бутылочка у рта» — многоугольники (px ячейки), бутылочка —
# своя маска; ось бутылочки листа: соска → донышко.
PAW_L = [(386, 712), (398, 700), (412, 694), (428, 688), (450, 684), (480, 682),
         (510, 685), (532, 692), (545, 705), (548, 760), (545, 800), (532, 830),
         (505, 842), (470, 846), (440, 846), (415, 842), (398, 830), (388, 800),
         (384, 750)]
PAW_R = [(652, 708), (665, 692), (690, 684), (730, 682), (770, 686), (800, 692),
         (830, 706), (843, 740), (843, 800), (835, 830), (815, 840), (780, 842),
         (740, 838), (700, 834), (672, 826), (658, 805), (652, 760)]
BOTTLE_NIPPLE = (625, 650)
BOTTLE_BOTTOM = (560, 870)
BOTTLE_POLY = [(605, 640), (640, 640), (662, 700), (660, 760), (640, 860), (600, 880),
               (555, 885), (515, 870), (500, 820), (505, 760), (540, 700), (590, 660)]
SLEEVE_DOWN = 150
EDGE_SOFT = 1.2

# Ворот под подбородком: запас над самым высоким низом головы рига, ед.
COLLAR_OVER = 14
WING_SLOPE = 0.85


def load_rgb(path):
    return np.asarray(Image.open(path).convert('RGB')).astype(np.float64)


def load_rgba(path):
    return np.asarray(Image.open(path).convert('RGBA')).astype(np.float64)


def save_rgba(arr, path):
    """`.webp` — картинка приложения, без потерь (`tool/webp_asset.py`,
    12.12); `.png` — исходники в `assets_src/`."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    webp_asset.save(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA'), path)


def interp(points, xs):
    px, py = zip(*points)
    return np.interp(xs, px, py)


def refine_eyes(rgb, guess, r=40):
    out = []
    lum = rgb.mean(2)
    for gx, gy in guess:
        win = lum[gy - r:gy + r, gx - r:gx + r] < 50
        lab, n = ndimage.label(win)
        if not n:
            out.append((float(gx), float(gy)))
            continue
        sizes = ndimage.sum(win, lab, range(1, n + 1))
        cy, cx = ndimage.center_of_mass(lab == int(np.argmax(sizes)) + 1)
        out.append((gx - r + cx, gy - r + cy))
    return out


# ============================================================ замер головы

def capture(out):
    import base64
    import io
    import time
    sys.path.insert(0, os.path.join(ROOT, 'tool', 'ux_test'))
    import ux
    os.makedirs(out, exist_ok=True)
    u = ux.open('large', dpr=2)
    try:
        u.start_guest('Тест')
        u.go_room('play')
        u.set_hero_via_tile('girl')
        u.sleep(2)
        u.go_room('kitchen')
        u.sleep(5)
        js = "() => { const c = document.querySelector('canvas[id^=_rr_]'); " \
             "return c ? c.toDataURL('image/png') : null; }"
        frames = []
        for i in range(90):
            if i in (45, 62, 78):
                u.tap_bear(512, 330)        # реакция на касание — ход головы
            url = u.page.evaluate(js)
            im = Image.open(io.BytesIO(base64.b64decode(url.split(',')[1]))).convert('RGBA')
            im.save(os.path.join(out, 'c%03d.png' % i))
            frames.append({'i': i, 'kind': 'idle' if i < 45 else 'emo'})
            time.sleep(0.12)
        with open(os.path.join(out, 'meta.json'), 'w', encoding='utf-8') as f:
            json.dump({'frames': frames, 'canvas': u.bear_canvas()}, f, indent=1)
    finally:
        u.close()
    print('кадров', len(frames), '→', out)


def measure(d):
    art = 1024
    with open(os.path.join(d, 'meta.json'), encoding='utf-8') as f:
        meta = json.load(f)
    xs = np.arange(art)
    ys = np.arange(art)
    masks, kinds, bottoms, eyes_all, mouth_all, fur = [], [], [], [], [], []
    for fr in meta['frames']:
        im = load_rgba(os.path.join(d, 'c%03d.png' % fr['i'])).astype(np.float32)
        h, w = im.shape[:2]
        k = min(h, w) / art
        ox, oy = (w - art * k) / 2, h - art * k
        gx, gy = np.meshgrid((ox + xs * k).astype(np.float32), (oy + ys * k).astype(np.float32))
        a_img = cv2.remap(im, gx, gy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT,
                          borderValue=0).astype(np.float64)
        a = a_img[..., 3] / 255
        m = a > 0.5
        masks.append(m)
        kinds.append(fr['kind'])
        bottoms.append(np.where(m.any(0), art - 1 - np.argmax(m[::-1], axis=0), -1))
        rgb = a_img[..., :3] / np.maximum(a[..., None], 1e-3)
        lum = rgb.mean(2)
        inner = ndimage.binary_erosion(m, iterations=6)
        if fr['kind'] != 'idle':
            continue
        band = inner & (ys[:, None] > 390) & (ys[:, None] < 440) & (lum < 60)
        lab, n = ndimage.label(band)
        if n >= 2:
            sz = ndimage.sum(band, lab, range(1, n + 1))
            top2 = np.argsort(sz)[::-1][:2]
            eyes_all.append(sorted([ndimage.center_of_mass(lab == j + 1)[::-1] for j in top2]))
        low = inner & (ys[:, None] > 478) & (ys[:, None] < 530) & \
            (np.abs(xs[None, :] - 512) < 40) & (lum < 110)
        yy, xx = np.nonzero(low)
        if len(yy) > 10:
            mouth_all.append((float(np.median(xx)), float(yy.min())))
        sat = rgb.max(2) - rgb.min(2)
        fz = inner & (ys[:, None] > 300) & (ys[:, None] < 520) & (sat < 18) & (lum > 180)
        fur.append(np.median(rgb[fz], axis=0))
    stack = np.array(masks)
    idle = np.array([k == 'idle' for k in kinds])
    always = stack[idle].all(0)
    union = stack.any(0)
    b = np.array(bottoms, dtype=np.float64)
    b[b < 0] = np.nan
    with np.errstate(all='ignore'):
        low_idle = np.nanmin(b[idle], axis=0)
        low_all = np.nanmin(b, axis=0)
        low_max = np.nanmax(b, axis=0)
    e = np.median(np.array(eyes_all), axis=0)
    eyes = [[float(e[0][0]), float(e[0][1])], [float(e[1][0]), float(e[1][1])]]
    centre = int(round((eyes[0][0] + eyes[1][0]) / 2))
    c = b[idle][:, centre - 3:centre + 4].mean(1)
    uy, ux_ = np.nonzero(union)
    data = {
        'source': 'веб-сборка основной ветки 12.12: девочка-«ребёнок» на кухне — голова рига без '
                  'тела; пиксели холста Rive (toDataURL), %d кадров: %d покой, %d с реакциями на '
                  'касание (tool/cut_girl_baby.py capture / measure)' % (
                      len(masks), int(idle.sum()), int((~idle).sum())),
        'frames': len(masks),
        'eyes': eyes,
        'mouth_top': [float(v) for v in np.median(np.array(mouth_all), axis=0)] if mouth_all else None,
        'union_box': [int(ux_.min()), int(uy.min()), int(ux_.max()) + 1, int(uy.max()) + 1],
        'chin_min': {str(x): float(low_idle[x]) for x in range(art) if not math.isnan(low_idle[x])},
        'chin_min_all': {str(x): float(low_all[x]) for x in range(art) if not math.isnan(low_all[x])},
        'chin_max_all': {str(x): float(low_max[x]) for x in range(art) if not math.isnan(low_max[x])},
        'fur': [float(v) for v in np.median(fur, axis=0)],
        'chin_centre_range': [float(np.nanmin(c)), float(np.nanmax(c))],
    }
    with open(RIG_JSON, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    Image.fromarray((always * 255).astype(np.uint8)).save(
        os.path.join(SRC, 'rig_always_girl.png'), optimize=True)
    Image.fromarray((union * 255).astype(np.uint8)).save(
        os.path.join(SRC, 'rig_union_girl.png'), optimize=True)
    print('кадров', len(masks), 'глаза', np.round(eyes, 1).tolist(), 'мех', np.round(data['fur'], 1).tolist())
    print('низ головы посередине', data['chin_centre_range'], 'объединение', data['union_box'])


# ============================================================ вырезка фигуры

def background(rgb):
    """Фон ячейки: по строкам — линейно между полями слева и справа."""
    h, w = rgb.shape[:2]
    left = np.median(rgb[:, 20:MARGIN], axis=1)
    right = np.median(rgb[:, w - MARGIN:w - 20], axis=1)
    left = ndimage.gaussian_filter1d(left, 6, axis=0)
    right = ndimage.gaussian_filter1d(right, 6, axis=0)
    t = (np.arange(w) - MARGIN / 2) / (w - MARGIN)
    t = np.clip(t, 0, 1)[None, :, None]
    return left[:, None, :] * (1 - t) + right[:, None, :] * t


def matte(path, name, floor_line):
    """Фигура без фона + контактная тень. → `<name>_cut.png`, `<name>_shadow.png`."""
    import pymatting
    rgb = load_rgb(path)
    h, w = rgb.shape[:2]
    bg = background(rgb)
    diff = np.sqrt(((rgb - bg) ** 2).sum(2))
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    br, bgc = b - r, b - g
    bgbr = bg[..., 2] - bg[..., 0]
    lum = rgb.mean(2)
    bl = bg.mean(2)
    x0, y0, x1, y1 = FIG_BOX
    inside = np.zeros((h, w), bool)
    inside[y0:y1, x0:x1] = True
    # тёплое или цветное — фигура (мех чуть желтее, фон и пол — сиреневые)
    warm = (br < bgbr - 7) | (np.abs(g - r) > 18) | (r - b > 6)
    sure_fg = inside & ((diff > 34) | (warm & (diff > 6)))
    sure_fg = ndimage.binary_opening(sure_fg, iterations=2)
    # фон: поля, а у пола — холодное и не темнее фона (тень — темнее)
    yy = np.arange(h)[:, None]
    floor = yy > interp(floor_line, np.arange(w))[None, :] + 1
    sure_bg = ~inside | ((diff < 7) & (br >= bgbr - 3)) | floor
    mask = np.full((h, w), cv2.GC_PR_BGD, np.uint8)
    mask[inside] = cv2.GC_PR_FGD
    mask[sure_bg] = cv2.GC_BGD
    mask[sure_fg] = cv2.GC_FGD
    bgdm = np.zeros((1, 65), np.float64)
    fgdm = np.zeros((1, 65), np.float64)
    cv2.grabCut(rgb.astype(np.uint8), mask, None, bgdm, fgdm, 6, cv2.GC_INIT_WITH_MASK)
    fig = (mask == cv2.GC_FGD) | (mask == cv2.GC_PR_FGD)
    lab, n = ndimage.label(fig)
    if n:
        sizes = ndimage.sum(fig, lab, range(1, n + 1))
        fig = lab == int(np.argmax(sizes)) + 1
    fig = ndimage.binary_fill_holes(fig)
    # пол под ступнями и между ними — не фигура (белый, но холодный)
    fig &= ~floor
    fig = ndimage.binary_opening(fig, iterations=2)
    lab, n = ndimage.label(fig)
    if n:
        sizes = ndimage.sum(fig, lab, range(1, n + 1))
        fig = lab == int(np.argmax(sizes)) + 1
    # трикарта и матирование края
    tri = np.zeros((h, w))
    tri[ndimage.binary_dilation(fig, iterations=6)] = 0.5
    tri[ndimage.binary_erosion(fig, iterations=6)] = 1.0
    img = rgb / 255
    cy0, cy1 = max(0, y0 - 10), min(h, y1 + 10)
    cx0, cx1 = max(0, x0 - 10), min(w, x1 + 10)
    sub_img = img[cy0:cy1, cx0:cx1]
    sub_tri = tri[cy0:cy1, cx0:cx1]
    alpha_sub = pymatting.estimate_alpha_cf(sub_img, sub_tri)
    fg_sub = pymatting.estimate_foreground_ml(sub_img, alpha_sub)
    alpha = np.zeros((h, w))
    alpha[cy0:cy1, cx0:cx1] = alpha_sub
    fg = img.copy()
    fg[cy0:cy1, cx0:cx1] = fg_sub
    alpha = np.clip(alpha, 0, 1)
    # полупрозрачное внутри — непрозрачно
    core = ndimage.binary_erosion(alpha > 0.5, iterations=3)
    alpha = np.where(core, 1.0, alpha)
    # мелкий мусор вне фигуры
    alpha[alpha < 0.04] = 0
    lab, n = ndimage.label(alpha > 0.04)
    if n > 1:
        sizes = ndimage.sum(alpha > 0.04, lab, range(1, n + 1))
        keep = lab == int(np.argmax(sizes)) + 1
        alpha = np.where(keep, alpha, 0)
    cut = np.dstack([fg * 255, alpha * 255])
    save_rgba(cut, os.path.join(SRC, name + '_cut.png'))
    # тень: насколько пол темнее фона (под фигурой и рядом)
    dark = np.clip((bl - lum) / np.maximum(bl, 1), 0, 1)
    sh = np.clip(dark * 1.8, 0, 0.45) * (1 - alpha)
    # только у самого пола: от линии пола до 50 px ниже
    fl = interp(floor_line, np.arange(w))[None, :]
    yy2 = np.arange(h)[:, None]
    near = (yy2 >= fl - 30) & (yy2 <= fl + 50)
    sh = np.where(near, sh, 0)
    sh = ndimage.gaussian_filter(sh, 3.0)
    shadow = np.zeros((h, w, 4))
    shadow[..., 3] = sh * 255
    save_rgba(shadow, os.path.join(SRC, name + '_shadow.png'))
    print(f'{name}: фигура {int((alpha > 0.5).sum())} px, край {int(((alpha > 0.04) & (alpha < 0.96)).sum())} px')
    return cut


def matte_all():
    matte(SIT_CELL, 'v1_sit_front', SIT_FLOOR)
    # у бутылочки нужны только лапки и бутылочка — пол там не важен
    matte(BOTTLE_CELL, 'v1_bottle_at_mouth', [(0, 1120), (1267, 1120)])


# ============================================================ картинки

def rig():
    with open(RIG_JSON, encoding='utf-8') as f:
        data = json.load(f)
    always = np.asarray(Image.open(os.path.join(SRC, 'rig_always_girl.png')).convert('L')) > 127
    return data, always


def canvas_matrix(box):
    return np.array([[UP, 0, -box[0] * UP], [0, UP, -box[1] * UP]])


def compose(a, b):
    return (np.vstack([a, [0, 0, 1]]) @ np.vstack([b, [0, 0, 1]]))[:2]


def warp(rgba, m, size):
    """Картинка по матрице 2×3 в холст size (w, h), альфа — premultiplied."""
    pre = rgba.copy()
    pre[..., :3] *= pre[..., 3:] / 255
    out = cv2.warpAffine(pre.astype(np.float32), m.astype(np.float32), size,
                         flags=cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    out = np.clip(out.astype(np.float64), 0, None)
    a = np.clip(out[..., 3:], 0, 255)
    out[..., :3] = np.where(a > 0.5, out[..., :3] / np.maximum(a, 1e-6) * 255, 0)
    out[..., 3:] = a
    return np.clip(out, 0, 255)


def feather(mask, sigma=EDGE_SOFT):
    soft = ndimage.gaussian_filter(mask.astype(np.float64), sigma)
    return np.clip((soft - 0.5) * 2, 0, 1)


def grain(shape, seed, sigma=3.0):
    return ndimage.gaussian_filter(np.random.default_rng(seed).normal(0, sigma, shape), 0.7)


def classes(rgb):
    """Доли: кофточка (зелёное), мех (белое, без цвета)."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    green = np.clip((g - r - 25) / 20, 0, 1) * np.clip((g - b - 10) / 15, 0, 1)
    sat = rgb.max(2) - rgb.min(2)
    fur = np.clip((22 - sat) / 10, 0, 1) * np.clip((rgb.mean(2) - 150) / 40, 0, 1)
    return green, fur


def recolor(rgba, fabric_gain, fur_gain):
    rgb = rgba[..., :3]
    green, fur = classes(rgb)
    gain = 1 + green[..., None] * (fabric_gain - 1) + fur[..., None] * (fur_gain - 1)
    out = rgba.copy()
    out[..., :3] = np.clip(rgb * gain, 0, 255)
    return out


def medians(rgba, mask):
    green, fur = classes(rgba[..., :3])
    solid = mask & (rgba[..., 3] > 240)
    return (np.median(rgba[..., :3][solid & (green > 0.9)], axis=0),
            np.median(rgba[..., :3][solid & (fur > 0.9)], axis=0))


# Кофточка «ребёнка» девочки в приложении (браузер, без света кухни; кадр
# игровой 12.12) — к ней подгоняется кофточка малышки.
FABRIC = (121.0, 182.0, 138.0)


def cell_to_art(eyes_cell, rig_eyes, feet_cell):
    """Ячейка → артборд: середина глаз → середина глаз рига, масштаб — чтобы
    низ ступней лёг на SIT_FEET (п. 1 описания)."""
    mid_c = np.mean(eyes_cell, axis=0)
    mid_a = np.mean(rig_eyes, axis=0)
    s = (SIT_FEET - mid_a[1]) / (feet_cell - mid_c[1])
    return np.array([[s, 0, mid_a[0] - s * mid_c[0]], [0, s, mid_a[1] - s * mid_c[1]]]), s


def smear_fill(rgba, source, target, seed):
    """Ровная ткань в target: цвет столбца — медиана кофточки source в своём
    столбце (полоса под воротом), сглаженная вдоль ворота, плюс зерно."""
    rgb = rgba[..., :3]
    h, w = source.shape
    idx = np.arange(w)
    base = np.median(rgb[source], axis=0)
    col = np.tile(base, (w, 1)).astype(np.float64)
    have = source.sum(0) > 3
    for x in np.nonzero(have)[0]:
        col[x] = np.median(rgb[source[:, x], x], axis=0)
    if have.any():
        for c in range(3):
            col[:, c] = np.interp(idx, idx[have], col[have, c])
    col = ndimage.gaussian_filter1d(col, 14 * UP, axis=0, mode='nearest')
    out = np.broadcast_to(col[None, :, :], (h, w, 3)) + grain((h, w), seed)[..., None]
    res = rgba.copy()
    t = target.astype(np.float64)[..., None]
    res[..., :3] = rgb * (1 - t) + out * t
    res[..., 3] = np.maximum(rgba[..., 3], target * 255)
    return res


def body(rig_data, always):
    cut = load_rgba(os.path.join(SRC, 'v1_sit_front_cut.png'))
    shadow = load_rgba(os.path.join(SRC, 'v1_sit_front_shadow.png'))
    eyes = refine_eyes(load_rgb(SIT_CELL), SIT_EYES)
    to_a, s = cell_to_art(eyes, rig_data['eyes'], SIT_FEET_Y)
    box = SIT_BOX
    size = (int((box[2] - box[0]) * UP), int((box[3] - box[1]) * UP))
    m = compose(canvas_matrix(box), to_a)
    img = warp(cut, m, size)
    sh = warp(shadow, m, size)
    h, w = img.shape[:2]
    ax = box[0] + (np.arange(w) + 0.5) / UP
    ay = box[1] + (np.arange(h) + 0.5) / UP
    print(f'сидит: глаза листа {np.round(eyes, 1).tolist()}, масштаб {s:.4f} ед./px '
          f'(по глазам было бы {math.hypot(*np.subtract(rig_data["eyes"][1], rig_data["eyes"][0])) / math.hypot(*np.subtract(eyes[1], eyes[0])):.4f})')

    # линия шеи в артборде
    pts = np.array(SIT_NECK, float)
    pa = pts @ to_a[:, :2].T + to_a[:, 2]
    neck_y = np.interp(ax, pa[:, 0], pa[:, 1])
    below = ay[:, None] >= neck_y[None, :]
    alpha = img[..., 3] / 255

    # низ головы рига: самое высокое положение (покой и реакции) и в покое
    def contour(key):
        d = {int(k): v for k, v in rig_data[key].items()}
        xs = np.array(sorted(d))
        return np.interp(ax, xs, [d[x] for x in xs], left=np.nan, right=np.nan)

    chin_all = contour('chin_min_all')
    chin_rest = contour('chin_min')
    ix = np.clip(np.round(ax).astype(int), 0, 1023)
    iy = np.clip(np.round(ay).astype(int), 0, 1023)
    alw = always[iy[:, None], ix[None, :]]
    alw = ndimage.binary_erosion(alw, iterations=int(3 * UP))

    # ворот: между концами дуги подбородка, от ворота листа вверх до самого
    # высокого низа головы и ещё на запас; выше низа покоя — только там, где
    # голова в покое закрывает всегда; по бокам — наискось, линией плеча
    ends = np.array([SIT_NECK[1], SIT_NECK[-2]], float) @ to_a[:, :2].T + to_a[:, 2]
    xl = int(np.searchsorted(ax, ends[0][0]))
    xr = int(np.searchsorted(ax, ends[1][0]))
    span = (np.arange(w) >= xl) & (np.arange(w) <= xr)
    top = np.where(np.isnan(chin_all), neck_y, chin_all) - COLLAR_OVER
    rest = np.where(np.isnan(chin_rest), neck_y, chin_rest)
    fill = span[None, :] & (ay[:, None] <= neck_y[None, :] + 2) & (ay[:, None] >= top[None, :]) & (
        (ay[:, None] >= rest[None, :] - 2) | alw)
    line = np.maximum(neck_y[xl] - WING_SLOPE * (ax - ax[xl]), neck_y[xr] - WING_SLOPE * (ax[xr] - ax))
    fill &= ay[:, None] >= line[None, :] - 0.0
    fill = ndimage.binary_closing(fill, iterations=2)

    # цвет: кофточка — к кофточке «ребёнка», мех — к меху рига
    d_fab, d_fur = medians(img, below & (alpha > 0.9))
    fabric_gain = np.array(FABRIC) / d_fab
    fur_gain = np.array(rig_data['fur']) / d_fur
    print(f'  кофточка листа {np.round(d_fab, 1)} → {FABRIC}; мех {np.round(d_fur, 1)} → '
          f'{np.round(rig_data["fur"], 1)}')
    kept = img.copy()
    kept[..., 3] = np.where(below, img[..., 3], 0)
    kept = recolor(kept, fabric_gain, fur_gain)
    green, _ = classes(kept[..., :3])
    near = below & (ay[:, None] >= neck_y[None, :] + 4) & (ay[:, None] <= neck_y[None, :] + 30) & \
        (kept[..., 3] > 240) & (green > 0.9)
    near = ndimage.binary_erosion(near, iterations=int(2 * UP))
    solid = fill | (below & (kept[..., 3] > 128))
    soft = ndimage.gaussian_filter(solid.astype(np.float64), 0.8 * UP)
    soft = np.where(below, 0, soft)
    out = smear_fill(kept, near, soft, seed=23)
    # основа ворота (12.12): верх кофточки — кофта рига (`tool/baby_collar.py`)
    save_rgba(out, os.path.join(SRC, 'baby_sit_base.webp'))
    import baby_collar
    baby_collar.apply(('girl',))
    save_rgba(sh, os.path.join(NURSERY, 'baby_sit_girl_shadow.webp'))
    ys_, xs_ = np.nonzero(out[..., 3] > 128)
    sx = box[0] + xs_ / UP
    sy = box[1] + ys_ / UP
    print(f'  тело x {sx.min():.0f}…{sx.max():.0f}, y {sy.min():.0f}…{sy.max():.0f}; '
          f'низ ≈ {np.percentile(sy, 99.8):.0f}; ворот посередине {np.interp(511, ax, neck_y):.0f}, '
          f'заливка {int(fill.sum())} px')
    return s


def bottle(rig_data, s):
    cut = load_rgba(os.path.join(SRC, 'v1_bottle_at_mouth_cut.png'))
    H, W = cut.shape[:2]
    rgb = cut[..., :3]
    # ось бутылочки листа: соска → донышко; наша — под углом SHEET_TILT
    n = np.array(BOTTLE_NIPPLE, float)
    v = np.subtract(BOTTLE_BOTTOM, BOTTLE_NIPPLE).astype(float)
    tilt = math.degrees(math.atan2(-v[0], v[1]))       # донышко влево — плюс
    turn = math.radians(SHEET_TILT - tilt)              # по часовой (y вниз)
    c, sn = math.cos(turn) * s, math.sin(turn) * s
    rot = np.array([[c, -sn, 0.0], [sn, c, 0.0]])
    rot[:, 2] = -rot[:, :2] @ n                          # соска → начало рамки
    size = (int((BOTTLE_BOX[2] - BOTTLE_BOX[0]) * UP), int((BOTTLE_BOX[3] - BOTTLE_BOX[1]) * UP))
    to_c = compose(canvas_matrix(BOTTLE_BOX), rot)
    print(f'бутылочка листа: наклон {tilt:.1f}°, повёрнута на {SHEET_TILT - tilt:+.1f}°, '
          f'длина {math.hypot(*v) * s:.0f} ед. (наша {197})')
    bmask = np.zeros((H, W), np.uint8)
    cv2.fillPoly(bmask, [np.array(BOTTLE_POLY, np.int32)], 1)
    bmask = bmask.astype(bool)
    fab_t = np.array(FABRIC)
    fur_t = np.array(rig_data['fur'])
    for side, poly in (('l', PAW_L), ('r', PAW_R)):
        pm = np.zeros((H, W), np.uint8)
        cv2.fillPoly(pm, [np.array(poly, np.int32)], 1)
        soft = feather(pm.astype(bool))
        pm = pm.astype(bool) & (cut[..., 3] > 10)
        paw = pm & ~bmask if side == 'l' else pm
        layer = cut.copy()
        layer[..., 3] = np.where(paw, cut[..., 3] * soft, 0)
        # рукав вниз: строка у низа лапки тянется вниз (уходит за кромку стола)
        rows = np.nonzero(paw.any(1))[0]
        y_end = rows.max()
        last = cut[y_end - 4].copy()
        last[:, 3] = np.where(paw[y_end - 4], last[:, 3] * soft[y_end - 4], 0)
        for yk in range(y_end - 3, min(H, y_end - 3 + SLEEVE_DOWN)):
            layer[yk] = last
        d_fab, d_fur = medians(layer, layer[..., 3] > 200)
        layer = recolor(layer, fab_t / d_fab, fur_t / d_fur)
        if side == 'l':
            # за бутылочкой листа — мех лапки (наша бутылочка другой ширины)
            _, fur = classes(layer[..., :3])
            fy, fx = np.nonzero(paw & (fur > 0.8))
            hull = np.zeros((H, W), np.uint8)
            if len(fy):
                cv2.fillPoly(hull, [cv2.convexHull(np.c_[fx, fy].astype(np.int32))], 1)
            behind = hull.astype(bool) & bmask & pm
            furc = np.median(layer[..., :3][paw & (fur > 0.9)], axis=0)
            layer[..., :3] = np.where(behind[..., None], furc + grain((H, W), 7)[..., None], layer[..., :3])
            layer[..., 3] = np.where(behind, 255, layer[..., 3])
        save_rgba(warp(layer, to_c, size), os.path.join(KITCHEN, f'bottle_paw_{side}_girl.webp'))
    print('  лапки → bottle_paw_l_girl.webp, bottle_paw_r_girl.webp')


def cut():
    rig_data, always = rig()
    print('голова рига девочки:', rig_data['eyes'], 'низ посередине', rig_data['chin_centre_range'])
    s = body(rig_data, always)
    bottle(rig_data, s)


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'capture':
        capture(sys.argv[2])
    elif cmd == 'measure':
        measure(sys.argv[2])
    elif cmd == 'matte':
        matte_all()
    elif cmd == 'cut':
        cut()
    else:
        print(__doc__)
