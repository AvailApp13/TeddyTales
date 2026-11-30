"""Подложки генерации поднятых лапок (`docs/paws/plan.md`, п. 5.2, 1.3; этап Б).

    PYTHONHASHSEED=0 python3 tool/paws/plates.py <проект RML> \\
        [--out assets_src/rive/paws/boy/plates] [--theta 100] [--size 1404] \\
        [--sheet лист.png] [--stand кадр_стенда_покоя.png]

`--sheet` — лист для просмотра: три подложки, крупно плечо и подмышка
обеих рук на `_tex` и `_flat`, бок подсказки, лицо подложки рядом с лицом
кадра стенда (`--stand`, рядом с ним `meta.json` стенда).

Проект — RML-проект сборки нового лица мальчика (тот, из которого собран
`assets/rive/bear_boy_v3.riv`; `boy` — свежая сборка во временной папке).
Только мальчик: девочка — после её шага А.

Что пишется (кадр F из `geometry.json`: холст px x −24…1380, y 460…1864,
за краем холста и вокруг мишки — ровно #808080; артборд = 0,6298·px_F +
(70,81; 140,41) при размере 1404):

- `boy_p100_tex.png` — подложка позы: кадр рига на θ = 100° (обе руки), как
  есть, с нашей фактурой;
- `boy_p100_flat.png` — то же, рукава (с ластовицей подмышки) — ровная
  заливка среднего цвета ткани со светотенью поперёк руки (±8 L, наружная —
  она на поднятой руке сверху — светлее), у манжеты полоса подгибки 14 px
  из нашего рукава; лапы, тело, голова — как в `_tex`; тень кромки капюшона
  (`hood_shade_*`), которая на 100° лежит на корне рукава, на `_flat` на
  рукав не кладётся — свет рукава там заданный;
- `boy_side_hint.png` — подсказка бока (Б1): покой без рук и лап, кофта без
  тени руки; скрытые зоны кофты (где в покое лежали руки) — ровная заливка
  цветом соседней видимой ткани, к контуру темнее (−10 L на 20 px); контур
  — C_s из `geometry.json`, сглаженный сплайном и продолженный касательной
  вверх под кромку капюшона; кофта за контуром выше угла P (прямой срез
  плеча, свой край) убрана, плечо между кромкой и верхом рукава покоя —
  тоже скрытая зона;
- `boy_p100_flags.json`, `boy_side_flags.json` — флаги для фраз промта
  (п. 5.4): перекрытие лапы с капюшоном / головой, %; рукав за головой,
  ед.²; бант — нет у мальчика; расстояние центра лапы (и ближней точки
  лапы) до центров глаз, ед.; годна ли поза (лапа не ближе 40 ед.).

Поза — ровно тот путь, которым проверки сборки ставят угол θ
(`checks.raise_pose_keys` в `checks.sweep_frames`, `idle_life` с 0):
`e_arm_*1` на θ, ключица по плечевому ритму, бок по `side_law`,
`shirt_flat` / угол кофты / отворот по θ, ключи формы рукава по лестнице
(`arm_keys.ladder_vertices`, на 100° — P100 целиком: перед рукава — жёсткая
рука, ластовица — в кадре). Локоть и кисть — в покое (прямые). Слоёв света
нет. Проверка: тот же кадр через клипы лестницы самого файла (`aop_*_100`,
`aop_*_low`, `aop_*_fill` — что смешивает приложение) — разница вершин и
пикселей пишется во флаги.

Лицо — как в приложении в покое (кадр стенда): поверх `idle_life` с 0 —
петля настроения `mood_happy` с 0 (её рисует приложение при нынешних
показателях): рот-улыбка, щёки, брови, бусины, уши. Каналы тела этой петли
(ключицы, бёдра, дыхание, ноги) не берутся — тело ровно как у проверок.

Размер — 1404 (по умолчанию): один пиксель подложки = пиксель картинок
слоёв в покое, наша вязка без пересчёта; модели сами приводят вход к своему
размеру, ответ задаётся явно (2048, п. 5.3), масштаб приёмки s = W/1404
(п. 1.3). 2048 только растянул бы ту же фактуру (`--size 2048` — рендер
сразу в 2048, если понадобится).
"""
import argparse
import hashlib
import json
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.interpolate import UnivariateSpline

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
import arm_keys  # noqa: E402
import checks as C  # noqa: E402
import render as R  # noqa: E402

BG = '#808080'
SIZE = 1404
THETA = 100.0
OUT = os.path.join(ROOT, 'assets_src', 'rive', 'paws', 'boy', 'plates')
NAME = C.NAME
GEOM = C.GEOM['boy']

# Лицо как в приложении: петля настроения поверх `idle_life` (кадр стенда,
# плитки 46–49, — улыбка `mood_happy`). Каналы тела петли — как у проверок.
FACE_MOOD = ('mood_happy', 0.0)
BODY_PREFIX = ('e_hips', 'e_breath', 'e_clav_', 'e_leg_', 'e_shin_', 'e_arm_', 'e_hand_', 'e_chest',
               'e_belly', 'e_head', 'e_hood', 'e_side_', 'e_neck', 'shirt_', 'sleeve_', 'paw_')

