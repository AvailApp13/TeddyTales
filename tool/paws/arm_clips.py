"""Клипы поднятых лапок мальчика (`docs/paws/plan.md`, п. 2.4, Р6, Р7,
разд. 4) — шаг А2: механика без рисунков.

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py          # сборка: клипы пишутся сами
    python3 tool/paws/arm_clips.py <проект RML>            # дописать клипы в готовый проект
    python3 tool/paws/arm_clips.py --fixture               # таблица лестницы для теста приложения

Что пишется в `scene.rml` после `rebuild_rig.main` (`install` — одна
строка в `paws_rig.install`):

- **Лестница `aop_<s>_<k>`** (k = rest, 30, 55, 80, 100, 110; s = l, r) —
  однокадровые клипы ключей вершин (`MeshVertex` x/y, ключи 24/25, до
  скина). Ключи — те же, что у проверок сборки (`checks.synthetic_keys` →
  `arm_keys.keys_for`): какие слои и вершины вернул `keys_for`, те и
  пишутся. Каждый клип стороны ключует ОБЪЕДИНЕНИЕ вершин всех поз
  своего слоя (где поза вершину не двигает — её покой): `apply(aop_k, 1)`
  задаёт слой целиком, от прошлого кадра ничего не остаётся.
- **Переключатели** — однокадровые клипы прозрачностей: `aop_<s>_flap`
  (отворот `hood_flap_<s>` 1, нижний слой `hood_low_<s>` 0), `aop_<s>_low`
  (0 / 1), `aop_<s>_tail` (угол кофты `shirt_fill_<s>` 0, «хвост»
  `sleeve_tail_<s>` 1), `aop_<s>_fill` (1 / 0). У `Component` в rive 0.14
  нет прозрачности — приложение ставит её клипами, как рты (`mop_*`).
- **Клипы костей** `paw_up_l`, `paw_up_r`, `paw_up_both`,
  `arm_sweep_test` (разд. 4): только `e_arm_*1/2`, `e_hand_*`, `e_clav_*`,
  `e_head`; как у `Emo.track` — покой в кадре 0 и в `dur − 2`, и к подъёму
  плеча сами ключуются `shirt_flat_<s>` (min(1, θ/0,6 рад)) и бок
  `e_side_<s>` (θ, не больше `SIDE_CAP`). Форму, бок выше мёртвой зоны,
  отворот и угол кофты по факту угла ставит приложение (`_resolveArms`):
  прерванный клип или смесь не покажут их «не на своём угле».

`resolve(rig, clips)` — то же, что `_resolveArms` приложения, для
питоновского рендера: проверки сборки снимают кадры клипов лапок так, как
их покажет приложение. Приложение (`lib/bear/bear_arms.dart`) повторяет
законы отсюда; таблица `test/fixtures/arm_ladder.json` (`--fixture`)
сверяет их тестами с обеих сторон.
"""
import json
import math
import os
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
import arm_keys  # noqa: E402
import render as R  # noqa: E402

SIDES = ('l', 'r')
SGN = {'l': 1.0, 'r': -1.0}
FPS = 60
FIXTURE = os.path.join(ROOT, 'test', 'fixtures', 'arm_ladder.json')

# Клипы лапок: длина (кадры 60 к/с). Развёртка — 6 с (план, Р6: было 22 с;
# 6 с хватает стенду: на 30 к/с шаг в среднем ≈1,39°, наибольший ≈2,01°).
PAW_UP_DUR = 168          # 2,8 с
SWEEP_DUR = 360           # 6,0 с
PAW_CLIP_NAMES = ('paw_up_l', 'paw_up_r', 'paw_up_both', 'arm_sweep_test')

ROT, OP, VX, VY = 15, 18, 24, 25
LIN = '0 0 1 1'           # как `rebuild_rig.LIN`
EI = '0.42 0 0.58 1'      # как `rebuild_rig.EI`


# --- законы (одинаковые со сборкой и с приложением) ----------------------------------------
def _checks():
    import checks
    return checks


def ladder_clips(theta_deg):
    """Лестница (п. 2.4) клипами: [(суффикс клипа, сила)] по порядку — как
    `apply(aop_k, 1)`, `apply(aop_k+1, t)`; ниже мёртвой зоны — ничего."""
    lad = arm_keys.ladder(theta_deg)
    if not lad:
        return []
    if len(lad) == 1:
        k, t = lad[0]
        return [('rest', 1.0), (str(k), t)] if t < 1 else [(str(k), 1.0)]
    (a, _), (b, t) = lad
    return [(str(a), 1.0), (str(b), t)]


