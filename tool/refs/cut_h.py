"""Лист H (голова): вырезка мишки и головы из фона без генераций.

Запуск (лист — сгенерированный файл, поэтому Python с -I):
    python3 -I tool/refs/cut_h.py <лист H1_*.png> <папка вывода> [<папка проверки> [01,02…]]
В папку проверки ложится collar_check.jpg — линия воротника поверх исходника.

Что делает для каждой из 8 поз (ячейки 2–5 обоих рядов):
- фон ячейки — гладкий градиент: по строкам квадратика по x (по пикселям
  фона), сглаженная по y, плюс местный остаток (тень у ног) заливкой
  push-pull — так фон известен и под мишкой;
- твёрдая маска — отличие от фона (у пола — только по цветности, чтобы
  тень не вошла), самая большая область, дыры залиты;
- мягкая альфа по краю — проекция (C − B) на (F − B), где B — фон,
  F — цвет меха/ткани изнутри; у пола — только цветность (тень серая);
- цвет края очищается от фона: F = B + (C − B) / α — без светлой каймы;
- тень под ногами — отдельным файлом *_shadow.png (чёрный с альфой);
- голова с капюшоном и ушами — отдельно *_head.png: та же вырезка выше
  линии воротника (линия размечена по каждой позе вручную, см. COLLAR),
  край по линии смягчён на ~1,5 px;
- освещённый бок капюшона и бледный мех стоп ловим по «голубизне» и
  теплоте (лист H, поза 02); тень на полу под стопой 02 — ручная чистка
  (CLEAN).
Основа вырезки — та же, что в cut_b.py (скопирована, общий код не делали).
"""

import json
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.interpolate import PchipInterpolator

CELL_W, CELL_H = 1267, 1344
FLOOR_Y = 1198  # пол внутри ряда (из листа)

POSES = [
    # (ряд, столбец, файл, имя по-русски, что за поза)
    (0, 1, "01_head_right", "Голова вправо",
     "голова повёрнута вправо по кадру (к левому плечу мишки), тело почти анфас"),
    (0, 2, "02_head_left", "Голова влево",
     "голова повёрнута влево по кадру (к правому плечу мишки), тело почти анфас"),
    (0, 3, "03_head_up", "Голова вверх",
     "голова запрокинута вверх, тело почти анфас"),
    (0, 4, "04_head_down", "Голова вниз",
     "голова опущена вниз, тело почти анфас"),
    (1, 1, "05_head_right_up", "Голова вправо-вверх",
     "голова повёрнута вправо по кадру и поднята, тело почти анфас"),
    (1, 2, "06_head_right_down", "Голова вправо-вниз",
     "голова повёрнута вправо по кадру и опущена, тело почти анфас"),
    (1, 3, "07_head_left_up", "Голова влево-вверх",
     "голова повёрнута влево по кадру и поднята, тело почти анфас"),
    (1, 4, "08_head_left_down", "Голова влево-вниз",
     "голова повёрнута влево по кадру и опущена, тело почти анфас"),
]

# замечено при проверке, не правили (правка — только по решению заказчика)
# замечено при проверке, не правили (правка — только по решению заказчика)
NOTES = {
    "04_head_down": ["ротика (шов «домиком» под носом) нет — модель его не нарисовала: под носом "
                     "гладкий мех до подбородка. Не дорисовывали: на фото рот есть, при наклоне "
                     "вниз он должен быть виден сжатым под носом"],
    "06_head_right_down": ["наклон вниз слабый: нос и рот ниже, чем на фото, всего на ~5–10 px; "
                           "по сути — поворот вправо с лёгким наклоном"],
    "08_head_left_down": ["наклон вниз слабый: нос и рот ниже, чем на фото, на ~10 px"],
    "02_head_left": ["на нижнем левом краю левой стопы (слева в кадре) — ступенька в ~6 px по "
                     "затенённому низу стопы"],
}

# ---------------------------------------------------------------- утилиты

def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def dilate(m, r):
    return cv2.dilate(m.astype(np.uint8), disk(r)) > 0


def erode(m, r):
    return cv2.erode(m.astype(np.uint8), disk(r)) > 0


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
    # снизу вверх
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
        # робастно: второй проход без выбросов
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
    # залить дыры: всё, что не достижимо от края по фону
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