# _flat (п. 5.2)
LIGHT_L = 8.0            # ±L светотени поперёк руки
HEM_PX = 14.0            # полоса подгибки из нашего рукава, px кадра 1404
HEM_SOFT = 1.5           # px: мягкий переход полосы
HEM_EXT = 12.0           # px: край манжеты продолжен за углы
SLICE_PX = 2.0           # px: шаг срезов поперёк руки
SLICE_SIGMA = 10.0       # px: сглаживание краёв руки вдоль оси
LIGHT_BLUR = 4.0         # px: сглаживание светотени
RIM_PX = 6.0             # px от края рукава — не в средний цвет ткани
# подсказка бока (п. 5.2)
SIDE_DARK_L = 10.0       # −L у контура
SIDE_DARK_PX = 20.0      # на столько px внутрь затемнение гаснет
SIDE_NEAR_PX = 40.0      # средний цвет — видимой кофты в стольких px от скрытой зоны
SPLINE_RMS = 0.3         # ед.: сглаживание сплайна контура (средний отход от ломаной)
UNDER_HOOD = 8.0         # ед.: контур продолжен вверх под кромку капюшона на столько

ARM_LAYERS = {s: [f'sleeve_{NAME[s]}_img', f'sleeve_tail_{s}_img', f'paw_{NAME[s]}_img'] for s in C.SIDES}
HOOD_SHADE = [f'hood_shade_{s}_img' for s in C.SIDES]


# --- цвет ----------------------------------------------------------------------------------
_M = np.array([[0.4124564, 0.3575761, 0.1804375], [0.2126729, 0.7151522, 0.0721750],
               [0.0193339, 0.1191920, 0.9503041]])
_WHITE = np.array([0.95047, 1.0, 1.08883])
_E = 6 / 29


def to_lab(rgb):
    rgb = np.asarray(rgb, np.float64)
    c = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    xyz = c @ _M.T / _WHITE
    f = np.where(xyz > _E ** 3, np.cbrt(xyz), xyz / (3 * _E * _E) + 4 / 29)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def from_lab(lab):
    lab = np.asarray(lab, np.float64)
    fy = (lab[..., 0] + 16) / 116
    f = np.stack([fy + lab[..., 1] / 500, fy, fy - lab[..., 2] / 200], -1)
    xyz = np.where(f > _E, f ** 3, 3 * _E * _E * (f - 4 / 29)) * _WHITE
    c = xyz @ np.linalg.inv(_M).T
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, 12.92 * c, 1.055 * c ** (1 / 2.4) - 0.055)


def over(top, bottom):
    """srcOver премультиплированных кадров."""
    return top + bottom * (1 - top[..., 3:4])


def straight(pm):
    a = pm[..., 3:4]
    return np.where(a > 1e-6, pm[..., :3] / np.maximum(a, 1e-6), 0.0)


def flatten(pm, bg=BG):
    col = np.array(R._bg(bg), np.float32)
    return pm[..., :3] + col * (1 - pm[..., 3:4])


def to8(rgb):
    return (np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)


# --- состояние кадра -------------------------------------------------------------------------
def plate_state(rig, pose=None, anims=()):
    """State кадра подложки: `idle_life` с 0 (как `checks.frame_state`),
    лицо и уши — из петли настроения приложения (FACE_MOOD), каналы её тела
    отброшены; поверх — поза `pose` (как у проверок). → (State, имена лица)."""
    st = R.State(rig, [('idle_life', 0.0)] + list(anims))
    mood = R.State(rig, [('idle_life', 0.0), FACE_MOOD])
    face = set()
    for (cid, attr), val in mood.vals.items():
        name = rig.comps[cid].name
        if name.startswith(BODY_PREFIX) or abs(val - st.get(cid, attr)) < 1e-12:
            continue
        st.vals[(cid, attr)] = val
        face.add(name)
    if pose:
        st._pose(pose)
    return st, sorted(face)


def raise_state(rig, theta):
    """Поза θ обеих рук — путь проверок (`checks.raise_pose_keys`)."""
    pose = C.raise_pose_keys(rig, 'lr', theta)
    st, face = plate_state(rig, pose)
    return st, pose, face


def app_state(rig, theta):
    """Тот же угол через клипы лестницы файла — как смешивает приложение
    (`arm_clips.resolve`: `apply(aop_k, 1)`, `apply(aop_k+1, t)`, отворот,
    угол кофты): кости — та же поза, вершины — из клипов `aop_*`."""
    import arm_clips
    pose = C.raise_pose(['l', 'r'], theta, rig=rig)
    anims = []
    for s in C.SIDES:
        anims += [(f'aop_{s}_{k}', 0.0, t) for k, t in arm_clips.ladder_clips(theta)]
        if arm_clips.flap_up(theta):
            anims.append((f'aop_{s}_low', 0.0, 1.0))
        f = arm_clips.fill_law(theta)
        if f > 0:
            anims.append((f'aop_{s}_fill', 0.0, f))
    st, _ = plate_state(rig, pose, anims)
    return st, anims


def layer_groups(rig, st, v, groups):
    """Премультиплированные кадры групп слоёв (каждая — в своём порядке)."""
    return [R.render(rig, st=st, view=v, only=g, premultiplied=True) for g in groups]


