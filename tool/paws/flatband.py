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
  28–36 ед.), мягкий спад 0,45/255 на ед. к низу руки; тёмные линии
  складки — лоскутами своей ткани (`knit.quilt`) со светом без линии, в
  три прохода (`_mend_lines`): тонкие линии, мягкие следы дуги «диска»,
  тёмные пятна у самого края. Кайма силуэта, круг шапки — как были;
  полоса манжеты у внутреннего края расправляется вместе с полосой выше
  (правка по проверке 01.12: у угла оставалась тёмная плашка излома с
  прямыми краями), низ подгибки защищён плавно (`hem_guard`). На всей
  полосе манжеты (`cuff_guard`, вторая проверка 01.12: залатанная и
  отражённая манжета была плоской и мутной) — только низкие частоты и не
  выше цели: строчка подгибки, её кромка и рубчик своей резкости;
- `overlay` — рисунок накладки `sleeve_flat_<s>_img` (копия полосы в
  пустом месте той же картинки, треугольники переда у края): у края выше
  манжеты — отражение по нормали (кайма края не видна, цвет окном
  Ланцоша), сплошная (α = 1), у низа подгибки — плавно прежняя.
  Прозрачность накладки ставят клипы лестницы: 0 в покое, 1 с P30
  (`arm_clips.ladder_opacity`);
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
DL_MAX, DL_MIN = 90 / 255, -8 / 255      # поправка по яркости: светлее / темнее не больше
LINE_T = 6.0             # L: порог тонкой тёмной линии (закрытие 13×13 минус L, σ 1,6 px)
LINE_SIGMA, LINE_KER = 1.6, 13
LINE_LEN, LINE_AREA = 25, 40     # px: линия складки — длинная (рубчик короче)
BAND_LINE = (6.0, 24.0)  # ед.: где ищем линии складки
SOFT_SIGMA, SOFT_KER, SOFT_T = 2.5, 21, 5.0     # мягкие следы дуги «диска» (второй проход)
SOFT_LEN, SOFT_AREA = 20, 60
BAND_SOFT = (4.0, 30.0)
SPOT_T, SPOT_AREA = 12.0, 30                    # тёмные пятна у самого края (третий проход; на манжете — нет)
BAND_SPOT = (3.0, 14.0)
RIM_PX = 7               # px: кайма силуэта не трогается
CAP_PAD = 4.0            # ед.: круг шапки r_cap + CAP_PAD не трогается
HEM_PX = 9               # px: подгибка у нижнего края манжеты не трогается
HEM_RAMP = 6.0           # px: дальше — плавно на нет (без прямых краёв)
HEM_EDGE = 4.0           # ед.: силуэт манжеты дальше от внутреннего края — низ подгибки
HEM_CORNER = (4.0, 14.0)  # ед. от внутреннего края: защита низа подгибки к углу — на нет (без тёмной точки)
CUFF_IN, CUFF_OUT = 8.0, 4.0     # px: манжета без лоскутов и отражения — плавно от CUFF_OUT снаружи до CUFF_IN внутри
SOLID_Y = 900            # px: выше — ластовица (развёртка), не перед
BAND_WU = 40.0           # ед.: накладка — треугольники переда ближе к краю
MIRROR_WU = 6.0          # ед.: у края — отражение по нормали (кайма не видна)
OUT_PX = 3               # px: за силуэтом вдоль края накладка сплошная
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


def edge_frame(rgba, a_wu):
    """Станции внутреннего края (px), расстояние до него (ед.) и номер
    ближайшей станции для каждого текселя (−1 — дальше 60 ед.)."""
    K, TT = _tex()
    H, W = rgba.shape[:2]
    e = (np.asarray(a_wu, float) - TT) / K
    line = np.zeros((H, W), np.uint8)
    cv2.polylines(line, [np.round(e).astype(np.int32)], False, 1, 1)
    d = ndimage.distance_transform_edt(line == 0) * K
    near = d < 60
    lab = np.full((H, W), -1, int)
    ys, xs = np.nonzero(near)
    lab[ys, xs] = cKDTree(e).query(np.stack([xs, ys], 1))[1]
    return e, d, lab


