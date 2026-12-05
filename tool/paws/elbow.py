"""Локоть мальчика — мягкий сгиб рукава (замечание заказчика 02.12 о ванне:
«руки он поднимает как будто не руки, а палки, плавности нет и изгиба в
локтях тоже нет. А они должны быть!»; образец — «ура» ребёнка в ванне:
локти согнуты, предплечья почти стоят, лапы у головы на уровне глаз).

Почему не веса рукава и не вырезная кукла. Поднятая рука — короткая широкая
труба (≈110 ед. в ширину, от плеча до манжеты ≈140). Плавный переход весов
вдоль оси на сгибе 45–90° растягивает наружную сторону в 2–2,6 раза и
заворачивает треугольники с внутренней (замер 02.12 на сборке 230); у рукава
вдобавок доли туловища и бока (подмышка) — они отстают от предплечья, и у
манжеты открывается щель. Вырезная кукла (предплечье поверх круглой
«шапки», черновик 02.12) давала поперёк всего предплечья прямой шов: вязка
по разные стороны шла под углом сгиба, у внутреннего края — светлая плашка
конца детали (проверка 03.12).

Как устроено (сборка 03.12, после проверки: на прямой руке деталь не
должна менять ни пикселя, а швов и полос быть не должно; система руки покоя
`geometry.json`: «вдоль» — от плеча к манжете, «поперёк +» — сторона
подмышки, при поднятой руке она снизу и снаружи сгиба; локоть сгибается к
голове, к «поперёк −»):

- **Прямая рука — это рукав 230, без детали.** Деталь видна, а рукав за ней
  срезан, только пока локоть согнут (`show`, `cut` по сгибу, а не по θ).
  Клипы и приложение, где локоть не гнут (покой, петли, плитки 46–49,
  развёртка), рисуют ровно то, что рисовала сборка 230. (Черновик 03.12
  показывал деталь по θ поверх стянутого рукава: полупрозрачная вязка
  ложилась в два слоя, у края — светлые полосы с прямыми краями, у
  подмышки — щели; замечания проверки 03.12.)
- **Деталь локтя** `elbow_<s>_img` и её накладка полосы `elbow_flat_<s>_img`
  — копии треугольников рукава (перед — за линией `B` ед. вдоль, ластовица —
  за `B_GUSSET`: на малых θ она уезжает к манжете до 13 ед.) и накладки,
  та же картинка и uv; лежат над рукавом и накладкой.
- **Срез вместо стягивания.** Рукав и его накладку обрезает фигура
  `elbow_cut_<s>` (ClippingShape, жёстко на `arm_<s>1`): огромный
  многоугольник, дальний край которого в покое — за манжетой (`CUT_REST`,
  ничего не режет), а клип `aop_<s>_cut` с силой `cut(сгиб)` ставит его на
  `B + CUT_IN`: дальше рукав не рисуется, там только деталь. Полоса
  `B…B + CUT_IN` — внахлёст: там деталь не сгибается и лежит на весах рукава.
  Стягивания рукава ключами больше нет — ключи лестницы у рукава те же, что
  у 230, файл меньше.
- **Веса детали.** Где f = 0 (до `B + MARGIN` и вся несгибаемая часть) — веса
  самого рукава в этой точке (с долями туловища и бока): деталь лежит на
  рукаве точь-в-точь при любом θ, полоса внахлёст не видна. Где f > 0 —
  только две соседние кости веера по f: предплечье с манжетой жёсткое, щели
  у лапы нет. (Плавное угасание долей туловища к f = 0,4 тянуло вязку на
  локте до 3,1–3,2× против 2,7–2,9× и не уменьшало расхождения детали с
  рукавом в миг появления — его даёт жёсткая манжета; замер 03.12.)
- **Веер.** Каждая точка детали поворачивается вокруг центра локтя C
  (начало `arm_<s>3`, кости не двигаются) на долю f сгиба: f = 0 — плечо
  (`arm_<s>1`), f = 1 — предплечье (`arm_<s>3`, вместе с манжетой и лапой).
  Между ними — промежуточные кости веера `fan_<s>1…5` (дочери `arm_<s>2`
  в той же точке C, поворот k/6 сгиба): точка берёт две соседние, поэтому
  вязка поворачивается плавно, без шва, а радиус почти не проседает (≤ 0,3
  ед. на 62°). Снаружи сгиба f меняется по углу вокруг C (`PSI1O…PSI0O`)
  ровно — от края несгибаемой полосы до жёсткой манжеты: наружный локоть
  круглый, вязка обходит его, растягиваясь по дуге не больше ≈2,9× на 70°
  сгиба (`checks.check_stretch`, кадры сгиба).
- **Вытачка изнутри.** С внутренней стороны сгиба ткани слишком много для
  сжатия: от C к внутреннему краю (луч C → T_u) деталь разрезана. Сторона
  предплечья у разреза поворачивается на `FF` сгиба, сторона плеча — на
  `FU` (дальше к плечу — плавно до 0, к манжете — до 1); у самого C (`RS`)
  разницы нет. Предплечье ложится на плечо короткой складкой от
  внутреннего края, вязка у складки сжимается в неё (так ложится ткань), шва
  поперёк руки нет. Под разрезом — «подкладка» `FLAP`° со стороны
  предплечья, которая ходит со стороной плеча: при отставании предплечья
  вниз разрез не раскрывается.
- **Жёстко с лапой.** Лапа нарисована и под рукавом (до 100 ед. вдоль у
  внутреннего края, до 112 — у наружного): за наклонной линией `A1I…A1O`
  деталь целиком на предплечье, лапа из-под неё не выглядывает.
- **Порядок треугольников** (сверху — последние): подкладка, ластовица,
  перед по возрастанию f — сторона предплечья всегда сверху.
- **Рукав не сгибается с локтем** (`free_sleeve`): его доля `arm_<s>3`
  переведена на свою кость `b_arm_<s>3s` (сестра `e_arm_<s>3`, в покое и в
  петлях ходит так же, как раньше).

⚠ ждёт согласования: вид локтя (круглый наружный локоть, складка изнутри)
и жест «Ура» показать заказчику в приложении (плитка «Ура (лапки с
локтями)»).
"""
import json
import math
import os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
META = 'paws_elbow.json'
SIDES = ('l', 'r')
NAME = {'l': 'left', 'r': 'right'}

