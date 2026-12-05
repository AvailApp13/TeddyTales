"""Малыш под головой Rive-мишка: тело из листа D, бутылочка с лапками из листа B.

    python3 -I tool/cut_baby_body.py measure <папка съёмки> [<папка> ...]
    python3 -I tool/cut_baby_body.py cut

Заказчик 01.12: «бутылка с малышом тоже нужна… нужно её делать… создавать…
анимировать». Графика — только из утверждённых образцов, ничего не
генерируется:

- лист D (малыш), выбран №4 — `assets_src/rive/boy/refs/D/`: 01 «сидит
  анфас» (стадия 2 и кухня), 04 «лежит на спине» (стадия 1); вырезаны из
  листа дорожкой «вырезки образцов» (`tool/refs/cut_d.py`, буквы ярлыка
  убраны там же);
- лист B (лапки спереди), №2 — `assets_src/rive/boy/refs/B/`: 08
  «Бутылочка у рта» и маска самой бутылочки (⚠ заглушка листа, заменят
  картинкой).

Приём — как на кухне и во «Сне» (`tool/cut_kitchen_seat.py`,
`tool/cut_bedroom_collar.py`): голова — наш риг без тела, под ней — чужое
тело, его голова убрана, под капюшоном — ровный край ткани, цвет подогнан.

measure — замер головы рига по кадрам стенда (сборка с `?baby_probe=head`:
голова малыша на пурпурном фоне): глаза, рот, нижний край капюшона на
каждом кадре, где капюшон закрывает всегда (пересечение кадров), цвет
ткани и меха. Пишет `assets_src/rive/boy/baby/rig_head.json` и
`rig_always.png`. Без замера `cut` берёт прикидку (замеры спальни 11.10).

cut — картинки в рамки `lib/widgets/baby_body.dart` и
`lib/widgets/kitchen_baby.dart` (числа там от замера не зависят):

1. Лист → артборд головы: подобие по глазам (масштаб — расстояние между
   глазами, поворот — линия глаз; лёжа голова повёрнута на
   `BabyBody.lieAngle` вокруг `BabyBody.liePivot`).
2. Своя голова вырезки убрана целиком: всё выше линии шеи (ломаная по
   нижнему краю капюшона листа, снята по увеличенным кадрам).
3. Ровный край под капюшоном: от верха кофты до самого высокого положения
   нижнего края капюшона рига — ткань кофты (у линии шеи цвет как у кофты
   под ней, выше — ровный цвет столбца и мелкое зерно, без строчки);
   заливка плотная до самой кофты, концы у углов капюшона срезаны наискось
   по линии плеча; выше края покоя краска заходит только туда, где
   капюшон закрывает всегда. Ни на одном кадре ни просвета, ни среза.
4. Цвет по каналам: синее — к ткани капюшона рига, мех — к меху мордочки,
   белая пуговица и жёлтые шорты почти не меняются. Лёжа мех лапок и
   ступней на листе светлее и розовее мордочки, а рядом — жёлтые шорты в
   тени: мех берётся по своим зонам (`D_LIE_FUR`), а не по цвету на всей
   картинке, и подгоняется к меху рига так же, как у сидящего.
5. Тень на полу — та же раскладка, отдельной картинкой.
6. Бутылочка и лапки (B08) — в рамку с началом у соски; бутылочка
   достроена цилиндром там, где её закрывала правая лапка, левая лапка за
   бутылочкой залита мехом (лапки сдвигаются, когда берут бутылочку).
   Лапки вырезаны по самому краю меха и рукава — без капюшона и мордочки
   листа над ними; края вырезок мягкие (`feather`): жёсткий срез после
   поворота давал «зубчики» и светлый пунктир.

В конце печатает замеры вырезок — только для сверки: числа в Dart
подобраны по кадрам приложения, без пересъёмки их по этой печати не менять.
"""
import json
import math
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFS = os.path.join(ROOT, 'assets_src/rive/boy/refs')
SRC = os.path.join(ROOT, 'assets_src/rive/boy/baby')
NURSERY = os.path.join(ROOT, 'assets/rooms/nursery')
KITCHEN = os.path.join(ROOT, 'assets/rooms/kitchen')
RIG_JSON = os.path.join(SRC, 'rig_head.json')
RIG_ALWAYS = os.path.join(SRC, 'rig_always.png')

UP = 1.1  # пикселей картинки на единицу артборда

# --- рамки — как в Dart (lib/widgets/baby_body.dart, kitchen_baby.dart) ------
SIT_BOX = (180, 430, 980, 1020)
LIE_BOX = (80, 150, 1300, 730)
LIE_ANGLE = math.radians(-86.1)
LIE_PIVOT = (512.0, 415.0)
BOTTLE_BOX = (-230, -90, 230, 380)

# --- глаза на листах (px ячейки 1267 × 1344), уточняются по тёмным бусинам --
D_SIT_EYES = ((566, 573), (698, 574))
D_LIE_EYES = ((444, 866), (450, 746))     # левый для зрителя — нижний
B08_EYES = ((567, 539), (694, 539))

# Линия шеи: ниже — тело малыша, выше — его капюшон и голова (убираются).
# Сидит: y по x. Лежит: x по y (тело справа от линии).
D_SIT_NECK = [(250, 718), (438, 718), (470, 740), (500, 746), (560, 748),
              (640, 750), (720, 748), (790, 744), (815, 730), (830, 718), (1050, 718)]
