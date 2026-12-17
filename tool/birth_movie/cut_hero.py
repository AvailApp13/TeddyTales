"""Кадры героя → слои: небо+звёзды, месяц с малышом (+ореол), облака, дом.

python3 cut_hero.py boy|girl
"""
import json
import os
import sys

import numpy as np
import cv2

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from imglib import *  # noqa

HERO = sys.argv[1]
FILES = {
    'boy': dict(K5='K5_boy_5BLzhMx4Gz8CIbkeooFX.png', K6='K6_boy_T8ilnzE0hdFwXyKDgfLv.png',
                K8='K8_boy_ZwfzjTzS2nhYV8a2uOu0.png', K10='K10_boy_5MoVixWvkEFzV6ZWwgMB.png'),
    'girl': dict(K5='K5_girl_wOYlF08ILOY26qA89DIQ.png', K6='K6_girl_fLQ4iwlF1lWpO5QReojk.png',
                 K8='K8_girl_fgMTP47AOZu1Cy46bSri.png', K10='K10_girl_98RUDm7b2M1E3SoQZPT5.png'),
}[HERO]
OUT = f'{LAY}/{HERO}'
os.makedirs(OUT, exist_ok=True)
TOP = 600


def fg_mask(im, extra=None, ymax=None):
    H, W = im.shape[:2]
    R, G, B = im[..., 0], im[..., 1], im[..., 2]
    L = lum(im)
    yy = np.mgrid[0:H, 0:W][0]
    warm = ((L > 0.62) & (R > B + 0.02)) | (R - B > 0.20) | ((G - B > 0.10) & (G > R - 0.10) & (L > 0.25))
    core = keep_big(cv2.morphologyEx(warm.astype(np.uint8), cv2.MORPH_OPEN, disk(4)).astype(bool), 40000)
    near = dilate(core, 160)
    bright = (L > 0.50) & near
    fg = warm | bright
    if ymax is not None:
        fg &= yy < ymax
    if extra is not None:
        fg |= extra
    fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_CLOSE, disk(4)).astype(bool)
    big = keep_big(fg, 8000)
    nearb = dilate(big, 40)
    n_, lab_, st_, _ = cv2.connectedComponentsWithStats((fg & ~big).astype(np.uint8), 8)
    leaf = np.zeros_like(fg)
    for i_ in range(1, n_):
        if st_[i_, cv2.CC_STAT_AREA] >= 400:
            c_ = lab_ == i_
            if (c_ & nearb).any():
                leaf |= c_
    fg = fill_holes(big | leaf)
    fg = cv2.morphologyEx(fg.astype(np.uint8), cv2.MORPH_OPEN, disk(2)).astype(bool)
    return fg


def sky_model(im, fg, stars, a_cl, cl_y, sky_low_from=None):
    H, W = im.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W]
    far = ~dilate(fg, 40) & ~stars

    def edge_rows(x0, x1):
        out = np.zeros((H, 3), np.float32)
        for y in range(H):
            v = far[y, x0:x1]
            out[y] = np.median(im[y, x0:x1][v], 0) if v.sum() > 10 else out[y - 1]
        return cv2.GaussianBlur(out[:, None, :], (1, 0), sigmaX=0.1, sigmaY=20)[:, 0, :]
    left = edge_rows(0, 140)
    right = edge_rows(W - 140, W)
    # если месяц касается края — тот край не годится
    lfrac = far[:, :140].mean(1)
    rfrac = far[:, W - 140:].mean(1)
    left = np.where((lfrac < 0.6)[:, None], right, left)
    right = np.where((rfrac < 0.6)[:, None], left, right)
    left = cv2.GaussianBlur(left[:, None, :], (1, 0), sigmaX=0.1, sigmaY=30)[:, 0, :]
    right = cv2.GaussianBlur(right[:, None, :], (1, 0), sigmaX=0.1, sigmaY=30)[:, 0, :]
    t = (xx / (W - 1)).astype(np.float32)[..., None]
    sky = left[:, None, :] * (1 - t) + right[:, None, :] * t
    if cl_y is not None:
        gaps = (a_cl < 0.02) & far & ~dilate(fg, 130) & (yy > cl_y - 200)
        if gaps.sum() > 1000:
            low = norm_conv(im, gaps, scale=8, sigma=12)
            exact = gaps & ~dilate(~gaps, 5)
            low = np.where(exact[..., None], cv2.GaussianBlur(im, (0, 0), 3), low)
            w = np.clip((yy - (cl_y - 150)) / 200.0, 0, 1)[..., None].astype(np.float32)
            sky = sky * (1 - w) + low * w
    return cv2.GaussianBlur(sky, (0, 0), 2.0)