def side_base(theta_rad):
    """Поворот бока в мире (рад) без плечевого ритма: `checks.side_law` + ритм."""
    C = _checks()
    return C.side_law(theta_rad) + C.rhythm(theta_rad)


def fill_law(theta_deg):
    return _checks().fill_law(theta_deg)


def flap_up(theta_deg):
    return theta_deg >= _checks().FLAP_SWITCH


def ladder_opacity(s):
    """Слои, чью прозрачность ключуют клипы лестницы `aop_<s>_<k>` (доводка
    01.12): группы {слой: (покой, позы P30…P110)} — группа пишется, только
    если в риге есть все её слои. Смесь клипов даёт покой·(1 − u) + поза·u,
    u — сила P30 (`checks.ladder_law`). Тень кромки капюшона: над рукой
    гаснет, копия под рукой проявляется; накладка полосы у внутреннего края
    рукава (`flatband.py`) проявляется; заливка щели кофты у шапки
    (`paws_rig.crack_install`) проявляется так же, как сплющивается шапка
    (`arm_keys.cap_flatten` — те же позы лестницы)."""
    return [{f'hood_shade_{s}_img': (1.0, 0.0), f'hood_shade_low_{s}_img': (0.0, 1.0)},
            {f'sleeve_flat_{s}_img': (0.0, 1.0)},
            {f'shirt_crack_{s}_img': (0.0, 1.0)}]


# --- кадр как в приложении ---------------------------------------------------------------
def has_arms(rig):
    rig = R.load(rig)
    return all(f'aop_{s}_rest' in rig.anims for s in SIDES)


def resolve(rig, animations):
    """`_resolveArms` для питоновского рендера (Р6): после клипов — θ каждой
    руки по костям (п. 1.1), лестница `aop_*`, бок выше мёртвой зоны
    (`side_law`, ключица из бока вычитается), отворот по θ_s, угол кофты.
    Возвращает (клипы, поза) для `render.State` / `render.render`. Без
    клипов `aop_*` и ниже 3,5° — ничего (утверждённые клипы — до 2,9°).
    Покой отворота и угла кофты — как в файле, поэтому смесь без состояния
    даёт то же, что приложение с записью «по изменению»."""
    rig = R.load(rig)
    anims = list(animations)
    if not has_arms(rig):
        return anims, {}
    st = R.State(rig, anims)
    pose = {}
    for s in SIDES:
        th = R.theta(rig, s, st)
        lad = ladder_clips(th)
        anims += [(f'aop_{s}_{k}', 0.0, t) for k, t in lad]
        if lad:
            side = rig.comps[rig.find(f'e_side_{s}')].a
            clav = rig.find(f'e_clav_{s}')
            a = st.get(clav, 'rotation') - rig.comps[clav].a.get('rotation', 0.0)
            x0, y0 = side.get('x', 0.0), side.get('y', 0.0)
            c, sn = math.cos(-a), math.sin(-a)
            pose[f'e_side_{s}'] = dict(rotation=side.get('rotation', 0.0) + SGN[s] * side_base(math.radians(th)) - a,
                                       x=c * x0 - sn * y0, y=sn * x0 + c * y0)
        if flap_up(th) and f'aop_{s}_low' in rig.anims:
            anims.append((f'aop_{s}_low', 0.0, 1.0))
        f = fill_law(th)
        if f > 0 and f'aop_{s}_fill' in rig.anims:
            anims.append((f'aop_{s}_fill', 0.0, f))
    return anims, pose


# --- движения клипов костей (разд. 4) ---------------------------------------------------------
def _smooth(u):
    u = min(1.0, max(0.0, u))
    return u * u * (3 - 2 * u)


def _bez(ease, u):
    """CSS cubic-bezier — как `CubicEaseInterpolator`."""
    return R.cubic_ease(*(float(v) for v in ease.split()), min(1.0, max(0.0, u)))


RISE = '0.4 0 0.3 1'      # подъём: разгон и долгое замедление к вершине (пик ≈8,3°/кадр)
SOFT = '0.45 0 0.55 1'    # опускание и оседание: мягкие начало и конец
SWEEP = '0.3 0 0.7 1'     # развёртка: почти ровная скорость


