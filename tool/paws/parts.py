"""Локальные слои поднятых лапок обоих мишек (docs/paws/plan.md, п. 2.1,
2.5–2.8, таблица Р1) — без генерации, только наша ткань и наш мех.

    PYTHONHASHSEED=0 python3 tool/paws/geometry.py   # сначала геометрия
    PYTHONHASHSEED=0 python3 tool/paws/parts.py      # → assets_src/rive/paws/<bear>/

Все картинки — полный кадр слоёв 1333 × 2000 RGBA (как `bear_*.png`),
источник — те же пиксели, что в .riv 31e1897 (`common.load_sources`).

Что делается (сторона s = l / r, ось A, радиус шапки r_cap — geometry.json):

- **Рука** `sleeve_<left|right>.png` (слой `sleeve_<s>_img`): прежний рукав в
  области R = {|p − A| ≤ r_cap} ∪ {(p − A)·u ≥ 0} (u — рука покоя от оси к
  запястью): шапка-круг вокруг новой оси и вся рука за ней. Край R мягкий
  (1,5 px внутрь). Полоса реглана за шапкой (к вороту и под капюшоном)
  уходит в кофту. Круг шапки целиком лежит в непрозрачном рукаве (замер),
  дорисовка вращением своей ткани (`rotate_fill`) красит только недостающее
  (сейчас 0 px). Видимое из-под рукава в покое, что ушло из лапы или кофты
  (кайма лапы девочки по верху рукава, край прежней кофты за C_s), вшито в
  рукав под его же край — композит покоя прежний. У мальчика снята тень
  кромки капюшона: чистый = исходный / (1 − a).
- **Тень кромки** `hood_shade_<s>.png` (мальчик): чёрный с прозрачностью a(x)
  — гладкая карта затемнения под кромкой капюшона, только на видимом в
  покое рукаве (a = 0 над капюшоном, над видимой прежней кофтой и у края
  рукава). Сила запечённой тени меряется у обоих (`edge_shade_amplitude`,
  L* у кромки против хода света по рукаву); у девочки `head_shade_<s>`
  делается, только если она ≥ 4 L (замер — в parts.json).
- **Кофта** `shirt.png` (слой `shirt_img`): видимое — прежние пиксели; полоса
  реглана — пиксели рукава (наложенные на прежнюю кофту); плечо под
  капюшоном (головой) — до 72 ед. над кромкой, отражением вверх своей ткани
  (`underpaint`); бок до C_s и угла подола и зона под шапкой (r_cap + 2) —
  перенос своей ткани со сдвигом, подобранным взаимной корреляцией по
  полосе у шва (фаза рубчика непрерывна), свет — продолжение своего у шва,
  дальше — ровный свет ткани (как `crease.base`). У девочки прежняя
  дорисовка «по рукаву» (с ложной складкой у шва) под рукавом заменена.
- **Кофта без тени руки** `shirt_flat_<s>.png` — `crease.flatten` от новой
  кофты: зоны мальчика + бок до C_s; у девочки свои зоны и свой образец.
- **Лапа** `paw_<left|right>.png`: видимое — прежнее; под манжетой — ровный
  мех на 25 ед. вглубь (у мальчика вместо «шума», у девочки без Г-образной
  полосы под рукавом), край мягкий.
- **Маски**: `hood_flap_<s>_mask.png` (мальчик, вариант А) — зона Z_s на
  картинке `bear_hood`; `cuff_<s>_mask.png` — полоса манжеты на картинке
  рукава (подгибка + 20 ед. от края), под ней прячется мех лапы.
- `parts.json` — числа: что сколько пикселей, сдвиги переноса, фазы.

Для сборки PAWS (следующий шаг, риг):
- эти картинки кладутся вместо `bear_shirt/sleeve/paw*.png` и
  `bear_shirt_flat_*.png` проекта; `underpaint` и `crease` для них не
  запускать — всё уже внутри (иначе `underpaint` снова дорисует рукав под
  капюшоном от верха шапки);
- `cuff_<s>` и `hood_flap_<s>` — треугольники, ПЕРЕНЕСЁННЫЕ из сетки рукава
  / капюшона (убрать из родительской), а не копия: копия рисует
  полупрозрачный край дважды — в покое до 25–29 уровней разницы (отчёт,
  варианты `*_copied`); перенос — совпадение;
- в покое рука (новая область R) капюшона не касается: срез руки для
  варианта А пуст, отворот в покое руку не закрывает;
- тень кромки — чёрная картинка с альфой a на треугольниках капюшона,
  поверх руки; в покое (1 − a) · чистый = прежний пиксель;
- у мальчика внутренность вырезов прозрачна на 1,2–2,4 % (альфа 249–252):
  ткань, добавленная под рукав (бок, мех лапы), меняет композит покоя на
  ≤ 0,025 · |ткань − фон| (на сером ≤ 2,8 уровня, альфа +6) — это и есть
  «скрытое изменение» в отчёте; остальные точки — ≤ 1/255 (округление).
"""
import json
import math
import os
import sys

import cv2
import numpy as np
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C  # noqa: E402

HEAD_GROUP = ['hood', 'face', 'hood_back', 'hood_lining', 'bow', 'ear_l', 'ear_r']
HIDDEN_T = C.HIDDEN_T      # пиксель «скрыт», если сквозь слои над ним проходит < 2,5 %
SOFT_PX, BAND_PX = 1.5, 2.5   # мягкий край руки внутрь; насколько полоса кофты заходит под руку
SHOULDER_UP = 72.0         # плечо под капюшоном: на сколько ед. выше кромки
PAW_DEPTH, PAW_FADE = 26.5, 1.5   # мех под манжетой: глубина, ед.; затухание на конце, ед.
SEG = 24                   # высота отрезка шва для подбора сдвига, px
STRIP = 6                  # ширина полосы у шва для корреляции, px


def blur_norm(x, w, s):
    """Размытие с нормировкой по весам w (пустота не темнит край)."""
    if x.ndim == 3:
        return np.dstack([blur_norm(x[..., c], w, s) for c in range(x.shape[2])])
    num = ndimage.gaussian_filter(x * w, s)
    den = ndimage.gaussian_filter(w.astype(float), s)
    return num / np.maximum(den, 1e-6)


