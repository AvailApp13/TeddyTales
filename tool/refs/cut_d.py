"""Лист D (малыш: сидит, лежит, ползёт): вырезка мишки из фона без генераций.

Запуск (лист — сгенерированный файл, поэтому Python с -I):
    python3 -I tool/refs/cut_d.py <лист D4_*.png> assets_src/rive/boy/refs/D [01,02,...]

Для каждой из 8 поз (ячейки 2–5 обоих рядов):
1. Ярлык (где виден): буквы залиты цветом самого ярлыка с фактурой ткани,
   тонкая кромка по краю ярлыка не тронута; лицо ярлыка подведено к
   кремовому цвету ярлыка на фото (только цветность, свет и тени свои).
2. Фон ячейки — гладкий градиент: по строкам квадратика по x, сглаженный по
   y (Bc); у пола к нему добавлен местный остаток (тень) — Bl.
3. Маска: гистерезис (сильные пиксели — ядро, слабые — только связанные с
   ним: бледный край капюшона почти цвета фона); у пола — GrabCut с
   затравкой «гладкая тень — скорее фон», затем заливка пола от чистого фона
   по гладкой полутени без своего оттенка, срез по линии касания (стопы,
   попа, коленки, лапки, бок лёжа), мелкие дыры залиты, просветы оставлены.
4. Мягкая альфа по краю — проекция (C − B) на (F − B); у пола — по
   цветности. Цвет края очищен от фона: F = B + (C − B) / α — без каймы.
5. Контактная тень — отдельным файлом *_shadow.png (чёрный с альфой).
Холст — 1267×1344 в координатах ячейки: пол и масштаб общие для всех поз.
Выход: <NN>_<имя>.png, *_shadow.png, index.json, _sheet.jpg (лист-контроль).
"""

import json
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

CELL_W, CELL_H = 1267, 1344
FLOOR_Y = 1198  # пол внутри ряда (стоящий мишка на фото, из листа)

# (ряд, столбец, файл, имя по-русски, что за поза, ярлык или None,
#  нижняя зона «только с цветностью» в px от низа, подошвы видны)
# Ярлык: лицо ярлыка четырёхугольником (координаты ячейки, сняты по
# увеличенным кадрам листа) и сколько px края не трогать (кромка).
POSES = [
    (0, 1, "01_sit_front", "Сидит анфас",
     "сидит на попе, ножки вперёд к нам, лапки по бокам",
     {"poly": [(911, 1030), (933, 1030), (932, 1088), (912, 1089)], "edge": 1,
      "view": "с ребра"}, 230, True),
    (0, 2, "02_sit_profile_right", "Сидит, профиль вправо",
     "сидит, смотрит вправо по кадру; видна правая сторона мишки, ярлык на дальней ноге не виден",
     None, 230, True),
    (0, 3, "03_sit_profile_left", "Сидит, профиль влево",
     "сидит, смотрит влево по кадру; видна левая сторона мишки, ярлык на ближней (левой) ноге",
     {"poly": [(539, 1119), (612, 1076), (628, 1101), (552, 1139)], "edge": 2,
      "view": "плашмя"}, 230, True),
    (0, 4, "04_lie_back", "Лежит на спине",
     "лежит на спине головой влево, ножки вправо, мордочка к нам; ярлык торчит "
     "вверх у пояса шорт (левая нога мишки — сверху)",
     {"poly": [(935, 629), (946, 626), (965, 630), (990, 642), (985, 646), (950, 640), (937, 637)],
      "edge": 2, "view": "с ребра", "letters": False}, 420, True),
    (1, 1, "05_crawl_right_a", "Ползёт вправо, фаза 1",
     "на четвереньках, смотрит вправо по кадру; видна правая сторона, ярлык не виден",
     None, 230, True),
    (1, 2, "06_crawl_right_b", "Ползёт вправо, фаза 2",
     "на четвереньках вправо, другая фаза шага; видна правая сторона, ярлык не виден",
     None, 230, True),
    (1, 3, "07_crawl_left_a", "Ползёт влево, фаза 1",
     "на четвереньках, смотрит влево по кадру; видна левая сторона, ярлык на ближней (левой) ноге",
     {"poly": [(905, 1011), (980, 1047), (977, 1071), (899, 1039)], "edge": 2,
      "view": "плашмя"}, 230, True),
    (1, 4, "08_crawl_left_b", "Ползёт влево, фаза 2",
     "на четвереньках влево, другая фаза шага; видна левая сторона, ярлык на ближней (левой) ноге",
     {"poly": [(902, 1011), (976, 1048), (972, 1071), (895, 1040)], "edge": 2,
      "view": "плашмя"}, 230, True),
]

# Насколько выше самой нижней точки ещё ищется линия касания пола: у малыша
# на четвереньках коленки (дальше от нас) на ~50 px выше передних лапок,
# лёжа — бок касается пола по всей длине.
CC_DEBUG = None  # отладка линии касания (список или None)

CONTACT_REACH = {"01": 45, "02": 45, "03": 45, "04": 130, "05": 100, "06": 100, "07": 100, "08": 100}

# Цвет лица ярлыка на фото docs/reference/bear-source.jpg (Lab OpenCV float:
# L 0–100, a и b — со знаком): кремовый.
PHOTO_LABEL_AB = (2.5, 10.0)

# Ярлык по позам: где виден и что с ним (сторона везде верная — ярлык на
# левой ноге мишки: виден, когда мишка повёрнут к нам левым боком или анфас).
LABEL_NOTE = {
    "01": "справа в кадре, с ребра (левая нога мишки), как на фото; модель нарисовала на нём тёмные "
          "значки-буквы — убраны",
    "02": "не виден: мишка смотрит вправо, ярлык на дальней (левой) ноге — верно",
    "03": "на ближней (левой) ноге, плашмя; на нём были буквы — убраны",
    "04": "торчит вверх у пояса шорт (левый бок мишки лёжа — сверху), с ребра; букв нет; тёмная "
          "чёрточка у основания — тень/кромка у шорт, не буквы, не трогали",
    "05": "не виден: мишка смотрит вправо, ярлык на дальней (левой) ноге — верно",
    "06": "не виден: мишка смотрит вправо, ярлык на дальней (левой) ноге — верно",
    "07": "на ближней (левой) ноге, плашмя; на нём были буквы — убраны; тонкая коричневая кромка "
          "по сгибу (левый край ярлыка) сохранена",
    "08": "на ближней (левой) ноге, плашмя; на нём были буквы — убраны; тонкая коричневая кромка "
          "по сгибу (левый край ярлыка) сохранена",
}