def contact_cut(C, core, ybot):
    """Низ ног: срез по линии касания пола.

    Под каждой стопой — тёмная линия касания (тень на полу). По каждой
    колонке ищем самую тёмную точку у низа маски и поднимаемся, пока
    яркость не вернётся на четверть к меху: выше — стопа, ниже — тень.
    Возвращает маску и {x: (последняя целая строка, доля следующей)}.
    """
    h, w = core.shape
    L = cv2.blur(C.mean(-1), (3, 3))
    core = core.copy()
    top = max(0, ybot - 90)
    bnd = np.full(w, np.nan)  # граница: строки < b — стопа, строка floor(b) — доля
    for x in range(w):
        ys = np.nonzero(core[top:, x])[0]
        if len(ys) == 0:
            continue
        y_low = top + int(ys.max())
        if y_low < ybot - 45:
            continue  # колонка кончается выше пола (бок ноги, просвет)
        lo, hi = max(y_low - 16, 1), min(y_low + 3, h - 2)
        ym = lo + int(np.argmin(L[lo:hi + 1, x]))
        a0, a1 = max(ym - 24, 0), max(ym - 8, 1)
        fur = L[a0:a1, x][core[a0:a1, x]]
        if len(fur) < 6:
            continue
        lfur, lmin = float(np.median(fur)), float(L[ym, x])
        if lfur - lmin < 25:
            continue
        half = lfur - 0.75 * (lfur - lmin)  # затенённый низ стопы — мишка, сама линия — тень
        y = ym
        while y > ym - 20 and L[y, x] < half:
            y -= 1
        l0, l1 = L[y, x], L[y + 1, x]
        frac = float(np.clip((l0 - half) / max(l0 - l1, 1e-6), 0, 1))
        bnd[x] = y + 1 + frac
    # пропуски до 15 колонок между срезами — по соседям (иначе остаются «зубцы»)
    xs = np.nonzero(~np.isnan(bnd))[0]
    for i0, i1 in zip(xs[:-1], xs[1:]):
        if 1 < i1 - i0 <= 16:
            bnd[i0 + 1:i1] = np.interp(np.arange(i0 + 1, i1), [i0, i1], [bnd[i0], bnd[i1]])
    # сгладить линию среза вдоль x (по непрерывным участкам)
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
    # тонкие остатки линии касания по бокам стоп
    band = np.zeros_like(core)
    band[max(0, ybot - 40):] = True
    opened = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_OPEN, disk(3)) > 0
    core = np.where(band, opened, core)
    return largest_filled(core, lambda hole: bool((hole & band).any())), cut


def seal_pockets(core, keep_open, r=4):
    """Складки цвета фона (тень между капюшоном и ушком) с узким выходом
    наружу — залить: сначала закрыть узкие проходы, залить ставшие дырами
    карманы и добавить только их проходы."""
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


# Ручная чистка по позам: многоугольник (координаты ячейки), внутри — фон.
# 02 «влево»: левая стопа (слева в кадре) чуть приподнята, под ней на полу
# тёплая коричневатая тень — по цвету как затенённый мех, вошла в вырезку
# куском под стопой; верх многоугольника — низ меха стопы по профилям яркости.
CLEAN = {
    "02_head_left": [(586, 1176), (590, 1172), (594, 1167), (602, 1162), (610, 1159),
                     (616, 1156), (628, 1153), (646, 1152), (646, 1215), (586, 1215)],
}


def clean_mask(poly, shape, ss=4):
    h, w = shape
    big = np.zeros((h * ss, w * ss), np.uint8)
    cv2.fillPoly(big, [np.round(np.array(poly, np.float64) * ss).astype(np.int32)], 255,
                 lineType=cv2.LINE_AA)
    return cv2.resize(big.astype(np.float32) / 255, (w, h), interpolation=cv2.INTER_AREA)


# ---------------------------------------------------------------- вырезка

