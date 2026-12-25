"""«Растение» магазина целиком: с кончиками листьев и без чужих веток.

    python3 tool/cut_plant.py

Заказчик 24.12: «Да, исправить» — дорисовать кончики листьев, остальное не
трогать. В игровой у пальмы в горшке два листа справа обрывались ровной
вертикальной линией, у верхнего левого был срезан самый кончик, а слева
висели две перистые ветки чужого растения. Виновата нарезка листа магазина
(`tool/cut_shop.py`): она режет прямоугольниками, а кроны соседей заходят
друг на друга.

На самом листе (`assets/shop/sheets/s1_plants_baskets.png`) кончики целы:
они не нарисованы заново, а взяты оттуда — продолжение тех же листьев, без
шва. Каждый пиксель прежней вырезки остаётся как был. Меняется только левый
край, где на наши листья заходят ветки соседа:

- ветки убраны; у верхнего левого листа край под веткой проведён по его же
  видимой кромке (EDGE);
- кончик нижнего левого листа ветка закрывала, в просветах между её иголками
  видны сам лист и его светлая кайма. По этим просветам проведён контур
  (TOP, END, LOW) и взят цвет — между двумя открытыми срезами листа (FAR и
  NEAR), вдоль него; мелкие жилки — с соседнего открытого куска этого же
  листа, сдвигом вдоль оси, без отражения.

Поля слева и справа одинаковые (SIDE): справа место заняли листья, слева
столько же пустого, поэтому кашпо осталось на прежнем месте картинки — и в
карточке магазина, и в комнате (вещь встаёт серединой картинки). Обрезать
эти поля нельзя: вещь в `clean_cut.FRAMED`.

Пишет `assets/shop/cut/s1_plants_baskets_02_full.png` (строка `plant` в
`assets/shop/mapping.json`); прежняя вырезка `…_02.png` остаётся.
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.interpolate import UnivariateSpline, splev, splprep

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / 'assets/shop/sheets/s1_plants_baskets.png'
OUT = ROOT / 'assets/shop/cut/s1_plants_baskets_02_full.png'

# Прежняя вырезка на листе магазина: x 284…562, y 7…468.
OLD = (284, 7, 563, 469)
# Самый длинный лист справа кончается на x 607 — на 45 px дальше вырезки.
SIDE = 45
POT = (437, 400)                       # точка кашпо: «наше» — что с ним связано

# Дальше координаты — центры пикселей листа магазина.

# Нижний край верхнего левого листа там, где под ним ветка соседа: строка →
# x кромки. Замер по светлой кайме листа и по прозрачности.
EDGE = {
    110: 301.75, 111: 302.25, 112: 302.75, 113: 303.2, 114: 304.0,
    115: 305.5, 116: 306.8, 117: 308.3, 118: 309.5, 119: 310.7,
    120: 312.4, 121: 313.6, 122: 314.7, 123: 315.8, 124: 316.7,
    125: 317.8, 126: 319.2, 127: 320.5, 128: 322.1, 129: 323.6,
    130: 324.7, 131: 325.4, 132: 326.6, 133: 328.2, 134: 330.0,
    135: 331.8, 136: 333.35, 137: 334.95, 138: 336.0, 139: 337.6,
    140: 339.05,
}

# Нижний левый лист: верхняя кромка (справа налево), кончик, нижняя кромка
# (слева направо). Правее x 322 вверху и 324 внизу — чистый край картинки.
TOP = [(348, 210.99), (344, 209.10), (340, 207.56), (336, 206.79),
       (332, 206.44), (327, 206.36), (322, 206.55), (318, 206.7),
       (314, 207.0), (310, 207.55), (306, 208.35), (302.5, 209.45),
       (299.6, 210.75)]
END = [(298.0, 212.05)]
LOW = [(299.4, 213.35), (302, 214.5), (305, 215.65), (308, 216.7),
       (312, 217.85), (316, 218.8), (320, 219.75), (324, 221.15),
       (328, 223.25), (332, 225.45), (336, 227.74), (340, 230.16),
       (344, 233.12), (348, 235.57)]
# Средняя жилка этого листа: у кончика она выходит на верхнюю кромку.
RIB = [(322, 210), (326, 213), (330, 216.8), (334, 219.6), (338, 222),
       (342, 224.9), (346, 227.8), (348, 229)]
FAR, NEAR = (303, 305), (319, 321)     # столбцы открытых срезов листа
SHIFT = 24                             # жилки берутся на столько px правее
VEINS = 0.6                            # их сила

FINE = 8          # во сколько раз мельче пикселя считаются контур и цвет
SOFT = 0.40       # мягкость края вырезки, px (замер по чистым краям листьев)
SOLID = 0.965     # непрозрачность листа у самого края вырезки


def coverage(polygon, box):
    """Доля пикселя под контуром — с тем же мягким краем, что у вырезки."""
    x0, y0, x1, y1 = box
    mask = Image.new('L', ((x1 - x0) * FINE, (y1 - y0) * FINE), 0)
    ImageDraw.Draw(mask).polygon(
        [((x - x0 + 0.5) * FINE - 0.5, (y - y0 + 0.5) * FINE - 0.5)
         for x, y in polygon], fill=255)
    fine = ndimage.gaussian_filter(np.asarray(mask) / 255.0, SOFT * FINE)
    return fine.reshape(y1 - y0, FINE, x1 - x0, FINE).mean(axis=(1, 3))


def ramp(values, a, b):
    """Плавно от 0 в точке a до 1 в точке b."""
    t = np.clip((values - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def sample(channels, x, y):
    return np.dstack([ndimage.map_coordinates(channels[..., i], [y, x], order=3, mode='nearest')
                      for i in range(3)])


def spread(rgb, sure):
    """Цвет листа (sure), продолженный за край: на самом краю свой цвет
    пикселя смешан с веткой, что была под листом."""
    out = np.zeros_like(rgb)
    done = np.zeros(sure.shape, bool)
    for sigma in (0.8, 2.4):
        weight = ndimage.gaussian_filter(sure.astype(float), sigma)
        smear = np.dstack([ndimage.gaussian_filter(rgb[..., i] * sure, sigma) for i in range(3)])
        take = (weight > 0.02) & ~done
        out[take] = smear[take] / weight[take][:, None]
        done |= take
    return out


def lay(part, mix, rgb, alpha):
    """Кладёт новый цвет и непрозрачность в кусок листа с долей mix."""
    part[..., :3] += (rgb - part[..., :3]) * mix[..., None]
    part[..., 3] += (alpha - part[..., 3]) * mix


def fix_edge(px):
    """Верхний левый лист: ветка из-под его нижнего края убрана."""
    box = x0, y0, x1, y1 = 290, 104, 350, 146
    rows = np.array(sorted(EDGE))
    line = UnivariateSpline(rows, [EDGE[r] for r in rows], s=1)
    ys = np.linspace(rows[0] - 1, rows[-1] + 1, 200)
    cov = coverage([*zip(line(ys), ys), (x1 + 9, rows[-1] + 1), (x1 + 9, rows[0] - 1)], box)
    part = px[y0:y1, x0:x1]
    xx, yy = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
    sure = cov > 0.97
    # Сверху и снизу к чистому краю самой картинки — плавно; то, что целиком
    # за листом, убирается сразу.
    mix = np.minimum(ramp(yy, 111, 114), 1 - ramp(yy, 137, 140))
    mix = np.where((cov < 0.004) & (yy > 110) & (yy < 142), 1, mix)
    near = (yy >= rows[0]) & (yy <= rows[-1] + 1) & (xx < line(np.clip(yy, rows[0], rows[-1])) + 6)
    lay(part, mix * near,
        np.where(sure[..., None], part[..., :3], spread(part[..., :3], sure)),
        np.where(sure, part[..., 3], cov * SOLID * 255))


def fix_tip(px):
    """Нижний левый лист: кончик, который закрывала ветка."""
    box = x0, y0, x1, y1 = 290, 200, 352, 240
    tck, _ = splprep(np.array(TOP + END + LOW).T, s=0.15)
    curve = np.array(splev(np.linspace(0, 1, 1200), tck)).T
    cov = coverage([*curve, (348, 222)], box)
    end = int(np.argmin(curve[:, 0]))
    top, low = curve[end::-1], curve[end:]
    top_y = lambda x: np.interp(x, top[:, 0], top[:, 1])  # noqa: E731
    low_y = lambda x: np.interp(x, low[:, 0], low[:, 1])  # noqa: E731

    # Мелкая сетка пикселей; t — поперёк листа: 0 — верхняя кромка, 1 — нижняя.
    gx, gy = np.meshgrid(x0 + (np.arange((x1 - x0) * FINE) + 0.5) / FINE - 0.5,
                         y0 + (np.arange((y1 - y0) * FINE) + 0.5) / FINE - 0.5)
    t = np.clip((gy - top_y(gx)) / np.maximum(low_y(gx) - top_y(gx), 0.8), 0, 1)
    rgb = px[..., :3].copy()

    def section(columns):
        """Цвет листа на открытом срезе по t — без полупикселя самого края."""
        cut = [np.full_like(gx, x) for x in range(columns[0], columns[1] + 1)]
        return sum(sample(rgb, x, top_y(x) + 0.5 + t * (low_y(x) - top_y(x) - 1))
                   for x in cut) / len(cut)

    near = ramp(gx, sum(FAR) / 2, sum(NEAR) / 2)[..., None]
    paint = section(FAR) * (1 - near) + section(NEAR) * near
    # Жилки: мелкие перепады открытого куска листа между средней жилкой и
    # нижней кромкой (у кончика от листа видна как раз эта половина).
    detail = rgb - np.dstack([ndimage.gaussian_filter(rgb[..., i], 1.4) for i in range(3)])
    sx = np.clip(gx + SHIFT, RIB[0][0], RIB[-1][0])
    rib = np.interp(sx, *zip(*RIB))
    paint += VEINS * sample(detail, sx, rib + t * (low_y(sx) - rib))
    paint = np.clip(paint, 0, 255).reshape(y1 - y0, FINE, x1 - x0, FINE, 3).mean(axis=(1, 3))

    part = px[y0:y1, x0:x1]
    xx = np.arange(x0, x1) * np.ones((y1 - y0, 1))
    new = 1 - ramp(xx, 318.5, 323.5)            # 1 — кончик, 0 — сама картинка
    sure = cov > 0.97
    inner = part[..., :3] + (paint - part[..., :3]) * new[..., None]
    solid = np.maximum(part[..., 3], SOLID * 255)
    solid += (SOLID * 255 - solid) * new
    lay(part, 1 - ramp(xx, 328, 332),           # дальше край — свой, чистый
        np.where(sure[..., None], inner, spread(inner, sure)),
        np.where(sure, solid, cov * SOLID * 255))


def main() -> int:
    sheet = np.asarray(Image.open(SHEET).convert('RGBA'))
    px = sheet.astype(np.float64)
    fix_edge(px)
    fix_tip(px)
    px = np.clip(np.rint(px), 0, 255).astype(np.uint8)

    # Одно растение: всё, что с его кашпо не связано, — соседи по листу.
    labels, _ = ndimage.label(px[..., 3] > 128)
    ours = ndimage.binary_dilation(labels == labels[POT[1], POT[0]], iterations=2)
    px[..., 3] = np.where(ours, px[..., 3], 0)

    left, top, right, bottom = OLD
    frame = px[top:bottom, left - SIDE:right + SIDE]
    Image.fromarray(frame).save(OUT, optimize=True)
    print(f'{OUT.name}: {frame.shape[1]}×{frame.shape[0]}, от листа отличается '
          f'{int(((px != sheet).any(axis=2) & ours & (px[..., 3] > 0)).sum())} пикселей растения')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