D_LIE_NECK = [(560, 620), (660, 612), (680, 606), (820, 606), (880, 601), (940, 592),
              (990, 577), (1030, 560), (1060, 548), (1120, 540)]

# Лапки B08 с рукавами — многоугольники (px ячейки); бутылочка — своя маска.
# Верх — по самому краю меха лапки и рукава (сняты по увеличенным кадрам
# 01.12): выше — капюшон и мордочка листа, в вырезку они не входят (раньше
# верх шёл на 15–20 px выше меха, и над лапками оставалась серо-коричневая
# полоска — тень под капюшоном и мех щёк). Слева у левой лапки и справа у
# правой граница идёт по фону — между капюшоном и рукавом.
B08_PAW_L = [(398, 760), (403, 705), (440, 682), (458, 676), (460, 675), (470, 670),
             (480, 666), (490, 664), (504, 663), (518, 665), (533, 671), (542, 681),
             (565, 700), (530, 780), (500, 850), (475, 905), (400, 905)]
B08_PAW_R = [(656, 692), (662, 685), (673, 678), (690, 675), (707, 676), (720, 681),
             (731, 688), (745, 691), (770, 694), (790, 694), (806, 689), (840, 695),
             (862, 790), (870, 905), (800, 905), (770, 860), (720, 840), (680, 830),
             (655, 780)]
SLEEVE_DOWN = 140  # рукава под лапками вниз, px ячейки (уходят за стол)
EDGE_SOFT = 1.2    # мягкий край вырезок лапок и бутылочки, px ячейки

# Мех лежащего (лист D, 04) — зоны, px ячейки: лапка сверху, лапка снизу,
# ступни. Внутри зоны мех — всё, что не синее и не жёлтое.
D_LIE_FUR = [
    [(740, 545), (850, 545), (850, 670), (740, 670)],
    [(640, 980), (800, 980), (800, 1110), (640, 1110)],
    [(980, 640), (1125, 640), (1125, 1060), (980, 1060)],
]

# Ровный край под капюшоном: у линии шеи цвет заливки — как у кофты в
# полосе EDGE_BAND ед. под линией, выше за EDGE_BLEND ед. переходит в
# ровный цвет ткани; концы заливки у углов капюшона срезаны наискось
# (WING_SLOPE — ед. вверх на ед. к середине, как линия плеча на листе) от
# края кофты на линии шеи (ищем его не дальше WING_REACH ед. от заливки).
EDGE_BAND = 4.0
EDGE_BLEND = 14.0
WING_SLOPE = 0.85
WING_REACH = 12.0

# Прикидка головы рига до замера: замеры спальни 11.10 (низ капюшона на
# вершине вдоха, артборд), ткань и мех — по замерам кухни (без её света).
GUESS = {
    'eyes': [[456, 415], [568, 415]],
    'mouth': [504, 498],
    'hood_min': {str(x): y for x, y in [(349, 513), (382, 515), (414, 534), (445, 543),
                                        (478, 549), (510, 551), (541, 549), (574, 548),
                                        (605, 540), (638, 523), (670, 521)]},
    'fabric': [141, 185, 215],
    'fur': [212, 187, 165],
    'neck_rise': 2.4,
}


# ============================================================ общее

def load_rgba(path):
    return np.asarray(Image.open(path).convert('RGBA')).astype(np.float64)