def cut_cell(C, clean=None):
    h, w, _ = C.shape
    seam = np.zeros((h, w), bool)
    seam[:4] = True  # светлый шов на стыке рядов
    seam[-2:] = True

    # 1) грубая маска: отличие от медианы краёв строки
    side = np.r_[0:200, w - 200:w]
    rowmed = np.median(C[:, side], 1)[:, None, :]
    d0 = C - rowmed
    rough = (np.abs(d0).max(-1) > 14) | (np.linalg.norm(chroma(d0), axis=-1) > 9)
    rough &= ~seam
    rough = largest_filled(cv2.morphologyEx(rough.astype(np.uint8), cv2.MORPH_OPEN, disk(2)) > 0)

    # 2) фон: строки (без мишки и без зоны тени), затем местный остаток
    def models(core):
        ys, xs = np.nonzero(core)
        x0, x1, ybot = xs.min(), xs.max(), ys.max()
        shadow_zone = np.zeros((h, w), bool)
        shadow_zone[max(0, ybot - 140):, max(0, x0 - 160):min(w, x1 + 160)] = True
        excl = dilate(core, 30) | seam | shadow_zone
        Bc = row_background(C, excl)
        bgpix = ~(dilate(core, 12) | seam)
        R = push_pull(C - Bc, bgpix)
        Bl = Bc + R * (~bgpix)[..., None] + (C - Bc) * bgpix[..., None]
        return Bc, Bl, shadow_zone, ybot

    Bc, Bl, shadow_zone, ybot = models(rough)

    # 3) твёрдая маска
    for _ in range(2):
        D = C - Bl
        # признаки слегка размыты: край маски без «зубцов» от шума
        cn = cv2.GaussianBlur(np.linalg.norm(chroma(D), axis=-1), (0, 0), 1.2)
        full = cv2.GaussianBlur(np.linalg.norm(D, axis=-1), (0, 0), 1.2)
        floor_band = np.zeros((h, w), bool)
        floor_band[ybot - 70:] = True

        def keep_open(hole, D=D, floor_band=floor_band):
            # просвет между ногами / у пола и крупные дыры цвета фона — фон
            if (hole & floor_band).any():
                return True
            return hole.sum() > 150 and np.linalg.norm(D[hole], axis=-1).mean() < 12

        # серое и темнее фона (тень на полу, просвет между ногами) — не мишка;
        # глаза, мячик, бутылочка вернутся заливкой дыр
        # у ног серое (тень, просвет пола между ногами, где фон под мишкой
        # угадан неточно) — не мишка; выше — светлый кончик капюшона почти
        # серый, его берём по яркости
        leg_zone = np.zeros((h, w), bool)
        leg_zone[ybot - 220:] = True
        # лист H: освещённый бок капюшона светло-голубой и почти той же
        # яркости, что фон (02 «влево» — выгрызало край капюшона) — берём его
        # по «голубизне» (G+B)/2 − R выше фона; бледный мех у низа стоп
        # (02 — выемка на левой стопе) — по теплоте R − B, только светлый
        # (тёплая тень под мишкой темнее)
        blue_d = cv2.GaussianBlur(((C[..., 1] + C[..., 2]) / 2 - C[..., 0])
                                  - ((Bl[..., 1] + Bl[..., 2]) / 2 - Bl[..., 0]), (0, 0), 1.2)
        warm_d = cv2.GaussianBlur((C[..., 0] - C[..., 2]) - (Bl[..., 0] - Bl[..., 2]), (0, 0), 1.2)
        lumC = cv2.GaussianBlur(C.mean(-1), (0, 0), 1.2)
        core = np.where(floor_band, (cn > 20) | ((warm_d > 15) & (lumC > 212)),
                        np.where(leg_zone, ((full > 22) & (cn >= 9)) | (cn > 14) | (blue_d > 9),
                                 (full > 22) | (cn > 14) | (blue_d > 9)))
        core &= ~seam
        core = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_OPEN, disk(1)) > 0
        core = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_CLOSE, disk(2)) > 0
        core = largest_filled(core, keep_open)
        core = seal_pockets(core, keep_open)
        core, cut = contact_cut(C, core, ybot)
        Bc, Bl, shadow_zone, ybot = models(core)

    D = C - Bl
    cn = np.linalg.norm(chroma(D), axis=-1)
    floor_band = np.zeros((h, w), bool)
    floor_band[ybot - 70:] = True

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
    # тень на фоне сдвигает только яркость: по цветности её альфа ~0
    a_mix = np.where(nchr >= 20, np.minimum(a_full, a_chr + 0.06), a_full)
    # у пола мех у самого низа бледнеет от отсвета пола — по цветности он
    # «наполовину»; поднимаем: от 0,6 цветности меха — уже мех целиком
    a_proj = np.where(floor_band, smoothstep(0.12, 0.6, a_chr), a_mix)
    cond = np.where(floor_band, nchr, np.linalg.norm(FB, axis=-1))
    band_out = dilate(core, 4) & ~(floor_band & ~dilate(core, 2))
    a_cl = np.where(inner, 1.0, np.where(band_out, np.clip(a_proj, 0, 1), 0.0))
    # где ткань почти цвета фона (голубая кофта на свету), проекция шумит:
    # там край — сглаженная проекция, без зубцов
    a_soft = cv2.GaussianBlur(a_cl, (0, 0), 2.0)
    # надёжность контраста: у пола — по цветности (мех заметно теплее пола)
    rel = np.where(floor_band, smoothstep(14, 28, cond), smoothstep(22, 45, cond))
    wgt = rel
    a = wgt * a_cl + (1 - wgt) * a_soft
    a = np.where(erode(core, 6), 1.0, np.where(dilate(core, 5) & ~(floor_band & ~dilate(core, 3)), a, 0.0))
    a = np.clip(a, 0, 1)
    a[a < 0.03] = 0
    a[a > 0.97] = 1
    # низ стоп — по срезу линии касания: выше среза мех целиком, ниже — тень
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
    if clean is not None:
        cm = clean_mask(clean, (h, w))
        a = a * (1 - cm)
        core = core & (cm < 0.5)
    # отсечь пятна, не связанные с мишкой
    keep = largest_filled(a > 0.02, lambda hole: bool((hole & floor_band).any()))
    a = a * keep

    # 6) очистка цвета края от фона
    Fdec = Bl + D / np.maximum(a, 1e-3)[..., None]
    Fdec = np.clip(Fdec, 0, 255)
    # цвет края: очищенный от фона там, где контраст надёжный
    t = smoothstep(0.12, 0.45, a)[..., None]
    wc = rel[..., None]
    # где ткань почти цвета фона, примеси фона в пикселе нет — берём сам пиксель
    col = wc * (t * Fdec + (1 - t) * F) + (1 - wc) * C
    col = np.where((inner | solid)[..., None], C, col)
    for (yy, x), ysrc in frac_px.items():
        col[yy, x] = C[ysrc, x]
    col = np.clip(col, 0, 255)

    # 7) тень у ног (отдельно): насколько пол темнее чистого фона
    lumC = C.mean(-1)
    lumB = Bc.mean(-1)
    sh = np.clip(1 - lumC / np.maximum(lumB, 1), 0, 1)
    sh[sh < 0.012] = 0
    sh = np.where(shadow_zone & ~dilate(core, 3), sh, 0)
    # под мишкой тень не видна — продолжить гладко
    known = shadow_zone & ~dilate(core, 3)
    sh_f = push_pull(sh, known)
    sh = np.where(known, sh, np.where(shadow_zone, sh_f, 0))
    sh = cv2.GaussianBlur(sh, (0, 0), 1.0)

    return {"alpha": a, "color": col, "core": core, "shadow": sh, "B": Bl, "ybot": ybot}