# Центр C — начало `arm_<s>3` (мир: (316, 626) и (708, 626)) в системе руки
# покоя (вдоль, поперёк); T_u, T_l — основания перпендикуляров из C на
# верхний и нижний контуры поднятой руки (замер 02.12 на сборке 230; T_u
# задаёт направление разреза-вытачки). `check_pivot` сверяет C с костями.
ELBOW = {
    'l': dict(c=(88.504, 3.887), foot_l=(90.26, 59.2), foot_u=(67.0, -52.49)),
    'r': dict(c=(88.855, 5.084), foot_l=(84.17, 57.03), foot_u=(66.42, -54.21)),
}
B = 50.0                 # ед. вдоль: начало детали (перед рукава и накладка)
# ластовица — с B_GUSSET: на малых θ её точки лежат дальше своей развёртки
# до 13 ед. к манжете (замер 03.12 на сборке 230, θ 10–42°), и срез на
# B + CUT_IN иначе отрезал бы ластовицу, которой нет в детали
B_GUSSET = 36.0
MARGIN = 10.0            # ед.: до B + MARGIN деталь не сгибается (f = 0)
# срез рукава (`elbow_cut_<s>`): край — на B + CUT_IN ед. вдоль (внутри
# несгибаемой полосы детали; перед рукава на малых θ отходит от жёсткой
# руки до 1,7 ед.), в покое — на CUT_REST (за манжетой и ластовицей, ничего
# не режет); остальной многоугольник — до CUT_BACK вдоль и ±CUT_SPAN поперёк
CUT_IN, CUT_REST, CUT_BACK, CUT_SPAN = 3.0, 230.0, -450.0, 450.0
F_ON = 8.0               # ед.: за краем веса веер включается плавно (f = 0 на краю)
FAN_N = 6                # уровней веера: 0 — `arm_<s>1`, 1…5 — `fan_<s>k`, 6 — `arm_<s>3`
# веер снаружи: f = 1 при угле от оси предплечья ≤ PSI1O°, 0 — с PSI0O°,
# между — полусумма прямой и smoothstep (`_ramp`). На наружном контуре это
# x ≈ 108 ед. (там манжета уже жёсткая с лапой, `A1O + AW`) и x ≈ 60 (край
# несгибаемой полосы): 62° сгиба добавляют дугу ≈ 63 ед. на ≈ 50 ед. контура —
# вязка тянется по дуге ровно, до ≈ 2,4×. (Черновик: 20° / 115° и smoothstep —
# у манжеты доля прыгала с 0,35 до 1 за 10 ед., вязка там тянулась в 4–6 раз,
# замер 03.12.)
PSI1O, PSI0O = 68.0, 120.0
# вытачка изнутри: сторона плеча гаснет к PSI0I° (от оси предплечья), сторона
# предплечья растёт до 1 за WF° от разреза; у разреза f = FU (плечо) и FF
# (предплечье), у C (до RS ед., дальше за RW) — обе FMID
PSI0I, WF = -150.0, 30.0
FU, FF, FMID = 0.3, 0.75, 0.5
RS, RW = 22.0, 20.0
FLAP = 8.0               # °: подкладка под разрезом со стороны предплечья
# жёстко с предплечьем: от A1I ед. вдоль у внутреннего края до A1O у
# наружного, плавно за AW ед. (лапа под рукавом — до 100 / 112 ед.)
A1I, A1O, AW = 88.0, 98.0, 12.0
# у самого C веер по углу вырожден — там f по «вдоль» (±NW ед.), к R1 ед. —
# по углу
NW, R0, R1 = 14.0, 6.0, 22.0
# Сгиб локтя в клипах и в приложении — только при подъёме выше GATE[0]°
# (полностью — с GATE[1]°): у самого покоя рука прямая, как у 230.
GATE = (9.0, 14.0)
# Предел сгиба по θ (`elbow_limit`): к голове — до 80°, вниз (отставание) —
# до 4°, оба умножаются на `gate(θ)`. «Ура» вниз локоть не гнёт: отстаёт
# доля сгиба, а не мировой угол предплечья (замечание проверки 03.12).
LIMIT = (-4.0, 80.0)
# Деталь видна с |сгиба| SHOW[0]° (целиком — с SHOW[1]°), срез рукава
# доходит до места с CUT[0]° до CUT[1]° — только когда деталь уже видна
# целиком (иначе сквозь полупрозрачную деталь просвечивала бы кофта).
# Пока сгиба нет — ни детали, ни среза: рукав как у 230.
SHOW = (0.2, 1.0)
CUT = (1.0, 2.5)