# Край развёртки — с запасом 0,001° на запись ключа (7 значащих цифр,
# ошибка до 3·10⁻⁶°): `checks.check_angles` держит 110° с точностью 10⁻⁶°.
EDGE = 1e-3
PEAK, DIP, KEY = 104.0, 98.0, 100.0    # °: разд. 4
SWEEP_TOP = 110.0 - EDGE


def paw_theta(t):
    """θ поднятой лапки (градусы) в момент t, с (разд. 4, решение 30.11):
    без замаха и недолёта — θ ≥ 0 всегда (ниже покоя риг сам даёт щели в
    1–2 px). Подъём из покоя с плавным разгоном до 104° с замедлением,
    перелёт 104 → 98 → 100, держит до 2,05 с, мягкое опускание в покой к
    2,7 с."""
    if t <= 0:
        return 0.0
    if t < 0.6:
        return PEAK * _bez(RISE, t / 0.6)
    if t < 0.75:
        return PEAK + (DIP - PEAK) * _bez(SOFT, (t - 0.6) / 0.15)
    if t < 0.85:
        return DIP + (KEY - DIP) * _bez(SOFT, (t - 0.75) / 0.1)
    if t < 2.05:
        return KEY
    if t < 2.7:
        return KEY * (1 - _bez(SOFT, (t - 2.05) / 0.65))
    return 0.0


WAVE_HZ, WAVE_T0, WAVE_T1 = 2.5, 0.85, 2.05     # три взмаха кистью, пока держит


def wave(t):
    """Взмахи кистью, ±1: три колебания 2,5 Гц, потом докачка — перелёт
    15 % и затухание за одно колебание (разд. 4)."""
    if t < WAVE_T0:
        return 0.0
    s = math.sin(2 * math.pi * WAVE_HZ * (t - WAVE_T0))
    if t < WAVE_T1:
        return s * _smooth((t - WAVE_T0) / 0.1)
    u = (t - WAVE_T1) * WAVE_HZ                   # доля колебания после трёх взмахов
    if u >= 1:
        return 0.0
    env = 1 - 0.85 * _smooth(4 * u) if u < 0.25 else 0.15 * (1 - _smooth((u - 0.25) / 0.75))
    return s * env


def sweep_theta(t):
    """Развёртка (плитка 49): 0 → 110 → 0 за 6 с, на 110° держит 0,3 с."""
    if t < 0.25:
        return 0.0
    if t < 2.85:
        return SWEEP_TOP * _bez(SWEEP, (t - 0.25) / 2.6)
    if t < 3.15:
        return SWEEP_TOP
    if t < 5.75:
        return SWEEP_TOP * (1 - _bez(SWEEP, (t - 3.15) / 2.6))
    return 0.0


# Звенья (разд. 4): кисть отстаёт на 4 кадра и машет ±12°. ⚠ Локоть пока
# жёсткий (план: отстаёт на 2–3 кадра, взмахи ±5°): на нынешнем рукаве сгиб
# локтя открывает щель у манжеты — 1–9 px на кадрах подъёма и взмахов
# (`check_holes`, проверено 30.11 на сборке А1). Вернуть ELBOW_LAG = 2,5
# кадра и ELBOW_WAVE = 5° с новой формой руки, проверив щели.
ELBOW_LAG, HAND_LAG = 0.0, 4.0 / FPS
LAG_CAP = 8.0                                     # °: отставание звена не больше
HAND_WAVE, ELBOW_WAVE = 12.0, 0.0                 # °: взмахи кисти и локтя
# ⚠ Голова к лапке (план: 2–3°) пока стоит: проверки сверяют кадры клипов
# лапок с покоем, и наклон головы сдвигает впадины капюшона у ушей и у
# верхнего края окна проверки — «щели» и «запас», которых нет (30.11).
# Включить HEAD_TILT = 2,5°, когда `check_motion` научится вести впадины
# покоя вместе с головой.
HEAD_TILT = 0.0


def _cap(v):
    return max(-LAG_CAP, min(LAG_CAP, v))


def clav_rad(theta_deg):
    """Ключица (рад) при θ в градусах: плечевой ритм Р4."""
    return _checks().rhythm(math.radians(theta_deg))