def hem_guard(rgba, cuff, d):
    """Защита подгибки (0…1): у нижнего края манжеты (силуэт подгибки дальше
    HEM_EDGE ед. от внутреннего края) — 1 до HEM_PX px, к HEM_PX + HEM_RAMP
    px плавно 0, к внутреннему краю — на нет (HEM_CORNER). Полоса манжеты
    у внутреннего края не защищена: её тень висящего рукава расправляется
    вместе с полосой выше (замечание проверки 01.12: тёмная плашка излома
    подгибки с прямыми краями у угла манжеты)."""
    inside = rgba[..., 3] > 0.5
    sil = inside & ~ndimage.binary_erosion(inside)
    near_cuff = cv2.dilate(cuff.astype(np.uint8), np.ones((2 * HEM_PX + 1,) * 2, np.uint8)).astype(bool)
    bottom = sil & near_cuff & (d > HEM_EDGE)
    if not bottom.any():
        return np.zeros(inside.shape)
    t = np.clip((ndimage.distance_transform_edt(~bottom) - HEM_PX) / HEM_RAMP, 0, 1)
    # к внутреннему краю защита гаснет: в самом углу тень висящего рукава
    # расправляется, как и выше (вторая проверка 01.12: в правом углу
    # оставалась отдельная тёмная точка)
    u = np.clip((d - HEM_CORNER[0]) / (HEM_CORNER[1] - HEM_CORNER[0]), 0, 1)
    return (1 - t * t * (3 - 2 * t)) * u * u * (3 - 2 * u)


def cuff_guard(cuff):
    """Манжета (0…1): 1 во всей полосе `cuff_<s>_mask`, к её границе плавно
    0 (CUFF_IN px внутрь, CUFF_OUT px наружу). Здесь нет лоскутов и
    отражения у края: строчка подгибки, кромка и рубчик остаются своей
    резкости, свет расправляется только низкими частотами (вторая проверка
    01.12: залатанная и отражённая манжета была плоской и мутной)."""
    inn = ndimage.distance_transform_edt(cuff)
    out = ndimage.distance_transform_edt(~cuff)
    t = np.clip((inn - out + CUFF_OUT) / (CUFF_IN + CUFF_OUT), 0, 1)
    return t * t * (3 - 2 * t)


def zones(rgba, s, g, cuff, d, lab):
    """Где поправка запрещена: кайма силуэта (кроме самого края и манжеты),
    круг шапки, всё вне ткани; и плавная защита подгибки (`hem_guard`)."""
    K, TT = _tex()
    al = rgba[..., 3]
    H, W = al.shape
    solid = al > 0.9
    solid[:SOLID_Y] = False
    rim = ndimage.distance_transform_edt(al > 0.5) < RIM_PX
    near_cuff = cv2.dilate(cuff.astype(np.uint8), np.ones((2 * HEM_PX + 1,) * 2, np.uint8)).astype(bool)
    ax = (np.array(g['axis'][s], float) - TT) / K
    yy, xx = np.mgrid[0:H, 0:W]
    cap = np.hypot(xx - ax[0], yy - ax[1]) * K < g['r_cap'][s] + CAP_PAD
    guard = hem_guard(rgba, cuff, d)
    keep = (rim & (d >= 3.0) & ~near_cuff) | cap | ~solid | (lab < 0)
    return solid, keep, cap, guard, cuff_guard(cuff)