# замечено при проверке, не правили (правка — только по решению заказчика)
NOTES = {
    "01": ["тёмная щель под шортами между ножками (тень у пола) ушла в фон: низ шорт там — по краю ткани"],
    "04": ["лежит дальше от нас, чем стоящий мишка: нижняя точка y≈1100, а не пол 1198; "
           "в ячейку помещается целиком (до левого края 130 px, до правого 158 px)",
           "просвет между ножками — прозрачный"],
    "06": ["левый бок коленки — бледный размытый мех почти цвета пола: край там резче, чем на "
           "листе, и на 3–8 px уже"],
}

# Общие ограничения обработки (для index.json)
LIMITS = [
    "у пола граница по линии касания: затенённый низ мишки — в вырезке, тёмная линия касания и "
    "полутень пола — в *_shadow.png; местами у пола ступеньки в 2–6 px",
    "бледный край меха и капюшона на свету почти цвета фона — там край мягче (размыт), чем у "
    "контрастных мест",
    "тень на полу под мишкой (под животиком, между ножками) отделена от меха по гладкости и "
    "оттенку; тёмная щель вплотную под тканью ушла в фон",
]


# ---------------------------------------------------------------- утилиты

def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def dilate(m, r):
    return cv2.dilate(m.astype(np.uint8), disk(r)) > 0


def erode(m, r):
    return cv2.erode(m.astype(np.uint8), disk(r)) > 0


def gblur(x, s):
    return cv2.GaussianBlur(x, (0, 0), s)


def to_lab(rgb255):
    return cv2.cvtColor((np.clip(rgb255, 0, 255) / 255.0).astype(np.float32), cv2.COLOR_RGB2Lab)


def from_lab(lab):
    return cv2.cvtColor(lab.astype(np.float32), cv2.COLOR_Lab2RGB).astype(np.float64) * 255.0


def normconv(img, w, sigmas):
    """Гладкое продолжение img из пикселей с w=1: сначала мелкий масштаб,
    где его не хватает — крупнее."""
    img = img.astype(np.float32)
    w = w.astype(np.float32)
    out = np.zeros_like(img)
    got = np.zeros(w.shape, bool)
    for s in sigmas:
        num = gblur(img * w[..., None], s)
        if num.ndim == 2:
            num = num[..., None]
        den = gblur(w, s)
        est = num / np.maximum(den, 1e-6)[..., None]
        ok = (den > 0.15) & ~got
        out[ok] = est[ok]
        got |= ok
    if not got.all():
        out[~got] = img[w > 0].mean(0)
    return out


def push_pull(img, w, levels=9):
    """Заливка пустот (w == 0) гладким продолжением известных пикселей."""
    img = img.astype(np.float64)
    w = w.astype(np.float64)
    if img.ndim == 2:
        img = img[..., None]
    pyr = []
    cur_i, cur_w = img * w[..., None], w.copy()
    for _ in range(levels):
        pyr.append((cur_i, cur_w))
        if min(cur_w.shape) < 4:
            break
        h, ww = cur_w.shape
        cur_i = cv2.resize(cv2.GaussianBlur(cur_i, (5, 5), 0), ((ww + 1) // 2, (h + 1) // 2),
                           interpolation=cv2.INTER_AREA)
        cur_w = cv2.resize(cv2.GaussianBlur(cur_w, (5, 5), 0), ((ww + 1) // 2, (h + 1) // 2),
                           interpolation=cv2.INTER_AREA)
        if cur_i.ndim == 2:
            cur_i = cur_i[..., None]
    ci, cw = pyr[-1]
    est = ci / np.maximum(cw[..., None], 1e-9)
    for ci, cw in reversed(pyr[:-1]):
        h, ww = cw.shape
        up = cv2.resize(est, (ww, h), interpolation=cv2.INTER_LINEAR)
        if up.ndim == 2:
            up = up[..., None]
        own = ci / np.maximum(cw[..., None], 1e-9)
        k = np.clip(cw, 0, 1)[..., None]
        est = k * own + (1 - k) * up
    return est if img.shape[2] > 1 else est[..., 0]


def row_background(img, excl, deg=2, sigma=6.0):
    """Фон: по каждой строке полином по x из пикселей фона, сглажен по y."""
    h, w, _ = img.shape
    x = np.arange(w) / w
    V = np.stack([x ** k for k in range(deg + 1)], 1)
    coef = np.full((h, deg + 1, 3), np.nan)
    for y in range(h):
        ok = ~excl[y]
        if ok.sum() < 120:
            continue
        A = V[ok]
        sol, *_ = np.linalg.lstsq(A, img[y, ok], rcond=None)
        res = np.abs(A @ sol - img[y, ok]).max(1)
        keep = res < max(6.0, np.percentile(res, 90))
        if keep.sum() > 100:
            sol, *_ = np.linalg.lstsq(A[keep], img[y, ok][keep], rcond=None)
        coef[y] = sol
    rows = np.arange(h)
    good = ~np.isnan(coef[:, 0, 0])
    for k in range(deg + 1):
        for ch in range(3):
            c = coef[:, k, ch]
            c[~good] = np.interp(rows[~good], rows[good], c[good])
            coef[:, k, ch] = c
    coef = _smooth_rows(coef, sigma)
    return np.einsum("xk,ykc->yxc", V, coef)


def _smooth_rows(coef, sigma):
    h = coef.shape[0]
    r = int(3 * sigma)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    flat = coef.reshape(h, -1)
    pad = np.pad(flat, ((r, r), (0, 0)), mode="edge")
    out = np.stack([np.convolve(pad[:, j], k, mode="valid") for j in range(flat.shape[1])], 1)
    return out.reshape(coef.shape)


def chroma(v):
    return v - v.mean(-1, keepdims=True)


def largest_filled(mask, keep_open=None):
    """Самая большая область с залитыми дырами.

    keep_open(маска дыры) -> True: дыра — настоящий просвет фона, не заливать.
    """
    n, lab, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), 8)
    if n <= 1:
        return mask
    i = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    m = (lab == i).astype(np.uint8)
    inv = (1 - m).astype(np.uint8)
    n2, lab2 = cv2.connectedComponents(inv, 4)
    border = set(np.unique(np.concatenate([lab2[0], lab2[-1], lab2[:, 0], lab2[:, -1]])).tolist())
    out = m > 0
    for j in range(1, n2):
        if j in border:
            continue
        hole = lab2 == j
        if keep_open is not None and keep_open(hole):
            continue
        out |= hole
    return out