def save_rgba(arr, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA').save(path, optimize=True)


def interp(points, xs):
    px, py = zip(*points)
    return np.interp(xs, px, py)


def refine_eyes(rgba, guess, r=40):
    """Середины тёмных бусин-глаз рядом с прикидкой (почти чёрное — бусина,
    мех и тени светлее)."""
    out = []
    lum = rgba[..., :3].mean(2)
    for gx, gy in guess:
        y0, y1, x0, x1 = gy - r, gy + r, gx - r, gx + r
        win = lum[y0:y1, x0:x1]
        dark = (win < 50) & (rgba[y0:y1, x0:x1, 3] > 200)
        lab, n = ndimage.label(dark)
        if n == 0:
            out.append((float(gx), float(gy)))
            continue
        sizes = ndimage.sum(dark, lab, range(1, n + 1))
        k = int(np.argmax(sizes)) + 1
        cy, cx = ndimage.center_of_mass(lab == k)
        out.append((x0 + cx, y0 + cy))
    return out


def similarity(src_l, src_r, dst_l, dst_r):
    """Матрица 2×3: точки src (лист) → dst (артборд), по паре глаз."""
    s = np.subtract(src_r, src_l)
    d = np.subtract(dst_r, dst_l)
    k = math.hypot(*d) / math.hypot(*s)
    a = math.atan2(d[1], d[0]) - math.atan2(s[1], s[0])
    c, n = k * math.cos(a), k * math.sin(a)
    m = np.array([[c, -n, 0.0], [n, c, 0.0]])
    mid_s = (np.add(src_l, src_r)) / 2
    mid_d = (np.add(dst_l, dst_r)) / 2
    m[:, 2] = mid_d - m[:, :2] @ mid_s
    return m, k, math.degrees(a)


def compose(a, b):
    """a после b (обе 2×3)."""
    A = np.vstack([a, [0, 0, 1]])
    B = np.vstack([b, [0, 0, 1]])
    return (A @ B)[:2]


def canvas_matrix(box):
    """Артборд (или экранные ед.) → пиксели холста рамки box."""
    return np.array([[UP, 0, -box[0] * UP], [0, UP, -box[1] * UP]])


def warp(rgba, m, size):
    """Картинка по матрице 2×3 в холст size (w, h), альфа — premultiplied."""
    pre = rgba.copy()
    pre[..., :3] *= pre[..., 3:] / 255
    out = cv2.warpAffine(pre.astype(np.float32), m.astype(np.float32), size,
                         flags=cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    out = np.clip(out.astype(np.float64), 0, None)
    a = np.clip(out[..., 3:], 0, 255)
    out[..., :3] = np.where(a > 0.5, out[..., :3] / np.maximum(a, 1e-6) * 255, 0)
    out[..., 3:] = a
    return np.clip(out, 0, 255)


def rig():
    if os.path.exists(RIG_JSON):
        with open(RIG_JSON, encoding='utf-8') as f:
            data = json.load(f)
        always = None
        if os.path.exists(RIG_ALWAYS):
            always = np.asarray(Image.open(RIG_ALWAYS).convert('L')) > 127
        return data, always, True
    return GUESS, None, False


def classes(rgb):
    """Доли: ткань (синее), шорты (жёлтое), мех (бежевое)."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    blue = np.clip((b - r - 10) / 30, 0, 1)
    shorts = np.clip((g - b - 45) / 20, 0, 1) * np.clip((30 - (r - g)) / 15, 0, 1)
    fur = np.clip((r - b - 15) / 30, 0, 1) * (1 - shorts)
    return blue, shorts, fur


def recolor(rgba, fabric_gain, fur_gain):
    rgb = rgba[..., :3]
    blue, shorts, fur = classes(rgb)
    gain = 1 + blue[..., None] * (fabric_gain - 1) + fur[..., None] * (fur_gain - 1)
    out = rgba.copy()
    out[..., :3] = np.clip(rgb * gain, 0, 255)
    return out


def medians(rgba, mask):
    rgb = rgba[..., :3]
    blue, shorts, fur = classes(rgb)
    solid = mask & (rgba[..., 3] > 240)
    fab = solid & (blue > 0.9)
    fu = solid & (fur > 0.9)
    return np.median(rgb[fab], axis=0), np.median(rgb[fu], axis=0)


def feather(mask, sigma=EDGE_SOFT):
    """Мягкий край маски внутрь: на границе 0, через ~sigma px — 1. Жёсткий
    срез после поворота и сжатия (Lanczos) звенел — «зубчики» над лапками и
    светлый пунктир по краю бутылочки (проверка 01.12)."""
    soft = ndimage.gaussian_filter(mask.astype(np.float64), sigma)
    return np.clip((soft - 0.5) * 2, 0, 1)


def zone_fur(rgb, zone):
    """Доля меха в зонах zone (0…1): не синее и не жёлтое. У меха лапок
    зелёный почти равен синему, у шорт — заметно больше."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    blue = np.clip((b - r - 10) / 30, 0, 1)
    yellow = np.clip((g - b - 28) / 10, 0, 1)
    return zone * (1 - blue) * (1 - yellow)


def grain(shape, seed, sigma=3.5):
    return ndimage.gaussian_filter(np.random.default_rng(seed).normal(0, sigma, shape), 0.7)


def smear_fill(rgba, source, target, seed, lift=None, edge=None):
    """Ровная ткань в target: цвет — медиана ткани source в своём столбце
    (полоса под линией шеи), сглаженная вдоль шеи, плюс мелкое зерно — без
    строчки, складок и полос. У самой линии шеи цвет — как у кофты прямо
    под ней (edge — маска этой кромки, lift — на сколько единиц точка выше
    линии): край заливки не читается полоской, кофта просто продолжается
    под капюшон."""
    rgb = rgba[..., :3]
    h, w = source.shape
    idx = np.arange(w)

    def columns(mask, sigma):
        base = np.median(rgb[mask], axis=0) if mask.any() else np.array([140, 180, 210.0])
        col = np.tile(base, (w, 1)).astype(np.float64)
        weight = mask.sum(0).astype(np.float64)
        have = weight > 3
        for x in np.nonzero(have)[0]:
            col[x] = np.median(rgb[mask[:, x], x], axis=0)
        # пустые столбцы — ближайший цвет; затем сглаживание вдоль шеи
        if have.any():
            for c in range(3):
                col[:, c] = np.interp(idx, idx[have], col[have, c])
        return ndimage.gaussian_filter1d(col, sigma * UP, axis=0, mode='nearest')

    col = columns(source, 18)
    out = np.broadcast_to(col[None, :, :], (h, w, 3)).copy()
    if lift is not None and edge is not None and edge.any():
        near = np.broadcast_to(columns(edge, 5)[None, :, :], (h, w, 3))
        t = np.clip(lift / EDGE_BLEND, 0, 1)
        t = (t * t * (3 - 2 * t))[..., None]
        out = near * (1 - t) + out * t
    out = out + grain(rgb.shape[:2], seed)[..., None]
    res = rgba.copy()
    t = target.astype(np.float64)[..., None]
    res[..., :3] = rgb * (1 - t) + out * t
    res[..., 3] = np.maximum(rgba[..., 3], target * 255)
    return res


# ============================================================ замер

def measure(folders):
    """Голова на пурпурном фоне → артборд. Кадры стенда: meta.json даёт
    artboard_to_frame_px (x_px = ox + x·k). Папка `idle:<путь>` — покой
    (по нему «капюшон закрывает всегда»), `emo:<путь>` — эмоции с большим
    ходом головы (по ним — самое высокое положение края капюшона)."""
    masks, frames0 = [], None
    bottoms = []
    kinds = []
    eyes_all, mouth_all = [], []
    fabric = []
    fur = []
    ys = np.arange(1024)
    xs = np.arange(1024)
    for spec in folders:
        kind, _, d = spec.partition(':') if spec.startswith(('idle:', 'emo:')) else ('idle', '', spec)
        with open(os.path.join(d, 'meta.json'), encoding='utf-8') as f:
            meta = json.load(f)
        a = meta['artboard_to_frame_px']
        k, ox, oy = a['k'], a['ox'], a['oy']
        mx = (ox + xs * k).astype(np.float32)
        my = (oy + ys * k).astype(np.float32)
        gx, gy = np.meshgrid(mx, my)
        for fr in meta['frames']:
            img = cv2.imread(os.path.join(d, fr['file']), cv2.IMREAD_COLOR)[..., ::-1].astype(np.float64)
            art = cv2.remap(img.astype(np.float32), gx, gy, cv2.INTER_LINEAR,
                            borderMode=cv2.BORDER_CONSTANT, borderValue=(255, 0, 255)).astype(np.float64)
            dist = np.abs(art - np.array([255, 0, 255])).sum(2)
            m = dist > 90
            m[:150] = False          # шапка экрана и кольца — не голова
            m = ndimage.binary_opening(m, iterations=1)
            lab, n = ndimage.label(m)
            if n:
                sizes = ndimage.sum(m, lab, range(1, n + 1))
                m = lab == (int(np.argmax(sizes)) + 1)
            m = ndimage.binary_fill_holes(m)
            masks.append(m)
            kinds.append(kind)
            col = np.where(m.any(0), 1023 - np.argmax(m[::-1], axis=0), -1)
            bottoms.append(col)
            rgb = art
            blue, shorts, fu = classes(rgb)
            inner = ndimage.binary_erosion(m, iterations=6)
            lum = rgb.mean(2)
            if kind == 'idle':
                # глаза — две крупные почти чёрные бусины в полосе глаз
                band = inner & (ys[:, None] > 370) & (ys[:, None] < 460) & (lum < 60)
                lab, n = ndimage.label(band)
                if n >= 2:
                    sizes = ndimage.sum(band, lab, range(1, n + 1))
                    top2 = np.argsort(sizes)[::-1][:2]
                    pair = sorted([ndimage.center_of_mass(lab == i + 1)[::-1] for i in top2])
                    eyes_all.append(pair)
                # рот — тёмная линия ниже носа посередине
                low = inner & (ys[:, None] > 482) & (ys[:, None] < 535) & \
                    (np.abs(xs[None, :] - 512) < 70) & (lum < 90)
                yy, xx = np.nonzero(low)
                if len(yy) > 20:
                    mouth_all.append((float(np.median(xx)), float(np.median(yy))))
            if frames0 is None:
                frames0 = art
                fabric.append(np.median(rgb[inner & (blue > 0.9)], axis=0))
                fur.append(np.median(rgb[inner & (fu > 0.9) & (ys[:, None] > 300) & (ys[:, None] < 520)], axis=0))
    stack = np.array(masks)
    idle = np.array([k == 'idle' for k in kinds])
    always = stack[idle].all(0)
    union = stack.any(0)
    b = np.array(bottoms, dtype=np.float64)
    b[b < 0] = np.nan
    hood_min = np.nanmin(b[idle], axis=0)
    hood_max = np.nanmax(b[idle], axis=0)
    hood_min_all = np.nanmin(b, axis=0)
    e = np.median(np.array(eyes_all), axis=0)
    eyes = [[float(e[0][0]), float(e[0][1])], [float(e[1][0]), float(e[1][1])]]
    mouth = [float(v) for v in np.median(np.array(mouth_all), axis=0)] if mouth_all else None
    centre = int(round((eyes[0][0] + eyes[1][0]) / 2))
    c = b[idle][:, centre - 3:centre + 4].mean(1)
    rise = float((np.nanmax(c) - np.nanmin(c)) / 2 / 0.6)
    data = {
        'frames': int(len(masks)),
        'eyes': eyes,
        'mouth': mouth,
        'hood_min': {str(x): float(hood_min[x]) for x in range(1024) if not math.isnan(hood_min[x])},
        'hood_max': {str(x): float(hood_max[x]) for x in range(1024) if not math.isnan(hood_max[x])},
        'hood_min_all': {str(x): float(hood_min_all[x]) for x in range(1024)
                         if not math.isnan(hood_min_all[x])},
        'idle_frames': int(idle.sum()),
        'fabric': [float(v) for v in np.median(fabric, axis=0)],
        'fur': [float(v) for v in np.median(fur, axis=0)],
        'neck_rise': rise,
        'hood_centre_range': [float(np.nanmin(c)), float(np.nanmax(c))],
    }
    os.makedirs(SRC, exist_ok=True)
    with open(RIG_JSON, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    Image.fromarray((always * 255).astype(np.uint8)).save(RIG_ALWAYS, optimize=True)
    Image.fromarray((union * 255).astype(np.uint8)).save(os.path.join(SRC, 'rig_union.png'), optimize=True)
    print('кадров', len(masks), 'глаза', eyes, 'рот', mouth)
    print('ткань', np.round(data['fabric'], 1), 'мех', np.round(data['fur'], 1))
    print('низ капюшона посередине', data['hood_centre_range'], 'подъём шеи на ед. вдоха', round(rise, 2))


# ============================================================ тело

def body(kind, rig_data, always, real):
    """Тело малыша в рамке Dart: kind — 'sit' или 'lie'."""
    if kind == 'sit':
        name, eyes_guess, neck, box = '01_sit_front', D_SIT_EYES, D_SIT_NECK, SIT_BOX
    else:
        name, eyes_guess, neck, box = '04_lie_back', D_LIE_EYES, D_LIE_NECK, LIE_BOX
    src = load_rgba(os.path.join(REFS, 'D', name + '.png'))
    shadow = load_rgba(os.path.join(REFS, 'D', name + '_shadow.png'))
    d_l, d_r = refine_eyes(src, eyes_guess)
    e_l, e_r = rig_data['eyes']
    # Лист → экранные ед. (S) без поворота: пол малыша остаётся ровным, как
    # на листе; масштаб — по расстоянию между глазами, середина глаз листа —
    # на середину глаз рига (лёжа — повёрнутую с головой на LIE_ANGLE).
    if kind == 'lie':
        c, s = math.cos(LIE_ANGLE), math.sin(LIE_ANGLE)
        px, py = LIE_PIVOT
        rot = np.array([[c, -s, px - c * px + s * py], [s, c, py - s * px - c * py]])
    else:
        rot = np.array([[1.0, 0, 0], [0, 1.0, 0]])
    mid_a = (np.add(e_l, e_r)) / 2
    mid_s = rot[:, :2] @ mid_a + rot[:, 2]
    mid_d = (np.add(d_l, d_r)) / 2
    scale = math.hypot(*np.subtract(e_r, e_l)) / math.hypot(*np.subtract(d_r, d_l))
    to_s = np.array([[scale, 0, mid_s[0] - scale * mid_d[0]], [0, scale, mid_s[1] - scale * mid_d[1]]])
    to_a = compose(cv2.invertAffineTransform(rot), to_s)
    d_ang = math.degrees(math.atan2(d_r[1] - d_l[1], d_r[0] - d_l[0]))
    a_ang = math.degrees(math.atan2(e_r[1] - e_l[1], e_r[0] - e_l[0]))
    head = a_ang + (math.degrees(LIE_ANGLE) if kind == 'lie' else 0)
    print(f'{kind}: глаза листа {np.round(d_l, 1)} {np.round(d_r, 1)}, масштаб {scale:.4f} ед./px; '
          f'линия глаз листа {d_ang:+.2f}°, головы {head:+.2f}° (тело не поворачивается)')

    # Работаем в артборде головы: холст A покрывает рамку S, повёрнутую назад.
    corners = np.array([[box[0], box[1]], [box[2], box[1]], [box[0], box[3]], [box[2], box[3]]], float)
    inv_rot = cv2.invertAffineTransform(rot)
    ca = corners @ inv_rot[:, :2].T + inv_rot[:, 2]
    a_box = (math.floor(ca[:, 0].min()) - 4, math.floor(ca[:, 1].min()) - 4,
             math.ceil(ca[:, 0].max()) + 4, math.ceil(ca[:, 1].max()) + 4)
    a_size = (int((a_box[2] - a_box[0]) * UP), int((a_box[3] - a_box[1]) * UP))
    a_canvas = canvas_matrix(a_box)
    img = warp(src, compose(a_canvas, to_a), a_size)
    h, w = img.shape[:2]
    ax = a_box[0] + (np.arange(w) + 0.5) / UP
    ay = a_box[1] + (np.arange(h) + 0.5) / UP

    # линия шеи в A: ломаная листа → A, y по x
    if kind == 'sit':
        pts = np.array(neck, float)
    else:
        pts = np.array([(x, y) for y, x in neck], float)
    pa = pts @ to_a[:, :2].T + to_a[:, 2]
    pa = pa[np.argsort(pa[:, 0])]
    neck_y = np.interp(ax, pa[:, 0], pa[:, 1])
    below = ay[:, None] >= neck_y[None, :]
    alpha = img[..., 3] / 255

    # низ капюшона рига на вершине (самое высокое положение) — по x
    hm = {int(k): v for k, v in rig_data['hood_min'].items()}
    hx = np.array(sorted(hm))
    hood_min = np.interp(ax, hx, [hm[x] for x in hx], left=np.nan, right=np.nan)
    if always is not None:
        ix = np.clip(np.round(ax).astype(int), 0, 1023)
        iy = np.clip(np.round(ay).astype(int), 0, 1023)
        inside = (ax[None, :] >= 0) & (ax[None, :] < 1024) & (ay[:, None] >= 0) & (ay[:, None] < 1024)
        alw = always[iy[:, None], ix[None, :]] & inside
        alw = ndimage.binary_erosion(alw, iterations=int(3 * UP))
    else:
        alw = np.zeros((h, w), bool)
        # прикидка: капюшон закрывает всё на 40 ед. выше своего нижнего края
        band = (ay[:, None] <= hood_min[None, :]) & (ay[:, None] >= hood_min[None, :] - 40)
        alw |= np.nan_to_num(band, nan=False).astype(bool)

    # тело есть под линией шеи в этом столбце
    j = np.clip(((neck_y + 4 - a_box[1]) * UP).astype(int), 0, h - 1)
    has_body = alpha[j, np.arange(w)] > 0.5
    has_body = ndimage.binary_dilation(has_body, iterations=int(4 * UP))
    hm_ok = ~np.isnan(hood_min)
    hmin = np.where(hm_ok, hood_min, np.inf)
    # самый высокий край капюшона и в эмоциях (встряхнулся, смех…): заливка
    # до него, но выше края покоя — только там, где в покое капюшон закрывает
    ha = {int(k): v for k, v in rig_data.get('hood_min_all', rig_data['hood_min']).items()}
    hax = np.array(sorted(ha))
    hood_all = np.interp(ax, hax, [ha[x] for x in hax], left=np.nan, right=np.nan)
    top = np.where(np.isnan(hood_all), np.where(hm_ok, hood_min, neck_y), np.minimum(hood_all, hmin))
    fill = (~below) & (ay[:, None] <= neck_y[None, :] + 2) & has_body[None, :] & (
        (ay[:, None] >= hmin[None, :]) | alw) & (ay[:, None] >= top[None, :] - 8)
    fill = ndimage.binary_closing(fill, iterations=2)
    # до самого края капюшона на вершине вдоха (эрозия «закрывает всегда»
    # оставляла под ним нитку в 1–2 px)
    fill |= (~below) & has_body[None, :] & (ay[:, None] <= neck_y[None, :] + 2) & \
        (ay[:, None] >= hmin[None, :] - 3) & (ay[:, None] >= top[None, :] - 8)
    # Концы заливки — не «полочкой»: у углов капюшона край идёт наискось,
    # продолжением линии плеча (WING_SLOPE), от самого края кофты на линии
    # шеи, а не вертикальным срезом — между боком капюшона и плечом
    # остаётся выемка, как у «ребёнка».
    cols = np.nonzero((fill & ~alw).any(0))[0]
    if len(cols):
        xl, xr = int(cols[0]), int(cols[-1])
        row = np.clip(((neck_y + 1.5 - a_box[1]) * UP).astype(int), 0, h - 1)
        body_at = alpha[row, np.arange(w)] > 0.5

        def shoulder(x, step):
            """Крайний столбец, где кофта доходит до линии шеи: от конца
            заливки наружу (не дальше WING_REACH), а нет кофты — внутрь."""
            far = int(WING_REACH * UP)
            for _ in range(far):
                if body_at[x]:
                    break
                x -= step
            for _ in range(far):
                if not (0 <= x + step < w and body_at[x + step]):
                    break
                x += step
            return x

        bl, br = shoulder(xl, -1), shoulder(xr, +1)
        line = np.maximum(neck_y[bl] - WING_SLOPE * (ax - ax[bl]),
                          neck_y[br] - WING_SLOPE * (ax[br] - ax))
        span = (np.arange(w) >= bl) & (np.arange(w) <= br)
        outer = span & ((np.arange(w) < xl) | (np.arange(w) > xr))
        fill |= (~below) & outer[None, :] & (ay[:, None] <= neck_y[None, :] + 2)
        fill &= (ay[:, None] >= line[None, :]) & span[None, :]

    # цвет: синее — к ткани рига, мех — к меху рига
    d_fab, d_fur = medians(img, below & (alpha > 0.9))
    fabric_gain = np.array(rig_data['fabric']) / d_fab
    fur_gain = np.array(rig_data['fur']) / d_fur
    print(f'  ткань листа {np.round(d_fab, 1)} → {np.round(rig_data["fabric"], 1)}; '
          f'мех {np.round(d_fur, 1)} → {np.round(rig_data["fur"], 1)}')
    kept = img.copy()
    kept[..., 3] = np.where(below, img[..., 3], 0)
    if kind == 'lie':
        # Мех лапок и ступней — по зонам: по цвету на всей картинке в «мех»
        # попадали жёлтые шорты в тени, их медиана уводила лапки в
        # серо-розовое (проверка 01.12: кисть 202/190/193 при мордочке
        # кремовой). Теперь мех листа → мех рига, как у сидящего.
        zone = np.zeros(src.shape[:2], np.uint8)
        for poly in D_LIE_FUR:
            cv2.fillPoly(zone, [np.array(poly, np.int32)], 1)
        zone = ndimage.gaussian_filter(zone.astype(np.float32), 3.0)
        zone = cv2.warpAffine(zone, compose(a_canvas, to_a).astype(np.float32), a_size,
                              flags=cv2.INTER_LINEAR).astype(np.float64)
        fur_w = zone_fur(img[..., :3], zone)
        d_fur = np.median(img[..., :3][below & (alpha > 0.94) & (fur_w > 0.9)], axis=0)
        fur_gain = np.array(rig_data['fur']) / d_fur
        print(f'  мех по зонам: {np.round(d_fur, 1)} → {np.round(rig_data["fur"], 1)}')
        kept = recolor(kept, fabric_gain, np.ones(3))
        kept[..., :3] = np.clip(kept[..., :3] * (1 + fur_w[..., None] * (fur_gain - 1)), 0, 255)
    else:
        kept = recolor(kept, fabric_gain, fur_gain)
    # ткань у шеи — источник ровного края: синее в полосе под линией шеи
    blue, _, _ = classes(kept[..., :3])
    near = below & (ay[:, None] >= neck_y[None, :] + 8) & (ay[:, None] <= neck_y[None, :] + 45) & \
        (kept[..., 3] > 240) & (blue > 0.9)
    near = ndimage.binary_erosion(near, iterations=int(2 * UP))
    # Мягкий край — только снаружи (под капюшоном и у плеч); у линии шеи
    # заливка плотная до самой кофты: иначе между ними оставалась
    # полупрозрачная нитка, сквозь которую светил фон (проверка 01.12).
    solid = fill | (below & (kept[..., 3] > 128))
    soft = ndimage.gaussian_filter(solid.astype(np.float64), 0.8 * UP)
    soft = np.where(below, 0, soft)
    lift = neck_y[None, :] - ay[:, None]
    edge = below & (lift > -EDGE_BAND) & (kept[..., 3] > 240) & (blue > 0.5)
    out_a = smear_fill(kept, near, soft, seed=17 if kind == 'sit' else 23, lift=lift, edge=edge)

    # A → рамка S
    s_size = (int((box[2] - box[0]) * UP), int((box[3] - box[1]) * UP))
    a_to_s = compose(canvas_matrix(box), compose(rot, cv2.invertAffineTransform(a_canvas)))
    out = warp(out_a, a_to_s, s_size)
    save_rgba(out, os.path.join(NURSERY, f'baby_{kind}.png'))
    sh = warp(shadow, compose(canvas_matrix(box), to_s), s_size)
    save_rgba(sh, os.path.join(NURSERY, f'baby_{kind}_shadow.png'))

    # числа для Dart: пол, края, шея
    ys_, xs_ = np.nonzero(out[..., 3] > 128)
    sx = box[0] + xs_ / UP
    sy = box[1] + ys_ / UP
    floor = float(np.percentile(sy, 99.8))
    neck_mid = float(np.interp((e_l[0] + e_r[0]) / 2, ax, neck_y))
    print(f'  рамка {box}; тело x {sx.min():.0f}…{sx.max():.0f}, y {sy.min():.0f}…{sy.max():.0f}; '
          f'пол ≈ {floor:.0f}; шея посередине (A) {neck_mid:.0f}; заливка {int(fill.sum())} px')
    return {'floor': floor, 'left': float(sx.min()), 'right': float(sx.max()),
            'neck': neck_mid, 'centre_x': float((sx.min() + sx.max()) / 2)}


# ============================================================ бутылочка

def bottle(rig_data):
    src = load_rgba(os.path.join(REFS, 'B', '08_bottle_at_mouth.png'))
    prop = load_rgba(os.path.join(REFS, 'B', '08_bottle_at_mouth_prop.png'))
    b_l, b_r = refine_eyes(src, B08_EYES)
    e_l, e_r = rig_data['eyes']
    to_a, scale, turn = similarity(b_l, b_r, e_l, e_r)
    pm = prop[..., 3] > 128
    yy, xx = np.nonzero(pm)
    pts = np.c_[xx, yy].astype(np.float64)
    mid = pts.mean(0)
    _, _, vt = np.linalg.svd(pts - mid, full_matrices=False)
    axis = vt[0] if vt[0][1] > 0 else -vt[0]        # от соски вниз к донышку
    perp = np.array([-axis[1], axis[0]])
    t = (pts - mid) @ axis
    q = (pts - mid) @ perp
    t0, t1 = np.percentile(t, 0.3), np.percentile(t, 99.7)
    # радиус — по видимой части (правую сторону закрывает лапка)
    radius = float(np.percentile(np.abs(q[(t > t0 + 0.2 * (t1 - t0)) & (t < t1 - 0.2 * (t1 - t0))]), 97))
    cap = mid + axis * t0
    nipple = cap + axis * 6
    bottom = mid + axis * t1
    tilt = math.degrees(math.atan2(axis[0], axis[1]))   # от вертикали, + — верх вправо
    tilt = -tilt
    n_a = to_a[:, :2] @ nipple + to_a[:, 2]
    # лист → холст с началом у соски
    to_c = compose(canvas_matrix(BOTTLE_BOX), np.array([[1, 0, -n_a[0]], [0, 1, -n_a[1]]]) @ np.vstack([to_a, [0, 0, 1]]))
    size = (int((BOTTLE_BOX[2] - BOTTLE_BOX[0]) * UP), int((BOTTLE_BOX[3] - BOTTLE_BOX[1]) * UP))

    H, W = src.shape[:2]
    gy, gx = np.mgrid[0:H, 0:W]
    rel = np.dstack([gx - mid[0], gy - mid[1]])
    tt = rel @ axis
    qq = rel @ perp
    # полная бутылочка: видимая часть и её отражение через ось (правый бок
    # закрыт лапкой) — выпуклая оболочка
    mirror = mid + np.outer(t, axis) - np.outer(q, perp)
    hull_pts = np.vstack([pts, mirror]).astype(np.int32)
    full = np.zeros((H, W), np.uint8)
    cv2.fillPoly(full, [cv2.convexHull(hull_pts)], 1)
    full = full.astype(bool)
    seen = pm & (src[..., 3] > 200)
    # цвет по сечению: среднее по видимой части для каждого |q| и t-полосы
    rgb = src[..., :3]
    prof = np.zeros((int(2 * radius) + 3, 3))
    cnt = np.zeros(int(2 * radius) + 3)
    qi = np.clip(np.round(qq + radius + 1).astype(int), 0, len(cnt) - 1)
    for c in range(3):
        np.add.at(prof[:, c], qi[seen], rgb[..., c][seen])
    np.add.at(cnt, qi[seen], 1)
    prof = prof / np.maximum(cnt, 1)[:, None]
    # нет данных (под лапкой) — отражение с другой стороны
    for i in range(len(cnt)):
        if cnt[i] < 5:
            j = len(cnt) - 1 - i
            prof[i] = prof[j] if cnt[j] >= 5 else rgb[seen].mean(0)
    synth = prof[qi]
    # у самой кромки цвет — из сечения (на листе там светлый ореол), край
    # мягкий: без ореола и без звона после поворота
    core = ndimage.binary_erosion(seen, iterations=2)
    b_rgb = np.where(core[..., None], rgb, synth)
    whole = ndimage.binary_erosion(full | seen, iterations=1)
    b_a = 255.0 * feather(whole)
    bottle_rgba = np.dstack([b_rgb, b_a])
    # заглушка листа (цилиндр с крышкой) — в исходники; в приложение идёт
    # бутылочка с соской, кольцом и молоком (tool/rooms/paint_baby_bottle.py,
    # 02.12: заглушка «читалась стаканом»)
    plain = os.path.join(SRC, 'bottle_plain.png')
    save_rgba(warp(bottle_rgba, to_c, size), plain)
    sys.path.insert(0, os.path.join(ROOT, 'tool', 'rooms'))
    import paint_baby_bottle
    paint_baby_bottle.main(plain, os.path.join(KITCHEN, 'bottle.png'))

    # лапки: многоугольник без бутылочки; рукава вниз — продолжением
    fab_gain = np.array(rig_data['fabric'])
    fur_gain = np.array(rig_data['fur'])
    for side, poly in (('l', B08_PAW_L), ('r', B08_PAW_R)):
        m = np.zeros((H, W), np.uint8)
        cv2.fillPoly(m, [np.array(poly, np.int32)], 1)
        poly_soft = feather(m.astype(bool))
        m = m.astype(bool) & (src[..., 3] > 10)
        if side == 'r':
            paw = m
        else:
            paw = m & ~full
        layer = src.copy()
        # край многоугольника мягкий (у бутылочки левая лапка режется по
        # ней — там её закрывает сама бутылочка и заливка мехом); наружный
        # край рукава подрезан на пару px — без светлой каймы вырезки листа
        outline = feather(ndimage.binary_erosion(src[..., 3] > 200, iterations=2))
        layer[..., 3] = np.where(paw, src[..., 3] * poly_soft * outline, 0)
        # рукав вниз: строка у низа многоугольника тянется на SLEEVE_DOWN —
        # ровно вниз (прежде повторялись 8 строк по кругу, край шёл пилой)
        rows = np.nonzero(paw.any(1))[0]
        y_end = rows.max()
        last = src[y_end - 4].copy()
        last[:, 3] = np.where(paw[y_end - 4], last[:, 3], 0)
        for yk in range(y_end - 3, min(H, y_end - 3 + SLEEVE_DOWN)):
            layer[yk] = last
        d_fab, d_fur = medians(layer, layer[..., 3] > 200)
        layer = recolor(layer, fab_gain / d_fab, fur_gain / d_fur)
        if side == 'l':
            # за бутылочкой — мех лапки (видно, пока лапки берут бутылочку)
            hull = np.zeros((H, W), np.uint8)
            fy, fx = np.nonzero(paw & (classes(src[..., :3])[2] > 0.8))
            if len(fy):
                cv2.fillPoly(hull, [cv2.convexHull(np.c_[fx, fy].astype(np.int32))], 1)
            behind = hull.astype(bool) & full & ~paw
            furc = np.median(layer[..., :3][paw & (classes(layer[..., :3])[2] > 0.9)], axis=0)
            layer[..., :3] = np.where(behind[..., None], furc + grain((H, W), 5)[..., None], layer[..., :3])
            layer[..., 3] = np.where(behind, 255, layer[..., 3])
        save_rgba(warp(layer, to_c, size), os.path.join(KITCHEN, f'bottle_paw_{side}.png'))

    length = float((t1 - t0 - 6) * scale)
    middle = (to_a[:, :2] @ mid + to_a[:, 2]) - n_a
    print(f'бутылочка: соска (артборд) {np.round(n_a, 1)}, наклон на листе {tilt:.1f}°, '
          f'длина {length:.0f} ед., середина от соски {np.round(middle, 1)}, радиус {radius * scale:.0f} ед.')
    return {'nipple': n_a.tolist(), 'tilt': tilt, 'length': length, 'middle': middle.tolist()}


def cut():
    rig_data, always, real = rig()
    print('голова рига:', 'замер' if real else 'ПРИКИДКА (замера ещё нет)', rig_data['eyes'])
    sit = body('sit', rig_data, always, real)
    lie = body('lie', rig_data, always, real)
    b = bottle(rig_data)
    # Только для сверки. Числа в Dart (baby_body.dart, kitchen_baby.dart)
    # подобраны по кадрам приложения и значат не то же, что эти замеры
    # (линия пола — не 99,8-й процентиль низа, середина — вертикаль головы,
    # lieLeft в Dart — макушка капюшона рига, а не край тела): по этой
    # печати их не менять — только после пересъёмки.
    print('\nЗамеры вырезок — для сверки, в Dart НЕ переносить без пересъёмки:')
    print(f"  сидит: низ тела {sit['floor']:.0f}, середина по краям {sit['centre_x']:.0f}, "
          f"шея {sit['neck']:.0f}")
    print(f"  лежит: низ тела {lie['floor']:.0f}, тело по x {lie['left']:.0f}…{lie['right']:.0f}")
    print(f"  риг: подъём шеи на ед. вдоха {rig_data['neck_rise']:.2f}, рот {rig_data['mouth']}")
    print(f"  бутылочка: наклон на листе {b['tilt']:.1f}°, длина {b['length']:.0f}, "
          f"середина от соски ({b['middle'][0]:.0f}, {b['middle'][1]:.0f})")


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == 'measure':
        measure(sys.argv[2:])
    elif len(sys.argv) > 1 and sys.argv[1] == 'cut':
        cut()
    else:
        print(__doc__)