def clouds_alpha(im, fg, stars, cl_y):
    H, W = im.shape[:2]
    yy = np.mgrid[0:H, 0:W][0]
    L = lum(im)
    far = ~dilate(fg, 40) & ~stars
    row = np.zeros((H, 3), np.float32)
    for y in range(H):
        v = far[y]
        if v.sum() < 20:
            row[y] = row[y - 1]
            continue
        px = im[y, v]
        Ls = lum(px)
        row[y] = px[Ls <= np.percentile(Ls, 20)].mean(0)
    row = cv2.GaussianBlur(row[:, None, :], (1, 0), sigmaX=0.1, sigmaY=25)[:, 0, :]
    Lrow = lum(row)[:, None]
    a = np.clip((L - Lrow - 0.02) / 0.09, 0, 1)
    a *= ~dilate(fg, 130)
    a *= np.clip((yy - cl_y) / 60.0, 0, 1)
    a = cv2.GaussianBlur(a.astype(np.float32), (0, 0), 2.0)
    a[stars & (a < 0.5)] = 0
    big = keep_big(cv2.morphologyEx((a > 0.3).astype(np.uint8), cv2.MORPH_OPEN, disk(8)).astype(bool), 20000)
    a = np.where(dilate(big, 10), a, 0)
    return cv2.GaussianBlur(a.astype(np.float32), (0, 0), 1.0)


