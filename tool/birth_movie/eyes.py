"""Глазки закрыты (кадр 4 «Первый вдох») — дорисовка своими средствами:
бусинку закрашиваем мехом вокруг (inpaint), рисуем сомкнутое веко дужкой.

python3 eyes.py boy|girl
"""
import json
import math
import os
import sys

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from imglib import LAY  # noqa

HERO = sys.argv[1]
EYES = {  # (x, y, диаметр) в кадре 5; наклон головы — по линии глаз
    'boy': [(609, 1496, 30), (684, 1440, 23)],
    'girl': [(605, 1502, 26), (691, 1474, 22)],
}[HERO]
D = f'{LAY}/{HERO}'
meta = json.load(open(f'{D}/k5_meta.json'))
ox, oy = meta['moon_off']

src = cv2.imread(f'{D}/k5_moon.png', cv2.IMREAD_UNCHANGED)
bgr, a = src[:, :, :3].copy(), src[:, :, 3]
(x1, y1, d1), (x2, y2, d2) = EYES
ang = math.degrees(math.atan2(y2 - y1, x2 - x1))

mask = np.zeros(bgr.shape[:2], np.uint8)
for x, y, d in EYES:
    cv2.circle(mask, (x - ox, int(y - oy + d * 0.12)), int(d * 0.80), 255, -1)
bgr = cv2.inpaint(bgr, mask, 9, cv2.INPAINT_TELEA)
# мех поверх заплатки: лёгкое размытие только в ней, чтобы не было пятна
blur = cv2.GaussianBlur(bgr, (0, 0), 2.0)
m3 = (cv2.GaussianBlur(mask, (0, 0), 3) / 255.0)[..., None]
bgr = (bgr * (1 - m3 * 0.5) + blur * (m3 * 0.5)).astype(np.uint8)

# дужки век (рисуем в 4 раза крупнее и уменьшаем — гладкий край)
S = 4
for x, y, d in EYES:
    cx, cy = x - ox, y - oy
    r = int(d * 1.6)
    x0, y0 = cx - r, cy - r
    patch = np.zeros((2 * r * S, 2 * r * S), np.float32)
    w = d * 0.68
    sag = d * 0.30
    pts = []
    for i in range(41):
        u = -1 + 2 * i / 40
        px, py = u * w, sag * (1 - u * u) + d * 0.08
        ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        rx, ry = px * ca - py * sa, px * sa + py * ca
        pts.append(((rx + r) * S, (ry + r) * S))
    th = max(2, int(d * 0.20 * S))
    cv2.polylines(patch, [np.int32(pts)], False, 1.0, th, cv2.LINE_AA)
    patch = cv2.resize(patch, (2 * r, 2 * r), interpolation=cv2.INTER_AREA)
    patch = cv2.GaussianBlur(patch, (0, 0), 0.6)[..., None]
    col = np.array([30, 34, 52], np.float32)  # тёмно-коричневый (BGR)
    roi = bgr[y0:y0 + 2 * r, x0:x0 + 2 * r].astype(np.float32)
    bgr[y0:y0 + 2 * r, x0:x0 + 2 * r] = (roi * (1 - patch * 0.92) + col * patch * 0.92).astype(np.uint8)

out = np.dstack([bgr, a])
cv2.imwrite(f'{D}/k5_moon_closed.png', out)
xs = [e[0] - ox for e in EYES]
ys = [e[1] - oy for e in EYES]
c = out[min(ys) - 120:max(ys) + 120, min(xs) - 140:max(xs) + 140, :3]
o = src[min(ys) - 120:max(ys) + 120, min(xs) - 140:max(xs) + 140, :3]
cv2.imwrite(f'{D}/_eyes_check.jpg', cv2.resize(np.hstack([o, c]), None, fx=1.5, fy=1.5))
print('ok', ang)
