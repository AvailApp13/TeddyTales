"""Ванная в 3D: чистка вырезок предметов перед сборкой (assemble.py).

Проверка 03.12 нашла в вырезках tool/bath3d/cut_fixtures.py то, что видно,
как только стена, пол или соседний предмет другие:

  1. В ванне (tub_back, tub_front) — куски соседей: край раковины и тумбы
     слева, клин крышки унитаза справа и тёмно-синий клочок нарисованной
     тени стены над крышкой. Это ломает правило «новый вариант встаёт на то
     же место». Чистка: внутри контура ванны всё, что принадлежит раковине,
     унитазу или стене, дорисовано продолжением ванны (inpaint по её же
     краскам) — под раковиной и унитазом теперь лежит ванна; вне контура —
     прозрачно. Контур ванны за раковиной — `hidden_under.sink` из
     rects.json, за крышкой унитаза — TUB_RIGHT (продолжение видимого края
     над крышкой до низа корпуса).
  2. Золотые ножки: у правой тёмная сторона ушла в «тень пола», у левой
     сплющен низ, у правой край надкушен под краем унитаза. По яркости и
     оттенку край не найти (тёмная сторона ножки и пол в тени одного
     цвета), а по насыщенности — находится: золото насыщеннее пола в тени
     (> 0,6 против < 0,45). Прозрачность ножек ниже корпуса — по контуру
     FOOT_POLY: уровень насыщенности 0,53 исходника, снятый с точностью до
     долей px (проверка 03.12, вторая: прежний контур от руки срезал
     округлый низ «капсулы» с тёмной каймой и выпрямлял правый бок правой
     ножки); цвет — исходника, край без примеси пола.
  3. Голубая кайма цвета стены по краю вырезок (щель между крышкой и
     бачком унитаза и т. п.): в полосе края (3 px слоя) цвет, который
     голубее, чем у предмета рядом, сводится к цвету предмета.
  4. Передняя часть ванны (tub_front) — тех же красок, что ванна целиком
     (tub_back в trim и в фоне): мягкий верхний край tub_front лежит на
     самой ванне, а чистка каймы (п. 3) принимала голубоватую складку между
     пеной и бортом за кайму и высветляла её — у правого конца борта
     (x 740…780) появлялся шов.
  5. Цветок на окне: между листьями справа от рамы (кадр ≈ 113…128 ×
     418…432) остался непрозрачный клочок прежней голубой стены — на
     другой стене он был бы голубой дыркой в листве. Он прозрачен.
  6. Тумба: нижний брусок дверцы (диагональ к дальней правой ножке) ниже
     v 1297 в вырезку не попал, край был рваный по горизонтали. Брусок
     добавлен по своему нижнему краю (тёмная линия у пола, снята по
     профилям исходника: u = 197,3 − 0,514·(v − 1308)), цвет — исходника.
  7. Резкость: вырезки (cut_fixtures.py) уменьшены из исходника билинейно
     с предфильтром — на 30–40 % мягче нынешней картинки. Там, где вырезка
     не менялась (внутри предмета, не у края, не дорисовано), ей возвращены
     мелкие детали исходника: + (Ланцош − «как в cut_fixtures»).

Всё — в слоях 1,5 × кадра (как вырезки), на месте в кадре ничего не
двигается.
"""

import pathlib

import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / 'assets_src/rooms/bath_v2/bath_v2_source.png'
FW, FH = 941, 1672
EXPORT = 1.5
TOP_CROP = 14                 # как в cut_fixtures.py: исходник уменьшен до 941 × 1686, срез сверху

# Контур ванны за крышкой унитаза (px кадра): видимый край над крышкой
# (752 на v 1100, наклон −0,27) и закругление корпуса до низа (v 1160).
TUB_RIGHT = [(756, 1096), (752, 1103), (745, 1120), (732, 1138), (716, 1150), (700, 1157),
             (686, 1159), (686, 1096)]