def to_rgba(col, a):
    rgba = np.dstack([np.clip(col, 0, 255), np.clip(a, 0, 1) * 255]).round().astype(np.uint8)
    rgba[a <= 0, :3] = 0
    return Image.fromarray(rgba, "RGBA")


def bbox(a, thr=0.02):
    ys, xs = np.nonzero(a > thr)
    return [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]


# ---------------------------------------------------------------- голова

# Линия воротника по каждой позе (координаты ячейки), слева направо: нижний
# край кромки капюшона под подбородком (тёмная линия тени под отворотом, где
# капюшон лежит на кофте) и верх планки с пуговицей, где сходятся края
# капюшона. Концы линии находятся сами: вогнутый угол силуэта, где низ
# капюшона встречает плечо. Размечено по листу глазами (крупно, ×3).
COLLAR = {
    "01_head_right": [(500, 718), (550, 729), (600, 735), (640, 733), (680, 728),
                      (720, 725), (750, 724), (775, 718)],
    "02_head_left": [(480, 722), (520, 733), (550, 733), (585, 731), (627, 731),
                     (673, 727), (707, 722), (740, 716), (773, 706)],
    "03_head_up": [(480, 705), (507, 717), (530, 722), (560, 721), (590, 718), (620, 711),
                   (650, 709), (670, 711), (685, 714), (723, 706), (773, 697)],
    "04_head_down": [(452, 752), (500, 775), (560, 788), (600, 793), (630, 795), (660, 794),
                     (700, 788), (748, 775), (800, 757)],
    "05_head_right_up": [(503, 713), (540, 727), (563, 729), (600, 732), (623, 733),
                         (650, 729), (673, 724), (707, 716), (740, 708), (767, 701)],
    "06_head_right_down": [(503, 725), (563, 735), (600, 738), (630, 739), (657, 736),
                           (680, 734), (723, 727), (773, 713)],
    "07_head_left_up": [(500, 690), (530, 708), (560, 722), (585, 722), (600, 717),
                        (630, 722), (660, 728), (700, 731), (740, 728), (770, 712)],
    "08_head_left_down": [(460, 720), (500, 730), (530, 735), (558, 735), (600, 734),
                          (640, 733), (680, 730), (707, 725), (740, 714), (760, 702)],
}
# поиск концов линии: полоса строк, где низ капюшона встречает плечо
JUNCTION_Y = (600, 820)


