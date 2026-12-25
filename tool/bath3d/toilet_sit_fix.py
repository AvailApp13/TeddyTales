"""Мальчик на унитазе — картинка, подогнанная к ригу (п. 32, заказчик 16.12).

Исходник — поза «сидит в профиль влево» из листа ElevenLabs 01.12
(`assets_src/rive/boy/refs/D/03_sit_profile_left.png`). Что меняется:

1. Ухо листа (лепесток) убрано: место заливается гладкой поверхностью
   капюшона по кольцу ткани вокруг (многочлен 2-й степени) + фактура ткани.
2. Цвет — как у рига на экране: средние меха, капюшона и шорт сдвинуты в Lab
   к средним рига на снимке заказчика 18:51 (`32-ref-bath-stand.png`).
3. Ухо — **ухо рига в объёме, повёрнутое на 90° вместе с головой** (заказчик:
   «правильно и профессионально, с расчётом видимости угла при повороте»,
   лист `docs/plan-2026-12-12/32-5-ear-3d.jpg`):
   - картинка уха рига `assets_src/rive/boy/ears_v4/bear_ear_left.png` («D»:
     дуга и прямой шов под капюшоном);
   - дуга — эллипс 139,3 × 149,9 px слоя, значит ухо развёрнуто наружу на
     α = arccos(139,3 / 149,9) ≈ 22°, радиус R = 149,9 px слоя (91 px рига);
   - ухо — плюшевый диск толщиной t = 0,2 диаметра, спереди чашечка
     (глубина 0,3 толщины), спинка — тот же мех чуть темнее;
   - мишка повернулся лицом влево (к зрителю правым боком): X' = −Z,
     Y' = Y; свет слева сверху спереди; рисуется облаком точек с z-буфером,
     спинка и лицевая сторона — наложением;
   - px слоя → px рига ×0,61, px рига → px листа ×1,15 (по «верх капюшона —
     глаза»: 375 px рига = 438 px листа ≈ 1,168; ухо — 1,15, как в макете);
   - шов уха — там же, где ухо листа (x 640), середина уха по высоте — как у
     рига над глазами (глаза листа y 571, рига — 417).

    python3 tool/bath3d/toilet_sit_fix.py

Пишет `assets_src/rooms/bath3d/toilet_sit_boy.png`; дальше —
`python3 tool/bath3d/toilet_sit.py` (слои приложения).
"""
import os

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'assets_src/rive/boy/refs/D/03_sit_profile_left.png')
EAR = os.path.join(ROOT, 'assets_src/rive/boy/ears_v4/bear_ear_left.png')
OUT = os.path.join(ROOT, 'assets_src/rooms/bath3d/toilet_sit_boy.png')

# средние рига на экране (снимок заказчика 18:51): мех, капюшон, шорты
TARGET = [(215, 191, 161), (154, 191, 220), (226, 205, 155)]
# ухо рига: эллипс дуги и шов, px слоя 1333 × 2000
CX, CY, AX, BY = 505.1, 722.0, 139.3, 149.9
SEAM = (np.array([594., 620.]), np.array([392., 834.]))
THICK, CUP = 0.20, 0.30
K_ART, K_SHEET = 0.61, 1.15
EYE_SHEET, EYE_RIG, SEAM_X = 571, 417, 640


def _hsv(a):
    h = cv2.cvtColor(np.ascontiguousarray(a[..., :3]), cv2.COLOR_RGB2HSV_FULL).astype(float)
    return h[..., 0] / 255, h[..., 1] / 255, h[..., 2] / 255


def _soft(a):
    h, s, v = _hsv(a)
    al = a[..., 3] / 255
    g = lambda x, c, w: np.exp(-((x - c) / w) ** 2)
    fur = g(h, 0.085, 0.045) * np.clip((s - 0.06) / 0.08, 0, 1) * np.clip((0.62 - s) / 0.1, 0, 1) * np.clip((v - 0.45) / 0.1, 0, 1)
    blue = np.clip((h - 0.48) / 0.04, 0, 1) * np.clip((0.76 - h) / 0.04, 0, 1) * np.clip((s - 0.06) / 0.06, 0, 1)
    yel = g(h, 0.145, 0.035) * np.clip((s - 0.2) / 0.08, 0, 1) * np.clip((v - 0.55) / 0.1, 0, 1)
    return fur * al, blue * al, yel * al