_GEOM = None


def geom():
    global _GEOM
    if _GEOM is None:
        with open(os.path.join(HERE, 'geometry.json'), encoding='utf-8') as fh:
            _GEOM = json.load(fh)['boy']
    return _GEOM


def frame(s):
    g = geom()
    return (np.array(g['axis'][s], float), np.array(g['arm_dir'][s], float),
            np.array(g['arm_normal'][s], float))


def to_alac(s, P):
    A, u, n = frame(s)
    P = np.asarray(P, float) - A
    return np.stack([P @ u, P @ n], -1)


def from_alac(s, Q):
    A, u, n = frame(s)
    Q = np.asarray(Q, float)
    return A + Q[..., :1] * u + Q[..., 1:2] * n


def center(s):
    return np.array(ELBOW[s]['c'], float)


def center_world(s):
    return tuple(float(v) for v in from_alac(s, center(s)))


def slit_dir(s):
    """Единичное направление разреза-вытачки (C → T_u) в системе руки."""
    d = np.array(ELBOW[s]['foot_u'], float) - center(s)
    return d / np.hypot(*d)


def slit_side(s, Q):
    """> 0 — сторона предплечья от линии разреза, < 0 — сторона плеча."""
    du = slit_dir(s)
    d = np.asarray(Q, float) - center(s)
    return du[0] * d[..., 1] - du[1] * d[..., 0]