def extend_lf(rgb, known, s, k=4):
    """Гладкий свет `known` (размытие σ = s) на весь кадр: где известного
    рядом нет — inpaint в уменьшенном виде (как girl_layers.smooth_fill)."""
    w = known.astype(float)
    lf = blur_norm(rgb, w, s)
    den = ndimage.gaussian_filter(w, s)
    ok = den > 0.05
    h, wd = known.shape
    size = (wd // k + 1, h // k + 1)
    small = cv2.resize(np.where(ok[..., None], lf, 0).astype(np.float32), size, interpolation=cv2.INTER_AREA)
    oks = cv2.resize(ok.astype(np.float32), size, interpolation=cv2.INTER_AREA)
    small = small / np.maximum(oks, 1e-6)[..., None]
    hole = (oks < 0.5).astype(np.uint8)
    filled = cv2.inpaint(np.clip(small * 255, 0, 255).astype(np.uint8), hole, 8, cv2.INPAINT_TELEA)
    big = cv2.resize(filled, (wd, h), interpolation=cv2.INTER_CUBIC).astype(np.float64) / 255
    big = np.dstack([ndimage.gaussian_filter(big[..., c], 3) for c in range(3)])
    return np.where(ok[..., None], lf, big)


def polygon_mask(pts_art, close=()):
    m = np.zeros((C.H, C.W), np.uint8)
    xs, ys = C.to_px(*np.array(list(pts_art) + list(close)).T)
    cv2.fillPoly(m, [np.round(np.stack([xs, ys], 1) * 16).astype(np.int32)], 1, shift=4)
    return m.astype(bool)


def signed_dist(mask):
    """Знаковое расстояние до края маски, px (> 0 внутри)."""
    return ndimage.distance_transform_edt(mask) - ndimage.distance_transform_edt(~mask)


# --- рука ----------------------------------------------------------------------
def arm_field(G, s):
    """Знаковое расстояние (px) до края R = круг ∪ полуплоскость за осью."""
    wx, wy = C.grid()
    A = np.array(G['axis'][s], float)
    u = np.array(G['arm_dir'][s], float)
    r = G['r_cap'][s]
    sd = np.maximum(r - np.hypot(wx - A[0], wy - A[1]), (wx - A[0]) * u[0] + (wy - A[1]) * u[1])
    return sd / C.K


def rotate_fill(rgba, A, r, good):
    """Недостающее в круге шапки — своя ткань с того же радиуса, повёрнутая
    на ближайший угол, где ткань есть (как отражение в underpaint, только
    вращением вокруг оси). Возвращает (rgba, сколько px)."""
    wx, wy = C.grid()
    d = np.hypot(wx - A[0], wy - A[1])
    miss = (d <= r) & ~good
    if not miss.any():
        return rgba, 0
    out = rgba.copy()
    ang = np.arctan2(wy - A[1], wx - A[0])
    ys, xs = np.nonzero(miss)
    for y, x in zip(ys, xs):
        rho, phi = d[y, x], ang[y, x]
        for k in range(1, 181):
            for sg in (1, -1):
                a = phi + sg * math.radians(k)
                sx, sy = C.to_px(A[0] + rho * math.cos(a), A[1] + rho * math.sin(a))
                ix, iy = int(round(float(sx))), int(round(float(sy)))
                if good[iy, ix]:
                    out[y, x] = rgba[iy, ix]
                    break
            else:
                continue
            break
    return out, int(miss.sum())


# --- лапа ----------------------------------------------------------------------
def fur_tile(rgb, alpha, region, n=40):
    """Мелкая фактура меха с чистого квадрата лапы (самый глубокий квадрат
    внутри видимой лапы): образец минус размытие, бесшовная плитка
    (girl_layers.texture)."""
    dt = ndimage.distance_transform_edt(region)
    y, x = np.unravel_index(int(np.argmax(dt)), dt.shape)
    h = n // 2
    patch = rgb[y - h:y + h, x - h:x + h]
    hf = patch - np.dstack([ndimage.gaussian_filter(patch[..., c], 4) for c in range(3)])
    rolled = np.roll(hf, (h, h), (0, 1))
    t = np.sin(np.pi * (np.arange(n) + 0.5) / n)
    w = np.sqrt(np.outer(t, t))[..., None]
    tile = (w * hf + (1 - w) * rolled) / np.sqrt(w ** 2 + (1 - w) ** 2)
    return np.tile(tile, (C.H // n + 1, C.W // n + 1, 1))[:C.H, :C.W], (int(x), int(y))


def cuff_dist(G, s):
    """Расстояние (ед.) от ломаной края манжеты."""
    edge = np.array(G['cuff'][s]['edge'], float)
    e_px = np.stack(C.to_px(*edge.T), 1)
    emask = np.zeros((C.H, C.W), np.uint8)
    cv2.polylines(emask, [np.round(e_px * 16).astype(np.int32)], False, 1, 2, shift=4)
    return ndimage.distance_transform_edt(emask == 0) * C.K


def clean_paw(L, G, s, t_above_old):
    """Чистая лапа: видимое — прежнее, под манжетой — ровный мех PAW_DEPTH ед.
    вглубь по руке. (лапа, что оставлено, что ушло видимым, область меха)."""
    paw = L['paw_' + s]
    sl = L['sleeve_' + s]
    vis = paw[..., 3] * t_above_old
    thick = ndimage.binary_opening(vis > 0.5, iterations=4)
    lab, n = ndimage.label(thick)
    sizes = ndimage.sum(thick, lab, range(1, n + 1))
    thick = lab == (1 + int(np.argmax(sizes)))
    # видимое — всё, кроме тонкой каймы вдоль рукава вдали от самой лапы
    # (у девочки: светлая полоска по верху рукава ушла в слой лапы)
    near_thick = ndimage.distance_transform_edt(~thick) <= 6
    u = np.array(G['arm_dir'][s], float)
    edge = np.array(G['cuff'][s]['edge'], float)
    # «выше манжеты» — вся рука от края манжеты к плечу
    upper = polygon_mask(list(edge) + list((edge - 300 * u)[::-1]))
    keep = (paw[..., 3] > 0) & (vis > 0.004) & (near_thick | ~upper)
    # мех под манжетой: край манжеты, сдвинутый вверх по руке
    far = edge - PAW_DEPTH * u
    sweep = polygon_mask(list(edge) + list(far[::-1]))
    # прежняя скрытая лапа под рукавом тоже уходит в мех (не пропадает),
    # но не глубже манжеты (вариант Б: лапа поверх рукава, манжета поверх лапы)
    hidden_old = (paw[..., 3] > 0.02) & ~keep & (sl[..., 3] >= 0.9)
    depth = cuff_dist(G, s)
    deep = G['cuff'][s]['depth'] - 4
    # под непрозрачным рукавом; у края манжеты — вплотную к видимой лапе (без щели)
    # (у рукава мальчика внутри бывают строчки с альфой 249–250 — порог 0,975;
    # у девочки край рукава 243–245 — это уже не «под рукавом»)
    inner = ndimage.binary_erosion(sl[..., 3] >= 0.975, iterations=2)
    under = (sl[..., 3] >= 0.975) & (inner | ndimage.binary_dilation(keep, iterations=4))
    region = ((sweep & (depth < PAW_DEPTH)) | (hidden_old & (depth < deep))) & under & ~keep
    region = ndimage.binary_fill_holes(ndimage.binary_closing(region | keep, iterations=2)) & under & ~keep
    fade = np.maximum(np.where(sweep, np.clip((PAW_DEPTH - depth) / PAW_FADE, 0, 1), 0),
                      np.where(hidden_old, np.clip((deep - depth) / PAW_FADE, 0, 1), 0))
    fade = np.maximum(fade, ndimage.grey_closing(fade, size=5))     # без провалов на стыке
    # цвет: свет видимой лапы у манжеты продолжен под неё, сверху мех образца
    rgb = paw[..., :3]
    # свет — с плотной середины видимой лапы (край у манжеты подкрашен тканью)
    known = ndimage.binary_erosion(thick, iterations=4) & (paw[..., 3] > 0.9)
    lf = extend_lf(rgb, known, 6)
    # «ровный»: свет к середине меха у края, дальше от края — ровнее
    ring = known & (ndimage.distance_transform_edt(~region) < 40)
    flat = np.median(rgb[ring], 0) if ring.any() else np.median(rgb[known], 0)
    k = np.clip(depth / PAW_DEPTH, 0, 1)[..., None]
    lf = lf * (1 - 0.6 * k) + flat * 0.6 * k
    tile, at = fur_tile(rgb, paw[..., 3], ndimage.binary_erosion(thick, iterations=6), n=56)
    fill = np.clip(lf + 0.6 * tile, 0, 1)
    out = np.zeros_like(paw)
    out[keep] = paw[keep]
    a_in = float(np.median(paw[..., 3][thick & ndimage.binary_erosion(thick, iterations=8)]))
    out[region, :3] = fill[region]
    out[region, 3] = a_in * fade[region]
    drop = paw.copy()
    drop[..., 3] = paw[..., 3] * (~keep)
    info = {'kept_px': int(keep.sum()), 'fur_px': int(region.sum()), 'fur_depth_wu': PAW_DEPTH,
            'dropped_visible_px': int(((vis > 0.004) & ~keep).sum()), 'fur_patch_centre_px': at,
            'removed_hidden_px': int(((paw[..., 3] > 0) & ~keep & (vis <= 0.004) & ~region).sum())}
    return out, keep, drop, region, info


# --- кофта ---------------------------------------------------------------------
RIB_BAND = {'boy': (3.5, 6.0), 'girl': (2.4, 4.0)}   # период рубчика, px (спектр слоёв)
RIB_MIN = 0.4      # сила рубчика у шва (амплитуда несущей / СКО; шум ворса ≈ 0,15–0,3): ниже — ворс без рубчика, фаза не определена


def rib_carrier(hf, mask, band, n=64, max_tilt=30):
    """Частота рубчика (kx, ky, 1/px) по ткани под `mask`: пик спектра мелкой
    яркости (окно n × n с наибольшим числом точек маски), период в полосе
    `band`, рубчик почти вертикальный (частота не дальше max_tilt° от оси x),
    центр пика — взвешенное среднее 3 × 3."""
    ys, xs = np.nonzero(mask)
    if len(ys) < n:
        return None
    y0 = int(np.clip(np.median(ys) - n // 2, 0, hf.shape[0] - n))
    x0 = int(np.clip(np.median(xs) - n // 2, 0, hf.shape[1] - n))
    m = mask[y0:y0 + n, x0:x0 + n].astype(float)
    win = (hf[y0:y0 + n, x0:x0 + n] - (hf[y0:y0 + n, x0:x0 + n] * m).sum() / max(m.sum(), 1)) * m
    w = np.hanning(n)[:, None] * np.hanning(n)[None, :]
    F = np.abs(np.fft.fft2(win * w)) ** 2
    fy = np.fft.fftfreq(n)[:, None] + 0 * np.fft.fftfreq(n)[None, :]
    fx = np.fft.fftfreq(n)[None, :] + 0 * np.fft.fftfreq(n)[:, None]
    f = np.hypot(fx, fy)
    tilt = np.degrees(np.arctan2(np.abs(fy), np.abs(fx)))
    ok = (f >= 1 / band[1]) & (f <= 1 / band[0]) & (fx > 0) & (tilt <= max_tilt)
    Fm = np.where(ok, F, 0)
    i = int(np.argmax(Fm))
    ky, kx = np.unravel_index(i, F.shape)
    wsum, sx, sy = 0.0, 0.0, 0.0
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            yy, xx = (ky + dy) % n, (kx + dx) % n
            v = Fm[yy, xx]
            wsum += v
            sx += v * fx[yy, xx]
            sy += v * fy[yy, xx]
    if wsum <= 0:
        return None
    return float(sx / wsum), float(sy / wsum)


def carrier_phase(hf, mask, carrier):
    """Комплексная амплитуда рубчика на точках маски: взаимная корреляция
    мелкой яркости с несущей exp(−i·2π·k·p)."""
    kx, ky = carrier
    ys, xs = np.nonzero(mask)
    return complex((hf[ys, xs] * np.exp(-2j * np.pi * (kx * xs + ky * ys))).sum()), \
        float(np.sqrt((hf[ys, xs] ** 2).mean()) + 1e-9), len(ys)


def phase_shift(hf, a_mask, b_mask, carrier, sigma=3.0):
    """Сдвиг фазы рубчика через шов, в долях периода: мелкая яркость,
    умноженная на несущую exp(−i·2π·k·p) (взаимная корреляция с несущей),
    сглажена отдельно по старой ткани (a) и по дорисовке (b); на самом шве
    (≤ 2 px с обеих сторон) сравниваются фазы. Возвращает (средний сдвиг,
    доля точек шва со сдвигом ≤ 0,25, точек шва, сила рубчика у шва —
    амплитуда несущей / СКО мелкой яркости)."""
    kx, ky = carrier
    H, W = hf.shape
    ys, xs = np.nonzero(a_mask | b_mask)
    y0, y1 = max(0, ys.min() - 8), min(H, ys.max() + 9)
    x0, x1 = max(0, xs.min() - 8), min(W, xs.max() + 9)
    yy, xx = np.mgrid[y0:y1, x0:x1]
    z = hf[y0:y1, x0:x1] * np.exp(-2j * np.pi * (kx * xx + ky * yy))
    am, bm = a_mask[y0:y1, x0:x1].astype(float), b_mask[y0:y1, x0:x1].astype(float)

    def low(mask):
        re = ndimage.gaussian_filter(z.real * mask, sigma)
        im = ndimage.gaussian_filter(z.imag * mask, sigma)
        den = ndimage.gaussian_filter(mask, sigma)
        return (re + 1j * im) / np.maximum(den, 1e-6), den
    za, da = low(am)
    zb, db = low(bm)
    seam = (ndimage.distance_transform_edt(1 - am) <= 2) & (ndimage.distance_transform_edt(1 - bm) <= 2)
    seam &= (da > 0.1) & (db > 0.1)
    if seam.sum() < 10:
        return None
    r = zb[seam] / za[seam]
    r = r / np.maximum(np.abs(r), 1e-9)
    d = np.angle(r) / (2 * np.pi)
    mean = float(np.angle(r.mean()) / (2 * np.pi))
    rms = float(np.sqrt((hf[y0:y1, x0:x1][am > 0] ** 2).mean()) + 1e-9)
    strength = float(2 * np.abs(za[seam]).mean() / rms)
    return mean, float((np.abs(d) <= 0.25).mean()), int(seam.sum()), strength


def render_shift(hf_rgb, fill, segs):
    """Мелкая фактура дорисовки: hf(p + d) отрезков, треугольные веса по y,
    нормировка на √Σw² (контраст при смешении не падает)."""
    H, W = fill.shape
    out = np.zeros((H, W, 3))
    w2 = np.zeros((H, W))
    fy, fx = np.nonzero(fill)
    for g in segs:
        w = np.clip(1 - np.abs(fy - g['cy']) / SEG, 0, 1) if len(segs) > 1 else np.ones(len(fy))
        sel = w > 0
        dx, dy = g['d']
        ty = np.clip(fy[sel] + dy, 0, H - 1)
        tx = np.clip(fx[sel] + dx, 0, W - 1)
        out[fy[sel], fx[sel]] += hf_rgb[ty, tx] * w[sel, None]
        w2[fy[sel], fx[sel]] += w[sel] ** 2
    return out / np.sqrt(np.maximum(w2, 1e-9))[..., None]


def shift_fill(hf_lum, hf_rgb, src_ok, fill, kept, side, stats, carrier, search=(140, (-40, 120))):
    """Перенос мелкой фактуры (`hf_rgb`) в `fill` со сдвигом d, подобранным по
    отрезкам шва (SEG px): полоса прежней ткани у шва S и та же полоса,
    сдвинутая на d, — взаимная корреляция (NCC) и фаза рубчика (корреляция с
    несущей): из сдвигов с NCC ≥ 0,8 от лучшей берётся тот, где фаза
    рубчика на S и на S + d ближе всего. Тогда ткань за швом продолжает
    свою (фаза непрерывна). Отрезки смешаны треугольными весами."""
    H, W = fill.shape
    ys = np.nonzero(fill.any(1))[0]
    if len(ys) == 0:
        return np.zeros((H, W, 3)), []
    y_lo, y_hi = ys.min(), ys.max()
    centres = list(range(y_lo + SEG // 2, y_hi + 1, SEG)) or [int((y_lo + y_hi) // 2)]
    dfill = ndimage.distance_transform_edt(~fill)
    near_fill = (dfill >= 3) & (dfill <= STRIP + 3)      # без каймы у самого края прежней ткани
    sgn = 1 if side == 'l' else -1         # внутрь тела: +x слева
    kx, ky = carrier
    segs = []
    for cy in centres:
        rows = np.zeros(H, bool)
        rows[max(0, cy - SEG // 2):cy + SEG // 2 + 1] = True
        f_seg = fill & rows[:, None]
        s_seg = kept & near_fill & rows[:, None]
        if not f_seg.any():
            continue
        fy, fx = np.nonzero(f_seg)
        sy, sx = np.nonzero(s_seg)
        wseg = fx.max() - fx.min() + 1
        cands = []
        if len(sy) >= 30:
            a = hf_lum[sy, sx]
            a = (a - a.mean()) / (a.std() + 1e-9)
            car_s = np.exp(-2j * np.pi * (kx * sx + ky * sy))
            za = (hf_lum[sy, sx] * car_s).sum()
            for dy in range(search[1][0], search[1][1] + 1, 2):
                for adx in range(int(wseg) + 4, int(wseg) + search[0]):
                    dx = sgn * adx
                    ty, tx = fy + dy, fx + dx
                    if ty.min() < 0 or ty.max() >= H or tx.min() < 0 or tx.max() >= W:
                        continue
                    uy, ux = sy + dy, sx + dx
                    if uy.min() < 0 or uy.max() >= H or ux.min() < 0 or ux.max() >= W:
                        continue
                    if not src_ok[ty, tx].all() or not src_ok[uy, ux].all():
                        continue
                    b = hf_lum[uy, ux]
                    ncc = float((a * (b - b.mean())).mean() / (b.std() + 1e-9))
                    # фаза источника на S + d относительно S (несущая — в точках S)
                    zb = (b * car_s).sum()
                    dph = abs(float(np.angle(zb / za))) / (2 * np.pi) if abs(za) > 0 and abs(zb) > 0 else 0.5
                    sb_ = 2 * abs(zb) / len(b) / (b.std() + 1e-9)
                    cands.append((ncc, dph, dx, dy, sb_))
        best = None
        if cands:
            nmax = max(c[0] for c in cands)
            pool = [c for c in cands if c[0] >= 0.8 * nmax]
            # где у шва есть рубчик — и в источнике он должен быть (не ворс)
            sa_ = 2 * abs(za) / len(sy) / (hf_lum[sy, sx].std() + 1e-9)
            if sa_ >= RIB_MIN:
                ribbed = [c for c in cands if c[0] >= 0.6 * nmax and c[4] >= 0.6 * sa_]
                pool = ribbed or pool
            best = min(pool, key=lambda c: (round(c[1], 2), -c[0]))
        segs.append({'cy': int(cy), 'd': None if best is None else (best[2], best[3]),
                     'ncc': None if best is None else round(best[0], 3),
                     'phase_src': None if best is None else round(best[1], 3), 'strip_px': int(len(sy))})
    found = [g for g in segs if g['d'] is not None]
    if not found:
        raise RuntimeError('нет сдвига ни для одного отрезка')
    for g in segs:
        if g['d'] is None:
            g['d'] = min(found, key=lambda f: abs(f['cy'] - g['cy']))['d']
            g['borrowed'] = True
    stats.extend(segs)
    return render_shift(hf_rgb, fill, segs), segs


def shoulder_fill(rgba, support, cover_hidden, edge_y, cols, up_px):
    """Плечо под капюшоном: по столбцу — верхний край опоры (под капюшоном)
    и выше до кромки − up_px: своя ткань, отражённая вверх (underpaint).
    Только где край опоры под капюшоном (иначе над плечом — фон)."""
    H, W = support.shape
    out = rgba.copy()
    region = np.zeros((H, W), bool)
    tops = {}
    for x in cols:
        ye = edge_y.get(x, -1)
        if ye < 0:
            continue
        col = support[:, x]
        ys = np.nonzero(col[:ye + 3])[0]
        if len(ys) == 0:
            continue
        # верхний край опоры: от кромки вверх, пока опора непрерывна
        y = ye
        while y > 0 and col[y - 1]:
            y -= 1
        if y > ye - 2:          # опора не доходит под кромку — не плечо
            continue
        if not cover_hidden[max(0, y - 3):y, x].all():
            continue
        tops[x] = y
    if not tops:
        return out, region
    xs = np.array(sorted(tops))
    ty = np.array([tops[x] for x in xs], float)
    ty = ndimage.median_filter(ty, 9, mode='nearest')
    ty = ndimage.uniform_filter1d(ty, 7, mode='nearest')
    for x, yt in zip(xs, ty):
        yb = int(round(yt))
        target = int(round(edge_y[x] - up_px))
        for y in range(target, yb + 2):
            if not cover_hidden[y, x]:
                continue
            src = min(H - 1, 2 * yb - y + 3)
            if rgba[src, x, 3] < 0.9:
                src = yb + 3
            out[y, x] = rgba[src, x]
            out[y, x, 3] = max(rgba[src, x, 3], 0.98)
            region[y, x] = True
    # мягко: внутри дорисовки лёгкое размытие по вертикали (без шва отражения)
    sm = np.dstack([ndimage.gaussian_filter1d(out[..., c], 0.7, axis=0) for c in range(4)])
    out[region] = sm[region]
    return out, region


# --- тень кромки ----------------------------------------------------------------
def shade_map(sleeve_rgba, vis_ok, hood_alpha, A):
    """a(x): затемнение у кромки капюшона на видимом рукаве. Ожидаемая
    яркость без тени — по столбцу, линейно по расстоянию от кромки по
    полосе 10–22 ед.; a = 1 − яркость/ожидаемая (σ = 3 px), затухает к 12 ед.,
    a = 0 над капюшоном и у края рукава."""
    val = sleeve_rgba[..., :3].mean(2)
    hood = hood_alpha > 0.02
    d = ndimage.distance_transform_edt(~hood) * C.K
    w = vis_ok.astype(float)
    v_lp = blur_norm(val, w, 4)
    H, W = val.shape
    ref = np.zeros((H, W))
    cols = np.nonzero(vis_ok.any(0))[0]
    for x in cols:
        m = vis_ok[:, x] & (d[:, x] >= 10) & (d[:, x] <= 22)
        if m.sum() < 6:
            continue
        dd, vv = d[m, x], v_lp[m, x]
        p = np.polyfit(dd, vv, 1)
        sel = vis_ok[:, x] & (d[:, x] < 14)
        ref[sel, x] = np.polyval(p, np.clip(d[sel, x], 0, None))
    a = np.where(ref > 0, 1 - v_lp / np.maximum(ref, 1e-6), 0)
    a = np.clip(a, 0, 0.35)
    taper = np.clip((12 - d) / 4, 0, 1)
    a = a * taper * vis_ok
    # гладкая: без крапин ворса, вдоль кромки ровно (σ = 4 px с нормировкой)
    zone = vis_ok & (d < 14)
    a = blur_norm(a, zone.astype(float), 4) * zone * taper
    # не дать «чистому» выйти за 255
    cap = 1 - sleeve_rgba[..., :3].max(2) / 0.998
    return np.clip(np.minimum(a, cap), 0, None)


def edge_shade_amplitude(sleeve_rgba, vis_ok, edge_alpha):
    """Сила запечённой тени у кромки (капюшона / головы) на видимом рукаве,
    единицы L*: средняя L* в 0–6 ед. от кромки против линейного хода по
    полосе 10–24 ед. (свет на рукаве сам меняется с высотой)."""
    d = ndimage.distance_transform_edt(~(edge_alpha > 0.5)) * C.K
    lab = C.lstar(sleeve_rgba[..., :3])
    xs, ys = [], []
    for lo in np.arange(0, 26, 2.0):
        m = vis_ok & (d >= lo) & (d < lo + 2)
        if m.sum() > 20:
            xs.append(lo + 1)
            ys.append(float(lab[m].mean()))
    xs, ys = np.array(xs), np.array(ys)
    far = (xs >= 10) & (xs <= 24)
    near = xs <= 6
    if far.sum() < 3 or near.sum() < 1:
        return None
    p = np.polyfit(xs[far], ys[far], 1)
    return round(float(np.mean(np.polyval(p, xs[near]) - ys[near])), 2)


# --- сборка --------------------------------------------------------------------
def build(bear, geo):
    G = geo[bear]
    L = C.load_sources(bear)
    old = {k: v.copy() for k, v in L.items()}
    wx, wy = C.grid()
    cover = 1 - C.transmittance(L, HEAD_GROUP)
    info = {'bear': bear}
    order_old = [n for n in C.REST_ORDER if n in L]

    def t_above(name, layers):
        i = order_old.index(name)
        return C.transmittance(layers, order_old[i + 1:])

    # 1. лапы
    paws, paw_drop, paw_keep = {}, {}, {}
    for s in C.SIDES:
        paws[s], paw_keep[s], paw_drop[s], _, info['paw_' + s] = clean_paw(L, G, s, t_above('paw_' + s, L))

    # 2. рука: мягкая маска R
    sd = {s: arm_field(G, s) for s in C.SIDES}
    m = {s: np.clip(sd[s] / SOFT_PX, 0, 1) for s in C.SIDES}
    # полоса реглана: всё видимое рукава (и вшитой в него каймы лапы) за краем R
    band = {s: ((L['sleeve_' + s][..., 3] > 0) | (paw_drop[s][..., 3] * t_above('paw_' + s, L) > 0.002))
            & (sd[s] < BAND_PX) for s in C.SIDES}

    # 3. опора новой кофты
    sh_old = L['shirt']
    q, disc = {}, {}
    for s in C.SIDES:
        Cs = np.array(G['C'][s], float)
        T, Hc = Cs[0], Cs[-1]
        sg = 1 if s == 'l' else -1
        q[s] = polygon_mask(list(Cs), [(Hc[0] + sg * 90, Hc[1]), (T[0] + sg * 90, T[1])])
        A = G['axis'][s]
        disc[s] = np.hypot(wx - A[0], wy - A[1]) <= G['r_cap'][s] + 2
    inside_c = np.zeros((C.H, C.W), bool)
    for s in C.SIDES:
        inside_c |= q[s] | disc[s] | band[s]

    # 4. рука: прежний рукав × m + вшитое видимое, что ушло снизу
    sleeves = {}
    for s in C.SIDES:
        S = L['sleeve_' + s]
        bake_room = (1 - S[..., 3]) > HIDDEN_T          # рукав не сплошной — снизу видно
        under = paw_drop[s].copy()
        under[..., 3] *= bake_room
        sleeves[s] = C.over(S, under)
        info['sleeve_' + s] = {'baked_paw_px': int(((under[..., 3] > 0.002)).sum())}

    # 5. кофта
    t_new_sh = np.ones((C.H, C.W))
    for s in C.SIDES:
        t_new_sh *= (1 - sleeves[s][..., 3] * m[s]) * (1 - paws[s][..., 3])
    t_new_sh *= 1 - cover
    hidden = t_new_sh < HIDDEN_T
    t_old_sh = t_above('shirt', L)
    vis_old_sh = (sh_old[..., 3] * t_old_sh) > 0.002

    if bear == 'boy':
        kept = sh_old[..., 3] > 0                      # вся прежняя кофта — своя ткань (внутри C_s)
    else:
        # у девочки под рукавами — прежняя дорисовка «по рукаву»: скрытое
        # заменяется, за C_s — убирается совсем (видимое сквозь край рукава
        # вшивается в рукав)
        under_sl = np.zeros((C.H, C.W), bool)
        for s in C.SIDES:
            under_sl |= L['sleeve_' + s][..., 3] > 0
        kept = (sh_old[..., 3] > 0) & ~(under_sl & hidden) & ~(under_sl & ~inside_c)
    new_support = kept | inside_c
    # прежнее видимое, что не осталось в кофте, — вшить в рукав под его край
    drop_sh = vis_old_sh & (sh_old[..., 3] > 0) & ~kept
    for s in C.SIDES:
        S = sleeves[s]
        # сквозь рукав и прежнюю лапу под ним кофта видна (лапа — между ними)
        room = (1 - S[..., 3]) * (1 - L['paw_' + s][..., 3]) > HIDDEN_T
        side = (wx < 512) if s == 'l' else (wx >= 512)
        sel = drop_sh & room & side & ~band[s]
        if sel.any():
            under = np.zeros_like(sh_old)
            under[sel] = sh_old[sel]
            sleeves[s] = C.over(S, under)
        info['sleeve_' + s]['baked_shirt_px'] = int(sel.sum())

    shirt = np.zeros_like(sh_old)
    shirt[kept] = sh_old[kept]
    # полоса реглана: прежний рукав (с тем, что под ним видно) поверх прежней кофты
    band_px = {}
    for s in C.SIDES:
        bsel = band[s]
        stack = C.over(L['sleeve_' + s], C.over(paw_drop[s], sh_old))
        shirt[bsel] = stack[bsel]
        # под мягким краем руки: «вычесть» руку — рука × m поверх кофты даёт
        # ровно прежний пиксель (там, где рука пропускает ≥ 25 %; глубже под
        # рукой — полная копия, её не видно)
        arm_a = sleeves[s][..., 3] * m[s]
        room = 1 - arm_a
        ub = bsel & (arm_a > 0) & (room >= HIDDEN_T) & (m[s] < 1)
        # за мягким краем (рука целиком) на её полупрозрачной кайме — прежняя кофта
        edge_arm = bsel & (m[s] >= 1) & (room >= HIDDEN_T)
        shirt[edge_arm] = sh_old[edge_arm]
        pm_old = stack[..., :3] * stack[..., 3:4]
        pm_arm = sleeves[s][..., :3] * arm_a[..., None]
        a_sh = np.clip((stack[..., 3] - arm_a) / np.maximum(room, 1e-6), 0, 1)
        pm_sh = np.clip((pm_old - pm_arm) / np.maximum(room, 1e-6)[..., None], 0, 1)
        col = np.where(a_sh[..., None] > 1e-4, pm_sh / np.maximum(a_sh, 1e-4)[..., None], stack[..., :3])
        shirt[ub, :3] = np.clip(col[ub], 0, 1)
        shirt[ub, 3] = a_sh[ub]
        band_px[s] = int(bsel.sum())
    info['shirt'] = {'band_px': band_px}

    # 6. дорисовка кофты: бок до C_s и под шапкой — перенос своей ткани
    a_in = float(np.median(sh_old[..., 3][(sh_old[..., 3] > 0.9) & vis_old_sh]))
    rgb = sh_old[..., :3]
    vis_kept = kept & (sh_old[..., 3] >= 0.98) & ~hidden
    if bear == 'boy':
        vis_kept = kept & (sh_old[..., 3] >= 0.97) & (t_old_sh > 0.5)
    lum = rgb.mean(2)
    lf4 = blur_norm(rgb, (sh_old[..., 3] >= 0.97).astype(float), 4)
    hf = rgb - lf4
    hf_lum = hf.mean(2)
    lf13 = blur_norm(lum, vis_kept.astype(float), 13)
    med = float(np.median(lf13[vis_kept]))
    good = ndimage.binary_erosion(vis_kept, iterations=6) & (lf13 > med - 0.06)
    base = extend_lf(rgb, good, 35)
    # источник фактуры: видимая прежняя ткань, без планки, пуговиц, сердечка
    src_ok = ndimage.binary_erosion(vis_kept, iterations=3) & (np.abs(wx - 516) > 40)
    if bear == 'girl':
        src_ok &= ~((np.abs(wx - 604) < 40) & (np.abs(wy - 640) < 40))     # сердечко
    src_ok &= wy < 735
    # без швов и кромок: подальше от рукавов (рубчик реглана), от края
    # прежней кофты и от воротника под головой
    near_sl = np.zeros((C.H, C.W), bool)
    for s in C.SIDES:
        near_sl |= L['sleeve_' + s][..., 3] > 0.5
    src_ok &= ndimage.distance_transform_edt(~near_sl) > 12
    src_ok &= ndimage.distance_transform_edt(sh_old[..., 3] > 0.5) > 12
    src_ok &= ndimage.distance_transform_edt(~(cover > 0.02)) > 25
    # без складок: резкий перепад крупной светотени (рубчик σ = 2,5 px гасит)
    grad = ndimage.gaussian_gradient_magnitude(lum, 2.5)
    src_ok &= ~ndimage.binary_dilation(grad > np.percentile(grad[vis_kept], 90), iterations=3)
    fills = np.zeros((C.H, C.W), bool)
    phase = []
    for s in C.SIDES:
        side = (wx < 512) if s == 'l' else (wx >= 512)
        f = (q[s] | disc[s]) & side & hidden & ~band[s] & ~(kept & (sh_old[..., 3] >= 0.97))
        # без отрывов: только связное с опорой у шва
        if not f.any():
            continue
        segs_stats = []
        # несущая рубчика — по видимой ткани у шва этой стороны
        near_seam = src_ok & (ndimage.distance_transform_edt(~f) <= 60)
        car = rib_carrier(hf_lum, near_seam, RIB_BAND[bear]) or rib_carrier(hf_lum, src_ok & side, RIB_BAND[bear])
        hf_fill, segs = shift_fill(hf_lum, hf, src_ok, f, kept & (sh_old[..., 3] >= 0.97), s, segs_stats, car)
        # свет: у шва — свой (продолжение), дальше — ровный свет ткани
        kn = kept & (sh_old[..., 3] >= 0.97)
        dist, (iy, ix) = ndimage.distance_transform_edt(~kn, return_indices=True)
        lf_edge = lf4[iy, ix]
        kk = np.exp(-dist / 10.0)[..., None]
        lf = base + (lf_edge - base[iy, ix]) * kk
        # фаза рубчика у шва: полоса прежней ткани и полоса дорисовки (3–12 px
        # от шва с каждой стороны, без каймы на самом шве)
        kk97 = kept & (sh_old[..., 3] >= 0.97)
        d_f = ndimage.distance_transform_edt(~f)
        d_k = ndimage.distance_transform_edt(~kk97)

        def measure(hf_fill):
            hf_new = np.where(f, hf_fill.mean(2), hf_lum)
            res = []
            for g in segs:
                rows = np.zeros(C.H, bool)
                rows[max(0, g['cy'] - SEG // 2):g['cy'] + SEG // 2 + 1] = True
                a_m = kk97 & rows[:, None] & (d_f >= 3) & (d_f <= 12)
                b_m = f & rows[:, None] & (d_k >= 3) & (d_k <= 12)
                if a_m.sum() < 30 or b_m.sum() < 30:
                    res.append(None)
                    continue
                loc = rib_carrier(hf_lum, ndimage.binary_dilation(a_m, iterations=16) & kk97 & ~f,
                                  RIB_BAND[bear], n=48) or car
                za, ra, na = carrier_phase(hf_new, a_m, loc)
                zb, rb, nb = carrier_phase(hf_new, b_m, loc)
                sa, sb = 2 * abs(za) / na / ra, 2 * abs(zb) / nb / rb    # сила рубчика: 1 — чистая синусоида
                ph = float(np.angle(zb / za) / (2 * np.pi)) if abs(za) > 0 and abs(zb) > 0 else None
                res.append((loc, sa, sb, ph))
            return res
        # поправка фазы: где рубчик есть, сдвиг источника поперёк рубчика на
        # целое число px (шаг ≤ 0,2 периода), до трёх проходов
        fy_all, fx_all = np.nonzero(f)
        for _ in range(3):
            meas = measure(hf_fill)
            moved = False
            for g, mm in zip(segs, meas):
                if mm is None or mm[3] is None or mm[1] < RIB_MIN or abs(mm[3]) <= 0.12:
                    continue
                loc, ph = mm[0], mm[3]
                ddx = int(round(-ph / loc[0])) if abs(loc[0]) > 1e-6 else 0
                if ddx == 0:
                    continue
                rows = (fy_all >= g['cy'] - SEG // 2) & (fy_all <= g['cy'] + SEG // 2)
                per_x = 1 / abs(loc[0])
                # тот же сдвиг фазы — и на период дальше/ближе, если источник там чище
                alts = [(a_, b_) for b_ in (0, 4, -4, 8, -8, 12, -12, 16, -16, 24, -24, 32, -32, 40, -40)
                        for a_ in (ddx, ddx + int(round(per_x)), ddx - int(round(per_x)))]
                for alt, ddy in alts:
                    nd = (g['d'][0] + alt, g['d'][1] + ddy)
                    ty, tx = fy_all[rows] + nd[1], fx_all[rows] + nd[0]
                    if ty.min() < 0 or ty.max() >= C.H or tx.min() < 0 or tx.max() >= C.W or not src_ok[ty, tx].all():
                        continue
                    g['d'] = nd
                    g['phase_fix_px'] = g.get('phase_fix_px', 0) + alt
                    moved = True
                    break
            if not moved:
                break
            hf_fill = render_shift(hf, f, segs)
        col = np.clip(lf + hf_fill, 0, 1)
        # край по C_s мягкий
        sdq = signed_dist(q[s] | disc[s])
        a_edge = np.clip(0.5 + sdq / 1.2, 0, 1)
        sel = f
        # под прежним полупрозрачным краем кофты — дорисовка снизу
        fill_rgba = np.dstack([col, np.full((C.H, C.W), a_in) * a_edge])
        shirt[sel] = C.over(shirt, fill_rgba)[sel]
        fills |= sel
        for g, mm in zip(segs, measure(col - lf)):
            if mm is None:
                continue
            loc, sa, sb, ph = mm
            phase.append({'side': s, 'cy_px': g['cy'], 'y_art': round(C.K * g['cy'] + C.TY, 1),
                          'period_px': round(1 / math.hypot(*loc), 2),
                          'rib_dir_deg': round(math.degrees(math.atan2(loc[1], loc[0])), 1),
                          'rib_strength_old': round(sa, 2), 'rib_strength_fill': round(sb, 2),
                          'ribs': bool(sa >= RIB_MIN), 'shift_periods': None if ph is None else round(ph, 3),
                          'd': g['d'], 'phase_fix_px': g.get('phase_fix_px', 0), 'ncc': g['ncc'],
                          'borrowed': g.get('borrowed', False)})
        info['shirt']['shift_' + s] = segs_stats
    info['shirt']['fill_px'] = int(fills.sum())
    info['shirt']['rib_phase'] = phase

    # 7. плечо под капюшоном / головой: до 72 ед. над кромкой
    cover_hidden = ndimage.binary_erosion(cover > 0.98, iterations=3)
    sup_now = shirt[..., 3] > 0.5
    head = cover > 0.5
    edge_y = {}
    for x in range(C.W):
        ys = np.nonzero(head[:1300, x])[0]
        edge_y[x] = int(ys.max()) if len(ys) else -1
    sh_cols = []
    for s in C.SIDES:
        T = G['C'][s][0]
        tx, _ = C.to_px(T[0], T[1])
        sh_cols += list(range(int(tx), 667)) if s == 'l' else list(range(667, int(tx) + 1))
    shirt, sreg = shoulder_fill(shirt, sup_now, cover_hidden, edge_y, sh_cols, SHOULDER_UP / C.K)
    info['shirt']['shoulder_px'] = int(sreg.sum())
    fills |= sreg

    # 8. тень кромки: мальчик — всегда (капюшон); девочка — голова, только
    # если запечённая тень не слабее 4 L* (п. 2.5)
    shades = {}
    edge_layer = L['hood'] if bear == 'boy' else L['face']
    amp = {}
    for s in C.SIDES:
        S0 = L['sleeve_' + s]
        vis_sl = S0[..., 3] * t_above('sleeve_' + s, L)
        ok = (S0[..., 3] >= 0.98) & (vis_sl > 0.9) & (wy < G['axis'][s][1] + 40)
        amp[s] = edge_shade_amplitude(S0, ok, edge_layer[..., 3])
    info['edge_shade_amplitude_L'] = amp
    make_shade = bear == 'boy' or any(v is not None and v >= 4 for v in amp.values())
    info['edge_shade_layer'] = ('hood_shade' if bear == 'boy' else 'head_shade') if make_shade else None
    if make_shade:
        for s in C.SIDES:
            S0 = L['sleeve_' + s]
            vis_sl = S0[..., 3] * t_above('sleeve_' + s, L)
            vis_ok = (S0[..., 3] >= 0.98) & (vis_sl > 0.9)
            vis_ok &= ~(vis_old_sh & (sh_old[..., 3] * t_old_sh > 0.02))
            vis_ok = ndimage.binary_erosion(vis_ok, iterations=2)
            a = shade_map(S0, vis_ok, edge_layer[..., 3], G['axis'][s])
            a8 = np.round(a * 255) / 255
            k = 1 / (1 - a8)
            sel = a8 > 0
            # рука: чистая; кофта (полоса реглана): чистая
            for lay in (sleeves[s], shirt):
                lay[sel, :3] = np.clip(lay[sel, :3] * k[sel, None], 0, 1)
            shades[s] = np.dstack([np.zeros((C.H, C.W, 3)), a8])
            lab = C.lstar(S0[..., :3])
            info[info['edge_shade_layer'] + '_' + s] = {'px': int(sel.sum()), 'a_max': round(float(a8.max()), 3),
                                       'a_mean': round(float(a8[sel].mean()), 3) if sel.any() else 0}
    # 9. рука: шапка (недостающее в круге — вращением своей ткани), маска R
    for s in C.SIDES:
        S = sleeves[s]
        good = L['sleeve_' + s][..., 3] >= 0.98
        S, n_rot = rotate_fill(S, G['axis'][s], G['r_cap'][s], good)
        S = S.copy()
        S[..., 3] *= m[s]
        sleeves[s] = S
        info['sleeve_' + s]['cap_rotate_fill_px'] = n_rot
        info['sleeve_' + s]['arm_px'] = int((S[..., 3] > 0.002).sum())

    # 10. маски: отворот (мальчик А), манжета
    masks = {}
    for s in C.SIDES:
        cuff_depth = G['cuff'][s]['depth']
        sl = sleeves[s][..., 3] > 0.002
        cuff = sl & ((cuff_dist(G, s) <= cuff_depth) | (paws[s][..., 3] > 0.002))
        masks['cuff_' + s] = cuff
        if bear == 'boy':
            A = G['axis'][s]
            hood = L['hood'][..., 3]
            ax_px, _ = C.to_px(*A)
            z = np.zeros((C.H, C.W), bool)
            for x in range(int(ax_px - 60), int(ax_px + 60)):
                ys = np.nonzero(hood[:1400, x] > 0.5)[0]
                if len(ys):
                    z[:, x] = (hood[:, x] > 0) & (np.arange(C.H) >= ys.max() - 18 / C.K)
            z &= np.hypot(wx - A[0], wy - A[1]) <= G['r_cap'][s] + 10
            masks['hood_flap_' + s] = z
            info['hood_flap_' + s] = {'px': int(z.sum()),
                                      'arm_overlap_rest_px': int((z & (sleeves[s][..., 3] > 0.002)).sum())}
        info['cuff_' + s] = {'px': int(cuff.sum()), 'depth_wu': cuff_depth,
                             'paw_fur_outside_cuff_px': int(((paws[s][..., 3] > 0.002) & (L['sleeve_' + s][..., 3] > 0.5)
                                                             & ~cuff & ~(paw_keep[s])).sum())}

    # 11. кофта без тени руки (crease.flatten от новой кофты)
    import crease  # noqa: E402  (tool/rive)
    zones0, patch0 = crease.ZONES, crease.PATCH
    try:
        if bear == 'boy':
            zones = {s: list(crease.ZONES[s]) for s in C.SIDES}
        else:
            zones = GIRL_ZONES
        for s in C.SIDES:
            zones[s] = list(zones[s]) + side_zones(G, s)
        crease.ZONES = zones
        crease.PATCH = PATCH[bear]
        flats = crease.flatten(shirt.copy())
    finally:
        crease.ZONES, crease.PATCH = zones0, patch0
    info['shirt_flat'] = {'zones': {s: [list(map(float, z)) for z in zones[s]] for s in C.SIDES},
                          'patch': PATCH[bear]}

    layers = {'shirt': shirt, 'sleeve_l': sleeves['l'], 'sleeve_r': sleeves['r'], 'paw_l': paws['l'],
              'paw_r': paws['r'], 'shirt_flat_l': flats['l'], 'shirt_flat_r': flats['r']}
    for s in C.SIDES:
        if s in shades:
            layers[info['edge_shade_layer'] + '_' + s] = shades[s]
    extra = {'fills': fills, 'band': band, 'm': m, 'paw_keep': paw_keep, 'kept_shirt': kept, 'q': q, 'disc': disc}
    return old, layers, masks, info, extra


# зоны складки девочки (px кадра: cx, cy, rx, ry) — тёмные складки подмышек
# на видимой кофте (замер: LF-яркость ниже медианы на 0,07): слева
# x 444–459, y 1224–1294; справа x 897–906, y 1203–1242. Шов реглана и
# сердечко не трогаем.
GIRL_ZONES = {'l': [(452, 1257, 30, 56)],
              'r': [(903, 1224, 28, 48)]}
PATCH = {'boy': (1330, 470, 48, 48), 'girl': (1250, 545, 48, 48)}   # (y, x, h, w) чистая ткань без пуговиц


def side_zones(G, s):
    """Бок до C_s: эллипсы вдоль скрытой части контура (центр — середина
    между C_s и прежним краем кофты)."""
    Cs = np.array(G['C'][s], float)
    iP = G['C_visible_from'][s]
    hid = Cs[:iP + 1]
    sg = 1 if s == 'l' else -1
    out = []
    for p in hid[::8]:
        cx, cy = C.to_px(p[0] + sg * 14, p[1])
        out.append((float(cx), float(cy), 34.0, 34.0))
    return out


def save_all(bear, layers, masks, info):
    d = os.path.join(C.OUT_DIR, bear)
    names = {'shirt': 'shirt.png', 'sleeve_l': 'sleeve_left.png', 'sleeve_r': 'sleeve_right.png',
             'paw_l': 'paw_left.png', 'paw_r': 'paw_right.png', 'shirt_flat_l': 'shirt_flat_l.png',
             'shirt_flat_r': 'shirt_flat_r.png', 'hood_shade_l': 'hood_shade_l.png', 'hood_shade_r': 'hood_shade_r.png',
             'head_shade_l': 'head_shade_l.png', 'head_shade_r': 'head_shade_r.png'}
    saved = {}
    for k, fn in names.items():
        if k in layers:
            saved[k] = C.save_rgba(os.path.join(d, fn), layers[k], bleed=not k.endswith(('shade_l', 'shade_r')))
    for k, mm in masks.items():
        C.save_mask(os.path.join(d, k + '_mask.png'), mm.astype(float))
    with open(os.path.join(d, 'parts.json'), 'w', encoding='utf-8') as f:
        json.dump(info, f, ensure_ascii=False, indent=1, default=lambda o: o.tolist() if hasattr(o, 'tolist') else str(o))
    return saved


def main():
    geo = json.load(open(C.GEOMETRY, encoding='utf-8'))
    bears = sys.argv[1:] or ['boy', 'girl']
    for bear in bears:
        old, layers, masks, info, _ = build(bear, geo)
        save_all(bear, layers, masks, info)
        print(bear, json.dumps({k: v for k, v in info.items() if k != 'shirt'}, ensure_ascii=False)[:2000])
        print('  shirt:', {k: v for k, v in info['shirt'].items() if not k.startswith(('shift_', 'rib_'))})
        for p in info['shirt']['rib_phase']:
            print('  rib', p)


if __name__ == '__main__':
    main()
