"""Ластовица подмышки мальчика (замечание заказчика 30.11: «когда лапку
поднимает… очень узко внизу… она должна быть одного размера… как минимум от
плеча идти»; план, п. 1.8, 2.2, 2.8).

Зачем. Рукав покоя — конус: у шапки 31–55 ед., у подгибки 120. Ось плеча A —
на верху плеча, манжета и лапа ходят поворотом вокруг неё (решения 29.11),
поэтому повёрнутый жёстко рукав выходит из точки у шапки. Сделать корень
шириной руки одним растяжением рукава нельзя: нижний край поднятой руки (от
подгибки до подмышки) у рукава покоя — 4 ед. (подгибка упирается в угол P),
ткань под рукой «в складке»; изгиб конуса шириной ~100 ед. на угол θ даёт
разницу длин волокон w·θ ≈ 100 ед. на длине руки ~100 ед. — растяжение
±40–50 % (предел плана 1,15; замеры — `wide_shoulder/NOTES.md`).

Что делается. Ткань подмышки — ластовица, как у настоящей кофты: новые точки
и треугольники в той же сетке `sleeve_<s>_img`.
- Столбцы — вдоль внутреннего края рукава (от верха подгибки до шапки), ряды
  — от края рукава к нижнему контуру поднятой руки. В покое каждая точка
  столбца стоит в своей точке края, и треугольник лежит между двумя
  столбцами, т. е. в нём не больше двух разных точек: площадь 0 — в покое и в
  утверждённых клипах (там ключей нет) ластовицы нет ни в одном пикселе.
  Веса — как у рукава в той же точке (тот же `weights_for`), поэтому она и
  ходит с краем.
- Треугольники ластовицы — первыми: перед рукава рисуется поверх, мягкий край
  рукава ложится на неё (шов, как у настоящего рукава).
- Текстура — в той же картинке рукава, над рукавом (там пусто): развёртка —
  форма ластовицы на P100 в системе руки покоя (вязка лежит так же, как у
  рукава), вязка — лоскуты своей ткани рукава (`knit.quilt`), свет —
  продолжение края рукава (`knit.continue_light`).
- Ключи формы (`arm_keys`): ряд 0 — под краем рукава (на 1,5 ед. внутрь),
  внешний ряд скользит по нижнему контуру руки: от верха подгибки
  параллельно верхнему контуру руки до бока C_s (подмышка P'(θ)),
  скругление 10 ед., дальше вдоль C_s на 2,5 ед. внутрь кофты; середина —
  ARAP к развёртке с пределом растяжений плана.
"""
import json
import math
import os

import cv2
import numpy as np
from scipy import ndimage

HEM = 0.0            # ед.: начало — у внутреннего угла манжеты (по краю от него)
PRE = 2.5            # ед.: и столько назад, по подгибке за угол (просвет у лапы в углу)
HEM_OUT = 3.0        # ед.: начало нижнего контура — за угол манжеты к лапе (зубчатый край подгибки у угла)
STEP = 3.0           # ед.: шаг столбцов вдоль края
ROWS = 10            # рядов (ряд 0 — край рукава)
CAP_PAD = 3.0        # край кончается у круга шапки r_cap + CAP_PAD
INSET = 6.0          # ед.: ряд 0 — внутри рукава (ластовица поверх края рукава, прозрачность — плавно)
EXTRA = 2.5          # ед.: у начала нижний контур — снаружи края рукава (закрыт зубчатый край у угла манжеты)
FEATHER = 2.0        # ед.: от ряда 0 прозрачность 0 → 1 (ткань там — сам рукав, без края)
RIM_PX = 7.0         # px: край рукава (кайма, светлая «губа», зубцы) — не берётся, вязка и свет продолжаются
DELTA = 2.5          # ед.: вдоль бока — внутрь кофты (бок C_s закрыт тканью)
FILLET = 14.0        # ед.: скругление подмышки (мягкая дуга ткани, не угол)
THETA_REF = 110.0    # развёртка — форма на этом угле (P110: ластовица раскрыта больше всего)
TILT = 8.0           # °: нижний контур — от оси руки на столько к верхнему контуру (решение 30.11:
                     # подмышка повыше — 615–630 на 80–110°, рука читается одной трубой; 13° — «крыло»)
