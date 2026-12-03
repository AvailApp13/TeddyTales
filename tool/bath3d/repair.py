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
  2. Правая золотая ножка: тёмная сторона ножки ушла в «тень пола» — край
     прозрачности восстановлен по цвету исходника (золото: R − B велико,
     пол в тени — мало), цвет — исходника.
  3. Голубая кайма цвета стены по краю вырезок (щель между крышкой и
     бачком унитаза и т. п.): в полосе края (3 px слоя) цвет, который
     голубее, чем у предмета рядом, сводится к цвету предмета.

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
# Ножки ванны: рамка поиска (px кадра).
FEET = {'left': (282, 1157, 336, 1215), 'right': (632, 1157, 698, 1215)}
FOOT_TOP_V = 1158             # выше — корпус ванны
DEFRINGE_BAND = 3             # px слоя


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
    """Край золотых ножек по цвету исходника (п. 2 шапки)."""
    img = img.copy()
    shape = img.shape
    src = src_crop(rect, shape)
    rb = (src[..., 0] - src[..., 2]) * 255
    a = img[..., 3]
    vs = rect[1] + (np.arange(shape[0]) + 0.5)[:, None] / EXPORT
    lo = 62 + np.clip(vs - 1195, 0, None) * 0.8           # у низа пол светлее и «золотистее»
    ramp = np.clip((rb - lo) / 30, 0, 1)                    # пол в тени: R − B 40…60, край ножки 75…100
    added = 0
    for box in FEET.values():
        m = box_mask(box, rect, shape) & (vs >= FOOT_TOP_V) & (vs <= 1212)
        near = cv2.dilate((a > 0.5).astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13)))
        m &= near.astype(bool)
        grow = m & (ramp > a + 0.02)
        a_new = np.where(grow, ramp, a)
        img[..., :3] = np.where(grow[..., None], src, img[..., :3])
        a = a_new
        added += int(grow.sum())
    img[..., 3] = a
    return img, {'ножки: px добавлено': added}


def defringe(img, band=DEFRINGE_BAND):
    """Голубая кайма по краю вырезки (п. 3 шапки): в полосе края цвет,
    уходящий в голубой сильнее, чем у предмета рядом, сводится к нему."""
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
    out = img.copy()
    out[..., :3] = rgb * (1 - t[..., None]) + ref * t[..., None]
    return out, int((t > 0.05).sum())


def repair_all(cuts):
    """Почистить вырезки в cuts (assemble.Cuts): изменения — в его кэше."""
    rep = {}
    nb = {n: (cuts.img(n), cuts.rect(n)) for n in ('sink', 'toilet', 'paper')}
    for n in ('tub_back', 'tub_front'):
        img, r1 = clean_tub(cuts.img(n), cuts.rect(n), cuts.rects[n], nb)
        img, r2 = fix_feet(img, cuts.rect(n))
        cuts.set(n, img)
        rep[n] = r1 | r2
    for n in list(cuts.rects):
        img, k = defringe(cuts.img(n))
        cuts.set(n, img)
        rep.setdefault(n, {})['кайма: px'] = k
    return rep