def remove_ear(sh):
    """Ухо листа — долой: гладкая поверхность капюшона по кольцу ткани."""
    _, blue, _ = _soft(sh)
    inside = ndimage.binary_erosion(sh[..., 3] > 250, iterations=14)
    inside5 = ndimage.binary_erosion(sh[..., 3] > 250, iterations=5)
    box = np.zeros(sh.shape[:2], bool)
    box[300:535, 555:725] = True
    m = ndimage.binary_dilation(box & inside & (blue < 0.6), iterations=10) & box & inside
    yy, xx = np.mgrid[0:sh.shape[0], 0:sh.shape[1]]
    m |= ((((xx - 641) / 92.0) ** 2 + ((yy - 420) / 128.0) ** 2) <= 1) & inside5
    ring = ndimage.binary_dilation(m, iterations=14) & ~ndimage.binary_dilation(m, iterations=3) & inside5 & (blue > 0.6)
    ry, rx = np.nonzero(ring)

    def basis(x, y):
        x = (x - 640) / 100.0
        y = (y - 420) / 100.0
        return np.stack([np.ones_like(x), x, y, x * x, x * y, y * y], -1)

    coef = np.linalg.lstsq(basis(rx.astype(float), ry.astype(float)), sh[ry, rx, :3].astype(float), rcond=None)[0]
    fill = sh[..., :3].astype(float).copy()
    my, mx = np.nonzero(m)
    fill[my, mx] = basis(mx.astype(float), my.astype(float)) @ coef
    src = sh[360:520, 725:805, :3].astype(float)
    hp = src - ndimage.gaussian_filter(src, (4, 4, 0))
    tex = np.zeros_like(fill)
    for y0 in range(280, 540, 160):
        for x0 in range(550, 730, 80):
            hh, ww = min(160, sh.shape[0] - y0), min(80, sh.shape[1] - x0)
            tex[y0:y0 + hh, x0:x0 + ww] = hp[:hh, :ww]
    mw = ndimage.gaussian_filter(m.astype(float), 3)[..., None]
    sm = ndimage.gaussian_filter(fill, (5, 5, 0))
    sh[..., :3] = np.clip(sh[..., :3] * (1 - mw) + (sm + 0.7 * tex) * mw, 0, 255).astype(np.uint8)
    return sh


def recolor(sh):
    """Мех, капюшон, шорты — средние как у рига на экране (сдвиг в Lab)."""
    lab = lambda a: cv2.cvtColor(np.ascontiguousarray(a[..., :3]), cv2.COLOR_RGB2LAB).astype(float)
    lab1 = lambda c: cv2.cvtColor(np.uint8([[c]]), cv2.COLOR_RGB2LAB)[0, 0].astype(float)
    h, s, v = _hsv(sh)
    op = sh[..., 3] > 200
    hard = [(abs(h - 0.085) < 0.04) & (s > 0.12) & (s < 0.55) & (v > 0.55) & op,
            (h > 0.52) & (h < 0.64) & (s > 0.10) & (v > 0.6) & op,
            (abs(h - 0.145) < 0.03) & (s > 0.25) & (v > 0.6) & op]
    out = lab(sh)
    for k, (wk, mk) in enumerate(zip(_soft(sh), hard)):
        src = tuple(int(c) for c in sh[mk][:, :3].mean(0))
        out += wk[..., None] * (lab1(TARGET[k]) - lab1(src))
        print(['мех', 'капюшон', 'шорты'][k], src, '→', TARGET[k])
    sh[..., :3] = cv2.cvtColor(np.clip(out, 0, 255).astype(np.uint8), cv2.COLOR_LAB2RGB)
    return sh


