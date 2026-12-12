"""Подложки генерации поднятых лапок (`docs/paws/plan.md`, п. 5.2, 1.3; этап Б).

    PYTHONHASHSEED=0 python3 tool/paws/plates.py <проект RML> \\
        [--out assets_src/rive/paws/boy/plates] [--theta 100] [--size 1404] \\
        [--sheet лист.png] [--stand кадр_стенда_покоя.png]

`--sheet` — лист для просмотра: три подложки; крупно плечо и подмышка обеих
рук на `_tex` и `_flat`; бок подсказки, лицо подложки рядом с лицом кадра
стенда (`--stand`, рядом с ним `meta.json` стенда); манжеты `_tex` / `_flat`,
верх и низ планок подсказки.

Проект — RML-проект сборки нового лица мальчика (тот, из которого собран
`assets/rive/bear_boy_v3.riv`; `boy` — свежая сборка во временной папке).
Только мальчик: девочка — после её шага А.

⚠ Подложки P100 — ВРЕМЕННЫЕ, пока нет Б1: на 100° открыта кофта, которая в
покое лежала под руками (полосы между ластовицей и прежним рукавом, ≈8,4
тыс. ед.²), и она ещё прежняя; по таблице генерации и п. 12 плана пилот Б2
идёт на утверждённом боку. После приёмки Б1 и записи в `shirt_img` (и
`shirt_flat_*`) — пересобрать проект и запустить `plates.py` заново; Б2 на
временных файлах не запускать (флаг `status` в `<id>_flags.json`).

Что пишется (кадр F из `geometry.json`: холст px x −24…1380, y 460…1864,
за краем холста и вокруг мишка — ровно #808080; артборд = 0,6298·px_F +
(70,81; 140,41) при размере 1404; верх капюшона кадр F срезает — замер во
флагах, `frame.crop`):

- `boy_p100_tex.png` — подложка позы: кадр рига на θ = 100° (обе руки), с
  нашей фактурой. От кадра приложения отличается в двух местах (оба —
  огрехи рига, во флагах `tex_vs_app`): тень кромки капюшона
  (`hood_shade_*`), которая на 100° лежит на корне рукава, на рукав не
  кладётся (рука перед капюшоном, промт: «no shadow line on the sleeves»);
  нитки и крапины у края рукава (у правой манжеты) убраны. Шапка плеча,
  торчащая у корня, оставлена — это контур рукава рига (флаг `cap_bump`).
  С доводки 01.12 оба огреха в риге сняты (шапка сплющивается, тень на
  подъёме — копией `hood_shade_low_*` под руками): подложки пересобрать
  вместе с Б1;
- `boy_p100_flat.png` — то же, рукава (с ластовицей подмышки) — ровная
  заливка среднего цвета ткани со светотенью поперёк руки (±8 L, наружная —
  она на поднятой руке сверху — светлее); у манжеты полоса подгибки 44 px
  (сгиб и строчка) из нашего рукава; там, где рукав сходится с видимой
  кофтой (шов ластовицы J, корень у груди), заливка за 24 px переходит в
  нашу ткань, бок ниже подмышки P′ — наша ткань (рукав не «приклеен» к
  боку); шапка плеча, торчащая за контур, не заливается — там кофта и
  капюшон, как под ней; лапы, тело, голова — как в `_tex`;
- `boy_side_hint.png` — подсказка бока (Б1): покой без рук и лап, кофта без
  тени руки; скрытые зоны кофты (где в покое лежали руки) — ровная заливка
  цветом соседней видимой ткани, к контуру темнее (−10 L на 20 px; то же
  затемнение — на видимой кофте у контура 20 px ниже угла P), к видимой
  кофте — переход в нашу вязку за 10 px; верх заливки уходит под кромку
  капюшона; контур — C_s из `geometry.json`, сглаженный сплайном и
  продолженный касательной вверх под кромку; кофта за контуром выше угла P
  убрана; тёмные клинья складок «к руке» у скрытых зон (нижняя половина
  бока) подняты к свету соседней кофты, вязка своя;
- `boy_p100_flags.json`, `boy_side_flags.json` — флаги для фраз промта
  (п. 5.4) по ВИДИМОЙ лапе (часть под манжетой не в счёт): перекрытие лапы
  с капюшоном / головой, %; рукав за головой, ед.²; бант — нет у мальчика;
  расстояние центра лапы (и ближней точки лапы) до центров глаз, ед.; годна
  ли поза (лапа не ближе 40 ед.).

Отдельные куски меньше 50 px (не связанные с мишкой) на всех подложках —
фон.

Поза — ровно тот путь, которым проверки сборки ставят угол θ
(`checks.raise_pose_keys` в `checks.sweep_frames`, `idle_life` с 0):
`e_arm_*1` на θ, ключица по плечевому ритму, бок по `side_law`,
`shirt_flat` / угол кофты / отворот по θ, ключи формы рукава по лестнице
(`arm_keys.ladder_vertices`, на 100° — P100 целиком: перед рукава — жёсткая
рука, ластовица — в кадре). Локоть и кисть — в покое (прямые). Слоёв света
нет. Сверка с приложением (`app_clips_check`): клип `arm_sweep_test` в момент
θ = 100° поверх `idle_life` с 0 и `arm_clips.resolve` (= `_resolveArms`) —
θ по костям, смесь клипов лестницы, разница вершин, силуэта рук и пикселей.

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
# полоса подгибки из нашего рукава, px кадра 1404: сгиб и строчка нашей
# подгибки — в 32–38 px от края манжеты (замер по `_tex`; hem_width в
# geometry.json — 22–24 ед. = 35–38 px), +6 px запаса; 14 px плана брали
# только кромку
HEM_PX = 44.0
HEM_SOFT = 1.5           # px: мягкий переход полосы
HEM_EXT = 12.0           # px: край манжеты продолжен за углы
SLICE_PX = 2.0           # px: шаг срезов поперёк руки
SLICE_SIGMA = 10.0       # px: сглаживание краёв руки вдоль оси
LIGHT_BLUR = 4.0         # px: сглаживание светотени
RIM_PX = 6.0             # px от края рукава — не в средний цвет ткани
JOIN_D0 = 4.0            # px: у видимой кофты — наша ткань рукава
JOIN_PX = 24.0           # px: дальше заливка нарастает до полной (как свет ластовицы рига, 3 → 24 ед.)
PIT_SOFT = 4.0           # px: ниже подмышки P′ (±) — бок кофты, наша ткань
CAP_IN, CAP_OUT = 3.0, 4.0   # px: край рукава идёт по кругу шапки, если на r−3 рукав, на r+4 нет
CAP_SEARCH = 3.0         # px: уточнение центра шапки вокруг оси
SPECK_PX = 50            # отдельные куски меньше — фон
# подсказка бока (п. 5.2)
SIDE_DARK_L = 10.0       # −L у контура
SIDE_DARK_PX = 20.0      # на столько px внутрь затемнение гаснет
SIDE_NEAR_PX = 40.0      # средний цвет — видимой кофты в стольких px от скрытой зоны
SPLINE_RMS = 0.3         # ед.: сглаживание сплайна контура (средний отход от ломаной)
UNDER_HOOD = 8.0         # ед.: контур продолжен вверх под кромку капюшона на столько
HINT_FEATHER_PX = 10.0   # px: заливка скрытой зоны переходит в вязку у видимой кофты
SIDE_BELOW_PX = 20.0     # px: затемнение у контура продолжено по видимой кофте ниже угла P
CREASE_L = 7.0           # L: клин темнее соседней кофты на столько — складка «к руке»
CREASE_NEAR_PX = 6.0     # px: клин — вплотную к скрытой зоне
CREASE_REF_PX = 14.0     # px: σ света соседней кофты

ARM_LAYERS = {s: [f'sleeve_flat_{s}_img', f'sleeve_{NAME[s]}_img', f'sleeve_tail_{s}_img', f'paw_{NAME[s]}_img']
              for s in C.SIDES}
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


def layer_groups(rig, st, v, groups):
    """Премультиплированные кадры групп слоёв (каждая — в своём порядке)."""
    return [R.render(rig, st=st, view=v, only=g, premultiplied=True) for g in groups]


def split_order(rig):
    """Порядок групп снизу вверх для подложки позы: всё ниже рук, затем по
    сторонам лапа и рукав (в порядке отрисовки), сверху тени кромки и
    отворот. → [(имя, слои)]."""
    names = [rig.comps[c].name for c in rig.draw_order]           # снизу вверх
    arm_all = set(sum(ARM_LAYERS.values(), []))
    shade = [n for n in names if n.startswith('hood_shade_') and not n.startswith('hood_shade_low_')]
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


def fabric_lab(sleeves, fills):
    """Средний цвет ткани рукавов (Lab) — там, где заливка полная (без
    подгибки, перехода к кофте и края)."""
    vals = []
    for pm, fill in zip(sleeves, fills):
        a = pm[..., 3]
        inner = cv2.erode((a > 0.98).astype(np.uint8), R.disk(RIM_PX)) > 0
        sel = inner & (fill > 0.99)
        vals.append(to_lab(straight(pm)[sel]))
    return np.concatenate(vals).mean(0)


def flat_sleeve(pm, lab0, u, fill):
    """Рукав ровной заливкой: Lab(L0 + 8·u, a0, b0), прозрачность — наша;
    fill — вес заливки (0 — наш рукав: подгибка, переход к видимой кофте,
    бок ниже подмышки)."""
    mask = pm[..., 3] > 0.02
    dl = blur_in(LIGHT_L * u, mask, LIGHT_BLUR)
    lab = np.empty(pm.shape[:2] + (3,))
    lab[..., 0] = lab0[0] + dl
    lab[..., 1], lab[..., 2] = lab0[1], lab0[2]
    rgb = from_lab(lab).astype(np.float32)
    flat = np.concatenate([rgb * pm[..., 3:4], pm[..., 3:4]], -1)
    w = fill[..., None].astype(np.float32)
    return pm * (1 - w) + flat * w, dl


def hem_band(shape, edge_px, alpha, width, d):
    """Вес полосы подгибки: 1 в width px от края манжеты внутри рукава и
    всё, что за краем к лапе (d — направление руки к лапе)."""
    img = np.full(shape, 255, np.uint8)
    pts = np.round(edge_px * 8).astype(np.int32).reshape(-1, 1, 2)
    cv2.polylines(img, [pts], False, 0, 1, cv2.LINE_8, 3)
    dist = cv2.distanceTransform(img, cv2.DIST_L2, 5)
    t = np.clip((width + HEM_SOFT - dist) / (2 * HEM_SOFT), 0, 1)
    band = t * t * (3 - 2 * t)
    beyond = np.zeros(shape, np.uint8)
    far = edge_px + d * 4 * width
    poly = np.vstack([edge_px, far[::-1]])
    cv2.fillPoly(beyond, [np.round(poly * 8).astype(np.int32).reshape(-1, 1, 2)], 1, cv2.LINE_8, 3)
    return np.maximum(band, beyond.astype(np.float64)) * (alpha > 0.02)


# --- чистка ---------------------------------------------------------------------------------
def _labels(m):
    lab, n = ndimage.label(m, np.ones((3, 3)))
    sz = ndimage.sum(m, lab, range(1, n + 1)) if n else np.zeros(0)
    return lab, n, sz


def clean_threads(pm):
    """Нитки и крапины у края рукава (ткань — без волосков): тоньше 3 px
    (размыкание 3×3) и оторванные от рукава куски меньше SPECK_PX — прочь
    (у правой манжеты — голубой обрывок, он есть и в приложении).
    → (pm, убрано px)."""
    m = (pm[..., 3] > 1 / 255).astype(np.uint8)
    sq = np.ones((3, 3), np.uint8)
    keep = (cv2.dilate(cv2.morphologyEx(m, cv2.MORPH_OPEN, sq), sq) > 0) & (m > 0)
    lab, n, sz = _labels(keep)
    if n > 1:
        keep &= np.isin(lab, 1 + np.nonzero(sz >= SPECK_PX)[0])
    return pm * keep[..., None].astype(pm.dtype), int(((m > 0) & ~keep).sum())


def drop_specks(pm):
    """Куски кадра, не связанные с мишкой, меньше SPECK_PX — фон."""
    m = pm[..., 3] > 1 / 255
    lab, n, sz = _labels(m)
    if n <= 1:
        return pm, 0
    small = np.isin(lab, 1 + np.nonzero(sz < SPECK_PX)[0])
    return pm * (~small)[..., None].astype(pm.dtype), int(small.sum())


def _longest_run(b):
    """Самая длинная круговая серия True → (начало, длина) или None."""
    n = len(b)
    if not b.any():
        return None
    if b.all():
        return 0, n
    i0 = int(np.argmin(b))
    rb = np.roll(b, -i0)
    best, j = (0, 0), 0
    while j < n:
        if rb[j]:
            e = j
            while e < n and rb[e]:
                e += 1
            if e - j > best[1]:
                best = ((j + i0) % n, e - j)
            j = e
        else:
            j += 1
    return best


def cap_bump(rig, st, v, s, alpha):
    """Шапка плеча, торчащая за контур поднятого рукава. План, п. 2.2:
    «круглый шарнир не торчит» — на 100° у груди полукруг шапки выходит на
    кофту и капюшон (огрех рига, есть и в приложении). Круг r_cap вокруг оси
    (центр везёт перед рукава), дуга, по которой идёт край рукава, и сегмент
    за её хордой. → (маска 0…1, сведения или None)."""
    import underarm
    k = v.w / 1404.0
    layer = f'sleeve_{NAME[s]}_img'
    cid = rig.find(layer)
    P0, _, tri = R.State(rig).image_geometry(cid)
    front = tri[~web_triangles(rig, layer, s)]
    c0 = R.mapply(v.m, underarm.carry(P0, st.image_geometry(cid)[0], front,
                                      np.array([GEOM['axis'][s]], float)))[0]
    r = GEOM['r_cap_px'][s] * k
    phi = np.radians(np.arange(0.0, 360.0, 0.5))
    dirs = np.stack([np.cos(phi), np.sin(phi)], 1)
    H, W = alpha.shape

    def at(c, rr):
        p = c + rr * dirs
        return alpha[np.clip(p[:, 1].astype(int), 0, H - 1), np.clip(p[:, 0].astype(int), 0, W - 1)]
    best = None
    steps = np.arange(-CAP_SEARCH, CAP_SEARCH + 0.25, 0.5) * k
    for dx in steps:
        for dy in steps:
            c = c0 + (dx, dy)
            run = _longest_run((at(c, r - CAP_IN * k) > 0.5) & (at(c, r + CAP_OUT * k) < 0.5))
            if run and (best is None or run[1] > best[1]):
                best = (c, run[1], run[0])
    if best is None or best[1] < 80:                 # дуга короче 40° — шапка не торчит
        return np.zeros(alpha.shape, np.float32), None
    c, n, i0 = best
    a0, a1 = phi[i0], phi[(i0 + n - 1) % len(phi)]
    p1 = c + r * np.array([np.cos(a0), np.sin(a0)])
    p2 = c + r * np.array([np.cos(a1), np.sin(a1)])
    t = (p2 - p1) / np.linalg.norm(p2 - p1)
    nrm = np.array([t[1], -t[0]])
    am = phi[(i0 + n // 2) % len(phi)]              # середина дуги — по ту сторону хорды
    if (c + r * np.array([np.cos(am), np.sin(am)]) - p1) @ nrm < 0:
        nrm = -nrm
    ys, xs = np.mgrid[0:H, 0:W]
    px = np.stack([xs + 0.5, ys + 0.5], -1)
    sd = (px - p1) @ nrm
    rad = np.hypot(px[..., 0] - c[0], px[..., 1] - c[1])
    m = (np.clip(sd + 0.5, 0, 1) * np.clip(r + 2 * k - rad + 0.5, 0, 1) * (alpha > 0.002)).astype(np.float32)
    info = dict(center_px=[round(float(x), 1) for x in c], axis_px=[round(float(x), 1) for x in c0],
                r_px=round(float(r), 2), arc_deg=[round(float(np.degrees(a0)), 1), round(float(np.degrees(a1)), 1)],
                chord_px=[[round(float(x), 1) for x in p1], [round(float(x), 1) for x in p2]],
                area_px=int((m * alpha > 0.5).sum()))
    return m, info


# --- подложка позы ---------------------------------------------------------------------------
def body_side(rig, st, v, s, shape):
    """Бок кофты ниже подмышки P′(θ): пиксели по ту сторону контура бока C_s
    (его везёт сетка кофты), что тело, ниже P′ (переход ±PIT_SOFT).
    → (вес 0…1, P′ px)."""
    k = v.w / 1404.0
    pit = C.armpit_point(rig, st, s)
    Cs = R.mapply(v.m, C.side_in_frame(rig, st, s))
    o = np.argsort(Cs[:, 1])
    ys = np.arange(shape[0]) + 0.5
    xc = np.interp(ys, Cs[o, 1], Cs[o, 0])
    sg = 1.0 if s == 'l' else -1.0
    xs = np.arange(shape[1]) + 0.5
    inside = (sg * (xs[None, :] - xc[:, None]) > -2 * k) & (ys[:, None] >= Cs[:, 1].min()) & \
        (ys[:, None] <= Cs[:, 1].max())
    inside = cv2.GaussianBlur(inside.astype(np.float32), (0, 0), 1.5)
    if pit is None:
        return np.zeros(shape, np.float32), None
    py = R.mapply(v.m, np.array([pit]))[0]
    t = np.clip((ys - (py[1] - PIT_SOFT * k)) / (2 * PIT_SOFT * k), 0, 1)
    below = (t * t * (3 - 2 * t))[:, None]
    return (inside * below).astype(np.float32), py


def compose(groups, imgs):
    out = None
    for g, _ in groups:
        out = imgs[g] if out is None else over(imgs[g], out)
    return out


def pose_plate(rig, theta=THETA, size=SIZE):
    v = R.View.frame_f(rig, size)
    k = size / 1404.0
    st, pose, face = raise_state(rig, theta)
    groups = split_order(rig)
    raw = dict(zip([g for g, _ in groups], layer_groups(rig, st, v, [ls for _, ls in groups])))
    app = compose(groups, raw)                                   # кадр рига = приложения
    direct = R.render(rig, st=st, view=v, premultiplied=True)
    comp_err = float(np.abs(direct - app).max())
    # рукава без ниток и обрывков
    imgs, threads = dict(raw), {}
    for s in C.SIDES:
        for L in (f'sleeve_{NAME[s]}_img', f'sleeve_tail_{s}_img'):
            if L in imgs:
                imgs[L], threads[L] = clean_threads(imgs[L])
    arm_layers = [n for s in C.SIDES for n in ARM_LAYERS[s] + [f'sleeve_tail_{s}_img'] if n in imgs]
    arm_a = np.clip(sum(imgs[n][..., 3] for n in arm_layers), 0, 1)
    shade_raw = raw['shade']
    shade_on_sleeve = float((shade_raw[..., 3] * arm_a).max())
    shade_px = int(((shade_raw[..., 3] > 0.01) & (arm_a > 0.5)).sum())
    # _tex: тень кромки капюшона на поднятом рукаве не кладётся (рука перед
    # капюшоном, вариант (А); п. 2.5, промт «no shadow line on the sleeves»)
    imgs['shade'] = shade_raw * (1 - arm_a[..., None])
    tex = compose(groups, imgs)
    # видимая лапа: её вклад в кадр (под манжетой — не видна)
    order = [g for g, _ in groups]
    cover = [g for g in order if g != 'shade']
    vis_paw = {}
    for s in C.SIDES:
        g = f'paw_{NAME[s]}_img'
        a = imgs[g][..., 3].copy()
        for h in cover[cover.index(g) + 1:]:
            a *= 1 - imgs[h][..., 3]
        vis_paw[s] = a
    # _flat: рукава ровной заливкой
    below_a = imgs['below'][..., 3]
    head_a = R.render(rig, st=st, view=v, only=C.head_layers(rig), premultiplied=True, vectors=False)[..., 3]
    sleeves, bands, us, info, wfill, bumps = {}, {}, {}, {}, {}, {}
    for s in C.SIDES:
        L = f'sleeve_{NAME[s]}_img'
        pm = imgs[L]
        tail = f'sleeve_tail_{s}_img'
        if tail in imgs and imgs[tail][..., 3].max() > 0.004:
            raise SystemExit(f'plates: на {theta}° виден {tail} — угол кофты не тот (п. 2.8)')
        edge = cuff_edge_frame(rig, st, v, s)
        O, d, n = arm_axes(rig, st, v, s, imgs[f'paw_{NAME[s]}_img'][..., 3])
        bands[s] = hem_band(pm.shape[:2], edge, pm[..., 3], HEM_PX * k, d)
        bump, binfo = cap_bump(rig, st, v, s, pm[..., 3])
        bump = bump * np.clip((below_a - 0.9) / 0.08, 0, 1)     # под шапкой — кофта / капюшон, не фон
        bumps[s] = bump
        a_s = pm[..., 3] * (1 - bump)
        # видимая кофта рядом с рукавом (не капюшон / голова, не фон)
        shirt = (below_a > 0.5) & (head_a < 0.5) & (a_s < 0.5)
        dist = cv2.distanceTransform((~shirt).astype(np.uint8), cv2.DIST_L2, 5)
        t = np.clip((dist - JOIN_D0 * k) / (JOIN_PX * k), 0, 1)
        join = t * t * (3 - 2 * t)
        side, pit = body_side(rig, st, v, s, pm.shape[:2])
        wfill[s] = ((1 - bands[s]) * join * (1 - side)).astype(np.float32)
        us[s], _ = cross_u(a_s, O, d, n)
        sleeves[s] = pm * (1 - bump)[..., None]
        info[s] = dict(axis_px=[round(float(x), 2) for x in O], dir=[round(float(x), 4) for x in d],
                       outer_normal=[round(float(x), 4) for x in n],
                       cuff_edge_px=[[round(float(a), 1), round(float(b), 1)] for a, b in edge[[0, -1]]],
                       armpit_px=None if pit is None else [round(float(x), 1) for x in pit],
                       cap_bump=binfo,
                       fill_px=int((wfill[s] * a_s > 0.5).sum()), sleeve_px=int((a_s > 0.5).sum()))
    lab0 = fabric_lab([sleeves[s] for s in C.SIDES], [1 - wfill[s] for s in C.SIDES])
    fimgs, dls = dict(imgs), {}
    for s in C.SIDES:
        L = f'sleeve_{NAME[s]}_img'
        fimgs[L], dls[s] = flat_sleeve(sleeves[s], lab0, us[s], wfill[s])
    arm_f = np.clip(sum(fimgs[n][..., 3] for n in arm_layers), 0, 1)
    fimgs['shade'] = shade_raw * (1 - arm_f[..., None])
    flat = compose(groups, fimgs)
    tex, tex_specks = drop_specks(tex)
    flat, flat_specks = drop_specks(flat)
    d_app = np.abs(flatten(tex) - flatten(app)).max(-1) * 255
    tex_vs_app = dict(max_255=round(float(d_app.max()), 2), px_over_2=int((d_app > 2).sum()),
                      threads_px=threads, specks_px=tex_specks,
                      hood_shade_on_sleeve=dict(max_alpha=round(shade_on_sleeve, 3), px=shade_px))
    return dict(view=v, state=st, pose=pose, face=face, tex=tex, flat=flat, app=app, direct_err=comp_err,
                imgs=imgs, bands=bands, us=us, dls=dls, lab0=lab0, info=info, size=size, theta=theta,
                vis_paw=vis_paw, wfill=wfill, bumps=bumps, tex_vs_app=tex_vs_app, flat_specks=flat_specks)


def app_check(rig, res):
    """Кадр приложения против подложки: клип `arm_sweep_test` в момент θ
    поверх `idle_life` с 0 и `arm_clips.resolve` (= `_resolveArms`): θ — по
    костям, лестница смешивает соседние клипы `aop_*`."""
    import arm_clips
    th = res['theta']
    clip = 'arm_sweep_test'
    if clip not in rig.anims:
        return dict(skipped=f'в риге нет {clip}')
    lo, hi = 0.25, 2.85
    for _ in range(60):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if arm_clips.sweep_theta(mid) < th else (lo, mid)
    t = (lo + hi) / 2
    anims, pose = arm_clips.resolve(rig, [('idle_life', 0.0), (clip, t)])
    st_app, _ = plate_state(rig, pose, anims[1:])
    st, v = res['state'], res['view']
    dv = 0.0
    for s in C.SIDES:
        cid = rig.find(f'sleeve_{NAME[s]}_img')
        dv = max(dv, float(np.abs(st.image_geometry(cid)[0] - st_app.image_geometry(cid)[0]).max()))
    img = R.render(rig, st=st_app, view=v, premultiplied=True)
    di = np.abs(flatten(img) - flatten(res['app'])).max(-1) * 255      # на фоне #808080, как подложка
    arms = [n for s in C.SIDES for n in ARM_LAYERS[s] if n in rig.by_name]
    a1 = R.render(rig, st=st_app, view=v, only=arms, premultiplied=True)[..., 3] > 0.5
    a0 = R.render(rig, st=st, view=v, only=arms, premultiplied=True)[..., 3] > 0.5
    return dict(path=f'{clip}@{t:.4f} с поверх idle_life@0, arm_clips.resolve',
                theta_bones_deg={s: round(R.theta(rig, s, st_app), 3) for s in C.SIDES},
                clips=[f'{a[0]}@{a[2]:.4g}' for a in anims if a[0].startswith('aop_')],
                max_vertex_wu=round(dv, 3), max_vertex_px=round(dv * float(v.m[0]), 2),
                arm_iou=round(float((a0 & a1).sum() / max((a0 | a1).sum(), 1)), 4), arm_xor_px=int((a0 ^ a1).sum()),
                max_pixel_255=round(float(di.max()), 1), px_over_8=int((di > 8).sum()),
                note='подложка — ровно ключи P100 (путь проверок); приложение на тех же костях берёт θ по костям '
                     '(дыхание idle_life@0 даёт −0,003 рад) и смешивает соседние клипы лестницы')


def frame_crop(rig, st, v, img):
    """Что срезает кадр F: мишка над / под / сбоку от кадра, ед.; не-фон в
    крайних строках и столбцах подложки, px."""
    inv = R.minv(v.m)
    k = float(inv[0])
    x0, y0 = float(inv[4]), float(inv[5])
    x1, y1 = x0 + v.w * k, y0 + v.h * k
    pad = 300.0
    win = R.View.window(x0 - pad, y0 - pad, x1 + pad, y1 + pad, 1.0)
    a = R.render(rig, st=st, view=win, premultiplied=True)[..., 3] > 0.5
    rows, cols = np.nonzero(a.any(1))[0], np.nonzero(a.any(0))[0]
    top, bot = y0 - pad + rows[0], y0 - pad + rows[-1] + 1
    left, right = x0 - pad + cols[0], x0 - pad + cols[-1] + 1
    al = img[..., 3] > 0.02
    return dict(bear_wu=dict(top=round(top, 1), bottom=round(bot, 1), left=round(left, 1), right=round(right, 1)),
                frame_wu=dict(top=round(y0, 1), bottom=round(y1, 1), left=round(x0, 1), right=round(x1, 1)),
                cut_top_wu=round(max(0.0, y0 - top), 1), margin_bottom_wu=round(y1 - bot, 1),
                margin_left_wu=round(left - x0, 1), margin_right_wu=round(x1 - right, 1),
                edge_rows_px=dict(top=int(al[0].sum()), bottom=int(al[-1].sum()), left=int(al[:, 0].sum()),
                                  right=int(al[:, -1].sum())),
                note='⚠ ждёт решения: кадр F (п. 1.3) срезает верхушку капюшона; п. 0.6 и 5.1 — «в кадре '
                     'целый мишка». Либо сдвинуть F вверх (тогда и масштаб приёмки, и подложки заново), либо '
                     'в промте прямо сказать, что верх капюшона срезан кадром')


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
        # лапа — её вклад в кадр: часть под манжетой и под другими слоями не
        # видна и в фразу не идёт (модель получает только картинку)
        paw = res['vis_paw'][s]
        whole = res['imgs'][f'paw_{NAME[s]}_img'][..., 3] > 0.5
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
            whole_paw=dict(head_overlap_pct=round(float((whole & head).sum() / max(whole.sum(), 1) * 100), 2),
                           area_wu2=round(float(whole.sum()) * px_wu * px_wu, 1),
                           hidden_under_sleeve_pct=round(float((whole & ~pm).sum() / max(whole.sum(), 1) * 100), 1),
                           note='вся картинка лапы, с частью под манжетой — только для сравнения, фраза не по ней'),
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


def _lab_edit(pm, fn, box):
    """Правка цвета премультиплированного кадра в рамке: fn(Lab, ys, xs) → Lab."""
    x0, y0, x1, y1 = box
    sub = pm[y0:y1, x0:x1]
    a = sub[..., 3:4]
    lab = to_lab(straight(sub))
    lab = fn(lab, slice(y0, y1), slice(x0, x1))
    out = pm.copy()
    out[y0:y1, x0:x1, :3] = from_lab(lab).astype(np.float32) * a
    return out


def _box(mask, pad, shape):
    ys, xs = np.nonzero(mask)
    if not len(ys):
        return None
    return (max(0, xs.min() - pad), max(0, ys.min() - pad), min(shape[1], xs.max() + pad + 1),
            min(shape[0], ys.max() + pad + 1))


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
        if f'shirt_crack_{s}_img' in rig.by_name:   # щель у шапки без руки закрыта (доводка 01.12)
            pose[f'shirt_crack_{s}_img'] = {'opacity': 1.0}
    st, face = plate_state(rig, pose)
    st_rest, _ = plate_state(rig)                   # покой как в файле: где лежат руки
    names = [rig.comps[c].name for c in rig.draw_order]
    arms = [n for s in C.SIDES for n in ARM_LAYERS[s] if n in names]
    shirt = [n for n in names if n.startswith(('shirt_img', 'shirt_flat_', 'shirt_fill_', 'shirt_crack_'))]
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
    sh_L = to_lab(sh_rgb)[..., 0]
    opaque = np.clip((sh_a - 0.9) / 0.08, 0, 1)
    new = psh.copy()
    rows = np.arange(hidden.shape[0])[:, None]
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
        # внутри контура продолжены вверх до верха контура (под кромку
        # капюшона, выше кромки на UNDER_HOOD — её закрывает капюшон)
        y_cut = R.mapply(v.m, np.array([[0.0, GEOM['P'][s][1]]]))[0, 1]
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
        # тёмные клинья складок «к руке» на видимой кофте вплотную к скрытой
        # зоне (нижняя половина бока, ниже середины T…P) — контактная тень
        # руки покоя: цвет крупно — к соседней кофте, сам клин — в скрытую
        # зону (его рисует модель); швы и складки выше не трогаются
        vshirt = (sh_a > 0.98) & (hidden < 0.02) & half & (inside > 0.5)
        Lb = blur_in(sh_L, vshirt, 2.5 * k)
        Lr0 = blur_in(sh_L, vshirt, CREASE_REF_PX * k)
        dark0 = vshirt & (Lb < Lr0 - CREASE_L)
        ref = vshirt & ~(cv2.dilate(dark0.astype(np.uint8), R.disk(3 * k)) > 0)
        Lr = blur_in(sh_L, ref, CREASE_REF_PX * k)
        y_mid = R.mapply(v.m, np.array([[0.0, (GEOM['T'][s][1] + GEOM['P'][s][1]) / 2]]))[0, 1]
        touch = cv2.dilate(zone.astype(np.uint8), R.disk(CREASE_NEAR_PX * k)) > 0
        dark = vshirt & (Lb < Lr - CREASE_L) & (rows > y_mid)
        lab_, n_, sz_ = _labels(dark)
        keep = [i + 1 for i in range(n_) if (touch & (lab_ == i + 1)).any() and sz_[i] >= 12]
        crease = np.isin(lab_, keep)
        cw = np.clip(cv2.GaussianBlur((cv2.dilate(crease.astype(np.uint8), R.disk(3 * k)) > 0).astype(np.float32),
                                      (0, 0), 1.5 * k) * 1.5, 0, 1) * (inside > 0.5) * half
        lab_sh = to_lab(sh_rgb)
        lift = np.zeros(hidden.shape + (3,))
        if crease.any():
            for c_ in range(3):
                lift[..., c_] = (blur_in(lab_sh[..., c_], ref, CREASE_REF_PX * k) -
                                 blur_in(lab_sh[..., c_], vshirt, 2.5 * k)) * cw
            hid = np.maximum(hid, cw)
        # у видимой кофты заливка за HINT_FEATHER_PX переходит в нашу вязку
        # (под рукой покоя кофта слоя есть — расправленная `shirt_flat`):
        # без жёсткой «планки» на месте руки
        seen = (sh_a > 0.5) & (hid < 0.5) & (inside > 0.5) & half & (outside < 0.5)
        dv = cv2.distanceTransform((~seen).astype(np.uint8), cv2.DIST_L2, 5)
        tv = np.clip(dv / (HINT_FEATHER_PX * k), 0, 1)
        h2 = hid * (1 - (1 - tv * tv * (3 - 2 * tv)) * opaque)
        h = h2[..., None].astype(np.float32)
        # кофта за сглаженным контуром выше угла P (прямой угол плеча над T,
        # зубец среза под кромкой, свой край бока) — убрана: там контур рисует
        # только сплайн; ниже P край кофты — видимый, свой
        new = new * (1 - (outside * half)[..., None].astype(np.float32))
        # затемнение у контура — и на видимой кофте ниже угла P (плавно за
        # SIDE_BELOW_PX): заливка у контура не обрывается о светлый край кофты
        py = R.mapply(v.m, np.array([GEOM['P'][s]]))[0, 1]
        tb = np.clip((rows - py) / (SIDE_BELOW_PX * k), 0, 1)
        fade = (1 - tb * tb * (3 - 2 * tb)) * np.ones_like(dl)
        dark_vis = dl * fade * (1 - h2) * (inside > 0.5) * half
        box = _box((np.abs(dark_vis) > 0.01) | (np.abs(lift).max(-1) > 0.01), 2, hidden.shape)
        if box:
            new = _lab_edit(new, lambda L_, ys, xs: L_ + lift[ys, xs] + np.concatenate(
                [dark_vis[ys, xs][..., None], np.zeros(L_.shape[:2] + (2,))], -1), box)
        new = new * (1 - h) + patch * h
        cb = _box(crease, 0, hidden.shape)
        info[s] = dict(fill_lab=[round(float(x), 2) for x in lab0],
                       fill_rgb=[int(x) for x in to8(from_lab(lab0))],
                       spline_max_dev_wu_above_P=round(dev, 2), contour_top_wu=round(y0, 2), contour_bottom_wu=round(y1, 2),
                       hidden_area_wu2=round(float((hid * inside).sum()) / (v.m[0] ** 2), 1),
                       visible_ref_px=int(vis.sum()),
                       crease_lifted=dict(px=int(crease.sum()), box_px=None if cb is None else [int(x) for x in cb],
                                          max_lift_L=round(float(lift[..., 0].max()), 1)),
                       dark_below_P_px=int(((np.abs(dark_vis) > 0.5) & (rows > py)).sum()))
        info[s]['_poly'] = poly
    out = over(pa, over(new, pb))
    out, specks = drop_specks(out)
    return dict(view=v, state=st, face=face, img=out, hidden=hidden, info=info, specks=specks)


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
    # манжеты (полоса подгибки) и места подсказки: верх планок, угол P, клинья
    inv = R.minv(v.m)

    def art(px):
        return R.mapply(inv, np.array([px], float))[0]

    def tile(img, c, h, label, size=380):
        im = _crop(img, v, (c[0] - h, c[1] - h, c[0] + h, c[1] + h), size / (2 * h * v.m[0]))
        return _label(im.resize((size, size), Image.LANCZOS), label)
    row4 = []
    for s in C.SIDES:
        e = np.array(pres['info'][s]['cuff_edge_px'], float).mean(0)
        c = art(e) + 14 * np.array(pres['info'][s]['dir'][:2]) * -1
        for name, img in (('tex', tex8), ('flat', flat8)):
            row4.append(tile(img, c, 45, f'{name} {s}: cuff + hem band'))
    row5 = []
    for s in C.SIDES:
        fx, y0, _, _ = side_spline(s)
        row5.append(tile(hint8, (float(fx(y0 + 14)), y0 + 14), 24, f'hint {s}: top x{380 / 48 / v.m[0]:.1f}'))
    for s in C.SIDES:
        row5.append(tile(hint8, GEOM['P'][s], 24, f'hint {s}: P'))
    for s in C.SIDES:
        cb = hres['info'][s]['crease_lifted']['box_px']
        if cb:
            row5.append(tile(hint8, art(((cb[0] + cb[2]) / 2, (cb[1] + cb[3]) / 2)), 24, f'hint {s}: crease lifted'))
    rows = [row1, crops, row3, row4, row5]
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
    crop = frame_crop(rig, pres['state'], pres['view'], pres['tex'])
    frame = dict(frame_meta(pres['view'], a.size), crop=crop)
    flags = dict(id=pid,
                 status=dict(provisional=True,
                             note='⚠ временная подложка: бок (кофта, открытая на подъёме под руками, и '
                                  'shirt_flat_*) — до Б1. После приёмки Б1 и записи в shirt_img пересобрать '
                                  'проект и запустить plates.py заново; Б2 на этих файлах не запускать '
                                  '(таблица генерации: «утверждённая кофта из Б1»; план, п. 12)'),
                 theta_deg=a.theta, theta_measured_deg=th,
                 theta_note='по костям (п. 1.1) θ на дыхание `idle_life` с 0 меньше: b_arm_*1 там −0,003 рад; '
                            'ключи формы — ровно позы θ (как у проверок)',
                 source=src, frame=frame,
                 pose=dict(path='checks.raise_pose_keys(rig, "lr", θ) поверх idle_life@0 (как checks.sweep_frames)',
                           ladder=[[k, t] for k, t in arm_keys.ladder(a.theta)], elbow='покой (прямой)',
                           light_layers='нет', composite_vs_direct_max=pres['direct_err'], app_clips_check=chk),
                 tex=dict(vs_app_frame=pres['tex_vs_app'],
                          note='кадр рига, кроме: тень кромки капюшона на поднятом рукаве не кладётся (огрех рига — '
                               'рука перед капюшоном, а тень лежит на ней; промт: «no shadow line on the sleeves»); '
                               'нитки и обрывки у края рукава и куски меньше 50 px — фон. Шапка плеча у корня '
                               '(cap_bump) — как в риге: это контур рукава'),
                 face=dict(source=f'{FACE_MOOD[0]}@{FACE_MOOD[1]:g} поверх idle_life@0 — как приложение в покое '
                                  '(кадр стенда); каналы тела петли не берутся', channels=pres['face']),
                 flat=dict(fabric_lab=[round(float(x), 2) for x in pres['lab0']],
                           fabric_rgb=[int(x) for x in to8(from_lab(pres['lab0']))],
                           light_L=LIGHT_L, hem_px=HEM_PX * a.size / 1404,
                           hem_note='сгиб и строчка подгибки — 32–38 px от края манжеты; 14 px плана брали только кромку',
                           join_px=[JOIN_D0 * a.size / 1404, (JOIN_D0 + JOIN_PX) * a.size / 1404],
                           join_note='у видимой кофты (шов ластовицы J, корень у груди) — наша ткань, за 24 px '
                                     'заливка нарастает до полной; бок ниже подмышки P′ — наша ткань',
                           cap_note='шапка плеча, торчащая за контур рукава у груди (п. 2.2 — огрех рига на 100°), '
                                    'на _flat не заливается: там кофта и капюшон, как под ней (arms.*.cap_bump)',
                           specks_px=pres['flat_specks'], arms=pres['info']),
                 **pose_flags(rig, pres))
    with open(os.path.join(a.out, f'{pid}_flags.json'), 'w', encoding='utf-8') as fh:
        json.dump(flags, fh, ensure_ascii=False, indent=1)

    hres = hint_plate(rig, a.size)
    save_rgb(os.path.join(a.out, 'boy_side_hint.png'), flatten(hres['img']))
    hinfo = {s: {k: v for k, v in d.items() if not k.startswith('_')} for s, d in hres['info'].items()}
    sframe = dict(frame_meta(hres['view'], a.size), crop=frame_crop(rig, hres['state'], hres['view'], hres['img']))
    sflags = dict(id='boy_side', source=src, frame=sframe,
                  pose='покой: idle_life@0, руки, лапы и тени кромки на руке убраны, shirt_flat и угол кофты — 1',
                  face=dict(source=f'{FACE_MOOD[0]}@{FACE_MOOD[1]:g}', channels=hres['face']),
                  side_dark=dict(L=-SIDE_DARK_L, px=SIDE_DARK_PX * a.size / 1404,
                                 below_P_px=SIDE_BELOW_PX * a.size / 1404),
                  feather_px=HINT_FEATHER_PX * a.size / 1404,
                  crease=dict(L=CREASE_L, note='тёмные клинья складок «к руке» вплотную к скрытой зоне, ниже '
                                               'середины T…P — подняты к свету соседней кофты, вязка своя'),
                  contour='C_s (geometry.json), '
                  f'сплайн x(y), средний отход {SPLINE_RMS} ед., вверх — касательной под кромку капюшона на {UNDER_HOOD} ед.',
                  specks_px=hres['specks'], arms=None, paws=None, bow=None, sides=hinfo,
                  rig_defects='у угла P слева — гладкий светлый диск угла кофты (shirt_fill) без вязки: огрех рига, '
                              'на подсказке только затемнён у контура')
    with open(os.path.join(a.out, 'boy_side_flags.json'), 'w', encoding='utf-8') as fh:
        json.dump(sflags, fh, ensure_ascii=False, indent=1)
    print(json.dumps(dict(theta=th, app_check=chk, composite_err=pres['direct_err'], tex_vs_app=pres['tex_vs_app'],
                          crop=crop, sides=flags['sides'], usable=flags['usable'], phrases=flags['prompt_phrases'],
                          flat_arms=pres['info'], hint=hinfo), ensure_ascii=False, indent=1))
    if a.sheet:
        print('лист:', review_sheet(rig, pres, hres, a.sheet, a.stand))


if __name__ == '__main__':
    main()