def contact_cut(C, core, ybot, reach=45, soft=None, keep_open=None):
    """Низ тела у пола (стопы, попа, коленки, лапки): срез по линии касания.

    Под каждой точкой опоры — тёмная линия касания (тень на полу). По каждой
    колонке, где маска доходит до пола, ищем самую тёмную точку у низа маски
    и поднимаемся, пока яркость не вернётся на четверть к меху: выше —
    мишка, ниже — тень. Возвращает маску и {x: (последняя целая строка, доля
    следующей)}.
    """
    h, w = core.shape
    L = cv2.blur(C.mean(-1), (3, 3))
    core = core.copy()
    top = max(0, ybot - 90 - reach)
    bnd = np.full(w, np.nan)
    anc = np.full(w, np.nan)  # колонки, что кончаются выше пола: их низ — граница
    for x in range(w):
        ys = np.nonzero(core[top:, x])[0]
        if len(ys) == 0:
            continue
        y_low = top + int(ys.max())
        if y_low < ybot - reach:
            anc[x] = y_low
            continue  # колонка кончается выше пола (бок, просвет)
        # линия касания — самое тёмное место у низа маски (до 40 px выше
        # низа: маска могла захватить светлеющую полутень под линией); чем
        # выше, тем строже (складка шорт выше линии касания — не она)
        lo, hi = max(y_low - 40, 1), min(y_low + 3, h - 2)
        prof = L[lo:hi + 1, x] + 0.4 * (y_low - np.arange(lo, hi + 1))
        ym = lo + int(np.argmin(prof))
        a0, a1 = max(ym - 24, 0), max(ym - 8, 1)
        fur = L[a0:a1, x][core[a0:a1, x]]
        if len(fur) < 6:
            continue
        lfur, lmin = float(np.median(fur)), float(L[ym, x])
        below = L[min(ym + 8, h - 1):min(ym + 20, h), x]
        lbel = float(below.max()) if len(below) else lmin
        if CC_DEBUG is not None:
            CC_DEBUG.append((x, y_low, ym, round(lfur), round(lmin), round(lbel)))
        if lfur - lmin < 25 and not (lfur - lmin >= 12 and lbel - lmin >= 40):
            continue
        half = lfur - 0.75 * (lfur - lmin)
        y = ym
        while y > ym - 20 and L[y, x] < half:
            y -= 1
        l0, l1 = L[y, x], L[y + 1, x]
        frac = float(np.clip((l0 - half) / max(l0 - l1, 1e-6), 0, 1))
        # проверка: ниже настоящей линии касания — гладкий пол; если ниже
        # (через 6 px от линии) в маске ещё есть ворс — линия найдена в мехе
        if soft is not None:
            # (сам резкий край линии даёт «ворс» ещё на ~10 px ниже)
            below_m = core[y + 12:, x]
            if (below_m & ~soft[y + 12:, x]).sum() > 8:
                continue
        bnd[x] = y + 1 + frac
    xs = np.nonzero(~np.isnan(bnd))[0]
    for i0, i1 in zip(xs[:-1], xs[1:]):
        if 1 < i1 - i0 <= 16:
            bnd[i0 + 1:i1] = np.interp(np.arange(i0 + 1, i1), [i0, i1], [bnd[i0], bnd[i1]])
    # длинный пропуск (до 70 колонок) между линиями касания (или между линией
    # и низом колонки выше пола): граница по соседям, но срезаем под ней
    # только гладкое и не ткань (полутень пола у края шорт)
    soft_bnd = {}
    comb = np.where(np.isnan(bnd), anc, bnd)
    xs = np.nonzero(~np.isnan(comb))[0]
    if soft is not None:
        for i0, i1 in zip(xs[:-1], xs[1:]):
            # концы — не дальше 25 px по высоте (иначе это лапка рядом с
            # животиком: срез по такой линии задел бы бок лапки)
            if not (1 < i1 - i0 <= 70 and abs(comb[i0] - comb[i1]) <= 25):
                continue
            both = not np.isnan(bnd[i0]) and not np.isnan(bnd[i1])
            one = not np.isnan(bnd[i0]) or not np.isnan(bnd[i1])
            if not one:
                continue
            if not both:
                # линия касания с одной стороны, низ колонки выше пола — с
                # другой: только «пенёк», что свисает ниже обоих концов
                lows = [np.nonzero(core[:, x])[0].max() for x in range(i0 + 1, i1) if core[:, x].any()]
                if not lows or max(lows) < max(comb[i0], comb[i1]) + 6:
                    continue
            for x in range(i0 + 1, i1):
                soft_bnd[x] = float(np.interp(x, [i0, i1], [comb[i0], comb[i1]]))
    for x, b in soft_bnd.items():
        y = int(np.ceil(b)) + 1
        core[y:, x] &= ~soft[y:, x]
    cut = {}
    xs = np.nonzero(~np.isnan(bnd))[0]
    if len(xs):
        runs = np.split(xs, np.nonzero(np.diff(xs) > 1)[0] + 1)
        for run in runs:
            v = bnd[run]
            if len(v) >= 5:
                pad = np.pad(v, 3, mode="edge")
                v = np.array([np.median(pad[i:i + 7]) for i in range(len(v))])
                k = np.exp(-0.5 * (np.arange(-4, 5) / 1.6) ** 2)
                k /= k.sum()
                v = np.convolve(np.pad(v, 4, mode="edge"), k, mode="valid")
            for x, b in zip(run, v):
                y = int(np.floor(b))
                core[y:, x] = False
                cut[int(x)] = (y - 1, float(b - y))
    band = np.zeros_like(core)
    band[max(0, ybot - max(40, reach)):] = True
    opened = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_OPEN, disk(3)) > 0
    core = np.where(band, opened, core)
    return largest_filled(core, lambda hole: bool((hole & band).any())
                          or (keep_open is not None and keep_open(hole))), cut