def arm_channels(th_fn, lag=0.0, waves=True, wave_sign=1.0, links=True):
    """Дорожки одной руки: {звено: f(t)} — `arm1`, `arm2`, `hand` в градусах
    (смещения от покоя в сторону подъёма), `clav` в радианах. θ(t − lag) —
    рука отстаёт на lag с (`paw_up_both`: правая на 2 кадра); links=False —
    локоть и кисть не отстают (развёртка: рука жёсткая, как у проверок)."""
    def a1(t):
        return th_fn(t - lag)

    def elbow(t):           # мировой угол звена отстаёт от плеча: смещение = θ(t − L) − θ(t)
        w = ELBOW_WAVE * wave(t - lag - 0.03) * wave_sign if waves else 0.0
        return (_cap(a1(t - ELBOW_LAG) - a1(t)) if links else 0.0) + w

    def hand(t):
        w = HAND_WAVE * wave(t - lag) * wave_sign if waves else 0.0
        return (_cap(a1(t - HAND_LAG) - a1(t - ELBOW_LAG)) if links else 0.0) + w

    def clav(t):
        return clav_rad(a1(t))
    return {'arm1': a1, 'arm2': elbow, 'hand': hand, 'clav': clav}


def head_tilt(t, s):
    """Голова к лапке на HEAD_TILT° (верх головы к поднятой руке: у левой по
    экрану руки поворот `e_head` минус), мягко, пока лапка поднята."""
    k = _smooth((t - 0.35) / 0.4) * (1 - _smooth((t - 2.0) / 0.5))
    return -SGN[s] * HEAD_TILT * k


def paw_specs():
    """{клип: (кадров, {сторона: дорожки}, голова f(t) | None)}. Голову клип
    не ключует, пока наклона нет: иначе петля настроения замирала бы на
    время клипа."""
    tilt = (lambda s: (lambda t: head_tilt(t, s))) if HEAD_TILT else (lambda s: None)
    return {
        'paw_up_l': (PAW_UP_DUR, {'l': arm_channels(paw_theta)}, tilt('l')),
        'paw_up_r': (PAW_UP_DUR, {'r': arm_channels(paw_theta)}, tilt('r')),
        # обе: правая отстаёт на 2 кадра, взмахи в противофазе; ключевой угол один — 100°
        'paw_up_both': (PAW_UP_DUR, {'l': arm_channels(paw_theta),
                                     'r': arm_channels(paw_theta, lag=2.0 / FPS, wave_sign=-1.0)}, None),
        'arm_sweep_test': (SWEEP_DUR, {s: arm_channels(sweep_theta, waves=False, links=False) for s in SIDES}, None),
    }


# --- запись клипов ---------------------------------------------------------------------------
class _Scene:
    """Имена и покой из `scene.rml` — сборка и дописывание в готовый проект
    дают одни и те же байты."""

    def __init__(self, root):
        self.root = root
        self.ab = root.find('Artboard')
        self.by_name = {}
        for e in self.ab.iter():
            if e.get('name'):
                self.by_name.setdefault(e.get('name'), e)

    def id(self, name):
        return self.by_name[name].get('id')

    def rest(self, name, attr, default=0.0):
        v = self.by_name[name].get(attr)
        return float(v) if v is not None else default


def _key(kp, frame, value, ease):
    import rebuild_rig as rr
    rr.cubic_key(kp, frame, value, ease)


def _anim(sc, name, dur):
    """Новый клип перед `idle_life` (как эмоции в `rebuild_rig.main`); тот
    же клип прежней записи — заменяется."""
    old = [a for a in sc.ab.findall('LinearAnimation') if a.get('name') == name]
    for a in old:
        sc.ab.remove(a)
    an = ET.Element('LinearAnimation', {'duration': str(dur), 'loopValue': '0', 'name': name})
    idle = next(a for a in sc.ab.findall('LinearAnimation') if a.get('name') == 'idle_life')
    sc.ab.insert(list(sc.ab).index(idle), an)
    return an


def _track(an, oid, prop, frames):
    ko = ET.SubElement(an, 'KeyedObject', {'objectId': oid})
    kp = ET.SubElement(ko, 'KeyedProperty', {'propertyKey': str(prop)})
    for fr, v, ease in frames:
        _key(kp, fr, v, ease)


def _emo_frames(base, dur, pts):
    """Как `Emo.track`: покой в 0 (кривая EI), точки, покой в dur − 2 (hold)."""
    return [(0, base, EI)] + [(f, base + v, LIN) for f, v in pts] + [(dur - 2, base, None)]