def _sm(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _ramp(a, b, x):
    """Полусумма прямой и smoothstep: у концов без излома (наклон вдвое
    меньше), в середине круче прямой лишь в 1,25 раза."""
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return 0.5 * t + 0.5 * t * t * (3 - 2 * t)


def fan(s, Q, side):
    """Доля сгиба f для точек Q (N×2, система руки покоя); side — 1 сторона
    предплечья от разреза, 0 — сторона плеча, 2 — подкладка под разрезом
    (ходит со стороной плеча у разреза)."""
    Q = np.asarray(Q, float).reshape(-1, 2)
    side = np.broadcast_to(np.asarray(side), (len(Q),))
    c = center(s)
    du = slit_dir(s)
    psis = math.degrees(math.atan2(du[1], du[0]))
    d = Q - c
    r = np.hypot(d[:, 0], d[:, 1])
    psi = np.degrees(np.arctan2(d[:, 1], d[:, 0]))      # 0 — к манжете, + — к «поперёк +»
    fo = 1 - _ramp(PSI1O, PSI0O, psi)                    # наружу: веер по углу
    ramp = _sm(RS, RS + RW, r)
    f0f = FMID + (FF - FMID) * ramp
    f0u = FMID + (FU - FMID) * ramp
    ffore = f0f + (1 - f0f) * _sm(0.0, WF, psi - psis)
    fup = f0u * (1 - _sm(0.0, psis - PSI0I, psis - psi))
    fin = np.where(side == 1, ffore, np.where(side == 2, f0u, fup))
    fp = np.where((psi >= 0) & (side != 2), fo, fin)
    k = np.clip((d[:, 1] + 55.0) / 110.0, 0.0, 1.0)      # от внутреннего края к наружному
    a1 = A1I + (A1O - A1I) * k
    fal = _sm(a1, a1 + AW, Q[:, 0])
    fp = np.where(side == 2, fp, np.maximum(fp, fal))
    fn = np.maximum(_sm(c[0] - NW, c[0] + NW, Q[:, 0]), fal)
    w = _sm(R0, R1, r)
    f = fn + (fp - fn) * w
    f = np.where(side == 2, fp, f)
    return np.clip(f * _sm(B + MARGIN, B + MARGIN + F_ON, Q[:, 0]), 0.0, 1.0)


def fan_bone(s, k):
    """Кость уровня веера k (0…FAN_N), имя цепочки `rebuild_rig.CHAIN`."""
    if k <= 0:
        return f'arm_{s}1'
    if k >= FAN_N:
        return f'arm_{s}3'
    return f'fan_{s}{k}'


def fan_weights(s, f):
    """f → {кость: доля} (две соседние кости веера)."""
    x = float(f) * FAN_N
    k = min(FAN_N - 1, int(math.floor(x)))
    t = x - k
    out = {}
    for kk, w in ((k, 1 - t), (k + 1, t)):
        if w > 1e-6:
            b = fan_bone(s, kk)
            out[b] = out.get(b, 0.0) + w
    return out


def chain_extra(chain):
    """Кости веера в конце цепочки (id прежних костей не меняются): дочери
    `arm_<s>2` с началом в C (конец родителя), направление — как у
    `arm_<s>3`, поворот покоя тот же."""
    ends = {name: end for name, _, _, end in chain}
    out = list(chain)
    for s in SIDES:
        for k in range(1, FAN_N):
            out.append((f'fan_{s}{k}', f'arm_{s}2', None, ends[f'arm_{s}3']))
    return out


def check_pivot(chain):
    """Центр локтя — начало `arm_<s>3` в цепочке костей: кости не
    двигаются, сверяется только, что `ELBOW` с ними совпадает."""
    ends = {name: end for name, _, _, end in chain}
    for name, _, start, _ in chain:
        for s in SIDES:
            if name == f'arm_{s}3':
                p = start if start is not None else ends[f'arm_{s}2']     # начало — конец родителя
                d = math.hypot(p[0] - center_world(s)[0], p[1] - center_world(s)[1])
                assert d < 0.05, f'центр локтя {s} не в начале arm_{s}3: {p} против {center_world(s)}'
    return chain


def cut_polygon(s, far=CUT_REST):
    """Многоугольник среза рукава в мире покоя: [дальний «поперёк −»,
    дальний «поперёк +», ближний «поперёк +», ближний «поперёк −»]; far —
    где дальний край (ед. вдоль). Первые две вершины двигает клип
    `aop_<s>_cut`."""
    pts = [(far, -CUT_SPAN), (far, CUT_SPAN), (CUT_BACK, CUT_SPAN), (CUT_BACK, -CUT_SPAN)]
    return [tuple(float(v) for v in from_alac(s, np.array(p, float))) for p in pts]


CUT_FAR = (0, 1)          # номера вершин дальнего края в `cut_polygon`


def cut_name(s):
    return f'elbow_cut_{s}'


def fore_mask(s, Q):
    """Точки, которые при сгибе едут с предплечьем (для проверок)."""
    return np.asarray(Q, float).reshape(-1, 2)[:, 0] >= center(s)[0]


SLEEVE_LAYERS = ('sleeve_{nm}_img', 'sleeve_flat_{s}_img', 'sleeve_tail_{s}_img')


def _rml(project):
    import xml.etree.ElementTree as ET
    path = os.path.join(project, 'scene.rml')
    tree = ET.parse(path)
    root = tree.getroot()
    ab = root.find('Artboard')
    by = {}
    for e in ab.iter():
        if e.get('name'):
            by.setdefault(e.get('name'), e)
    return path, tree, root, ab, by


def free_sleeve(project):
    """Своя кость рукава вместо `b_arm_<s>3` (после `rebuild_rig.main`, до
    клипов лапок): `b_arm_<s>3s` — дочь `b_arm_<s>2`, сестра `e_arm_<s>3`
    (длина 0, поэтому начало то же — центр локтя C), поворот покоя — сумма
    покоя `e_arm_<s>3` и `b_arm_<s>3`, длина — как у `b_arm_<s>3`; ключи
    `b_arm_<s>3` в клипах (петли покоя) копируются со сдвигом на покой
    `e_arm_<s>3`. В сухожилиях рукава, накладки и «хвоста» кость меняется на
    новую — мир в позе привязки тот же, обратная матрица прежняя. Сборка
    падает, если `e_arm_<s>3` или кость веера ключует какой-то клип, кроме
    клипов лапок (тогда рукав перестал бы за ним ходить). → сводка."""
    import copy
    import xml.etree.ElementTree as ET
    path, tree, root, ab, by = _rml(project)
    used = {e.get('id') for e in root.iter() if e.get('id')}
    paw_clips = ('paw_up_', 'paw_cheer', 'arm_sweep_test', 'aop_')
    stats = {}
    nid = 990001
    for s in SIDES:
        e3, b3, b2 = by[f'e_arm_{s}3'], by[f'b_arm_{s}3'], by[f'b_arm_{s}2']
        assert e3 in list(b2) and b3 in list(e3) and float(e3.get('length', 0)) == 0, 'цепочка локтя не та'
        guarded = {e3.get('id')} | {by[f'e_fan_{s}{k}'].get('id') for k in range(1, FAN_N)}
        while f'9:{nid}' in used:
            nid += 1
        new_id = f'9:{nid}'
        used.add(new_id)
        e_rest = float(e3.get('rotation', 0))
        rot = e_rest + float(b3.get('rotation', 0))
        nb = ET.Element('Bone', {'rotation': f'{rot:.8g}', 'length': b3.get('length', '0'),
                                 'name': f'b_arm_{s}3s', 'id': new_id})
        b2.append(nb)
        keyed = []
        for an in ab.findall('LinearAnimation'):
            for ko in list(an):
                if ko.tag != 'KeyedObject':
                    continue
                if ko.get('objectId') in guarded:
                    assert an.get('name', '').startswith(paw_clips), \
                        f'{an.get("name")} ключует локоть {s} — рукав и веер за ним не пойдут'
                if ko.get('objectId') != b3.get('id'):
                    continue
                cp = copy.deepcopy(ko)
                cp.set('objectId', new_id)
                for kp in cp.findall('KeyedProperty'):
                    if kp.get('propertyKey') == '15':              # поворот — от родителя b_arm_<s>2
                        for kf in kp:
                            if kf.get('value') is not None:
                                kf.set('value', f'{float(kf.get("value")) + e_rest:.8g}')
                an.insert(list(an).index(ko) + 1, cp)
                keyed.append(an.get('name'))
        moved = {}
        for tmpl in SLEEVE_LAYERS:
            name = tmpl.format(nm=NAME[s], s=s)
            if name not in by:
                continue
            n = 0
            for td in by[name].iter('Tendon'):
                if td.get('boneId') == b3.get('id'):
                    td.set('boneId', new_id)
                    td.set('name', f'arm_{s}3s')
                    n += 1
            moved[name] = n
        stats[s] = dict(bone=new_id, rotation=round(rot, 6), keyed=keyed, tendons=moved)
    ET.indent(tree, space='    ')
    tree.write(path, encoding='unicode')
    return stats


def _unpack(v, i):
    v, i = int(v), int(i)
    return [((i >> (8 * k)) & 255, ((v >> (8 * k)) & 255) / 255.0) for k in range(4) if (v >> (8 * k)) & 255]


def _pack(w, order):
    items = sorted(w.items(), key=lambda kv: -kv[1])[:4]
    tot = sum(v for _, v in items)
    items = [(b, v / tot) for b, v in items]
    vals = [int(round(v * 255)) for _, v in items]
    vals[0] += 255 - sum(vals)
    pv = pi = 0
    for k, (v, (b, _)) in enumerate(zip(vals, items)):
        pv |= v << (8 * k)
        pi |= (order.index(b) + 1) << (8 * k)
    return pv, pi


def set_weights(project):
    """Веса детали локтя (после `free_sleeve`, до клипов лапок): где f = 0 —
    веса рукава / накладки в той же точке (по слагаемым вершины, с долями
    туловища и бока), где f > 0 — две соседние кости веера по f (`fan`).
    Сухожилия: те, что поставила сборка (`paws_rig.weights_for` — все кости
    веера), плюс недостающие кости рукава копией его сухожилий. → сводка."""
    import copy
    meta = load_meta(project)
    path, tree, root, ab, by = _rml(project)
    bone_of = {}
    for e in ab.iter():
        if e.tag in ('Bone', 'RootBone') and e.get('name', '').startswith('b_'):
            bone_of[e.get('name')[2:]] = e.get('id')
    stats = {}
    for name, d in meta['derived'].items():
        s = d['side']
        src = by[d['src']]
        sskin = src.find('Mesh').find('Skin')
        sids = [t.get('boneId') for t in sskin.findall('Tendon')]
        sverts = [v for v in src.find('Mesh') if v.tag in ('MeshVertex', 'ContourMeshVertex')]
        sw = []
        for v in sverts:
            wt = v.find('Weight')
            sw.append({sids[j - 1]: w for j, w in _unpack(wt.get('values'), wt.get('indices')) if j > 0})
        el = by[name]
        skin = el.find('Mesh').find('Skin')
        order = [t.get('boneId') for t in skin.findall('Tendon')]
        need = set()
        ws = []
        exact = 0
        for terms, f in zip(d['terms'], d['f']):
            if f <= 1e-6:
                w = {}                                     # веса рукава как есть
                for i, a in terms:
                    for b, v in sw[i].items():
                        w[b] = w.get(b, 0.0) + a * v
                exact += 1
            else:
                w = {bone_of[b]: v for b, v in fan_weights(s, f).items()}
            w = {b: v for b, v in w.items() if v > 1e-4}
            need |= set(w)
            ws.append(w)
        for bid in sorted(need - set(order), key=sids.index):
            skin.append(copy.deepcopy(sskin.findall('Tendon')[sids.index(bid)]))
            order.append(bid)
        verts = [v for v in el.find('Mesh') if v.tag in ('MeshVertex', 'ContourMeshVertex')]
        assert len(verts) == len(ws), f'{name}: {len(verts)} вершин, весов {len(ws)}'
        for v, w in zip(verts, ws):
            pv, pi = _pack(w, order)
            wt = v.find('Weight')
            wt.set('values', str(pv))
            wt.set('indices', str(pi))
        stats[name] = dict(vertices=len(ws), tendons=len(order), sleeve_weights=exact,
                           fan=int(sum(1 for f in d['f'] if f > 1e-6)))
    import xml.etree.ElementTree as ET
    ET.indent(tree, space='    ')
    tree.write(path, encoding='unicode')
    return stats


# --- деталь: треугольники за B, разрез-вытачка, подкладка ---------------------------------------
def _clip(poly, f):
    """Сазерленд–Ходжмен: часть многоугольника, где линейная f(p) ≥ 0.
    Вершина — (точка (вдоль, поперёк), барицентрические в исходном треугольнике)."""
    out = []
    n = len(poly)
    for i in range(n):
        p, q = poly[i], poly[(i + 1) % n]
        fp, fq = f(p[0]), f(q[0])
        if fp >= 0:
            out.append(p)
        if (fp >= 0) != (fq >= 0):
            t = fp / (fp - fq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def _area(poly):
    if len(poly) < 3:
        return 0.0
    P = np.array([p[0] for p in poly])
    x, y = P[:, 0], P[:, 1]
    return 0.5 * abs(float(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1))))