def split_order(rig):
    """Порядок групп снизу вверх для подложки позы: всё ниже рук, затем по
    сторонам лапа и рукав (в порядке отрисовки), сверху тени кромки и
    отворот. → [(имя, слои)]."""
    names = [rig.comps[c].name for c in rig.draw_order]           # снизу вверх
    arm_all = set(sum(ARM_LAYERS.values(), []))
    shade = [n for n in names if n.startswith('hood_shade_')]
    flap = [n for n in names if n.startswith('hood_flap_')]
    first = min(names.index(n) for n in arm_all if n in names)
    below = [n for n in names[:first] if n not in arm_all and n not in shade + flap]
    groups = [('below', below)]
    for n in names[first:]:
        if n in shade + flap or n not in arm_all:
            if n not in shade + flap:
                raise SystemExit(f'plates: слой {n} между руками — порядок не тот, что в плане (Р3)')
            continue
        groups.append((n, [n]))
    if max(names.index(n) for n in shade) > min(names.index(n) for n in flap):
        raise SystemExit('plates: тени кромки над отворотом — порядок не тот, что в плане (Р3)')
    groups += [('shade', shade), ('flap', flap)]
    return groups


# --- рукав ровной заливкой (_flat) ----------------------------------------------------------
def web_triangles(rig, layer, side):
    """Треугольники ластовицы слоя рукава (точки после `base`, `underarm`)."""
    meta = arm_keys._meta(rig)
    m = rig.meshes[rig.find(layer)]
    if not meta or side not in meta:
        return np.zeros(len(m.tri), bool)
    ms = meta[side]
    base, n = ms['base'], ms['N'] * (ms['rows'] + 1)
    return ((m.tri >= base) & (m.tri < base + n)).any(1)


def cuff_edge_frame(rig, st, v, side):
    """Край манжеты (`geometry.json` cuff.edge, покой) — в кадре: везёт перед
    рукава (без ластовицы), px кадра."""
    import underarm
    layer = f'sleeve_{NAME[side]}_img'
    cid = rig.find(layer)
    P0, _, tri = R.State(rig).image_geometry(cid)
    P1 = st.image_geometry(cid)[0]
    front = tri[~web_triangles(rig, layer, side)]
    pts = underarm.carry(P0, P1, front, np.array(GEOM['cuff'][side]['edge'], float))
    px = R.mapply(v.m, pts)
    # концы — продолжены на HEM_EXT px по касательной: углы манжеты внутри полосы
    a = (px[0] - px[1]) / np.linalg.norm(px[0] - px[1])
    b = (px[-1] - px[-2]) / np.linalg.norm(px[-1] - px[-2])
    k = v.w / 1404.0
    return np.vstack([px[0] + a * HEM_EXT * k, px, px[-1] + b * HEM_EXT * k])


def arm_axes(rig, st, v, side, paw_alpha):
    """Ось руки в кадре: начало — ось плеча (кость `b_arm_<s>1`), направление —
    к центру лапы; наружная сторона — нормаль покоя наружу (−arm_normal),
    повёрнутая с рукой. → (O, d, n) в px кадра."""
    w, o_art, _ = R.bone_world(rig, f'b_arm_{side}1', st)
    w0 = R.bone_world(rig, f'b_arm_{side}1', R.State(rig))[0]
    T = R.mmul(w, R.minv(w0))
    O = R.mapply(v.m, np.array([o_art]))[0]
    ys, xs = np.nonzero(paw_alpha > 0.5)
    pc = np.array([xs.mean() + 0.5, ys.mean() + 0.5])
    d = (pc - O) / np.linalg.norm(pc - O)
    nr = -np.array(GEOM['arm_normal'][side], float)
    n = np.array([T[0] * nr[0] + T[2] * nr[1], T[1] * nr[0] + T[3] * nr[1]])
    n -= d * (n @ d)
    n /= np.linalg.norm(n)
    return O, d, n


def cross_u(alpha, O, d, n):
    """Положение поперёк руки u ∈ [−1; 1] (−1 — нижняя / внутренняя сторона,
    +1 — наружная): срезы поперёк оси через SLICE_PX, края среза сглажены
    вдоль оси. → (u H×W, маска)."""
    H, W = alpha.shape
    ys, xs = np.nonzero(alpha > 0.02)
    p = np.stack([xs + 0.5, ys + 0.5], 1) - O
    s, t = p @ d, p @ n
    b = np.floor((s - s.min()) / SLICE_PX).astype(int)
    nb = int(b.max()) + 1
    solid = alpha[ys, xs] > 0.5
    lo, hi = np.full(nb, np.inf), np.full(nb, -np.inf)
    np.minimum.at(lo, b[solid], t[solid])
    np.maximum.at(hi, b[solid], t[solid])
    ok = np.isfinite(lo)
    idx = np.arange(nb)
    lo = np.interp(idx, idx[ok], lo[ok])
    hi = np.interp(idx, idx[ok], hi[ok])
    sg = SLICE_SIGMA / SLICE_PX
    lo = ndimage.gaussian_filter1d(lo, sg, mode='nearest')
    hi = ndimage.gaussian_filter1d(hi, sg, mode='nearest')
    u = np.clip(2 * (t - lo[b]) / np.maximum(hi[b] - lo[b], 1.0) - 1, -1, 1)
    U = np.zeros((H, W))
    U[ys, xs] = u
    return U, alpha > 0.02


def blur_in(field, mask, sigma):
    """Гладкое поле внутри маски (нормированная свёртка)."""
    m = mask.astype(np.float64)
    a = ndimage.gaussian_filter(field * m, sigma)
    b = ndimage.gaussian_filter(m, sigma)
    return np.where(b > 1e-6, a / np.maximum(b, 1e-6), 0.0)


