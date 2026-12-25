"""Тело девочки за кухонным столом — кофточка, рукава и лапы на столе.

    python3 tool/rive/girl_kitchen.py      # → assets/rooms/kitchen/girl_*.webp

У мальчика за столом риг показывает только голову (`pose_body_off`), а
кофта и лапы на столе — от прежнего нарисованного мишка
(`tool/cut_kitchen_seat.py`). Прежней нарисованной девочки нет, поэтому
её тело — из её же слоёв (`girl_layers.py`), в координатах артборда 1024
(как голова рига).

Посадка — как у мальчика (список по TestFlight 12.12, п. 7; заказчик: «за
основу посадки взять мальчика»). До 12.12 рукава девочки торчали в стороны,
как на фото (реглан, руки разведены), лапы лежали у самых краёв стола —
центры лап на 161 px кадра от середины головы против 109–117 у мальчика.
Теперь:

- рукав и рука вместе изгибаются у плеча вниз, к телу (`BEND`): поворот
  растёт от плеча к манжете (`BEND_R`), шов реглана у ворота остаётся на
  месте; рукава — в ширину кофты мальчика (x 324–601 кадра против 320–607);
- руки тянутся к столу — рукав сжат по высоте к плечу (`REACH`, рука
  смотрит вперёд, к зрителю, и видна короче), лапа сжата слабее
  (`PAW_REACH`) и подтянута краем меха к манжете — срез меха на фото
  (край рукава) всегда под манжетой; лапа чуть крупнее (`PAW_SCALE`) — того
  же размера, что у мальчика относительно головы (видимая лапа 68–69 × 61
  px кадра против 66–67 × 53–61), центры лап — на 117 и 108 px от середины
  головы (у мальчика 117 и 109);
- низ лапы — на линии лап мальчика (`PAW_BOTTOM`, y 1030,5 кадра); выше —
  только сдвигом вверх, глубже в рукав (срез меха наружу не выходит);
- из видимого меха убраны тонкие нитки по краю рукава (на фото рукав
  полупрозрачен по краю), часть руки под рукавом — только внутри рукава и
  это мех лапы, а не бледно-зелёная заливка фото (рукава дышат и на вдохе
  приподнимаются над лежащей лапой); уголок меха над манжетой снаружи
  рукава срезан (`below_hem`);
- язычки рукавов у ворота (`no_tongue`) и «крылья» ворота кофточки по
  бокам (`no_wings`) срезаны: при наклоне головы они выглядывали рваным
  зелёным уголком у щеки.

Кофточка срезана по кромке стола, концы рукавов лежат на столе — срез на
`DROP` ниже кромки, лапы — целиком на скатерти.

Картинки (рисуются снизу вверх: кофточка → лапы → рукава):
- `girl_seat.webp` — кофточка до кромки стола;
- `girl_paw_left.webp`, `girl_paw_right.webp` — лапа; часть руки под
  рукавом срезана, как рукав;
- `girl_sleeves.webp` — рукава.

Кофточка и рукава — одна рамка (`KitchenBear.girlBody`), лапы — свои;
рамки и тень лап — в долях кадра кухни 941 × 1672, печатаются для
`KitchenBear`.

Кромка стола — `KitchenScene.tableFront.top` (0,6065 кадра 941 × 1672),
голова рига — квадрат `KitchenBear` (левый верхний угол (146, 611),
сторона 640): в артборде это y = (0,6065 · 1672 − 611) / 640 · 1024.
"""
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from girl_layers import bleed  # noqa: E402
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import webp_asset  # noqa: E402  (слои приложения — WebP без потерь)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LAYERS = os.path.join(ROOT, 'assets_src/rive/girl/layers')
OUT = os.path.join(ROOT, 'assets/rooms/kitchen')

K, T = 0.62981683, (85.92885, -149.30008)     # кадр слоёв → артборд
FW, FH = 941, 1672                              # кадр кухни
HX, HY, HS = 146, 611, 640                      # квадрат головы рига в кадре
TABLE = (0.6065 * 1672 - HY) / HS * 1024        # кромка стола в артборде
# рукав и рука к телу: поворот у манжеты, градусы; левая лапа мальчика
# дальше от середины головы, чем правая (117 и 109 px кадра), — у девочки так же
BEND = {'left': 22, 'right': 25}
BEND_R = (40, 300)  # поворот растёт от плеча (r0) до манжеты (r1), px кадра слоёв
REACH = 0.5         # рука к столу: рукав по высоте от плеча
PAW_REACH = 0.85    # лапа по высоте от плеча (слабее рукава)
PAW_SCALE = 1.1     # лапа у манжеты — до размера лап мальчика
PAW_BOTTOM = (1030.5 - HY) / HS * 1024          # низ лап мальчика, артборд
DROP = 20           # концы рукавов лежат на столе: срез ниже кромки, артборд
FADE = 5            # мягкость среза рукава, артборд
BAND = (420, 700)   # полоса артборда для кофточки и рукавов


