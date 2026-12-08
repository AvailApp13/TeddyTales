"""Вид за окном игровой — слои для приложения (lib/widgets/day_window.dart).

Берёт рендер улицы (outdoor_yard.py: sky, clouds, far, street, yard, tree —
PNG ×2 по рамке VIEW_RECT, облака — во всю ширину кадра с запасом EXT),
маску стекла (scene.py --only glass --scale 2) и кадры ласточки
(outdoor_swallow.py) и кладёт в assets/rooms/nursery/window/ семь файлов:

  sky.webp       небо; его альфа — стекло (всё, что не стекло, — прозрачно);
  sun_glow.webp  ореол солнца, складывается со светом (BlendMode.plus),
                 уже умножен на стекло и на 0,6 — в приложении «дышит»
                 прозрачностью 0,64…1;
  clouds.webp    лента облаков на весь кадр (941 px), свёрнута в петлю без
                 шва: облака, ушедшие за правый край, выходят слева; по
                 высоте — CLOUD_V, где сквозь стекло видно небо;
  swallows.webp  7 кадров ласточки в ряд (6 взмахов + планирование);
  town.webp      даль и улица одним слоем (оба неподвижны);
  yard.webp      двор (кусты качаются, забор — нет);
  tree.webp      дерево двора (качается от ствола).

Все слои, кроме облаков и ласточек, — по рамке CROP (стекло с запасом на
качание), ×2. Числа для приложения печатаются в конце.

  python tool/nursery3d/window_pack.py --render <папка outdoor_yard>
      --glass <glass.png> --swallow <папка кадров> [--room]

--room — заодно отделка с прозрачным стеклом (trim.webp) и картинка
комнаты по умолчанию (nursery3d.jpg) со статичным видом в окне: так при
каждой смене вида. Свет комнаты не пересчитывается.
"""

import argparse
import math
import pathlib
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import scene as S  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / 'assets/rooms/nursery/window'

RS = 2.0                                  # слои вдвое крупнее кадра
U0, U1, V0, V1 = S.VIEW_RECT              # рамка рендера, px кадра
CROP = (101, 227, 170, 748)               # рамка слоёв в приложении, px кадра
CLOUD_V = (176, 578)                      # облака: где сквозь стекло видно небо
EXT = 160                                 # запас облаков по бокам (outdoor_yard.EXT)
SWALLOW_FRAME = (80, 64)                  # кадр ласточки в ленте, px
GLOW_GAIN = 0.6                           # сила ореола в полную силу


def load(path):
    return np.asarray(Image.open(path).convert('RGBA')).astype(np.float32) / 255


def save(arr, name, **kw):
    im = Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    path = OUT / name
    im.save(path, quality=kw.get('quality', 90), method=6, exact=False)
    print(f'{name:14s} {im.width:4d} × {im.height:4d}  {path.stat().st_size // 1024:4d} КБ')
    return im


def crop(arr):
    """Из рамки рендера VIEW_RECT — в рамку CROP."""
    x0, x1 = int((CROP[0] - U0) * RS), int((CROP[1] - U0) * RS)
    y0, y1 = int((CROP[2] - V0) * RS), int((CROP[3] - V0) * RS)
    return arr[y0:y1, x0:x1]


def over(dst, src):
    a = src[..., 3:4]
    out = dst.copy()
    out[..., :3] = src[..., :3] * a + dst[..., :3] * (1 - a)
    out[..., 3:4] = a + dst[..., 3:4] * (1 - a)
    return out


def sun_glow(shape, glass):
    """Ореол солнца: три мягких пятна вокруг диска (как в утверждённом макете)."""
    h, w = shape[:2]
    cx, cy = (S.SUN_UV[0] - CROP[0]) * RS, (S.SUN_UV[1] - CROP[2]) * RS
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.hypot(xx + 0.5 - cx, yy + 0.5 - cy) / RS
    a = (0.75 * np.exp(-(r / 16) ** 1.5) + 0.32 * np.exp(-(r / 60) ** 1.2)
         + 0.10 * np.exp(-r / 160))
    gl = np.zeros((h, w, 4), np.float32)
    gl[..., 0], gl[..., 1], gl[..., 2] = 1.0, 0.95, 0.82
    gl[..., 3] = np.clip(a, 0, 1) * GLOW_GAIN * glass
    return gl