SHIFT_PX = (0.0, -700.0)   # развёртка в картинке рукава — над рукавом
EDGE_PX = 1.5        # мягкий край, px текстуры
META = 'paws_underarm.json'
K = 0.6298           # ед. на px


# --- граница рукава ------------------------------------------------------------------------
def boundary_order(P, tri, scale=8.0):
    """Граничные вершины сетки в порядке обхода внешнего контура (по растру)."""
    lo = P.min(0) - 5
    Q = (P - lo) * scale
    H, W = int(Q[:, 1].max() + 20), int(Q[:, 0].max() + 20)
    m = np.zeros((H, W), np.uint8)
    for t in tri:
        cv2.fillPoly(m, [np.round(Q[t] * 4).astype(np.int32)], 1, shift=2)
    cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(cs, key=len)[:, 0, :].astype(float) / scale + lo
    cnt = {}
    for t in tri:
        for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            e = (min(a, b), max(a, b))
            cnt[e] = cnt.get(e, 0) + 1
    bv = np.array(sorted({int(v) for e, n in cnt.items() if n == 1 for v in e}))
    from scipy.spatial import cKDTree
    d, idx = cKDTree(c).query(P[bv])
    keep = d < 1.0
    bv, idx = bv[keep], idx[keep]
    return bv[np.argsort(idx, kind='stable')]


def _smooth(poly, n=7):
    return np.stack([ndimage.uniform_filter1d(poly[:, k], n, mode='nearest') for k in range(2)], -1)


def arclen(poly):
    return np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(poly, axis=0).T))])


def at_len(poly, s):
    L = arclen(poly)
    s = np.clip(np.asarray(s, float), 0, L[-1])
    k = np.clip(np.searchsorted(L, s, side='right') - 1, 0, len(poly) - 2)
    t = (s - L[k]) / np.maximum(L[k + 1] - L[k], 1e-12)
    return poly[k] + (poly[k + 1] - poly[k]) * t[..., None]


def resample(poly, step):
    L = arclen(poly)
    n = max(2, int(round(L[-1] / step)) + 1)
    return at_len(poly, np.linspace(0, L[-1], n))


def alpha_contour(alpha, open_px=4):
    """Видимый край рукава покоя (ед.): контур маски α > 0,5 после открытия
    кругом open_px (тонкие прозрачные зубцы и петли края сетки у P — долой)."""
    m = (alpha > 0.5).astype(np.uint8)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * open_px + 1, 2 * open_px + 1))
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, k)
    cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(cs, key=len)[:, 0, :].astype(float) + 0.5
    return c * K + np.array([85.9289, -149.3001])


def chains(P, tri, g, s, contour=None):
    """Внутренний и наружный края рукава покоя (ед.): от концов манжеты прочь от
    неё — до круга шапки. contour — видимый край (`alpha_contour`) вместо края
    сетки. → (внутренний, наружный)."""
    if contour is not None:
        bp = np.asarray(contour, float)
    else:
        bv = boundary_order(P, tri)
        bp = P[bv]
    cuff = np.array(g['cuff'][s]['edge'], float)
    ax = np.array(g['axis'][s], float)
    rc = g['r_cap'][s] + CAP_PAD

    def edge_d(p):
        a, b = cuff[:-1], cuff[1:]
        ab = b - a
        t = np.clip(((p - a) * ab).sum(1) / (ab ** 2).sum(1), 0, 1)
        return np.hypot(*(a + ab * t[:, None] - p).T).min()
    n = len(bp)
    out, pre = [], []
    for end in (cuff[-1], cuff[0]):
        k0 = int(np.argmin(np.hypot(*(bp - end).T)))
        # прочь от манжеты: в какую сторону обхода край уходит от линии подгибки
        far = [sum(edge_d(bp[(k0 + sg * j) % n]) for j in range(3, 9)) for sg in (1, -1)]
        step = 1 if far[0] > far[1] else -1
        ch, k = [k0], k0
        for _ in range(n):
            k = (k + step) % n
            ch.append(k)
            if np.hypot(*(bp[k] - ax)) <= rc:
                break
        # и немного назад, за угол манжеты (по подгибке) — PRE ед.
        back, k, Lb = [], k0, 0.0
        while Lb < PRE and len(back) < n // 4:
            k2 = (k - step) % n
            Lb += float(np.hypot(*(bp[k2] - bp[k])))
            back.append(k2)
            k = k2
        out.append(bp[back[::-1] + ch])
        pre.append(Lb)
    chains.pre = pre
    return out[0], out[1]