def layer(name):
    return np.asarray(Image.open(os.path.join(LAYERS, f'{name}.png')).convert('RGBA')).astype(np.float64)


def premul(a):
    return np.dstack([a[..., :3] * a[..., 3:4] / 255, a[..., 3]])


def shoulder(side):
    """Плечо рукава (кадр слоёв): у шеи, ниже язычка под воротом."""
    a = layer(f'sleeve_{side}')[..., 3]
    ys, xs = np.nonzero(a > 200)
    top = ys.min() + 60
    row = xs[ys == top]
    return (row.max() if side == 'left' else row.min()), top


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def bend(rgba, pivot, phi):
    """Изгиб у плеча: точка на расстоянии r от плеча поворачивается на
    phi · smooth((r − r0) / (r1 − r0)); у шва реглана — на месте. Поворот
    сохраняет r, поэтому обратное отображение точное."""
    r0, r1 = BEND_R
    h, w = rgba.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    dx, dy = xs - pivot[0], ys - pivot[1]
    a = -phi * smooth((np.hypot(dx, dy) - r0) / (r1 - r0))
    c, s = np.cos(a), np.sin(a)
    sx = (pivot[0] + c * dx - s * dy).astype(np.float32)
    sy = (pivot[1] + s * dx + c * dy).astype(np.float32)
    return np.stack([cv2.remap(rgba[..., k].astype(np.float32), sx, sy, cv2.INTER_CUBIC,
                               borderMode=cv2.BORDER_CONSTANT, borderValue=0)
                     for k in range(4)], -1).clip(0, None)


def to_artboard(pm, A):
    """Премультипликация кадра слоёв → артборд 1024 × 1024."""
    inv = np.linalg.inv(A)
    out = []
    for c in range(4):
        f = Image.fromarray(pm[..., c].astype(np.float32), 'F')
        out.append(np.asarray(f.transform((1024, 1024), Image.AFFINE, tuple(inv[:2].ravel()),
                                          resample=Image.BICUBIC)))
    return np.stack(out, -1)


def shift_up(pm, dy):
    """Сдвиг артборда вверх на dy."""
    M = np.float32([[1, 0, 0], [0, 1, -dy]])
    return np.stack([cv2.warpAffine(pm[..., c].astype(np.float32), M, (1024, 1024), flags=cv2.INTER_CUBIC)
                     for c in range(4)], -1).clip(0, None)


def over(dst, src):
    return src + dst * (1 - np.clip(src[..., 3:4] / 255, 0, 1))


def cut_below(pm, y, fade=1.0):
    """Срез по строке y артборда: ниже — прозрачно, край мягкий."""
    rows = np.arange(pm.shape[0])[:, None] + 0.5
    return pm * np.clip((y - rows) / fade + 0.5, 0, 1)[..., None]


def to_rgba(pm):
    alpha = np.clip(pm[..., 3], 0, 255)
    rgb = np.where(alpha[..., None] > 0.5, pm[..., :3] / np.maximum(alpha[..., None], 1e-6) * 255, 0)
    return bleed(np.dstack([np.clip(rgb, 0, 255), alpha]).round().astype(np.uint8))


def frac(x0, y0, x1, y1):
    """Прямоугольник артборда → доли кадра кухни (left, top, width, height)."""
    s = HS / 1024
    return ((HX + x0 * s) / FW, (HY + y0 * s) / FH, (x1 - x0) * s / FW, (y1 - y0) * s / FH)


def no_wings(shirt, soft=3.0):
    """Кофточка без «крыльев» ворота по бокам. Ворот под подбородком на
    слое дорисован многоугольником с углами по бокам, выше плеч; за столом
    они лежат под головой и при её наклоне (щекотка, «Потянулась»)
    выглядывали зелёным уголком у щеки. Срез — наклонной линией плеча: от
    плеча рукава (40 px выше него) вниз и наружу; середина ворота (под
    подбородком) не тронута."""
    (lx, py), (rx, _) = shoulder('left'), shoulder('right')
    h, w = shirt.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float64)
    out_l = np.maximum(lx - xs, 0)          # наружу от плеча слева
    out_r = np.maximum(xs - rx, 0)
    cut = py - 40 + np.maximum(out_l, out_r) * 60 / 95
    side = (xs < lx) | (xs > rx)
    keep = np.where(side, np.clip((ys - cut) / soft + 0.5, 0, 1), 1.0)
    out = shirt.copy()
    out[..., 3] *= keep
    return out


