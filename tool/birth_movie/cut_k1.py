"""Кадр 1 (общий): небо, звёзды (3 группы мерцания), месяц с веточкой,
фонарик, ореол, облака — слои для Blender. Без генераций."""
import json
import os
import sys

import numpy as np
import cv2

sys.path.insert(0, os.path.dirname(__file__))
from imglib import *  # noqa

OUT = f'{LAY}/k1'
os.makedirs(OUT, exist_ok=True)
TOP = 900  # запас неба сверху (камера опускается сверху)

im = load(f'{FR}/K1_hdl3RcU282M5y5Zgbdkt.png')[..., :3]
H, W = im.shape[:2]
R, G, B = im[..., 0], im[..., 1], im[..., 2]
L = lum(im)
yy, xx = np.mgrid[0:H, 0:W]

# ---- месяц, веточка, фонарик ----
fg = ((L > 0.62) & (R > B + 0.02)) | (R - B > 0.20) | ((G - B > 0.10) & (G > R - 0.10) & (L > 0.25))
fg &= yy < 2300
fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_CLOSE, disk(3)).astype(bool)
big = keep_big(fg, 6000)
# листики на веточке — отдельные пятна, но рядом с ней
near = dilate(big, 40)
n_, lab_, st_, _ = cv2.connectedComponentsWithStats((fg & ~big).astype(np.uint8), 8)
leaf = np.zeros_like(fg)
for i_ in range(1, n_):
    if st_[i_, cv2.CC_STAT_AREA] >= 400:
        c_ = lab_ == i_
        if (c_ & near).any():
            leaf |= c_
fg = big | leaf
fg = fill_holes(fg)
fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_OPEN, disk(2)).astype(bool)

# фонарик: всё в рамке под кольцом
LBOX = (960, 1262, 1145, 1530)  # x0, y0, x1, y1
lant = np.zeros_like(fg)
x0, y0, x1, y1 = LBOX
lant[y0:y1, x0:x1] = fg[y0:y1, x0:x1]
lant = keep_big(lant, 2000)
lant = fill_holes(lant)
# кольцо подвеса над рамкой не отрезаем от веточки: шарнир у верха кольца
moon = fg & ~lant

a_moon = soft(moon, 2)
a_lant = soft(lant, 2)

# ---- звёзды ----
stars = star_mask(im, thr=0.04, win=61, max_area=30000) & ~dilate(fg, 30)
stars = dilate(stars, 3)

lin = to_lin(im)
far = ~dilate(fg, 40) & ~stars

# ---- небо выше облаков: по краям кадра, плавно по высоте ----
def edge_rows(x0, x1):
    out = np.zeros((H, 3), np.float32)
    for y in range(H):
        v = far[y, x0:x1]
        out[y] = np.median(im[y, x0:x1][v], 0) if v.sum() > 10 else out[y - 1]
    return cv2.GaussianBlur(out[:, None, :], (1, 0), sigmaX=0.1, sigmaY=20)[:, 0, :]
left = edge_rows(0, 140)
right = edge_rows(W - 140, W)
t = (xx / (W - 1)).astype(np.float32)[..., None]
sky_edge = left[:, None, :] * (1 - t) + right[:, None, :] * t

# ---- облака: светлее неба своей строки ----
row_sky = np.zeros((H, 3), np.float32)
for y in range(H):
    v = far[y]
    px = im[y, v]
    Ls = lum(px)
    k = Ls <= np.percentile(Ls, 20)
    row_sky[y] = px[k].mean(0)
row_sky = cv2.GaussianBlur(row_sky[:, None, :], (1, 0), sigmaX=0.1, sigmaY=25)[:, 0, :]
Lrow = lum(row_sky)[:, None]
CL_Y = 1780
a_cl = np.clip((L - Lrow - 0.02) / 0.09, 0, 1)
a_cl *= ~dilate(fg, 130)
a_cl *= np.clip((yy - CL_Y) / 60.0, 0, 1)
a_cl = cv2.GaussianBlur(a_cl.astype(np.float32), (0, 0), 2.0)
a_cl[stars & (a_cl < 0.5)] = 0
big = keep_big(cv2.morphologyEx((a_cl > 0.3).astype(np.uint8), cv2.MORPH_OPEN, disk(8)).astype(bool), 20000)
a_cl = np.where(dilate(big, 10), a_cl, 0)
a_cl = cv2.GaussianBlur(a_cl.astype(np.float32), (0, 0), 1.0)