def attachment(P, tri, g, s, contour=None):
    """Края ластовицы в покое: столбцы a_i (N×2, ед.) по внутреннему краю от
    верха подгибки до шапки, нормаль n_i внутрь рукава и направление руки e0
    (ось покоя, от плеча к манжете)."""
    inner, outer = chains(P, tri, g, s, contour)
    # край у угла манжеты зубчатый и с выемкой (справа — петля у P):
    # сглаживание сильное, и ещё раз после перешага
    ins = _smooth(_smooth(inner, 9), 9)
    L = arclen(ins)
    h0 = max(0.0, chains.pre[0] - PRE + HEM)
    a = resample(at_len(ins, np.linspace(h0, L[-1], max(3, int((L[-1] - h0) / 1.0)))), STEP)
    a = np.vstack([a[:1], _smooth(a, 5)[1:-1], a[-1:]])
    # касательная — по отрезку ±3 столбца (у угла манжеты край поворачивает,
    # по соседним точкам нормаль смотрела вдоль подгибки)
    k = np.arange(len(a))
    t = a[np.minimum(k + 3, len(a) - 1)] - a[np.maximum(k - 3, 0)]
    t /= np.maximum(np.hypot(*t.T), 1e-9)[:, None]
    nrm = np.stack([-t[:, 1], t[:, 0]], -1)
    cen = P[tri].mean((0, 1))
    if ((cen - a.mean(0)) @ nrm.mean(0)) < 0:
        nrm = -nrm
    # нижний контур поднятой руки — вдоль оси руки (кость `arm_*1` покоя,
    # от плеча к манжете): у верхнего контура рукава покоя расход конуса
    # ~20° — параллельно ему подмышка уходила к подолу (на 110° — до 720)
    e0 = np.array(g['arm_dir'][s], float)
    return a, nrm, e0


# --- контур ластовицы в кадре --------------------------------------------------------------
def _seg_hit(p, u, poly):
    """Первое пересечение луча p + t·u (t > 0) с ломаной: (t, точка, номер отрезка)."""
    best = None
    for k in range(len(poly) - 1):
        a, b = poly[k], poly[k + 1]
        d = b - a
        den = u[0] * d[1] - u[1] * d[0]
        if abs(den) < 1e-12:
            continue
        w = a - p
        t = (w[0] * d[1] - w[1] * d[0]) / den
        r = (w[0] * u[1] - w[1] * u[0]) / den
        if t > 1e-6 and -1e-9 <= r <= 1 + 1e-9 and (best is None or t < best[0]):
            best = (t, p + t * u, k)
    return best


def contour(a0, u, Cs, inward, fillet=FILLET, delta=DELTA):
    """Нижний контур поднятой руки в кадре: от a0 по направлению u до бока Cs
    (ломаная сверху вниз), скругление, дальше по боку на delta внутрь вверх.
    → dict(under — ломаная от a0 до P' (по скруглению), J — от P' вверх по
    боку внутри кофты, P — подмышка на боку, K — угол)."""
    hit = _seg_hit(a0, u, Cs)
    if hit is None:                      # мимо бока — к ближайшей точке низа бока
        k = len(Cs) - 2
        Kp = Cs[-1].copy()
    else:
        _, Kp, k = hit
    c = Cs[k + 1] - Cs[k]
    c /= max(np.hypot(*c), 1e-9)             # вниз по боку
    r1 = -u / max(np.hypot(*u), 1e-9)        # к a0
    phi = math.acos(float(np.clip(r1 @ c, -1, 1)))
    d = fillet / math.tan(phi / 2) if phi > 1e-3 else 0.0
    d = min(d, 0.45 * float(np.hypot(*(Kp - a0))))
    t1 = Kp + d * r1
    t2 = Kp + d * c
    bis = r1 + c
    bis /= max(np.hypot(*bis), 1e-9)
    ctr = Kp + (fillet / max(math.sin(phi / 2), 1e-6)) * bis if phi > 1e-3 else Kp
    rr_ = float(np.hypot(*(t1 - ctr)))
    ang1 = math.atan2(*(t1 - ctr)[::-1])
    ang2 = math.atan2(*(t2 - ctr)[::-1])
    da = (ang2 - ang1 + math.pi) % (2 * math.pi) - math.pi
    arc = [ctr + rr_ * np.array([math.cos(ang1 + da * f), math.sin(ang1 + da * f)]) for f in np.linspace(0, 1, 7)]
    under = np.vstack([a0, t1] + arc[1:])
    # бок выше t2 — внутрь кофты
    j = [t2 + inward * delta]
    up = Cs[:k + 1][::-1]
    for p in up:
        if p[1] < t2[1] - 0.5:
            j.append(p + inward * delta)
    J = np.array(j)
    return dict(under=under, J=J, P=t2, K=Kp)