def pieces(s, tri_pts, start=B):
    """Части треугольника (3×2, вдоль/поперёк) в детали: [(многоугольник,
    сторона)] — сторона 0 (плечо от разреза), 1 (предплечье), 2 (подкладка:
    клин FLAP° за лучом разреза со стороны предплечья); start — откуда
    деталь (ед. вдоль: B у переда, B_GUSSET у ластовицы)."""
    c = center(s)
    du = slit_dir(s)
    a = math.radians(FLAP)
    dfl = np.array([du[0] * math.cos(a) - du[1] * math.sin(a), du[0] * math.sin(a) + du[1] * math.cos(a)])
    base = [(tri_pts[k], np.eye(3)[k]) for k in range(3)]
    poly = _clip(base, lambda p: p[0] - start)
    out = []
    if len(poly) < 3:
        return out
    side = lambda p: du[0] * (p[1] - c[1]) - du[1] * (p[0] - c[0])          # noqa: E731
    out.append((_clip(poly, lambda p: -side(p)), 0))
    fore = _clip(poly, side)
    out.append((fore, 1))
    # подкладка: клин между лучом разреза и лучом на FLAP° дальше, за RS ед. от C
    flap = _clip(fore, lambda p: dfl[1] * (p[0] - c[0]) - dfl[0] * (p[1] - c[1]))
    flap = _clip(flap, lambda p: (p - c) @ du - RS)
    out.append((flap, 2))
    return [(p, sd) for p, sd in out if len(p) >= 3 and _area(p) > 1e-6]