def house_alpha(im, y_from, y_to):
    """Дом снизу от линии крыши: по каждому столбцу — первый скачок яркости вверх."""
    H, W = im.shape[:2]
    L = lum(im) * 255
    edge = np.zeros(W, np.float32)
    for x in range(W):
        col = cv2.GaussianBlur(L[:, x:x + 1], (1, 5), 0)[:, 0]
        d = col[y_from + 4:y_to + 4] - col[y_from - 4:y_to - 4]
        idx = np.nonzero(d > 35)[0]
        edge[x] = y_from + (idx[0] if len(idx) else (y_to - y_from))
    med = cv2.medianBlur(edge.astype(np.float32).reshape(1, -1), 5).ravel() if False else edge
    # робастно: медиана в окне 61
    k = 61
    pad = np.pad(edge, k // 2, mode='edge')
    med = np.array([np.median(pad[i:i + k]) for i in range(W)], np.float32)
    good = np.abs(edge - med) < 12
    xs = np.arange(W)
    edge2 = np.interp(xs, xs[good], edge[good])
    yy = np.mgrid[0:H, 0:W][0].astype(np.float32)
    a = np.clip((yy - (edge2[None, :] - 2.5)) / 3.0, 0, 1)
    return a.astype(np.float32), edge2


def cut_frame(name, path, cl_y=None, house=None, extra_imgs=()):
    im = load(f'{FR}/{path}')[..., :3]
    H, W = im.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W]
    lin = to_lin(im)
    a_house = np.zeros((H, W), np.float32)
    ymax = None
    if house:
        a_house, edge = house_alpha(im, *house)
        ymax = int(edge.max()) + 5
    fg = fg_mask(im, ymax=ymax)
    fg &= a_house < 0.5
    for e in extra_imgs:   # объединение маски с другим кадром (кадр 6)
        fg |= fg_mask(load(f'{FR}/{e}')[..., :3], ymax=ymax) & (a_house < 0.5)
    fg = fill_holes(fg)
    stars = star_mask(im, thr=0.04, win=61, max_area=30000) & ~dilate(fg, 30) & (a_house < 0.01)
    stars = dilate(stars, 3)
    a_cl = clouds_alpha(im, fg, stars, cl_y) if cl_y is not None else np.zeros((H, W), np.float32)
    sky = sky_model(im, fg, stars, a_cl, cl_y)
    if house:
        # небо под домом — продолжить строки неба
        e = int(edge.min()) - 20
        sky[e:] = sky[e - 1:e]
    sky_lin = to_lin(sky)
    a_moon = soft(fg, 2)

    # звёзды
    star_add = np.clip(lin - sky_lin, 0, 1) * stars[..., None]
    n, lab, st, cen = cv2.connectedComponentsWithStats(stars.astype(np.uint8), 8)
    grp = np.random.default_rng(5).integers(0, 3, n)
    grp[0] = -1
    sgrp = grp[lab]
    ext_add = np.concatenate([star_add[:TOP][::-1], star_add], 0)
    ext_grp = np.concatenate([sgrp[:TOP][::-1], sgrp], 0)
    save_stars(f'{OUT}/{name}_stars.png', ext_add, ext_grp)
    top = sky[:40].mean(0, keepdims=True)
    grad = np.linspace(0.85, 1.0, TOP, dtype=np.float32)[:, None, None]
    sky_ext = np.concatenate([np.clip(top * grad, 0, 1), sky], 0)
    save_rgb(f'{OUT}/{name}_sky.png', sky_ext)

    # ореол
    dist = cv2.distanceTransform((~fg).astype(np.uint8), cv2.DIST_L2, 5)
    fall = np.clip(1 - dist / 420.0, 0, 1) ** 1.5
    fall *= (1 - a_cl) * (1 - a_house) * (~stars) * (~fg)
    glow = np.clip(lin - sky_lin, 0, 1) * fall[..., None]
    hole = dilate(fg, 4) | stars
    zone = ~hole & (a_cl < 0.05) & (a_house < 0.05)
    gfill = norm_conv(glow, zone, scale=4, sigma=6)
    glow = np.where(hole[..., None], gfill * np.clip(1 - dist / 420.0, 0.3, 1)[..., None], glow)

    bm = bbox((glow.max(-1) > 0.002) | fg, 4)
    save_rgba(f'{OUT}/{name}_moon.png', crop(im, bm), crop(a_moon, bm))
    save_add(f'{OUT}/{name}_glow.png', crop(glow, bm))
    meta = {'moon_off': bm[:2], 'moon_bbox_fg': list(bbox(fg, 0))}
    for e in extra_imgs:
        im2 = load(f'{FR}/{e}')[..., :3]
        save_rgba(f'{OUT}/{name}_moon_{e[:2]}.png', crop(im2, bm), crop(a_moon, bm))
    if cl_y is not None:
        a3 = a_cl[..., None]
        cl_lin = np.where(a3 > 0.02, (lin - (1 - a3) * sky_lin) / np.maximum(a3, 0.02), lin)
        bc = bbox(a_cl > 0.003, 2)
        save_rgba(f'{OUT}/{name}_clouds.png', crop(to_srgb(np.clip(cl_lin, 0, 1)), bc), crop(a_cl, bc))
        meta['clouds_off'] = bc[:2]
    if house:
        bh = bbox(a_house > 0.003, 0)
        save_rgba(f'{OUT}/{name}_house.png', crop(im, bh), crop(a_house, bh))
        meta['house_off'] = bh[:2]
    json.dump(meta, open(f'{OUT}/{name}_meta.json', 'w'), indent=1)

    # проверка
    comp = sky_lin + np.clip(lin - sky_lin, 0, 1) * stars[..., None] + glow * (1 - a_moon[..., None])
    comp = comp * (1 - a_moon[..., None]) + lin * a_moon[..., None]
    for a in (a_cl, a_house):
        comp = comp * (1 - a[..., None]) + lin * a[..., None]
    chk = to_srgb(comp)
    d = np.abs(chk - im).mean(-1)
    print(name, 'diff', round(float(d.mean()), 4), round(float(np.percentile(d, 99)), 4))
    small = lambda x: cv2.resize(x, (307, 550), interpolation=cv2.INTER_AREA)
    rgb = lambda m: np.repeat(m[..., None], 3, -1)
    save_rgb(f'{OUT}/_{name}_check.jpg', np.hstack([small(im), small(chk), small(rgb(a_moon)),
                                                     small(rgb(np.maximum(a_cl, a_house))), small(sky)]))


if __name__ == '__main__':
    which = sys.argv[2:] or ['K5', 'K8']
    if 'K5' in which:
        cut_frame('k5', FILES['K5'], cl_y=1900 if HERO == 'boy' else 1850, extra_imgs=(FILES['K6'],))
    if 'K8' in which:
        cut_frame('k8', FILES['K8'], house=(1150, 1480) if HERO == 'boy' else (1150, 1480))