def fabric_lab(sleeves, bands):
    """Средний цвет ткани рукавов (Lab) — без полосы подгибки и края."""
    vals = []
    for pm, band in zip(sleeves, bands):
        a = pm[..., 3]
        inner = cv2.erode((a > 0.98).astype(np.uint8), R.disk(RIM_PX)) > 0
        sel = inner & (band < 0.01)
        vals.append(to_lab(straight(pm)[sel]))
    return np.concatenate(vals).mean(0)


def flat_sleeve(pm, lab0, u, band):
    """Рукав ровной заливкой: Lab(L0 + 8·u, a0, b0), прозрачность — наша;
    в полосе подгибки — наш рукав."""
    mask = pm[..., 3] > 0.02
    dl = blur_in(LIGHT_L * u, mask, LIGHT_BLUR)
    lab = np.empty(pm.shape[:2] + (3,))
    lab[..., 0] = lab0[0] + dl
    lab[..., 1], lab[..., 2] = lab0[1], lab0[2]
    rgb = from_lab(lab).astype(np.float32)
    flat = np.concatenate([rgb * pm[..., 3:4], pm[..., 3:4]], -1)
    w = band[..., None].astype(np.float32)
    return pm * w + flat * (1 - w), dl


def hem_band(shape, edge_px, alpha, width=HEM_PX):
    """Вес полосы подгибки: 1 в width px от края манжеты (внутри рукава)."""
    img = np.full(shape, 255, np.uint8)
    pts = np.round(edge_px * 8).astype(np.int32).reshape(-1, 1, 2)
    cv2.polylines(img, [pts], False, 0, 1, cv2.LINE_8, 3)
    dist = cv2.distanceTransform(img, cv2.DIST_L2, 5)
    t = np.clip((width + HEM_SOFT - dist) / (2 * HEM_SOFT), 0, 1)
    return (t * t * (3 - 2 * t)) * (alpha > 0.02)


# --- подложка позы ---------------------------------------------------------------------------
def pose_plate(rig, theta=THETA, size=SIZE):
    v = R.View.frame_f(rig, size)
    k = size / 1404.0
    st, pose, face = raise_state(rig, theta)
    groups = split_order(rig)
    imgs = dict(zip([g for g, _ in groups], layer_groups(rig, st, v, [ls for _, ls in groups])))
    # _tex: группы по порядку = кадр целиком
    tex = None
    for g, _ in groups:
        tex = imgs[g] if tex is None else over(imgs[g], tex)
    direct = R.render(rig, st=st, view=v, premultiplied=True)
    comp_err = float(np.abs(direct - tex).max())
    # _flat: рукава ровной заливкой
    sleeves, bands, us, info = {}, {}, {}, {}
    for s in C.SIDES:
        L = f'sleeve_{NAME[s]}_img'
        pm = imgs[L]
        tail = f'sleeve_tail_{s}_img'
        if tail in imgs and imgs[tail][..., 3].max() > 0.004:
            raise SystemExit(f'plates: на {theta}° виден {tail} — угол кофты не тот (п. 2.8)')
        edge = cuff_edge_frame(rig, st, v, s)
        bands[s] = hem_band(pm.shape[:2], edge, pm[..., 3], HEM_PX * k)
        O, d, n = arm_axes(rig, st, v, s, imgs[f'paw_{NAME[s]}_img'][..., 3])
        us[s], _ = cross_u(pm[..., 3], O, d, n)
        sleeves[s] = pm
        info[s] = dict(axis_px=[round(float(x), 2) for x in O], dir=[round(float(x), 4) for x in d],
                       outer_normal=[round(float(x), 4) for x in n],
                       cuff_edge_px=[[round(float(a), 1), round(float(b), 1)] for a, b in edge[[0, -1]]])
    lab0 = fabric_lab([sleeves[s] for s in C.SIDES], [bands[s] for s in C.SIDES])
    flat = None
    dls = {}
    arm_a = np.maximum(*[sleeves[s][..., 3] for s in C.SIDES])
    shade_on_sleeve = float((imgs['shade'][..., 3] * arm_a).max())
    for g, _ in groups:
        img = imgs[g]
        for s in C.SIDES:
            if g == f'sleeve_{NAME[s]}_img':
                img, dls[s] = flat_sleeve(img, lab0, us[s], bands[s])
        if g == 'shade':
            # тень кромки капюшона на поднятом рукаве — часть его света в
            # кадре рига; на _flat свет рукава — заданный (±8 L), поэтому
            # тень ложится только мимо рукава
            img = img * (1 - arm_a[..., None])
        flat = img if flat is None else over(img, flat)
    return dict(view=v, state=st, pose=pose, face=face, tex=tex, flat=flat, direct_err=comp_err,
                shade_on_sleeve=shade_on_sleeve, shade_px=int(((imgs['shade'][..., 3] > 0.01) & (arm_a > 0.5)).sum()),
                imgs=imgs, bands=bands, us=us, dls=dls, lab0=lab0, info=info, size=size, theta=theta)