def piece_mesh(s, Q, uv, local, tri, gusset):
    """Сетка детали из сетки `Q` (точки в системе руки, мир покоя / развёртка
    ластовицы), uv (px), local (x, y картинки), tri, gusset (флаг точки
    ластовицы). → (вершины: [(local, uv, слагаемые [(номер, доля)], сторона)],
    треугольники N×3 в порядке рисования, флаги контура)."""
    QA = to_alac(s, Q)
    verts, key_of, groups = [], {}, {0: [], 1: [], 2: []}

    def vid(src_tri, bary, sd):
        terms = [(int(src_tri[k]), float(bary[k])) for k in range(3) if bary[k] > 1e-9]
        tot = sum(w for _, w in terms)
        terms = [(i, w / tot) for i, w in terms]
        lo = sum(w * local[i] for i, w in terms)
        u_ = sum(w * uv[i] for i, w in terms)
        q = sum(w * QA[i] for i, w in terms)
        key = (round(float(q[0]), 4), round(float(q[1]), 4), round(float(u_[0]), 3), round(float(u_[1]), 3),
               sd if sd == 2 else (sd if abs(float(slit_side(s, q))) < 1e-6 else -1))
        k = key_of.get(key)
        if k is None:
            k = key_of[key] = len(verts)
            verts.append((lo, u_, terms, sd, q))
        return k
    for ti, t in enumerate(tri):
        P = QA[t]
        if _area([(P[k], None) for k in range(3)]) < 1e-9:
            continue                           # вырожденный (ластовица в покое схлопнута — тут её развёртка)
        g = bool(gusset[t].any())
        for poly, sd in pieces(s, P, B_GUSSET if g else B):
            ids = [vid(t, b, sd) for _, b in poly]
            for k in range(1, len(ids) - 1):
                tr = (ids[0], ids[k], ids[k + 1])
                if len(set(tr)) == 3:
                    groups[2 if sd == 2 else (1 if g else 0)].append(tr)
    # f вершин; порядок: подкладка, ластовица, перед по возрастанию f
    Qv = np.array([v[4] for v in verts]).reshape(-1, 2)
    sides = np.array([v[3] for v in verts])
    f = fan(s, Qv, sides) if len(verts) else np.zeros(0)
    front = groups[0]
    fm = np.array([f[list(tr)].mean() for tr in front]) if front else np.zeros(0)
    front = [front[i] for i in np.argsort(fm, kind='stable')]
    tris = groups[2] + groups[1] + front
    edges = {}
    for tr in tris:
        for a_, b_ in ((tr[0], tr[1]), (tr[1], tr[2]), (tr[2], tr[0])):
            k = (min(a_, b_), max(a_, b_))
            edges[k] = edges.get(k, 0) + 1
    contour = np.zeros(len(verts), bool)
    for (a_, b_), n in edges.items():
        if n == 1:
            contour[a_] = contour[b_] = True
    return verts, np.array(tris, np.int64).reshape(-1, 3), contour, f