# ---- небо в зоне облаков: из просветов, гладко ----
gaps = (a_cl < 0.02) & far & ~dilate(fg, 130) & (yy > CL_Y - 200)
sky_low = norm_conv(im, gaps, scale=8, sigma=12)
exact = gaps & ~dilate(~gaps, 5)
sky_low = np.where(exact[..., None], cv2.GaussianBlur(im, (0, 0), 3), sky_low)
wlow = np.clip((yy - (CL_Y - 150)) / 200.0, 0, 1)[..., None].astype(np.float32)
sky = sky_edge * (1 - wlow) + sky_low * wlow
sky = cv2.GaussianBlur(sky, (0, 0), 2.0)
sky_lin = to_lin(sky)

# цвет облаков без примеси неба (точная сборка на месте)
a3 = a_cl[..., None]
cl_lin = np.where(a3 > 0.02, (lin - (1 - a3) * sky_lin) / np.maximum(a3, 0.02), lin)
cl_col = to_srgb(np.clip(cl_lin, 0, 1))

# ---- звёзды: свет поверх неба, 3 группы (каналы одной картинки) ----
star_add = np.clip(lin - sky_lin, 0, 1) * stars[..., None]
n, lab, st, cen = cv2.connectedComponentsWithStats(stars.astype(np.uint8), 8)
rng = np.random.default_rng(3)
grp = rng.integers(0, 3, n)
grp[0] = -1
star_grp = grp[lab]
ext_add = np.concatenate([star_add[:TOP][::-1], star_add], 0)
ext_grp = np.concatenate([star_grp[:TOP][::-1], star_grp], 0)
save_stars(f'{OUT}/stars.png', ext_add, ext_grp)

# ---- ореол месяца и фонарика (свет поверх неба) ----
dist = cv2.distanceTransform((~fg).astype(np.uint8), cv2.DIST_L2, 5)
fall = np.clip(1 - dist / 420.0, 0, 1) ** 1.5
fall *= (1 - a_cl) * (~stars) * (~fg)
glow = np.clip(lin - sky_lin, 0, 1) * fall[..., None]
hole = dilate(fg, 4) | stars
gfill = norm_conv(glow, ~hole & ~stars & (yy < 2250), scale=4, sigma=6)
glow = np.where(hole[..., None], gfill * np.clip(1 - dist / 420.0, 0.3, 1)[..., None], glow)

# ---- небо с запасом сверху ----
top = sky[:40].mean(0, keepdims=True)  # (1, W, 3)
grad = np.linspace(0.85, 1.0, TOP, dtype=np.float32)[:, None, None]
ext = np.clip(top * grad, 0, 1)
sky_ext = np.concatenate([ext, sky], 0)
sky_ext = cv2.GaussianBlur(sky_ext, (0, 0), 1.0)
save_rgb(f'{OUT}/sky.png', sky_ext)

# месяц + ореол — одна плоскость (общая рамка)
bm = bbox((glow.max(-1) > 0.002) | moon, 4)
save_rgba(f'{OUT}/moon.png', crop(im, bm), crop(a_moon, bm))
save_add(f'{OUT}/glow.png', crop(glow, bm))
bl = bbox(lant, 6)
save_rgba(f'{OUT}/lantern.png', crop(im, bl), crop(a_lant, bl))
bc = bbox(a_cl > 0.003, 2)
save_rgba(f'{OUT}/clouds.png', crop(cl_col, bc), crop(a_cl, bc))

meta = {
    'size': [W, H], 'top': TOP,
    'moon_off': bm[:2], 'lantern_off': bl[:2], 'clouds_off': bc[:2],
    'lantern_pivot': [1050, 1268],
}
json.dump(meta, open(f'{OUT}/meta.json', 'w'), indent=1)

# проверка: сборка обратно
comp = sky_lin * 1.0
comp = comp + sum(np.clip(lin - sky_lin, 0, 1) * ((star_grp == g) & stars)[..., None] for g in range(3))
comp = comp + glow
for col, a in ((lin, a_moon), (lin, a_lant), (to_lin(cl_col), a_cl)):
    comp = comp * (1 - a[..., None]) + col * a[..., None]
chk = to_srgb(comp)
diff = np.abs(chk - im).mean(-1)
print('mean abs diff', diff.mean(), 'p99', np.percentile(diff, 99))
small = lambda x: cv2.resize(x, (384, 688), interpolation=cv2.INTER_AREA)
row = [small(im), small(chk), small(np.repeat((a_moon + a_lant)[..., None], 3, -1)),
       small(np.repeat(a_cl[..., None], 3, -1)), small(sky)]
save_rgb(f'{OUT}/_check.jpg', np.hstack(row))