def app_check(rig, res):
    """Кадр через клипы `aop_*` файла против кадра пути проверок."""
    st_app, anims = app_state(rig, res['theta'])
    st = res['state']
    dv = 0.0
    for s in C.SIDES:
        cid = rig.find(f'sleeve_{NAME[s]}_img')
        dv = max(dv, float(np.abs(st.image_geometry(cid)[0] - st_app.image_geometry(cid)[0]).max()))
    img = R.render(rig, st=st_app, view=res['view'], premultiplied=True)
    di = float(np.abs(img - res['tex']).max()) * 255
    return dict(clips=[f'{n}@{m:g}' for n, _, m in anims], max_vertex_wu=round(dv, 6), max_pixel_255=round(di, 3))


# --- флаги ------------------------------------------------------------------------------------
def _art(v):
    ys, xs = np.mgrid[0:v.h, 0:v.w]
    return R.mapply(R.minv(v.m), np.stack([xs + 0.5, ys + 0.5], -1))


def pose_flags(rig, res):
    st, v = res['state'], res['view']
    art = _art(v)
    px_wu = 1.0 / v.m[0]                         # ед. на px кадра
    head_names = C.head_layers(rig)
    head = R.render(rig, st=st, view=v, only=head_names, premultiplied=True, vectors=False)[..., 3] > 0.5
    eyes = np.array(C.EYES)
    out = {}
    for s in C.SIDES:
        paw = res['imgs'][f'paw_{NAME[s]}_img'][..., 3]
        sleeve = res['imgs'][f'sleeve_{NAME[s]}_img'][..., 3] > 0.5
        pm = paw > 0.5
        names = [rig.comps[c].name for c in rig.draw_order]
        above = [n for n in names[names.index(f'sleeve_{NAME[s]}_img') + 1:] if n in head_names
                 or n.startswith('hood_flap_')]
        cover = R.render(rig, st=st, view=v, only=above, premultiplied=True)[..., 3] > 0.5 if above else \
            np.zeros_like(sleeve)
        w = paw / paw.sum()
        cen = np.array([(art[..., 0] * w).sum(), (art[..., 1] * w).sum()])
        pa = art[pm]
        near = min(float(np.hypot(pa[:, 0] - ex, pa[:, 1] - ey).min()) for ex, ey in eyes)
        ov = float((pm & head).sum() / max(pm.sum(), 1) * 100)
        out[s] = dict(
            paw_head_overlap_pct=round(ov, 2),
            sleeve_behind_head_wu2=round(float((sleeve & cover).sum()) * px_wu * px_wu, 2),
            paw_center_wu=[round(float(x), 2) for x in cen],
            paw_center_to_eyes_wu=[round(float(np.hypot(*(cen - e))), 2) for e in eyes],
            paw_nearest_to_eye_wu=round(near, 2),
            paw_area_wu2=round(float(pm.sum()) * px_wu * px_wu, 1),
        )
    worst = max(out[s]['paw_head_overlap_pct'] for s in C.SIDES)
    if worst <= 0:
        phrase = 'stays just outside the outline of the hood'
    elif worst <= 15:
        phrase = 'just touches the outer edge of the hood'
    else:
        phrase = 'overlaps the outer side of the hood'
    behind = max(out[s]['sleeve_behind_head_wu2'] for s in C.SIDES)
    near = min(out[s]['paw_nearest_to_eye_wu'] for s in C.SIDES)
    return dict(
        sides=out,
        bow=None,
        bow_note='у мальчика банта нет — перекрытие с хвостом банта и расстояние до него не считаются',
        eye_min_wu=C.EYE_MIN,
        usable=bool(near >= C.EYE_MIN),
        prompt_phrases=dict(
            paw_hood=f'each paw {phrase}',
            sleeve_behind=('each sleeve passes behind the lower edge of the hood and comes out beside it'
                           if behind > 0 else None),
            bow=None),
    )


# --- подсказка бока ---------------------------------------------------------------------------
def side_spline(s):
    """C_s, сглаженный сплайном x(y), продолженный вверх касательной до
    кромки капюшона + UNDER_HOOD. → (функция x(y), y0, y1, отход, ед.)."""
    pts = np.array(GEOM['C'][s], float)
    y, x = pts[:, 1], pts[:, 0]
    sp = UnivariateSpline(y, x, k=3, s=len(y) * SPLINE_RMS ** 2)
    # отход — там, где контур рисует заливка: выше угла P (ниже — видимая
    # кофта, её край свой)
    zone = y <= GEOM['P'][s][1]
    dev = float(np.abs(sp(y) - x)[zone].max())
    he = np.array(GEOM['hood_edge'][s], float)
    x0 = float(sp(y[0]))
    y_edge = float(np.interp(x0, he[:, 0], he[:, 1])) if he[0, 0] < he[-1, 0] else \
        float(np.interp(x0, he[::-1, 0], he[::-1, 1]))
    slope = float(sp.derivative()(y[0]))
    y_top = y_edge - UNDER_HOOD

    def fx(yy):
        yy = np.asarray(yy, float)
        return np.where(yy < y[0], x0 + slope * (yy - y[0]), sp(np.clip(yy, y[0], y[-1])))
    return fx, y_top, float(y[-1]), dev


