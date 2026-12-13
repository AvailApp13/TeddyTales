"""Проверки сборки лапок (`docs/paws/plan.md`, Р8) — на питоновском рендере
`render.py` (покой — и на настоящем `rive --screenshot`). Сборка
(`paws_rig.build`) падает, если не прошла любая. Мальчик — только вариант
(А) (решение 30.11).

    python3 tool/paws/checks.py <проект RML> <.riv> [--out папка] [--quick]

Эталон 31e1897 — RML-проект той сборки: переменная PAWS_REF или кэш
`<tmp>/paws_ref_31e1897_boy/bear` (если нет — собирается из `git archive
31e1897` (`tool`, `assets_src`) тем же `face_v2.py`, md5 сверяется).

Синтетический подъём (п. 1.1, 2.4, Р4): `e_arm_*1` на θ, ключица по
плечевому ритму 0,12·(θ − 30°)₊ (предел 0,12 рад), `side_*` по `side_law`,
`shirt_flat_*` — min(1, θ/0,6 рад), отворот / нижний слой капюшона — по
θ_s (`FLAP_SWITCH`); ключи формы по лестнице (`arm_keys`): перед рукава —
«жёсткая рука», ластовица подмышки — в кадре (решение 30.11, п. 1.8);
тень кромки, её копия под рукой и накладка полосы у внутреннего края —
по силе P30 лестницы (`ladder_law`, доводка 01.12).

Проверки:
- `rest_identity` — поза покоя против 31e1897 на холсте слоёв:
  цвет ≤ 1/255; прозрачность ≤ 1/255, кроме плотнее на ≤ 2,5 % там, где
  прежний рукав лежал на пустоте, а под новым — кофта;
- `rest_sampled`, `rest_cli` — покой при выборке не по текселям: артборд
  1024 питоновским рендером и `rive --screenshot` (поза привязки);
- `idle_drift` — idle_life, idle_calm, idle_asleep: каждая видимая в покое
  точка ткани против 31e1897 — сдвиг ≤ 0,5 ед.;
- `holes` — развёртка θ 0…110° (через 5° и через 1° на 0–20°), каждая
  сторона и обе, и кадры клипов: силуэт каждой группы, закрытие кругом
  20 ед. — по всему силуэту, ни одного пикселя с α < 0,5;
- `armpit_gap` — щель между рукой и телом у угла подмышки (круг 40 ед.
  у P и у подмышки поднятой руки P'(θ)), закрытие 3 ед., любая площадь;
- `reserve` — всё, что открывается, нарисовано у нижнего слоя (α ≥ 0,97
  внутри силуэта), по всему силуэту;
- `flap` (решение 30.11) — отворот: покой отворота и капюшона = капюшон
  31e1897; на развёртке 0–110° (каждая сторона и обе) отворот не лежит на
  руке (лоскут кромки); у θ_s ± 5° рука не касается зоны отворота
  (переключение невидимо); в утверждённых клипах рука не ложится на
  капюшон (как у 31e1897); лапа не ближе 40 ед. к центрам глаз;
- `stretch` — растяжение треугольников рукава и кофты против развёртки
  (uv → ед.): ≤ 1,15 на виду, шапка ≤ 1,2, угол подмышки (35 ед. от P и
  от P'(θ)) ≤ 1,35, бок кофты на `side_*` — как у 31e1897 при прежнем
  пределе бока + 0,05; треугольники нулевой площади в кадре не меряются;
- `width` (замечание заказчика 30.11) — рука одной ширины от плеча: с 30°
  ширина у корня 0,80…1,15 середины, на позах лестницы — не меньше
  min(прежняя + 0,13; 0,85), длина ±10 %;
- `weights` — в рукаве ≤ 2 кости на точку вне зоны прежних весов, ни
  головы, ни капюшона; `side_*` — у угла; целиком `arm_*1` ≥ 60 %;
- `angles` — клипы лапок: θ в [−3°; 110°]; утверждённые клипы — ключи рук
  и ног как у 31e1897 (от покоя своей кости, не дальше 1e-5);
- `order` — нет `DrawRules` и ключей `KeyFrameId` на свойствах 121 и 296;
- `size` — .riv ≤ 15 000 000 Б.
(`check_mouths`, `check_eyes`, `check_keys` — в самой сборке, `rebuild_rig`.)
Уши мальчика с 08.12 другие (`tool/rive/boy_ears.py`): сверки с 31e1897
(`rest_identity`, `rest_sampled`, `rest_cli`, `idle_drift`) уши не
сравнивают (`EAR_LAYERS`) — уши проверяет `tool/rive/check_ears.py`.
Капюшон с 12.12 тоже намеренно другой (`tool/rive/hood_fix.py`, замечания
TestFlight): верх полосы под подбородком — мехом (`band_zone`, в покое не
сравнивается) и нижние углы над плечами — на груди (`CORNERS`, в дрейфе
дыхания капюшон в этих кругах не сравнивается), верх рукава у них — частью
на груди (`sleeve_pin_points`, в дрейфе не сравнивается); его смотрят листы
`tool/rive/hood_sheet.py`.
"""
import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

import cv2
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
import render as R  # noqa: E402

GEOM = json.load(open(os.path.join(HERE, 'geometry.json')))
REF_COMMIT = '31e1897'
REF_MD5 = '593d06196c9dd0400709dee8eca17761'
K = 0.6298                       # ед. артборда на px холста
SIDES = ('l', 'r')
SGN = {'l': 1.0, 'r': -1.0}
NAME = {'l': 'left', 'r': 'right'}
HIDDEN_T = 0.025
FLAP_R = 10.0            # отворот: круг r_cap + 10 (план, п. 2.6)
THETAS = list(range(0, 111, 5))
FINE = [t for t in range(1, 21) if t % 5]      # 1° на 0–20°: щель у подмышки, переключение отворота
# Отворот (п. 2.6, решение 30.11): до θ_s виден `hood_flap_<s>` (над рукой),
# с θ_s — `hood_low_<s>` (на месте капюшона). Рука касается капюшона с
# 28–32°; переключение — с запасом FLAP_MARGIN на локоть и наклон головы.
FLAP_SWITCH = 15.0
FLAP_MARGIN = 5.0
# Угол у подмышки (`paws_rig`): слой кофты `shirt_fill_<s>` (сплошной угол и
# «хвост» прежнего рукава на теле) — 0 до FILL_ON (утверждённые клипы — до
# 3,38°), 1 с FILL_FULL, между — smoothstep; «хвост» в рукаве
# `sleeve_tail_<s>` — наоборот. До предела бока (4,58°) бок идёт за рукой, и
# оба «хвоста» на одном месте: смена не видна. Ставит приложение
# (`_resolveArms`, этап А2).
FILL_ON, FILL_FULL = 3.5, 4.5


def fill_law(theta_deg):
    t = min(1.0, max(0.0, (theta_deg - FILL_ON) / (FILL_FULL - FILL_ON)))
    return t * t * (3 - 2 * t)


EYES = [(456.0, 418.0), (568.0, 418.0)]         # центры глаз, ед. (geometry.json, п. 1.3)
EYE_MIN = 40.0
SHEET_THETAS = [0, 8, 15, 22, 30, 42, 55, 67, 80, 90, 100, 105, 110]
SIZE_MAX = 15_000_000
BODY = (150, 300, 880, 1010)     # окно проверок, ед. артборда (x0, y0, x1, y1)
HEAD_BONES = {'head', 'neck', 'face', 'hood1', 'hood2', 'hood3', 'hood_sl', 'hood_sr', 'chest', 'belly',
              'breath', 'hips'}


# --- эталон ---------------------------------------------------------------------------------
def ref_project():
    """RML-проект сборки 31e1897 (v3 мальчика)."""
    env = os.environ.get('PAWS_REF')
    if env:
        return env
    cache = os.path.join(tempfile.gettempdir(), f'paws_ref_{REF_COMMIT}_boy')
    proj = os.path.join(cache, 'bear')
    if os.path.exists(os.path.join(cache, '.done')):
        return proj
    shutil.rmtree(cache, ignore_errors=True)
    src = os.path.join(cache, 'src')
    os.makedirs(os.path.join(src, 'assets', 'rive'))
    # весь `tool` и `assets_src` той сборки: face_v2.py берёт и картинки
    # выражений (`assets_src/rive/faces/*.webp`), и соседние модули
    tar = subprocess.run(['git', '-C', ROOT, 'archive', REF_COMMIT, 'tool', 'assets_src'],
                         check=True, capture_output=True).stdout
    subprocess.run(['tar', '-x', '-C', src], input=tar, check=True)
    tmp = os.path.join(cache, 'tmp')
    os.makedirs(tmp)
    env = dict(os.environ, TMPDIR=tmp, PYTHONHASHSEED='0')
    for k in ('PAWS_VARIANT', 'PAWS', 'PAWS_CHECKS', 'PAWS_REF'):
        env.pop(k, None)
    log = subprocess.run([sys.executable, 'tool/rive/face_v2.py'], cwd=src, env=env, check=True,
                         capture_output=True, text=True).stdout
    riv = os.path.join(src, 'assets/rive/bear_boy_v3.riv')
    md5 = hashlib.md5(open(riv, 'rb').read()).hexdigest()
    if md5 != REF_MD5:
        raise SystemExit(f'эталон 31e1897 собрался не байт в байт: {md5}')
    built = [ln.split('проект:')[1].strip() for ln in log.splitlines() if 'проект:' in ln][-1]
    shutil.move(built, proj)
    shutil.rmtree(tmp, ignore_errors=True)
    shutil.rmtree(src, ignore_errors=True)
    open(os.path.join(cache, '.done'), 'w').write(md5)
    return proj


# --- синтетический подъём ---------------------------------------------------------------------
SIDE_CAP = 0.08          # прежний закон бока (`rebuild_rig.SIDE_CAP`)


def rhythm(th):
    """Р4: подъём ключицы при подъёме руки th (рад)."""
    k, start, cap = R.RHYTHM
    return min(k * max(th - start, 0.0), cap)


SIDE_BACK = math.radians(8)      # к 8° бок возвращается в покой


def side_law(th):
    """Поворот side_* (рад) при подъёме th — в мире, а не от ключицы.

    До 0,08 рад — прежний закон бока (`SIDE_CAP`, утверждённые движения):
    бок идёт за рукой, щели нет. Дальше бок плавно возвращается в покой к
    P30 (fix_boy 30.11; план, п. 2.4, было 0,08 + 0,3·(θ − 0,08), предел
    0,2, и у шага А1 — предел 0,08 навсегда): повёрнутый бок тянул кофту
    под рукой покоя и подол под лапами в 1,34–1,39 раза, а на подъёме рука
    и лапы оттуда уходят и кофта на виду (предел 1,15). К 8° бок в покое —
    кофта тянется не больше, чем у 31e1897 при том же повороте бока. Ключица (плечевой ритм) поднимает бок вместе с
    собой, поэтому из поворота бока она вычитается."""
    if th <= SIDE_CAP:
        base = th
    else:
        t = min(1.0, (th - SIDE_CAP) / (SIDE_BACK - SIDE_CAP))
        base = SIDE_CAP * (1 - t * t * (3 - 2 * t))
    return base - rhythm(th)


SIDE_REST = {}           # e_side_*: покой (x, y) в системе ключицы — из файла рига


def raise_pose(sides, theta_deg, pose=None, rig=None, bend=0.0):
    """Синтетический подъём: e_arm_*1 на θ, ключица по ритму, бок — в мире
    по `side_law`: ключица поворачивает бок вместе с собой, поэтому начало
    кости бока (RootBone, x/y в системе ключицы) поворачивается обратно на
    подъём ключицы, а поворот бока — на столько же меньше. Этап А2
    (`_resolveArms`) пишет те же три числа."""
    pose = {k: dict(v) for k, v in (pose or {}).items()}
    th = math.radians(theta_deg)
    for s in sides:
        pose = R.arm_pose(s, theta_deg, True, pose)
        a = SGN[s] * rhythm(th)
        x0, y0 = SIDE_REST.get(s, (None, None))
        sp = pose.setdefault(f'e_side_{s}', {})
        sp['drot'] = sp.get('drot', 0.0) + SGN[s] * side_law(th)
        if x0 is not None and a:
            c, sn = math.cos(-a), math.sin(-a)
            sp['x'], sp['y'] = c * x0 - sn * y0, sn * x0 + c * y0
        pose[f'shirt_flat_{s}_img'] = {'opacity': min(1.0, max(0.0, th / 0.6))}
        if rig is not None and f'shirt_fill_{s}_img' in R.load(rig).by_name:
            pose[f'shirt_fill_{s}_img'] = {'opacity': fill_law(theta_deg)}
        if rig is not None and f'sleeve_tail_{s}_img' in R.load(rig).by_name:
            pose[f'sleeve_tail_{s}_img'] = {'opacity': 1 - fill_law(theta_deg)}
        if rig is not None and f'paw_plug_{s}_img' in R.load(rig).by_name:
            # заплатка меха лапы под манжетой — вместе с углом кофты (`aop_<s>_fill`)
            pose[f'paw_plug_{s}_img'] = {'opacity': fill_law(theta_deg)}
        if rig is not None and f'hood_low_{s}_img' in R.load(rig).by_name:
            up = theta_deg >= FLAP_SWITCH
            pose[f'hood_flap_{s}_img'] = {'opacity': 0.0 if up else 1.0}
            pose[f'hood_low_{s}_img'] = {'opacity': 1.0 if up else 0.0}
        if rig is not None:
            # прозрачности, которые ключуют клипы лестницы (`arm_clips.ladder_opacity`)
            import arm_clips
            u = ladder_law(theta_deg)
            for grp in arm_clips.ladder_opacity(s):
                if all(L in R.load(rig).by_name for L in grp):
                    for layer, (v_rest, v_pose) in grp.items():
                        pose[layer] = {'opacity': v_rest * (1 - u) + v_pose * u}
            pose.update(elbow_pose(rig, s, bend, u))
    return pose