# --- метаданные сборки --------------------------------------------------------------------------
def save_meta(project, data):
    with open(os.path.join(project, META), 'w', encoding='utf-8') as fh:
        json.dump(data, fh, ensure_ascii=False)


def load_meta(project):
    fn = os.path.join(project, META)
    if not os.path.exists(fn):
        return None
    with open(fn, encoding='utf-8') as fh:
        return json.load(fh)


def rig_meta(rig):
    key = '_elbow_meta'
    if not hasattr(rig, key):
        setattr(rig, key, load_meta(rig.project))
    return getattr(rig, key)


def derived(rig, layer):
    """Деталь локтя: (исходный слой, слагаемые по вершинам) или None."""
    m = rig_meta(rig)
    if not m:
        return None
    d = m.get('derived', {}).get(layer)
    return (d['src'], d['terms']) if d else None


# (имя детали, исходный слой: 'sleeve' | 'flat'): порядок — сверху вниз
PARTS = (('elbow_flat_{s}_img', 'flat'),
         ('elbow_{s}_img', 'sleeve'))


def layers(s):
    return tuple(p[0].format(s=s) for p in PARTS)


def is_part(layer):
    return any(layer == p[0].format(s=s) for p in PARTS for s in SIDES)


def gate(theta_deg):
    u = min(1.0, max(0.0, (theta_deg - GATE[0]) / (GATE[1] - GATE[0])))
    return u * u * (3 - 2 * u)


