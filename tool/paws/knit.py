"""Вязка кофты для скрытых в покое зон — «лоскутное шитьё» (image quilting,
Efros–Freeman) мелкой фактуры своей же ткани (fix_boy 30.11).

Зачем. Шаг А1 заполнял скрытое (бок до C_s, плечо под шапкой) сдвигом
полос ткани по 24 px, а расправленная кофта (`crease.flatten`) — плиткой
одного куска 48×48: на поднятой руке это читалось заплатками — прямые швы
блоков, вертикальная штриховка, светлая полоса вдоль бывшего края рукава.
Здесь фактура (высокие частоты, σ = 4 px) набирается из видимой чистой
ткани кусками 30×30 px с перекрытием 10 px: каждый следующий кусок
выбирается так, чтобы в перекрытии совпасть с уже положенным и с
настоящей тканью вокруг (сумма квадратов разностей), и вшивается мягко.
Крупный свет — продолжение своего (`smooth_light`). Ничего не генерируется
— только своя ткань."""
import numpy as np
from scipy import ndimage

PATCH, OVERLAP = 30, 10
CANDIDATES = 400
SIGMA_HF = 4.0


def blur_norm(x, w, s):
    if x.ndim == 3:
        return np.dstack([blur_norm(x[..., c], w, s) for c in range(x.shape[2])])
    num = ndimage.gaussian_filter(x * w, s)
    den = ndimage.gaussian_filter(w.astype(float), s)
    return num / np.maximum(den, 1e-6)


def split(rgb, known):
    """Крупный свет и фактура: lf — размытие по известной ткани (σ 4 px)."""
    lf = blur_norm(rgb, known.astype(float), SIGMA_HF)
    return lf, rgb - lf


def smooth_light(lf, known, domain, s=14.0):
    """Свет в domain — гладкое продолжение известного (размытие с весами,
    дальше — расширение ближайшим и сглаживание)."""
    w = known & ~domain
    big = blur_norm(lf, w.astype(float), s)
    den = ndimage.gaussian_filter(w.astype(float), s)
    far = den < 0.02
    if far.any():
        _, (iy, ix) = ndimage.distance_transform_edt(far, return_indices=True)
        big = big[iy, ix]
        big = blur_norm(big, np.ones(far.shape), s)
    return np.where(domain[..., None], big, lf)


def continue_light(lf, known, domain):
    """Свет в domain — непрерывное продолжение края (уравнение Лапласа,
    `cv2.inpaint`, Навье–Стокс) и лёгкое сглаживание: у края зоны свет тот
    же, что у видимой ткани рядом (тень у края рукава уходит под руку, а не
    обрывается прямой линией), вглубь — плавно."""
    import cv2
    hole = (domain | ~known).astype(np.uint8)
    img = np.clip(np.round(lf * 255), 0, 255).astype(np.uint8)
    out = cv2.inpaint(img, hole, 12, cv2.INPAINT_NS).astype(np.float64) / 255
    sm = blur_norm(out, np.ones(domain.shape), 5.0)
    d = ndimage.distance_transform_edt(domain)
    k = np.clip((d - 2) / 12, 0, 1)[..., None]                # у края — как есть, вглубь — сглажено
    res = out * (1 - k) + sm * k
    return np.where(domain[..., None], res, lf)