def elbow_pose(rig, s, bend, u):
    """Локоть (`elbow.py`) в синтетической позе: кости `e_arm_<s>3` и веера
    на bend°, деталь локтя видна на `elbow.show(bend)` (её накладка — ещё и
    на силу лестницы u), край среза рукава — на `elbow.cut(bend)` пути к
    локтю (как клипы `aop_<s>_eoff` и `aop_<s>_cut` в `arm_clips.resolve`)."""
    import elbow as E
    rig = R.load(rig)
    out = {}
    if f'elbow_{s}_img' not in rig.by_name:
        return out
    if bend:
        out[f'e_arm_{s}3'] = {'drot': SGN[s] * math.radians(bend)}
        for k, off in E.fan_offsets(SGN[s] * math.radians(bend)).items():
            out[f'e_fan_{s}{k}'] = {'drot': off}
    sh = E.show(bend)
    out[f'elbow_{s}_img'] = {'opacity': sh}
    out[f'elbow_flat_{s}_img'] = {'opacity': sh * u}
    q = E.cut(bend)
    if q > 0:
        a, b = E.cut_polygon(s), E.cut_polygon(s, E.B + E.CUT_IN)
        out[E.cut_name(s) + '_path'] = {'vertices': {i: (a[i][0] + (b[i][0] - a[i][0]) * q,
                                                        a[i][1] + (b[i][1] - a[i][1]) * q) for i in E.CUT_FAR}}
    return out


def ladder_law(theta_deg):
    """Сила P30 на лестнице (`arm_keys.ladder`): 0 до мёртвой зоны, к 30°
    линейно, дальше 1 — закон прозрачностей, которые ключуют клипы
    `aop_<s>_<k>` (тень кромки капюшона, доводка 01.12)."""
    import arm_keys
    if theta_deg < arm_keys.DEAD:
        return 0.0
    return min(1.0, (theta_deg - arm_keys.DEAD) / (arm_keys.POSES[0] - arm_keys.DEAD))


def init_side(rig):
    rig = R.load(rig)
    for s in SIDES:
        c = rig.comps[rig.find(f'e_side_{s}')]
        SIDE_REST[s] = (c.a.get('x', 0.0), c.a.get('y', 0.0))


_KEYS = {}


def synthetic_keys(rig):
    """Ключи формы «жёсткая рука» для поз P30…P100 (`arm_keys.py`) —
    то, что этап А2 положит в клипы `aop_*`."""
    import arm_keys
    rig = R.load(rig)
    k = id(rig)
    if k not in _KEYS:
        # накладка полосы (доводка 01.12) — тот же перед рукава, те же ключи
        # деталь локтя и её накладка (`elbow.py`) — ключи из тех же целей
        import elbow
        layers = {s: [f'sleeve_{NAME[s]}_img'] + [n for n in (f'sleeve_flat_{s}_img',) + elbow.layers(s)
                                                  if n in rig.by_name]
                  for s in SIDES}
        init_side(rig)
        _KEYS[k] = (layers, arm_keys.keys_for(rig, layers, lambda s, th: raise_pose(s, th, rig=rig)))
    return _KEYS[k]


def raise_pose_keys(rig, sides, theta_deg, bend=0.0):
    """Синтетический подъём с ключами формы по лестнице (п. 2.4); bend —
    сгиб локтя (`raise_pose`)."""
    import arm_keys
    init_side(rig)
    pose = raise_pose(sides, theta_deg, rig=rig, bend=bend)
    layers, keys = synthetic_keys(rig)
    for s in sides:
        for layer in layers[s]:
            v = arm_keys.ladder_vertices(rig, keys, layer, theta_deg)
            if v:
                pose.setdefault(layer, {})['vertices'] = v      # прозрачность накладки — та же поза
    return pose


# --- общее ------------------------------------------------------------------------------------
def body_view(scale=1.0):
    return R.View.window(*BODY, scale)


def composite_gray(pm):
    return pm[..., :3] + 0.5 * (1 - pm[..., 3:4])


def names_in(rig, prefix):
    return [rig.comps[c].name for c in rig.draw_order if rig.comps[c].name.startswith(prefix)]


def layers_above(rig, name):
    """Имена слоёв над слоем `name` (порядок отрисовки)."""
    order = [rig.comps[c].name for c in rig.draw_order]          # снизу вверх
    i = order.index(name)
    return order[i + 1:]


def save(path, img):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(path)


# --- уши мальчика v4 (заказчик 08.12) ---------------------------------------------------------
# Уши мальчика заменены по игрушке (`tool/rive/boy_ears.py`): у 31e1897 они
# другие, поэтому сверки с эталоном (покой, покой при выборке, CLI, дрейф
# дыхания) уши не сравнивают — их проверяет `tool/rive/check_ears.py`
# (покой против сборки до замены, стык с капюшоном по кадрам всех клипов).
EAR_LAYERS = ['ear_left_img', 'ear_right_img']
# швы уха с капюшоном (`rebuild_rig.SEAMS`): у 31e1897 и у ушей v4
# (`boy_ears.SEAM_L/R`); капюшон ближе EAR_WELD ед. к ним в дрейфе не сравнивается
EAR_SEAM_LINES = [[(366, 224), (401, 205), (412, 198)], [(621, 208), (639, 216), (647, 210)],
                  [(368, 227), (403, 208), (414, 201)], [(618, 211), (636, 219), (644, 213)]]
EAR_WELD = 28.0                  # SEAM_R 16 ед. + треугольник сетки капюшона (до 12 ед.)
TEX_T = (85.9289, -149.3001)     # холст слоёв → мир: мир = K · пиксель + TEX_T


def _hood_fix():
    import hood_fix
    return hood_fix


