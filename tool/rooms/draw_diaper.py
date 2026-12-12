"""Предметы сцены «Подгузник» (ванная, новорождённый): свежий подгузник и
свёрнутый старый. Рисуются здесь, без генераций (заказчик 01.12: «предметы
рисуем сами, без кредитов»): мягкая светотень и зерно ткани — «плюшевые»,
как бутылочка и борт ванны; вокруг — запечённый голубой ореол, чтобы белое
читалось на белой ванне и на пару.

    python3 -I tool/rooms/draw_diaper.py            # в assets/rooms/bath/
    python3 -I tool/rooms/draw_diaper.py <папка>    # в свою папку, с листом-контролем

Рамка картинок — 286 × 238 (предмет 256 × 208 и поля ореола по 15 px): числа
`BathBaby.itemSize` в `lib/widgets/bath_baby.dart`.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import webp_asset  # noqa: E402  (слои приложения — WebP без потерь, 12.12)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PROBE = len(sys.argv) > 1
OUT = sys.argv[1] if PROBE else os.path.join(ROOT, 'assets', 'rooms', 'bath')
W, H, SS = 256, 208, 4          # предмет и запас сглаживания
HALO_R = 5                      # размытие ореола, px итоговой картинки
PAD = HALO_R * 3                # поля под ореол
HALO = (96, 140, 200)           # голубой, как тени ванной
w, h = W * SS, H * SS


def P(x, y):                    # доли рамки -> px запаса
    return (x * w, y * h)

def bez(p0, p1, p2, n=40):      # квадратичная кривая
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])
            for t in (i / n for i in range(n + 1))]

def mask_poly(pts):
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return np.asarray(m, np.float32) / 255

def soft_volume(mask, light=(-0.45, -0.7), depth=0.11, rim=22.0, seed=1):
    """Объём «подушки»: к краю темнее, со стороны света светлее; зерно ткани."""
    d = ndi.distance_transform_edt(mask > 0.5)
    edge = np.exp(-d / (rim * SS))                      # 1 у края -> 0 внутри
    # «высота» подушки и её наклон к свету
    height = 1 - np.exp(-d / (30.0 * SS))
    gy, gx = np.gradient(ndi.gaussian_filter(height, 6 * SS))
    lit = -(gx * light[0] + gy * light[1])
    lit = lit / (np.abs(lit).max() + 1e-6)
    shade = 1 - depth * edge + 0.06 * lit
    rng = np.random.default_rng(seed)
    grain = ndi.gaussian_filter(rng.standard_normal(mask.shape), 1.2 * SS)
    grain = grain / (np.abs(grain).max() + 1e-6)
    return np.clip(shade + 0.012 * grain, 0, 1.06), edge

def tint(shade, base, cool=(0.06, 0.025, -0.02)):
    """Цвет: база × светотень; тени чуть холоднее (голубая ванная вокруг)."""
    s = np.clip(shade, 0, 1.05)
    dark = np.clip(1 - s, 0, 1) * 2.2
    rgb = np.stack([base[i] / 255 * s * (1 - cool[i] * dark) for i in range(3)], -1)
    return np.clip(rgb, 0, 1)

def over(dst, rgb, a):
    a = a[..., None]
    out_a = a + dst[..., 3:4] * (1 - a)
    out_rgb = (rgb * a + dst[..., :3] * dst[..., 3:4] * (1 - a)) / np.maximum(out_a, 1e-6)
    return np.dstack([out_rgb, out_a])

def line_layer(segments, width, blur=0.6):
    m = Image.new('L', (w, h), 0)
    dr = ImageDraw.Draw(m)
    for seg in segments:
        dr.line(seg, fill=255, width=int(width * SS), joint='curve')
    return np.asarray(m.filter(ImageFilter.GaussianBlur(blur * SS)), np.float32) / 255

def save(arr, name, halo):
    """Уменьшить до рамки предмета, подложить ореол силой [halo], записать."""
    im = Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    im = im.resize((W, H), Image.LANCZOS)
    big = Image.new('RGBA', (W + 2 * PAD, H + 2 * PAD), (0, 0, 0, 0))
    al = Image.new('L', big.size, 0)
    al.paste(im.getchannel('A'), (PAD, PAD))
    al = al.filter(ImageFilter.GaussianBlur(HALO_R)).point(lambda v: int(min(255, v * 1.3) * halo))
    glow = Image.new('RGBA', big.size, HALO + (0,))
    glow.putalpha(al)
    big.alpha_composite(glow)
    big.alpha_composite(im, (PAD, PAD))
    webp_asset.save(big, os.path.join(OUT, name))
    return big


WHITE = (253, 254, 255)
BLUE = (160, 203, 238)      # ткань кофты/полотенец ванной
BLUE_D = (124, 172, 220)

# ---------------- свежий подгузник ----------------
def fresh():
    top_l, top_r = P(0.10, 0.17), P(0.90, 0.17)
    pts = []
    pts += bez(top_l, P(0.50, 0.205), top_r)                    # пояс чуть провисает
    pts += bez(top_r, P(0.955, 0.19), P(0.945, 0.30))           # правый угол
    pts += bez(P(0.945, 0.30), P(0.94, 0.43), P(0.86, 0.455))   # крыло
    pts += bez(P(0.86, 0.455), P(0.69, 0.50), P(0.665, 0.74))   # вырез под ножку
    pts += bez(P(0.665, 0.74), P(0.655, 0.905), P(0.50, 0.91))  # низ
    pts += bez(P(0.50, 0.91), P(0.345, 0.905), P(0.335, 0.74))
    pts += bez(P(0.335, 0.74), P(0.31, 0.50), P(0.14, 0.455))
    pts += bez(P(0.14, 0.455), P(0.06, 0.43), P(0.055, 0.30))
    pts += bez(P(0.055, 0.30), P(0.045, 0.19), top_l)
    m = mask_poly(pts)
    m = ndi.gaussian_filter(m, 0.6 * SS)
    shade, edge = soft_volume(m, depth=0.19, rim=16.0, seed=3)
    img = np.zeros((h, w, 4), np.float32)
    img = over(img, tint(shade, WHITE), m)
    # пояс: мягкая тень-строчка и мелкая сборка
    band = line_layer([bez(P(0.11, 0.285), P(0.50, 0.318), P(0.89, 0.285))], 1.6, 1.0)
    img = over(img, np.ones((h, w, 3)) * np.array([196, 211, 230]) / 255, band * 0.55 * m)
    ticks = []
    for i in range(15):
        x = 0.16 + i * 0.68 / 14
        y0 = 0.19 + 0.028 * (1 - (2 * (x - 0.5)) ** 2)
        ticks.append([P(x, y0 + 0.012), P(x + 0.004, y0 + 0.07)])
    img = over(img, np.ones((h, w, 3)) * np.array([205, 217, 233]) / 255, line_layer(ticks, 1.1, 0.9) * 0.5 * m)
    # сборка у ножек
    ruf = []
    for t in np.linspace(0.12, 0.9, 9):
        a = bez(P(0.86, 0.455), P(0.69, 0.50), P(0.665, 0.74))[int(t * 40)]
        ruf.append([a, (a[0] + 0.035 * w, a[1] + 0.012 * h)])
        ruf.append([(w - a[0], a[1]), (w - a[0] - 0.035 * w, a[1] + 0.012 * h)])
    img = over(img, np.ones((h, w, 3)) * np.array([203, 215, 232]) / 255, line_layer(ruf, 1.0, 0.9) * 0.5 * m)
    # липучки — два мягких голубых язычка
    for side in (0, 1):
        x0, x1 = (0.015, 0.215) if side == 0 else (0.785, 0.985)
        tm = Image.new('L', (w, h), 0)
        ImageDraw.Draw(tm).rounded_rectangle([P(x0, 0.225), P(x1, 0.375)], radius=0.055 * h, fill=255)
        tmk = ndi.gaussian_filter(np.asarray(tm, np.float32) / 255, 0.9 * SS)
        tsh, _ = soft_volume(tmk, depth=0.16, rim=9.0, seed=7 + side)
        # тень язычка на подгузнике
        sh = ndi.shift(ndi.gaussian_filter(tmk, 3 * SS), (2.5 * SS, 0))
        img = over(img, np.ones((h, w, 3)) * np.array([150, 170, 200]) / 255, sh * 0.22 * m)
        img = over(img, tint(tsh, BLUE, cool=(0.05, 0.02, -0.01)), tmk)
        st = line_layer([[P(x0 + 0.035, 0.30), P(x1 - 0.035, 0.30)]], 2.2, 0.8)
        img = over(img, np.ones((h, w, 3)) * np.array([214, 233, 250]) / 255, st * 0.8 * tmk)
    # рисунок — мордочка мишки, как на коврике и картине ванной
    bm = Image.new('L', (w, h), 0)
    dr = ImageDraw.Draw(bm)
    cx, cy, r = 0.5 * w, 0.575 * h, 0.105 * h
    dr.ellipse([cx - r * 1.12, cy - r * 0.95, cx + r * 1.12, cy + r * 0.95], fill=255)
    for sx in (-1, 1):
        dr.ellipse([cx + sx * r * 0.86 - r * 0.42, cy - r * 1.02 - r * 0.42, cx + sx * r * 0.86 + r * 0.42, cy - r * 1.02 + r * 0.42], fill=255)
    bmk = ndi.gaussian_filter(np.asarray(bm, np.float32) / 255, 0.8 * SS)
    img = over(img, np.ones((h, w, 3)) * np.array(BLUE) / 255, bmk * 0.72 * m)
    fm = Image.new('L', (w, h), 0)
    dr = ImageDraw.Draw(fm)
    for sx in (-1, 1):
        dr.ellipse([cx + sx * r * 0.42 - r * 0.11, cy - r * 0.2 - r * 0.11, cx + sx * r * 0.42 + r * 0.11, cy - r * 0.2 + r * 0.11], fill=255)
    dr.ellipse([cx - r * 0.16, cy + r * 0.12, cx + r * 0.16, cy + r * 0.34], fill=255)
    fmk = ndi.gaussian_filter(np.asarray(fm, np.float32) / 255, 0.6 * SS)
    img = over(img, np.ones((h, w, 3)) * np.array(WHITE) / 255, fmk * 0.95)
    return img

# ---------------- старый, свёрнутый ----------------
def old():
    cx, cy = 0.5 * w, 0.53 * h
    pts = []
    for i in range(120):
        a = i / 120 * 2 * math.pi
        rx = 0.37 * w * (1 + 0.035 * math.sin(3 * a + 0.6) + 0.02 * math.sin(5 * a))
        ry = 0.33 * h * (1 + 0.04 * math.cos(2 * a + 1.0) + 0.02 * math.sin(7 * a))
        pts.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
    m = ndi.gaussian_filter(mask_poly(pts), 1.2 * SS)
    shade, _ = soft_volume(m, depth=0.17, rim=30.0, seed=11)
    img = np.zeros((h, w, 4), np.float32)
    img = over(img, tint(shade, (247, 245, 238), cool=(0.045, 0.03, 0.0)), m)
    # складки свёртка
    folds = [bez(P(0.20, 0.42), P(0.42, 0.30), P(0.70, 0.27)),
             bez(P(0.24, 0.70), P(0.50, 0.83), P(0.74, 0.70)),
             bez(P(0.70, 0.27), P(0.60, 0.50), P(0.74, 0.70)),
             bez(P(0.76, 0.36), P(0.70, 0.50), P(0.78, 0.63)),
             bez(P(0.78, 0.63), P(0.83, 0.50), P(0.76, 0.36))]
    img = over(img, np.ones((h, w, 3)) * np.array([206, 200, 186]) / 255, line_layer(folds, 1.5, 1.2) * 0.55 * m)
    hi = [bez(P(0.22, 0.455), P(0.43, 0.335), P(0.70, 0.305))]
    img = over(img, np.ones((h, w, 3)), line_layer(hi, 1.4, 1.4) * 0.5 * m)
    # липучка, которой свёрток заклеен
    tm = Image.new('L', (w, h), 0)
    tape = [P(0.30, 0.47), P(0.52, 0.425), P(0.54, 0.545), P(0.32, 0.595)]
    ImageDraw.Draw(tm).polygon(tape, fill=255)
    tmk = ndi.gaussian_filter(np.asarray(tm.filter(ImageFilter.GaussianBlur(2.2 * SS)).point(lambda v: 255 if v > 120 else 0), np.float32) / 255, 0.9 * SS)
    sh = ndi.shift(ndi.gaussian_filter(tmk, 3 * SS), (2.5 * SS, 0))
    img = over(img, np.ones((h, w, 3)) * np.array([150, 150, 150]) / 255, sh * 0.2 * m)
    tsh, _ = soft_volume(tmk, depth=0.16, rim=9.0, seed=13)
    img = over(img, tint(tsh, BLUE, cool=(0.05, 0.02, -0.01)), tmk)
    st = line_layer([[P(0.335, 0.53), P(0.52, 0.49)]], 2.0, 0.8)
    img = over(img, np.ones((h, w, 3)) * np.array([214, 233, 250]) / 255, st * 0.8 * tmk)
    return img

f = save(fresh(), 'diaper_fresh.webp', 0.4)
o = save(old(), 'diaper_old.webp', 0.3)
print('diaper_fresh.webp', f.size, os.path.getsize(os.path.join(OUT, 'diaper_fresh.webp')))
print('diaper_old.webp', o.size, os.path.getsize(os.path.join(OUT, 'diaper_old.webp')))

if PROBE:
    # лист-контроль: оба предмета на цветах ванной (коврик, плитка пола, стена,
    # пар) крупно и в размере телефона
    bgs = [(106, 150, 222), (240, 226, 200), (150, 190, 235), (250, 252, 255)]
    sheet = Image.new('RGB', (4 * 320, 2 * 270 + 130), (30, 30, 34))
    for i, bg in enumerate(bgs):
        for j, im in enumerate((f, o)):
            cell = Image.new('RGB', (320, 270), bg)
            cell.paste(im, (17, 16), im)
            sheet.paste(cell, (i * 320, j * 270))
        cell = Image.new('RGB', (320, 130), bg)
        for j, im in enumerate((f, o)):
            s = im.resize((112, 93), Image.LANCZOS)   # ≈ размер на телефоне × 2
            cell.paste(s, (30 + j * 140, 18), s)
        sheet.paste(cell, (i * 320, 540))
    sheet.save(os.path.join(OUT, 'probe_diaper_sheet.png'))