def ear_profile():
    """Ухо рига в объёме, повёрнутое на 90°: картинка (px листа), сдвиг её
    угла от середины уха и середина шва (px листа)."""
    E = np.asarray(Image.open(EAR).convert('RGBA')).astype(np.float64)
    alpha = np.arccos(AX / BY)
    R = BY
    p0, p1 = SEAM
    uu = (p1 - p0) / np.linalg.norm(p1 - p0)
    nn = np.array([uu[1], -uu[0]])
    if (np.array([CX, CY]) - p0) @ nn > 0:
        nn = -nn
    sag = ((np.array([CX, CY]) - p0) @ nn) + R
    t = THICK * 2 * R
    ys, xs = np.mgrid[540:860:0.22, 330:620:0.22]
    ys, xs = ys.ravel(), xs.ravel()
    al = ndimage.map_coordinates(E[..., 3], [ys, xs], order=1)
    d = (np.c_[xs, ys] - p0) @ nn
    keep = (al > 8) & (d > 0.14 * sag)             # без тянутого основания у шва
    xs, ys, al, d = xs[keep], ys[keep], al[keep], d[keep]
    al = al * np.clip((d - 0.14 * sag) / (0.07 * sag), 0, 1)
    Eb = E.copy()
    mean = E[E[..., 3] > 200][:, :3].mean(0)
    for c in range(3):
        Eb[..., c] = np.where(E[..., 3] > 230, E[..., c], mean[c])
    rgb = np.stack([ndimage.map_coordinates(Eb[..., c], [ys, xs], order=1) for c in range(3)], 1)
    rgb_back = np.stack([ndimage.map_coordinates(ndimage.gaussian_filter(Eb[..., c], 6), [ys, xs], order=1) for c in range(3)], 1)
    u = (xs - CX) / np.cos(alpha)
    v = ys - CY
    rho2 = np.clip((u ** 2 + v ** 2) / R ** 2, 0, 1)
    zf = t * (0.5 * np.sqrt(1 - rho2) - CUP * (1 - rho2))
    zb = -0.5 * t * np.sqrt(1 - rho2)
    h = np.array([np.cos(alpha), 0, np.sin(alpha)])
    n = np.array([-np.sin(alpha), 0, np.cos(alpha)])
    yv = np.array([0, 1., 0])

    def normal(sign):
        s = np.sqrt(np.maximum(1 - rho2, 1e-6))
        dz = t * (-0.25 / s + CUP) if sign > 0 else t * (0.25 / s)
        Pu = h[None, :] + (dz * 2 * u / R ** 2)[:, None] * n
        Pv = yv[None, :] + (dz * 2 * v / R ** 2)[:, None] * n
        N = np.cross(Pu, Pv)
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        N[(N @ n * sign) < 0] *= -1
        return N

    prof = lambda P: np.c_[-P[:, 2], P[:, 1], -P[:, 0]]
    light = np.array([-0.45, -0.55, 0.70])
    light /= np.linalg.norm(light)
    layers = []
    for sign, z, mul, col, a in ((-1, zb, 0.92, rgb_back, np.where(al > 8, np.clip(al * 3, 0, 255), 0)),
                                 (1, zf, 1.0, rgb, al)):
        P = prof(u[:, None] * h + v[:, None] * yv + z[:, None] * n)
        lam = np.clip(prof(normal(sign)) @ light, 0, 1)
        layers.append((P[:, :2], P[:, 2], col * mul * (0.72 + 0.34 * lam)[:, None], a))
    k, ss = K_ART * K_SHEET, 4
    allp = np.vstack([l[0] for l in layers]) * k * ss
    x0, y0 = allp.min(0) - 8 * ss
    x1, y1 = allp.max(0) + 8 * ss
    Wd, Hd = int(x1 - x0) + 1, int(y1 - y0) + 1

    def splat(P2, depth, col, a):
        q = P2 * k * ss
        img = np.zeros((Hd, Wd, 4))
        xi = np.clip((q[:, 0] - x0).astype(int), 0, Wd - 1)
        yi = np.clip((q[:, 1] - y0).astype(int), 0, Hd - 1)
        o = np.argsort(depth)
        img[yi[o], xi[o], :3] = col[o]
        img[yi[o], xi[o], 3] = a[o]
        filled = img[..., 3] > 0
        for _ in range(3):
            m = (~filled) & (ndimage.grey_dilation(img[..., 3], size=3) > 0)
            cnt = ndimage.uniform_filter(filled.astype(float), 3)
            for c in range(4):
                avg = ndimage.uniform_filter(np.where(filled, img[..., c], 0), 3) / np.maximum(cnt, 1e-6)
                img[..., c] = np.where(m, avg, img[..., c])
            filled = img[..., 3] > 0
        return img

    back, front = splat(*layers[0]), splat(*layers[1])
    af, ab = front[..., 3:4] / 255, back[..., 3:4] / 255
    a_out = af + ab * (1 - af)
    c_out = (front[..., :3] * af + back[..., :3] * ab * (1 - af)) / np.maximum(a_out, 1e-6)
    small = cv2.resize(np.dstack([c_out * a_out, a_out]), (Wd // ss, Hd // ss), interpolation=cv2.INTER_AREA)
    a_ = small[..., 3:4]
    c_ = np.where(a_ > 1e-3, small[..., :3] / np.maximum(a_, 1e-3), 0)
    img = np.dstack([np.clip(c_, 0, 255), np.clip(a_[..., 0] * 255, 0, 255)]).astype(np.uint8)
    mid = (p0 + p1) / 2 - [CX, CY]
    seam_x = -((mid[0] / np.cos(alpha)) * h[2]) * k
    vis = np.vstack([l[0] for l in layers])[np.concatenate([layers[0][3], layers[1][3]]) > 128]
    w_rig, h_rig = np.ptp(vis[:, 0]) * K_ART, np.ptp(vis[:, 1]) * K_ART
    print('ухо: α %.1f°, R %.0f px рига, сбоку %.0f × %.0f px рига' % (np.degrees(alpha), R * K_ART, w_rig, h_rig))
    return Image.fromarray(img, 'RGBA'), (x0 / ss, y0 / ss), seam_x


def main():
    sh = np.asarray(Image.open(SRC).convert('RGBA')).copy()
    sh = recolor(remove_ear(sh))
    ear, off, seam_x = ear_profile()
    base = Image.fromarray(sh, 'RGBA')
    cy = EYE_SHEET + ((CY * K_ART - 135) - EYE_RIG) * K_SHEET   # середина уха — как у рига
    cx = SEAM_X - seam_x
    ox, oy = round(cx + off[0]), round(cy + off[1])
    a = np.zeros(base.size[::-1])
    a[oy:oy + ear.height, ox:ox + ear.width] = np.asarray(ear)[..., 3] / 255
    shadow = ndimage.gaussian_filter(ndimage.shift(a, (6, 7)), 5) * 0.22
    b = np.asarray(base).astype(float)
    b[..., :3] *= 1 - shadow[..., None]
    base = Image.fromarray(b.astype(np.uint8), 'RGBA')
    base.alpha_composite(ear, (ox, oy))
    base.save(OUT, optimize=True)
    print('ухо на листе: x', ox, ox + ear.width, 'y', oy, oy + ear.height, '→', os.path.relpath(OUT, ROOT))


if __name__ == '__main__':
    main()
