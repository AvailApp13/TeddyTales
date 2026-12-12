"""Бутылочка малыша: из заглушки листа B (цилиндр с крышкой) — детская бутылочка.

Проверка 01.12: заглушка «читается стаканом». Силуэт корпуса не меняется (лапки
вырезаны под него), дорисовывается своё, без генераций:
- соска — купол с шариком за верхом крышки (вдоль оси бутылочки);
- крышка — мягкое жёлтое кольцо (тон шортиков), светотень заглушки сохранена;
- корпус — молочно-белый, сверху чуть прозрачнее («молока меньше»).

    python3 -I tool/rooms/paint_baby_bottle.py            # правит assets/rooms/kitchen/bottle.webp
    python3 -I tool/rooms/paint_baby_bottle.py SRC OUT    # из исходной заглушки в файл

Исходная заглушка (после tool/cut_baby_body.py) хранится рядом:
assets_src/rive/boy/baby/bottle_plain.png. После повторной вырезки запустить снова.
Длина соски за крышкой — NIPPLE (px картинки); в приложении её учитывает
KitchenBaby.nippleIn (соска, а не крышка, встаёт ко рту).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import webp_asset  # noqa: E402  (слои приложения — WebP без потерь, 12.12)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, 'assets_src/rive/boy/baby/bottle_plain.png')
OUT = os.path.join(ROOT, 'assets/rooms/kitchen/bottle.webp')

TILT = math.radians(22)          # наклон оси от вертикали, соска вверху справа (как KitchenBaby.sheetTilt)
NIPPLE = 33                      # насколько соска выступает за крышку, px картинки
RING = (246, 222, 150)           # кольцо — жёлтое, как шортики
MILK = (252, 248, 238)
CLEAR = (226, 236, 246)
NIP = (240, 208, 178)            # силикон соски


def main(src, out):
    im = Image.open(src).convert('RGBA')
    a = np.asarray(im).astype(np.float32)
    al = a[..., 3] / 255.0
    ys, xs = np.nonzero(al > 0.5)
    cx, cy = xs.mean(), ys.mean()
    u = np.array([math.sin(TILT), -math.cos(TILT)])      # вдоль оси к соске
    v = np.array([math.cos(TILT), math.sin(TILT)])       # поперёк
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    t = (xx - cx) * u[0] + (yy - cy) * u[1]              # вдоль оси
    w = (xx - cx) * v[0] + (yy - cy) * v[1]
    t_in = t[al > 0.5]
    t_top, t_bot = t_in.max(), t_in.min()
    length = t_top - t_bot
    # канавка под крышкой: самый тёмный ряд в верхней трети
    lum = a[..., :3].mean(-1)
    rows = np.arange(int(t_top - length * 0.34), int(t_top - 4))
    dark = [lum[(al > 0.9) & (np.abs(t - r) < 1.2) & (np.abs(w) < 30)].mean() for r in rows]
    t_groove = float(rows[int(np.argmin(dark))])
    print('ось: длина %.0f, верх %.0f, канавка %.0f от середины; середина (%.0f, %.0f)' % (length, t_top, t_groove, cx, cy))

    shade = lum / max(1.0, np.percentile(lum[al > 0.9], 97))      # светотень заглушки, 0…~1
    shade = np.clip(shade, 0.55, 1.06)[..., None]
    k = np.clip((t - (t_groove - 2.5)) / 5.0, 0, 1)[..., None]    # 0 — корпус, 1 — крышка
    fill = np.clip((t - (t_bot + (t_groove - t_bot) * 0.62)) / 14.0, 0, 1)[..., None]   # выше уровня молока
    body = np.array(MILK) * (1 - fill) + np.array(CLEAR) * fill
    col = (body * (1 - k) + np.array(RING) * k) * shade
    # мениск молока — тонкая светлая полоска
    men = np.exp(-((t - (t_bot + (t_groove - t_bot) * 0.62)) / 2.2) ** 2)[..., None] * (1 - k)
    col = col * (1 - 0.10 * men) + 255 * 0.10 * men
    res = np.dstack([np.clip(col, 0, 255), a[..., 3:4]])
    bottle = Image.fromarray(res.astype(np.uint8), 'RGBA')

    # соска: купол и шарик, в 4 раза крупнее и уменьшить (сглаживание)
    S = 4
    W, H = im.size
    lay = Image.new('RGBA', (W * S, H * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)

    def pt(tt, ww):
        return ((cx + u[0] * tt + v[0] * ww) * S, (cy + u[1] * tt + v[1] * ww) * S)

    base_t = t_top - 7
    # контур: широкое основание → шейка → шарик
    prof = [(0, 27), (5, 26), (10, 22), (15, 15), (19, 11.5), (23, 11), (27, 11.5), (31, 10.5), (34.5, 7.5), (36.5, 3.5), (37, 0)]
    scale = (NIPPLE + 7) / 37.0
    left = [pt(base_t + tt * scale, -ww) for tt, ww in prof]
    right = [pt(base_t + tt * scale, ww) for tt, ww in reversed(prof)]
    d.polygon(left + right, fill=NIP + (255,))
    lay = lay.filter(ImageFilter.GaussianBlur(S * 0.6))
    # объём: блик слева сверху, тень справа
    arr = np.asarray(lay).astype(np.float32)
    yy4, xx4 = np.mgrid[0:H * S, 0:W * S]
    w4 = ((xx4 / S - cx) * v[0] + (yy4 / S - cy) * v[1])
    lightk = np.clip(1.0 - (w4 + 6) / 34.0 * 0.22, 0.80, 1.10)[..., None]
    arr[..., :3] = np.clip(arr[..., :3] * lightk, 0, 255)
    nip = Image.fromarray(arr.astype(np.uint8), 'RGBA').resize((W, H), Image.LANCZOS)
    hl = Image.new('RGBA', (W * S, H * S), (0, 0, 0, 0))
    dh = ImageDraw.Draw(hl)
    hx, hy = pt(base_t + 27 * scale, -4)
    dh.ellipse([hx - 5 * S, hy - 7 * S, hx + 3 * S, hy + 5 * S], fill=(255, 250, 244, 150))
    hl = hl.filter(ImageFilter.GaussianBlur(S * 1.6)).resize((W, H), Image.LANCZOS)
    nip = Image.alpha_composite(nip, hl)
    # тонкая тёплая кромка соски, чтобы не терялась на мехе
    na = np.asarray(nip).astype(np.float32)
    edge = Image.fromarray(na[..., 3].astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
    ea = np.asarray(edge).astype(np.float32) / 255.0
    rim = np.clip(1 - np.abs(ea - 0.5) * 2.4, 0, 1)[..., None] * 0.22
    na[..., :3] = na[..., :3] * (1 - rim) + np.array([176, 128, 104]) * rim
    nip = Image.fromarray(np.clip(na, 0, 255).astype(np.uint8), 'RGBA')

    outim = Image.alpha_composite(nip, bottle)       # соска — за крышкой
    webp_asset.save(outim, out)
    tip = (cx + u[0] * (t_top + NIPPLE), cy + u[1] * (t_top + NIPPLE))
    cap = (cx + u[0] * t_top, cy + u[1] * t_top)
    print('крышка (%.0f, %.0f) → кончик соски (%.0f, %.0f); записано %s' % (cap + tip + (out,)))


if __name__ == '__main__':
    if len(sys.argv) == 3:
        main(sys.argv[1], sys.argv[2])
    else:
        main(SRC, OUT)
