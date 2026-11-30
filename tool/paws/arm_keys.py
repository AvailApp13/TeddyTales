"""Синтетические ключи формы руки и лестница по углу (`docs/paws/plan.md`,
п. 2.2, 2.4) — без рисунков: «жёсткая рука».

У рукава в зоне угла подмышки веса плавно уходят на `side_*` (п. 2.8):
угол держится за тело, а на позах P30…P100 его ставят ключи формы. Пока
рисунков нет (шаг А), ключ формы позы — обратный скининг к ЖЁСТКОЙ руке:
d = S⁻¹·(Σ wᵢ·Mᵢ(θk))⁻¹·(M_arm1(θk)·S·v) − v, то есть в позе θk рукав стоит
ровно так, как если бы весь был на `arm_*1`. Между позами — лестница
(п. 2.4): ниже предела бока (0,08 рад) ключей нет, дальше к P30 линейно,
P30 → P55 → P80 → P100 → P110 (форма P100, жёстко на 110°), выше — P110.

Тем же путём этап А2 положит ключи в клипы `aop_*`; проверки сборки
(`checks.py`) ставят их позой (`render` — 'vertices', до скина), как
приложение смешивает клипы `aop_*`.
"""
import math

import numpy as np

import render as R

# Позы лестницы (п. 2.4) и P110: «выше 100° держится P100» — форма P100,
# повёрнутая с рукой (жёстко). У вершин с долей туловища (шов реглана,
# сварка с капюшоном у плеча) постоянные ключи P100 при руке на 110° дают
# сдвиг до 13 ед. (растяжение шапки 1,75); ключ P110 — та же форма на 110°,
# смесь P100 → P110 линейно, выше 110° — P110 (fix_boy 30.11).
POSES = (30, 55, 80, 100, 110)
# Мёртвая зона — до предела бока (`SIDE_CAP` = 0,08 рад ≈ 4,58°; клипы
# поворачивают руку не больше чем на 3,38°), дальше к P30 — линейно
# (fix_boy 30.11; план, п. 2.4: 8° и smoothstep). Пока бок идёт за рукой
# (≤ 0,08 рад), угол подмышки на `side_*` идёт с ней; выше бок стоит, и его
# отставание растёт линейно по θ — линейная доля ключей P30 гасит его ровно.
# При 8° и smoothstep на 5–12° угол рукава висел «зубом» (щель справа).
DEAD = math.degrees(0.08)


def ladder(theta_deg):
    """[(поза, доля)] для угла θ: смесь не больше двух соседних поз."""
    th = float(theta_deg)
    if th < DEAD:
        return []
    if th < POSES[0]:
        return [(POSES[0], (th - DEAD) / (POSES[0] - DEAD))]
    for a, b in zip(POSES, POSES[1:]):
        if th < b:
            t = (th - a) / (b - a)
            return [(a, 1 - t), (b, t)]
    return [(POSES[-1], 1.0)]


def _blend_matrix(m, st):
    bm = np.empty((len(m.tendons) + 1, 6))
    bm[0] = R.IDENT
    for k, (bone, inv_bind) in enumerate(m.tendons):
        bm[k + 1] = R.mmul(st.W(bone), inv_bind)
    return np.einsum('ns,nsj->nj', m.wv, bm[m.wi])


def _inv_rows(M):
    a, b, c, d, tx, ty = M.T
    det = a * d - b * c
    det = np.where(np.abs(det) < 1e-12, 1e-12, det)
    ia, ib, ic, id_ = d / det, -b / det, -c / det, a / det
    return np.stack([ia, ib, ic, id_, -(ia * tx + ic * ty), -(ib * tx + id_ * ty)], -1)


def _apply_rows(M, p):
    return np.stack([M[:, 0] * p[:, 0] + M[:, 2] * p[:, 1] + M[:, 4],
                     M[:, 1] * p[:, 0] + M[:, 3] * p[:, 1] + M[:, 5]], -1)


def rigid_keys(rig, layer, side, pose, eps=1e-3):
    """Ключ формы слоя `layer` для позы `pose` (State-поза синтетического
    подъёма): {номер вершины: (x, y)} — локальные точки до скина, при
    которых слой стоит, как жёсткая рука (`b_arm_<side>1`)."""
    rig = R.load(rig)
    cid = rig.find(layer)
    m = rig.meshes[cid]
    st = R.State(rig, [], pose)
    arm = rig.find(f'b_arm_{side}1')
    # кость руки в позе привязки: bind — из сухожилия рукава
    bind_inv = dict(m.tendons)[arm]
    T = R.mmul(st.W(arm), bind_inv)
    S = m.skin
    pw = R.mapply(S, m.xy)                       # мир в позе привязки
    target = R.mapply(T, pw)
    Mb = _blend_matrix(m, st)
    world = _apply_rows(_inv_rows(Mb), target)  # нужное положение в позе привязки
    loc = R.mapply(R.minv(S), world)
    d = np.hypot(*(loc - m.xy).T)
    return {int(i): (float(loc[i, 0]), float(loc[i, 1])) for i in np.flatnonzero(d > eps)}


def keys_for(rig, layers_by_side, pose_fn):
    """{(слой, поза): ключи} для всех поз лестницы. layers_by_side —
    {сторона: [слои]}, pose_fn(сторона, θ) → поза синтетического подъёма."""
    out = {}
    for side, layers in layers_by_side.items():
        for th in POSES:
            for layer in layers:
                out[(layer, th)] = rigid_keys(rig, layer, side, pose_fn(side, th))
    return out


def ladder_vertices(rig, keys, layer, theta_deg):
    """Вершины слоя по лестнице для угла θ: {номер: (x, y)} (покой — сами
    вершины; смесь — как apply(aop_k, 1), apply(aop_k+1, t))."""
    rig = R.load(rig)
    m = rig.meshes[rig.find(layer)]
    lad = ladder(theta_deg)
    if not lad:
        return {}
    idx = set()
    for th, _ in lad:
        idx |= set(keys[(layer, th)])
    out = {}
    for i in idx:
        x, y = m.xy[i]
        if len(lad) == 1:                      # покой → P30 (smoothstep) или P100
            th, t = lad[0]
            kx, ky = keys[(layer, th)].get(i, (x, y))
            out[i] = (x + (kx - x) * t, y + (ky - y) * t)
        else:
            (a, _), (b, t) = lad
            ax_, ay_ = keys[(layer, a)].get(i, (x, y))
            bx_, by_ = keys[(layer, b)].get(i, (x, y))
            out[i] = (ax_ + (bx_ - ax_) * t, ay_ + (by_ - ay_) * t)
    return out
