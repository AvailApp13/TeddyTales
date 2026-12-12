"""Шторка ванной из двух половинок (заказчик 03.12).

Источник — вариант 3 правки ванной в ElevenLabs (Seedream 5.5,
`assets_src/rooms/bath_v2/gen/curtain_c3.png`): из него взяты только
полотно со звёздочками, латунная штанга и кольца — сама комната там не
наша (кадр вышел горизонтальным), поэтому шторка вписана в нашу ванную по
сетке (`assets/rooms/bath.jpg`, кадр 941 × 1672):

- штанга — сразу под нижней полкой, над капюшоном мишка в ванне
  (y 575), от левой стены до правой (x 145–840);
- подол — чуть выше пола у ножек ванны (y 1195), кончики ножек видны;
- раковина с тумбой и унитаз с бумагой стоят ближе шторки — они
  вырезаны отдельными передними слоями.

Полотно делится на две половинки между 8-м и 9-м кольцом (заказчик 03.12:
«если в середине, то не цельная… соединение посередине»): левая заходит
на правую внахлёст, у обеих подшитый край. Кольца едут по штанге, ткань
собирается между ними — это делает приложение (`BathCurtain`); здесь —
картинки и места колец.

Чистка источника: пузыри на ткани и просвечивающая сквозь ткань пена
чужой ванны (полоса на 70 % высоты — у нас ванна выше) заменены тканью
того же столбца на период рисунка выше (звёздочки повторяются через
103 px источника, складки — вертикальные, поэтому столбец переносится без
шва).

    python3 tool/rooms/cut_bath_curtain.py [--check папка]

Нужен `pymatting` (`python3 -m pip install pymatting`).
"""
import argparse
import json
import pathlib

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / 'assets_src/rooms/bath_v2'
# шторка прежней 2D-ванной — с 03.12 ванная из 3D, слои не в сборке
OUT = ROOT / 'assets_src/legacy/rooms/bath'
FW, FH = 941, 1672

# Область шторки в источнике (2720 × 1536): x0, y0, x1, y1.
ROI = (880, 150, 2250, 1290)
# Контур полотна со штангой (px области): штанга с наконечниками сверху,
# подол волной.
OUTLINE = [(40, 18), (1330, 18), (1330, 85), (1292, 95), (1290, 1075), (1250, 1080), (1200, 1078), (1150, 1080),
           (1100, 1083), (1050, 1088), (1000, 1080), (950, 1084), (900, 1090), (850, 1085), (800, 1083), (750, 1088),
           (700, 1090), (650, 1083), (600, 1080), (550, 1086), (500, 1092), (450, 1088), (400, 1082), (350, 1085),
           (300, 1090), (240, 1088), (200, 1078), (60, 1072), (58, 100), (40, 85)]
ROD_ROWS = (44, 60)            # латунная труба
RING_ROWS = (34, 110)          # кольцо: петля над трубой … нижний край
RINGS = [116, 186, 247, 318, 395, 472, 537, 611, 690, 772, 852, 932, 1007, 1086, 1156, 1235]
RING_HALF = 11                 # полуширина кольца, px области
SPLIT = 650                    # между 8-м и 9-м кольцом
OVERLAP = 10                   # левая половинка заходит на правую на столько
STAR_PERIOD = 103              # период рисунка по вертикали, px области
# Пузыри на ткани: x, y, радиус (px области).
BUBBLES = [(474, 725, 26), (1155, 680, 24), (1258, 724, 18), (930, 980, 24), (145, 972, 22), (166, 881, 12)]
# Просвечивающая пена чужой ванны.
BAND = (712, 830)

# Место в кадре: штанга (наконечники) и подол.
X0, X1 = 145.0, 840.0
ROD_Y, HEM_Y = 575.0, 1195.0
SX = (X1 - X0) / (OUTLINE[1][0] - OUTLINE[0][0])
SY = (HEM_Y - ROD_Y) / (1085 - (ROD_ROWS[0] + ROD_ROWS[1]) / 2)
EXPORT = 1.5                   # картинки в 1,5 раза крупнее кадра

