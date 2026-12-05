"""Синтетические ключи формы руки и лестница по углу (`docs/paws/plan.md`,
п. 2.2, 2.4, 1.8) — без рисунков.

Перед рукава — «жёсткая рука». У рукава в зоне угла подмышки веса плавно
уходят на `side_*` (п. 2.8), у шва реглана и у сварок — доли туловища и
капюшона. Ключ формы позы для этих точек — обратный скининг к ЖЁСТКОЙ руке:
d = S⁻¹·(Σ wᵢ·Mᵢ(θk))⁻¹·(M_arm1(θk)·S·v) − v, то есть в позе θk перед рукава
стоит ровно так, как если бы весь был на `arm_*1`.

Ластовица подмышки (решение 30.11, замечание заказчика «рука одной ширины от
плеча», п. 1.8; `underarm.py`) — точки той же сетки рукава, в покое
схлопнутые на внутреннем крае. Ключ позы ставит её в кадр: развёртка (клин
между краем рукава и нижним контуром руки вдоль оси), повёрнутая с рукой,
обрезанная боком C_s(θ) на 2,5 ед. внутрь кофты, со скруглённой подмышкой
P'(θ) — без искажений вязки, кроме скругления; тот же обратный скининг.
Так корень руки — от плеча у кромки капюшона до подмышки P'(θ) на боку, и
рука одной ширины от плеча до манжеты (`checks.check_width`).

Между позами — лестница (п. 2.4): ниже предела бока (0,08 рад) ключей нет,
дальше к P30 линейно, P30 → P55 → P80 → P100 → P110 (форма P100, жёстко на
110°), выше — P110.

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


def _side_of(layer):
    return 'l' if 'left' in layer or layer.endswith('_l_img') else 'r'


# Шапка плеча (доводка 01.12, план п. 2.2). Край рукава за осью A —
# полуокружность шапки r_cap вокруг A (`parts.arm_field`): у жёсткой руки
# круг поворачивается на месте, а труба руки уходит за θ, и позади прямой
# через A поперёк руки торчит полудиск-«шишка» (551–622 ед.², у кромки
# капюшона и на груди, с тёмным серпом складки реглана). На позах лестницы
# точки рукава за осью (d < 0 вдоль руки в покое) сплющиваются к этой прямой:
# d' = CAP_KEEP·d, дальше — жёстко с рукой. Ниже мёртвой зоны ключей нет
# (покой и утверждённые клипы прежние), к P30 — линейно по лестнице.
CAP_KEEP = 0.0
MAIN_SLEEVES = ('sleeve_left_img', 'sleeve_right_img')


def cap_flatten(rig, layer, side, pw, T, target):
    """Сплющить полудиск шапки в целях `target` (на месте): точки слоя с
    d = (p − A)·u < 0 в покое (кроме ластовицы) → на прямую через ось A
    поперёк руки, затем жёстко с рукой T. → номера точек."""
    import checks
    g = checks.GEOM['boy']
    A0 = np.array(g['axis'][side], float)
    u0 = np.array(g['arm_dir'][side], float)
    meta = _meta(rig) if layer in MAIN_SLEEVES else None
    base = meta[side]['base'] if meta and side in meta else len(pw)
    d = (pw - A0) @ u0
    back = np.flatnonzero((d < 0) & (np.arange(len(pw)) < base))
    q = pw[back] - np.outer(d[back] * (1.0 - CAP_KEEP), u0)
    target[back] = R.mapply(T, q)
    return back


def _meta(rig):
    import underarm
    key = '_underarm_meta'
    if not hasattr(rig, key):
        setattr(rig, key, underarm.load_meta(rig.project))
    return getattr(rig, key)


def targets(rig, layer, side, pose, underarm=True):
    """Слой `layer` в позе `pose` (State-поза синтетического подъёма): мир
    каждой вершины — перед рукава жёстко с рукой (`b_arm_<side>1`),
    ластовица (если есть в сборке и underarm) — в кадре по `underarm.frame`.
    Локоть (`elbow.py`, замечание 02.12): у детали локтя и её накладки — те
    же цели исходных точек (слагаемые копии); рукав и накладка — как у 230
    (их дальнюю часть при сгибе срезает `elbow_cut_<s>`, а не ключи).
    → (мир N×2, сведения: P' подмышка, номера точек ластовицы)."""
    import elbow as E
    import underarm as U
    rig = R.load(rig)
    der = E.derived(rig, layer) if underarm else None
    if der:
        src, terms = der
        tgt, st, _ = targets(rig, src, side, pose, underarm)      # деталь — из целей рукава
        out = np.zeros((len(terms), 2))
        for k, tm in enumerate(terms):
            for i, w in tm:
                out[k] += w * tgt[i]
        return out, st, dict(P=None, web=None)
    cid = rig.find(layer)
    m = rig.meshes[cid]
    st = R.State(rig, [], pose)
    arm = rig.find(f'b_arm_{side}1')
    bind_inv = dict(m.tendons)[arm]
    T = R.mmul(st.W(arm), bind_inv)
    pw = R.mapply(m.skin, m.xy)                  # мир в позе привязки
    target = R.mapply(T, pw)
    info = dict(P=None, web=None)
    if underarm and layer.startswith('sleeve_'):
        # шапка (доводка 01.12): полудиск за осью — к прямой через ось поперёк
        # руки; underarm=False — прежняя «жёсткая рука» для сравнения в
        # `check_width`, её шапка как была
        info['cap'] = cap_flatten(rig, layer, side, pw, T, target)
    meta = _meta(rig) if underarm and layer in MAIN_SLEEVES else None
    if meta and side in meta:
        ms = meta[side]
        n = ms['N'] * (ms['rows'] + 1)
        web = np.arange(ms['base'], ms['base'] + n)
        Rl = np.array([[T[0], T[2]], [T[1], T[3]]])
        f = lambda p: R.mapply(T, np.atleast_2d(np.asarray(p, float))).reshape(np.shape(p))  # noqa: E731
        sh = rig.find('shirt_img')
        P0s, _, tri_s = R.State(rig).image_geometry(sh)
        P1s = st.image_geometry(sh)[0]
        import checks
        Cs = U.carry(P0s, P1s, tri_s, np.array(checks.GEOM['boy']['C'][side], float))
        pl = U.frame(ms, side, f, Rl, Cs)
        target[web] = pl['grid'].reshape(-1, 2)
        info.update(P=pl['P'], K=pl['K'], web=web, iX=pl['iX'])
    return target, st, info


def rigid_keys(rig, layer, side, pose, eps=1e-3, underarm=True):
    """Ключ формы слоя `layer` для позы `pose` (State-поза синтетического
    подъёма): {номер вершины: (x, y)} — локальные точки до скина, при
    которых перед рукава стоит, как жёсткая рука (`b_arm_<side>1`), а
    ластовица — в кадре (`targets`)."""
    rig = R.load(rig)
    m = rig.meshes[rig.find(layer)]
    target, st, _ = targets(rig, layer, side, pose, underarm)
    Mb = _blend_matrix(m, st)
    world = _apply_rows(_inv_rows(Mb), target)  # нужное положение в позе привязки
    loc = R.mapply(R.minv(m.skin), world)
    d = np.hypot(*(loc - m.xy).T)
    return {int(i): (float(loc[i, 0]), float(loc[i, 1])) for i in np.flatnonzero(d > eps)}


def keys_for(rig, layers_by_side, pose_fn, underarm=True):
    """{(слой, поза): ключи} для всех поз лестницы. layers_by_side —
    {сторона: [слои]}, pose_fn(сторона, θ) → поза синтетического подъёма.
    underarm=False — без ластовицы (она остаётся схлопнутой: прежняя
    «жёсткая рука», для сравнения в `check_width`)."""
    out = {}
    for side, layers in layers_by_side.items():
        for th in POSES:
            for layer in layers:
                out[(layer, th)] = rigid_keys(rig, layer, side, pose_fn(side, th), underarm=underarm)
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