def seal_pockets(core, keep_open, r=4):
    """Складки цвета фона с узким выходом наружу — залить."""
    cc = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_CLOSE, disk(r)) > 0
    filled = largest_filled(cc, keep_open)
    holes = filled & ~cc
    if not holes.any():
        return core
    add = (cc & ~core) & dilate(holes, r + 1)
    return core | holes | add


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- ярлык

def label_region(shape, poly):
    """Лицо ярлыка — многоугольник, снятый по увеличенному кадру листа (по
    цвету не найти: мех стоп у ярлыка такой же бледно-розовый)."""
    region = np.zeros(shape[:2], np.uint8)
    cv2.fillPoly(region, [np.array(poly, np.int32)], 1)
    return region.astype(bool)


def remove_letters(C, region, edge=2):
    """Буквы (тёмное на лице ярлыка) залить цветом самого ярлыка с фактурой
    ткани. Край ярлыка (edge px) не трогаем — там его кромка."""
    inner = erode(region, edge)
    lab = to_lab(C)
    L = lab[..., 0]
    med = float(np.median(L[inner]))
    body0 = inner & (L > med - 6.0)
    Lref = normconv(L[..., None], body0, (3, 8, 16))[..., 0]
    text = inner & (L < Lref - 3.5)
    text = dilate(text, 2) & inner
    keep = inner & ~text
    fill = normconv(lab, keep, (2.5, 6, 14))
    rng = np.random.default_rng(7)
    sd = float(np.std(L[keep] - Lref[keep])) if keep.sum() > 20 else 1.0
    noise = gblur(rng.normal(0, 1, L.shape).astype(np.float32), 0.7)
    noise *= min(sd, 0.8) / max(float(noise.std()), 1e-6)
    new = lab.copy()
    new[text] = fill[text]
    new[..., 0] = np.where(text, new[..., 0] + noise, new[..., 0])
    soft = gblur(text.astype(np.float32), 0.8)[..., None]
    out = from_lab(lab * (1 - soft) + new * soft)
    return out, int(text.sum())


def recolor_label(C, region):
    """Лицо ярлыка — к кремовому цвету ярлыка на фото (только цветность;
    свет, тени и тёмная кромка свои)."""
    lab = to_lab(C)
    core = erode(region, 2)
    medA = float(np.median(lab[..., 1][core]))
    medB = float(np.median(lab[..., 2][core]))
    face = gblur(erode(region, 1).astype(np.float32), 0.8) * np.clip((lab[..., 0] - 60.0) / 8.0, 0, 1)
    tA = PHOTO_LABEL_AB[0] + 0.3 * (lab[..., 1] - medA)
    tB = PHOTO_LABEL_AB[1] + 0.3 * (lab[..., 2] - medB)
    lab[..., 1] = lab[..., 1] * (1 - face) + tA * face
    lab[..., 2] = lab[..., 2] * (1 - face) + tB * face
    return from_lab(lab), (round(medA, 1), round(medB, 1))


# ---------------------------------------------------------------- вырезка