def paw_clip_tracks(sc, name, step=2):
    """Дорожки клипа: [(id, ключ, кадры)] — плотно, через step кадров, линейно."""
    import rebuild_rig as rr
    dur, arms, head = paw_specs()[name]
    frames = list(range(step, dur - 2, step))
    out = []

    def add(bone, pts, prop=ROT):
        out.append((sc.id(bone), prop, _emo_frames(sc.rest(bone, 'rotation'), dur, pts)))
    for s, ch in arms.items():
        sg = SGN[s]
        rad = {k: [(f, sg * math.radians(ch[k](f / FPS))) for f in frames] for k in ('arm1', 'arm2', 'hand')}
        add(f'e_arm_{s}1', rad['arm1'])
        add(f'e_arm_{s}2', rad['arm2'])
        add(f'e_hand_{s}', rad['hand'])
        add(f'e_clav_{s}', [(f, sg * ch['clav'](f / FPS)) for f in frames])
        # как `Emo.track` для `arm_*1`: складка под мышкой расправляется с
        # подъёмом плеча, бок идёт за рукой до SIDE_CAP (выше бок ставит
        # приложение)
        flat = [(0, 0.0, EI)] + [(f, min(1.0, max(0.0, sg * v / rr.RAISE_FULL)), LIN) for f, v in rad['arm1']] + \
            [(dur - 2, 0.0, None)]
        out.append((sc.id(f'shirt_flat_{s}_img'), OP, flat))
        add(f'e_side_{s}', [(f, max(-rr.SIDE_CAP, min(rr.SIDE_CAP, v))) for f, v in rad['arm1']])
    if head is not None:
        add('e_head', [(f, math.radians(head(f / FPS))) for f in frames])
    return dur, out


def write_paw_clips(sc):
    names = []
    for name in PAW_CLIP_NAMES:
        dur, tracks = paw_clip_tracks(sc, name)
        an = _anim(sc, name, dur)
        for oid, prop, frames in tracks:
            _track(an, oid, prop, frames)
        names.append(name)
    return names


def ladder_keys(project):
    """{сторона: {слой: {номер вершины: {поза: (x, y)}}}} — ключи
    `arm_keys.keys_for` (через `checks.synthetic_keys`), объединённые по
    позам: у каждой вершины значение на всех позах (нет ключа — покой)."""
    C = _checks()
    rig = R.load(project)
    layers, keys = C.synthetic_keys(rig)
    side_of = {L: s for s, ls in layers.items() for L in ls}
    out = {s: {} for s in SIDES}
    for (layer, pose), vs in keys.items():
        lay = out[side_of[layer]].setdefault(layer, {})
        for i in vs:
            lay.setdefault(int(i), {})
    for s in SIDES:
        for layer, verts in out[s].items():
            m = rig.meshes[rig.find(layer)]
            for i, per in verts.items():
                x, y = m.xy[i]
                per['rest'] = (float(x), float(y))
                for p in arm_keys.POSES:
                    per[str(p)] = keys.get((layer, p), {}).get(i, (float(x), float(y)))
    return rig, out


def vertex_value(v):
    """Ключ вершины — с той же точностью, что вершины сеток лапок
    (`paws_rig.set_mesh`, .8g): покой в клипе обязан совпасть с вершиной."""
    return f'{v:.8g}'


