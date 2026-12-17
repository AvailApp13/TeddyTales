"""Новая ванная (заказчик 01.12, вариант 1): кадр комнаты и передний слой ванны.

    python3 tool/rooms/cut_bath_v2.py

Исходник — `assets_src/rooms/bath_v2/bath_v2_source.png` (1536 × 2752,
Gemini): ванна с пеной посередине, умывальник с зеркалом-мишкой слева,
унитаз справа, коврик с мордочкой впереди. Скрипт повторяемый: те же
байты исходника — те же файлы.

1. **Кадр** `assets/rooms/bath.jpg` — 941 × 1672, 9:16, как `kitchen.jpg`
   и `bedroom.jpg`: исходник уменьшен до ширины 941 (выходит 941 × 1686),
   сверху срезаны 14 px потолка. Рядом без потерь —
   `assets_src/rooms/bath_v2/bath_v2_941.png`.
2. **Передний слой** `assets/rooms/bath/tub_front.png` — передний борт ванны
   с пеной над ним, пиксельная копия того же кадра (резка из уже
   раскодированного `bath.jpg`, чтобы совпасть с фоном точка в точку). В
   ванне мишка сидит **за** ним, как за одеялом в спальне
   (`blanket_front.png`) и за скатертью на кухне: тело ниже пены спрятано.
   Видимый край у слоя один — верхний (`TOP`): по нижним складкам комков
   передней пены перед грудью мишка, по бокам — край пены у борта.
   Край мягкий (`SOFT` px), в полосе края прозрачность ещё умножается на
   яркость пены — край идёт «комочками», а не ровной линией. Пена позади
   мишка (гребень y 830–870) остаётся в фоне. Боковые и нижний края слоя
   на фоне не видны (копия), но всё равно гаснут на `RIM` px — чтобы при
   масштабировании не было шва на границе картинки. Маска — рядом,
   `assets_src/rooms/bath_v2/tub_front_mask.png`.

Печатает рамку слоя в долях кадра для `BathScene` (`lib/widgets/bath_scene.dart`).
Замеры кадра (y, px кадра 941 × 1672) — `docs/living-scene.md`, «Ванная».
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC_DIR = os.path.join(ROOT, 'assets_src/rooms/bath_v2')
SRC = os.path.join(SRC_DIR, 'bath_v2_source.png')
# прежняя 2D-ванная — с 12.12 вне сборки (ванная из 3D, `tool/bath3d/`)
FRAME = os.path.join(ROOT, 'assets_src/legacy/rooms/bath.jpg')
FRONT = os.path.join(ROOT, 'assets_src/legacy/rooms/bath/tub_front.png')

W, H = 941, 1672
CROP_TOP = 14          # потолка срезается сверху, px кадра
JPEG_QUALITY = 88      # ≈300 КБ, как у кухни

# Рамка слоя, px кадра: вся ванна от умывальника до унитаза, от гребня пены
# до низа корпуса (ножки — на полу, мишка их не закрывает).
BOX = (200, 820, 780, 1166)

# Верхний край слоя (x, y), px кадра. Между точками — сплайн Катмулла —
# Рома. Середина — нижние складки комков передней пены перед грудью мишка
# (замер по увеличенному кадру, y ≈869–893). По бокам — «ложбины» до борта
# там, где лапки мальчика в позе 30° (кадр `paw_up_both` на 0,172 с) лежат
# на бортике: лапы на (≈328, 915) и (≈626, 920), под ними край опускается
# ниже кромки борта (y ≈944–947) — лапа ложится поверх борта, рука выходит
# из пены. У девочки там же лапки опущенных рук. Дальше от мишка — край
# пены у борта (y ≈918–921).
TOP = [
    (200, 921), (262, 921), (288, 928), (304, 940), (330, 944),
    (352, 940), (368, 924), (382, 900), (396, 880), (410, 872),
    (422, 869), (452, 873), (474, 881), (492, 889), (520, 893),
    (542, 887), (562, 878), (578, 886), (592, 910), (608, 938),
    (630, 947), (654, 942), (672, 928), (694, 920), (712, 918),
    (780, 918),
]
SOFT = 7               # ширина мягкого края, px
RIM = 5                # боковые и нижний края слоя гаснут, px


def frame_image():
    src = Image.open(SRC).convert('RGB')
    h = round(src.height * W / src.width)
    im = src.resize((W, h), Image.LANCZOS)
    return im.crop((0, CROP_TOP, W, CROP_TOP + H))


def catmull(points, step=1.0):
    """Ломаная из точек сплайна Катмулла — Рома (центростремительного не
    нужно: точки идут по x монотонно)."""
    pts = [points[0]] + list(points) + [points[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = (np.array(p, float) for p in pts[i - 1:i + 3])
        n = max(2, int(abs(p2[0] - p1[0]) / step))
        for k in range(n):
            t = k / n
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(np.array(points[-1], float))
    return np.array(out)


def top_line():
    """y верхнего края для каждого столбца рамки."""
    curve = catmull(TOP)
    xs = np.arange(BOX[0], BOX[2])
    return np.interp(xs, curve[:, 0], curve[:, 1])


def smooth(u):
    u = np.clip(u, 0, 1)
    return u * u * (3 - 2 * u)


def mask(rgb):
    """Прозрачность слоя 0…1 в рамке [BOX]."""
    x0, y0, x1, y1 = BOX
    ys = np.arange(y0, y1)[:, None] + 0.5
    edge = top_line()[None, :]
    # мягкий край: 0 — над линией на SOFT/2, 1 — под ней на SOFT/2
    a = smooth((ys - edge + SOFT / 2) / SOFT)
    # в полосе края — «комочки»: светлые места пены непрозрачнее тени
    # между комками (яркость 0…1 от тени 205 до света 245); у самой линии
    # сильнее всего, за SOFT px от неё — уже нет, ниже слой сплошной
    # (борт, корпус, свисающая пена)
    lum = rgb[..., :3].astype(float) @ np.array([0.299, 0.587, 0.114])
    lum = ndimage.uniform_filter(lum, 3)
    lumpy = smooth((lum - 205) / 40)
    near = 1 - smooth(np.abs(ys - edge) / SOFT)
    a = a * (1 - 0.45 * near * (1 - lumpy))
    # края рамки гаснут: на фоне их не видно, а шва на границе картинки нет
    h, w = a.shape
    yy, xx = np.mgrid[0:h, 0:w]
    fade = np.minimum.reduce([smooth((xx + 0.5) / RIM), smooth((w - xx - 0.5) / RIM),
                              smooth((h - yy - 0.5) / RIM)])
    return np.clip(a * fade, 0, 1)


def main():
    os.makedirs(os.path.dirname(FRONT), exist_ok=True)
    im = frame_image()
    im.save(os.path.join(SRC_DIR, 'bath_v2_941.png'), optimize=True)
    im.save(FRAME, quality=JPEG_QUALITY, optimize=True, progressive=False, subsampling=0)
    # передний слой режется из раскодированного кадра — тот же пиксель, что в фоне
    frame = np.asarray(Image.open(FRAME).convert('RGB'))
    x0, y0, x1, y1 = BOX
    rgb = frame[y0:y1, x0:x1]
    a = mask(rgb)
    alpha = np.round(a * 255).astype(np.uint8)
    out = np.dstack([np.where(alpha[..., None] > 0, rgb, 0), alpha])
    Image.fromarray(out.astype(np.uint8), 'RGBA').save(FRONT, optimize=True)
    Image.fromarray(alpha, 'L').save(os.path.join(SRC_DIR, 'tub_front_mask.png'), optimize=True)
    print(f'кадр: {FRAME} {W}×{H}, {os.path.getsize(FRAME) // 1024} КБ')
    print(f'передний слой: {FRONT} {x1 - x0}×{y1 - y0}, {os.path.getsize(FRONT) // 1024} КБ')
    print('BathScene.tubFront = Rect.fromLTWH(%.6f, %.6f, %.6f, %.6f);'
          % (x0 / W, y0 / H, (x1 - x0) / W, (y1 - y0) / H))


if __name__ == '__main__':
    main()
