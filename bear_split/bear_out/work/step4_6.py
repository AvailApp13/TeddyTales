"""Шаги 4–6: деление пар, уши, капюшон; видимые зоны из исходника, скрытые — из генерации;
подгонка цвета (LAB), чистка краёв, мягкий шов 8 px под перекрытием.

Вход: ../bear_front.png, work/aligned|resized/*.png (шаг 5), layers/eye_*.png, nose.png, mouth.png (шаг 3).
Выход: layers/<имя>.png — полный холст 1422x2223, work/stats.json.
"""
import json
import os

import cv2
import numpy as np
from PIL import Image

W, H = 1422, 2223
os.makedirs('layers', exist_ok=True)


def rgba(path):
    return np.array(Image.open(path).convert('RGBA')).astype(np.float32) / 255.0


# исходник с поправками в Higgsfield (решение заказчика 13.12: пунктир по краю капюшона, рваный
# воротник, угол штанины); bear_front.png не меняется
SRC_PATH = '../bear_front_fixed.png' if os.path.exists('../bear_front_fixed.png') else '../bear_front.png'
SRC = rgba(SRC_PATH)
SA = SRC[..., 3]
GEN = {
    'nude': 'work/aligned/0_bear_nude.png', 'head': 'work/aligned/1_head.png',
    'head_base': 'work/aligned/2_head_base.png', 'torso': 'work/resized/3_torso.png',
    'arms': 'work/resized/4_arms.png', 'legs': 'work/aligned/5_legs.png',
    'hood': 'work/aligned/6_hood.png', 'shirt': 'work/aligned/7_shirt.png',
    'sleeves': 'work/aligned/8_sleeves.png', 'shorts': 'work/resized/9_shorts.png',
}
G = {k: rgba(v) for k, v in GEN.items()}
STATS = {}