# Передние предметы (кадр): раковина с тумбой, унитаз с бачком и бумагой.
SINK = [[(0, 832), (40, 825), (70, 832), (100, 826), (128, 840), (132, 880), (170, 888), (238, 920), (250, 960),
         (243, 1006), (228, 1020), (228, 1400), (0, 1400)]]
TOILET = [[(700, 1096), (760, 1088), (880, 1092), (941, 1098), (941, 1400), (700, 1400)],
          [(903, 943), (941, 938), (941, 1100), (903, 1100)],
          [(815, 972), (905, 972), (905, 1078), (815, 1078)]]


def ell(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def poly(size, polys, ox=0, oy=0, k=1.0):
    m = Image.new('L', size, 0)
    for p in polys:
        ImageDraw.Draw(m).polygon([((x - ox) * k, (y - oy) * k) for x, y in p], fill=255)
    return np.asarray(m) > 0


def transplant(img, cx, cy, r, dy):
    """Круг (cx, cy, r) — ткань того же столбца со сдвигом dy, мягкий край."""
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.hypot(xx - cx, yy - cy)
    m = np.clip((r + 4 - d) / 6, 0, 1)[..., None]
    src = np.roll(img, -dy, axis=0)
    return img * (1 - m) + src * m


def clean_fabric(roi):
    out = roi.copy()
    for cx, cy, r in BUBBLES:
        dy = -STAR_PERIOD if cy > 300 else STAR_PERIOD
        out = transplant(out, cx, cy, r, dy)
    # полоса пены: строки сверху на период рисунка, края — плавно; яркость
    # строк — плавно между соседями сверху и снизу
    y0, y1 = BAND
    src = np.roll(out, STAR_PERIOD, axis=0)
    w = np.zeros(out.shape[0])
    ramp = 24
    for y in range(y0 - ramp, y1 + ramp):
        w[y] = np.clip(min(y - (y0 - ramp), (y1 + ramp) - y) / ramp, 0, 1)
    mixed = out * (1 - w[:, None, None]) + src * w[:, None, None]
    lum = mixed.mean(axis=2)
    prof = np.median(lum[:, 150:1200], axis=1)
    top, bot = prof[y0 - ramp - 10:y0 - ramp].mean(), prof[y1 + ramp:y1 + ramp + 10].mean()
    for y in range(y0 - ramp, y1 + ramp):
        t = (y - (y0 - ramp)) / ((y1 + ramp) - (y0 - ramp))
        want = top * (1 - t) + bot * t
        mixed[y] *= want / max(prof[y], 1e-3)
    return np.clip(mixed, 0, 1)


def matte(roi):
    from pymatting import estimate_alpha_cf, estimate_foreground_ml
    h, w = roi.shape[:2]
    m = poly((w, h), [OUTLINE])
    fg = cv2.erode(m.astype(np.uint8), ell(7)) > 0
    bg = ~(cv2.dilate(m.astype(np.uint8), ell(7)) > 0)
    sat = roi.max(2) - roi.min(2)
    br = roi[..., 2] - roi[..., 0]
    tiles = (br > 22 / 255) & (sat > 38 / 255)
    yy, xx = np.mgrid[0:h, 0:w]
    # плитка между кольцами над полотном и у боковых краёв — не шторка
    wall = tiles & ((yy < 104) | (xx < 62) | (xx > 1286))
    tri = np.full((h, w), 0.5)
    tri[fg] = 1
    tri[bg | wall] = 0
    a = estimate_alpha_cf(roi, tri)
    return a, estimate_foreground_ml(roi, a)


def ring_mask(roi):
    """Кольца (латунь у колец, без трубы)."""
    r, b = roi[..., 0], roi[..., 2]
    brass = (r - b > 35 / 255) & (r > 110 / 255)
    m = np.zeros(brass.shape, bool)
    for x in RINGS:
        m[RING_ROWS[0]:RING_ROWS[1], x - RING_HALF:x + RING_HALF + 1] = True
    m &= brass
    m[ROD_ROWS[0]:ROD_ROWS[1] + 1] = False         # середину кольца закрывает труба
    return cv2.dilate(m.astype(np.uint8), ell(1)) > 0


def rod_layer(F, A):
    """Штанга без колец: столбцы трубы под кольцами — из соседних чистых."""
    F, A = F.copy(), A.copy()
    rows = slice(RING_ROWS[0] - 4, ROD_ROWS[1] + 3)
    for x in RINGS:
        l, r = x - RING_HALF - 3, x + RING_HALF + 3
        for xi in range(l + 1, r):
            t = (xi - l) / (r - l)
            F[rows, xi] = F[rows, l] * (1 - t) + F[rows, r] * t
            A[rows, xi] = A[rows, l] * (1 - t) + A[rows, r] * t
    keep = np.zeros(A.shape, bool)
    keep[:ROD_ROWS[1] + 3] = True
    # наконечники ниже трубы (кругляши на концах)
    keep[:90, :70] = True
    keep[:90, 1300:] = True
    A = A * keep
    return F, A


def panels(F, A, rings):
    h, w = A.shape
    yy, xx = np.mgrid[0:h, 0:w]
    fabric = A * (yy > ROD_ROWS[1] + 2)
    a = np.maximum(fabric, rings.astype(float) * A)
    left = a * (xx < SPLIT + OVERLAP)
    right = a * (xx >= SPLIT - OVERLAP)
    FL, FR = F.copy(), F.copy()
    # подшитый край левой: чуть светлее полоса и тонкая тень кромки
    e = SPLIT + OVERLAP
    FL[:, e - 9:e - 2] *= 1.04
    FL[:, e - 2:e] *= 0.80
    # край правой (виден, когда половинки расходятся)
    s = SPLIT - OVERLAP
    FR[:, s:s + 2] *= 0.82
    FR[:, s + 2:s + 8] *= 1.03
    return (np.clip(FL, 0, 1), left), (np.clip(FR, 0, 1), right)


def to_frame(F, A, x0, x1, y0, y1):
    """Кусок области (x0..x1, y0..y1) — в кадр с увеличением EXPORT: RGBA и рамка (кадр)."""
    fx0, fy0 = X0 + (x0 - OUTLINE[0][0]) * SX, ROD_Y + (y0 - (ROD_ROWS[0] + ROD_ROWS[1]) / 2) * SY
    fw, fh = (x1 - x0) * SX, (y1 - y0) * SY
    W, H = int(round(fw * EXPORT)), int(round(fh * EXPORT))
    pm = np.dstack([F[y0:y1, x0:x1] * A[y0:y1, x0:x1, None], A[y0:y1, x0:x1]]).astype(np.float32)
    pm = cv2.resize(pm, (W, H), interpolation=cv2.INTER_AREA)
    a = np.clip(pm[..., 3], 0, 1)
    rgb = np.where(a[..., None] > 1e-4, pm[..., :3] / np.maximum(a[..., None], 1e-4), 0)
    img = np.dstack([np.clip(rgb, 0, 1), a])
    return (img * 255 + 0.5).astype(np.uint8), (fx0, fy0, fw, fh)


def occluder(room, polys):
    from pymatting import estimate_alpha_cf
    m = poly((FW, FH), polys)
    fg = cv2.erode(m.astype(np.uint8), ell(5)) > 0
    bg = ~(cv2.dilate(m.astype(np.uint8), ell(5)) > 0)
    tri = np.full((FH, FW), 0.5)
    tri[fg] = 1
    tri[bg] = 0
    ys, xs = np.nonzero(~bg)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    a = estimate_alpha_cf(room[y0:y1, x0:x1], tri[y0:y1, x0:x1])
    a = np.clip(a, 0, 1)
    a[a < 0.02] = 0
    img = np.dstack([room[y0:y1, x0:x1], a])
    return (img * 255 + 0.5).astype(np.uint8), (x0, y0, x1 - x0, y1 - y0)


def frac(r):
    return [round(r[0] / FW, 6), round(r[1] / FH, 6), round(r[2] / FW, 6), round(r[3] / FH, 6)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', help='папка для проверочных кадров')
    a = ap.parse_args()
    src = np.asarray(Image.open(SRC / 'gen/curtain_c3.png').convert('RGB')).astype(np.float64) / 255
    x0, y0, x1, y1 = ROI
    roi = src[y0:y1, x0:x1]
    A, F = matte(roi)
    F = clean_fabric(F)
    rings = ring_mask(roi)
    RF, RA = rod_layer(F, A)
    (LF, LA), (PF, PA) = panels(F, A, rings)
    OUT.mkdir(parents=True, exist_ok=True)
    rod_img, rod_rect = to_frame(RF, RA, 30, 1340, 14, 92)
    l_img, l_rect = to_frame(LF, LA, 40, SPLIT + OVERLAP, RING_ROWS[0], 1100)
    r_img, r_rect = to_frame(PF, PA, SPLIT - OVERLAP, 1330, RING_ROWS[0], 1100)
    Image.fromarray(rod_img).save(OUT / 'curtain_rod.png', optimize=True)
    Image.fromarray(l_img).save(OUT / 'curtain_left.png', optimize=True)
    Image.fromarray(r_img).save(OUT / 'curtain_right.png', optimize=True)

    room = np.asarray(Image.open(ROOT / 'assets_src/legacy/rooms/bath.jpg').convert('RGB')).astype(np.float64) / 255
    sink, sink_rect = occluder(room, SINK)
    toilet, toilet_rect = occluder(room, TOILET)
    Image.fromarray(sink).save(OUT / 'front_sink.png', optimize=True)
    Image.fromarray(toilet).save(OUT / 'front_toilet.png', optimize=True)

    def ring_u(lo, hi, xs):
        return [round((x - lo) / (hi - lo), 5) for x in xs]

    out = {
        'rod': frac(rod_rect),
        'left': frac(l_rect),
        'right': frac(r_rect),
        # кольца — середины в долях ширины своей половинки
        'left_rings': ring_u(40, SPLIT + OVERLAP, RINGS[:8]),
        'right_rings': ring_u(SPLIT - OVERLAP, 1330, RINGS[8:]),
        'ring_width': round(2 * RING_HALF * SX / FW, 6),
        # собранные кольца упираются в наконечники: внутренние концы трубы
        'stop_left': round((X0 + (70 - OUTLINE[0][0]) * SX) / FW, 6),
        'stop_right': round((X0 + (1300 - OUTLINE[0][0]) * SX) / FW, 6),
        'sink': frac(sink_rect),
        'toilet': frac(toilet_rect),
    }
    print(json.dumps(out, ensure_ascii=False, indent=1))
    json.dump(out, open(SRC / 'curtain_geometry.json', 'w'), ensure_ascii=False, indent=1)
    if a.check:
        chk = pathlib.Path(a.check)
        chk.mkdir(parents=True, exist_ok=True)
        comp = room.copy()
        for img, rect in ((r_img, r_rect), (l_img, l_rect), (rod_img, rod_rect)):
            lay = np.asarray(Image.fromarray(img).resize((int(round(rect[2])), int(round(rect[3]))), Image.LANCZOS),
                             np.float64) / 255
            X, Y = int(round(rect[0])), int(round(rect[1]))
            h, w = lay.shape[:2]
            al = lay[..., 3:]
            comp[Y:Y + h, X:X + w] = lay[..., :3] * al + comp[Y:Y + h, X:X + w] * (1 - al)
        for img, rect in ((sink, sink_rect), (toilet, toilet_rect)):
            lay = img.astype(np.float64) / 255
            X, Y, w, h = rect
            al = lay[..., 3:]
            comp[Y:Y + h, X:X + w] = lay[..., :3] * al + comp[Y:Y + h, X:X + w] * (1 - al)
        Image.fromarray((np.clip(comp, 0, 1) * 255).astype(np.uint8)).save(chk / 'closed.png')


if __name__ == '__main__':
    main()