def grid(row0, outer_pts, rows=ROWS):
    """Сетка (N, rows+1, 2): ряды — прямые от края рукава к внешнему ряду."""
    f = np.linspace(0, 1, rows + 1)[None, :, None]
    return row0[:, None, :] * (1 - f) + outer_pts[:, None, :] * f


def distribute(row0, O):
    """Внешний ряд по контуру O: длина дуги пропорционально краю рукава."""
    s = arclen(row0)
    return at_len(O, s / max(s[-1], 1e-9) * arclen(O)[-1])


def triangles(n, rows=ROWS, base=0):
    """Треугольники сетки N×(rows+1) (номера с base), по два на клетку."""
    out = []
    for i in range(n - 1):
        for k in range(rows):
            a = base + i * (rows + 1) + k
            b = base + (i + 1) * (rows + 1) + k
            out += [(a, b, a + 1), (a + 1, b, b + 1)]
    return np.array(out, np.int64)


# --- преобразования ------------------------------------------------------------------------
def rot_about(c, ang):
    co, si = math.cos(ang), math.sin(ang)
    c = np.asarray(c, float)

    def f(p):
        p = np.asarray(p, float) - c
        return np.stack([co * p[..., 0] - si * p[..., 1], si * p[..., 0] + co * p[..., 1]], -1) + c
    return f


def rigid_analytic(g, s, theta_deg, clav_start, rhythm):
    """Поворот руки синтетического подъёма (сборка, без рига): вокруг оси на
    σθ, потом ключица вокруг её начала на σ·ритм. → (f(p), линейная часть R)."""
    sg = 1.0 if s == 'l' else -1.0
    th = math.radians(theta_deg)
    f1 = rot_about(g['axis'][s], sg * th)
    f2 = rot_about(clav_start, sg * rhythm(th))
    ang = sg * th + sg * rhythm(th)
    R = np.array([[math.cos(ang), -math.sin(ang)], [math.sin(ang), math.cos(ang)]])
    return (lambda p: f2(f1(p))), R


def crossing(row0, J):
    """Первое пересечение края рукава (ряд 0, от начала) с боком J: (номер
    отрезка ряда, доля, точка, номер отрезка J) или None."""
    for i in range(len(row0) - 1):
        p, d = row0[i], row0[i + 1] - row0[i]
        for k in range(len(J) - 1):
            a, e = J[k], J[k + 1] - J[k]
            den = d[0] * e[1] - d[1] * e[0]
            if abs(den) < 1e-12:
                continue
            w = a - p
            t = (w[0] * e[1] - w[1] * e[0]) / den
            r = (w[0] * d[1] - w[1] * d[0]) / den
            if 0 <= t <= 1 and 0 <= r <= 1:
                return i, t, p + t * d, k
    return None


