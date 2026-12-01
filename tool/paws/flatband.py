"""Полоса у внутреннего края рукава на подъёме (доводка 01.12, замечание
заказчика 30.11: «на левой больше складка… и размытость на последних двух
кадрах»; план п. 1.8, 2.3, вариант П2) — без рисунков, только своя ткань.

Откуда складка. У внутреннего края рукава покоя нарисована тень висящего
рукава, прижатого к боку (слева — полоса 25–30 ед. с тёмной дугой и
изломом у угла манжеты, справа — 8–10 ед.). Перед рукава на подъёме жёсткий,
поэтому полоса поворачивается с рукой и ложится тёмной диагональю вдоль шва
перед ↔ ластовица; ластовица (`underarm.paint`) продолжала её свет. Покой
трогать нельзя — поэтому:

- `band_clean` — та же текстура рукава с «расправленной» полосой: низкие
  частоты цвета у края — к цвету «на виду» той же станции края (полоса
  28–36 ед.), мягкий спад 0,45/255 на ед. к низу руки; тонкие тёмные линии
  складки — лоскутами своей ткани (`knit.quilt`) со светом без линии.
  Кайма силуэта, круг шапки, подгибка манжеты — как были;
- `overlay` — рисунок накладки `sleeve_flat_<s>_img` (копия полосы в
  пустом месте той же картинки, треугольники переда у края): у края —
  отражение по нормали (кайма края не видна), сплошная (α = 1), у подгибки
  — прежняя прозрачность. Прозрачность накладки ставят клипы лестницы:
  0 в покое, 1 с P30 (`arm_clips.ladder_opacity`);
- ластовица рисуется от расчищенного рукава, мелкая вязка — с силой
  переда (`boost`), и лежит ПОД передом (`paws_rig.underarm_install`).
"""
import os
import sys

import cv2
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), 'rive'))

D_REF = (28.0, 36.0)     # ед.: свет «на виду» — полоса за тенью у края
D_FLAT = 32.0            # ед.: ближе к краю — расправляем
GRAD = 0.45 / 255        # на ед.: мягкий спад к низу руки (как у правой)
DL_MAX, DL_MIN = 60 / 255, -8 / 255      # поправка по яркости: светлее / темнее не больше
LINE_T = 6.0             # L: порог тонкой тёмной линии (закрытие 13×13 минус L, σ 1,6 px)
LINE_SIGMA, LINE_KER = 1.6, 13
LINE_LEN, LINE_AREA = 25, 40     # px: линия складки — длинная (рубчик короче)
BAND_LINE = (6.0, 24.0)  # ед.: где ищем линии складки
RIM_PX = 7               # px: кайма силуэта не трогается
CAP_PAD = 4.0            # ед.: круг шапки r_cap + CAP_PAD не трогается
HEM_PX = 9               # px: подгибка манжеты у силуэта не трогается
SOLID_Y = 900            # px: выше — ластовица (развёртка), не перед
BAND_WU = 40.0           # ед.: накладка — треугольники переда ближе к краю
MIRROR_WU = 6.0          # ед.: у края — отражение по нормали (кайма не видна)
MIRROR_SKIP = 3          # станций от угла манжеты — без отражения (подгибка)
OUT_PX = 3               # px: за силуэтом вдоль края накладка сплошная
CORNER_ST = 8            # станций от угла манжеты: там поверх переда — первые столбцы ластовицы
BOOST_MAX = 1.6


def _tex():
    import rebuild_rig as rr
    return rr.TEX_K, np.array(rr.TEX_T, float)


def lowpass(x, w, s):
    if x.ndim == 3:
        return np.dstack([lowpass(x[..., c], w, s) for c in range(x.shape[2])])
    return ndimage.gaussian_filter(x * w, s) / np.maximum(ndimage.gaussian_filter(w, s), 1e-4)


def lum(rgb):
    return 0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]