# Где искать клочок стены и клин крышки (px кадра): правее ножки и угла корпуса,
# ниже видимого края над крышкой (v < 1096 край ванны вырезан верно).
TUB_RIGHT_BOX = (700, 1096, 800, 1163)
# Ножки ванны: рамка (px кадра) и контур (px кадра). Контур — уровень
# насыщенности 0,53 исходника (max − min) / max, сглаженного на 0,7 px:
# бока — по строкам, низ — по столбцам, с долями px. Где через ножку на
# исходнике идёт светлый шов пола (насыщенность ниже), контур выровнен по
# соседним точкам. Ножка — сужающийся цилиндр со скруглённым низом
# («капсула» с тёмной каймой), правая — зеркало левой; низ v ≈ 1214,8.
FEET = {'left': (274, 1150, 338, 1218), 'right': (630, 1150, 698, 1218)}
FOOT_POLY = {
    'left': [(286.1, 1153.0), (285.2, 1162.6), (284.8, 1166.2), (284.4, 1169.9), (283.8, 1173.6), (283.4, 1177.3),
             (282.9, 1180.9), (282.4, 1184.6), (282.0, 1188.3), (281.4, 1192.0), (281.2, 1195.6), (281.6, 1199.3),
             (282.7, 1203.0), (284.0, 1205.6), (286.4, 1208.6), (288.9, 1211.3), (291.3, 1213.0), (293.8, 1213.9),
             (296.2, 1214.3), (298.7, 1214.5), (301.1, 1214.6), (303.6, 1214.8), (306.0, 1214.7), (308.5, 1214.6),
             (310.9, 1214.3), (313.4, 1213.4), (316.0, 1212.5), (318.5, 1211.1), (320.8, 1209.2), (322.8, 1206.7),
             (324.6, 1203.2), (326.0, 1199.3), (327.1, 1195.6), (327.3, 1192.0), (327.5, 1188.3), (327.8, 1182.8),
             (328.7, 1179.1), (329.4, 1175.4), (330.1, 1171.7), (330.9, 1168.1), (331.6, 1164.4), (333.6, 1153.0)],
    'right': [(634.1, 1153.0), (637.5, 1162.6), (638.7, 1166.2), (640.2, 1169.9), (641.8, 1173.6), (643.2, 1177.3),
              (644.6, 1180.9), (646.1, 1184.6), (647.5, 1188.3), (648.0, 1192.0), (648.5, 1195.6), (649.5, 1199.3),
              (650.7, 1203.0), (652.1, 1205.4), (654.6, 1208.6), (657.0, 1210.8), (659.5, 1212.4), (661.9, 1213.5),
              (664.4, 1214.1), (666.8, 1214.5), (669.3, 1214.7), (671.7, 1214.8), (674.2, 1214.8), (676.7, 1214.7),
              (679.1, 1214.3), (681.6, 1213.4), (684.0, 1211.7), (686.5, 1209.4), (688.9, 1206.8), (691.0, 1203.0),
              (691.8, 1199.3), (691.8, 1195.6), (691.6, 1192.0), (691.1, 1188.3), (690.4, 1184.6), (689.8, 1180.9),
              (689.3, 1177.3), (688.7, 1173.6), (688.4, 1169.9), (688.2, 1166.2), (687.8, 1162.6), (686.8, 1153.0)],
}
FOOT_TOP_V = 1159             # выше — корпус ванны (его прозрачность не трогаем)
DEFRINGE_BAND = 3             # px слоя
# Клочок прежней стены между листьями цветка на окне (рамка поиска, px кадра):
# светлое, почти серое и голубее красного — стена; листья жёлто-зелёные.
WINDOW_HOLE_BOX = (106, 410, 136, 440)
# Нижний брусок дверцы тумбы (п. 6 шапки), px кадра: сверху — над рваным
# краем (там вырезка уже непрозрачна), справа — у дальней ножки, снизу —
# нижний край бруска, слева — внутри вырезки (боковина, ближняя ножка).
SINK_RAIL = [(186.0, 1294.0), (201.0, 1294.0), (201.5, 1300.5), (199.3, 1304.2), (197.3, 1308.0),
             (191.1, 1320.0), (184.9, 1332.0), (178.8, 1344.0), (175.7, 1350.0), (173.5, 1353.0),
             (168.0, 1353.0), (168.0, 1300.0)]
# Резкость (п. 7 шапки): уменьшение в cut_fixtures.export_layer — предфильтр
# Гаусса 0,35 px исходника и билинейная выборка; SX, SY — px исходника на px
# кадра (исходник уменьшен до 941 × 1686 и срезан сверху на TOP_CROP).
SW, SH = 1536, 2752
SX, SY = SW / FW, SH / 1686
CUT_PREBLUR = 0.35
SHARPEN_MOD = 0.03            # вырезка отличается от исходника сильнее — менялась, деталей не добавлять