def cut_cell(C, low_zone=230, force_fg=None, reach=45):
    h, w, _ = C.shape
    seam = np.zeros((h, w), bool)
    seam[:4] = True    # светлый шов на стыке рядов
    seam[-3:] = True
    seam[:, :3] = True  # швы между ячейками
    seam[:, -3:] = True

    # 1) грубая маска: отличие от медианы краёв строки
    side = np.r_[5:200, w - 200:w - 5]
    rowmed = np.median(C[:, side], 1)[:, None, :]
    d0 = C - rowmed
    rough = (np.abs(d0).max(-1) > 14) | (np.linalg.norm(chroma(d0), axis=-1) > 9)
    rough &= ~seam
    rough = largest_filled(cv2.morphologyEx(rough.astype(np.uint8), cv2.MORPH_OPEN, disk(2)) > 0)

    # 2) фон: строки (без мишки и без зоны тени) — гладкий градиент Bc; у пола
    # к нему добавляется местный остаток (тень) — Bl. Выше пола остатка нет:
    # иначе бледный край капюшона, не попавший в маску, сам становится «фоном»
    yy = np.arange(h)[:, None]

    def models(core):
        ys, xs = np.nonzero(core)
        x0, x1, ybot = xs.min(), xs.max(), ys.max()
        shadow_zone = np.zeros((h, w), bool)
        shadow_zone[max(0, ybot - 140):, max(0, x0 - 160):min(w, x1 + 160)] = True
        # тень под телом — до 140 px ниже нижнего края каждой колонки маски
        cols = core.any(0)
        lowest = np.where(cols, h - 1 - np.argmax(core[::-1], 0), -1)
        under = cols[None, :] & (yy > lowest[None, :] - 30) & (yy < lowest[None, :] + 140)
        shadow_zone |= dilate(under, 40) & (yy > ys.min())
        excl = dilate(core, 30) | seam | shadow_zone
        Bc = row_background(C, excl)
        bgpix = ~(dilate(core, 12) | seam)
        R = push_pull(C - Bc, bgpix)
        Bloc = Bc + R * (~bgpix)[..., None] + (C - Bc) * bgpix[..., None]
        wv = smoothstep(ybot - low_zone - 80, ybot - low_zone, yy.astype(np.float64))[..., None]
        Bl = Bc + wv * (Bloc - Bc)
        return Bc, Bl, shadow_zone, ybot

    Bc, Bl, shadow_zone, ybot = models(rough)

    # признаки тени на полу: темнее чистого фона, гладкая (без ворса), не
    # насыщенная ткань (жёлтые шорты, голубая кофта), а мех — с ворсом
    Lum = C.mean(-1)
    hp = Lum - gblur(Lum, 1.5)
    tex = np.sqrt(gblur(hp * hp, 3.0))

    def shadow_feats(Bc):
        rr = C / np.maximum(Bc, 1)
        k = rr.mean(-1)
        warm = rr[..., 0] - rr[..., 2]
        cn_c = np.linalg.norm(chroma(C - Bc), axis=-1)
        full_c = np.linalg.norm(C - Bc, axis=-1)
        return k, warm, cn_c, full_c

    # 3) твёрдая маска
    core_prev = rough
    for _ in range(2):
        D = C - Bl
        cn = gblur(np.linalg.norm(chroma(D), axis=-1), 1.2)
        full = gblur(np.linalg.norm(D, axis=-1), 1.2)
        k, warm, cn_c, full_c = shadow_feats(Bc)
        floor_band = np.zeros((h, w), bool)
        floor_band[ybot - 70:] = True
        low = np.zeros((h, w), bool)
        low[ybot - low_zone:] = True
        # тень на полу: гладкая, темнее чистого фона, оттенок (отсвет шорт и
        # меха) слабый относительно затемнения: dev < 0,03 + 0,42·(1 − k);
        # у меха подошв и лапок оттенок свой — dev/(1 − k) > 0,55; ткань —
        # насыщенная или голубая
        rr = C / np.maximum(Bc, 1)
        dev = np.abs(rr / np.maximum(k, 1e-3)[..., None] - 1).max(-1)
        tint_ok = dev < 0.03 + 0.42 * (1 - k)
        shadow_px = (low & (tex < 1.8) & tint_ok & (k < 0.95)
                     & (cn_c < 45) & (warm > -0.02))
        # тень — только сплошные гладкие пятна (под животиком, между ногами),
        # соединённые гладким переходом с чистым полом; редкие гладкие
        # пиксели в мехе у пола — не тень
        sl = cv2.morphologyEx(shadow_px.astype(np.uint8), cv2.MORPH_OPEN, disk(5)) > 0
        sl = dilate(sl, 2) & shadow_px
        floorish = low & (tex < 1.8) & (cn_c < 45) & (warm > -0.02) & tint_ok
        clear = (full_c < 6) & ~dilate(core_prev, 6)
        n2, lab2 = cv2.connectedComponents((floorish | sl).astype(np.uint8), 8)
        ok = np.zeros(n2, bool)
        ok[np.unique(lab2[clear & (floorish | sl)])] = True
        ok[0] = False
        sl &= ok[lab2]
        n3, lab3, st3, _ = cv2.connectedComponentsWithStats(sl.astype(np.uint8), 8)
        big = np.zeros(n3, bool)
        big[1:] = st3[1:, cv2.CC_STAT_AREA] >= 300
        shadow_like = big[lab3]
        bg_like = shadow_like | ((full_c < 10) & (cn_c < 6))

        def keep_open(hole, floor_band=floor_band, bg_like=bg_like, k=k, full_c=full_c):
            # просвет пола (между ногами, у пола) — фон; тёмные глазки и
            # носик — не просвет (они темнее любой тени на полу); бледный мех
            # у пола в дыре — не просвет
            if (hole & floor_band).any() and (hole.sum() > 150 or bg_like[hole].mean() > 0.3
                                              or full_c[hole].mean() < 12):
                return True
            # просвет между ножками лёжа замкнут со всех сторон: светлый,
            # почти цвета фона — просвет
            # (серая тень в ямке между лапкой и шортами — не просвет: она
            # заметно темнее фона)
            open_like = bg_like | ((full_c < 14) & (cn_c < 8))
            return hole.sum() > 60 and open_like[hole].mean() > 0.6 and k[hole].mean() > 0.6

        # гистерезис: сильные пиксели — ядро, слабые — только связанные с ним
        # (бледный край капюшона и меха почти цвета фона: шум фона < 4.5)
        strong = (full > 22) | (cn > 14)
        # серые пятна фона (виньетка у верха ячейки) — без цветности, не мишка
        weak = (cn > 5) | ((full > 10) & (cn > 3.5))
        # у пола: тень не мишка; светлая полутень у края — только с ворсом,
        # с заметной цветностью или голубая
        weak_low = weak & ((cn > 10) | (tex > 1.8) | (warm < -0.03))
        weak = np.where(low, weak_low, weak) & ~shadow_like
        weak = np.where(floor_band, weak & ((cn > 20) | (tex > 2.0)), weak)
        strong &= weak
        weak &= ~seam
        n, lab = cv2.connectedComponents(weak.astype(np.uint8), 8)
        hit = np.zeros(n, bool)
        hit[np.unique(lab[strong & weak])] = True
        hit[0] = False
        core = hit[lab]
        if force_fg is not None:
            core |= force_fg
        core = largest_filled(core, keep_open)

        # нижняя зона (у пола) — GrabCut: тень и ткань/мех различает по цвету
        # и по резким краям; затравка — ядро выше, гладкие тени — «скорее фон»
        hyst = core.copy()
        cand = dilate(core, 25) & ~seam
        gc = np.full((h, w), cv2.GC_PR_BGD, np.uint8)
        gc[cand] = cv2.GC_PR_FGD
        gc[shadow_px & cand] = cv2.GC_PR_BGD
        sure = erode(core, 12)
        gc[sure & ~low] = cv2.GC_FGD
        gc[sure & low & ~dilate(shadow_px, 6)] = cv2.GC_FGD
        gc[~cand] = cv2.GC_BGD
        gc[(full_c < 5) & ~sure] = cv2.GC_BGD
        if force_fg is not None:
            gc[force_fg] = cv2.GC_FGD
        img8 = np.ascontiguousarray(np.clip(C, 0, 255).astype(np.uint8)[..., ::-1])
        cv2.grabCut(img8, gc, None, np.zeros((1, 65)), np.zeros((1, 65)), 6, cv2.GC_INIT_WITH_MASK)
        fg = (gc == cv2.GC_FGD) | (gc == cv2.GC_PR_FGD)
        # GrabCut только убирает тень из ядра; добавлять может лишь у самого
        # края ядра или там, где есть ворс (гладкое пятно у пола — тень)
        fg &= dilate(hyst, 4) | (tex > 1.8)
        lowg = np.zeros((h, w), bool)
        lowg[ybot - low_zone:] = True
        core = np.where(lowg, fg, core)
        # пол «затекает» под мишку гладкой светлеющей полутенью: заливка от
        # чистого пола по гладким пикселям без своего оттенка (строже, чем
        # тень выше) — всё залитое — пол; останавливается на линии касания
        # (резкий край) и на мехе/ткани (свой оттенок)
        flood_ok = (lowg & (tex < 1.8) & (dev < 0.02 + 0.38 * (1 - k)) & (cn_c < 45)
                    & (warm > -0.02)) | clear
        flood_ok &= ~seam
        n4, lab4 = cv2.connectedComponents(flood_ok.astype(np.uint8), 4)
        okf = np.zeros(n4, bool)
        okf[np.unique(lab4[clear])] = True
        okf[0] = False
        floor = okf[lab4]
        core &= ~floor
        # тонкие остатки полутени у края
        opened = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_OPEN, disk(2)) > 0
        core = np.where(lowg, opened, core)
        # узкие выемки на краю меха (заливка пола зашла в бледный край) —
        # вернуть то, что GrabCut считал мишкой
        closed = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_CLOSE, disk(6)) > 0
        core |= closed & fg & ~clear & lowg
        if force_fg is not None:
            core |= force_fg
        dbg = {"shadow_like": floor, "weak": weak, "strong": fg, "hyst": hyst}
        core = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_OPEN, disk(1)) > 0
        core = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_CLOSE, disk(2)) > 0
        core = largest_filled(core, keep_open)
        core = seal_pockets(core, keep_open)
        smooth_nf = (tex < 1.8) & (cn_c < 45) & (warm > -0.02)
        # под линией касания полутень бывает и голубоватой (отсвет капюшона):
        # гладкое с оттенком «тени» тоже пол
        core, cut = contact_cut(C, core, ybot, reach, smooth_nf | ((tex < 1.8) & (cn_c < 45) & tint_ok),
                                keep_open)
        # у пола: тонкие «зубцы» и пеньки полутени (уже 13 px) — убрать,
        # если они гладкие (не ворс и не ткань)
        band2 = np.zeros((h, w), bool)
        band2[max(0, ybot - max(60, reach)):] = True
        opened = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_OPEN, disk(6)) > 0
        core &= ~(core & ~opened & band2 & smooth_nf)
        core = largest_filled(core, keep_open)
        core_prev = core
        Bc, Bl, shadow_zone, ybot = models(core)

    D = C - Bl
    floor_band = np.zeros((h, w), bool)
    floor_band[ybot - 70:] = True

    # мелкие дыры и выемки с узким горлом внутри мишки (до 500 px, не чистый
    # фон) — залить
    full_c = np.linalg.norm(C - Bc, axis=-1)
    cc = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_CLOSE, disk(3)) > 0
    inv = (~cc).astype(np.uint8)
    n5, lab5, st5, _ = cv2.connectedComponentsWithStats(inv, 4)
    border5 = set(np.unique(np.concatenate([lab5[0], lab5[-1], lab5[:, 0], lab5[:, -1]])).tolist())
    for j in range(1, n5):
        if j in border5 or st5[j, cv2.CC_STAT_AREA] > 500:
            continue
        hole = lab5 == j
        bgish = (full_c[hole] < 14) & (cn_c[hole] < 8)
        if full_c[hole].mean() > 10 and not bgish.mean() > 0.6:
            core |= hole | (cc & dilate(hole, 4))

    # 4) цвет меха/ткани у края изнутри
    inner = erode(core, 3)
    ring = inner & ~erode(inner, 10)
    F = push_pull(C, ring)

    # 5) мягкая альфа по краю
    FB = F - Bl
    a_full = (D * FB).sum(-1) / np.maximum((FB * FB).sum(-1), 1e-6)
    FBc = chroma(FB)
    a_chr = (chroma(D) * FBc).sum(-1) / np.maximum((FBc * FBc).sum(-1), 1e-6)
    nchr = np.linalg.norm(FBc, axis=-1)
    a_mix = np.where(nchr >= 20, np.minimum(a_full, a_chr + 0.06), a_full)
    a_proj = np.where(floor_band, smoothstep(0.12, 0.6, a_chr), a_mix)
    cond = np.where(floor_band, nchr, np.linalg.norm(FB, axis=-1))
    band_out = dilate(core, 4) & ~(floor_band & ~dilate(core, 2))
    a_cl = np.where(inner, 1.0, np.where(band_out, np.clip(a_proj, 0, 1), 0.0))
    a_soft = cv2.GaussianBlur(a_cl, (0, 0), 2.0)
    rel = np.where(floor_band, smoothstep(14, 28, cond), smoothstep(22, 45, cond))
    a = rel * a_cl + (1 - rel) * a_soft
    a = np.where(erode(core, 6), 1.0, np.where(dilate(core, 5) & ~(floor_band & ~dilate(core, 3)), a, 0.0))
    # пиксели, неотличимые от фона (в пределах шума фона), — прозрачные:
    # иначе размытая альфа у бледного меха даёт светлую кайму на тёмном
    # (фон здесь — местный: продолжение фона из-за 8 px от маски, так точнее
    # у виньетки сверху)
    near_bg = ~(dilate(core, 8) | seam)
    Bn = Bc + push_pull(C - Bc, near_bg)
    Dn = C - Bn
    fullr = gblur(np.linalg.norm(Dn, axis=-1), 0.8)
    cnr = gblur(np.linalg.norm(chroma(Dn), axis=-1), 0.8)
    a = np.where((fullr < 5) & (cnr < 3) & ~erode(core, 2), 0.0, a)
    a = np.clip(a, 0, 1)
    a[a < 0.03] = 0
    a[a > 0.97] = 1
    # низ у пола — по срезу линии касания: выше среза мишка целиком, ниже — тень
    solid = np.zeros((h, w), bool)
    frac_px = {}
    for x, (y, frac) in cut.items():
        if not core[y, x]:
            continue
        rim = slice(max(0, y - 5), y + 1)
        solid[rim, x] = core[rim, x]
        a[y + 1:, x] = 0
        a[y + 1, x] = frac
        frac_px[(y + 1, x)] = y
    a = np.where(solid, 1.0, a)
    keep = largest_filled(a > 0.02, lambda hole: bool((hole & floor_band).any()))
    a = a * keep

    # 6) очистка цвета края от фона
    Fdec = Bl + D / np.maximum(a, 1e-3)[..., None]
    Fdec = np.clip(Fdec, 0, 255)
    t = smoothstep(0.12, 0.45, a)[..., None]
    wc = rel[..., None]
    col = wc * (t * Fdec + (1 - t) * F) + (1 - wc) * C
    col = np.where((inner | solid)[..., None], C, col)
    for (yy, x), ysrc in frac_px.items():
        col[yy, x] = C[ysrc, x]
    col = np.clip(col, 0, 255)

    # 7) контактная тень (отдельно): насколько пол темнее чистого фона
    lumC = C.mean(-1)
    lumB = Bc.mean(-1)
    sh = np.clip(1 - lumC / np.maximum(lumB, 1), 0, 1)
    sh[sh < 0.012] = 0
    known = shadow_zone & ~dilate(core, 3)
    sh = np.where(known, sh, 0)
    sh_f = push_pull(sh, known)
    sh = np.where(known, sh, np.where(shadow_zone, sh_f, 0))
    sh = cv2.GaussianBlur(sh, (0, 0), 1.0)
    sh[seam] = 0

    dbg["tex"] = tex
    return {"alpha": a, "color": col, "core": core, "shadow": sh, "B": Bl, "ybot": ybot, "dbg": dbg,
            "n_contact_cols": len(cut)}