def cloud_loop(wide):
    """Лента облаков шириной в кадр, свёрнутая в петлю без шва.

    wide — рендер во всю ширину кадра и по EXT px с каждой стороны. Облако,
    срезанное правым краем кадра, дорисовано в запасе справа; в петле этот
    кусок переносится к левому краю (и наоборот). Где куски ложатся на
    другие облака, они смешиваются симметрично: на стыке петли слева и
    справа — одно и то же."""
    e = int(EXT * RS)
    p = int(S.W_PX * RS)
    main = wide[:, e:e + p].copy()
    right = np.zeros_like(main)
    right[:, :e] = wide[:, e + p:e + p + e]          # вышло справа → слева
    left = np.zeros_like(main)
    left[:, p - e:] = wide[:, :e]                     # вышло слева → справа

    def mix(a, b):
        pa, pb = a[..., :3] * a[..., 3:4], b[..., :3] * b[..., 3:4]
        aa, ab = a[..., 3:4], b[..., 3:4]
        alpha = 1 - (1 - aa) * (1 - ab)
        col = (pa + pb * (1 - aa) + pb + pa * (1 - ab)) / 2
        out = np.zeros_like(a)
        out[..., 3:4] = alpha
        out[..., :3] = np.where(alpha > 1e-6, col / np.maximum(alpha, 1e-6), 0)
        return out
    return mix(mix(main, right), left)


def swallow_sheet(src):
    names = [f'swallow_{k}' for k in range(6)] + ['swallow_glide']
    w, h = SWALLOW_FRAME
    sheet = Image.new('RGBA', (w * len(names), h), (0, 0, 0, 0))
    for k, n in enumerate(names):
        im = Image.open(src / f'{n}.png').convert('RGBA').resize((w, h), Image.LANCZOS)
        sheet.alpha_composite(im, (k * w, 0))
    return sheet


def static_view(layers):
    """Вид в окне без движения (облака на месте, ореол в полную силу,
    дерево в покое): RGBA ×2 по CROP, альфа — стекло."""
    img = layers['sky'].copy()
    glass = img[..., 3:4].copy()
    img[..., 3:4] = 1
    c = np.zeros((img.shape[0], int(S.W_PX * RS), 4), np.float32)
    cy = int((CLOUD_V[0] - CROP[2]) * RS)
    c[cy:cy + layers['clouds'].shape[0]] = layers['clouds']
    x0 = int(CROP[0] * RS)
    img = over(img, c[:, x0:x0 + img.shape[1]])
    gl = layers['sun_glow']
    img[..., :3] = np.clip(img[..., :3] + gl[..., :3] * gl[..., 3:4], 0, 1)
    for k in ('town', 'yard', 'tree'):
        img = over(img, layers[k])
    img[..., 3:4] = glass
    return img