def silhouette_corners(a, y_lo, y_hi):
    """Вогнутые углы силуэта слева и справа: низ капюшона → плечо.

    Левая граница силуэта по строкам x_l(y): вниз по капюшону она уходит
    внутрь, на плече резко наружу — угол там, где x_l наибольший; справа —
    где x_r наименьший.
    """
    m = a > 0.5
    best_l, best_r = None, None
    for y in range(y_lo, y_hi):
        xs = np.nonzero(m[y])[0]
        if len(xs) == 0:
            continue
        xl, xr = int(xs.min()), int(xs.max())
        if best_l is None or xl > best_l[0]:
            best_l = (xl, y)
        if best_r is None or xr < best_r[0]:
            best_r = (xr, y)
    return best_l, best_r


def head_mask(a, fname, ss=4):
    """Маска «выше воротника»: мягкий край ~1,5 px по линии, вне линии — 1."""
    h, w = a.shape
    jl, jr = silhouette_corners(a, *JUNCTION_Y)
    pts = [jl] + list(COLLAR[fname]) + [jr]
    xs = np.array([p[0] for p in pts], np.float64)
    ys = np.array([p[1] for p in pts], np.float64)
    assert np.all(np.diff(xs) > 0), f"{fname}: точки линии не по возрастанию x: {pts}"
    # PCHIP: гладко и без выбросов между точками
    xx = np.arange(xs[0], xs[-1] + 0.25, 0.5)
    curve = np.stack([xx, PchipInterpolator(xs, ys)(xx)], 1)
    poly = [(0, -2), (0, jl[1])] + [tuple(p) for p in curve] + [(w - 1, jr[1]), (w - 1, -2)]
    big = np.zeros((h * ss, w * ss), np.uint8)
    cv2.fillPoly(big, [np.round(np.array(poly) * ss).astype(np.int32)], 255, lineType=cv2.LINE_AA)
    m = cv2.resize(big.astype(np.float32) / 255, (w, h), interpolation=cv2.INTER_AREA)
    m = cv2.GaussianBlur(m, (0, 0), 0.6)
    return m, pts, curve