def band_mask(rig):
    """Пиксели холста слоёв, которые `hood_fix.band` перекрасил (верх полосы
    капюшона под подбородком) и `hood_fix.hem_corners` (низ боковины у
    углов), с запасом 2 px."""
    rig = R.load(rig)
    try:
        face = rig.texture(rig.find('face_img'))[..., 3] / 255.0
        m = np.zeros(face.shape, bool)
        for name in ('hood_img', 'hood_back_img'):         # полоса и её копия в заднике
            m |= _hood_fix().band_zone(rig.texture(rig.find(name))[..., 3] / 255.0, face)
        hood_a = rig.texture(rig.find('hood_img'))[..., 3]
        hem = np.zeros(m.shape, bool)
        for side in ('l', 'r'):                             # низ боковины у углов (`hem_corners`)
            hem |= _hood_fix().hem_zone(hood_a, side)
        # вершину ищут уже по скруглённому углу — запас ещё 4 px
        m |= cv2.dilate(hem.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
    except KeyError:
        return None
    return cv2.dilate(m.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0


def band_mask_art(rig, size=1024):
    """То же на артборде size × size (мир = K · пиксель + TEX_T)."""
    m = band_mask(rig)
    if m is None:
        return None
    k = size / 1024.0
    M = np.array([[K * k, 0, TEX_T[0] * k], [0, K * k, TEX_T[1] * k]], np.float32)
    a = cv2.warpAffine(m.astype(np.uint8) * 255, M, (size, size), flags=cv2.INTER_LINEAR)
    return cv2.dilate((a > 0).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0


HOOD_CORNER_SLACK = 12.0         # треугольник сетки капюшона у края круга (до 12 ед.)


def sleeve_pin_world(rig, world):
    """Точки мира (N, 2), где вес рукава у угла капюшона намеренно другой
    (`hood_fix.sleeve_pin`: круг угла, до SLEEVE_PIN_R[1] ед. ниже края
    капюшона покоя, + треугольник сетки)."""
    hf = _hood_fix()
    rig = R.load(rig)
    try:
        hood = rig.texture(rig.find('hood_img'))[..., 3] > 127
    except KeyError:
        return np.zeros(len(world), bool)
    far = cv2.distanceTransform((~hood).astype(np.uint8), cv2.DIST_L2, 5) * K
    px = (np.asarray(world, float) - np.array(TEX_T)) / K
    pi = np.clip(np.round(px).astype(int), 0, [far.shape[1] - 1, far.shape[0] - 1])
    near = np.min([np.hypot(world[:, 0] - cx, world[:, 1] - cy) for cx, cy in hf.CORNERS.values()], axis=0)
    return (near <= hf.CORNER_R[1] + HOOD_CORNER_SLACK) & \
        (far[pi[:, 1], pi[:, 0]] <= hf.SLEEVE_PIN_R[1] + HOOD_CORNER_SLACK)


def sleeve_pin_points(rig, pts, lay_n, lay_o):
    """Точки холста (pts — пиксели холста слоёв), где ткань показывает рукав
    и вес его верха у угла капюшона намеренно другой (`hood_fix.sleeve_pin`:
    у края капюшона доля плеча — на груди): круг угла и SLEEVE_PIN_R[1] ед.
    ниже края капюшона покоя (+ треугольник сетки)."""
    hf = _hood_fix()
    rig = R.load(rig)
    try:
        hood = rig.texture(rig.find('hood_img'))[..., 3] > 127
    except KeyError:
        return np.zeros(len(pts), bool)
    far = cv2.distanceTransform((~hood).astype(np.uint8), cv2.DIST_L2, 5) * K
    pi = np.clip(np.round(pts).astype(int), 0, [far.shape[1] - 1, far.shape[0] - 1])
    world = pts * K + np.array(TEX_T)
    near = np.min([np.hypot(world[:, 0] - cx, world[:, 1] - cy) for cx, cy in hf.CORNERS.values()], axis=0)
    sleeve = np.char.startswith(lay_n.astype(str), 'sleeve_') | np.char.startswith(lay_o.astype(str), 'sleeve_')
    return sleeve & (near <= hf.CORNER_R[1] + HOOD_CORNER_SLACK) & \
        (far[pi[:, 1], pi[:, 0]] <= hf.SLEEVE_PIN_R[1] + HOOD_CORNER_SLACK)


def _near_lines(pts, lines):
    """Расстояние от точек (N, 2) до ближайшей ломаной из lines, ед."""
    d = np.full(len(pts), np.inf)
    for line in lines:
        for (ax, ay), (bx, by) in zip(line[:-1], line[1:]):
            ab = np.array([bx - ax, by - ay], float)
            t = np.clip(((pts - (ax, ay)) @ ab) / (ab @ ab), 0, 1)
            q = np.array([ax, ay]) + t[:, None] * ab
            d = np.minimum(d, np.hypot(*(pts - q).T))
    return d


def _ear_mask(rig, **kw):
    """Где в покое видны уши (артборд/холст по kw): разница рендера с ушами
    и без них, с запасом 2 px."""
    a = R.render(rig, premultiplied=True, **kw)
    b = R.render(rig, premultiplied=True, hide=EAR_LAYERS, **kw)
    m = (np.abs(a - b).max(-1) > 0).astype(np.uint8)
    return cv2.dilate(m, np.ones((5, 5), np.uint8)) > 0


# --- check_rest_identity ----------------------------------------------------------------------
BODY_LAYERS = ['shirt_img', 'sleeve_left_img', 'sleeve_right_img', 'paw_left_img', 'paw_right_img', 'hood_img']


ALPHA_SURPLUS = 0.025    # где прежний покой — один слой ткани над пустотой (α 0,976–0,988), а под новым рукавом кофта


def _rest_compare(a, b, surplus_ok):
    """Премультиплированные композиты покоя (без фона): цвет и прозрачность.
    surplus_ok — где новая сборка может быть плотнее (под рукавом кофта, а у
    прежнего рукава там был фон): не больше ALPHA_SURPLUS."""
    drgb = np.abs(a[..., :3] - b[..., :3]).max(-1) * 255
    da = (b[..., 3] - a[..., 3]) * 255
    up_bad = (da > 1.0 + 1e-3) & ~(surplus_ok & (da <= ALPHA_SURPLUS * 255 + 1.0))
    down_bad = da < -(1.0 + 1e-3)
    return drgb, da, up_bad, down_bad


def _surplus_zone(rn, ro, b_old):
    """Где прежний покой пропускал фон (слой ткани над пустотой или над
    полупрозрачной кофтой): прежняя альфа < 0,999."""
    return (b_old[..., 3] > 0.9) & (b_old[..., 3] < 0.999)


DOWN_PX_MAX = 40         # прежняя лапа под прежним рукавом (мех лапы шага А1 под рукавом убран): ≤ 2,4 % у 15–30 px


def check_rest_identity(new, old, out):
    """Поза покоя против 31e1897 на холсте слоёв (центры текселей), без
    фона, премультиплированно (fix_boy: было — на сером, со «скрытой»
    допуском 2,5 %): цвет ≤ 1/255 везде; прозрачность ≤ 1/255, кроме
    плотнее на ≤ 2,5 % там, где прежний рукав лежал на пустоте, а под
    новым — кофта (иначе на подъёме дыра), и прозрачнее — не больше
    DOWN_PX_MAX пикселей (мех прежней лапы под рукавом)."""
    rn, ro = R.load(new), R.load(old)
    # уши — без ушей у обоих (уши v4, `EAR_LAYERS`)
    a = R.render(ro, premultiplied=True, hide=EAR_LAYERS)
    b = R.render(rn, premultiplied=True, hide=EAR_LAYERS)
    drgb, da, up_bad, down_bad = _rest_compare(a, b, _surplus_zone(rn, ro, a))
    # полоса под подбородком перекрашена намеренно (`hood_fix.band`, 12.12)
    bm = band_mask(rn)
    if bm is not None and bm.shape == drgb.shape:
        drgb[bm] = 0
    res = dict(max_rgb=round(float(drgb.max()), 3), n_rgb_over_1=int((drgb > 1.0 + 1e-3).sum()),
               max_alpha_up=round(float(da.max()), 3), n_alpha_up_over_1=int((da > 1.0 + 1e-3).sum()),
               n_alpha_up_bad=int(up_bad.sum()), max_alpha_down=round(float(-da.min()), 3),
               n_alpha_down_over_1=int(down_bad.sum()))
    res['passed'] = res['n_rgb_over_1'] == 0 and res['n_alpha_up_bad'] == 0 and \
        res['n_alpha_down_over_1'] <= DOWN_PX_MAX
    res['band_masked_px'] = int(bm.sum()) if bm is not None else 0
    m = np.zeros(drgb.shape + (3,))
    m[..., 2] = np.where(da > 1.0, np.clip(da * 30, 40, 255), 0)
    m[..., 1] = np.where(da < -1.0, 255, 0)
    m[..., 0] = np.where(drgb > 1.0, 255, 0)
    base = composite_gray(b) * 255 * 0.35
    save(os.path.join(out, 'rest_diff_map.png'), np.where(m.any(-1, keepdims=True), m, base))
    save(os.path.join(out, 'rest_diff_x40.png'), np.repeat(np.clip(drgb * 40, 0, 255)[..., None], 3, -1))
    return res


CLI_BG = 29 / 255        # фон `rive --screenshot` (CLI 1.1.1)


def check_rest_sampled(new, old, out):
    """Покой на артборде 1024 (как `rive --screenshot`, выборка не по
    текселям): над фоном CLI — разница ≤ 1/255 почти везде. Край прежней
    сетки у рукава повторён (`paws_rig.sleeve_mesh`, `shirt_carry_img`),
    остаток — отдельные точки у угла подмышки и под кромкой капюшона:
    пикселей > 2/255 — не больше SAMPLED_PX2, кусков > 8/255 — не больше
    8 px каждый."""
    rn, ro = R.load(new), R.load(old)
    kw = dict(view='artboard', size=1024, premultiplied=True, hide=EAR_LAYERS)   # уши v4 — без ушей
    a, b = R.render(ro, **kw), R.render(rn, **kw)
    ca = a[..., :3] + (1 - a[..., 3:4]) * CLI_BG
    cb = b[..., :3] + (1 - b[..., 3:4]) * CLI_BG
    d = np.abs(ca - cb).max(-1) * 255
    bm = band_mask_art(rn)                       # полоса под подбородком (`hood_fix.band`)
    if bm is not None and bm.shape == d.shape:
        d[bm] = 0
    rep = _sampled_report(d, out, 'rest_sampled')
    rep['band_masked_px'] = int(bm.sum()) if bm is not None else 0
    return rep


SAMPLED_PX2 = 600
SAMPLED_BLOB8 = 8


def _sampled_report(d, out, name):
    big = (d > 8).astype(np.uint8)
    n, lab, st_, _ = cv2.connectedComponentsWithStats(big, connectivity=8)
    blob = int(st_[1:, cv2.CC_STAT_AREA].max()) if n > 1 else 0
    res = dict(max=round(float(d.max()), 2), n_over_1=int((d > 1).sum()), n_over_2=int((d > 2).sum()),
               n_over_8=int(big.sum()), largest_blob_over_8=blob)
    res['passed'] = res['n_over_2'] <= SAMPLED_PX2 and blob <= SAMPLED_BLOB8
    m = np.zeros(d.shape + (3,), np.uint8)
    m[d > 1] = (0, 0, 255)
    m[d > 2] = (0, 200, 0)
    m[d > 8] = (255, 0, 0)
    save(os.path.join(out, name + '_map.png'), m)
    return res


def check_rest_cli(new, old, out):
    """То же на настоящем рендере Rive: `rive --screenshot` позы привязки
    (`tool/rive/preview.py bind`) новой сборки и 31e1897 (кэш рядом с
    эталоном). Подкладку капюшона, лапы, бусины CLI 1.1.1 не рисует — там
    видно, что под ними (кофту под подкладкой новая сборка не меняет)."""
    sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
    import preview

    def shot(project, png):
        png = os.path.abspath(png)
        if os.path.exists(png):
            return np.asarray(Image.open(png).convert('RGB')).astype(np.float64)
        work, copy_ = preview.stage(os.path.abspath(project), 'bind', True)
        # CLI 1.1.1 обрезанное не рисует вовсе (бусины под срезом века — тоже):
        # с ClippingShape среза рукава у локтя (`elbow.py`) рукава в его кадре
        # пропадают целиком. В покое срез ничего не режет (край за манжетой) —
        # это сверяют `check_rest_identity` (питоновский рендер обрезку умеет)
        # и настоящий рантайм Rive (web, 03.12: покой и прямая рука — 0/255
        # против 230); для CLI срез из копии убирается
        sp = os.path.join(copy_, 'scene.rml')
        tree = ET.parse(sp)
        par = {c: p for p in tree.getroot().iter() for c in p}
        cut = [e for e in tree.getroot().iter('ClippingShape') if e.get('name') == 'elbow_cut']
        for e in cut:
            par[e].remove(e)
        if cut:
            tree.write(sp, encoding='unicode')
            CLI_NOTE['elbow_cut_removed'] = len(cut)
        try:
            subprocess.run(['rive', copy_, f'--screenshot={png}', '--advance=1'], check=True,
                           env=dict(os.environ, RIVE_NO_TUI='1'), stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=600)
        finally:
            shutil.rmtree(work, ignore_errors=True)
        return np.asarray(Image.open(png).convert('RGB')).astype(np.float64)
    ref_png = os.path.join(os.path.dirname(old), 'paws_ref_bind_cli.png')
    try:
        a = shot(old, ref_png)
    except OSError:
        a = shot(old, os.path.join(out, 'ref_bind_cli.png'))
    b = shot(new, os.path.join(out, 'new_bind_cli.png'))
    d = np.abs(a - b).max(-1)
    # уши v4: где видны уши той или другой сборки — не сравнивается
    ears = _ear_mask(R.load(old), view='artboard', size=1024) | _ear_mask(R.load(new), view='artboard', size=1024)
    if ears.shape == d.shape:
        d[ears] = 0
    bm = band_mask_art(R.load(new))              # полоса под подбородком (`hood_fix.band`)
    if bm is not None and bm.shape == d.shape:
        d[bm] = 0
    rep = _sampled_report(d, out, 'rest_cli')
    rep['ears_masked_px'] = int(ears.sum())
    rep['band_masked_px'] = int(bm.sum()) if bm is not None else 0
    rep.update(CLI_NOTE)
    return rep


CLI_NOTE = {}            # что убрано из копии для CLI (`check_rest_cli`)


# --- check_idle_drift ---------------------------------------------------------------------------
DRIFT_LAYERS = ['shirt_img', 'sleeve_left_img', 'sleeve_right_img', 'paw_left_img', 'paw_right_img', 'hood_img',
                'hood_back_img', 'face_img', 'ear_left_img', 'ear_right_img', 'shorts_img']


def _top_layer_map(rig, step):
    """Покой: для каждой точки сетки холста (шаг step px) — слой, который её
    показывает (верхний с α ≥ 0,5, сквозь верхние проходит ≥ 0,5), номер
    треугольника и барицентрики. → dict(pts (N,2) px, layer[N], tri[N], bary)."""
    st = R.State(rig)
    v = R.View.canvas(rig)
    H, W = v.h, v.w
    ys, xs = np.mgrid[step // 2:H:step, step // 2:W:step]
    pts = np.stack([xs.ravel() + 0.5, ys.ravel() + 0.5], -1)
    order = [rig.comps[c].name for c in rig.draw_order]           # снизу вверх
    t_above = np.ones(len(pts))
    best = -np.ones(len(pts), int)
    info = {}
    cand = [n for n in reversed(order) if n in DRIFT_LAYERS or n.startswith(('hood_flap_', 'sleeve_tail_', 'shirt_fill_'))]
    full = [n for n in reversed(order)]
    # прозрачность каждого слоя (в покое) в точках
    for n in full:
        try:
            cid = rig.find(n)
        except KeyError:
            continue
        if rig.comps[cid].tag != 'Image' or st.opacity(cid) <= 0:
            continue
        P, UV, tri = st.image_geometry(cid)
        cov = -np.ones((H, W), np.int32)
        R.raster_triangles(None, R.mapply(v.m, P), UV, tri, None, coverage=cov)
        ti = cov[ys.ravel(), xs.ravel()]
        tex = rig.texture(cid)[..., 3].astype(np.float64) / 255
        a = np.zeros(len(pts))
        ok = ti >= 0
        if ok.any():
            Q = R.mapply(v.m, P)
            t = tri[ti[ok]]
            A_, B_, C_ = Q[t[:, 0]], Q[t[:, 1]], Q[t[:, 2]]
            p = pts[ok]
            den = (B_[:, 0] - A_[:, 0]) * (C_[:, 1] - A_[:, 1]) - (B_[:, 1] - A_[:, 1]) * (C_[:, 0] - A_[:, 0])
            l1 = ((p[:, 0] - A_[:, 0]) * (C_[:, 1] - A_[:, 1]) - (p[:, 1] - A_[:, 1]) * (C_[:, 0] - A_[:, 0])) / den
            l2 = ((B_[:, 0] - A_[:, 0]) * (p[:, 1] - A_[:, 1]) - (B_[:, 1] - A_[:, 1]) * (p[:, 0] - A_[:, 0])) / den
            uvp = UV[t[:, 0]] * (1 - l1 - l2)[:, None] + UV[t[:, 1]] * l1[:, None] + UV[t[:, 2]] * l2[:, None]
            ix = np.clip(uvp[:, 0].astype(int), 0, tex.shape[1] - 1)
            iy = np.clip(uvp[:, 1].astype(int), 0, tex.shape[0] - 1)
            a[ok] = tex[iy, ix] * st.opacity(cid)
            if n in cand:
                bary = np.zeros((len(pts), 3))
                bary[ok] = np.stack([1 - l1 - l2, l1, l2], -1)
                info[n] = (cid, ti, bary, ok)
        if n in cand:
            take = (best < 0) & (a >= 0.5) & (t_above >= 0.5)
            best[take] = cand.index(n)
        t_above *= 1 - a
    return dict(pts=pts, best=best, cand=cand, info=info, H=H, W=W, view=v)


def _positions(rig, st, m):
    """Мир (ед. артборда) точек карты m в состоянии st; NaN — нет слоя."""
    out = np.full((len(m['pts']), 2), np.nan)
    for k, n in enumerate(m['cand']):
        sel = m['best'] == k
        if not sel.any() or n not in m['info']:
            continue
        cid, ti, bary, ok = m['info'][n]
        P, UV, tri = st.image_geometry(cid)
        t = tri[ti[sel]]
        b = bary[sel]
        out[sel] = P[t[:, 0]] * b[:, :1] + P[t[:, 1]] * b[:, 1:2] + P[t[:, 2]] * b[:, 2:3]
    return out


def _bone_names(rig, geo):
    names = []
    for bid, _ in geo.tendons:
        n = rig.comps[bid].name
        names.append(n[2:] if n.startswith(('b_', 'e_')) else n)
    return names


def check_idle_drift(new, old, out, step=6, every=6):
    """Сдвиг видимых в покое точек ткани против 31e1897 в петлях покоя:
    каждая точка сетки холста, которую в покое показывает ткань (слой — тот,
    что её показывает, у новой и у прежней сборки свой), — где она в кадре у
    новой сборки и у 31e1897; сдвиг ≤ 0,5 ед. у всех без исключения (план,
    Р8; fix_boy 30.11: прежнее исключение «плановой зоны» рукава снято —
    шов реглана и рукав у капюшона ходят по прежним весам)."""
    rn, ro = R.load(new), R.load(old)
    mn, mo = _top_layer_map(rn, step), _top_layer_map(ro, step)
    both = (mn['best'] >= 0) & (mo['best'] >= 0)
    lay_n = np.array([mn['cand'][i] if i >= 0 else '' for i in mn['best']])
    lay_o = np.array([mo['cand'][i] if i >= 0 else '' for i in mo['best']])
    # уши v4: точки, которые в покое показывает ухо той или другой сборки, —
    # не сравниваются (уши другие); их проверяет `tool/rive/check_ears.py`
    ear_pts = np.isin(lay_n, EAR_LAYERS) | np.isin(lay_o, EAR_LAYERS)
    # ...и капюшон у шва с ухом (сварка `SEAMS`, SEAM_R = 16 ед. от линии, и
    # треугольники, которые сварка задевает):
    # там капюшон ходит вместе с ухом, а ухо другое
    world = mn['pts'] * K + np.array(TEX_T)
    ear_pts |= _near_lines(world, EAR_SEAM_LINES) <= EAR_WELD
    # капюшон у нижних углов — на груди (`hood_fix`, 12.12): в этих кругах
    # капюшон (и его отворот, нижний слой) с эталоном не сравнивается
    hf = _hood_fix()
    hood_pts = np.char.startswith(lay_n.astype(str), 'hood_') | np.char.startswith(lay_o.astype(str), 'hood_')
    near_corner = np.min([np.hypot(world[:, 0] - cx, world[:, 1] - cy) for cx, cy in hf.CORNERS.values()], axis=0)
    corner_pts = hood_pts & (near_corner <= hf.CORNER_R[1] + HOOD_CORNER_SLACK)
    # ...и верх полосы под подбородком (`hood_fix.band`): наращённый мехом край
    # полосы в покое показывает капюшон, у эталона там мордочка — другой слой
    bm = band_mask(rn)
    if bm is not None:
        pi = np.clip(np.round(mn['pts']).astype(int), 0, [bm.shape[1] - 1, bm.shape[0] - 1])
        corner_pts |= bm[pi[:, 1], pi[:, 0]]
    # ...и верх рукава у угла (`hood_fix.sleeve_pin`): доля плеча на груди, как
    # у угла капюшона, — в дыхании он с эталоном не сравнивается
    sleeve_pts = sleeve_pin_points(rn, mn['pts'], lay_n, lay_o)
    corner_pts |= sleeve_pts
    both &= ~(ear_pts | corner_pts)
    rep = {}
    worst = (0.0, None, None)
    drift_max = np.zeros(len(mn['pts']))
    clips = [('idle_life', 720), ('idle_calm', 720), ('idle_asleep', 768)]
    for name, dur in clips:
        mx = 0.0
        for fr in range(0, dur + 1, every):
            sn = R.State(rn, [(name, fr / 60.0)])
            so = R.State(ro, [(name, fr / 60.0)])
            pn, po = _positions(rn, sn, mn), _positions(ro, so, mo)
            d = np.nan_to_num(np.hypot(*(pn - po).T))
            d[~both] = 0
            drift_max = np.maximum(drift_max, d)
            mx = max(mx, float(d.max()))
            if d.max() > worst[0]:
                worst = (float(d.max()), name, fr)
        rep[name] = round(mx, 3)
    i = int(np.argmax(drift_max))
    res = dict(max_wu=round(worst[0], 3), worst_clip=worst[1], worst_frame=worst[2], per_clip=rep,
               worst_point_px=[float(v) for v in mn['pts'][i]], worst_point_layer=lay_n[i],
               points=int(both.sum()), hood_points_skipped=int(corner_pts.sum()),
               sleeve_pin_points_skipped=int(sleeve_pts.sum()))
    big = drift_max > 0.25
    res['over_0.25_by_layer'] = {L: dict(points=int((big & (lay_n == L)).sum()),
                                         max=round(float(drift_max[big & (lay_n == L)].max()), 3))
                                 for L in sorted(set(lay_n[big]))}
    res['passed'] = worst[0] <= 0.5
    rest = composite_gray(R.render(rn, premultiplied=True)) * 255 * 0.4
    img = rest.copy()
    scale = 0.5
    for (x, y), dv, ok in zip(mn['pts'].astype(int), drift_max, both):
        if ok and dv > 0.02:
            c = (255 * min(1, dv / scale), 255 * max(0, min(1, (dv - scale) / scale)), 0)
            cv2.circle(img, (x, y), max(1, step // 2), c, -1)
    save(os.path.join(out, 'idle_drift_map.png'), img)
    return res


# --- кадры для проверок движения -------------------------------------------------------------------
def sweep_frames(rig, thetas=THETAS):
    rig = R.load(rig)
    for sides in ('l', 'r', 'lr'):
        for th in thetas:
            pose = raise_pose_keys(rig, sides, th)
            st = frame_state(rig, dict(pose=pose))
            yield f'raise_{sides}_{th:03d}', dict(pose=pose, side_phi=side_law(math.radians(th)) + rhythm(math.radians(th)),
                                                   pits={s: armpit_point(rig, st, s) for s in sides}, theta=th), True


# Сгиб локтя (`elbow.py`, замечание 02.12): поза подъёма и поворот
# `e_arm_<s>3` с костями веера, деталь локтя и срез рукава по сгибу
# (`raise_pose`); «−» — предплечье ниже (предел `elbow.LIMIT`), «+» — к
# голове; 1,5° — середина проявления детали и среза. Сгиб разрешён с
# `elbow.GATE` — поэтому кадры и на 15–20° (подъём «Ура»).
ELBOW_THETAS = (15, 20, 30, 55, 70, 85, 100)
ELBOW_PHIS = (-4, 1.5, 25, 50, 70)


def elbow_frames(rig, thetas=ELBOW_THETAS, phis=ELBOW_PHIS):
    import elbow
    rig = R.load(rig)
    if 'elbow_l_img' not in rig.by_name:
        return
    for sides in ('l', 'r', 'lr'):
        for th in thetas:
            for ph in phis:
                pose = raise_pose_keys(rig, sides, th, bend=ph)
                st = frame_state(rig, dict(pose=pose))
                yield f'elbow_{sides}_{th:03d}_e{ph:+05.1f}', dict(
                    pose=pose, side_phi=side_law(math.radians(th)) + rhythm(math.radians(th)),
                    pits={s: armpit_point(rig, st, s) for s in sides}, theta=th, elbow=ph), True


def side_in_frame(rig, st, s):
    """Контур бока C_s в кадре (везёт сетка кофты)."""
    import underarm
    rig = R.load(rig)
    sh = rig.find('shirt_img')
    P0, _, tri = R.State(rig).image_geometry(sh)
    return underarm.carry(P0, st.image_geometry(sh)[0], tri, np.array(GEOM['boy']['C'][s], float))


def armpit_point(rig, st, s, scale=2.0, out=2.0):
    """Подмышка в кадре — нижняя точка бока C_s, которую рука (рукав с
    ластовицей, «хвост») закрывает сплошь от верха бока (на out ед. снаружи
    бока). None — рука бок не закрывает."""
    rig = R.load(rig)
    Cs = side_in_frame(rig, st, s)
    sg = 1.0 if s == 'l' else -1.0
    q = Cs - np.array([sg * out, 0.0])
    x0, y0 = q.min(0) - 4
    x1, y1 = q.max(0) + 4
    v = R.View.window(x0, y0, x1, y1, scale)
    arm = _alpha(rig, st, v, only=[n for n in ARM_GROUP[s] if n in rig.by_name and not n.startswith('paw_')]) >= 0.5
    p = np.round(R.mapply(v.m, q)).astype(int)
    cov = arm[np.clip(p[:, 1], 0, v.h - 1), np.clip(p[:, 0], 0, v.w - 1)]
    if not cov[0]:
        return None
    k = 0
    while k + 1 < len(cov) and cov[k + 1]:
        k += 1
    return [float(v_) for v_ in Cs[k]]


def clip_frames(rig, step=20):
    """Кадры всех клипов (поверх покоя, как в приложении): через step кадров
    и последний."""
    for name, an in rig.anims.items():
        if name.startswith(('mop_', 'pose_')) or an.duration <= 2:
            continue
        dur = int(an.duration)
        frames = sorted(set(list(range(0, dur + 1, step)) + [dur]))
        for fr in frames:
            anims = [('idle_life', fr / 60.0), (name, fr / an.fps)]
            if name.startswith(PAW_CLIPS):
                # клип лапок (А2) — как его покажет приложение (`_resolveArms`):
                # лестница `aop_*`, бок, отворот, угол кофты; у 31e1897 его нет —
                # сверка, как у развёртки, с покоем: покой в той же фазе
                # (`idle_life` с 0), иначе впадины покоя, сдвинутые вдохом,
                # считались бы щелями
                import arm_clips
                anims, pose = arm_clips.resolve(rig, [('idle_life', 0.0), (name, fr / an.fps)])
                yield f'{name}@{fr}', dict(animation=anims, pose=pose), True
                continue
            yield f'{name}@{fr}', dict(animation=anims), False


def frame_state(rig, spec):
    return R.State(rig, spec.get('animation', [('idle_life', 0.0)]), spec.get('pose'))


def ref_spec(ro, spec):
    """Кадр для эталона 31e1897: клипов, которых у эталона нет (появились
    после него — сидячие замены «Ушко о плечо» и «Переступил», 12.12), он
    не знает — сверка, как у развёртки и клипов лапок, с покоем той же фазы:
    их дорожки убираются, остаётся покой."""
    anims = [a for a in spec.get('animation', []) if a[0] in ro.anims]
    return dict(spec, animation=anims or [('idle_life', 0.0)])


def axis_world(rig, st, s):
    w, p0, _ = R.bone_world(rig, f'b_arm_{s}1', st)
    return np.array(p0)


# --- движение: дыры, отворот / голова, запас, растяжение ----------------------------------------------
def _alpha(rig, st, v, only=None, hide=()):
    return R.render(rig, st=st, view=v, only=only, hide=hide, premultiplied=True, vectors=False)[..., 3]


def _art_grid(v):
    H, W = v.h, v.w
    ys, xs = np.mgrid[0:H, 0:W]
    return R.mapply(R.minv(v.m), np.stack([xs + 0.5, ys + 0.5], -1))


def _region(rig, st, v, art=None):
    """Где искать щели: круг 120 px холста (75,6 ед.) у каждой оси и полоса
    воротника ±30 px (план) — и ещё круг 40 ед. у угла подмышки (там
    рука сходится с боком; у оси его нет)."""
    art = _art_grid(v) if art is None else art
    m = np.zeros(art.shape[:2], bool)
    for s in SIDES:
        a = axis_world(rig, st, s)
        m |= np.hypot(art[..., 0] - a[0], art[..., 1] - a[1]) <= 120 * K
        px, py = GEOM['boy']['P'][s]
        m |= np.hypot(art[..., 0] - px, art[..., 1] - py) <= 40
    w, c0, _ = R.bone_world(rig, 'b_chest', st)
    rest = R.bone_world(rig, 'b_chest', R.State(rig))[1]
    dx, dy = c0[0] - rest[0], c0[1] - rest[1]
    x = art[..., 0] - dx
    yc = np.where(np.abs(x - 517) <= 177, 553 - 18 * (np.abs(x - 517) / 177) ** 2, 535 + (np.abs(x - 517) - 177))
    m |= (np.abs(art[..., 1] - dy - yc) <= 30 * K) & (np.abs(x - 517) <= 230)
    return m


# заплатка меха лапы `paw_plug_<s>` (проверка «Ура» 05.12) — с лапой: в руке
ARM_GROUP = {s: [f'sleeve_{NAME[s]}_img', f'paw_{NAME[s]}_img', f'paw_plug_{s}_img', f'sleeve_tail_{s}_img',
                 f'sleeve_flat_{s}_img', f'elbow_{s}_img', f'elbow_flat_{s}_img']
             for s in SIDES}


def _groups(rig):
    """Тело без рук (кофта, шорты, стопы, голова с капюшоном, отворот, тени)
    и каждая рука (рукав, лапа) — щель ищется внутри каждой
    группы: впадина силуэта МЕЖДУ рукой и телом (подмышка открылась, рука у
    капюшона) — это фон, а не щель."""
    names = set(rig.layer_names())
    arms = {s: [n for n in ARM_GROUP[s] if n in names] for s in SIDES}
    arm_all = set(sum(arms.values(), []))
    return [n for n in names if n not in arm_all], arms


def _group_holes(rig, st, v, r, region, full):
    torso, arms = _groups(rig)
    out = np.zeros(full.shape, bool)
    thin = np.zeros(full.shape, bool)
    body = None
    for names in [torso] + list(arms.values()):
        ga = _alpha(rig, st, v, only=names)
        solid = ga >= 0.5
        if body is None:
            body = solid
        else:
            # рука — без того, что лежит на теле: ластовица подмышки (решение
            # 30.11, п. 1.8) заходит на кофту полосой за боком, и рука с ней
            # обнимала угол подмышки — закрытие кругом 20 ед. заливало фон у
            # скругления 14 ед. (это впадина между рукой и телом, её смотрит
            # `armpit_gap`). Закрытие меньшего множества — не больше прежнего
            solid = solid & ~body
        cl = R.closing(solid, r)
        out |= cl & (full < 0.5)
        inner = cv2.erode(cl.astype(np.uint8), R.disk(max(1.0, 3 * v.m[0]))) > 0
        thin |= inner & (full < RESERVE_A)
    return out & region, thin & region & ~_soft_edge(full, v)


MIN_DEFECT = 4.0         # ед.² (1 px при 0,5 px/ед.): любой пиксель дыры (fix_boy; было 20 ед.²)


def _big(mask, scale, min_area=None):
    """Только связные куски площадью ≥ min_area (MIN_DEFECT) ед.²"""
    if not mask.any():
        return mask
    min_area = MIN_DEFECT if min_area is None else min_area
    n, lab, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), connectivity=8)
    keep = np.zeros(n, bool)
    keep[1:] = stats[1:, cv2.CC_STAT_AREA] >= min_area * scale * scale
    return keep[lab]


def _arm_near(rig, st, v, s, r=12):
    a = _alpha(rig, st, v, only=[n for n in ARM_GROUP[s] if n in rig.by_name])
    return cv2.dilate((a > 0.02).astype(np.uint8), R.disk(r * v.m[0])) > 0


def _soft_edge(full, v):
    """Мягкий край силуэта (в 4 ед. от пикселя с α < 0,5): полупрозрачен сам
    по себе — это не «не прорисовано» (щели ловит check_holes)."""
    return cv2.dilate((full < 0.5).astype(np.uint8), R.disk(max(1.0, 4 * v.m[0]))) > 0


def _full_holes(full, r, region, v):
    solid = full >= 0.5
    cl = R.closing(solid, r)
    inner = cv2.erode(cl.astype(np.uint8), R.disk(max(1.0, 3 * v.m[0]))) > 0
    return cl & ~solid & region, inner & (full < RESERVE_A) & region & ~_soft_edge(full, v)


RESERVE_A = 0.97         # ткань мальчика внутри пропускает 1,2–2,4 % (α 249–252): 0,98 недостижимо
REST_HOLE_LAYERS = ('shirt_img', 'sleeve_left_img', 'sleeve_right_img')


def rest_holes(rn, ro):
    """Сквозные точки покоя 31e1897, оставленные в ткани ради `rest_identity`.

    В прежнем покое между сетками кофты и рукава есть просветы в 1–10 px
    (у правого плеча под кромкой капюшона, у боков): там прежний покой
    прозрачен (α < RESERVE_A). Покой обязан совпасть до пикселя, поэтому
    новая кофта (рукав) там тоже прозрачна — дырочка внутри ткани. Когда
    рукав отходит от кофты, она едет с тканью и открывается: это та же
    прежняя точка, а не новая щель. → {слой: маска текселей}."""
    ref_a = R.render(ro, premultiplied=True, vectors=False)[..., 3]
    out = {}
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    for name in REST_HOLE_LAYERS:
        if name not in rn.by_name:
            continue
        a = rn.texture(rn.find(name))[..., 3]
        solid = (a >= 128).astype(np.uint8)
        holes = (cv2.morphologyEx(solid, cv2.MORPH_CLOSE, k) > 0) & (a < 128)
        if a.shape == ref_a.shape:
            holes &= ref_a < RESERVE_A
        if holes.any():
            out[name] = holes
    return out


def _hole_rig(rn, holes):
    """Тот же риг, у слоёв `holes` текстура — белая маска дырочек (+1 px):
    рендер альфы показывает, куда они уехали в кадре."""
    import copy
    r2 = copy.copy(rn)
    r2._tex = dict(rn._tex)
    r2._boxes = {}
    for name, m in holes.items():
        aid = r2.comps[r2.find(name)].raw.get('assetId')
        t = np.full(m.shape + (4,), 255, np.uint8)
        t[..., 3] = 255 * (cv2.dilate(m.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0)
        r2._tex[aid] = t
    return r2


P_R = 40.0               # ед.: круг у угла подмышки
P_SCALE = 4.0            # px/ед.: окно подмышки (щель в 1 ед. — 4 px)
SLIT_R = 1.5             # ед.: щель или зуб уже 3 ед.
SLIT_ASPECT = 3.0        # длина ≥ 3 ширины — щель / зуб, а не острый угол раствора
SLIT_LEN = 1.5           # ед.


def _thin(mask, ok):
    """Вытянутые куски маски: ширина 2·max(расстояние до края), длина =
    площадь / ширина; щель — длина ≥ SLIT_ASPECT ширин и ≥ SLIT_LEN ед."""
    from scipy import ndimage
    lab, n = ndimage.label(mask & ok)
    out = np.zeros(mask.shape, bool)
    if not n:
        return out
    dt = ndimage.distance_transform_edt(mask)
    for i in range(1, n + 1):
        c = lab == i
        w = 2 * max(float(dt[c].max()), 0.5)
        length = c.sum() / w
        if length >= SLIT_ASPECT * w and length >= SLIT_LEN * P_SCALE:
            out |= c
    return out


def armpit_defects(rig, st, pits=None):
    """Щель и зуб у угла подмышки (находка проверки А1: правая подмышка на
    5–11° — угол рукава висел «зубом», по обе стороны фон), в круге 40 ед.
    у P, окно 4 px/ед., без порога площади:
    - замкнутый фон внутри силуэта — любой;
    - щель: фон внутри закрытия силуэта кругом 1,5 ед., вытянутый (длина
      ≥ 3 ширины): прорезь уже 3 ед. между рукой и телом. Острый угол
      естественного раствора подмышки и зубчики края — не вытянутые;
    - зуб: ткань, которую снимает открытие кругом 1,5 ед., вытянутая.
    → {сторона: (маска замкнутого, щели, зуба, окно)}"""
    from scipy import ndimage
    out = {}
    for s in SIDES:
        px, py = GEOM['boy']['P'][s]
        if pits and pits.get(s) is not None:          # подмышка поднятой руки — у P'(θ) (п. 2.8)
            px, py = pits[s]
        v = R.View.window(px - P_R, py - P_R, px + P_R, py + P_R, P_SCALE)
        full = R.render(rig, st=st, view=v, premultiplied=True, vectors=False)[..., 3]
        solid = full >= 0.5
        yy, xx = np.mgrid[0:v.h, 0:v.w]
        circ = np.hypot(xx + 0.5 - v.w / 2, yy + 0.5 - v.h / 2) <= P_R * P_SCALE - 2
        r = SLIT_R * P_SCALE
        enclosed = ndimage.binary_fill_holes(solid) & ~solid & circ
        slit = _thin(R.closing(solid, r) & ~solid, circ)
        k = R.disk(r).astype(np.uint8)
        opened = cv2.dilate(cv2.erode(solid.astype(np.uint8), k), k) > 0
        tooth = _thin(solid & ~opened, circ)
        out[s] = (enclosed, slit, tooth, v)
    return out


FLAP_LAYERS = [f'hood_flap_{s}_img' for s in SIDES]
LOW_LAYERS = [f'hood_low_{s}_img' for s in SIDES]


def head_layers(rig):
    """Голова под рукой (вариант А): картинки от подкладки капюшона до первой
    руки в порядке отрисовки — капюшон, `hood_low_*`, мордочка, уши, задник."""
    order = [rig.comps[c].name for c in rig.draw_order if rig.comps[c].tag == 'Image']
    i = order.index('hood_lining_img')
    j = min(order.index(n) for s in SIDES for n in ARM_GROUP[s] if n in order)
    return order[i:j]


def _flap_frame(rn, st, spec, synthetic, label, v, art, res, scale):
    """Отворот (решение 30.11) в одном кадре.
    - Пока виден отворот (θ < θ_s и все утверждённые клипы), рука нигде не
      лежит поверх головы: капюшон над рукой, как у 31e1897, граница
      отворота с капюшоном не видна, лоскута кромки на руке нет. С θ_s
      отворот погашен (виден нижний слой) — рука перед капюшоном (можно).
    - У θ_s ± FLAP_MARGIN кадр с отворотом и кадр с нижним слоем совпадают
      (≤ 1/255): переключение невидимо.
    - Лапа не ближе EYE_MIN ед. к центрам глаз."""
    tail = label.rsplit('_', 1)[-1]           # развёртка `raise_<s>_<θ>`; у клипов лапок θ в имени нет
    th = int(tail) if synthetic and tail.isdigit() else None
    head = None
    for s in SIDES:                           # отворот стороны s виден — рука s не поверх головы
        fl = f'hood_flap_{s}_img'
        if fl not in rn.by_name or st.opacity(rn.find(fl)) <= 0:
            continue
        if head is None:
            head = _alpha(rn, st, v, only=head_layers(rn)) > 0.5
        arm = _alpha(rn, st, v, only=[n for n in ARM_GROUP[s] if n in rn.by_name]) > 0.5
        over = _big(arm & head, scale, 0.25)
        if over.any():
            res['flap_scrap'].append((label, s, int(over.sum())))
    if th is not None and abs(th - FLAP_SWITCH) <= FLAP_MARGIN and LOW_LAYERS[0] in rn.by_name:
        imgs = []
        for up in (False, True):
            pose = {k: dict(v_) for k, v_ in spec['pose'].items()}
            for s in SIDES:
                pose[f'hood_flap_{s}_img'] = {'opacity': 0.0 if up else 1.0}
                pose[f'hood_low_{s}_img'] = {'opacity': 1.0 if up else 0.0}
            imgs.append(R.render(rn, st=frame_state(rn, dict(pose=pose)), view=v, premultiplied=True, vectors=False))
        d = np.abs(imgs[0] - imgs[1]).max(-1) * 255
        if (d > 1 + 1e-3).any():
            res['flap_switch'].append((label, int((d > 1 + 1e-3).sum()), round(float(d.max()), 1)))
    paw = _alpha(rn, st, v, only=[f'paw_{NAME[s]}_img' for s in SIDES]) > 0.5
    if paw.any():
        d = min(float(np.hypot(art[..., 0][paw] - ex, art[..., 1][paw] - ey).min()) for ex, ey in EYES)
        res['paw_eye_min'] = min(res['paw_eye_min'], d)
        if d < EYE_MIN:
            res['paw_eye'].append((label, round(d, 1)))


def check_rest_flap(new, old):
    """Покой отворота: капюшон с отворотом и нижним слоем (как в файле) —
    тот же капюшон, что у 31e1897 (премультиплированно, ≤ 1/255)."""
    rn, ro = R.load(new), R.load(old)
    a = R.render(ro, only=['hood_img'], premultiplied=True)
    b = R.render(rn, only=['hood_img'] + FLAP_LAYERS + LOW_LAYERS, premultiplied=True)
    d = np.abs(a - b).max(-1) * 255
    bm = band_mask(rn)                           # полоса под подбородком (`hood_fix.band`)
    if bm is not None and bm.shape == d.shape:
        d[bm] = 0
    return dict(max=round(float(d.max()), 3), n_over_1=int((d > 1 + 1e-3).sum()), passed=bool((d <= 1 + 1e-3).all()),
                band_masked_px=int(bm.sum()) if bm is not None else 0)


def check_motion(new, old, frames, scale=0.5):
    """Щели, запас, отворот — по кадрам `frames`."""
    rn, ro = R.load(new), R.load(old)
    v = body_view(scale)
    r20 = 20 * scale
    g = GEOM['boy']
    art = _art_grid(v)
    res = dict(holes=[], flap_scrap=[], flap_switch=[], paw_eye=[], paw_eye_min=1e9,
               reserve=[], armpit_gap=[], n_frames=0, reserve_rest_holes=[])
    rh = rest_holes(rn, ro)
    res['rest_hole_texels'] = {k: int(m.sum()) for k, m in rh.items()}
    hrig = _hole_rig(rn, rh) if rh else None
    st0 = R.State(rn, [('idle_life', 0.0)])
    reg0 = _region(rn, st0, v, art)
    full0 = _alpha(rn, st0, v)
    h0, t0 = _group_holes(rn, st0, v, r20, np.ones_like(reg0), full0)
    ap0 = armpit_defects(rn, st0)
    grow = np.ones((7, 7), np.uint8)
    h0, t0 = cv2.dilate(h0.astype(np.uint8), grow) > 0, cv2.dilate(t0.astype(np.uint8), grow) > 0
    # щели покоя внутри самой руки (у 31e1897 между лапой и манжетой у
    # подмышки просвечивает фон — это в покое и так видно): едут с рукой
    # и впадины на краю самой руки (мех лапы у манжеты), которые в покое
    # закрывало тело позади: та же рука, тот же край — едут с рукой;
    # замкнутая дыра внутри руки сюда не входит (её ловят всегда)
    from scipy import ndimage
    arm0 = {}
    for s in SIDES:
        ga = _alpha(rn, st0, v, only=[n for n in ARM_GROUP[s] if n in rn.by_name])
        sol = ga >= 0.5
        notch = R.closing(sol, r20) & (ga < 0.5) & ~ndimage.binary_fill_holes(sol)
        m = ((h0 | t0) & (_arm_near(rn, st0, v, s))) | (cv2.dilate(notch.astype(np.uint8), grow) > 0)
        arm0[s] = art[m]
    # крапины фона у P, видимые в покое (прежние, в кофте): едут с кофтой
    vc = R.View.canvas(rn)
    solc = R.render(rn, st=st0, view=vc, premultiplied=True, vectors=False)[..., 3] >= 0.5
    artc = _art_grid(vc)
    near_p = np.zeros(solc.shape, bool)
    for s in SIDES:
        px, py = GEOM['boy']['P'][s]
        near_p |= np.hypot(artc[..., 0] - px, artc[..., 1] - py) <= P_R
    specks = ndimage.binary_fill_holes(solc) & ~solc & near_p
    srig = _hole_rig(rn, {'shirt_img': specks}) if specks.any() else None
    res['armpit_rest_specks_wu2'] = round(float(specks.sum()) * K * K, 2)
    for label, spec, synthetic in frames:
        st = frame_state(rn, spec)
        full = _alpha(rn, st, v)
        reg = np.ones(full.shape, bool)          # весь силуэт (fix_boy: было — только у оси и у P)
        holes, thin = _group_holes(rn, st, v, r20, reg, full)
        ap = armpit_defects(rn, st)
        apo = ap0 if synthetic else armpit_defects(ro, frame_state(ro, ref_spec(ro, spec)))
        pits = spec.get('pits') if synthetic else None
        if pits and any(p is not None and math.hypot(p[0] - GEOM['boy']['P'][q][0], p[1] - GEOM['boy']['P'][q][1]) > 8
                        for q, p in pits.items()):
            # подмышка поднятой руки (P'(θ)): тот же разбор в круге 40 ед. у неё
            app = armpit_defects(rn, st, pits)
            for s_ in pits:
                if pits[s_] is None:
                    continue
                for kind, m_ in zip(('enclosed', 'slit', 'tooth'), app[s_][:3]):
                    if m_.any():
                        res['armpit_gap'].append((label, s_ + "'", kind, round(float(m_.sum()) / P_SCALE ** 2, 2)))
        for s_ in SIDES:                          # что было у покоя (синтетика) / у 31e1897 в том же кадре — не считается
            was = cv2.dilate((apo[s_][0] | apo[s_][1] | apo[s_][2]).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
            if srig is not None:
                sa = R.render(srig, st=frame_state(srig, spec), view=ap[s_][3], only=['shirt_img'],
                              premultiplied=True, vectors=False)[..., 3] > 0.02
                was |= cv2.dilate(sa.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
            for kind, m in zip(('enclosed', 'slit', 'tooth'), ap[s_][:3]):
                m = m & ~was
                if m.any():
                    res['armpit_gap'].append((label, s_, kind, round(float(m.sum()) / P_SCALE ** 2, 2)))
        if holes.any() or thin.any():
            if synthetic:                        # что было и в покое (те же впадины) — не считается
                holes &= ~h0
                thin &= ~t0
                moved = np.zeros_like(holes)
                for s in SIDES:
                    if not len(arm0[s]):
                        continue
                    # впадины покоя за центром локтя (у лапы и манжеты) едут с
                    # предплечьем (`b_arm_<s>3`, локоть), прочие — с плечом
                    pts = [(arm0[s], 'b_arm_{}1')]
                    if 'elbow_l_img' in rn.by_name:
                        import elbow as E
                        fo = E.fore_mask(s, E.to_alac(s, arm0[s]))
                        pts = [(arm0[s][~fo], 'b_arm_{}1'), (arm0[s][fo], 'b_arm_{}3')]
                    for P_, bone in pts:
                        if not len(P_):
                            continue
                        b = bone.format(s)
                        T = R.mmul(R.bone_world(rn, b, st)[0], R.minv(R.bone_world(rn, b, st0)[0]))
                        q = R.mapply(v.m, R.mapply(T, P_)).astype(int)
                        ok = (q[:, 0] >= 0) & (q[:, 0] < v.w) & (q[:, 1] >= 0) & (q[:, 1] < v.h)
                        moved[q[ok, 1], q[ok, 0]] = True
                # ±4 px (8 ед.): впадина покоя при повороте руки ложится на
                # растр иначе на 1–2 px (замкнутую дыру в руке это не прячет:
                # она в `arm0` не входит)
                moved = cv2.dilate(moved.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
                holes &= ~moved
                thin &= ~moved
            else:                                # клип: против 31e1897 в том же кадре, по всему силуэту
                so = frame_state(ro, ref_spec(ro, spec))
                fo = _alpha(ro, so, v)
                ho, to = _full_holes(fo, r20, reg, v)
                hn, tn = _full_holes(full, r20, reg, v)
                holes = hn & ~(cv2.dilate(ho.astype(np.uint8), grow) > 0)
                thin = tn & ~(cv2.dilate(to.astype(np.uint8), grow) > 0)
            if hrig is not None and thin.any():  # прежние сквозные точки покоя, уехавшие с тканью
                ha = _alpha(hrig, frame_state(hrig, spec), v, only=list(rh))
                was = thin & (cv2.dilate((ha > 0.02).astype(np.uint8), grow) > 0)
                if was.any():
                    res['reserve_rest_holes'].append((label, int(was.sum())))
                    thin &= ~was
        holes, thin = _big(holes, scale), _big(thin, scale)
        if holes.any():
            res['holes'].append((label, int(holes.sum())))
        if thin.any():
            res['reserve'].append((label, int(thin.sum())))
        _flap_frame(rn, st, spec, synthetic, label, v, art, res, scale)
        res['n_frames'] += 1
    return res


SIDE_MARGIN = 0.05       # бок кофты: к растяжению 31e1897 при прежнем пределе бока — не больше


def side_stretch_ref(old):
    """Растяжение бока кофты у 31e1897 при подъёме до прежнего предела
    бока (0,08 рад, утверждённые движения): {сторона: s}."""
    ro = R.load(old)
    out = {}
    for s in SIDES:
        t = SIDE_CAP
        pose = {f'e_arm_{s}1': {'drot': SGN[s] * t}, f'e_side_{s}': {'drot': SGN[s] * t}}
        r = check_stretch(ro, [('ref', dict(pose=pose), True)], side_lim=None)
        out[s] = r['worst'].get('shirt_img:visible', (1.35, ''))[0]
    return out


def _uv_ref(rig, cid, UV):
    """Опора растяжения: текстура слоя в ед. артборда (uv → холст → ед.)."""
    m = rig.meshes[cid]
    tex = rig.texture(cid)
    th, tw = tex.shape[:2]
    return R.mapply(m.skin, UV - (tw / 2, th / 2))


def _stretch_ref(rig, layer, st, P0):
    """Главные растяжения треугольников слоя в кадре st против опоры P0."""
    cid = rig.find(layer)
    P1, _, tri = st.image_geometry(cid)
    e1, e2 = P0[tri[:, 1]] - P0[tri[:, 0]], P0[tri[:, 2]] - P0[tri[:, 0]]
    f1, f2 = P1[tri[:, 1]] - P1[tri[:, 0]], P1[tri[:, 2]] - P1[tri[:, 0]]
    E = np.stack([e1, e2], -1)
    Fm = np.stack([f1, f2], -1)
    det = E[:, 0, 0] * E[:, 1, 1] - E[:, 0, 1] * E[:, 1, 0]
    ok = np.abs(det) > 1e-12
    Ei = np.zeros_like(E)
    Ei[ok, 0, 0], Ei[ok, 1, 1] = E[ok, 1, 1] / det[ok], E[ok, 0, 0] / det[ok]
    Ei[ok, 0, 1], Ei[ok, 1, 0] = -E[ok, 0, 1] / det[ok], -E[ok, 1, 0] / det[ok]
    s = np.linalg.svd(Fm @ Ei, compute_uv=False)
    s[~ok] = np.nan
    return s[:, 0], s[:, 1], P0[tri].mean(1), Fm @ Ei


def check_stretch(new, frames, side_lim=None):
    """Растяжение треугольников рукава и кофты в кадрах подъёма. Пределы
    плана: рукав 1,15, шапка 1,2, угол подмышки 1,35; кофта на виду 1,15,
    бок кофты на прежних весах `side_*` — как у 31e1897 при прежнем пределе
    бока (`side_lim`, по сторонам) + 0,05, но не меньше 1,35. Сравнение —
    до двух знаков (1,153 — это 1,15)."""
    rn = R.load(new)
    g = GEOM['boy']
    rest = R.State(rn)
    worst = {}
    fails = []
    v = body_view(1.0)
    alpha_rest = {}
    ref_xy = {}
    # деталь локтя (`elbow.py`): меряется сама (рукав при сгибе срезан, а
    # срезанная часть не растянута — она не сгибается)
    elbow_layers = [n for s in SIDES for n in (f'elbow_{s}_img',) if n in rn.by_name]
    measured = ['sleeve_left_img', 'sleeve_right_img', 'shirt_img'] + elbow_layers
    for layer in measured:
        cid = rn.find(layer)
        P0, UV, tri = rest.image_geometry(cid)
        tex = rn.texture(cid)[..., 3]
        c = UV[tri].mean(1)
        # опора растяжения — развёртка (uv → ед.): у переда рукава и кофты это
        # и есть покой, у ластовицы (в покое схлопнута, площадь 0) — её
        # развёртка (замечание 30.11, `underarm.py`)
        P0 = _uv_ref(rn, cid, UV)
        ref_xy[layer] = P0
        a0 = 0.5 * np.abs((P0[tri[:, 1], 0] - P0[tri[:, 0], 0]) * (P0[tri[:, 2], 1] - P0[tri[:, 0], 1])
                          - (P0[tri[:, 1], 1] - P0[tri[:, 0], 1]) * (P0[tri[:, 2], 0] - P0[tri[:, 0], 0]))
        # треугольник с тканью (α > 0,5 в центре) и не вырожденный (> 0,05 ед.²)
        solid = tex[np.clip(c[:, 1].astype(int), 0, tex.shape[0] - 1), np.clip(c[:, 0].astype(int), 0, tex.shape[1] - 1)] > 127
        alpha_rest[layer] = solid & (a0 > 0.05)
    m = rn.meshes[rn.find('shirt_img')]
    names = _bone_names(rn, m)
    side_i = [k + 1 for k, n in enumerate(names) if n.startswith('side_')]
    sidew = (m.wv * np.isin(m.wi, side_i)).sum(1)
    side_zone = (sidew[m.tri] > 0.05).any(1)
    for label, spec, synthetic in frames:
        st = frame_state(rn, spec)
        # что видно в кадре: над кофтой — всё, что выше неё (рукава, лапы, голова)
        above = _alpha(rn, st, v, only=layers_above(rn, 'shirt_img'))
        pits = spec.get('pits', {})
        for layer in measured:
            if layer.startswith('elbow_') and st.opacity(rn.find(layer)) <= 0:
                continue
            smax, smin, cen, A = _stretch_ref(rn, layer, st, ref_xy[layer])
            P1 = st.image_geometry(rn.find(layer))[0]
            tri = rn.meshes[rn.find(layer)].tri
            c1 = R.mapply(v.m, P1[tri].mean(1)).astype(int)
            inside = (c1[:, 0] >= 0) & (c1[:, 0] < v.w) & (c1[:, 1] >= 0) & (c1[:, 1] < v.h)
            vis = np.zeros(len(tri), bool)
            if layer == 'shirt_img':
                vis[inside] = above[c1[inside, 1], c1[inside, 0]] < 0.5
            else:
                vis[inside] = True
            # треугольник нулевой площади в кадре не рисует ни пикселя (ластовица
            # схлопнута: в покое и за боком J) — его «растяжение» вдоль линии
            # ни о чём не говорит
            Pt = P1[tri]
            a1 = 0.5 * np.abs((Pt[:, 1, 0] - Pt[:, 0, 0]) * (Pt[:, 2, 1] - Pt[:, 0, 1])
                              - (Pt[:, 1, 1] - Pt[:, 0, 1]) * (Pt[:, 2, 0] - Pt[:, 0, 0]))
            vis &= a1 > 0.05
            smax = np.where(alpha_rest[layer] & vis, smax, np.nan)
            if layer == 'shirt_img':
                # план: на виду 1,15, в зоне угла подмышки (35 ед. от P) 1,35;
                # пока бок повёрнут (до 8°, `side_law`), кофта тянется как у
                # утверждённой 31e1897 при том же повороте бока (`side_lim` —
                # её растяжение при 0,08 рад), пропорционально повороту
                dP = np.minimum(np.hypot(*(cen - np.array(g['P']['l'])).T), np.hypot(*(cen - np.array(g['P']['r'])).T))
                zone = np.where(dP <= 35, 'corner', 'visible')
                phi = spec.get('side_phi', 0.0)
                ref = {q: (side_lim or {}).get(q, 1.0) for q in SIDES}
                lv = {q: max(1.15, 1 + (ref[q] - 1) * min(1.0, phi / SIDE_CAP) + 0.01) for q in SIDES}
                lim = np.where(zone == 'corner', 1.35, np.where(cen[:, 0] < 512, lv['l'], lv['r']))
            else:
                s = 'l' if ('left' in layer or '_l_' in layer) else 'r'
                ax = np.array(g['axis'][s])
                P = np.array(g['P'][s])
                dc = np.hypot(*(cen - ax).T)
                dp = np.hypot(*(cen - P).T)
                # подмышка поднятой руки — у P'(θ) (ластовица, п. 2.8): там
                # же предел угла (1,35), по месту в кадре
                if pits.get(s) is not None:
                    dp = np.minimum(dp, np.hypot(*(P1[tri].mean(1) - np.asarray(pits[s])).T))
                zone = np.where(dp <= 35, 'corner', np.where(dc <= g['r_cap'][s], 'cap', 'visible'))
                lim = np.where(zone == 'corner', 1.35, np.where(zone == 'cap', 1.2, 1.15))
            ok = np.isfinite(smax)
            over = ok & (np.round(smax, 2) > lim + 1e-9)
            for z in ('visible', 'cap', 'corner'):
                sel = ok & (zone == z)
                if sel.any():
                    k = (layer, z)
                    if float(smax[sel].max()) > worst.get(k, (0, ''))[0]:
                        worst[k] = float(smax[sel].max()), label
            if over.any():
                fails.append((label, layer, int(over.sum()), float(smax[over].max())))
    return dict(worst={f'{a}:{b}': (round(v[0], 3), v[1]) for (a, b), v in worst.items()}, fails=fails[:40],
                n_fail_frames=len(fails), passed=not fails)


# --- check_width: рука одной ширины от плеча (замечание заказчика 30.11, план п. 1.8) --------------
WIDTH_THETAS = list(range(0, 111, 5))
WIDTH_FROM = 30.0        # ° — с первой позы лестницы: ниже рука ещё лежит вдоль бока (покой утверждён, сам — конус)
WIDTH_ROOT = (0.15, 0.35)   # доли длины корень → манжета: пояс корня
WIDTH_MID = (0.45, 0.65)    # середина руки
WIDTH_MIN = 0.80         # min(ширина у корня) ≥ 0,80 · середина (решение 30.11: что видит глаз)
WIDTH_MAX = 1.15         # max(ширина у корня) ≤ 1,15 · середина — не «крыло»
WIDTH_GAIN = 0.13        # на позах лестницы — не меньше чем у прежней жёсткой руки + 0,13 (решение 30.11:
                         # справа на 55° +0,134; 10/16,5° дают +0,15, но правая подмышка на 110° уходит
                         # к 673 — несимметрично) …
WIDTH_GAIN_CAP = 0.85    # … но больше 0,85 не требуется: на 30° прежняя рука уже 0,80–0,85 (корень висящей
                         # руки почти как середина), +0,13 там — шире середины, т. е. «крыло»
LENGTH_TOL = 0.10        # видимая длина руки — ±10 % к той же руке, повёрнутой жёстко (как в покое)
WIDTH_FRACS = np.round(np.arange(0.10, 0.901, 0.05), 2)


def _run(mask, v, Q, nn, span=170.0, step=0.25):
    ts = np.arange(-span, span, step)
    pq = np.round(R.mapply(v.m, Q + ts[:, None] * nn)).astype(int)
    ok = (pq[:, 0] >= 0) & (pq[:, 0] < v.w) & (pq[:, 1] >= 0) & (pq[:, 1] < v.h)
    on = np.zeros(len(ts), bool)
    on[ok] = mask[pq[ok, 1], pq[ok, 0]]
    if not on.any():
        return 0.0
    c = len(ts) // 2
    if not on[c]:
        idx = np.flatnonzero(on)
        c = idx[np.argmin(np.abs(idx - c))]
    a, b = c, c
    while a > 0 and on[a - 1]:
        a -= 1
    while b + 1 < len(ts) and on[b + 1]:
        b += 1
    return (b - a + 1) * step


def arm_profile(rig, st, s, scale=2.0, rigid=False):
    """Ширина видимой руки поперёк оси. Корень — от верха бока T до подмышки
    P' (`armpit_point`), ось — от середины корня к середине края манжеты
    (жёстко с рукой); рука «сама» начинается за дальней по оси точкой корня
    (у косого корня перпендикуляр ближе выходит через бок). Ширина —
    сплошной кусок силуэта рукава (с ластовицей) поперёк оси на 10…90 %
    длины. Длина — от первого полного сечения до кончика лапы.
    → dict(widths, ratio, length, P, axis) или None (рука у бока)."""
    rig = R.load(rig)
    Pp = armpit_point(rig, st, s)
    Cs = side_in_frame(rig, st, s)
    if Pp is None:
        if not rigid:
            return None
        Pp = Cs[0]                       # жёсткая рука на высоких позах бок не закрывает: корень — у шапки
    T = Cs[0]
    m = rig.meshes[rig.find(f'sleeve_{NAME[s]}_img')]
    arm = rig.find(f'b_arm_{s}1')
    Tm = R.mmul(st.W(arm), dict(m.tendons)[arm])
    Mc = R.mapply(Tm, np.array(GEOM['boy']['cuff'][s]['edge'], float).mean(0, keepdims=True))[0]
    ax = R.bone_world(rig, f'b_arm_{s}1', st)[1]
    v = R.View.window(ax[0] - 260, ax[1] - 260, ax[0] + 260, ax[1] + 260, scale)
    names = [n for n in ARM_GROUP[s] if n in rig.by_name and not n.startswith('paw_')]
    sleeve = _alpha(rig, st, v, only=names) >= 0.5
    paw = _alpha(rig, st, v, only=[f'paw_{NAME[s]}_img']) >= 0.5
    M0 = (np.asarray(T) + np.asarray(Pp)) / 2
    d = Mc - M0
    L = float(np.hypot(*d))
    dn = d / L
    nn = np.array([-dn[1], dn[0]])
    s_hi = max(0.0, float((np.asarray(T) - M0) @ dn), float((np.asarray(Pp) - M0) @ dn))
    Mr = M0 + s_hi * dn
    span = L - s_hi
    w = np.array([_run(sleeve, v, Mr + f * span * dn, nn) for f in WIDTH_FRACS])
    ys, xs = np.nonzero(paw)
    tip = float(np.hypot(*(R.mapply(R.minv(v.m), np.c_[xs + 0.5, ys + 0.5]) - Mr).T).max()) if len(xs) else float('nan')
    root = w[(WIDTH_FRACS >= WIDTH_ROOT[0] - 1e-9) & (WIDTH_FRACS <= WIDTH_ROOT[1] + 1e-9)]
    mid = float(np.median(w[(WIDTH_FRACS >= WIDTH_MID[0] - 1e-9) & (WIDTH_FRACS <= WIDTH_MID[1] + 1e-9)]))
    return dict(widths=[round(float(x), 1) for x in w], ratio=round(float(root.min() / max(mid, 1e-6)), 3),
                ratio_max=round(float(root.max() / max(mid, 1e-6)), 3), mid=round(mid, 1),
                length=round(tip, 1), P=[round(float(x), 1) for x in Pp], axis=round(span, 1))


def rigid_pose(rig, sides, theta_deg):
    """Та же поза, но перед рукава жёстко и без ластовицы (рука покоя,
    повёрнутая с плечом, — эталон длины для `check_width`)."""
    import arm_keys
    rig = R.load(rig)
    init_side(rig)
    pose = raise_pose(sides, theta_deg, rig=rig)
    key = ('rigid', id(rig))
    if key not in _KEYS:
        layers = {s: [f'sleeve_{NAME[s]}_img'] for s in SIDES}
        _KEYS[key] = arm_keys.keys_for(rig, layers, lambda s, th: raise_pose(s, th, rig=rig), underarm=False)
    for s in sides:
        layer = f'sleeve_{NAME[s]}_img'
        v = arm_keys.ladder_vertices(rig, _KEYS[key], layer, theta_deg)
        if v:
            pose[layer] = {'vertices': v}
        if f'sleeve_flat_{s}_img' in rig.by_name:      # у прежней руки накладки полосы нет
            pose[f'sleeve_flat_{s}_img'] = {'opacity': 0.0}
        for n in (f'elbow_{s}_img', f'elbow_flat_{s}_img'):   # и детали локтя тоже
            if n in rig.by_name:
                pose[n] = {'opacity': 0.0}
    return pose


def check_width(new, thetas=WIDTH_THETAS, sides=('l', 'r', 'lr')):
    """Рука одной ширины от плеча (замечание заказчика 30.11, план п. 1.8;
    пороги — решение 30.11): l, r и lr на θ = 0…110° через 5°. С WIDTH_FROM:
    ширина поперёк оси в поясе корня (15–35 % длины корень → манжета) —
    не меньше WIDTH_MIN и не больше WIDTH_MAX от середины руки (45–65 %,
    медиана); на позах лестницы (30, 55, 80, 100, 110°) отношение у корня —
    не меньше прежней жёсткой руки + WIDTH_GAIN (но не больше WIDTH_GAIN_CAP);
    видимая длина руки (первое
    полное сечение → кончик лапы) — ±LENGTH_TOL к той же руке, повёрнутой
    жёстко (рука покоя; лапа ходит так же). Ниже WIDTH_FROM — только замер
    (рука лежит вдоль бока, покой утверждён)."""
    import arm_keys
    rn = R.load(new)
    rows, fails = [], []
    for ss in sides:
        for th in thetas:
            st = frame_state(rn, dict(pose=raise_pose_keys(rn, ss, th)))
            sr = frame_state(rn, dict(pose=rigid_pose(rn, ss, th)))
            for s in ss:
                p = arm_profile(rn, st, s)
                q = arm_profile(rn, sr, s, rigid=True)
                if p is None:
                    rows.append(dict(frame=f'{ss}_{th:03d}', side=s, closed=True))
                    continue
                lr_ = round(p['length'] / q['length'], 3) if q else None
                row = dict(frame=f'{ss}_{th:03d}', side=s, ratio=p['ratio'], ratio_max=p['ratio_max'],
                           ratio_rigid=q['ratio'] if q else None, widths=p['widths'], mid=p['mid'], P=p['P'],
                           length=p['length'], length_rigid=q['length'] if q else None, length_ratio=lr_)
                rows.append(row)
                if th < WIDTH_FROM - 1e-6:
                    continue
                bad = []
                if p['ratio'] < WIDTH_MIN - 1e-9:
                    bad.append('корень уже')
                if p['ratio_max'] > WIDTH_MAX + 1e-9:
                    bad.append('крыло')
                if th in arm_keys.POSES and q and p['ratio'] < min(q['ratio'] + WIDTH_GAIN, WIDTH_GAIN_CAP) - 1e-9:
                    bad.append('не шире прежней')
                if lr_ is not None and abs(lr_ - 1) > LENGTH_TOL + 1e-9:
                    bad.append('длина')
                if bad:
                    fails.append((row['frame'], s, p['ratio'], p['ratio_max'], q['ratio'] if q else None, lr_, bad))
    ok = [r for r in rows if not r.get('closed') and int(r['frame'][-3:]) >= WIDTH_FROM]
    return dict(rows=rows, fails=fails, min_ratio=min((r['ratio'] for r in ok), default=None),
                max_ratio=max((r['ratio_max'] for r in ok), default=None),
                length_ratio_range=[min((r['length_ratio'] for r in ok if r['length_ratio']), default=None),
                                    max((r['length_ratio'] for r in ok if r['length_ratio']), default=None)],
                from_deg=WIDTH_FROM, passed=not fails)


# --- веса, углы, порядок, размер -------------------------------------------------------------------
TORSO_BONES = {'chest', 'belly', 'breath', 'hips'}


def _old_zone(x, y, s):
    """Где у рукава прежние веса 31e1897 (fix_boy: шов реглана, сварка с
    капюшоном у плеча и с кофтой у подмышки): доля туловища у шва
    (`armness('sleeve')` < 1) или ближе SEAM_R[1] к строке `SEAMS`."""
    import rebuild_rig as rr
    if rr.armness('sleeve', x, y) < 1 - 1e-6:
        return True
    lines = [((359, 527), (371, 522)), ((663, 522), (675, 527)), ((324, 684), (324, 700)), ((709, 697), (709, 704))]
    return any(rr._seg_dist((x, y), list(ln)) <= rr.SEAM_R[1] for ln in lines)


def check_weights(new):
    """Рукав (Р5 с поправкой fix_boy): вне зоны прежних весов (шов
    реглана, сварки) — ≤ 2 кости, только кости руки и бок у угла подмышки;
    головы, капюшона и туловища там нет; `side_*` — только у угла (35 ед.)
    и у сварки подмышки; по длине руки целиком `arm_*1` (среди костей руки)
    — ≥ 60 %. В зоне прежних весов — веса 31e1897 (их гасят ключи формы при
    подъёме, `arm_keys`). Верх рукава у угла капюшона (`hood_fix.sleeve_pin`,
    доля плеча частью на груди, 12.12) — как зона прежних весов."""
    sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
    rn = R.load(new)
    g = GEOM['boy']
    rep = {}
    ok = True
    names = {c.id: c.name for c in rn.comps.values()}
    for s in SIDES:
        layer = f'sleeve_{NAME[s]}_img'
        cid = rn.find(layer)
        m = rn.meshes[cid]
        bones = [names.get(t[0], t[0]) for t in m.tendons]
        bones = [b[2:] if b.startswith('b_') else b for b in bones]
        # своя кость рукава у локтя (`elbow.free_sleeve`) — та же `arm_<s>3`
        bones = [b[:-1] if b == f'arm_{s}3s' else b for b in bones]
        nz = m.wv > 0
        P = R.State(rn).image_geometry(cid)[0]
        zone = np.array([_old_zone(x, y, s) for x, y in P])
        # верх рукава у угла капюшона — частью на груди намеренно (`hood_fix.sleeve_pin`)
        pin = sleeve_pin_world(rn, P)
        rep[f'{s}_sleeve_pin_vertices'] = int((pin & ~zone).sum())
        zone = zone | pin
        dP = np.hypot(*(P - np.array(g['P'][s])).T)
        corner = dP <= 35 + 1.0
        per = nz.sum(1)
        bad_bones, many = set(), 0
        for k in range(len(P)):
            if zone[k]:
                continue
            bs = {bones[i - 1] for i, z in zip(m.wi[k], nz[k]) if z and i > 0}
            extra = bs - {f'arm_{s}1', f'arm_{s}2', f'arm_{s}3', f'side_{s}'}
            if f'side_{s}' in bs and not corner[k]:
                extra.add(f'side_{s}')
            bad_bones |= extra
            many += per[k] > 2
        # жёсткая доля: среди костей руки только arm_*1
        arm_i = {f'arm_{s}{j}': [k + 1 for k, b in enumerate(bones) if b == f'arm_{s}{j}'] for j in (1, 2, 3)}

        def share(j):
            idx = arm_i[f'arm_{s}{j}']
            return (m.wv * np.isin(m.wi, idx)).sum(1) if idx else np.zeros(len(P))
        a1, a23 = share(1), share(2) + share(3)
        rigid = a23 <= 1e-6
        A = np.array(g['axis'][s])
        d = np.array({'l': (290, 662), 'r': (734, 662)}[s]) - A
        t = (P - A) @ d / (d @ d)
        hem = np.array(g['cuff'][s]['edge'])
        t_hem = float(((hem - A) @ d / (d @ d)).mean())
        t_soft = float(t[~rigid].min()) if (~rigid).any() else float(t.max())
        frac = (t_soft - t.min()) / (t_hem - t.min())
        rep[s] = dict(outside_zone_max_bones=int(per[~zone].max()) if (~zone).any() else 0,
                      outside_zone_over_2=int(many), outside_zone_bad_bones=sorted(bad_bones),
                      old_weight_zone_vertices=int(zone.sum()), rigid_arm1_length=round(frac, 3),
                      vertices=len(P), tendons=bones)
        ok &= many == 0 and not bad_bones and frac >= 0.6
    rep['passed'] = bool(ok)
    return rep


def clip_theta(rig, side, only=None, skip=()):
    """θ стороны по ключам клипов (градусы): ((min, клип), (max, клип));
    only — только эти клипы, skip — без этих."""
    e = rig.find(f'e_arm_{side}1')
    b = rig.find(f'b_arm_{side}1')
    re = rig.comps[e].a.get('rotation', 0.0)
    rb = rig.comps[b].a.get('rotation', 0.0)
    lo, hi = (0.0, ''), (0.0, '')
    for name, an in rig.anims.items():
        if (only is not None and name not in only) or name in skip:
            continue
        vals = {}
        for oid, pk, frames in an.keys:
            if pk == 15 and oid in (e, b):
                vals[oid] = [v for _, v, _, _ in frames]
        if not vals:
            continue
        de = [v - re for v in vals.get(e, [re])]
        db = [v - rb for v in vals.get(b, [rb])]
        for x in de:
            for y in db:
                th = math.degrees(SGN[side] * (x + y))
                if th < lo[0]:
                    lo = (th, name)
                if th > hi[0]:
                    hi = (th, name)
    return lo, hi


PAW_CLIPS = ('paw_up_', 'paw_cheer', 'arm_sweep_test', 'aop_')
ANGLE_LIM = (-3.0, 110.0)
ANGLE_EPS = 1e-5         # рад / ед.: ключ клипа от покоя своей кости — как у 31e1897 (запись в RML — до 1e-6)
# Клипы, переделанные по решению заказчика 11.12 (`tool/rive/clips_bonus_v2.py`,
# «Вздрогнул» и разбивки покоя): плечи, руки и ноги в них новые — с 31e1897 не
# сверяются. Щели, подмышки, запас и отворот их кадров проверяются, как у всех
# (`clip_frames`).
REMADE_1112 = ('pet_startle', 'idle_bonus_1', 'idle_bonus_2', 'idle_bonus_3', 'idle_bonus_4', 'idle_bonus_6')


def _rest_value(rig, oid, pk):
    c = rig.comps[oid]
    attr = R.PROPS.get(c.tag, {}).get(pk)
    return c.a.get(attr, R.DEFAULTS.get(attr, 0.0)) if attr else 0.0


def _keys_from_rest(rig, an, parts):
    """{(кость, свойство): [(время, ключ − покой, интерполяция, кривая)]} — то,
    что клип делает с костью (видимое движение), без её покоя."""
    out = {}
    for o, pk, f in an.keys:
        if o in rig.comps and rig.comps[o].name[2:] in parts:
            r0 = _rest_value(rig, o, pk)
            out[(rig.comps[o].name, pk)] = [(t, v - r0, it, cub) for t, v, it, cub in f]
    return out


def check_angles(new, old):
    """Клипы лапок (`paw_up_*`, `arm_sweep_test`, `aop_*`; появятся на этапе
    А2): θ в [−3°; 110°] (А). Утверждённые клипы — движение рук, ключиц, бока
    и ног как у 31e1897 (их θ — до −3,38° в «Расстроился» — прежние): те же
    ключи по времени и интерполяции, значения — от покоя своей кости (ось
    плеча перенесена, 29.11: покой `e_clav_*`, `e_arm_*`, `e_side_*` другой,
    и ключи сдвинуты на ту же величину — видимое движение то же), не дальше
    ANGLE_EPS."""
    rn, ro = R.load(new), R.load(old)
    rep = {}
    ok = True
    paw = [n for n in rn.anims if n.startswith(PAW_CLIPS)]
    for s in SIDES:
        lo, hi = clip_theta(rn, s, only=paw) if paw else ((0.0, ''), (0.0, ''))
        rep[s] = dict(min=round(lo[0], 2), min_clip=lo[1], max=round(hi[0], 2), max_clip=hi[1])
        ok &= ANGLE_LIM[0] - 1e-6 <= lo[0] and hi[0] <= ANGLE_LIM[1] + 1e-6
        alo, ahi = clip_theta(rn, s, skip=paw)
        rep[s]['approved'] = dict(min=round(alo[0], 2), min_clip=alo[1], max=round(ahi[0], 2), max_clip=ahi[1])
    parts = [f'{p}_{s}' for p in ('leg', 'shin', 'foot', 'arm', 'clav', 'hand', 'side') for s in SIDES]
    parts = [p for p in parts] + [f'arm_{s}{j}' for s in SIDES for j in (1, 2, 3)]
    diff = []
    worst = 0.0
    for name, an in rn.anims.items():
        ao = ro.anims.get(name)
        if ao is None or name.startswith(PAW_CLIPS) or name in REMADE_1112:
            continue
        kn, ko = _keys_from_rest(rn, an, parts), _keys_from_rest(ro, ao, parts)
        same = set(kn) == set(ko)
        for k in kn if same else ():
            fn, fo = kn[k], ko[k]
            if len(fn) != len(fo) or any((a[0], a[2], a[3]) != (b[0], b[2], b[3]) for a, b in zip(fn, fo)):
                same = False
                break
            d = max((abs(a[1] - b[1]) for a, b in zip(fn, fo)), default=0.0)
            worst = max(worst, d)
            same &= d <= ANGLE_EPS
        if not same:
            diff.append(name)
    rep['approved_changed_clips'] = diff
    rep['approved_max_delta'] = float(f'{worst:.3g}')
    rep['remade_1112'] = [n for n in REMADE_1112 if n in rn.anims]
    rep['limits'] = ANGLE_LIM
    rep['paw_clips'] = paw
    rep['passed'] = bool(ok and not diff)
    return rep


def check_order(project):
    root = ET.parse(os.path.join(project, 'scene.rml')).getroot()
    rules = sum(1 for e in root.iter() if e.tag == 'DrawRules' or e.tag == 'DrawTarget')
    bad = 0
    for kp in root.iter('KeyedProperty'):
        if kp.get('propertyKey') in ('121', '296'):
            bad += sum(1 for k in kp if k.tag == 'KeyFrameId')
    return dict(draw_rules=rules, keyframe_id_on_121_296=bad, passed=rules == 0 and bad == 0)


def check_size(riv):
    n = os.path.getsize(riv)
    return dict(bytes=n, limit=SIZE_MAX, passed=n <= SIZE_MAX)


# --- запуск ------------------------------------------------------------------------------------------
def run(project, riv, out=None, quick=False):
    t0 = time.time()
    old = ref_project()
    out = out or os.path.join(os.path.dirname(project), 'paws_checks')
    os.makedirs(out, exist_ok=True)
    rep = dict(variant='A', project=project, riv=riv, reference=old)
    rep['size'] = check_size(riv)
    rep['order'] = check_order(project)
    rep['weights'] = check_weights(project)
    rep['angles'] = check_angles(project, old)
    rep['rest_identity'] = check_rest_identity(project, old, out)
    rep['rest_flap'] = check_rest_flap(project, old)
    print('проверки: покой', json.dumps(rep['rest_identity'], ensure_ascii=False), json.dumps(rep['rest_flap']),
          flush=True)
    rep['rest_sampled'] = check_rest_sampled(project, old, out)
    rep['rest_cli'] = check_rest_cli(project, old, out) if not quick else dict(skipped=True)
    print('проверки: покой при выборке', json.dumps(rep['rest_sampled']), json.dumps(rep['rest_cli']), flush=True)
    rep['idle_drift'] = check_idle_drift(project, old, out, every=12 if quick else 6)
    print('проверки: дыхание', json.dumps(rep['idle_drift'], ensure_ascii=False), flush=True)
    thetas = sorted(set(THETAS + FINE)) if not quick else list(range(0, 111, 10))
    sw = list(sweep_frames(project, thetas))
    # сгиб локтя (замечание 02.12): растяжение, щели, подмышка, запас
    # быстрый прогон — крайние углы сгиба из ELBOW_PHIS (переразгиб по пределу −4°, сгиб 70°)
    ew = list(elbow_frames(project)) if not quick else \
        list(elbow_frames(project, (70, 100), (ELBOW_PHIS[0], ELBOW_PHIS[-1])))
    rep['stretch'] = check_stretch(project, sw + ew, side_lim=side_stretch_ref(old))
    rep['stretch']['side_reference_31e1897'] = side_stretch_ref(old)
    print('проверки: растяжение', json.dumps(rep['stretch']['worst'], ensure_ascii=False), flush=True)
    rep['width'] = check_width(project, thetas=WIDTH_THETAS if not quick else list(range(0, 111, 10)))
    print('проверки: ширина', json.dumps({k: rep['width'][k] for k in ('min_ratio', 'max_ratio', 'length_ratio_range',
                                                                        'fails', 'passed')},
                                        ensure_ascii=False), flush=True)
    frames = sw + ew + ([] if quick else list(clip_frames(R.load(project))))
    mo = check_motion(project, old, frames)
    rep['holes'] = dict(fails=mo['holes'], frames=mo['n_frames'], passed=not mo['holes'])
    rep['armpit_gap'] = dict(fails=mo['armpit_gap'], passed=not mo['armpit_gap'])
    rep['reserve'] = dict(fails=mo['reserve'], passed=not mo['reserve'],
                          rest_hole_texels=mo['rest_hole_texels'],
                          rest_holes_exposed=dict(frames=len(mo['reserve_rest_holes']),
                                                  max_px=max([n for _, n in mo['reserve_rest_holes']], default=0)))
    # отворот (решение 30.11): вся развёртка 0–110° каждой стороны и обеих и
    # все кадры клипов — без исключений
    rep['flap'] = dict(arm_over_head_while_flap=mo['flap_scrap'], switch=mo['flap_switch'],
                       paw_eye=mo['paw_eye'], paw_eye_min_wu=round(mo['paw_eye_min'], 1), switch_deg=FLAP_SWITCH,
                       passed=not (mo['flap_scrap'] or mo['flap_switch'] or mo['paw_eye']))
    rep['seconds'] = round(time.time() - t0, 1)
    failed = [k for k, v in rep.items() if isinstance(v, dict) and v.get('passed') is False]
    rep['failed'] = failed
    with open(os.path.join(out, 'report.json'), 'w', encoding='utf-8') as fh:
        json.dump(rep, fh, ensure_ascii=False, indent=1, default=str)
    print('проверки лапок:', 'не прошли: ' + ', '.join(failed) if failed else 'все прошли',
          '— отчёт', os.path.join(out, 'report.json'), flush=True)
    if failed:
        raise SystemExit('проверки лапок не прошли: ' + ', '.join(failed))
    return rep


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    out = None
    if '--out' in sys.argv:
        out = sys.argv[sys.argv.index('--out') + 1]
        args = [a for a in args if a != out]
    run(args[0], args[1], out=out, quick='--quick' in sys.argv)
