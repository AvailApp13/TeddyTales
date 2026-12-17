"""Общие помощники для нарезки кадров ролика на слои (без генераций)."""
import numpy as np
import cv2

import os
from pathlib import Path

_ROOT = Path(__file__).resolve().parents[2]
# Рабочая папка сборки (слои, сцены, кадры рендера) — вне репозитория.
BIRTH = os.environ.get('BIRTH_DIR', '/tmp/birth_movie')
# Стартовые кадры ElevenLabs (12.12) — в репозитории, WebP без потерь;
# имена в скриптах — .png, load() подменяет расширение сам.
FR = str(_ROOT / 'assets_src' / 'birth' / 'frames')
LAY = f'{BIRTH}/blender/layers'


def load(path):
    """sRGB 0..1, RGB."""
    if not os.path.exists(path) and path.endswith('.png'):
        alt = path[:-4] + '.webp'
        if os.path.exists(alt):
            path = alt
    im = cv2.imread(path, cv2.IMREAD_UNCHANGED)
    if im.shape[2] == 4:
        im = im[:, :, [2, 1, 0, 3]]
    else:
        im = im[:, :, ::-1]
    return im.astype(np.float32) / 255.0


def to_lin(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def save_rgb(path, rgb):
    out = (np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)
    cv2.imwrite(path, out[:, :, ::-1])


def save_rgba(path, rgb, a):
    out = np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)])
    out = (out * 255 + 0.5).astype(np.uint8)
    cv2.imwrite(path, out[:, :, [2, 1, 0, 3]])


def save_add(path, lin_rgb):
    """Слой «добавить свет»: линейная разница, записана как sRGB."""
    save_rgb(path, to_srgb(np.clip(lin_rgb, 0, 1)))


def lum(rgb):
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def keep_big(mask, min_area):
    n, lab, st, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), 8)
    out = np.zeros(mask.shape, bool)
    for i in range(1, n):
        if st[i, cv2.CC_STAT_AREA] >= min_area:
            out |= lab == i
    return out


def fill_holes(mask):
    m = mask.astype(np.uint8)
    h, w = m.shape
    ff = m.copy()
    pad = np.zeros((h + 2, w + 2), np.uint8)
    cv2.floodFill(ff, pad, (0, 0), 1)
    return (m | (1 - ff)).astype(bool)


def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def dilate(mask, r):
    return cv2.dilate(mask.astype(np.uint8), disk(r)).astype(bool)


def erode(mask, r):
    return cv2.erode(mask.astype(np.uint8), disk(r)).astype(bool)


def soft(mask, r):
    """Мягкий край маски (альфа 0..1)."""
    m = mask.astype(np.float32)
    k = 2 * r + 1
    return cv2.GaussianBlur(m, (k, k), r / 2.0)


def norm_conv(rgb, valid, scale=8, sigma=10):
    """Гладкий фон: размытие только по годным пикселям (на уменьшенной копии)."""
    h, w = valid.shape
    sw, sh = w // scale, h // scale
    v = cv2.resize(valid.astype(np.float32), (sw, sh), interpolation=cv2.INTER_AREA)
    c = cv2.resize(rgb * valid[..., None], (sw, sh), interpolation=cv2.INTER_AREA)
    out = np.zeros_like(c)
    vv = v.copy()
    acc_c = c.copy()
    s = sigma
    filled = np.zeros((sh, sw), bool)
    for _ in range(6):
        k = int(s * 3) * 2 + 1
        bc = cv2.GaussianBlur(acc_c, (k, k), s)
        bv = cv2.GaussianBlur(vv, (k, k), s)
        ok = (bv > 0.02) & ~filled
        out[ok] = bc[ok] / bv[ok, None]
        filled |= ok
        if filled.all():
            break
        s *= 2
    # там, где годные есть, — смешать к исходному среднему
    exact = v > 0.95
    out[exact] = (c[exact] / v[exact, None])
    out = cv2.GaussianBlur(out, (0, 0), 1.5)
    return cv2.resize(out, (w, h), interpolation=cv2.INTER_CUBIC)


def star_mask(rgb, thr=0.05, win=21, max_area=4000):
    L = lum(rgb)
    med = cv2.medianBlur((L * 255).astype(np.uint8), win).astype(np.float32) / 255
    m = (L - med) > thr
    n, lab, st, _ = cv2.connectedComponentsWithStats(m.astype(np.uint8), 8)
    out = np.zeros(m.shape, bool)
    for i in range(1, n):
        if st[i, cv2.CC_STAT_AREA] <= max_area:
            out |= lab == i
    return dilate(out, 3)


def bbox(mask, margin=8, shape=None):
    ys, xs = np.nonzero(mask)
    h, w = mask.shape if shape is None else shape
    return (max(0, int(xs.min()) - margin), max(0, int(ys.min()) - margin),
            min(w, int(xs.max()) + margin + 1), min(h, int(ys.max()) + margin + 1))


def crop(a, b):
    x0, y0, x1, y1 = b
    return a[y0:y1, x0:x1]


def save_stars(path, star_add_lin, groups, ngroups=3):
    """Звёзды одной картинкой: канал = группа мерцания, яркость линейная."""
    L = (star_add_lin[..., 0] * 0.3 + star_add_lin[..., 1] * 0.59 + star_add_lin[..., 2] * 0.11)
    ch = [L * (groups == g) for g in range(ngroups)]
    save_rgb(path, to_srgb(np.clip(np.dstack(ch), 0, 1)))