def band_clean(rgba, s, g, a_wu, cuff, seed=5, log=None):
    """Рукав (RGBA 0..1) с расправленной полосой у внутреннего края. → RGBA."""
    rgb, al = rgba[..., :3], rgba[..., 3]
    H, W = al.shape
    e, d, lab = edge_frame(rgba, a_wu)
    solid, keep, cap, guard, cg = zones(rgba, s, g, cuff, d, lab)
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
    wgt = ndimage.gaussian_filter(fade * (~keep), 2.0) * (~keep) * (1 - guard)
    # на манжете (без отражения у края) светлая кромка подгибки уже светла:
    # поднимаем только до цели — по свету, сглаженному σ 1,5 px (вязка не
    # в счёт), иначе кромка выходила белой нитью вдоль края
    room = lum(tgt) - lum(lowpass(rgb, w, 1.5))
    rise = lum(dlt) * wgt
    kk = np.where(rise > 1e-4, np.clip(room / np.maximum(rise, 1e-4), 0, 1), 1.0)
    kk = ndimage.gaussian_filter(kk, 1.0)
    wgt = wgt * (1 - cg * (1 - kk))
    out = rgba.copy()
    out[..., :3] = np.clip(rgb + dlt * wgt[..., None], 0, 1)
    # тонкие тёмные линии складки (2–4 px) — лоскутами своей ткани
    # (на размытой σ 1,6 px яркости: рубчик вязки — период 4–5 px — линией не
    # считается, иначе лоскуты заменяли бы весь рубчик полосы); вторым
    # проходом — мягкие следы дуги «диска» (σ 2,5 px, слабее и шире; у
    # манжеты не ищем — там шов подгибки), третьим — сильные тёмные пятна у
    # самого края (остаток тени висящего рукава над манжетой), любой формы.
    # На самой манжете (`cuff_guard`) лоскутов нет ни в одном проходе
    near_cuff = cv2.dilate(cuff.astype(np.uint8), np.ones((2 * HEM_PX + 1,) * 2, np.uint8)).astype(bool)
    n_line = 0
    for k, (sig, ker, thr, ln, ar, band, excl) in enumerate((
            (LINE_SIGMA, LINE_KER, LINE_T, LINE_LEN, LINE_AREA, BAND_LINE, None),
            (SOFT_SIGMA, SOFT_KER, SOFT_T, SOFT_LEN, SOFT_AREA, BAND_SOFT, near_cuff),
            (SOFT_SIGMA, SOFT_KER, SPOT_T, 0, SPOT_AREA, BAND_SPOT, None))):
        n_line += _mend_lines(out, w, solid, keep, cap, cuff, guard, cg, d, sig, ker, thr, ln, ar, band, excl, seed + k)
    if log is not None:
        log.update(px=int((wgt > 0.02).sum()), line_px=n_line, dl_max=round(float(dl.max() * 255), 1))
    return out


def _mend_lines(out, w, solid, keep, cap, cuff, guard, cg, d, sig, ker, thr, ln, ar, band, excl, seed):
    """Тёмные линии полосы (black-hat на размытой σ яркости выше thr,
    компонента длиной от ln px и площадью от ar px, в полосе band ед.) —
    лоскутами своей ткани (`knit.quilt`) со светом без линии. Меняет out на
    месте. → число заменённых px."""
    L2 = cv2.GaussianBlur((lum(out[..., :3]) * 255).astype(np.float32), (0, 0), sig)
    kk = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (ker, ker))
    bth = cv2.morphologyEx(L2, cv2.MORPH_CLOSE, kk) - L2
    cand = (bth > thr) & solid & (d >= band[0]) & (d <= band[1]) & ~keep & (guard < 0.5) & (cg < 0.5)
    if excl is not None:
        cand &= ~excl
    n_, lb, stt, _ = cv2.connectedComponentsWithStats(cand.astype(np.uint8), connectivity=8)
    lm = np.zeros_like(cand)
    for i in range(1, n_):
        if max(stt[i, 2], stt[i, 3]) >= ln and stt[i, 4] >= ar:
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
        wl = ndimage.gaussian_filter(dom.astype(float), 1.0) * (~keep) * (1 - guard) * (1 - cg)
        out[..., :3] = out[..., :3] * (1 - wl[..., None]) + rep * wl[..., None]
    return n_line