def web_shape(a, nrm, e0, f, R, Cs, s, fillet=FILLET, delta=DELTA, tilt=TILT):
    """Ластовица в кадре (по преобразованию руки f, R и боку Cs в кадре).
    Открыта от начала до X — где край рукава переходит бок (дальше край
    рукава внутри кофты, и ластовица там схлопнута на нём, под рукавом):
    внешний ряд столбцов 0…iX — по нижнему контуру и боку до X, дальше — сам
    край. → dict(row0, O (открытая часть контура), iX, outer, grid, contour);
    iX = None — ластовица закрыта (рука у бока)."""
    inward = np.array([1.0, 0.0]) if s == 'l' else np.array([-1.0, 0.0])
    row0 = f(a) + INSET * (nrm @ R.T)
    sg = 1.0 if s == 'l' else -1.0
    ct, st_ = math.cos(math.radians(sg * tilt)), math.sin(math.radians(sg * tilt))
    u = -(R @ np.array([ct * e0[0] - st_ * e0[1], st_ * e0[0] + ct * e0[1]]))
    # начало ластовицы внутри кофты — рука ещё у бока: закрыта
    k0 = int(np.argmin(np.abs(Cs[:, 1] - row0[0, 1])))
    if sg * (row0[0, 0] - Cs[k0, 0]) > -delta:
        return dict(row0=row0, O=None, iX=None, outer=row0.copy(), grid=grid(row0, row0.copy()), contour=None)
    c = contour(row0[0], u, Cs, inward, fillet, delta)
    J = c['J']
    hit = crossing(row0, J) if len(J) > 1 else None
    if hit is None:
        # край рукава до самой шапки вне кофты — X у конца края, бок — до
        # ближайшей к нему точки
        if len(J) < 2:
            return dict(row0=row0, O=None, iX=None, outer=row0.copy(), grid=grid(row0, row0.copy()), contour=c)
        k = int(np.argmin(np.hypot(*(J - row0[-1]).T)))
        k = max(k, 1)
        i, X = len(row0) - 1, J[k].copy()
        k -= 1
        iX = i
    else:
        i, t, X, k = hit
        iX = i + 1 if t > 0.5 else i
    O = np.vstack([c['under'], J[1:k + 1], X[None]])
    O = np.vstack([O[:1]] + [p[None] for p in O[1:] if np.hypot(*(p - O[0])) > 1e-6])
    outer = row0.copy()
    outer[:iX + 1] = distribute(row0[:iX + 1], O)
    outer[iX] = O[-1]
    return dict(row0=row0, O=O, iX=iX, outer=outer, grid=grid(row0, outer), contour=c)