def elbow_limit(elbow_deg, theta_deg):
    """Сгиб локтя (° от покоя, «+» — к голове), ограниченный по θ: ниже
    GATE[0] — 0 (рукав за деталью ещё не стянут), выше GATE[1] — LIMIT.
    Двойник `armElbowLimit` приложения (`lib/bear/bear_arms.dart`)."""
    g = gate(theta_deg)
    return min(LIMIT[1] * g, max(LIMIT[0] * g, elbow_deg))


def _smooth01(u):
    u = min(1.0, max(0.0, u))
    return u * u * (3 - 2 * u)


def show(bend_deg):
    """Деталь видна (сила клипа `aop_<s>_eoff` — 1 − show) по |сгибу|."""
    return _smooth01((abs(bend_deg) - SHOW[0]) / (SHOW[1] - SHOW[0]))


def cut(bend_deg):
    """Срез рукава на месте (сила клипа `aop_<s>_cut`) по |сгибу|."""
    return _smooth01((abs(bend_deg) - CUT[0]) / (CUT[1] - CUT[0]))


def fan_offsets(elbow_rad):
    """Повороты костей веера `e_fan_<s>k` от покоя при сгибе elbow_rad (как
    у `e_arm_<s>3`): k/FAN_N сгиба."""
    return {k: elbow_rad * k / FAN_N for k in range(1, FAN_N)}
