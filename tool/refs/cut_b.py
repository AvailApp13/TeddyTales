"""Лист B (лапки спереди): вырезка мишки из фона без генераций.

Запуск (лист — сгенерированный файл, поэтому Python с -I):
    python3 -I tool/refs/cut_b.py <лист B2_*.png> <папка вывода>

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
- мячик и бутылочка — отдельной маской *_prop.png.
"""

import json
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

CELL_W, CELL_H = 1267, 1344
FLOOR_Y = 1198  # пол внутри ряда (из листа)

POSES = [
    # (ряд, столбец, файл, имя по-русски, что за поза, предмет)
    (0, 1, "01_paw_on_tummy", "Лапка на животике",
     "правая лапка мишки (слева в кадре) лежит спереди на животике", None),
    (0, 2, "02_paw_scratch_hood", "Лапка у капюшона — «чешется»",
     "правая лапка мишки (слева в кадре) поднята к краю капюшона у щеки", None),
    (0, 3, "03_paw_at_mouth", "Лапка у рта",
     "левая лапка мишки (справа в кадре) у рта", None),
    (0, 4, "04_rub_eye", "Трёт глазик",
     "правая лапка мишки (слева в кадре) трёт правый глазик", None),
    (1, 1, "05_paws_together", "Лапки вместе",
     "обе лапки сложены вместе спереди на животике", None),
    (1, 2, "06_hold_ball", "Держит мячик",
     "обе лапки держат мячик перед животиком", "ball"),
    (1, 3, "07_elbow_45", "Локоть ~45°",
     "правая рука мишки (слева в кадре) согнута в локте и отведена в сторону", None),
    (1, 4, "08_bottle_at_mouth", "Бутылочка у рта",
     "обе лапки держат бутылочку у рта", "bottle"),
]

# замечено при проверке, не правили (правка — только по решению заказчика)
NOTES = {
    "02_paw_scratch_hood": ["на манжете поднятого рукава — белая ворсинка (дорисовала модель), не правили"],
    "04_rub_eye": ["на манжете поднятого рукава — белая ворсинка (дорисовала модель), не правили"],
}

PROP_SEED = {"ball": (625, 810), "bottle": (575, 740)}
PROP_RU = {"ball": "мячик", "bottle": "бутылочка"}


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


# ---------------------------------------------------------------- вырезка