def edge_frame(rgba, a_wu, nrm):
    """Расстояние до внутреннего края (ед.), номер ближайшей станции края и
    знак (внутри ткани / снаружи) для каждого текселя."""
    K, TT = _tex()
    H, W = rgba.shape[:2]
    e = (np.asarray(a_wu, float) - TT) / K
    line = np.zeros((H, W), np.uint8)
    cv2.polylines(line, [np.round(e).astype(np.int32)], False, 1, 1)
    d = ndimage.distance_transform_edt(line == 0) * K
    yy, xx = np.mgrid[0:H, 0:W]
    near = d < 60
    lab = np.full((H, W), -1, int)
    ys, xs = np.nonzero(near)
    lab[ys, xs] = cKDTree(e).query(np.stack([xs, ys], 1))[1]
    return e, d, lab


def zones(rgba, s, g, cuff, d, lab):
    """Где поправка запрещена: кайма силуэта (кроме самого края), круг шапки,
    подгибка у силуэта, всё вне ткани."""
    K, TT = _tex()
    al = rgba[..., 3]
    H, W = al.shape
    solid = al > 0.9
    solid[:SOLID_Y] = False
    rim = ndimage.distance_transform_edt(al > 0.5) < RIM_PX
    ax = (np.array(g['axis'][s], float) - TT) / K
    yy, xx = np.mgrid[0:H, 0:W]
    cap = np.hypot(xx - ax[0], yy - ax[1]) * K < g['r_cap'][s] + CAP_PAD
    hem = cuff & (ndimage.distance_transform_edt(al > 0.5) < HEM_PX)
    keep = (rim & (d >= 3.0)) | cap | ~solid | (lab < 0) | hem
    return solid, keep, cap, hem