def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def nearest_fill(rgb, keep):
    """Цвет каждой точки — цвет ближайшей точки из keep."""
    src = (~keep).astype(np.uint8)
    if keep.sum() == 0:
        return rgb.copy(), np.full(keep.shape, 1e9, np.float32)
    dist, lab = cv2.distanceTransformWithLabels(src, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(keep)                      # нули src в порядке строк = метки 1..N
    out = rgb[ys[lab - 1], xs[lab - 1]]
    return out, dist


def clean(img, min_area=1500):
    """Альфа без мусора: убрать <4 %, мелкие острова; цвет полупрозрачного края — изнутри (defringe);
    край — бинаризация по 0,5 и мягкость ~1 px."""
    a = img[..., 3].copy()
    a[a < 0.04] = 0
    n, lab, st, _ = cv2.connectedComponentsWithStats((a > 0.5).astype(np.uint8), 8)
    keep = np.zeros_like(a, bool)
    for i in range(1, n):
        if st[i, 4] >= min_area:
            keep |= lab == i
    keep = cv2.dilate(keep.astype(np.uint8), disk(2)).astype(bool)
    a = a * keep
    inner = cv2.erode((a > 0.97).astype(np.uint8), disk(1)).astype(bool)
    rgb, _ = nearest_fill(img[..., :3], inner)
    edge = (a > 0) & ~inner
    out = img.copy()
    out[..., :3] = np.where(edge[..., None], rgb, img[..., :3])
    hard = (a > 0.5).astype(np.float32)
    out[..., 3] = cv2.GaussianBlur(hard, (0, 0), 0.7)
    out[out[..., 3] < 0.02, 3] = 0
    return out


for k in G:
    G[k] = clean(G[k])


def comps(a, k=2):
    n, lab, st, cen = cv2.connectedComponentsWithStats((a > 0.5).astype(np.uint8), 8)
    idx = sorted(range(1, n), key=lambda i: -st[i, 4])[:k]
    idx = sorted(idx, key=lambda i: cen[i][0])          # слева направо по кадру
    return [lab == i for i in idx]


def masked(img, m, grow=3):
    m = cv2.dilate(m.astype(np.uint8), disk(grow)).astype(np.float32)
    out = img.copy()
    out[..., 3] *= m
    return out


def soft(m, sigma=0.8):
    return np.clip(cv2.GaussianBlur(m.astype(np.float32), (0, 0), sigma), 0, 1)


L = {}
# --- шаг 4: пары ------------------------------------------------------------
al, ar = comps(G['arms'][..., 3])
L['arm_left'], L['arm_right'] = masked(G['arms'], al), masked(G['arms'], ar)
sl, sr = comps(G['sleeves'][..., 3])
L['sleeve_left'], L['sleeve_right'] = masked(G['sleeves'], sl), masked(G['sleeves'], sr)
# ноги: срез по середине между стопами; левая заходит под правую на 6 px
la = G['legs'][..., 3] > 0.5
ys = np.nonzero(la.any(1))[0]
low = la[ys.max() - 120:ys.max() - 20]
cols = np.nonzero(low.any(0))[0]
gaps = [x for x in range(cols.min(), cols.max()) if not low[:, x].any()]
x_mid = int(np.median(gaps)) if gaps else int((cols.min() + cols.max()) / 2)
xx = np.arange(W)[None, :].repeat(H, 0)
for name, side in (('leg_left', xx < x_mid + 6), ('leg_right', xx >= x_mid)):
    m = (la & side).astype(np.uint8)
    ys_, xs_ = np.nonzero(m)
    top = int(ys_.min())
    row = np.nonzero(m[top + 180])[0]
    cxl, hw = (row.min() + row.max()) / 2, (row.max() - row.min()) / 2
    cap = np.zeros_like(m)
    cv2.ellipse(cap, (int(cxl), int(top + hw)), (int(hw), int(hw)), 0, 0, 360, 1, -1)
    cap[int(top + hw):, :] = 1
    m = m & cap                                             # верх бедра — дугой, без углов
    L[name] = G['legs'].copy(); L[name][..., 3] *= soft(m.astype(bool))
STATS['leg_split_x'] = x_mid


# уши: линия среза — от внутренней ямки (между ухом и макушкой) к внешней (между ухом и щекой),
# дугой наружу, по контуру головы
def notches(a):
    a8 = (a > 0.5).astype(np.uint8)
    cs, _ = cv2.findContours(a8, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(cs, key=cv2.contourArea)
    hull = cv2.convexHull(c, returnPoints=False)
    d = cv2.convexityDefects(c, hull).reshape(-1, 4)
    pts = [tuple(int(v) for v in c[r[2]][0]) for r in d if r[3] / 256 > 20]
    ys_, xs_ = np.nonzero(a8)
    cx, cy = (xs_.min() + xs_.max()) / 2, (ys_.min() + ys_.max()) / 2
    outer = {'l': min((p for p in pts if p[0] < cx and p[1] > ys_.min() + 150), key=lambda p: p[0]),
             'r': max((p for p in pts if p[0] > cx and p[1] > ys_.min() + 150), key=lambda p: p[0])}
    top = np.array([np.argmax(a8[:, x]) if a8[:, x].any() else H for x in range(W)])
    inner = {}
    for s, rng in (('l', range(int(cx - 260), int(cx - 50))), ('r', range(int(cx + 50), int(cx + 260)))):
        x = max(rng, key=lambda x: top[x])
        inner[s] = (x, int(top[x]))
    return inner, outer, (cx, cy)


inner, outer, (hcx, hcy) = notches(G['head'][..., 3])
STATS['ear_notches'] = {'inner': inner, 'outer': outer}


def ear_region(s):
    p0, p1 = np.array(inner[s], float), np.array(outer[s], float)
    mid = (p0 + p1) / 2
    n = np.array([-(p1 - p0)[1], (p1 - p0)[0]]); n /= np.linalg.norm(n)
    if np.dot(n, mid - np.array([hcx, hcy])) < 0:
        n = -n                                       # наружу от центра головы
    ctrl = mid + n * 0.12 * np.linalg.norm(p1 - p0)
    t = np.linspace(0, 1, 60)[:, None]
    curve = (1 - t) ** 2 * p0 + 2 * (1 - t) * t * ctrl + t ** 2 * p1
    far = 4000
    poly = np.vstack([curve, p1 + n * far + (p1 - p0) * 0.3, p0 + n * far - (p1 - p0) * 0.3])
    m = np.zeros((H * 4, W * 4), np.uint8)
    cv2.fillPoly(m, [np.round(poly * 4).astype(np.int32)], 255, lineType=cv2.LINE_AA)
    return cv2.resize(m, (W, H), interpolation=cv2.INTER_AREA).astype(np.float32) / 255


EAR = {'l': ear_region('l'), 'r': ear_region('r')}
earsum = np.clip(EAR['l'] + EAR['r'], 0, 1)


def no_ears(img):
    out = img.copy(); out[..., 3] *= (1 - earsum); return out


for s, name in (('l', 'ear_left'), ('r', 'ear_right')):
    ext = cv2.distanceTransform((EAR[s] < 0.5).astype(np.uint8), cv2.DIST_L2, 5) <= 30   # 30 px под голову
    e = G['head'].copy(); e[..., 3] *= np.maximum(EAR[s], soft(ext, 1.5))
    L[name] = e
L['head_base'] = no_ears(G['head_base'])
L['head'] = no_ears(G['head'])                       # запасной, с лицом
for k in ('torso', 'shirt', 'shorts'):
    L[k] = G[k].copy()
L['bear_nude'] = G['nude'].copy()

FEAT = {k: rgba(f'layers/{k}.png') for k in ('eye_left', 'eye_right', 'nose', 'mouth')}
# сверху вниз
STACK = ['hood_rim', 'mouth', 'nose', 'eye_right', 'eye_left', 'head_base', 'ear_right', 'ear_left',
         'hood_back', 'sleeve_right', 'sleeve_left', 'shirt', 'shorts', 'arm_right', 'arm_left',
         'torso', 'leg_right', 'leg_left']
MAT = {'hood_rim': 'blue', 'hood_back': 'blue', 'sleeve_left': 'blue', 'sleeve_right': 'blue',
       'shirt': 'blue', 'shorts': 'yellow', 'head_base': 'fur', 'ear_left': 'fur', 'ear_right': 'fur',
       'arm_left': 'fur', 'arm_right': 'fur', 'torso': 'fur', 'leg_left': 'fur', 'leg_right': 'fur',
       'head': 'fur', 'bear_nude': 'fur'}


def lab(rgb):
    return cv2.cvtColor(np.clip(rgb * 255, 0, 255).astype(np.uint8), cv2.COLOR_RGB2LAB).astype(np.float32) \
        * np.array([100 / 255, 1, 1], np.float32) - np.array([0, 128, 128], np.float32)


def blur_lab(img):
    return lab(cv2.GaussianBlur(img[..., :3], (0, 0), 4))


SLAB = blur_lab(SRC)
inside = SA > 0.02
feat_own = np.zeros((H, W), int) - 1
for i, k in enumerate(STACK):
    if k in FEAT:
        m = (FEAT[k][..., 3] > 0.5) & (feat_own < 0)
        feat_own[m] = i
# вся зона глаз, носа и рта с мягкой кромкой (+2 px): мех головы здесь — из генерации
feat_dil = cv2.dilate((sum(FEAT[k][..., 3] for k in FEAT) > 0.02).astype(np.uint8), disk(2)).astype(bool)


def ownership(order, layers):
    A = np.stack([layers[k][..., 3] for k in order])                 # n,H,W
    D = np.stack([np.linalg.norm(blur_lab(layers[k]) - SLAB, axis=-1) for k in order])
    cand = A > 0.5
    Dm = np.where(cand, D, 1e9)
    ok = cand & (Dm <= Dm.min(0)[None] + 12)
    first = np.where(ok.any(0), ok.argmax(0), -1)
    owner = np.full((H, W), -1)
    owner[inside & (first >= 0)] = first[inside & (first >= 0)]
    owner[feat_dil] = order.index('head_base')        # под глазами, носом и ртом — голова
    return A, D, cand, owner


# капюшон, проход 1: весь капюшон сверху — какая его часть видна на исходнике поверх головы.
# Передний край — видимая на голове часть (+10 px); задняя часть (с подкладкой за мордочкой)
# заходит под край на 6 px, шва нет.
pre = ['hood'] + [k for k in STACK if k not in FEAT and not k.startswith('hood')]
_, _, _, own0 = ownership(pre, dict(L, hood=G['hood']))
on_head = (L['head'][..., 3] > 0.5) | (earsum > 0.5) & (G['head'][..., 3] > 0.5)
hv = (own0 == 0) & on_head
rim_m = cv2.dilate(hv.astype(np.uint8), disk(10)).astype(bool) & on_head
L['hood_rim'] = G['hood'].copy(); L['hood_rim'][..., 3] *= soft(rim_m)
L['hood_back'] = G['hood'].copy()          # целиком: под передним краем — нахлёст, без шва
# --- шаг 5: видимые зоны (кому принадлежит каждая точка исходника) ----------
order = [k for k in STACK if k not in FEAT]
A, D, cand, owner = ownership(order, L)
# дыры: точка исходника, которой не нашлось слоя — ближайший по цвету слой в радиусе 25 px
gap = inside & (owner < 0) & (feat_own < 0)
STATS['gap_px_before'] = int(gap.sum())
if gap.any():
    near = np.stack([cv2.dilate((a > 0.3).astype(np.uint8), disk(25)).astype(bool) for a in A])
    Dg = np.where(near, D, 1e9)
    best = Dg.argmin(0)
    okg = gap & (Dg.min(0) < 1e8)
    owner[okg] = best[okg]
STATS['gap_px_after'] = int((inside & (owner < 0) & (feat_own < 0)).sum())

# ровные границы: каждая точка — части, которой больше всего вокруг (размытие 3 px). В покое
# картинка не меняется: по обе стороны границы стоят точные пиксели исходника.
_best = np.full((H, W), -1.0, np.float32); _sm = owner.copy()
for _i in range(len(order)):
    _b = cv2.GaussianBlur((owner == _i).astype(np.float32), (0, 0), 3)
    _u = _b > _best
    _best[_u] = _b[_u]; _sm[_u] = _i
_sm[~inside] = -1
_sm[feat_dil] = order.index('head_base')
STATS['smoothed_px_changed'] = int((_sm != owner).sum())
owner = _sm

# прогноз по одному порядку слоёв (без цвета) — для IoU
pred_first = np.where(cand.any(0), cand.argmax(0), -1)
# --- шаг 6: цвет, шов, сборка слоёв -----------------------------------------
vis = {k: (owner == i) & ~feat_dil for i, k in enumerate(order)}


def match_lab(gen_lab, gen_px, ref_px):
    out = gen_lab.copy()
    q = np.linspace(0, 1, 257)
    for c in range(3):
        gq = np.quantile(gen_px[:, c], q); rq = np.quantile(ref_px[:, c], q)
        gq = np.maximum.accumulate(gq + np.arange(257) * 1e-6)
        out[..., c] = np.interp(gen_lab[..., c], gq, rq)
    return out


def from_lab(L_):
    x = (L_ + np.array([0, 128, 128], np.float32)) / np.array([100 / 255, 1, 1], np.float32)
    return cv2.cvtColor(np.clip(x, 0, 255).astype(np.uint8), cv2.COLOR_LAB2RGB).astype(np.float32) / 255


SL = lab(SRC[..., :3])
matref = {}
for m in ('fur', 'blue', 'yellow'):
    mm = np.zeros((H, W), bool)
    for k in order:
        if MAT[k] == m:
            mm |= vis[k]
    matref[m] = cv2.erode(mm.astype(np.uint8), disk(3)).astype(bool)


CONTACT_PX, UNDER_PX = 10, 12
# у каждой видимой зоны — ближайшая часть сверху (меньший индекс) и расстояние до неё
SOLID = SA > 0.98


def upper_near(i):
    up = (owner >= 0) & (owner < i) & ~feat_dil
    if not up.any():
        return None, None
    dist, lab_ = cv2.distanceTransformWithLabels((~up).astype(np.uint8), cv2.DIST_L2, 5,
                                                 labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(up)
    who = owner[ys[lab_ - 1], xs[lab_ - 1]]
    return dist, who


EXT = []          # (индекс части сверху, маска, альфа, цвет) — переход у соседа сверху


def build(k, V, idx=None, trim_outside=True):
    g = L[k]
    a = g[..., 3].copy()
    gl = lab(g[..., :3])
    Ve = cv2.erode(V.astype(np.uint8), disk(3)).astype(bool) & (a > 0.5)
    st = {'visible_px': int(V.sum()), 'layer_px': int((a > 0.5).sum())}
    if Ve.sum() >= 3000:
        ref, genpx, how = SL[Ve], gl[Ve], 'own_visible'
    else:
        ref, genpx, how = SL[matref[MAT[k]]], gl[a > 0.5], 'material'
    de = float(np.linalg.norm(genpx.mean(0) - ref.mean(0)))
    st['deltaE_before'] = round(de, 2); st['color_ref'] = how
    if de > 4:
        gl = match_lab(gl, genpx, ref)
        st['histogram_matched'] = True
        st['deltaE_after'] = round(float(np.linalg.norm((gl[Ve] if how == 'own_visible' else gl[a > 0.5]).mean(0) - ref.mean(0))), 2)
    grgb = from_lab(gl)                                  # чистая часть (из генерации, цвет подогнан)
    rgb = grgb.copy()
    if V.any():
        rgb[V] = SRC[..., :3][V]
        a[V] = SA[V]
    if idx is not None:
        dist, who = upper_near(idx)
        if dist is not None:
            # контактная кромка: в 10 px у соседа сверху часть плавно переходит в чистую
            # (тень, ворс, подгиб соседа уходят в него самого — мягкой кромкой)
            band = V & SOLID & (dist <= CONTACT_PX)
            if band.any():
                w = np.clip(dist / CONTACT_PX, 0, 1)[..., None]
                lb = w * SRC[..., :3] + (1 - w) * grgb
                rgb[band] = lb[band]
                ea = np.clip(1 - dist / CONTACT_PX, 0, 1)
                ea = np.where(band, ea, 0)
                C = np.clip((SRC[..., :3] - (1 - ea[..., None]) * lb) / np.maximum(ea[..., None], 1e-3), 0, 1)
                for j in np.unique(who[band]):
                    m = band & (who == j)
                    EXT.append((int(j), k, m, ea, C))
                st['contact_px'] = int(band.sum())
        # слой выше владельца точки — прозрачен; ниже владельца на мягком внешнем крае — тоже
        a[(owner >= 0) & (owner > idx)] = 0
        a[(owner >= 0) & (owner < idx) & (SA < 0.98)] = 0
        # нахлёст: под частями сверху эта часть продолжается не меньше чем на 12 px
        under = cv2.dilate(V.astype(np.uint8), disk(UNDER_PX)).astype(bool) & ~V & SOLID & inside \
            & (owner >= 0) & (owner < idx)
        need = under & (a < 0.99)
        if need.any():
            keep = a > 0.99
            if keep.any():
                fillc, _ = nearest_fill(rgb, keep)
                rgb[need & ~(a > 0.5)] = fillc[need & ~(a > 0.5)]
            a[need] = 1.0
            st['underlap_added_px'] = int(need.sum())
    if trim_outside:
        a[~inside] = 0                                      # за силуэтом исходника ничего нет
    out = np.dstack([rgb, a])
    out[out[..., 3] <= 0.004] = 0
    STATS[k] = st
    return out


FINAL = {}
for i, k in enumerate(order):
    FINAL[k] = build(k, vis[k], i)
# тень и ворс соседа (решение заказчика 13.12: «тени отдельными слоями»): если верхняя и нижняя часть
# двигаются вместе (одна группа) — кромка в верхней части; если порознь — отдельный слой shadow_<верхняя>
# прямо под ней (в покое картинка та же; в Rive — за верхней частью, с обрезкой по нижней)
MOVE = {'hood_rim': 'head', 'hood_back': 'head', 'head_base': 'head', 'ear_left': 'head', 'ear_right': 'head',
        'torso': 'torso', 'shirt': 'torso', 'shorts': 'torso', 'arm_left': 'arm_l', 'sleeve_left': 'arm_l',
        'arm_right': 'arm_r', 'sleeve_right': 'arm_r', 'leg_left': 'leg_l', 'leg_right': 'leg_r'}
SHADOW = {}
for j, lk, m, ea, C in EXT:
    k = order[j]
    if MOVE[k] == MOVE[lk]:
        F_ = FINAL[k]
    else:
        F_ = SHADOW.setdefault('shadow_' + k, np.zeros((H, W, 4), np.float32))
    upd = m & (ea > F_[..., 3])
    F_[..., :3][upd] = C[upd]
    F_[..., 3][upd] = ea[upd]
    key = 'contact_from_below_px' if MOVE[k] == MOVE[lk] else 'shadow_px'
    STATS[k][key] = STATS[k].get(key, 0) + int(upd.sum())
for k, v in list(SHADOW.items()):
    if (v[..., 3] > 0.02).sum() < 200:                 # крошечная — обратно в саму часть
        u = k[len('shadow_'):]
        upd = v[..., 3] > FINAL[u][..., 3]
        FINAL[u][upd] = v[upd]
        del SHADOW[k]
for k, v in SHADOW.items():
    FINAL[k] = v
json.dump(sorted(SHADOW), open('work/shadows.json', 'w'))
STATS['shadow_layers'] = sorted(SHADOW)
# голова под лицом: точки, которые взяли глаза/нос/рот, — из генерации (мех), с мягким переходом
for k in FEAT:
    FINAL[k] = FEAT[k]
# скрытое место 6: под носом и ртом у головы без лица — мех щеки исходника (сдвиг на 175 px влево),
# без выпуклой мордочки из генерации; край мягкий
hb = FINAL['head_base']
nm = ((FEAT['nose'][..., 3] + FEAT['mouth'][..., 3]) > 0.02).astype(np.uint8)
reg = cv2.dilate(nm, disk(6)).astype(np.float32)
wreg = cv2.GaussianBlur(reg, (0, 0), 2.5)[..., None]
shifted = np.roll(SRC[..., :3], 175, axis=1)          # точка (x, y) берёт мех из (x − 175, y)
hb[..., :3] = wreg * shifted + (1 - wreg) * hb[..., :3]
STATS['head_base']['muzzle_replaced_px'] = int((reg > 0).sum())
# скрытое место 7: голубая полоса у низа туловища — мех туловища на 40 px выше
T_ = FINAL['torso']
tl = lab(T_[..., :3]); tm_ = T_[..., 3] > 0.5
bmed = float(np.median(tl[..., 2][tm_]))
blue = tm_ & (tl[..., 2] < bmed - 10)
blue = cv2.dilate(blue.astype(np.uint8), disk(3)).astype(bool) & tm_
if blue.any():
    up = np.roll(T_[..., :3], -40, axis=0)
    wb = cv2.GaussianBlur(blue.astype(np.float32), (0, 0), 1.5)[..., None]
    T_[..., :3] = wb * up + (1 - wb) * T_[..., :3]
STATS['torso']['blue_strip_replaced_px'] = int(blue.sum())
# чистка закрытых мест (замечание 13.12, крошки при движении): рваный контур сглажен, мелкие дырки заделаны,
# оторванные островки убраны; видимые в покое пиксели не трогаются
for k in list(order) + [n for n in FINAL if n.startswith('shadow_')]:
    if k.startswith('shadow_'):
        F_ = FINAL[k]
        n_, lab_, st_, _ = cv2.connectedComponentsWithStats((F_[..., 3] > 0.02).astype(np.uint8), 8)
        small = np.isin(lab_, [i for i in range(1, n_) if st_[i, 4] < 60])
        F_[small] = 0
        continue
    F_ = FINAL[k]
    V = vis[k]
    a = F_[..., 3]
    solid = (a > 0.5).astype(np.uint8)
    # 1) дырки внутри части (до 600 точек) — заделать цветом соседей
    ff = solid.copy(); mk = np.zeros((H + 2, W + 2), np.uint8); cv2.floodFill(ff, mk, (0, 0), 1)
    holes = (ff == 0)
    n_, lab_, st_, _ = cv2.connectedComponentsWithStats(holes.astype(np.uint8), 8)
    holes = np.isin(lab_, [i for i in range(1, n_) if st_[i, 4] <= 600]) & ~V
    # 2) рваный контур в закрытом месте — сгладить (открытие и закрытие кругом 5 px)
    sm = cv2.morphologyEx(cv2.morphologyEx(solid | holes.astype(np.uint8), cv2.MORPH_OPEN, disk(5)), cv2.MORPH_CLOSE, disk(5))
    # 3) оторванные островки (меньше 1 % самой части и не больше 400 точек) — убрать
    n_, lab_, st_, _ = cv2.connectedComponentsWithStats(sm, 8)
    if n_ > 1:
        big = st_[1:, 4].max()
        sm = np.isin(lab_, [i for i in range(1, n_) if st_[i, 4] > min(400, 0.01 * big)]).astype(np.uint8)
    new_a = np.clip(cv2.GaussianBlur(sm.astype(np.float32), (0, 0), 0.8), 0, 1)
    hidden = ~V
    changed = hidden & (np.abs(new_a - a) > 0.02)
    if changed.any():
        fillc, _ = nearest_fill(F_[..., :3], (a > 0.9) & (sm > 0))
        grow = changed & (new_a > a)
        F_[..., :3][grow] = fillc[grow]
        F_[..., 3][hidden] = np.minimum(np.maximum(new_a, 0), 1)[hidden] * (a[hidden] > 0.004) + \
            np.where(a[hidden] <= 0.004, new_a[hidden] * (sm[hidden] > 0), 0)
        F_[F_[..., 3] <= 0.004] = 0
    STATS.setdefault(k, {})['cleanup_changed_px'] = int(changed.sum())
# запасная голова с лицом: лицо и мех — из исходника там, где видна голова
Vh = (vis['head_base'] | feat_dil) & (L['head'][..., 3] > 0.5)
FINAL['head'] = build('head', Vh)
FINAL['bear_nude'] = build('bear_nude', np.zeros((H, W), bool), trim_outside=False)

# IoU видимой зоны: силуэт сгенерированной части (альфа > 0,5) против её видимой зоны на исходнике
# (альфа исходника > 0,5) — в окрестности зоны 15 px, без зон частей выше неё
solid = SA > 0.5
for i, k in enumerate(order):
    v = vis[k] & solid
    if v.sum() < 2000:
        STATS[k]['iou_visible'] = None
        continue
    higher = feat_dil.copy()
    for j in range(i):
        higher |= vis[order[j]]
    zone = cv2.dilate(vis[k].astype(np.uint8), disk(15)).astype(bool) & ~higher & solid
    g = (L[k][..., 3] > 0.5) & zone
    STATS[k]['iou_visible'] = round(float((g & v).sum() / (g | v).sum()), 3)

for k, v in FINAL.items():
    Image.fromarray(np.clip(v * 255 + 0.5, 0, 255).astype(np.uint8)).save(f'layers/{k}.png')
json.dump(STATS, open('work/stats.json', 'w'), indent=1, default=int)
print(json.dumps({k: v for k, v in STATS.items()}, indent=0, default=int)[:4000])

# отладка: карта владельцев
pal = np.array([[230, 25, 75], [60, 180, 75], [255, 225, 25], [0, 130, 200], [245, 130, 48], [145, 30, 180],
                [70, 240, 240], [240, 50, 230], [210, 245, 60], [250, 190, 212], [0, 128, 128], [220, 190, 255],
                [170, 110, 40], [255, 250, 200], [128, 0, 0]], np.uint8)
vis_img = np.zeros((H, W, 3), np.uint8)
for i, k in enumerate(order):
    vis_img[owner == i] = pal[i % len(pal)]
vis_img[feat_dil] = 0
gp = inside & ~np.isin(owner, range(len(order))) & (feat_own < 0)
vis_img[gp] = 255
Image.fromarray(vis_img).resize((W // 2, H // 2)).save('work/owner_map.png')
print('legend', {k: pal[i % len(pal)].tolist() for i, k in enumerate(order)})