def cut_cell(C, prop=None):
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
        core = np.where(floor_band, cn > 20,
                        np.where(leg_zone, ((full > 22) & (cn >= 9)) | (cn > 14),
                                 (full > 22) | (cn > 14)))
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

    out = {"alpha": a, "color": col, "core": core, "shadow": sh, "B": Bl, "ybot": ybot}

    # 8) предмет (мячик / бутылочка)
    if prop:
        mx = C.max(-1)
        mn = C.min(-1)
        sat = (mx - mn) / np.maximum(mx, 1)
        br = C[..., 2] - C[..., 0]
        # предмет — холодный серый: синий чуть выше красного; лапки тёплые
        # (B − R < −20), кофта насыщенно-голубая (B − R > 40)
        gray = (sat < 0.12) & (br > 1) & (br < 32) & (mx > 120) & core
        gray = cv2.morphologyEx(gray.astype(np.uint8), cv2.MORPH_OPEN, disk(2)) > 0
        n, lab = cv2.connectedComponents(gray.astype(np.uint8), 8)
        sx, sy = PROP_SEED[prop]
        li = lab[sy, sx]
        if li == 0:
            raise SystemExit(f"{prop}: затравка не в предмете")
        comp = lab == li
        # затенённые края предмета (у лапок, у рта) по цвету не проходят —
        # уточняем границу GrabCut: ядро предмета — точно он, тёплые лапки и
        # мордочка, насыщенная кофта и всё вне мишки — точно не он
        gc = np.full((h, w), cv2.GC_PR_BGD, np.uint8)
        gc[dilate(comp, 18)] = cv2.GC_PR_FGD
        gc[erode(comp, 4)] = cv2.GC_FGD
        warm = (C[..., 0] - C[..., 2]) > 22
        surebg = ~core | ((warm | (br > 45)) & ~dilate(comp, 3))
        gc[surebg & (gc != cv2.GC_FGD)] = cv2.GC_BGD
        ys, xs = np.nonzero(dilate(comp, 40))
        y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        sub = np.ascontiguousarray(gc[y0:y1, x0:x1])
        img = np.ascontiguousarray(np.clip(C[y0:y1, x0:x1], 0, 255).astype(np.uint8)[..., ::-1])
        cv2.grabCut(img, sub, None, np.zeros((1, 65)), np.zeros((1, 65)), 8, cv2.GC_INIT_WITH_MASK)
        pm = np.zeros((h, w), bool)
        pm[y0:y1, x0:x1] = (sub == cv2.GC_FGD) | (sub == cv2.GC_PR_FGD)
        pm = largest_filled(pm)
        if prop == "ball":
            # мячик круглый — выпуклая оболочка
            cnts, _ = cv2.findContours(pm.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
            hull = cv2.convexHull(max(cnts, key=cv2.contourArea))
            pm = np.zeros((h, w), np.uint8)
            cv2.fillPoly(pm, [hull], 1)
            pm = pm > 0
        else:
            # у бутылочки есть «плечики» под соской — только сгладить край
            pm = cv2.morphologyEx(pm.astype(np.uint8), cv2.MORPH_OPEN, disk(3)) > 0
            pm = cv2.morphologyEx(pm.astype(np.uint8), cv2.MORPH_CLOSE, disk(3)) > 0
        pm &= core
        # край предмета чёткий (пластик перед мехом): сглаженная маска,
        # цвет у самого края — цвет предмета изнутри, без примеси лапок
        ap = cv2.GaussianBlur(pm.astype(np.float64), (0, 0), 0.7) * a
        ap[ap < 0.03] = 0
        pin = erode(pm, 2)
        P = push_pull(C, pin & ~erode(pin, 6))
        pcol = np.clip(np.where(pin[..., None], C, P), 0, 255)
        out["prop_alpha"] = ap
        out["prop_color"] = pcol
    return out


def to_rgba(col, a):
    rgba = np.dstack([np.clip(col, 0, 255), np.clip(a, 0, 1) * 255]).round().astype(np.uint8)
    rgba[a <= 0, :3] = 0
    return Image.fromarray(rgba, "RGBA")


def bbox(a, thr=0.02):
    ys, xs = np.nonzero(a > thr)
    return [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]


def make_sheet(out_dir, entries):
    """Лист-контроль: все вырезки на тёмной подложке, подписи по-русски."""
    font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
    font = ImageFont.truetype(font_path, 22)
    mid = ImageFont.truetype(font_path, 18)
    small = ImageFont.truetype(font_path, 16)
    X0, Y0, X1, Y1 = 280, 110, 1000, 1230
    sc = 0.5
    tw, th = int((X1 - X0) * sc), int((Y1 - Y0) * sc)
    cap = 64
    dark = (30, 30, 32, 255)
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
    # нижний ряд: предметы отдельно и проверка края на зелёном
    extra = []
    for e in entries:
        if "prop_file" in e:
            im = Image.open(os.path.join(out_dir, e["prop_file"])).crop((X0, Y0, X1, Y1))
            bg = Image.new("RGBA", im.size, dark)
            bg.alpha_composite(im)
            extra.append((bg.resize((tw, th), Image.LANCZOS), f"{e['file'][:2]}  {e['prop'].split(' —')[0]}",
                          "маска предмета (*_prop.png)"))
    for e in entries[:2]:
        im = Image.open(os.path.join(out_dir, e["file"])).crop((X0, Y0, X1, Y1))
        bg = Image.new("RGBA", im.size, (0, 255, 0, 255))
        bg.alpha_composite(im)
        extra.append((bg.resize((tw, th), Image.LANCZOS), f"{e['file'][:2]}  на зелёном", "проверка каймы"))
    rows = [tiles[i:i + 4] for i in range(0, len(tiles), 4)] + [extra[i:i + 4] for i in range(0, len(extra), 4)]
    pad = 12
    W = 4 * tw + 5 * pad
    H = 70 + len(rows) * (th + cap + pad) + pad
    sheet = Image.new("RGB", (W, H), (18, 18, 20))
    d = ImageDraw.Draw(sheet)
    d.text((pad, 18), "Лист B — лапки спереди: вырезки мишки (тёмная подложка, линия — пол y=1198)",
           font=font, fill=(235, 235, 235))
    y = 70
    for row in rows:
        x = pad
        for t, a, b in row:
            sheet.paste(t.convert("RGB"), (x, y))
            d.text((x + 4, y + th + 8), a, font=mid, fill=(240, 240, 240))
            d.text((x + 4, y + th + 34), b, font=small, fill=(160, 160, 165))
            x += tw + pad
        y += th + cap + pad
    sheet.save(os.path.join(out_dir, "_sheet.jpg"), quality=90)


def main():
    sheet_path, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    sheet = np.asarray(Image.open(sheet_path).convert("RGB")).astype(np.float64)
    sheet_name = os.path.basename(sheet_path)
    index = {
        "sheet": "B — лапки спереди",
        "source": sheet_name,
        "source_size": [sheet.shape[1], sheet.shape[0]],
        "cell_size": [CELL_W, CELL_H],
        "canvas": "1267×1344 в координатах ячейки: пол и масштаб общие для всех поз",
        "floor_y_sheet": FLOOR_Y,
        "label": "ярлык на левой ноге мишки (справа в кадре) виден с ребра, как на фото: "
                 "кремовый сложенный ярлычок с тонкой коричневой кромкой, букв на листе B нет — "
                 "ярлык не правили",
        "limits": [
            "в складке между капюшоном и ушком (02, 03 и др.) тень цвета фона — ушла в фон, "
            "выемка в несколько пикселей",
            "низ стоп — срез по линии касания пола: затенённый низ стопы в мишке, сама тёмная "
            "линия касания — в *_shadow.png; на стыке со светлыми краями стоп возможны "
            "ступеньки в 2–4 px",
            "голубая кофта на свету почти цвета фона — там край мягче (размыт), чем у меха",
        ],
        "poses": [],
        "skipped": [
            {"cell": {"row": 1, "col": 1}, "reason": "ячейка 1 — само фото без изменений, не поза листа"},
            {"cell": {"row": 2, "col": 1}, "reason": "ячейка 1 — само фото без изменений, не поза листа"},
        ],
    }
    only = sys.argv[3].split(",") if len(sys.argv) > 3 else None
    for r, c, fname, ru, what, prop in POSES:
        if only and fname[:2] not in only:
            continue
        x0, y0 = c * CELL_W, r * CELL_H
        C = sheet[y0:y0 + CELL_H, x0:x0 + CELL_W]
        res = cut_cell(C, prop)
        to_rgba(res["color"], res["alpha"]).save(os.path.join(out_dir, fname + ".png"), optimize=True)
        sh = res["shadow"]
        shadow_img = np.zeros((CELL_H, CELL_W, 4), np.uint8)
        shadow_img[..., 3] = np.clip(sh * 255, 0, 255).round().astype(np.uint8)
        Image.fromarray(shadow_img, "RGBA").save(os.path.join(out_dir, fname + "_shadow.png"), optimize=True)
        entry = {
            "name": ru,
            "pose": what,
            "file": fname + ".png",
            "shadow_file": fname + "_shadow.png",
            "source": sheet_name,
            "cell": {"row": r + 1, "col": c + 1, "origin_px": [x0, y0]},
            "bbox": bbox(res["alpha"]),
            "floor_y": FLOOR_Y,
            "feet_bottom_y": int(np.nonzero((res["alpha"] > 0.5).any(1))[0].max()),
            "fixed": ["фон вырезан, край меха с мягкой альфой, цвет края очищен от фона",
                      "контактная тень под ногами вынесена в *_shadow.png (чёрный с альфой)"],
            "label": "с ребра, справа в кадре (левая нога мишки), как на фото; букв нет — не правили",
            "notes": NOTES.get(fname, []),
        }
        if prop:
            to_rgba(res["prop_color"], res["prop_alpha"]).save(
                os.path.join(out_dir, f"{fname}_prop.png"), optimize=True)
            entry["prop_file"] = f"{fname}_prop.png"
            entry["prop"] = PROP_RU[prop] + " — заглушка, вырезан вместе с лапками; "\
                "отдельно — маска самого предмета (заменят картинкой)"
            entry["prop_bbox"] = bbox(res["prop_alpha"])
        index["poses"].append(entry)
        print(fname, entry["bbox"], "низ ног", entry["feet_bottom_y"], flush=True)
    if only:
        return
    with open(os.path.join(out_dir, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2)
    make_sheet(out_dir, index["poses"])


if __name__ == "__main__":
    main()
