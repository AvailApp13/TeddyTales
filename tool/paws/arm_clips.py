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
- **Локоть** (`elbow.py`, замечание 02.12): лестница держит деталь локтя
  видимой (её накладку — как накладку рукава), а `aop_<s>_eoff` с силой
  1 − `elbow.show(сгиб)` её гасит: без сгиба детали нет. `aop_<s>_cut` с
  силой `elbow.cut(сгиб)` ставит край среза рукава `elbow_cut_<s>` к локтю
  (ключи вершин пути). Прямая рука — ровно рукав 230.
- **Клипы костей** `paw_up_l`, `paw_up_r`, `paw_up_both`,
  `arm_sweep_test` (разд. 4) и «Ура» `paw_cheer_both` (замечание 02.12):
  только `e_arm_*1`, локоть `e_arm_*3` и кости веера `e_fan_*k` (k/6
  сгиба, `elbow.py`), `e_arm_*2` в покое, `e_hand_*`, `e_clav_*`,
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
PAW_CLIP_NAMES = ('paw_up_l', 'paw_up_r', 'paw_up_both', 'arm_sweep_test', 'paw_cheer_both')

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
            {f'shirt_crack_{s}_img': (0.0, 1.0)},
            # локоть (`elbow.py`, замечание 02.12): лестница деталь локтя
            # держит видимой (и в `aop_<s>_rest` — его приложение ставит один
            # раз, когда рука ушла в покой, и тут же `aop_<s>_eoff` с силой 1),
            # накладку полосы детали — как накладку рукава (0 → 1); пока локоть
            # не согнут, обе гасит клип `aop_<s>_eoff` (сила 1 − `elbow.show`)
            {f'elbow_{s}_img': (1.0, 1.0)},
            {f'elbow_flat_{s}_img': (0.0, 1.0)}]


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
    даёт то же, что приложение с записью «по изменению». Сгиб локтя
    (`e_arm_<s>3`) ограничен по θ (`elbow.elbow_limit`): у покоя рука
    прямая — в смеси и в гаснущем клипе локоть выпрямляется вместе с
    опусканием руки; кости веера `e_fan_<s>k` — k/6 сгиба после предела;
    деталь локтя и срез рукава — по итоговому сгибу (`elbow.show`,
    `elbow.cut`): без сгиба — рукав 230."""
    import elbow
    rig = R.load(rig)
    anims = list(animations)
    if not has_arms(rig):
        return anims, {}
    st = R.State(rig, anims)
    pose = {}
    for s in SIDES:
        th = R.theta(rig, s, st)
        e3 = rig.find(f'e_arm_{s}3')
        rest3 = rig.comps[e3].a.get('rotation', 0.0)
        bend = math.degrees(SGN[s] * (st.get(e3, 'rotation') - rest3))
        lim = elbow.elbow_limit(bend, th)
        if abs(lim - bend) > 1e-9:
            pose[f'e_arm_{s}3'] = dict(rotation=rest3 + SGN[s] * math.radians(lim))
        for k, off in elbow.fan_offsets(SGN[s] * math.radians(lim)).items():
            fb = f'e_fan_{s}{k}'
            if fb in rig.by_name:              # как приложение: пишется, только если не так
                want = rig.comps[rig.find(fb)].a.get('rotation', 0.0) + off
                if abs(st.get(rig.find(fb), 'rotation') - want) > 1e-9:
                    pose[fb] = dict(rotation=want)
        lad = ladder_clips(th)
        anims += [(f'aop_{s}_{k}', 0.0, t) for k, t in lad]
        if lad and f'aop_{s}_eoff' in rig.anims:
            off = 1.0 - elbow.show(lim)
            if off > 0:
                anims.append((f'aop_{s}_eoff', 0.0, off))
            c = elbow.cut(lim)
            if c > 0:
                anims.append((f'aop_{s}_cut', 0.0, c))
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


# Звенья (разд. 4): кисть отстаёт на 4 кадра и машет ±12°. Локоть у плиток
# 46–49 и развёртки не гнётся — они остаются ровно такими, как у сборки 230
# (проверка 03.12: на прямой руке ни пикселя разницы). Отставание локтя на
# 2,5 кадра и взмахи ±5° (план разд. 4) здесь сгибали бы локоть около нуля в
# обе стороны: деталь локтя то появлялась бы, то пряталась, а на малых θ её
# жёсткое предплечье расходится с мягким рукавом до 2–4 ед. Изгиб локтя —
# у «Ура» (`paw_cheer_both`, ниже). ⚠ ждёт согласования: нужен ли изгиб и
# плиткам 46–48 — тогда так же, как у «Ура» (только «+», к голове).
ELBOW_LAG, HAND_LAG = 0.0, 4.0 / FPS
LAG_CAP = 8.0                                     # °: отставание звена не больше
HAND_WAVE, ELBOW_WAVE = 12.0, 0.0                 # °: взмахи кисти и локтя
# ⚠ Голова к лапке (план: 2–3°) пока стоит: проверки сверяют кадры клипов
# лапок с покоем, и наклон головы сдвигает впадины капюшона у ушей и у
# верхнего края окна проверки — «щели» и «запас», которых нет (30.11).
HEAD_TILT = 0.0


def _cap(v):
    return max(-LAG_CAP, min(LAG_CAP, v))


def clav_rad(theta_deg):
    return _checks().rhythm(math.radians(theta_deg))


def _limit(elbow_deg, theta_deg):
    import elbow
    return elbow.elbow_limit(elbow_deg, theta_deg)


def arm_channels(th_fn, lag=0.0, waves=True, wave_sign=1.0, links=True):
    """Дорожки одной руки: {звено: f(t)} — `arm1`, `elbow`, `hand` в градусах
    (смещения от покоя в сторону подъёма), `clav` в радианах. θ(t − lag) —
    рука отстаёт на lag с (`paw_up_both`: правая на 2 кадра); links=False —
    локоть и кисть не отстают (развёртка: рука жёсткая, как у проверок).
    Локоть — в пределе по θ (`elbow.elbow_limit`); кисть держит мировой
    угол предплечья с отставанием HAND_LAG."""
    def a1(t):
        return th_fn(t - lag)

    def elbow(t):           # мировой угол предплечья отстаёт от плеча: θ(t − L) − θ(t), и взмахи
        if not links or (ELBOW_LAG == 0 and ELBOW_WAVE == 0):
            return 0.0
        w = ELBOW_WAVE * wave(t - lag - 0.03) * wave_sign if waves else 0.0
        return _limit(_cap(a1(t - ELBOW_LAG) - a1(t)) + w, a1(t))

    def fore(t):
        return a1(t) + elbow(t)

    def hand(t):
        w = HAND_WAVE * wave(t - lag) * wave_sign if waves else 0.0
        return (_cap(fore(t - HAND_LAG) - fore(t)) if links else 0.0) + w

    def clav(t):
        return clav_rad(a1(t))
    return {'arm1': a1, 'elbow': elbow, 'hand': hand, 'clav': clav}


# «Ура» обеими лапками (`paw_cheer_both`, замечание заказчика 02.12: в ванне
# руки «как палки» — нужен изгиб в локтях и плавность): как ребёнок в ванне —
# обе руки вверх, локти согнуты, предплечья почти стоят, лапы сбоку головы
# на уровне глаз, лицо не закрывают (≥ 40 ед. от центров глаз).
#
# Локоть сгибается только «к голове» (≥ 0): отстаёт доля сгиба, а не
# мировой угол предплечья. (Черновик 03.12: предплечье держало мировой угол
# с отставанием, на быстром подъёме локоть уходил в −10° и стоял там три
# кадра — руки проходили «палкой», лапу дёргало; замечание проверки 03.12.)
CHEER_DUR = 180                                  # 3,0 с
CH_RISE = (0.05, 0.80)                           # с: подъём плеча
CH_TOP, CH_DIP, CH_HOLD = 92.0, 82.0, 85.0       # °: плечо — перелёт, оседание, держит
CH_ELB, CH_OVS = 62.0, 4.5                       # °: локоть держит, его перелёт
CH_ELB_WAVE, CH_HAND_WAVE = 6.0, 10.0            # °: два мягких взмаха, пока держит
CH_ELB_LAG, CH_HAND_LAG = 2.5 / FPS, 4.0 / FPS   # отставание доли сгиба и лапы
CH_HAND_SOFT = 10.0                              # °: отставание лапы — мягко до ±10° (tanh)
CH_WAVE_T0, CH_WAVE_T1 = 1.12, 2.08              # два взмаха за секунду
# Доля сгиба по углу плеча (отстающему на CH_ELB_LAG): на подъёме — с
# первых градусов (CH_FOLD_UP: полусумма smoothstep и ease-out с мягким
# началом): с 16° подъёма локоть ≥ 11°, к 30° — ≈ 36°, быстрее 5,5°/кадр не
# гнётся, скорость лапы растёт и падает без скачков; на опускании — smoothstep от CH_FOLD_DOWN[1]° до
# CH_FOLD_DOWN[0]°: рука распрямляется, пока опускается (не быстрее
# 6,6°/кадр), и почти прямая (< 2,5°) уже к ≈ 26° (у позы лестницы P30
# деталь и рукав совпадают до 0,2 ед. — смена слоёв не видна; ниже рука —
# рукав 230).
CH_FOLD_UP = (3.0, 45.0)
CH_FOLD_DOWN = (28.0, 88.0)
CH_FOLD_SWITCH = 1.5                             # с: на удержании обе доли = 1
CH_LOWER = (2.12, 2.95)                          # опускание плеча
CH_RISE_EASE = '0.42 0 0.58 1'                   # подъём: мягкие разгон и замедление
CH_LOWER_EASE = '0.4 0 0.3 1'                    # мягкое начало, долгое замедление к покою


def cheer_theta(t):
    """Плечо «Ура»: подъём с мягкими разгоном и замедлением (CH_RISE),
    перелёт 92° → 82° → 85° и держит; мягкое опускание CH_LOWER."""
    t0, t1 = CH_RISE
    if t <= t0:
        return 0.0
    if t < t1:
        return CH_TOP * _bez(CH_RISE_EASE, (t - t0) / (t1 - t0))
    if t < t1 + 0.16:
        return CH_TOP + (CH_DIP - CH_TOP) * _bez(SOFT, (t - t1) / 0.16)
    if t < t1 + 0.32:
        return CH_DIP + (CH_HOLD - CH_DIP) * _bez(SOFT, (t - t1 - 0.16) / 0.16)
    if t < CH_LOWER[0]:
        return CH_HOLD
    if t < CH_LOWER[1]:
        return CH_HOLD * (1 - _bez(CH_LOWER_EASE, (t - CH_LOWER[0]) / (CH_LOWER[1] - CH_LOWER[0])))
    return 0.0


def cheer_fold(theta_deg, t):
    """Доля сгиба локтя к голове по углу плеча: на подъёме — CH_FOLD_UP
    (полусумма smoothstep и ease-out, у которого первые 20 % пути — мягкий
    разгон: сгиб начинается сразу, без «палки», но без рывка), на
    опускании — smoothstep CH_FOLD_DOWN."""
    if t < CH_FOLD_SWITCH:
        a, b = CH_FOLD_UP
        u = min(1.0, max(0.0, (theta_deg - a) / (b - a)))
        return 0.5 * _smooth(u) + 0.5 * (1 - (1 - u) ** 2) * min(1.0, u / 0.2)
    a, b = CH_FOLD_DOWN
    return _smooth((theta_deg - a) / (b - a))


def cheer_wave(t):
    """Два мягких взмаха (±1) за CH_WAVE_T0…CH_WAVE_T1, вход и выход по 0,2 с."""
    if t <= CH_WAVE_T0 or t >= CH_WAVE_T1:
        return 0.0
    u = (t - CH_WAVE_T0) / (CH_WAVE_T1 - CH_WAVE_T0)
    env = _smooth(min(u, 1 - u) / 0.2)
    return math.sin(2 * math.pi * 2 * u) * env


def cheer_overshoot(t):
    """Перелёт локтя, когда плечо встало: +CH_OVS → −0,35·CH_OVS → 0."""
    pts = ((0.62, 0.0), (0.80, 1.0), (0.96, -0.35), (1.12, 0.0))
    for (t0, v0), (t1, v1) in zip(pts, pts[1:]):
        if t0 <= t < t1:
            return CH_OVS * (v0 + (v1 - v0) * _bez(SOFT, (t - t0) / (t1 - t0)))
    return 0.0


def cheer_channels(lag=0.0, wave_sign=1.0):
    """Дорожки одной руки «Ура» (как `arm_channels`): сгиб локтя —
    CH_ELB·`cheer_fold`(θ(t − CH_ELB_LAG)) + перелёт + два взмаха (≥ 0, в
    пределе `elbow.elbow_limit`); лапа держит мировой угол предплечья с
    отставанием CH_HAND_LAG (мягко, tanh до ±CH_HAND_SOFT) и машет вслед за
    локтем."""
    def a1(t):
        return cheer_theta(t - lag)

    def elbow(t):
        tt = t - lag
        th_l = cheer_theta(tt - CH_ELB_LAG)
        v = CH_ELB * cheer_fold(th_l, tt) + cheer_overshoot(tt) + CH_ELB_WAVE * cheer_wave(tt) * wave_sign
        return _limit(max(0.0, v), a1(t))

    def fore(t):            # мировой угол предплечья от покоя
        return a1(t) + elbow(t)

    def hand(t):
        tt = t - lag
        d = fore(t - CH_HAND_LAG) - fore(t)
        return CH_HAND_SOFT * math.tanh(d / CH_HAND_SOFT) + \
            CH_HAND_WAVE * cheer_wave(tt - 4.0 / FPS) * wave_sign

    def clav(t):
        return clav_rad(a1(t))
    return {'arm1': a1, 'elbow': elbow, 'hand': hand, 'clav': clav}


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
        # «Ура» (замечание 02.12): правая отстаёт на 2 кадра, взмахи в противофазе
        'paw_cheer_both': (CHEER_DUR, {'l': cheer_channels(),
                                       'r': cheer_channels(lag=2.0 / FPS, wave_sign=-1.0)}, None),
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
    import elbow
    import rebuild_rig as rr
    dur, arms, head = paw_specs()[name]
    frames = list(range(step, dur - 2, step))
    out = []

    def add(bone, pts, prop=ROT):
        out.append((sc.id(bone), prop, _emo_frames(sc.rest(bone, 'rotation'), dur, pts)))
    for s, ch in arms.items():
        sg = SGN[s]
        rad = {k: [(f, sg * math.radians(ch[k](f / FPS))) for f in frames] for k in ('arm1', 'elbow', 'hand')}
        add(f'e_arm_{s}1', rad['arm1'])
        add(f'e_arm_{s}2', [])                    # прежний «локоть» — в покое (эмоции под клипом его не гнут)
        # локоть (`elbow.py`): поворот вокруг C, кости веера — k/6 сгиба; где
        # локоть не гнётся (плитки 46–49, развёртка) — только покой в начале и
        # в конце (гаснущий клип «Ура» под ними выпрямляет локоть)
        bend = rad['elbow'] if any(abs(v) > 1e-12 for _, v in rad['elbow']) else []
        add(f'e_arm_{s}3', bend)
        for k in range(1, elbow.FAN_N):
            add(f'e_fan_{s}{k}', [(f, v * k / elbow.FAN_N) for f, v in bend])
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
            # край среза рукава у локтя — на месте покоя (за манжетой) в каждом
            # клипе лестницы: приложение не сбрасывает значения между кадрами,
            # и `aop_<s>_cut` с силой q смешивает от покоя, а не от прошлого кадра
            import elbow
            cut = sc.by_name.get(elbow.cut_name(s))
            if cut is not None:
                vs = [v for v in cut.find('PointsPath') if v.tag == 'StraightVertex']
                for i in elbow.CUT_FAR:
                    ko = ET.SubElement(an, 'KeyedObject', {'objectId': vs[i].get('id')})
                    for prop, v in ((VX, vs[i].get('x', '0')), (VY, vs[i].get('y', '0'))):
                        kp = ET.SubElement(ko, 'KeyedProperty', {'propertyKey': str(prop)})
                        ET.SubElement(kp, 'KeyFrameDouble', {'value': v, 'frame': '0',
                                                             'interpolationType': 'hold'})
            stats[f'aop_{s}_{k}'] = n
        import elbow
        # срез рукава у локтя: дальний край фигуры `elbow_cut_<s>` — к локтю
        # (вершины пути в мире: фигура в начале артборда, мир узла — единица)
        cut = sc.by_name.get(elbow.cut_name(s))
        if cut is not None:
            vs = [v for v in cut.find('PointsPath') if v.tag == 'StraightVertex']
            pts = elbow.cut_polygon(s, elbow.B + elbow.CUT_IN)
            an = _anim(sc, f'aop_{s}_cut', 1)
            for i in elbow.CUT_FAR:
                ko = ET.SubElement(an, 'KeyedObject', {'objectId': vs[i].get('id')})
                for prop, v in ((VX, pts[i][0]), (VY, pts[i][1])):
                    kp = ET.SubElement(ko, 'KeyedProperty', {'propertyKey': str(prop)})
                    ET.SubElement(kp, 'KeyFrameDouble', {'value': vertex_value(v), 'frame': '0',
                                                         'interpolationType': 'hold'})
            stats[f'aop_{s}_cut'] = len(elbow.CUT_FAR)
        for name, values in ((f'aop_{s}_flap', {f'hood_flap_{s}_img': 1.0, f'hood_low_{s}_img': 0.0}),
                             (f'aop_{s}_low', {f'hood_flap_{s}_img': 0.0, f'hood_low_{s}_img': 1.0}),
                             (f'aop_{s}_tail', {f'shirt_fill_{s}_img': 0.0, f'sleeve_tail_{s}_img': 1.0}),
                             (f'aop_{s}_fill', {f'shirt_fill_{s}_img': 1.0, f'sleeve_tail_{s}_img': 0.0}),
                             # локоть: без сгиба детали нет (сила 1 − `elbow.show`)
                             (f'aop_{s}_eoff', {f'elbow_{s}_img': 0.0, f'elbow_flat_{s}_img': 0.0})):
            if not all(n in sc.by_name for n in values):
                continue
            # заплатка меха лапы под манжетой (`paws_rig.paw_plug_install`,
            # проверка «Ура» 05.12) — вместе с углом кофты: 3,5–4,5°, до того
            # как угол лапы выходит из-под манжеты; в покое её нет
            plug = f'paw_plug_{s}_img'
            if name in (f'aop_{s}_tail', f'aop_{s}_fill') and plug in sc.by_name:
                values = {**values, plug: 1.0 if name.endswith('_fill') else 0.0}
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
FIXTURE_THETAS = [-5, -3.38, 0, 2.86, 3.4, 3.5, 3.75, 4, 4.25, 4.5, 4.58, 4.6, 5, 6, 7, 8, 9, 10, 11.5, 13, 14,
                  14.9, 15, 20, 26, 29.9, 30, 42, 55, 67, 80, 90, 100, 104, 105, 110, 115]


# сгибы локтя (°) для таблицы: деталь и срез рукава по |сгибу|
FIXTURE_BENDS = [-90, -4, -2, -0.5, -0.1, 0, 0.1, 0.2, 0.3, 0.6, 1.0, 1.2, 1.75, 2.5, 3, 10, 62, 80]


def fixture():
    import elbow
    C = _checks()
    cases = []
    for th in FIXTURE_THETAS:
        r = math.radians(th)
        cases.append(dict(theta=th, ladder=[[k, round(t, 9)] for k, t in ladder_clips(th)],
                          fill=round(fill_law(th), 9), flap_up=flap_up(th),
                          side_base=round(side_base(r), 9) if th >= arm_keys.DEAD else None,
                          rhythm=round(C.rhythm(r), 9),
                          # локоть: предел сгиба при сгибе ±90° (к голове / вниз)
                          elbow_gate=round(elbow.gate(th), 9),
                          elbow_limit=[round(elbow.elbow_limit(90.0, th), 9), round(elbow.elbow_limit(-90.0, th), 9)]))
    bends = []
    for b in FIXTURE_BENDS:
        bends.append(dict(bend=b, show=round(elbow.show(b), 9), cut=round(elbow.cut(b), 9)))
    return dict(
        note='Лестница лапок (`tool/paws/arm_clips.py --fixture`): приложение '
             '(`lib/bear/bear_arms.dart`) сверяет с ней свои законы.',
        dead_deg=arm_keys.DEAD, poses=list(arm_keys.POSES), flap_switch_deg=C.FLAP_SWITCH,
        fill_deg=[C.FILL_ON, C.FILL_FULL], side_cap=C.SIDE_CAP, side_back_deg=math.degrees(C.SIDE_BACK),
        rhythm=[R.RHYTHM[0], math.degrees(R.RHYTHM[1]), R.RHYTHM[2]],
        elbow_gate_deg=list(elbow.GATE), elbow_limit_deg=list(elbow.LIMIT),
        elbow_show_deg=list(elbow.SHOW), elbow_cut_deg=list(elbow.CUT),
        elbow_fan=elbow.FAN_N, elbow_bends=bends,
        cases=cases)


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