def overlay(clean, s, g, a_wu, nrm, cuff):
    """Рисунок накладки (RGBA 0..1, тот же холст): расчищенная полоса, у края
    отражение по нормали, сплошная; за силуэтом вдоль края — OUT_PX px
    отражения через силуэт. У нижнего края подгибки — плавно как было
    (`hem_guard`). Вне полосы — пусто."""
    K, TT = _tex()
    al = clean[..., 3]
    H, W = al.shape
    e, d, lab = edge_frame(clean, a_wu)
    nn = np.asarray(nrm, float)
    yy, xx = np.mgrid[0:H, 0:W]
    inside = al > 0.5
    out = clean.copy()
    guard = hem_guard(clean, cuff, d)
    cg = cuff_guard(cuff)
    ax = (np.array(g['axis'][s], float) - TT) / K
    cap = np.hypot(xx - ax[0], yy - ax[1]) * K < g['r_cap'][s] + CAP_PAD
    # у края: тексель(d) ← тексель(2·MIRROR − d) — вдоль направления от
    # ближайшей точки края (непрерывно, без ступенек между станциями),
    # билинейно; у подгибки — с весом (1 − защита) в точке и в источнике
    line = np.zeros((H, W), np.uint8)
    cv2.polylines(line, [np.round(e).astype(np.int32)], False, 1, 1)
    dpx, (ly, lx) = ndimage.distance_transform_edt(line == 0, return_indices=True)
    mir = inside & (d < MIRROR_WU) & (lab >= 0) & (guard < 1) & (cg < 1) & ~cap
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
    wm = ((1 - guard[ys, xs]) * (1 - cg[ys, xs]) * (1 - _sample(guard[..., None], sx, sy)[:, 0]))[:, None]
    out[ys, xs, :3] = clean[ys, xs, :3] * (1 - wm) + _sample_sharp(clean[..., :3], sx, sy) * wm
    # сплошная в полосе (ткань сама пропускает 1,2–2,4 %), к краю полосы — как была
    t = np.clip((d - (BAND_WU - 10)) / 8.0, 0, 1)
    f = (1 - t * t * (3 - 2 * t)) * (lab >= 0) * (1 - guard)
    f[:SOLID_Y] = 0
    f = np.where(cap, 0.0, f)
    a_new = np.where(al > 0.9, al + (1 - al) * f, al)
    # за силуэтом вдоль края (кроме манжеты и шапки) — сплошная полоса OUT_PX.
    # У манжеты её нет: угол манжеты — это угол подмышки, и полоса при
    # неполной прозрачности накладки (7–20°) давала там «зубы» силуэта
    dout, (iy, ix) = ndimage.distance_transform_edt(~inside, return_indices=True)
    near_cuff = cv2.dilate(cuff.astype(np.uint8), np.ones((2 * HEM_PX + 1,) * 2, np.uint8)).astype(bool)
    ext = (~inside) & (dout <= OUT_PX) & (d < 2.5) & (lab >= 0) & ~cap & ~near_cuff
    ext[:SOLID_Y] = False
    # цвет за силуэтом — отражение через край силуэта (вязка продолжается;
    # ближайший цвет давал штрихи поперёк края)
    ys, xs = np.nonzero(ext)
    out[ys, xs, :3] = _sample_sharp(out[..., :3], 2.0 * ix[ys, xs] - xs, 2.0 * iy[ys, xs] - ys)
    a_new = np.where(ext, 1.0, a_new)
    out[..., 3] = a_new
    return out


def _sample_sharp(img, sx, sy):
    """Выборка цвета img (H×W×3) в точках (sx, sy) px окном Ланцоша 8×8:
    билинейная на дробных сдвигах отражения мылила вязку у края (вторая
    проверка 01.12: полоса у края на 106–110° мягче ткани рядом)."""
    H, W = img.shape[:2]
    mx = np.clip(sx, 0, W - 1).astype(np.float32)[:, None]
    my = np.clip(sy, 0, H - 1).astype(np.float32)[:, None]
    r = cv2.remap(img.astype(np.float32), mx, my, cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_REPLICATE)
    return np.clip(r.reshape(len(sx), -1), 0, 1)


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