def side_inside(v, s, fx, y0, y1, y_cut, ss=4):
    """Сторона тела от сглаженного контура (мягкий край, суперсэмплинг),
    сторона снаружи контура выше y_cut (там кофту рисует только контур) и
    расстояние до контура, px кадра."""
    H, W = v.h, v.w
    ys = (np.arange(H * ss) + 0.5) / ss
    xs = (np.arange(W * ss) + 0.5) / ss
    inv = R.minv(v.m)
    ay = inv[3] * ys + inv[5]                       # окно без поворота
    ax = inv[0] * xs + inv[4]
    cx = fx(np.clip(ay, y0, y1))
    sg = 1.0 if s == 'l' else -1.0
    inside = (sg * (ax[None, :] - cx[:, None]) >= 0) & (ay[:, None] >= y0) & (ay[:, None] <= y1)
    m = inside.reshape(H, ss, W, ss).mean((1, 3))
    cx_up = fx(np.minimum(ay, y1))                  # вверх — касательная, без обрезки
    outside = (sg * (ax[None, :] - cx_up[:, None]) < 0) & (ay[:, None] <= y_cut)
    o = outside.reshape(H, ss, W, ss).mean((1, 3))
    # расстояние до контура: ломаная контура в px кадра
    yy = np.linspace(y0, y1, 600)
    poly = R.mapply(v.m, np.stack([fx(yy), yy], 1))
    img = np.full((H, W), 255, np.uint8)
    cv2.polylines(img, [np.round(poly * 8).astype(np.int32).reshape(-1, 1, 2)], False, 0, 1, cv2.LINE_8, 3)
    dist = cv2.distanceTransform(img, cv2.DIST_L2, 5)
    return m, o, dist, poly


def hint_plate(rig, size=SIZE):
    """Подсказка бока (Б1): покой без рук, кофта без тени руки, скрытые
    зоны — ровная заливка с затемнением к контуру C_s (сплайн)."""
    v = R.View.frame_f(rig, size)
    k = size / 1404.0
    pose = {}
    for s in C.SIDES:
        pose[f'shirt_flat_{s}_img'] = {'opacity': 1.0}
        if f'shirt_fill_{s}_img' in rig.by_name:
            pose[f'shirt_fill_{s}_img'] = {'opacity': 1.0}
    st, face = plate_state(rig, pose)
    st_rest, _ = plate_state(rig)                   # покой как в файле: где лежат руки
    names = [rig.comps[c].name for c in rig.draw_order]
    arms = [n for s in C.SIDES for n in ARM_LAYERS[s] if n in names]
    shirt = [n for n in names if n.startswith(('shirt_img', 'shirt_flat_', 'shirt_fill_'))]
    i1 = max(names.index(n) for n in shirt)
    below = [n for n in names[:names.index('shirt_img')] if n not in arms]
    above = [n for n in names[i1 + 1:] if n not in arms and n not in HOOD_SHADE]
    pb, psh, pa = layer_groups(rig, st, v, [below, shirt, above])
    A = R.render(rig, st=st_rest, view=v, only=arms, premultiplied=True)[..., 3]
    hidden = np.clip(A, 0, 1)
    sh_a = psh[..., 3]
    # кофта, раздвинутая по x за свой бок (низ — свой подол, бок — сплайн)
    ext = cv2.dilate((sh_a > 0.5).astype(np.uint8), np.ones((1, int(2 * 24 * k) + 1), np.uint8)) > 0
    ext = cv2.GaussianBlur(ext.astype(np.float32), (0, 0), 0.7)
    sh_rgb = straight(psh)
    new = psh.copy()
    info = {}
    for s in C.SIDES:
        fx, y0, y1, dev = side_spline(s)
        inside, outside, dist, poly = side_inside(v, s, fx, y0, y1, GEOM['P'][s][1])
        half = np.zeros(hidden.shape, bool)
        xm = R.mapply(v.m, np.array([[512.0, 0.0]]))[0, 0]
        half[:, :int(xm)] = s == 'l'
        half[:, int(xm):] = s == 'r'
        hid = hidden * half
        # плечо между кромкой капюшона и верхом рукава покоя: в покое там
        # полупрозрачный срез кофты (`shirt_img`, α ≈ 0,5) или гладкая кайма
        # расправленной кофты — тоже скрытая зона: столбцы скрытой зоны
        # внутри контура продолжены вверх до верха контура (выше — капюшон)
        y_cut = R.mapply(v.m, np.array([[0.0, GEOM['P'][s][1]]]))[0, 1]
        rows = np.arange(hid.shape[0])[:, None]
        core = (hid > 0.5) & (inside > 0.5) & (rows <= y_cut)
        top = np.where(core.any(0), core.argmax(0), hid.shape[0])
        y_top = R.mapply(v.m, np.array([[0.0, y0]]))[0, 1]
        up = (rows < top[None, :] + 3 * k) & (rows >= y_top) & core.any(0)[None, :]   # +3 px — мягкий край рукава
        up = cv2.GaussianBlur(up.astype(np.float32), (0, 0), 0.7)
        hid = np.maximum(hid, up * half)
        zone = (hid > 0.5)
        near = (cv2.dilate(zone.astype(np.uint8), R.disk(SIDE_NEAR_PX * k)) > 0) & ~(
            cv2.dilate(zone.astype(np.uint8), R.disk(3 * k)) > 0)
        vis = near & (sh_a > 0.98) & (hidden < 0.01) & (inside > 0.99) & (dist > 6 * k) & half
        lab0 = to_lab(sh_rgb[vis]).mean(0)
        t = np.clip(dist / (SIDE_DARK_PX * k), 0, 1)
        dl = -SIDE_DARK_L * (1 - t * t * (3 - 2 * t))
        lab = np.empty(hidden.shape + (3,))
        lab[..., 0] = lab0[0] + dl
        lab[..., 1], lab[..., 2] = lab0[1], lab0[2]
        col = from_lab(lab).astype(np.float32)
        m = (inside * ext).astype(np.float32)[..., None]
        patch = np.concatenate([col * m, m], -1)
        h = hid[..., None].astype(np.float32)
        # кофта за сглаженным контуром выше угла P (прямой угол плеча над T,
        # зубец среза под кромкой, свой край бока) — убрана: там контур рисует
        # только сплайн; ниже P край кофты — видимый, свой
        new = new * (1 - (outside * half)[..., None].astype(np.float32))
        new = new * (1 - h) + patch * h
        info[s] = dict(fill_lab=[round(float(x), 2) for x in lab0],
                       fill_rgb=[int(x) for x in to8(from_lab(lab0))],
                       spline_max_dev_wu_above_P=round(dev, 2), contour_top_wu=round(y0, 2), contour_bottom_wu=round(y1, 2),
                       hidden_area_wu2=round(float((hid * inside).sum()) / (v.m[0] ** 2), 1),
                       visible_ref_px=int(vis.sum()))
        info[s]['_poly'] = poly
    out = over(pa, over(new, pb))
    return dict(view=v, state=st, face=face, img=out, hidden=hidden, info=info)