def chin_gap(C, a, ha):
    """Наименьший зазор (px) между низом меха мордочки и линией воротника."""
    warm = ((C[..., 0] - C[..., 2]) > 2) & (C[..., 0] > 120)
    warm = cv2.morphologyEx(warm.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    roi = np.zeros_like(warm)
    roi[400:830, 420:880] = 1
    n, lab, st, _ = cv2.connectedComponentsWithStats(warm * roi, 8)
    face = lab == 1 + int(np.argmax(st[1:, cv2.CC_STAT_AREA]))
    body = (a > 0.5) & (ha < 0.5)
    best = None
    for x in range(430, 870):
        fy = np.nonzero(face[:, x])[0]
        by = np.nonzero(body[600:, x])[0]
        if len(fy) and len(by):
            g = int(600 + by.min() - fy.max())
            best = g if best is None else min(best, g)
    return best


# ---------------------------------------------------------------- лист-контроль

def make_sheet(out_dir, entries):
    """Лист-контроль: целый мишка и голова отдельно на тёмной подложке, подписи
    по-русски; внизу — проверка каймы на ярко-зелёном и линия воротника."""
    font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
    font = ImageFont.truetype(font_path, 22)
    mid = ImageFont.truetype(font_path, 18)
    small = ImageFont.truetype(font_path, 15)
    X0, Y0, X1, Y1 = 280, 110, 1000, 1230
    sc = 0.42
    tw, th = int((X1 - X0) * sc), int((Y1 - Y0) * sc)
    HX0, HY0, HX1, HY1 = 330, 110, 970, 860
    hs = 0.627
    hw, hh = int((HX1 - HX0) * hs), int((HY1 - HY0) * hs)
    cap = 58
    dark = (30, 30, 32, 255)
    green = (0, 255, 0, 255)

    def tile(path, box, scale, bgc, line=None):
        im = Image.open(path).crop(box)
        bg = Image.new("RGBA", im.size, bgc)
        bg.alpha_composite(im)
        t = bg.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
        d = ImageDraw.Draw(t)
        if line == "floor":
            fy = int((FLOOR_Y - box[1]) * scale)
            d.line([(0, fy), (t.width, fy)], fill=(90, 90, 96, 255), width=1)
        return t

    pad = 12
    cols = 4
    blocks = []  # (заголовок, [(картинка, подпись1, подпись2)])
    blocks.append(("Целый мишка (тёмная подложка, линия — пол y=1198)",
                   [(tile(os.path.join(out_dir, e["файл"]), (X0, Y0, X1, Y1), sc, dark, "floor"),
                     f"{e['файл'][:2]}  {e['имя']}",
                     f"ряд {e['исходник']['ряд']}, ячейка {e['исходник']['столбец']}") for e in entries]))
    blocks.append(("Голова с капюшоном и ушами — по линии воротника (*_head.png)",
                   [(tile(os.path.join(out_dir, e["голова"]["файл"]), (HX0, HY0, HX1, HY1), hs, dark),
                     f"{e['файл'][:2]}  {e['имя']} — голова", "") for e in entries]))
    blocks.append(("Проверка каймы на ярко-зелёном",
                   [(tile(os.path.join(out_dir, e["файл"]), (X0, Y0, X1, Y1), sc, green, "floor"),
                     f"{e['файл'][:2]}  на зелёном", "") for e in entries]))
    W = cols * max(tw, hw) + (cols + 1) * pad
    H = 70
    for title, tiles in blocks:
        nrow = (len(tiles) + cols - 1) // cols
        H += 40 + nrow * (max(t[0].height for t in tiles) + cap + pad)
    sheet = Image.new("RGB", (W, H), (18, 18, 20))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 18), "Лист H — голова: вырезки мишки и головы (ячейки 2–5 обоих рядов)",
           font=font, fill=(235, 235, 235))
    y = 70
    cw = max(tw, hw)
    for title, tiles in blocks:
        d.text((pad, y + 8), title, font=mid, fill=(200, 200, 120))
        y += 40
        rowh = max(t[0].height for t in tiles)
        for i in range(0, len(tiles), cols):
            x = pad
            for t, l1, l2 in tiles[i:i + cols]:
                sheet.paste(t.convert("RGB"), (x + (cw - t.width) // 2, y))
                d.text((x + 4, y + rowh + 6), l1, font=mid, fill=(240, 240, 240))
                if l2:
                    d.text((x + 4, y + rowh + 30), l2, font=small, fill=(160, 160, 165))
                x += cw + pad
            y += rowh + cap + pad
    sheet.save(os.path.join(out_dir, "_sheet.jpg"), quality=90)


def collar_check(sheet_rgb, out_path, entries, cuts):
    """Проверка линии воротника по исходнику (не в выдаче — для глаз)."""
    tiles = []
    for e in entries:
        r, c = e["исходник"]["ряд"] - 1, e["исходник"]["столбец"] - 1
        cell = sheet_rgb[r * CELL_H:(r + 1) * CELL_H, c * CELL_W:(c + 1) * CELL_W]
        x0, y0, x1, y1 = 330, 520, 970, 880
        crop = np.ascontiguousarray(np.clip(cell[y0:y1, x0:x1], 0, 255).astype(np.uint8))
        curve = cuts[e["файл"]]
        pts = np.round((curve - [x0, y0])).astype(np.int32)
        cv2.polylines(crop, [pts], False, (255, 0, 255), 2, cv2.LINE_AA)
        im = Image.fromarray(crop)
        ImageDraw.Draw(im).text((6, 6), e["файл"][:2] + " " + e["имя"], fill=(0, 0, 0),
                                font=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 18))
        tiles.append(im)
    w, h = tiles[0].size
    o = Image.new("RGB", (2 * w, 4 * h))
    for i, t in enumerate(tiles):
        o.paste(t, ((i % 2) * w, (i // 2) * h))
    o.save(out_path, quality=88)


def main():
    sheet_path, out_dir = sys.argv[1], sys.argv[2]
    check_dir = sys.argv[3] if len(sys.argv) > 3 else None
    only = sys.argv[4].split(",") if len(sys.argv) > 4 else None
    os.makedirs(out_dir, exist_ok=True)
    sheet = np.asarray(Image.open(sheet_path).convert("RGB")).astype(np.float64)
    sheet_name = os.path.basename(sheet_path)
    index = {
        "лист": "H — голова",
        "исходник": f"{sheet_name} (ElevenLabs generation_id d3UnkWxK4m6UY8zBrxwE)",
        "размер_листа_px": [sheet.shape[1], sheet.shape[0]],
        "ячейка_px": [CELL_W, CELL_H],
        "про_координаты": "холст каждой позы = ячейка листа 1:1 (1267 x 1344): пол и масштаб общие "
                          "для всех поз и совпадают с фото (рост мишки 1052 px на фото 1334 x 2000)",
        "пол_по_сетке_y": FLOOR_Y,
        "bbox_формат": "[x_min, y_min, x_max, y_max) в координатах ячейки, альфа > 0,02",
        "направления": "вправо/влево — по кадру (как в листе A): «вправо» — мордочка к правому краю "
                       "кадра, то есть к левому плечу мишки",
        "ярлык": "на всех позах — на левой ноге мишки (справа в кадре), виден с ребра, как на фото: "
                 "кремовый сложенный ярлычок с тонкой коричневой кромкой; букв нет — не правили. "
                 "Светлый край ярлычка почти цвета фона — проверено по альфе: ярлык в вырезке "
                 "целиком, непрозрачный, край мягкий 2–3 px, как размытие самого листа",
        "голова": "*_head.png — та же вырезка выше линии воротника: голова, капюшон, уши. "
                  "Линия: низ кромки капюшона вокруг мордочки и верх планки, где сходятся края "
                  "капюшона; концы — вогнутый угол силуэта, где низ капюшона встречает плечо. "
                  "Край по линии мягкий (~1,5 px), снаружи — тот же край меха, что у целого мишки. "
                  "Под головой (кофта под подбородком) не дорисовано — там, где голова "
                  "закрывала кофту, у тела рисунка нет",
        "ограничения": [
            "в складке между капюшоном и ушком тень цвета фона — ушла в фон, выемка в несколько "
            "пикселей",
            "низ стоп — срез по линии касания пола: затенённый низ стопы в мишке, сама тёмная "
            "линия касания — в *_shadow.png; на стыке со светлыми краями стоп возможны ступеньки "
            "в 2–4 px",
            "голубая кофта на свету почти цвета фона — там край мягче (размыт), чем у меха",
            "линия воротника размечена вручную по листу (точность ~3–5 px); капюшон и кофта "
            "одного цвета, шов под капюшоном не виден",
        ],
        "тело": "тело во всех позах почти как на фото: силуэт ниже y=800 совпадает с фото на "
                "0,89–0,95 (IoU, см. «проверка» у каждой позы) — в поворотах тело слегка "
                "развёрнуто вслед за головой, лапки и складки кофты чуть иначе",
        "позы": [],
        "пропущено": [
            {"ячейка": {"ряд": 1, "столбец": 1}, "причина": "ячейка 1 — само фото без изменений, не поза листа"},
            {"ячейка": {"ряд": 2, "столбец": 1}, "причина": "ячейка 1 — само фото без изменений, не поза листа"},
        ],
    }
    # фото (ячейка 1 ряда 1) — для сравнения тела ниже воротника
    ref = cut_cell(sheet[0:CELL_H, 0:CELL_W])["alpha"] > 0.5
    cuts = {}
    for num, (r, c, fname, ru, what) in enumerate(POSES, 1):
        if only and fname[:2] not in only:
            continue
        x0, y0 = c * CELL_W, r * CELL_H
        C = sheet[y0:y0 + CELL_H, x0:x0 + CELL_W]
        res = cut_cell(C, CLEAN.get(fname))
        a, col = res["alpha"], res["color"]
        to_rgba(col, a).save(os.path.join(out_dir, fname + ".png"), optimize=True)
        sh = res["shadow"]
        shadow_img = np.zeros((CELL_H, CELL_W, 4), np.uint8)
        shadow_img[..., 3] = np.clip(sh * 255, 0, 255).round().astype(np.uint8)
        Image.fromarray(shadow_img, "RGBA").save(os.path.join(out_dir, fname + "_shadow.png"), optimize=True)
        hm, pts, curve = head_mask(a, fname)
        ha = a * hm
        ha[ha < 0.01] = 0
        to_rgba(col, ha).save(os.path.join(out_dir, fname + "_head.png"), optimize=True)
        cuts[fname + ".png"] = curve
        fixed = ["фон вырезан, край меха с мягкой альфой, цвет края очищен от фона",
                 "контактная тень под ногами вынесена в *_shadow.png (чёрный с альфой)"]
        if fname in CLEAN:
            fixed.append("убрана тёплая тень на полу под приподнятой левой стопой (слева в кадре): "
                         "по цвету как затенённый мех, входила в вырезку куском под стопой")
        entry = {
            "номер": num,
            "имя": ru,
            "поза": what,
            "файл": fname + ".png",
            "тень": fname + "_shadow.png",
            "исходник": {"лист": "H", "файл": sheet_name, "ряд": r + 1, "столбец": c + 1,
                         "x0_на_листе": x0, "y0_на_листе": y0},
            "bbox_мишки": bbox(a),
            "y_пола": FLOOR_Y,
            "низ_стоп_y": int(np.nonzero((a > 0.5).any(1))[0].max()),
            "голова": {
                "файл": fname + "_head.png",
                "bbox": bbox(ha),
                "линия_воротника": [[int(round(x)), int(round(y))] for x, y in pts],
                "линия_про": "точки слева направо; первая и последняя — углы силуэта капюшон/плечо",
            },
            "ярлык": "с ребра, справа в кадре (левая нога мишки), как на фото; букв нет",
            "проверка": {
                "мех_подбородка_выше_линии_воротника_px_мин": chin_gap(C, a, ha),
                "совпадение_тела_с_фото_ниже_y800_IoU": round(float(
                    ((a[800:] > 0.5) & ref[800:]).sum() / ((a[800:] > 0.5) | ref[800:]).sum()), 3),
            },
            "поправлено": fixed,
            "замечания": NOTES.get(fname, []),
        }
        index["позы"].append(entry)
        print(fname, entry["bbox_мишки"], "голова", entry["голова"]["bbox"],
              "низ ног", entry["низ_стоп_y"], "углы", pts[0], pts[-1], flush=True)
    if check_dir:
        os.makedirs(check_dir, exist_ok=True)
        collar_check(sheet, os.path.join(check_dir, "collar_check.jpg"), index["позы"], cuts)
    if only:
        return
    with open(os.path.join(out_dir, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2)
    make_sheet(out_dir, index["позы"])


if __name__ == "__main__":
    main()