_SRC15 = {}


def source15():
    """Исходник в масштабе слоёв (1,5 × кадра), RGB 0…1 — как `ref` в
    cut_fixtures.py."""
    if 'a' not in _SRC15:
        w, h = round(FW * EXPORT), round(FH * EXPORT)
        im = Image.open(SRC).convert('RGB').resize((w, round(1686 * EXPORT)), Image.LANCZOS)
        a = np.asarray(im, np.float32)[round(TOP_CROP * EXPORT):round(TOP_CROP * EXPORT) + h] / 255
        _SRC15['a'] = a
    return _SRC15['a']


def src_crop(rect, shape):
    """Кусок исходника под слоем с рамкой rect (px кадра)."""
    s = source15()
    x0, y0 = int(round(rect[0] * EXPORT)), int(round(rect[1] * EXPORT))
    h, w = shape[:2]
    out = np.zeros((h, w, 3), np.float32)
    ys0, xs0 = max(0, -y0), max(0, -x0)
    y1, x1 = min(s.shape[0], y0 + h), min(s.shape[1], x0 + w)
    out[ys0:y1 - y0, xs0:x1 - x0] = s[y0 + ys0:y1, x0 + xs0:x1]
    return out


def poly_cover(poly, rect, shape, ss=4):
    """Сглаженная доля покрытия многоугольником (px кадра) в слое."""
    h, w = shape[:2]
    m = Image.new('L', (w * ss, h * ss), 0)
    ImageDraw.Draw(m).polygon([((u - rect[0]) * EXPORT * ss, (v - rect[1]) * EXPORT * ss) for u, v in poly],
                              fill=255)
    return np.asarray(m, np.float32).reshape(h, ss, w, ss).mean(axis=(1, 3)) / 255


def box_mask(box, rect, shape):
    h, w = shape[:2]
    m = np.zeros((h, w), bool)
    x0 = max(0, int((box[0] - rect[0]) * EXPORT))
    y0 = max(0, int((box[1] - rect[1]) * EXPORT))
    x1 = min(w, int((box[2] - rect[0]) * EXPORT))
    y1 = min(h, int((box[3] - rect[1]) * EXPORT))
    if x1 > x0 and y1 > y0:
        m[y0:y1, x0:x1] = True
    return m


def alpha_in(img_other, rect_other, rect, shape):
    """Прозрачность другого слоя, перенесённая в координаты этого слоя
    (оба в 1,5 × кадра, сдвиг целый)."""
    h, w = shape[:2]
    out = np.zeros((h, w), np.float32)
    dx = int(round((rect_other[0] - rect[0]) * EXPORT))
    dy = int(round((rect_other[1] - rect[1]) * EXPORT))
    oh, ow = img_other.shape[:2]
    y0, x0 = max(0, dy), max(0, dx)
    y1, x1 = min(h, dy + oh), min(w, dx + ow)
    if y1 > y0 and x1 > x0:
        out[y0:y1, x0:x1] = img_other[y0 - dy:y1 - dy, x0 - dx:x1 - dx, 3]
    return out


def fill_rows(rgb, hole, known, from_right):
    """Дорисовать `hole` продолжением по строкам: каждый пиксель берёт цвет
    ближайшего `known` в своей строке со стороны ванны (у корпуса и борта
    цвет меняется по высоте, вдоль — почти нет), затем лёгкое размытие по
    вертикали. Строки без опоры — ближайшим known вообще."""
    out = rgb.copy()
    h, w = hole.shape
    for y in np.nonzero(hole.any(axis=1))[0]:
        xs = np.nonzero(hole[y])[0]
        good = np.nonzero(known[y])[0]
        if not len(good):
            continue
        for x in xs:
            cand = good[good > x] if from_right else good[good < x]
            if len(cand):
                xk = cand[0] if from_right else cand[-1]
                # среднее по 3 px у края опоры — без шума одного пикселя
                lo, hi = (xk, min(w, xk + 3)) if from_right else (max(0, xk - 2), xk + 1)
                out[y, x] = rgb[y, lo:hi][known[y, lo:hi]].mean(axis=0)
    rest = hole & ~(out != rgb).any(axis=2)
    if rest.any() and known.any():
        _, idx = ndimage.distance_transform_edt(~known, return_indices=True)
        out[rest] = rgb[idx[0][rest], idx[1][rest]]
    sm = cv2.GaussianBlur(out, (0, 0), sigmaX=1.0, sigmaY=2.0)
    out[hole] = sm[hole]
    return out