def no_tongue(sl, side, px, py, soft=3.0):
    """Рукав без язычка у ворота (выше плеча и к шее от него). В игровой
    язычок уходит под ворот кофточки рига; за столом он лежал под головой и,
    когда голова наклонялась (щекотка, «Потянулась»), выглядывал рваным
    светлым уголком у щеки. Под головой там и так ворот кофточки."""
    h, w = sl.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float64)
    neck = (xs - px) if side == 'left' else (px - xs)          # > 0 — к шее
    above = np.clip((py - 2 - ys) / soft + 0.5, 0, 1)
    flap = np.clip((neck - 2) / soft + 0.5, 0, 1) * np.clip((py + 25 - ys) / soft + 0.5, 0, 1)
    out = sl.copy()
    out[..., 3] *= 1 - np.maximum(above, flap)
    return out


def fur_under_sleeve(side):
    """Рука со слоёв, где часть под рукавом — мех той же лапы. На фото под
    рукавом — бледно-зелёная заливка (`girl_layers.py`): на вдохе кофточка с
    рукавами приподнимается над лежащей лапой, и из-под манжеты
    показывалась зелёная полоска. Теперь там мех — цвет ближайшего видимого
    меха лапы: рукав приподнялся — видно продолжение лапы."""
    arm = layer(f'arm_{side}').copy()
    sl = layer(f'sleeve_{side}')[..., 3] / 255
    a = arm[..., 3] / 255
    fur = (a * (1 - sl) > 0.9) & (arm[..., :3].min(2) > 175)
    fill = (arm[..., 3] > 0) & ~fur
    _, (iy, ix) = ndimage.distance_transform_edt(~fur, return_indices=True)
    arm[fill, :3] = arm[iy[fill], ix[fill], :3]
    return arm


def one_paw(vis):
    """Видимый мех — одна лапа: без тонких ниток по краю рукава."""
    solid = ndimage.binary_opening(vis[..., 3] > 128, structure=np.ones((3, 3)), iterations=4)
    lab, n = ndimage.label(solid)
    if n == 0:
        return vis
    sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
    keep = ndimage.binary_dilation(lab == 1 + int(np.argmax(sizes)), iterations=2)
    keep = np.clip(ndimage.gaussian_filter(keep.astype(np.float64), 1.0), 0, 1)
    return vis * keep[..., None]


def arm_side(side, plain):
    """Рукав и лапа одной стороны (артборд, премультипликация)."""
    px, py = shoulder(side)
    sgn = 1 if side == 'left' else -1
    phi = np.radians(-BEND[side] * sgn)  # левый рукав — против часовой, правый — по
    sl = bend(no_tongue(layer(f'sleeve_{side}'), side, px, py), (px, py), phi)
    arm = bend(fur_under_sleeve(side), (px, py), phi)
    under = np.clip(sl[..., 3:4] / 255, 0, 1)
    vis = one_paw(premul(arm) * (1 - under))     # лапа из-под манжеты
    hid = premul(arm) * under                    # рука под рукавом
    # край меха у манжеты (после изгиба): к нему лапа и подтягивается
    edge = (vis[..., 3] > 128) & ndimage.binary_dilation(under[..., 0] > 0.5, iterations=3)
    ey, ex = np.nonzero(edge)
    cx, cy = ex.mean(), ey.mean()
    A_sl = plain @ np.array([[1, 0, 0], [0, REACH, py * (1 - REACH)], [0, 0, 1]])
    A_pw = np.array([[1, 0, 0], [0, PAW_REACH, py * (1 - PAW_REACH)], [0, 0, 1]])
    cy_pw = PAW_REACH * cy + py * (1 - PAW_REACH)
    cy_sl = REACH * cy + py * (1 - REACH)
    to_cuff = np.array([[1, 0, 0], [0, 1, cy_sl - cy_pw], [0, 0, 1]])
    grow = np.array([[PAW_SCALE, 0, cx * (1 - PAW_SCALE)], [0, PAW_SCALE, cy_sl * (1 - PAW_SCALE)], [0, 0, 1]])
    A_pw = plain @ grow @ to_cuff @ A_pw
    sleeve = cut_below(to_artboard(premul(sl), A_sl), TABLE + DROP, FADE)
    pv = to_artboard(vis, A_pw)
    ph = to_artboard(hid, A_pw)
    # низ лапы — на линию лап мальчика, только вверх
    up = max(0.0, np.nonzero(pv[..., 3] > 128)[0].max() - PAW_BOTTOM)
    if up > 0:
        pv, ph = shift_up(pv, up), shift_up(ph, up)
    sa = np.clip(sleeve[..., 3] / 255, 0, 1)
    # рука под рукавом — на 2 px внутри его боковых краёв: белый мех не
    # светит сквозь мягкий край; у подола — до самого края (рукав на вдохе
    # приподнимается, из-под него видно продолжение лапы, без щели)
    ph = ph * ndimage.grey_erosion(sa, size=(1, 5))[..., None]
    pv = pv * below_hem(sa)[..., None]
    paw = pv + cut_below(ph, TABLE + DROP, FADE)
    return sleeve, paw