# ---------------------------------------------------------------- проверки

def fringe_score(alpha, col):
    """Светлая кайма: доля пикселей края (0.05 < a < 0.95), которые светлее
    соседнего сплошного меха/ткани больше чем на 6 % яркости."""
    band = (alpha > 0.05) & (alpha < 0.95)
    inner = alpha > 0.99
    lum = col.mean(-1)
    Fl = normconv(lum[..., None], inner, (3, 8, 20))[..., 0]
    if band.sum() == 0:
        return 0.0
    return float(((lum - Fl)[band] > 0.06 * 255).mean())


def to_rgba(col, a):
    rgba = np.dstack([np.clip(col, 0, 255), np.clip(a, 0, 1) * 255]).round().astype(np.uint8)
    rgba[rgba[..., 3] == 0, :3] = 0
    return Image.fromarray(rgba, "RGBA")


def bbox(a, thr=0.02):
    ys, xs = np.nonzero(a > thr)
    return [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]


def make_sheet(out_dir, entries):
    """Лист-контроль: все вырезки на тёмной подложке, подписи по-русски;
    нижний ряд — края на ярко-зелёном и крупно ярлыки."""
    font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
    font = ImageFont.truetype(font_path, 22)
    mid = ImageFont.truetype(font_path, 18)
    small = ImageFont.truetype(font_path, 15)
    X0, Y0, X1, Y1 = 60, 80, 1207, 1290
    sc = 0.4
    tw, th = int((X1 - X0) * sc), int((Y1 - Y0) * sc)
    cap = 64
    dark = (30, 30, 32, 255)
    green = (0, 255, 0, 255)
    tiles = []
    for e in entries:
        im = Image.open(os.path.join(out_dir, e["file"])).crop((X0, Y0, X1, Y1))
        bg = Image.new("RGBA", im.size, dark)
        bg.alpha_composite(im)
        t = bg.resize((tw, th), Image.LANCZOS)
        d = ImageDraw.Draw(t)
        fy = int((FLOOR_Y - Y0) * sc)
        d.line([(0, fy), (tw, fy)], fill=(90, 90, 96, 255), width=1)
        tiles.append((t, f"{e['file'][:2]}  {e['name']}", f"ряд {e['cell']['row']}, ячейка {e['cell']['col']}"))
    extra = []
    for e in entries:
        if e["file"][:2] not in ("01", "04", "05", "07"):
            continue
        im = Image.open(os.path.join(out_dir, e["file"])).crop((X0, Y0, X1, Y1))
        bg = Image.new("RGBA", im.size, green)
        bg.alpha_composite(im)
        extra.append((bg.resize((tw, th), Image.LANCZOS), f"{e['file'][:2]}  на зелёном", "проверка каймы"))
    # крупно: ярлыки (до и после) и край меха у пола
    zooms = []
    for e in entries:
        lb = e.get("label_fix")
        if not lb:
            continue
        x0, y0, x1, y1 = lb["bbox"]
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        half = 70
        box = (cx - half, cy - half, cx + half, cy + half)
        im = Image.open(os.path.join(out_dir, e["file"])).crop(box)
        bg = Image.new("RGBA", im.size, dark)
        bg.alpha_composite(im)
        before = Image.open(os.path.join(out_dir, "_label_before_" + e["file"][:2] + ".png")).convert("RGBA")
        s = tw // 2 - 6
        pair = Image.new("RGBA", (tw, s + 4), (18, 18, 20, 255))
        pair.paste(before.resize((s, s), Image.LANCZOS), (2, 2))
        pair.paste(bg.resize((s, s), Image.LANCZOS), (tw // 2 + 4, 2))
        zooms.append((pair, f"{e['file'][:2]}  ярлык: было → стало", "крупно ×" + f"{s / (2 * half):.1f}"))
    rows = [tiles[i:i + 4] for i in range(0, len(tiles), 4)]
    rows += [extra[i:i + 4] for i in range(0, len(extra), 4)]
    rows += [zooms[i:i + 4] for i in range(0, len(zooms), 4)]
    pad = 12
    W = 4 * tw + 5 * pad
    H = 70 + sum(max(t.height for t, _, _ in row) + cap + pad for row in rows) + pad
    sheet = Image.new("RGB", (W, H), (18, 18, 20))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 18), f"Лист D — малыш: вырезки мишки (тёмная подложка, линия — пол y={FLOOR_Y})",
           font=font, fill=(235, 235, 235))
    y = 70
    for row in rows:
        x = pad
        rh = max(t.height for t, _, _ in row)
        for t, a, b in row:
            sheet.paste(t.convert("RGB"), (x, y))
            d.text((x + 4, y + rh + 8), a, font=mid, fill=(240, 240, 240))
            d.text((x + 4, y + rh + 34), b, font=small, fill=(160, 160, 165))
            x += tw + pad
        y += rh + cap + pad
    sheet.save(os.path.join(out_dir, "_sheet.jpg"), quality=90)