# --- лист для просмотра ------------------------------------------------------------------------
def _crop(img8, v, box, scale):
    x0, y0, x1, y1 = box
    p0 = R.mapply(v.m, np.array([[x0, y0]]))[0]
    p1 = R.mapply(v.m, np.array([[x1, y1]]))[0]
    im = Image.fromarray(img8).crop((int(p0[0]), int(p0[1]), int(p1[0]), int(p1[1])))
    return im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)


def _label(im, text):
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 7 * len(text) + 10, 16], fill=(0, 0, 0))
    d.text((5, 2), text, fill=(255, 255, 255))
    return im


def review_sheet(rig, pres, hres, path, stand=None):
    v = pres['view']
    tex8, flat8, hint8 = to8(flatten(pres['tex'])), to8(flatten(pres['flat'])), to8(flatten(hres['img']))
    W = 760
    row1 = [_label(Image.fromarray(a).resize((W, W), Image.LANCZOS), t) for a, t in
            ((tex8, 'boy_p100_tex'), (flat8, 'boy_p100_flat'), (hint8, 'boy_side_hint'))]
    # крупно: плечо и подмышка поднятой руки
    st = pres['state']
    crops = []
    for name, img in (('tex', tex8), ('flat', flat8)):
        for s in C.SIDES:
            ax = np.array(R.bone_world(rig, f'b_arm_{s}1', st)[1])
            pit = C.armpit_point(rig, st, s)
            pit = np.array(pit) if pit is not None else np.array(GEOM['P'][s])
            c = (ax + pit) / 2
            h = max(62.0, float(np.hypot(*(ax - pit))) / 2 + 30)
            box = (c[0] - h, c[1] - h, c[0] + h, c[1] + h)
            sc = 570 / (2 * h * v.m[0])
            crops.append(_label(_crop(img, v, box, sc).resize((570, 570), Image.LANCZOS),
                                f'{name} {s}: shoulder + armpit x{sc:.1f}'))
    # подсказка бока крупно и лицо против стенда
    row3 = []
    for s in C.SIDES:
        x = np.array(GEOM['C'][s])[:, 0].mean()
        box = (x - 70, 505, x + 70, 765)
        im = _crop(hint8, v, box, 570 / (260 * v.m[0]))
        row3.append(_label(im.resize((int(im.width * 570 / im.height), 570), Image.LANCZOS), f'hint {s} x{570 / 260:.1f}'))
    face_box = (390, 360, 634, 520)
    fim = _crop(tex8, v, face_box, 570 / (160 * v.m[0]))
    row3.append(_label(fim.resize((int(fim.width * 570 / fim.height), 570), Image.LANCZOS), 'plate face'))
    if stand:
        meta = json.load(open(os.path.join(os.path.dirname(stand), 'meta.json')))['artboard_to_frame_px']
        kk, ox, oy = meta['k'], meta['ox'], meta['oy']
        sim = Image.open(stand).convert('RGB').crop(tuple(int(round(c)) for c in (
            face_box[0] * kk + ox, face_box[1] * kk + oy, face_box[2] * kk + ox, face_box[3] * kk + oy)))
        row3.append(_label(sim.resize((int(sim.width * 570 / sim.height), 570), Image.LANCZOS), 'stand face (app)'))
    rows = [row1, crops, row3]
    width = max(sum(im.width for im in r) + 10 * (len(r) - 1) for r in rows)
    height = sum(max(im.height for im in r) for r in rows) + 20 * len(rows)
    sheet = Image.new('RGB', (width, height), (40, 40, 40))
    y = 0
    for r in rows:
        x = 0
        for im in r:
            sheet.paste(im, (x, y))
            x += im.width + 10
        y += max(im.height for im in r) + 20
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    sheet.save(path)
    return path


# --- запуск -----------------------------------------------------------------------------------
def md5(path):
    return hashlib.md5(open(path, 'rb').read()).hexdigest() if os.path.exists(path) else None