def below_hem(sa, soft=2.0):
    """Где лапа может быть видна: ниже подола рукава — везде, выше — только
    под самим рукавом. Подол — самая нижняя строка рукава в колонке; за
    краями рукава — подол крайней колонки. Иначе уголок меха (срез на фото)
    торчал над манжетой снаружи рукава."""
    cols = sa > 0.5
    has = cols.any(0)
    xs = np.nonzero(has)[0]
    hem = np.where(has, sa.shape[0] - 1 - np.argmax(cols[::-1], axis=0), 0).astype(np.float64)
    hem[:xs.min()] = hem[xs.min()]
    hem[xs.max() + 1:] = hem[xs.max()]
    rows = np.arange(sa.shape[0], dtype=np.float64)[:, None]
    below = np.clip((rows - hem[None, :]) / soft + 0.5, 0, 1)
    return np.maximum(below, sa)


def main():
    plain = np.array([[K, 0, T[0]], [0, K, T[1]], [0, 0, 1]])
    shirt = cut_below(to_artboard(premul(no_wings(layer('shirt'))), plain), TABLE)
    sleeves = None
    paws = {}
    for side in ('left', 'right'):
        s, paws[side] = arm_side(side, plain)
        sleeves = s if sleeves is None else over(sleeves, s)

    y0, y1 = BAND
    # общая рамка кофточки и рукавов — по ширине содержимого
    cols = np.nonzero((shirt[y0:y1, :, 3] > 1).any(0) | (sleeves[y0:y1, :, 3] > 1).any(0))[0]
    x0, x1 = int(cols.min()) - 2, int(cols.max()) + 3
    webp_asset.save(Image.fromarray(to_rgba(shirt[y0:y1, x0:x1]), 'RGBA'),
                    os.path.join(OUT, 'girl_seat.webp'))
    webp_asset.save(Image.fromarray(to_rgba(sleeves[y0:y1, x0:x1]), 'RGBA'),
                    os.path.join(OUT, 'girl_sleeves.webp'))
    print('girlBody = Rect.fromLTWH(%.6f, %.6f, %.6f, %.6f)' % frac(x0, y0, x1, y1))

    sl_a = np.clip(sleeves[..., 3] / 255, 0, 1)
    for side, pm in paws.items():
        a = pm[..., 3]
        ys, xs = np.nonzero(a > 1)
        bx0, by0, bx1, by1 = xs.min() - 2, ys.min() - 2, xs.max() + 3, ys.max() + 3
        webp_asset.save(Image.fromarray(to_rgba(pm[by0:by1, bx0:bx1]), 'RGBA'),
                        os.path.join(OUT, f'girl_paw_{side}.webp'))
        # тень — под той частью лапы, что лежит на скатерти
        on = a > 128
        on[:int(np.ceil(TABLE))] = False
        sy, sx = np.nonzero(on)
        w, h = bx1 - bx0, by1 - by0
        l, r = sx.min(), sx.max()
        inset = 0.12 * (r - l)
        bottom = sy.max()
        sh_h = 0.6 * (bottom - TABLE) + 6
        shadow = ((l + inset - bx0) / w, (bottom - 0.7 * sh_h - by0) / h,
                  (r - l - 2 * inset) / w, sh_h / h)
        name = 'girlPaw' + side.capitalize()
        print('%s = Rect.fromLTWH(%.6f, %.6f, %.6f, %.6f)' % ((name,) + frac(bx0, by0, bx1, by1)))
        print('%sShadow = Rect.fromLTWH(%.4f, %.4f, %.4f, %.4f)' % ((name,) + shadow))
        # видимая лапа (не под рукавом) — для сверки с мальчиком
        vis = (a / 255 * (1 - sl_a)) > 0.5
        vy, vx = np.nonzero(vis)
        s = HS / 1024
        print(f'  видимая лапа: центр x {HX + vx.mean() * s:.1f}, y {HY + vy.min() * s:.1f}–'
              f'{HY + vy.max() * s:.1f}, ширина {(vx.max() - vx.min()) * s:.1f} px кадра')
    print(f'кромка стола — артборд y {TABLE:.1f}, рукава — до {TABLE + DROP:.1f}')


if __name__ == '__main__':
    main()