def band_clean(rgba, s, g, a_wu, nrm, cuff, seed=5, log=None):
    """Рукав (RGBA 0..1) с расправленной полосой у внутреннего края. → RGBA."""
    rgb, al = rgba[..., :3], rgba[..., 3]
    H, W = al.shape
    e, d, lab = edge_frame(rgba, a_wu, nrm)
    solid, keep, cap, hem = zones(rgba, s, g, cuff, d, lab)
    w = solid.astype(float)
    low = lowpass(rgb, w, 5.0)
    ref = np.full((len(e), 3), np.nan)
    for k in range(len(e)):
        m = (lab == k) & (d >= D_REF[0]) & (d <= D_REF[1]) & solid
        if m.sum() > 5:
            ref[k] = np.median(low[m], 0)
    ok = np.isfinite(ref[:, 0])
    for c in range(3):
        ref[:, c] = np.interp(np.arange(len(e)), np.flatnonzero(ok), ref[ok, c])
    ref = ndimage.uniform_filter1d(ref, 5, axis=0, mode='nearest')
    tgt = ref[np.maximum(lab, 0)] - GRAD * np.maximum(0, D_FLAT - d)[..., None]
    dlt = tgt - low
    # поправка — цветом, яркость в пределах [DL_MIN; DL_MAX] (вектор целиком:
    # умножение RGB давало у угла манжеты насыщенно-синее пятно)
    dl = lum(dlt)
    sc = np.where(dl > DL_MAX, DL_MAX / np.maximum(dl, 1e-6), np.where(dl < DL_MIN, DL_MIN / np.minimum(dl, -1e-6), 1.0))
    dlt = dlt * sc[..., None]
    t = np.clip((d - D_REF[0]) / (D_REF[1] - D_REF[0]), 0, 1)
    fade = 1 - t * t * (3 - 2 * t)
    wgt = ndimage.gaussian_filter(fade * (~keep), 2.0) * (~keep)
    out = rgba.copy()
    out[..., :3] = np.clip(rgb + dlt * wgt[..., None], 0, 1)
    # тонкие тёмные линии складки (2–4 px) — лоскутами своей ткани
    # (на размытой σ 1,6 px яркости: рубчик вязки — период 4–5 px — линией не
    # считается, иначе лоскуты заменяли бы весь рубчик полосы)
    L2 = cv2.GaussianBlur((lum(out[..., :3]) * 255).astype(np.float32), (0, 0), LINE_SIGMA)
    ker = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (LINE_KER, LINE_KER))
    bth = cv2.morphologyEx(L2, cv2.MORPH_CLOSE, ker) - L2
    cand = (bth > LINE_T) & solid & (d >= BAND_LINE[0]) & (d <= BAND_LINE[1]) & ~keep
    n_, lb, stt, _ = cv2.connectedComponentsWithStats(cand.astype(np.uint8), connectivity=8)
    lm = np.zeros_like(cand)
    for i in range(1, n_):
        if max(stt[i, 2], stt[i, 3]) >= LINE_LEN and stt[i, 4] >= LINE_AREA:
            lm |= lb == i
    lm = cv2.dilate(lm.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
    n_line = int(lm.sum())
    if n_line:
        import knit
        light = lowpass(out[..., :3], w * (~lm), 4.0)              # свет без линии
        hf = out[..., :3] - lowpass(out[..., :3], w, 4.0)
        src = solid & ~keep & (d >= 25) & ~cap & ~cuff
        src = ndimage.binary_erosion(src, iterations=2)
        src = knit.local_source(src, lm, reach=160, min_px=8000)
        dom = cv2.dilate(lm.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & solid
        q, _ = knit.quilt(hf, dom, src, seed=seed, valid=solid & ~dom)
        q = knit.match_amplitude(q, hf, solid & ~dom, dom)
        rep = np.clip(light + q, 0, 1)
        wl = ndimage.gaussian_filter(dom.astype(float), 1.0) * (~keep)
        out[..., :3] = out[..., :3] * (1 - wl[..., None]) + rep * wl[..., None]
    if log is not None:
        log.update(px=int((wgt > 0.02).sum()), line_px=n_line, dl_max=round(float(dl.max() * 255), 1))
    return out


def overlay(clean, s, g, a_wu, nrm, cuff):
    """Рисунок накладки (RGBA 0..1, тот же холст): расчищенная полоса, у края
    отражение по нормали, сплошная; за силуэтом вдоль края — OUT_PX px
    отражения через силуэт. Вне полосы — пусто."""
    K, TT = _tex()
    al = clean[..., 3]
    H, W = al.shape
    e, d, lab = edge_frame(clean, a_wu, nrm)
    nn = np.asarray(nrm, float)
    yy, xx = np.mgrid[0:H, 0:W]
    inside = al > 0.5
    out = clean.copy()
    hem = cuff & (ndimage.distance_transform_edt(inside) < HEM_PX)
    ax = (np.array(g['axis'][s], float) - TT) / K
    cap = np.hypot(xx - ax[0], yy - ax[1]) * K < g['r_cap'][s] + CAP_PAD
    # у края: тексель(d) ← тексель(2·MIRROR − d) — вдоль направления от
    # ближайшей точки края (непрерывно, без ступенек между станциями),
    # билинейно
    line = np.zeros((H, W), np.uint8)
    cv2.polylines(line, [np.round(e).astype(np.int32)], False, 1, 1)
    dpx, (ly, lx) = ndimage.distance_transform_edt(line == 0, return_indices=True)
    mir = inside & (d < MIRROR_WU) & (lab > MIRROR_SKIP) & ~hem & ~cap
    mir[:SOLID_Y] = False
    ys, xs = np.nonzero(mir)
    vx, vy = xs - lx[ys, xs], ys - ly[ys, xs]
    dd = dpx[ys, xs]
    m_px = MIRROR_WU / K
    small = dd < 0.75
    nl = nn[lab[ys, xs]]
    sg = np.where(vx * nl[:, 0] + vy * nl[:, 1] < 0, -1.0, 1.0)      # снаружи линии края — к ней
    ux = np.where(small, nl[:, 0], sg * vx / np.maximum(dd, 1e-6))
    uy = np.where(small, nl[:, 1], sg * vy / np.maximum(dd, 1e-6))
    sd = np.where(small, 0.0, sg * dd)
    sx = lx[ys, xs] + ux * (2 * m_px - sd)
    sy = ly[ys, xs] + uy * (2 * m_px - sd)
    out[ys, xs, :3] = _sample(clean[..., :3], sx, sy)
    # сплошная в полосе (ткань сама пропускает 1,2–2,4 %), к краю полосы — как была
    t = np.clip((d - (BAND_WU - 10)) / 8.0, 0, 1)
    f = (1 - t * t * (3 - 2 * t)) * (lab >= 0)
    f[:SOLID_Y] = 0
    f = np.where(hem | cap, 0.0, f)
    a_new = np.where(al > 0.9, al + (1 - al) * f, al)
    # за силуэтом вдоль края (кроме подгибки и шапки) — сплошная полоса OUT_PX
    dout = ndimage.distance_transform_edt(~inside)
    ext = (~inside) & (dout <= OUT_PX) & (d < 2.5) & (lab > CORNER_ST) & ~cap & \
        ~cv2.dilate(cuff.astype(np.uint8), np.ones((2 * HEM_PX + 1,) * 2, np.uint8)).astype(bool)
    ext[:SOLID_Y] = False
    # цвет за силуэтом — отражение через край силуэта (вязка продолжается;
    # ближайший цвет давал штрихи поперёк края)
    _, (iy, ix) = ndimage.distance_transform_edt(~inside, return_indices=True)
    ys, xs = np.nonzero(ext)
    out[ys, xs, :3] = _sample(out[..., :3], 2.0 * ix[ys, xs] - xs, 2.0 * iy[ys, xs] - ys)
    a_new = np.where(ext, 1.0, a_new)
    # у угла манжеты и у подгибки мягкий край накладка не повторяет: поверх
    # того же края рукава полупрозрачная бахрома в два слоя гуще — на 8–19°
    # у подмышки рос «зуб» (`checks.armpit_defects`); край там закрывают
    # первые столбцы ластовицы (`paws_rig.GUSSET_OVER`)
    near_cuff = cv2.dilate(cuff.astype(np.uint8), np.ones((2 * HEM_PX + 1,) * 2, np.uint8)).astype(bool)
    soft = (al < 0.9) & ~ext & (((lab >= 0) & (lab <= CORNER_ST)) | near_cuff)
    a_new = np.where(soft, 0.0, a_new)
    out[..., 3] = a_new
    return out


def _sample(img, sx, sy):
    """Билинейная выборка img (H×W×C) в точках (sx, sy) px."""
    H, W = img.shape[:2]
    sx = np.clip(sx, 0, W - 1.001)
    sy = np.clip(sy, 0, H - 1.001)
    x0, y0 = np.floor(sx).astype(int), np.floor(sy).astype(int)
    fx, fy = (sx - x0)[:, None], (sy - y0)[:, None]
    return (img[y0, x0] * (1 - fx) * (1 - fy) + img[y0, x0 + 1] * fx * (1 - fy) +
            img[y0 + 1, x0] * (1 - fx) * fy + img[y0 + 1, x0 + 1] * fx * fy)


def boost(rgba, gusset, front):
    """Мелкая вязка ластовицы (полоса σ 0,8–2,5 px) — с силой переда (не
    больше BOOST_MAX): лоскуты из гладкой части рукава и свет σ 10 делали
    ластовицу самой мягкой зоной кадра. gusset — маска ластовицы (развёртка),
    front — основное тело переда (источник силы). → RGBA, k."""
    rgb = rgba[..., :3]
    al = rgba[..., 3]
    L = lum(rgb)

    def band(X):
        return cv2.GaussianBlur(X, (0, 0), 0.8) - cv2.GaussianBlur(X, (0, 0), 2.5)

    def band_w(X, m):
        n1 = cv2.GaussianBlur(X * m, (0, 0), 0.8) / np.maximum(cv2.GaussianBlur(m, (0, 0), 0.8), 1e-3)
        n2 = cv2.GaussianBlur(X * m, (0, 0), 2.5) / np.maximum(cv2.GaussianBlur(m, (0, 0), 2.5), 1e-3)
        return n1 - n2
    solid = cv2.erode((al > 0.94).astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
    bL = band(L.astype(np.float32))
    fr, gu = solid & front, solid & gusset
    if not fr.any() or not gu.any():
        return rgba, 1.0
    k = float(np.clip(bL[fr].std() / max(bL[gu].std(), 1e-6), 1.0, BOOST_MAX))
    inner = cv2.erode(((al > 0.99) & gusset).astype(np.uint8), np.ones((9, 9), np.uint8)).astype(float)
    w = ndimage.gaussian_filter(inner, 2.0) * inner
    m = (al > 0.5).astype(np.float32)
    out = rgba.copy()
    for c in range(3):
        out[..., c] = np.clip(rgb[..., c] + (k - 1) * band_w(rgb[..., c].astype(np.float32), m) * w, 0, 1)
    return out, k
