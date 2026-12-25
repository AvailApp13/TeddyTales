"""Геометрия поднятых лапок (docs/paws/plan.md, п. 1.2, 1.3, 2.6) — замер по
слоям обоих мишек → `tool/paws/geometry.json`.

    PYTHONHASHSEED=0 python3 tool/paws/geometry.py

Что пишется (единицы артборда, если не сказано иначе; `_px` — кадр слоёв):
- `axis` — новые оси плеча (п. 1.2, таблица), `r_max` — наибольший круг
  внутри «рукав ∪ капюшон/голова» вокруг оси (как `capfit.py`), `r_cap` =
  ⌊r_max − 2⌋; прежняя ось — для сравнения;
- `arm_dir` — направление руки покоя от новой оси к концу `arm_*3`
  (запястье); граница «рука / полоса реглана» — прямая через ось поперёк
  руки (`arm_normal`) плюс дуга шапки;
- `C` — контур бока (п. 1.3): от нижней касательной точки шапки (`T`) до
  угла подола (`hem_corner`); видимая часть (`P` → угол) снята со слоя
  кофты, скрытая (`T` → `P`) — касательная к шапке, сглаженная у `P`;
- `Z` — зона отворота мальчика (п. 2.6): пиксели `bear_hood` не выше 18 ед.
  над его нижней кромкой ∩ круг r_cap + 10 вокруг оси (контур, площадь,
  высота);
- `hood_edge` — нижняя кромка капюшона / головы над плечом по столбцам;
- `cuff` — край манжеты (где из рукава выходит видимая лапа), ширина
  подгибки (до строчки) и глубина манжеты `cuff_l/r` = подгибка + 20 ед.;
- `eyes`, `frame_F` — центры глаз и кадр генерации (п. 1.3).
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

# п. 1.2: новые оси (артборд), прежние оси
AXES = {'boy': {'l': (358, 548), 'r': (669, 546)}, 'girl': {'l': (355, 547), 'r': (670, 546)}}
OLD_AXES = {'l': (368, 556), 'r': (656, 556)}
PLAN_R_CAP = {'boy': {'l': 19, 'r': 20}, 'girl': {'l': 30, 'r': 25}}
WRIST = {'l': (290, 662), 'r': (734, 662)}       # конец arm_*3 (rebuild_rig.CHAIN)
EYES = [(456, 418), (568, 418)]                  # eye_l / eye_r (CHAIN)
FRAME_PX = (-24, 460, 1380, 1864)                # кадр генерации F (п. 1.3)
Z_UP, Z_EXTRA = 18.0, 10.0                       # п. 2.6
CUFF_EXTRA = 20.0                                # п. 2.7: 20 ед. от края плюс подгибка


def head_alpha(L):
    """Покрытие рукава головой в покое: капюшон, мордочка, задник, бант."""
    t = C.transmittance(L, ['hood', 'face', 'hood_back', 'hood_lining', 'bow', 'ear_l', 'ear_r'])
    return 1 - t


def r_max_at(L, side, axis):
    """Как capfit.py: наибольший радиус круга вокруг оси внутри
    «рукав ∪ капюшон/голова» (альфа > 0,5)."""
    wx, wy = C.grid()
    ok = L['sleeve_' + side][..., 3] > 0.5
    head = np.maximum.reduce([L[n][..., 3] for n in ('hood', 'face', 'hood_back') if n in L]) > 0.5
    d = np.hypot(wx - axis[0], wy - axis[1])
    return float(d[~(ok | head)].min())


def lower_edge(alpha, x0, x1, thr=0.5):
    """Нижняя кромка: по каждому столбцу px от x0 до x1 — y px нижнего
    пикселя с альфой > thr (−1, если нет)."""
    out = {}
    for x in range(x0, x1):
        ys = np.nonzero(alpha[:1400, x] > thr)[0]
        out[x] = int(ys.max()) if len(ys) else -1
    return out


def shirt_side_contour(L, side):
    """Видимая часть контура бока: внешний край кофты, не закрытый рукавом и
    лапой, от подмышки (P) до угла подола. Возвращает точки px сверху вниз."""
    sh = L['shirt'][..., 3] > 0.5
    cover = 1 - C.transmittance(L, ['sleeve_' + side, 'paw_' + side])
    cnts, _ = cv2.findContours(sh.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    cnt = max(cnts, key=len)[:, 0, :]          # (x, y)
    xs, ys = cnt[:, 0], cnt[:, 1]
    mid = 666
    # внешняя сторона: точки контура левее (правее) середины, ниже оси плеча
    sel = (xs < mid - 150) if side == 'l' else (xs > mid + 150)
    sel &= (ys > 1050) & (ys < 1450)
    idx = np.nonzero(sel)[0]
    # контур идёт по кругу; найти непрерывный участок
    pts = cnt[idx]
    # по строкам: самая внешняя точка контура в строке
    rows = {}
    for x, y in pts:
        if y not in rows or (side == 'l' and x < rows[y]) or (side == 'r' and x > rows[y]):
            rows[y] = x
    yr = sorted(rows)
    vis = []
    for y in yr:
        x = rows[y]
        # виден, если край и 3 px внутрь не закрыты рукавом/лапой
        xi = range(x, x + 4) if side == 'l' else range(x - 3, x + 1)
        vis.append(all(cover[y, xx] < 0.5 for xx in xi))
    return yr, rows, vis


def hem_corner(yr, rows, vis, side):
    """P — верх видимого края (ниже него край виден до низа), угол подола —
    где край после бока поворачивает внутрь на 45°."""
    # нижний непрерывный видимый участок
    n = len(yr)
    i_end = n - 1
    while i_end > 0 and not vis[i_end]:
        i_end -= 1
    i0 = i_end
    while i0 > 0 and vis[i0 - 1] and yr[i0 - 1] == yr[i0] - 1:
        i0 -= 1
    ys = np.array(yr[i0:i_end + 1], float)
    xs = np.array([rows[int(y)] for y in ys], float)
    sgn = 1 if side == 'l' else -1          # наружу: −x слева
    # угол подола: после самой внешней точки край идёт внутрь; точка, где
    # наклон dx/dy (внутрь) превысил 0,4 (22°), сглаживание ±4 px (у
    # мальчика подол дальше идёт по краю шорт наискось, под 45°)
    xs_s = ndimage.uniform_filter1d(xs, 9, mode='nearest')
    dx = np.gradient(xs_s) * sgn            # >0 — внутрь
    k_ext = int(np.argmin(xs_s * sgn))
    k = k_ext
    while k < len(ys) - 1 and dx[k] < 0.4:
        k += 1
    return (float(xs[0]), float(ys[0])), (float(xs[k]), float(ys[k])), list(zip(xs[:k + 1], ys[:k + 1]))


def tangent_point(P, A, r, side):
    """Точка касания прямой из P с кругом (A, r) с внешней стороны."""
    px, py = P
    ax, ay = A
    dx, dy = px - ax, py - ay
    d = math.hypot(dx, dy)
    base = math.atan2(dy, dx)
    alpha = math.acos(r / d)
    cands = [(ax + r * math.cos(base + s * alpha), ay + r * math.sin(base + s * alpha)) for s in (1, -1)]
    # внешняя сторона: меньший x слева, больший справа
    return min(cands, key=lambda p: p[0]) if side == 'l' else max(cands, key=lambda p: p[0])


def side_contour(P_art, T_art, visible_art, step=3.0):
    """C: T → P (прямая, касательная к шапке) → видимый край до угла подола.
    У P излом сглажен квадратичной кривой (±10 ед.)."""
    T = np.array(T_art)
    P = np.array(P_art)
    vis = np.array(visible_art)
    # прямая T → P
    n = max(2, int(np.linalg.norm(P - T) / step))
    line = [T + (P - T) * t for t in np.linspace(0, 1, n + 1)]
    # видимый край, прорежённый
    keep = [vis[0]]
    for p in vis[1:]:
        if np.linalg.norm(p - keep[-1]) >= step:
            keep.append(p)
    if np.linalg.norm(vis[-1] - keep[-1]) > 0.5:
        keep.append(vis[-1])
    pts = np.array(line[:-1] + keep)
    # сгладить излом у P: заменить точки в ±10 ед. от P квадратичной кривой
    dP = np.linalg.norm(pts - P, axis=1)
    iP = int(np.argmin(dP))
    near = np.nonzero(dP <= 10.0)[0]
    if len(near) >= 3:
        a, b = near.min(), near.max()
        p0, p2 = pts[a], pts[b]
        curve = [(1 - t) ** 2 * p0 + 2 * (1 - t) * t * P + t ** 2 * p2 for t in np.linspace(0, 1, b - a + 1)]
        pts[a:b + 1] = curve
    return pts, iP


def flap_zone(L, side, axis, r_cap):
    """Z_s: пиксели капюшона не выше 18 ед. над его нижней кромкой (по
    столбцу) ∩ круг r_cap + 10 вокруг оси. Маска px (bool)."""
    wx, wy = C.grid()
    hood = L['hood'][..., 3]
    ax_px, _ = C.to_px(*axis)
    x0, x1 = int(ax_px - 60), int(ax_px + 60)
    edge = lower_edge(hood, x0, x1)
    z = np.zeros((C.H, C.W), bool)
    disc = np.hypot(wx - axis[0], wy - axis[1]) <= r_cap + Z_EXTRA
    up_px = Z_UP / C.K
    for x, ye in edge.items():
        if ye < 0:
            continue
        col = (hood[:, x] > 0) & (np.arange(C.H) >= ye - up_px)
        z[:, x] = col
    return z & disc, edge


def visible(L, name):
    """Вклад слоя в композит покоя (альфа × пропускание слоёв над ним)."""
    order = [n for n in C.REST_ORDER if n in L]
    i = order.index(name)
    return L[name][..., 3] * C.transmittance(L, order[i + 1:])


def cuff_geometry(L, side):
    """Край манжеты: граница рукава у видимой лапы (толстая часть лапы,
    без тонкой каймы по верху рукава у девочки). Ломаная px вдоль края."""
    s = L['sleeve_' + side][..., 3] > 0.5
    vis = ndimage.binary_opening(visible(L, 'paw_' + side) > 0.5, iterations=4)
    edge = s & ~ndimage.binary_erosion(s)
    cuff = edge & ndimage.binary_dilation(vis, iterations=3)
    ys, xs = np.nonzero(cuff)
    pts = np.stack([xs, ys], 1).astype(float)
    c = pts.mean(0)
    _, _, vt = np.linalg.svd(pts - c)
    t = vt[0]
    proj = (pts - c) @ t
    order = np.argsort(proj)
    pts, proj = pts[order], proj[order]
    # ломаная: средние точки по отрезкам 6 px вдоль края
    poly = []
    for a in np.arange(proj.min(), proj.max() + 1e-6, 6.0):
        m = (proj >= a) & (proj < a + 6)
        if m.any():
            poly.append(pts[m].mean(0))
    return cuff, np.array(poly)


def hem_width(L, side, cuff_mask, bear):
    """Ширина подгибки: строчка — узкая линия вдоль края манжеты (у
    мальчика тёмная, у девочки светлая ниткой). Профиль мелкой яркости
    (L* минус размытие σ = 4 px) по расстоянию от края, средняя часть
    манжеты; строчка — экстремум в 12–26 ед."""
    s = L['sleeve_' + side]
    _, (iy, ix) = ndimage.distance_transform_edt(~cuff_mask, return_indices=True)
    d = ndimage.distance_transform_edt(~cuff_mask) * C.K
    ys, xs = np.nonzero(cuff_mask)
    pts = np.stack([xs, ys], 1).astype(float)
    c = pts.mean(0)
    _, _, vt = np.linalg.svd(pts - c)
    pr = (pts - c) @ vt[0]
    lo, hi = np.percentile(pr, 20), np.percentile(pr, 80)
    proj = (np.stack([ix, iy], -1) - c) @ vt[0]
    lum = C.lstar(s[..., :3])
    hf = lum - ndimage.gaussian_filter(lum, 4)
    inside = (s[..., 3] > 0.9) & (proj > lo) & (proj < hi)
    bins = np.arange(0, 30, 0.5)
    prof = np.array([hf[inside & (d >= b) & (d < b + 0.5)].mean() if (inside & (d >= b) & (d < b + 0.5)).sum() > 10
                     else np.nan for b in bins])
    win = (bins >= 12) & (bins <= 26)
    sm = ndimage.uniform_filter1d(np.nan_to_num(prof), 3)
    k = int(np.argmin(np.where(win, sm, np.inf))) if bear == 'boy' else int(np.argmax(np.where(win, sm, -np.inf)))
    return float(bins[k] + 0.25), [round(float(v), 2) for v in prof]


def measure(bear):
    L = C.load_sources(bear)
    out = {'axis': {}, 'axis_px': {}, 'old_axis': OLD_AXES, 'r_max': {}, 'r_cap': {}, 'r_cap_px': {},
           'arm_dir': {}, 'arm_normal': {}, 'C': {}, 'C_visible_from': {}, 'P': {}, 'T': {},
           'hem_corner': {}, 'hood_edge': {}, 'cuff': {}}
    if bear == 'boy':
        out['Z'] = {}
    head = head_alpha(L)
    for s in C.SIDES:
        A = AXES[bear][s]
        rm = r_max_at(L, s, A)
        rc = int(math.floor(rm - 2))
        assert rc == PLAN_R_CAP[bear][s], (bear, s, rm, rc)
        out['axis'][s] = list(A)
        out['axis_px'][s] = [round(float(v), 2) for v in C.to_px(*A)]
        out['r_max'][s] = round(rm, 2)
        out['r_cap'][s] = rc
        out['r_cap_px'][s] = round(rc / C.K, 2)
        u = np.array(WRIST[s], float) - A
        u /= np.linalg.norm(u)
        nrm = np.array([u[1], -u[0]]) if s == 'l' else np.array([-u[1], u[0]])   # к груди
        if nrm[0] * (1 if s == 'l' else -1) < 0:
            nrm = -nrm
        out['arm_dir'][s] = [round(float(v), 5) for v in u]
        out['arm_normal'][s] = [round(float(v), 5) for v in nrm]

        # контур бока
        yr, rows, vis = shirt_side_contour(L, s)
        P_px, H_px, vis_px = hem_corner(yr, rows, vis, s)
        P = C.to_art(*P_px)
        Hc = C.to_art(*H_px)
        vis_art = [tuple(map(float, C.to_art(x, y))) for x, y in vis_px]
        T = tangent_point(P, A, rc, s)
        pts, iP = side_contour(P, T, vis_art)
        out['C'][s] = [[round(float(x), 2), round(float(y), 2)] for x, y in pts]
        out['C_visible_from'][s] = iP
        out['P'][s] = [round(float(v), 2) for v in P]
        out['T'][s] = [round(float(v), 2) for v in T]
        out['hem_corner'][s] = [round(float(v), 2) for v in Hc]

        # нижняя кромка капюшона / головы над плечом (по столбцам, артборд)
        ax_px, _ = C.to_px(*A)
        x0, x1 = (int(ax_px - 120), int(ax_px + 160)) if s == 'l' else (int(ax_px - 160), int(ax_px + 120))
        edge = lower_edge(head, x0, x1)
        out['hood_edge'][s] = [[round(float(C.to_art(x, 0)[0]), 2), round(float(C.to_art(0, y)[1]), 2)]
                               for x, y in sorted(edge.items()) if y >= 0 and x % 4 == 0]

        # манжета
        cuff_mask, poly = cuff_geometry(L, s)
        hw, prof = hem_width(L, s, cuff_mask, bear)
        out['cuff'][s] = {'edge': [[round(float(v), 2) for v in C.to_art(*p)] for p in poly],
                          'hem_width': hw, 'depth': round(hw + CUFF_EXTRA, 2),
                          'stitch_profile_0_30wu_step_0.5': prof}

        if bear == 'boy':
            z, hedge = flap_zone(L, s, A, rc)
            ys, xs = np.nonzero(z)
            wy = C.K * ys + C.TY
            cnts, _ = cv2.findContours(z.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
            polys = [[[round(float(C.to_art(x, 0)[0]), 2), round(float(C.to_art(0, y)[1]), 2)] for x, y in c[:, 0, :]]
                     for c in cnts]
            # кромка капюшона под осью
            hx = int(round(ax_px))
            out['Z'][s] = {'area_wu2': round(float(z.sum()) * C.K ** 2, 1),
                           'x_range': [round(float(C.K * xs.min() + C.TX), 2), round(float(C.K * xs.max() + C.TX), 2)],
                           'y_range': [round(float(wy.min()), 2), round(float(wy.max()), 2)],
                           'height_max': round(float(wy.max() - wy.min()), 2),
                           'hood_edge_at_axis': round(float(C.K * hedge[hx] + C.TY), 2),
                           'polygons': polys,
                           'rule': 'bear_hood alpha>0, y >= lower edge(x) - 18 wu, |p - axis| <= r_cap + 10'}
    return out


def main():
    geo = {'units': 'artboard (wu) unless *_px; px = layer frame 1333x2000',
           'map': {'art_from_px': [C.K, C.TX, C.TY], 'px_from_art': [round(1 / C.K, 5),
                                                                     round(-C.TX / C.K, 3), round(-C.TY / C.K, 3)]},
           'eyes': EYES,
           'frame_F': {'px': list(FRAME_PX), 'art': [round(float(v), 2) for v in
                                                     (*C.to_art(FRAME_PX[0], FRAME_PX[1]),
                                                      *C.to_art(FRAME_PX[2], FRAME_PX[3]))],
                       'size_px': FRAME_PX[2] - FRAME_PX[0]},
           'sources': {'boy': 'assets_src/rive/bear_boy_v2.rev -> rive create -> underpaint (== bear_boy_v3.riv 31e1897)',
                       'girl': 'assets_src/rive/girl/layers/*.png (== bear_girl_v2.riv 31e1897)'}}
    for bear in ('boy', 'girl'):
        geo[bear] = measure(bear)
    with open(C.GEOMETRY, 'w', encoding='utf-8') as f:
        json.dump(geo, f, ensure_ascii=False, indent=1)
    for bear in ('boy', 'girl'):
        g = geo[bear]
        for s in C.SIDES:
            print(bear, s, 'axis', g['axis'][s], 'r_max', g['r_max'][s], 'r_cap', g['r_cap'][s],
                  'P', g['P'][s], 'T', g['T'][s], 'hem', g['hem_corner'][s],
                  'cuff hem', g['cuff'][s]['hem_width'], ('Z ' + str({k: v for k, v in g['Z'][s].items()
                                                                     if k != 'polygons'})) if bear == 'boy' else '')
    print('→', C.GEOMETRY)


if __name__ == '__main__':
    main()