def quilt(hf, domain, source, seed=0, patch=PATCH, overlap=OVERLAP, cand=CANDIDATES, valid=None):
    """Фактура hf (H×W×3) в domain набирается кусками из source (маска, где
    кусок patch×patch целиком внутри source). valid — где hf известна вне
    domain (по умолчанию ~domain): перекрытия сверяются и с ней.
    → новая hf (вне domain — прежняя)."""
    rng = np.random.default_rng(seed)
    H, W = domain.shape
    valid = (~domain) if valid is None else valid
    out = hf.copy()
    have = valid.copy().astype(float)            # где уже есть фактура (вес)
    # допустимые левые верхние углы кусков-источников
    ok = ndimage.minimum_filter(source.astype(np.uint8), size=patch, origin=-(patch // 2)) > 0
    ys, xs = np.nonzero(ok[:H - patch, :W - patch])
    if not len(ys):
        raise ValueError('нет чистой ткани для источника')
    step = patch - overlap
    by, bx = np.nonzero(domain)
    y0, y1, x0, x1 = by.min(), by.max(), bx.min(), bx.max()
    n = 0
    ramp = np.minimum(1.0, (np.arange(patch) + 1) / (overlap + 1))
    for ty in range(max(0, y0 - overlap), y1 + 1, step):
        for tx in range(max(0, x0 - overlap), x1 + 1, step):
            ty_, tx_ = min(ty, H - patch), min(tx, W - patch)
            dm = domain[ty_:ty_ + patch, tx_:tx_ + patch]
            if not dm.any():
                continue
            hw = have[ty_:ty_ + patch, tx_:tx_ + patch]
            tgt = out[ty_:ty_ + patch, tx_:tx_ + patch]
            pick = rng.integers(0, len(ys), cand)
            best, cost = None, None
            msk = hw[..., None]
            if hw.sum() > 0:
                costs = []
                for i in pick:
                    src = hf[ys[i]:ys[i] + patch, xs[i]:xs[i] + patch]
                    costs.append(float((((src - tgt) ** 2) * msk).sum()))
                costs = np.array(costs)
                order = np.argsort(costs)[:5]
                k = pick[order[rng.integers(0, len(order))]]
            else:
                k = pick[0]
            src = hf[ys[k]:ys[k] + patch, xs[k]:xs[k] + patch]
            # вес нового куска: мягко входит со сторон, где уже есть фактура
            wy = np.ones(patch)
            wx = np.ones(patch)
            if have[ty_:ty_ + overlap, tx_:tx_ + patch].mean() > 0.3:
                wy = ramp
            if have[ty_:ty_ + patch, tx_:tx_ + overlap].mean() > 0.3:
                wx = ramp
            wnew = np.minimum.outer(wy, wx)
            wnew = np.where(hw > 0, wnew, 1.0)
            blend = tgt * (1 - wnew[..., None]) + src * wnew[..., None]
            sel = dm
            out[ty_:ty_ + patch, tx_:tx_ + patch][sel] = blend[sel]
            have[ty_:ty_ + patch, tx_:tx_ + patch][sel] = 1.0
            n += 1
    return out, n


def local_source(source, domain, reach=120, min_px=20000):
    """Источник поближе к зоне (в reach px): рубчик и ворс там те же —
    кусок сверяется с соседней тканью, а не с тканью другого места."""
    near = ndimage.distance_transform_edt(~domain) <= reach
    loc = source & near
    return loc if loc.sum() >= min_px else source


def match_amplitude(hf_new, hf_known, known, domain, s=12.0):
    """Сила фактуры в зоне — как у ткани рядом (СКО в окне σ = s)."""
    e_known = blur_norm((hf_known ** 2).sum(-1), known.astype(float), s)
    e_new = blur_norm((hf_new ** 2).sum(-1), domain.astype(float), s)
    den = ndimage.gaussian_filter(known.astype(float), s)
    far = den < 0.02
    if far.any():
        _, (iy, ix) = ndimage.distance_transform_edt(far, return_indices=True)
        e_known = e_known[iy, ix]
    k = np.clip(np.sqrt(e_known / np.maximum(e_new, 1e-8)), 0.6, 1.8)
    return np.where(domain[..., None], hf_new * k[..., None], hf_new)


def clean_source(rgb, alpha, visible, exclude=None, erode=4):
    """Чистая видимая ткань для источника: плотная, видимая, без резких
    перепадов крупного света (складки, швы)."""
    m = (alpha > 0.97) & visible
    if exclude is not None:
        m &= ~exclude
    m = ndimage.binary_erosion(m, iterations=erode)
    lum = rgb.mean(2)
    grad = ndimage.gaussian_gradient_magnitude(lum, 2.5)
    if m.any():
        m &= ~ndimage.binary_dilation(grad > np.percentile(grad[m], 85), iterations=3)
    return m


def flatten(rgba, zones, seed=7):
    """Кофта без тени руки у подмышки и на боку (`crease.flatten`, те же зоны
    и тот же свет), но мелкая фактура в тени и у полупрозрачного края — не
    плиткой одного куска 48×48 (на подъёме — блоки со штриховкой), а
    лоскутным шитьём своей ткани (`quilt`). → {сторона: RGBA 0..1}."""
    rgb, a = rgba[..., :3], rgba[..., 3]
    H, W = a.shape
    lum = rgb.mean(2)
    med = np.median(lum[a > 0.9])
    solid = a > 0.95
    inner = ndimage.binary_erosion(solid, iterations=8)
    good = (inner & (lum > med - 0.06)).astype(float)
    base = np.dstack([_blur(rgb[..., i], 35, good) for i in range(3)])
    low = np.dstack([_blur(rgb[..., i], 13, a) for i in range(3)])
    detail = (rgb - low) * inner[..., None]
    dark = np.clip((med - 0.1 - _blur(lum, 3, a)) / 0.1, 0, 1)
    # в тени вязка своя, только слабее — сила как у светлой ткани рядом;
    # лоскуты — только у полупрозрачного края, где своей нет
    shade = inner & (dark > 0.01)
    if shade.any():
        detail = match_amplitude(detail, detail, inner & (dark <= 0.01), shade)
    use = (1 - inner).astype(np.float64)
    yy, xx = np.mgrid[0:H, 0:W]
    zone_all = np.zeros_like(a)
    masks = {}
    for side, zs in zones.items():
        hard = np.zeros(a.shape, bool)
        for cx, cy, rx, ry in zs:
            hard |= np.hypot((xx - cx) / rx, (yy - cy) / ry) <= 1.1
        # край зоны мягкий и широкий (σ 10 px): расправленная ткань светлее
        # кофты в тени руки, и узкий край читался полосой (fix_boy)
        m = np.clip(ndimage.gaussian_filter(hard.astype(np.float64), 10.0) * 1.6, 0, 1)
        masks[side] = m
        zone_all = np.maximum(zone_all, m)
    # где своей вязки нет (тень, край) — лоскуты чистой ткани
    dom = (use > 0.02) & (zone_all > 0) & (a > 0.01)
    src = inner & (dark < 0.01) & (zone_all <= 0)
    src &= ndimage.binary_erosion(src, iterations=2)
    q = detail
    if dom.any() and src.any():
        q, _ = quilt(detail, dom, src, seed=seed, valid=inner & (use < 0.02))
    detail = detail * (1 - use[..., None]) + q * use[..., None]
    flat = np.clip(base + detail, 0, 1)
    out = {}
    for side, m in masks.items():
        al = m * np.clip(a * 3, 0, 1)
        out[side] = np.dstack([flat * (al > 0)[..., None], al])
    return out


def _blur(x, s, w):
    return ndimage.gaussian_filter(x * w, s) / np.maximum(ndimage.gaussian_filter(w, s), 1e-4)