def static_frame(size=(S.W_PX, S.H_PX), layers=None):
    """Статичный вид в окне на весь кадр комнаты (RGBA), для compose.py."""
    if layers is None:
        layers = {k: load(OUT / f'{k}.webp') for k in
                  ('sky', 'sun_glow', 'clouds', 'town', 'yard', 'tree')}
    v = static_view(layers)
    sc = size[0] / S.W_PX
    im = Image.fromarray((np.clip(v, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    w, h = round((CROP[1] - CROP[0]) * sc), round((CROP[3] - CROP[2]) * sc)
    im = im.resize((w, h), Image.LANCZOS)
    frame = Image.new('RGBA', size, (0, 0, 0, 0))
    frame.alpha_composite(im, (round(CROP[0] * sc), round(CROP[2] * sc)))
    return frame


def patch_room(glass_full):
    """Отделка с прозрачным стеклом и картинка комнаты по умолчанию.

    glass_full — маска стекла на весь кадр (mask_view.png scene.py). Свет
    не пересчитывается: из прежней отделки вычитается стекло, у края стекла
    цвет берётся от соседней рамы (там был смешан с прежним видом)."""
    from scipy.ndimage import distance_transform_edt
    base = ROOT / 'assets/rooms/nursery'
    trim = np.asarray(Image.open(base / 'trim.webp').convert('RGBA')).astype(np.float32) / 255
    g = glass_full
    alpha = np.clip(trim[..., 3] - g, 0, 1)
    alpha[g > 0.995] = 0
    edge = g > 0.02
    _, (iy, ix) = distance_transform_edt(edge, return_indices=True)
    rgb = trim[..., :3].copy()
    rgb[edge] = trim[..., :3][iy[edge], ix[edge]]
    new_trim = np.dstack([rgb, alpha])
    im = Image.fromarray((new_trim * 255 + 0.5).astype(np.uint8), 'RGBA')
    im.save(base / 'trim.webp', quality=92, method=6)
    print('trim.webp', (base / 'trim.webp').stat().st_size // 1024, 'КБ')

    old = Image.open(ROOT / 'assets/rooms/nursery3d.jpg').convert('RGBA')
    comp = Image.open(base / 'walls/wall_rose.webp').convert('RGBA')
    for lay in (Image.open(base / 'floors/floor_wood.webp').convert('RGBA'), static_frame(),
                im, Image.open(base / 'curtains.webp').convert('RGBA')):
        comp = Image.alpha_composite(comp, lay)
    # Вне окна картинка прежняя: новые пиксели — только у стекла.
    near = np.asarray(Image.fromarray((edge * 255).astype(np.uint8)).resize(old.size)) > 0
    from scipy.ndimage import binary_dilation
    near = binary_dilation(near, iterations=2)
    out = np.asarray(old).copy()
    out[near] = np.asarray(comp)[near]
    Image.fromarray(out, 'RGBA').convert('RGB').save(
        ROOT / 'assets/rooms/nursery3d.jpg', quality=92, optimize=True, progressive=True)
    print('nursery3d.jpg', (ROOT / 'assets/rooms/nursery3d.jpg').stat().st_size // 1024, 'КБ')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--render', required=True, help='папка outdoor_yard.py')
    ap.add_argument('--glass', required=True, help='glass.png (scene.py --only glass --scale 2)')
    ap.add_argument('--swallow', required=True, help='папка кадров outdoor_swallow.py')
    ap.add_argument('--mask-view', help='mask_view.png (scene.py --only masks) — для --room')
    ap.add_argument('--room', action='store_true')
    a = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    rd = pathlib.Path(a.render)

    glass_r = np.asarray(Image.open(a.glass)).astype(np.float32)
    glass_r = glass_r[..., 3] / (65535.0 if glass_r.max() > 255 else 255.0)
    glass = crop(glass_r)[..., None]

    L = {}
    sky = crop(load(rd / 'sky.png'))
    sky[..., 3:4] = glass
    L['sky'] = sky
    L['sun_glow'] = sun_glow(sky.shape, glass[..., 0])
    town = over(crop(load(rd / 'far.png')), crop(load(rd / 'street.png')))
    L['town'] = town
    L['yard'] = crop(load(rd / 'yard.png'))
    L['tree'] = crop(load(rd / 'tree.png'))
    wide = load(rd / 'clouds.png')
    loop = cloud_loop(wide)
    y0, y1 = int((CLOUD_V[0] - V0) * RS), int((CLOUD_V[1] - V0) * RS)
    L['clouds'] = loop[y0:y1]

    save(L['sky'], 'sky.webp', quality=88)
    save(L['sun_glow'], 'sun_glow.webp', quality=85)
    save(L['clouds'], 'clouds.webp', quality=88)
    save(L['town'], 'town.webp', quality=88)
    save(L['yard'], 'yard.webp', quality=88)
    save(L['tree'], 'tree.webp', quality=88)
    sheet = swallow_sheet(pathlib.Path(a.swallow))
    sheet.save(OUT / 'swallows.webp', quality=90, method=6)
    print(f'swallows.webp  {sheet.width} × {sheet.height}')

    # Числа для приложения (DayWindow).
    t = L['tree'][..., 3] > 0.1
    rows = np.nonzero(t.any(axis=1))[0]
    print('верх кроны, v кадра:', CROP[2] + rows.min() / RS if len(rows) else None)
    occ = np.maximum.reduce([L['town'][..., 3], L['yard'][..., 3], L['tree'][..., 3]])
    sky_seen = (glass[..., 0] > 0.01) & (occ < 0.99)
    rows = np.nonzero(sky_seen.any(axis=1))[0]
    print('небо видно, v кадра:', CROP[2] + rows.min() / RS, '…', CROP[2] + (rows.max() + 1) / RS)

    if a.room:
        mv = np.asarray(Image.open(a.mask_view)).astype(np.float32)
        mv = mv[..., 3] / (65535.0 if mv.max() > 255 else 255.0)
        patch_room(mv)


if __name__ == '__main__':
    main()