# ---------------------------------------------------------------- main

def main():
    sheet_path, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    sheet = np.asarray(Image.open(sheet_path).convert("RGB")).astype(np.float64)
    sheet_name = os.path.basename(sheet_path)
    only = sys.argv[3].split(",") if len(sys.argv) > 3 else None
    entries = []
    for r, c, fname, ru, what, lbl, low_zone, soles in POSES:
        if only and fname[:2] not in only:
            continue
        x0, y0 = c * CELL_W, r * CELL_H
        C = sheet[y0:y0 + CELL_H, x0:x0 + CELL_W].copy()
        fixed = []
        label_fix = None
        region = None
        if lbl:
            region = label_region(C.shape, lbl["poly"])
            ys, xs = np.nonzero(region)
            lb = [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]
            cx, cy = (lb[0] + lb[2]) // 2, (lb[1] + lb[3]) // 2
            Image.fromarray(np.clip(C[cy - 70:cy + 70, cx - 70:cx + 70], 0, 255).astype(np.uint8)).save(
                os.path.join(out_dir, "_label_before_" + fname[:2] + ".png"))
            n_text = 0
            if lbl.get("letters", True):
                C, n_text = remove_letters(C, region, lbl["edge"])
                fixed.append(f"буквы на ярлыке убраны: {n_text} px залиты цветом самого ярлыка с "
                             f"фактурой ткани; край ярлыка ({lbl['edge']} px) и кромка не тронуты")
            C, own_ab = recolor_label(C, region)
            label_fix = {"bbox": lb, "poly": [list(p) for p in lbl["poly"]], "view": lbl["view"],
                         "letters_px": n_text, "own_ab": own_ab}
            fixed.append("лицо ярлыка подведено к кремовому цвету ярлыка на фото (цветность Lab "
                         f"a/b {own_ab[0]}/{own_ab[1]} → {PHOTO_LABEL_AB[0]}/{PHOTO_LABEL_AB[1]}; "
                         "свет и тени свои)")
        res = cut_cell(C, low_zone, None if region is None else erode(region, 1), CONTACT_REACH[fname[:2]])
        a = res["alpha"]
        if region is not None:
            a = np.maximum(a, erode(region, 1).astype(np.float64))
        to_rgba(res["color"], a).save(os.path.join(out_dir, fname + ".png"), optimize=True)
        sh = res["shadow"]
        shadow_img = np.zeros((CELL_H, CELL_W, 4), np.uint8)
        shadow_img[..., 3] = np.clip(sh * 255, 0, 255).round().astype(np.uint8)
        Image.fromarray(shadow_img, "RGBA").save(os.path.join(out_dir, fname + "_shadow.png"), optimize=True)
        bb = bbox(a)
        edge = {"left": bb[0] <= 3, "top": bb[1] <= 4, "right": bb[2] >= CELL_W - 3, "bottom": bb[3] >= CELL_H - 3}
        fr = fringe_score(a, res["color"])
        entry = {
            "name": ru,
            "pose": what,
            "file": fname + ".png",
            "shadow_file": fname + "_shadow.png",
            "source": sheet_name,
            "cell": {"row": r + 1, "col": c + 1, "origin_px": [x0, y0]},
            "bbox": bb,
            "floor_y": FLOOR_Y,
            "lowest_y": int(np.nonzero((a > 0.5).any(1))[0].max()),
            "touches_cell_edge": [k for k, v in edge.items() if v],
            "fixed": ["фон вырезан, край меха и ткани с мягкой альфой, цвет края очищен от фона",
                      "контактная тень у пола вынесена в *_shadow.png (чёрный с альфой)"] + fixed,
            "label": LABEL_NOTE[fname[:2]],
            "soles": "подошвы — по умолчанию (тот же мех, как нарисовала модель), ждут фото Ирины"
            if soles else None,
            "checks": {"fringe_share": round(fr, 4)},
            "notes": NOTES.get(fname[:2], []),
        }
        if label_fix:
            entry["label_fix"] = label_fix
        entries.append(entry)
        print(fname, "bbox", bb, "низ", entry["lowest_y"], "край", entry["touches_cell_edge"],
              "кайма", round(fr, 4), "срез у пола, колонок", res["n_contact_cols"],
              "ярлык", label_fix, flush=True)
    if only:
        return entries
    index = {
        "sheet": "D — малыш: сидит, лежит, ползёт",
        "source": sheet_name,
        "source_note": "сгенерированный лист ElevenLabs (Gemini 3 Pro), generation_id hcCVBsHlX0fRizj3Fl60, "
                       "заказчик выбрал вариант №4 (docs/refpack-boy.md)",
        "source_size": [int(sheet.shape[1]), int(sheet.shape[0])],
        "cell_size": [CELL_W, CELL_H],
        "canvas": "1267×1344 в координатах ячейки (начало ячейки — origin_px на листе): пол и масштаб "
                  "общие для всех поз и для листов A/B/H",
        "floor_y_sheet": FLOOR_Y,
        "shadow": "*_shadow.png — контактная тень у пола отдельно (чёрный с альфой), в мишку не входит",
        "soles": "подошвы — по умолчанию (тот же мех, как нарисовала модель), ждут фото Ирины",
        "label_rule": "ярлык как на фото: кремовый сложенный ярлычок с тонкой коричневой кромкой, без "
                      "надписи; цвет лица ярлыка подведён к фото (Lab a/b 2,5/10)",
        "tool": "tool/refs/cut_d.py (без генераций: numpy, OpenCV, Pillow)",
        "limits": LIMITS,
        "poses": entries,
        "skipped": [
            {"cell": {"row": 1, "col": 1}, "reason": "ячейка 1 — само фото без изменений, не поза листа "
                                                       "(оно уже есть: docs/reference/bear-source.jpg)"},
            {"cell": {"row": 2, "col": 1}, "reason": "то же фото"},
        ],
    }
    with open(os.path.join(out_dir, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2)
    make_sheet(out_dir, entries)
    for e in entries:
        p = os.path.join(out_dir, "_label_before_" + e["file"][:2] + ".png")
        if os.path.exists(p):
            os.remove(p)
    return entries


if __name__ == "__main__":
    main()