def write_aop(sc, project):
    """Лестница и переключатели (п. 2.4, 2.6, 2.8). У `aop_<s>_rest` — сами
    строки x/y вершин из `scene.rml`: после первого подъёма рукав в покое
    стоит ровно как в файле, без округления."""
    rig, lk = ladder_keys(project)
    vert = {e.get('id'): e for e in sc.ab.iter() if e.tag in ('MeshVertex', 'ContourMeshVertex')}
    stats = {}
    for s in SIDES:
        for k in ('rest',) + tuple(str(p) for p in arm_keys.POSES):
            an = _anim(sc, f'aop_{s}_{k}', 1)
            n = 0
            for layer, verts in sorted(lk[s].items()):
                m = rig.meshes[rig.find(layer)]
                for i in sorted(verts):
                    vid = m.vids[i]
                    assert vid is not None, f'{layer}: у вершины {i} нет id — ключ не на что повесить'
                    if k == 'rest':
                        xs, ys = vert[vid].get('x', '0'), vert[vid].get('y', '0')
                    else:
                        xs, ys = (vertex_value(v) for v in verts[i][k])
                    ko = ET.SubElement(an, 'KeyedObject', {'objectId': vid})
                    for prop, v in ((VX, xs), (VY, ys)):
                        kp = ET.SubElement(ko, 'KeyedProperty', {'propertyKey': str(prop)})
                        ET.SubElement(kp, 'KeyFrameDouble', {'value': v, 'frame': '0',
                                                             'interpolationType': 'hold'})
                    n += 1
            # прозрачности лестницы (доводка 01.12): у покоя — как в файле, у
            # поз — 0 / 1; приложение смешивает их как вершины, сила P30 —
            # закон перехода (`checks.ladder_law`)
            for grp in ladder_opacity(s):
                if not all(L in sc.by_name for L in grp):
                    continue
                for layer, (v_rest, v_pose) in sorted(grp.items()):
                    _track(an, sc.id(layer), OP, [(0, v_rest if k == 'rest' else v_pose, None)])
            stats[f'aop_{s}_{k}'] = n
        for name, values in ((f'aop_{s}_flap', {f'hood_flap_{s}_img': 1.0, f'hood_low_{s}_img': 0.0}),
                             (f'aop_{s}_low', {f'hood_flap_{s}_img': 0.0, f'hood_low_{s}_img': 1.0}),
                             (f'aop_{s}_tail', {f'shirt_fill_{s}_img': 0.0, f'sleeve_tail_{s}_img': 1.0}),
                             (f'aop_{s}_fill', {f'shirt_fill_{s}_img': 1.0, f'sleeve_tail_{s}_img': 0.0})):
            if not all(n in sc.by_name for n in values):
                continue
            an = _anim(sc, name, 1)
            for layer, v in values.items():
                _track(an, sc.id(layer), OP, [(0, v, None)])
            stats[name] = len(values)
    return stats


def add_clips(project):
    """Дописать клипы лапок в `scene.rml` проекта (после `rebuild_rig.main`)."""
    import rebuild_rig as rr
    path = os.path.join(project, 'scene.rml')
    tree = ET.parse(path)
    root = tree.getroot()
    sc = _Scene(root)
    paw = write_paw_clips(sc)
    stats = write_aop(sc, project)            # ключи — по сеткам проекта, как он записан
    rr.check_keys(root)                       # чужой тип ключа рантайм молча пропускает (CLAUDE.md)
    ET.indent(tree, space='    ')
    tree.write(path, encoding='unicode')
    print('лапки А2: клипы', ', '.join(paw), '; лестница', json.dumps(stats, ensure_ascii=False))
    return stats


def install():
    """Из `paws_rig.install`: после `rebuild_rig.main` дописать клипы."""
    import rebuild_rig as rr
    main0 = rr.main

    def main(project):
        r = main0(project)
        add_clips(project)
        return r
    rr.main = main


# --- таблица для тестов приложения ------------------------------------------------------------
FIXTURE_THETAS = [-5, -3.38, 0, 2.86, 3.4, 3.5, 3.75, 4, 4.25, 4.5, 4.58, 4.6, 5, 8, 10, 14.9, 15, 20, 29.9, 30,
                  42, 55, 67, 80, 90, 100, 104, 105, 110, 115]


def fixture():
    C = _checks()
    cases = []
    for th in FIXTURE_THETAS:
        r = math.radians(th)
        cases.append(dict(theta=th, ladder=[[k, round(t, 9)] for k, t in ladder_clips(th)],
                          fill=round(fill_law(th), 9), flap_up=flap_up(th),
                          side_base=round(side_base(r), 9) if th >= arm_keys.DEAD else None,
                          rhythm=round(C.rhythm(r), 9)))
    return dict(
        note='Лестница лапок (`tool/paws/arm_clips.py --fixture`): приложение '
             '(`lib/bear/bear_arms.dart`) сверяет с ней свои законы.',
        dead_deg=arm_keys.DEAD, poses=list(arm_keys.POSES), flap_switch_deg=C.FLAP_SWITCH,
        fill_deg=[C.FILL_ON, C.FILL_FULL], side_cap=C.SIDE_CAP, side_back_deg=math.degrees(C.SIDE_BACK),
        rhythm=[R.RHYTHM[0], math.degrees(R.RHYTHM[1]), R.RHYTHM[2]], cases=cases)


def main():
    args = sys.argv[1:]
    if args and args[0] == '--fixture':
        os.makedirs(os.path.dirname(FIXTURE), exist_ok=True)
        with open(FIXTURE, 'w', encoding='utf-8') as fh:
            json.dump(fixture(), fh, ensure_ascii=False, indent=1)
            fh.write('\n')
        print('таблица —', FIXTURE)
        return
    add_clips(os.path.abspath(args[0]))


if __name__ == '__main__':
    main()