def clean_tub(img, rect, cuts_meta, neighbours):
    """Ванна без кусков соседей (п. 1 шапки). neighbours — {имя: (img, rect)}
    раковины, унитаза, бумаги. Возвращает новый слой и отчёт."""
    img = img.copy()
    shape = img.shape
    a = img[..., 3]
    foreign = np.zeros(shape[:2], np.float32)
    for n, (oi, orc) in neighbours.items():
        foreign = np.maximum(foreign, alpha_in(oi, orc, rect, shape))
    foreign = cv2.dilate((foreign > 0.02).astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    # контур ванны там, где она уходит за соседей
    hid = cuts_meta.get('hidden_under', {})
    inside_s = poly_cover(hid['sink'], rect, shape) if 'sink' in hid else np.zeros(shape[:2], np.float32)
    inside_t = poly_cover(TUB_RIGHT, rect, shape)
    rbox = box_mask(TUB_RIGHT_BOX, rect, shape)
    rgb = img[..., :3]
    # клочок стены: голубое (B > R) у правого конца
    wallish = rbox & (a > 0.02) & ((rgb[..., 2] - rgb[..., 0]) > 0.012)
    wallish = cv2.dilate(wallish.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & rbox
    bad = (foreign | wallish) & (a > 0.0)
    inside = np.where(rbox, inside_t, np.maximum(inside_s, inside_t))
    hole = bad & (inside > 0.02)
    known = (a > 0.9) & ~bad & ~cv2.dilate(bad.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
    hole_d = cv2.dilate(hole.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & (inside > 0.02)
    xs = (rect[0] + (np.arange(shape[1]) + 0.5) / EXPORT)[None, :]
    left_end = hole_d & (xs < 480)
    right_end = hole_d & (xs >= 480)
    new_rgb = fill_rows(rgb, left_end, known, from_right=True)
    new_rgb = fill_rows(new_rgb, right_end, known, from_right=False)
    new_a = a.copy()
    new_a[bad] = inside[bad]                      # под соседом внутри контура — ванна целиком
    new_a[rbox] = np.minimum(new_a[rbox], inside_t[rbox])   # справа — строго по контуру
    new_a[bad & (inside <= 0.02)] = 0
    img[..., :3] = new_rgb
    img[..., 3] = new_a
    rep = {'чужих px': int(bad.sum()), 'дорисовано px': int(hole.sum()), 'клочок стены px': int(wallish.sum())}
    return img, rep


def fix_feet(img, rect):
    """Золотые ножки по контуру FOOT_POLY (п. 2 шапки): ниже корпуса
    прозрачность в рамке ножки — доля покрытия контуром (сглаженный край),
    выше — max с корпусом. Цвет — исходника; у края (покрытие < 1) — цвет
    ближайшего пикселя ножки на 1 px внутри, без примеси пола и тени."""
    img = img.copy()
    shape = img.shape
    src = src_crop(rect, shape)
    a = img[..., 3].copy()
    rgb = img[..., :3].copy()
    vs = rect[1] + (np.arange(shape[0]) + 0.5)[:, None] / EXPORT
    changed = 0
    sat = (src.max(axis=2) - src.min(axis=2)) / np.maximum(src.max(axis=2), 1e-3)
    for name, box in FEET.items():
        cov = poly_cover(FOOT_POLY[name], rect, shape)
        bm = box_mask(box, rect, shape)
        # своё золото (насыщенность > 0,5) — цвет исходника; край и всё, что
        # внутри контура похоже на пол, — цвет ближайшего золота
        inner = (cov > 0.999) & bm & (sat > 0.5)
        _, idx = ndimage.distance_transform_edt(~inner, return_indices=True)
        col = np.where(inner[..., None], src, src[idx[0], idx[1]])
        below = bm & (vs >= FOOT_TOP_V)
        above = bm & (vs < FOOT_TOP_V) & (cov > a)
        new_a = np.where(below, cov, np.where(above, cov, a))
        # ниже корпуса — золото (край — ближайшее золото); выше, где контур
        # шире мягкого низа корпуса, — исходник как есть (там низ ванны)
        rgb = np.where((below & (cov > 0))[..., None], col, rgb)
        rgb = np.where((above & (cov > 0))[..., None], src, rgb)
        changed += int((np.abs(new_a - a) > 0.02).sum())
        a = new_a
    img[..., :3] = rgb
    img[..., 3] = a
    return img, {'ножки: px по контуру': changed}


def feet_mask(rect, shape):
    """1 — рамки ножек ниже корпуса (FEET, v ≥ FOOT_TOP_V), в слое."""
    vs = rect[1] + (np.arange(shape[0]) + 0.5)[:, None] / EXPORT
    m = np.zeros(shape[:2], bool)
    for box in FEET.values():
        m |= box_mask(box, rect, shape)
    return (m & (vs >= FOOT_TOP_V)).astype(np.float32)


def defringe(img, band=DEFRINGE_BAND, protect=None):
    """Голубая кайма по краю вырезки (п. 3 шапки): в полосе края цвет,
    уходящий в голубой сильнее, чем у предмета рядом, сводится к нему.
    protect — где не трогать (ножки ванны: их тёмная кайма у пола «менее
    оранжевая», чем золото внутри, и иначе высветлялась бы; край ножек
    уже без примеси пола — fix_feet)."""
    a = img[..., 3]
    solid = a > 0.98
    dist = ndimage.distance_transform_edt(solid)
    core = solid & (dist > band)
    edge = (a > 0) & ~core
    if not core.any() or not edge.any():
        return img, 0
    rgb = img[..., :3]
    w = core.astype(np.float32)
    num = cv2.GaussianBlur(rgb * w[..., None], (0, 0), 3.0)
    den = cv2.GaussianBlur(w, (0, 0), 3.0)
    ok = den > 0.02
    ref = num / np.maximum(den, 1e-4)[..., None]
    if (~ok & edge).any():
        _, idx = ndimage.distance_transform_edt(~core, return_indices=True)
        ref = np.where(ok[..., None], ref, rgb[idx[0], idx[1]])
    e = (rgb[..., 2] - rgb[..., 0]) - (ref[..., 2] - ref[..., 0])
    t = np.clip((e - 0.015) / 0.05, 0, 1) * edge
    if protect is not None:
        t = t * (1 - protect)
    out = img.copy()
    out[..., :3] = rgb * (1 - t[..., None]) + ref * t[..., None]
    return out, int((t > 0.05).sum())


_SOFT = {}


def source_soft():
    """Исходник после предфильтра cut_fixtures.export_layer (RGB 0…1, полный размер)."""
    if 'a' not in _SOFT:
        a = np.asarray(Image.open(SRC).convert('RGB'), np.float32) / 255
        _SOFT['a'] = cv2.GaussianBlur(a, (0, 0), CUT_PREBLUR)
    return _SOFT['a']


def source_pair(rect, shape):
    """Исходник на сетке слоя с рамкой rect (px кадра): «как в cut_fixtures»
    (предфильтр + билинейно — та же матрица, что в export_layer) и Ланцош
    (PIL, по той же сетке)."""
    h, w = shape[:2]
    u0, v0 = rect[0], rect[1]
    kx, ky = SX / EXPORT, SY / EXPORT
    m = np.array([[kx, 0, SX * u0 + 0.5 * kx - 0.5],
                  [0, ky, SY * (v0 + TOP_CROP) + 0.5 * ky - 0.5]], np.float32)
    soft = cv2.warpAffine(source_soft(), m, (w, h), flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP,
                          borderMode=cv2.BORDER_REFLECT)
    box = (SX * u0, SY * (v0 + TOP_CROP), SX * u0 + w * kx, SY * (v0 + TOP_CROP) + h * ky)
    sharp = np.asarray(Image.open(SRC).convert('RGB').resize((w, h), Image.LANCZOS, box=box), np.float32) / 255
    return soft, sharp


def sharpen(img, rect):
    """Мелкие детали исходника там, где вырезка не менялась (п. 7 шапки):
    внутри предмета (прозрачность ≥ 0,92, на 1 px от края) и где цвет
    вырезки совпадает с исходником «как в cut_fixtures» (не дорисовано,
    не очищено)."""
    soft, sharp = source_pair(rect, img.shape)
    a = img[..., 3]
    rgb = img[..., :3]
    mod = np.abs(rgb - soft).max(axis=2) > SHARPEN_MOD
    mod = cv2.dilate(mod.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(np.float32)
    w_mod = np.clip(cv2.GaussianBlur(mod, (0, 0), 1.0) * 1.5, 0, 1)
    wa = np.clip((a - 0.92) / 0.08, 0, 1)
    wa = cv2.erode(wa, np.ones((3, 3), np.uint8))
    w = (wa * (1 - w_mod))[..., None]
    out = img.copy()
    out[..., :3] = np.clip(rgb + (sharp - soft) * w, 0, 1)
    return out, round(float(w.mean()), 3)


def fix_window_hole(img, rect):
    """Клочок прежней стены между листьями (п. 5 шапки) — прозрачный:
    в рамке WINDOW_HOLE_BOX светлое (> 0,78), почти серое (насыщенность
    < 0,18) и голубее красного; мягко — по степени «стенности»."""
    rgb = img[..., :3]
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    sat = (mx - mn) / np.maximum(mx, 1e-3)
    br = rgb[..., 2] - rgb[..., 0]
    box = box_mask(WINDOW_HOLE_BOX, rect, img.shape)
    core = box & (br > 0.03) & (sat < 0.18) & (mx > 0.78) & (img[..., 3] > 0.5)
    n, lab, st, _ = cv2.connectedComponentsWithStats(core.astype(np.uint8))
    keep = np.zeros_like(core)
    for k in range(1, n):
        if st[k, cv2.CC_STAT_AREA] >= 20:
            keep |= lab == k
    zone = cv2.dilate(keep.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool) & box
    t = np.clip(br / 0.05, 0, 1) * np.clip((0.24 - sat) / 0.08, 0, 1) * np.clip((mx - 0.70) / 0.08, 0, 1) * zone
    out = img.copy()
    out[..., 3] = img[..., 3] * (1 - t)
    return out, int((t > 0.5).sum())


def fix_sink_rail(img, rect):
    """Нижний брусок дверцы тумбы (п. 6 шапки): прозрачность — max с
    контуром SINK_RAIL, цвет добавленного — исходника (Ланцош)."""
    cov = poly_cover(SINK_RAIL, rect, img.shape)
    a = img[..., 3]
    add = cov > a + 0.02
    src = src_crop(rect, img.shape)
    out = img.copy()
    out[..., :3] = np.where(add[..., None], src, img[..., :3])
    out[..., 3] = np.maximum(a, cov)
    return out, int(add.sum())


def repair_all(cuts):
    """Почистить вырезки в cuts (assemble.Cuts): изменения — в его кэше."""
    rep = {}
    for n in list(cuts.rects):
        img, k = sharpen(cuts.img(n), cuts.rect(n))
        cuts.set(n, img)
        rep.setdefault(n, {})['резкость: средний вес'] = k
    nb = {n: (cuts.img(n), cuts.rect(n)) for n in ('sink', 'toilet', 'paper')}
    for n in ('tub_back', 'tub_front'):
        img, r1 = clean_tub(cuts.img(n), cuts.rect(n), cuts.rects[n], nb)
        img, r2 = fix_feet(img, cuts.rect(n))
        cuts.set(n, img)
        rep[n] |= r1 | r2
    img, k = fix_window_hole(cuts.img('window'), cuts.rect('window'))
    cuts.set('window', img)
    rep['window']['клочок стены в листьях: px'] = k
    img, k = fix_sink_rail(cuts.img('sink'), cuts.rect('sink'))
    cuts.set('sink', img)
    rep['sink']['брусок тумбы: px'] = k
    for n in list(cuts.rects):
        protect = None
        if n in ('tub_back', 'tub_front'):
            protect = feet_mask(cuts.rect(n), cuts.img(n).shape)
        img, k = defringe(cuts.img(n), protect=protect)
        cuts.set(n, img)
        rep[n]['кайма: px'] = k
    # tub_front — краски ванны целиком (п. 4 шапки); рамки у них одни
    assert cuts.rect('tub_front') == cuts.rect('tub_back')
    tb, tf = cuts.img('tub_back'), cuts.img('tub_front').copy()
    same = tb[..., 3] > 0.02
    tf[..., :3] = np.where(same[..., None], tb[..., :3], tf[..., :3])
    cuts.set('tub_front', tf)
    rep['tub_front']['краски tub_back: px'] = int((same & (tf[..., 3] > 0.02)).sum())
    return rep