def frame_meta(v, size):
    k = 1.0 / v.m[0]
    return dict(size_px=size, frame_F_canvas_px=C.GEOM['frame_F']['px'], background=BG,
                art_from_plate=[round(k, 6), round(-v.m[4] * k, 4), round(-v.m[5] * k, 4)],
                note='артборд = k·px подложки + (bx; by); холст слоёв px = px подложки·1404/size + (−24; 460)')


def save_rgb(path, rgb):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    Image.fromarray(to8(rgb), 'RGB').save(path, optimize=True)


def main(argv=None):
    ap = argparse.ArgumentParser(description='Подложки генерации лапок мальчика (план, п. 5.2)')
    ap.add_argument('project', help='RML-проект сборки v3 мальчика или boy')
    ap.add_argument('--out', default=OUT, help='папка подложек')
    ap.add_argument('--theta', type=float, default=THETA, help='угол подъёма обеих рук, °')
    ap.add_argument('--size', type=int, default=SIZE, help='сторона кадра F, px (1404 — без пересчёта)')
    ap.add_argument('--sheet', default=None, help='лист для просмотра (png)')
    ap.add_argument('--stand', default=None, help='кадр стенда покоя для сравнения лица (f0000.png)')
    a = ap.parse_args(argv)
    rig = R.load(a.project)
    if 'Bear_Boy' not in rig.artboard['name'] and 'Boy' not in rig.artboard['name']:
        raise SystemExit('plates: пока только мальчик')
    C.init_side(rig)
    pid = f'boy_p{a.theta:g}'
    src = dict(project=os.path.basename(os.path.abspath(rig.project)),
               scene_md5=md5(os.path.join(rig.project, 'scene.rml')),
               riv_md5=md5(os.path.join(rig.project, 'out.riv')),
               app_riv_md5=md5(os.path.join(ROOT, 'assets', 'rive', 'bear_boy_v3.riv')))

    pres = pose_plate(rig, a.theta, a.size)
    chk = app_check(rig, pres)
    save_rgb(os.path.join(a.out, f'{pid}_tex.png'), flatten(pres['tex']))
    save_rgb(os.path.join(a.out, f'{pid}_flat.png'), flatten(pres['flat']))
    th = {s: round(R.theta(rig, s, pres['state']), 4) for s in C.SIDES}
    flags = dict(id=pid, theta_deg=a.theta, theta_measured_deg=th,
                 theta_note='по костям (п. 1.1) θ на дыхание `idle_life` с 0 меньше: b_arm_*1 там −0,003 рад; '
                            'ключи формы — ровно позы θ (как у проверок)',
                 source=src, frame=frame_meta(pres['view'], a.size),
                 pose=dict(path='checks.raise_pose_keys(rig, "lr", θ) поверх idle_life@0 (как checks.sweep_frames)',
                           ladder=[[k, t] for k, t in arm_keys.ladder(a.theta)], elbow='покой (прямой)',
                           light_layers='нет', composite_vs_direct_max=pres['direct_err'], app_clips_check=chk),
                 face=dict(source=f'{FACE_MOOD[0]}@{FACE_MOOD[1]:g} поверх idle_life@0 — как приложение в покое '
                                  '(кадр стенда); каналы тела петли не берутся', channels=pres['face']),
                 flat=dict(fabric_lab=[round(float(x), 2) for x in pres['lab0']],
                           fabric_rgb=[int(x) for x in to8(from_lab(pres['lab0']))],
                           light_L=LIGHT_L, hem_px=HEM_PX * a.size / 1404, arms=pres['info'],
                           hood_shade_on_sleeve=dict(max_alpha=round(pres['shade_on_sleeve'], 3), px=pres['shade_px'],
                                                     note='в _tex как в приложении, на _flat на рукав не кладётся')),
                 **pose_flags(rig, pres))
    with open(os.path.join(a.out, f'{pid}_flags.json'), 'w', encoding='utf-8') as fh:
        json.dump(flags, fh, ensure_ascii=False, indent=1)

    hres = hint_plate(rig, a.size)
    save_rgb(os.path.join(a.out, 'boy_side_hint.png'), flatten(hres['img']))
    hinfo = {s: {k: v for k, v in d.items() if not k.startswith('_')} for s, d in hres['info'].items()}
    sflags = dict(id='boy_side', source=src, frame=frame_meta(hres['view'], a.size),
                  pose='покой: idle_life@0, руки, лапы и тени кромки на руке убраны, shirt_flat и угол кофты — 1',
                  face=dict(source=f'{FACE_MOOD[0]}@{FACE_MOOD[1]:g}', channels=hres['face']),
                  side_dark=dict(L=-SIDE_DARK_L, px=SIDE_DARK_PX * a.size / 1404), contour='C_s (geometry.json), '
                  f'сплайн x(y), средний отход {SPLINE_RMS} ед., вверх — касательной под кромку капюшона на {UNDER_HOOD} ед.',
                  arms=None, paws=None, bow=None, sides=hinfo)
    with open(os.path.join(a.out, 'boy_side_flags.json'), 'w', encoding='utf-8') as fh:
        json.dump(sflags, fh, ensure_ascii=False, indent=1)
    print(json.dumps(dict(theta=th, app_check=chk, composite_err=pres['direct_err'],
                          sides=flags['sides'], usable=flags['usable'], phrases=flags['prompt_phrases'],
                          hint=hinfo), ensure_ascii=False, indent=1))
    if a.sheet:
        print('лист:', review_sheet(rig, pres, hres, a.sheet, a.stand))


if __name__ == '__main__':
    main()