# --- текстура -----------------------------------------------------------------------------
def paint(rgba, uv_grid_px, tri, rows, shift_px, seed=11, exclude=None):
    """Рисунок ластовицы в картинке рукава (RGBA 0..1, H×W×4) в развёртке
    uv_grid_px (вершины, px; развёртка — та же система, что у рукава покоя,
    сдвинутая на shift_px). Где развёртка лежит на самом рукаве (полоса от
    ряда 0 до края) — тексели рукава как есть, кроме каймы края (RIM_PX:
    тёмная кайма, светлая «губа», зубцы у угла манжеты); дальше — та же
    вязка лоскутами своей ткани (`knit.quilt`), свет — продолжение рукава
    (`knit.continue_light`): шва по яркости нет. Прозрачность: от ряда 0 —
    плавно 0 → 1 за FEATHER ед. (там ткань та же, что у рукава под ней),
    снаружи — мягкий край EDGE_PX. exclude — где лоскуты не брать (подгибка
    манжеты: рубчик полосами). → новая RGBA, маска развёртки."""
    import knit
    H, W = rgba.shape[:2]
    KR = rows + 1
    dom = np.zeros((H, W), np.uint8)
    for t in tri:
        cv2.fillPoly(dom, [np.round(uv_grid_px[t] * 16).astype(np.int32)], 1, shift=4)
    dom = dom > 0
    domain = cv2.dilate(dom.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    rgb, a = rgba[..., :3].copy(), rgba[..., 3].copy()
    dx, dy = int(round(shift_px[0])), int(round(shift_px[1]))
    # рукав, сдвинутый к развёртке: внутренние тексели (дальше каймы от края);
    # ткань мальчика сама пропускает 1,2–2,4 % (α 249–252) — «сплошная» с 0,9
    solid = a > 0.9
    inner = ndimage.distance_transform_edt(solid) >= RIM_PX
    sh_rgb = np.zeros_like(rgb)
    sh_in = np.zeros((H, W), bool)
    ys, xs = np.nonzero(inner)
    ty, tx = ys + dy, xs + dx
    ok = (ty >= 0) & (ty < H) & (tx >= 0) & (tx < W)
    sh_rgb[ty[ok], tx[ok]] = rgb[ys[ok], xs[ok]]
    sh_in[ty[ok], tx[ok]] = True
    near = ndimage.distance_transform_edt(~domain) <= 60
    known = sh_in & near
    lf_known, hf_known = knit.split(sh_rgb, known)
    todo = domain & ~known
    # свет — гладкое продолжение рукава (размытие по известному, дальше —
    # ближайшее и сглаживание): без полос, которые давало продолжение по
    # изофотам (`continue_light`) вдоль длинной развёртки
    lf = knit.smooth_light(lf_known, known, todo, s=10.0)
    lfr, hfr = knit.split(rgb, solid)
    src = knit.clean_source(rgb, a, solid, exclude=exclude)
    # лоскуты — из ткани рукава у его внутреннего края (развёртка, сдвинутая назад)
    back = np.zeros_like(domain)
    yy, xx = np.nonzero(domain)
    by, bx = yy - dy, xx - dx
    okb = (by >= 0) & (by < H) & (bx >= 0) & (bx < W)
    back[by[okb], bx[okb]] = True
    src = knit.local_source(src, back, reach=140, min_px=12000)
    hf = hfr.copy()                      # лоскуты берутся из вязки самого рукава
    hf[known] = hf_known[known]
    hf[todo] = 0
    q, _ = knit.quilt(hf, todo, src, seed=seed, valid=known)
    q = knit.match_amplitude(q, hfr, src, todo)
    col = np.where(known[..., None], sh_rgb, np.clip(lf + q, 0, 1))
    # прозрачность: перо от ряда 0 и мягкий наружный край
    row0 = uv_grid_px.reshape(-1, KR, 2)[:, 0]
    line = np.zeros((H, W), np.uint8)
    cv2.polylines(line, [np.round(row0).astype(np.int32)], False, 1, 1)
    d0 = ndimage.distance_transform_edt(line == 0)
    k_px = 1.0 / K
    a_feather = np.clip(d0 / (FEATHER * k_px), 0, 1)
    a_edge = np.clip(ndimage.distance_transform_edt(dom) / EDGE_PX, 0, 1)
    alpha = np.minimum(a_feather, a_edge)
    out = rgba.copy()
    out[domain, :3] = col[domain]
    out[domain, 3] = alpha[domain]
    out[domain & (alpha <= 0)] = 0
    return out, dom


# --- метаданные (сборка → ключи) -------------------------------------------------------------
def save_meta(project, data):
    with open(os.path.join(project, META), 'w', encoding='utf-8') as fh:
        json.dump(data, fh, ensure_ascii=False)


def load_meta(project):
    fn = os.path.join(project, META)
    if not os.path.exists(fn):
        return None
    with open(fn, encoding='utf-8') as fh:
        return json.load(fh)


# --- ластовица: развёртка в системе руки и место в кадре -------------------------------------
def underside_dir(e0, s, tilt=TILT):
    """Направление нижнего контура в системе руки покоя: от верха подгибки к
    плечу — вдоль оси руки, на tilt° к верхнему контуру."""
    sg = 1.0 if s == 'l' else -1.0
    ct, st_ = math.cos(math.radians(sg * tilt)), math.sin(math.radians(sg * tilt))
    d = np.array([ct * e0[0] - st_ * e0[1], st_ * e0[0] + ct * e0[1]])
    return -d


def layout(a, nrm, e0, s, reach, rows=ROWS, tilt=TILT):
    """Развёртка ластовицы в системе руки покоя (ед.): треугольник между
    внутренним краем рукава (ряд 0 — на INSET внутрь рукава) и нижним
    контуром руки — прямой от угла манжеты (на EXTRA снаружи края) вдоль оси
    (`underside_dir`) на длину reach (дальше угла подмышки на всех позах).
    Столбцы — поперёк: от точки края к её проекции на прямую; за проекцией
    конца края (у шапки) — веер из конца края до reach (там корень руки у
    высоких поз). Ряды — равномерно. У поднятой руки ластовица — тот же
    треугольник, повёрнутый с рукой: в кадре без искажений, кроме обрезки
    боком и скругления (`place`).
    → (сетка (C, rows+1, 2), номер точки края у каждого столбца (C,))."""
    row0 = a + INSET * nrm
    u = underside_dir(e0, s, tilt)
    p0 = a[0] - EXTRA * nrm[0] - HEM_OUT * u
    # столбец — по нормали края наружу до прямой нижнего контура, но не
    # короче EXTRA за краем: у угла манжеты, где прямая ещё у края, ластовица
    # — полоса EXTRA вдоль края (закрыт зубчатый край и просвет у лапы)
    nu = np.array([-u[1], u[0]])
    if (a[0] - p0) @ nu < 0:
        nu = -nu
    out_ = np.empty_like(a)
    for i in range(len(a)):
        r = -nrm[i]
        den = r @ nu
        dist = ((p0 - a[i]) @ nu) / den if abs(den) > 1e-6 else -1.0
        out_[i] = a[i] + max(EXTRA, dist if dist > 0 else EXTRA) * r
    t = np.maximum.accumulate((out_ - p0) @ u)
    foot = out_
    g1 = grid(row0, foot, rows)
    t_end = float(max(t[-1], 0.0))
    m = max(1, int(math.ceil((reach - t_end) / STEP)))
    tt = t_end + (reach - t_end) * np.arange(1, m + 1) / m
    g2 = grid(np.repeat(row0[-1:], m, 0), p0 + tt[:, None] * u, rows)
    idx = np.concatenate([np.arange(len(a)), np.full(m, len(a) - 1)])
    return np.concatenate([g1, g2], 0), idx


def reach_needed(a, nrm, e0, s, fs, Css, tilt=TILT, margin=12.0):
    """Длина нижнего контура в развёртке: от верха подгибки до угла
    подмышки (с боком) на самой высокой позе + запас. fs — преобразования
    руки поз [(f, R)], Css — бок в кадре тех же поз."""
    u = underside_dir(e0, s, tilt)
    best = 0.0
    for (f, R), Cs in zip(fs, Css):
        p = f((a[0] - EXTRA * nrm[0] - HEM_OUT * u)[None])[0]
        hit = _seg_hit(p, R @ u, Cs)
        if hit is not None:
            best = max(best, float(hit[0]))
    return best + margin


def nearest_on(P, poly):
    """Ближайшие точки ломаной для точек P (M×2)."""
    a, b = poly[:-1], poly[1:]
    ab = b - a
    L2 = np.maximum((ab ** 2).sum(1), 1e-12)
    out = np.empty_like(P)
    for n, p in enumerate(P):
        t = np.clip(((p - a) * ab).sum(1) / L2, 0, 1)
        q = a + ab * t[:, None]
        out[n] = q[np.argmin(((q - p) ** 2).sum(1))]
    return out


def place(lay, f, R, Cs, s, fillet=FILLET, delta=DELTA):
    """Ластовица в кадре: развёртка, повёрнутая с рукой (f, R), обрезана
    боком J = Cs + delta внутрь кофты (столбец, начало которого уже за J, —
    схлопнут на краю рукава; дальняя часть столбца за J — на точке
    пересечения: внутри кофты её нет), угол подмышки скруглён радиусом
    fillet. → dict(grid (N, rows+1, 2), P (подмышка на боку), K (угол),
    iX (первый схлопнутый столбец), open)."""
    G = f(lay.reshape(-1, 2)).reshape(lay.shape)
    N, KR = G.shape[:2]
    inward = np.array([1.0, 0.0]) if s == 'l' else np.array([-1.0, 0.0])
    J = Cs + inward * delta
    sg = 1.0 if s == 'l' else -1.0

    def inside(p):                      # за J (внутри кофты)? — по горизонтали к ближайшей по y точке
        k = np.clip(np.searchsorted(J[:, 1], p[..., 1]), 1, len(J) - 1)
        a_, b_ = J[k - 1], J[k]
        t = np.clip((p[..., 1] - a_[..., 1]) / np.maximum(b_[..., 1] - a_[..., 1], 1e-9), 0, 1)
        xj = a_[..., 0] + (b_[..., 0] - a_[..., 0]) * t
        above = p[..., 1] < J[0, 1]
        below = p[..., 1] > J[-1, 1]
        res = sg * (p[..., 0] - xj) > 0
        return res & ~above & ~below
    out = G.copy()
    iX = None
    for i in range(N):
        ins = inside(G[i])
        if ins[0] and iX is None:
            iX = i
        if ins.any():
            # что за боком J — на бок (каждая точка — в ближайшую точку J):
            # клетки за боком сплющены на нём (их не видно), а клетка, которую
            # бок режет, не перекошена
            out[i, ins] = nearest_on(G[i, ins], J)
    # угол подмышки: нижний контур (ряд rows столбцов, чей конец снаружи) с боком
    open_ = [i for i in range(N) if not inside(G[i, -1])]
    res = dict(grid=out, P=None, K=None, iX=iX, open=bool(len(open_) > 1))
    if len(open_) < 2:
        return res
    u = G[-1, -1] - G[0, -1]
    u /= max(np.hypot(*u), 1e-9)
    hit = _seg_hit(G[0, -1], u, Cs)
    if hit is None:
        return res
    _, Kp, k = hit
    c = Cs[k + 1] - Cs[k]
    c /= max(np.hypot(*c), 1e-9)
    r1 = -u
    phi = math.acos(float(np.clip(r1 @ c, -1, 1)))
    d = fillet / math.tan(phi / 2)
    t1, t2 = Kp + d * r1, Kp + d * c
    res.update(P=t2, K=Kp)
    # столбцы, чей конец на нижнем контуре в [t1, K] (по длине вдоль u), — на дугу;
    # последний такой — в t2
    bis = r1 + c
    bis /= max(np.hypot(*bis), 1e-9)
    ctr = Kp + (fillet / math.sin(phi / 2)) * bis
    sK = (Kp - G[0, -1]) @ u
    s1 = sK - d
    ends = (G[:, -1] - G[0, -1]) @ u
    sel = [i for i in open_ if s1 <= ends[i] <= sK + 1e-6]
    after = [i for i in range(N) if ends[i] > sK + 1e-6]
    if after:
        sel.append(after[0])                       # первый за углом — в t2 (дуга до самого бока)
    if sel:
        ang1 = math.atan2(*(t1 - ctr)[::-1])
        ang2 = math.atan2(*(t2 - ctr)[::-1])
        da = (ang2 - ang1 + math.pi) % (2 * math.pi) - math.pi
        rr_ = float(np.hypot(*(t1 - ctr)))
        for i in sel:
            fr = min(1.0, (ends[i] - s1) / max(sK - s1, 1e-9)) if i != sel[-1] or not after else 1.0
            q = ctr + rr_ * np.array([math.cos(ang1 + da * fr), math.sin(ang1 + da * fr)])
            # ряды — равномерно от края к новой точке
            out[i] = grid(out[i, :1], q[None], KR - 1)[0]
    res['grid'] = out
    return res


def carry(P0, P1, tri, pts):
    """Точки покоя pts — туда, куда их везёт сетка (вершины покоя P0 → в
    кадре P1), барицентрически по ближайшему треугольнику."""
    A, B, C = P0[tri[:, 0]], P0[tri[:, 1]], P0[tri[:, 2]]
    out = np.empty((len(pts), 2))
    den = (B[:, 1] - C[:, 1]) * (A[:, 0] - C[:, 0]) + (C[:, 0] - B[:, 0]) * (A[:, 1] - C[:, 1])
    den = np.where(np.abs(den) < 1e-12, 1e-12, den)
    for n, (x, y) in enumerate(pts):
        l1 = ((B[:, 1] - C[:, 1]) * (x - C[:, 0]) + (C[:, 0] - B[:, 0]) * (y - C[:, 1])) / den
        l2 = ((C[:, 1] - A[:, 1]) * (x - C[:, 0]) + (A[:, 0] - C[:, 0]) * (y - C[:, 1])) / den
        l3 = 1 - l1 - l2
        k = int(np.argmax(np.minimum(np.minimum(l1, l2), l3)))
        out[n] = P1[tri[k, 0]] * l1[k] + P1[tri[k, 1]] * l2[k] + P1[tri[k, 2]] * l3[k]
    return out


def frame(meta_s, s, f, R, Cs):
    """Ластовица стороны s в кадре (по метаданным сборки): преобразование
    руки f, R и бок Cs в кадре. → `place`."""
    lay = np.array(meta_s['layout'], float).reshape(meta_s['C'], meta_s['rows'] + 1, 2)
    return place(lay, f, R, Cs, s)
