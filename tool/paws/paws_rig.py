"""Риг поднятых лапок мальчика (`docs/paws/plan.md`, разд. 2 и 3: Р2–Р5),
шаг А1 — локальные слои без генерации. Вариант (А) — единственный
(решение 30.11, план п. 1.6): рука поверх бока капюшона, кромка капюшона —
отворот над корнем руки.

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py          # лапки → assets/rive/bear_boy_v3.riv
    PAWS=0 PYTHONHASHSEED=0 python3 tool/rive/face_v2.py   # без лапок: байт в байт 31e1897

Файл пишется, только если прошли все проверки Р8 (`checks.py`; эталон —
PAWS_REF или кэш сборки 31e1897, собирается сам); PAWS_CHECKS=0 — без
проверок, файл остаётся во временной папке.

Включает `face_v2.main` (мальчик, лицо v2, `rr.PAWS`); прежние сборщики и
девочка этот модуль не трогают. Что делается поверх рига 31e1897:

- **Кости (Р4).** Новых нет. Переносятся только хвост `clav_*` и голова
  `arm_*1` — в новую ось плеча (`geometry.json`: (358, 548) и (669, 546)).
  Кисть, `side_*` и остальные суставы на месте.
- **Слои (Р1).** Кофта, расправленная кофта, рукава и лапы — картинки шага
  А1 (`assets_src/rive/paws/boy/`, `tool/paws/parts.py`) вместо прежних,
  доведённые `rest_pass` до покоя 31e1897.
- **Сетки (Р2).** Рукав — заново (Triangle) по рёбрам прежней сетки, с
  краем области руки у шва реглана и линией манжеты внутри. Кофта — прежние
  точки и треугольники целиком, новые треугольники только в добавке. Тень
  кромки — своя сетка на картинке `hood_shade_<s>` с весами капюшона.
- **Отворот (п. 2.6, решение 30.11).** Треугольники капюшона, которые в
  покое и в утверждённых клипах ложатся на рукав (капюшон в 30 ед. от
  рукава), — два слоя на тех же точках и той же картинке: `hood_flap_<s>`
  над рукой и `hood_low_<s>` на месте капюшона. Видим ровно один: до
  θ_s = 15° (`checks.FLAP_SWITCH`) отворот (капюшон над рукой, как у
  31e1897), с θ_s — нижний (рука перед капюшоном). До 28° рука капюшона
  не касается, поэтому переключение невидимо, а лоскута кромки на поднятой
  руке нет. Прозрачности ставит приложение (`_resolveArms`, этап А2) по θ
  без смешивания; без него в файле — отворот (утверждённые клипы).
- **Веса (Р5).** Рукав: шапка и рукав до 60 % длины — `arm_*1`, дальше к
  `arm_*2` / `arm_*3`; у шва реглана — прежняя растяжка; в 35 ед. от угла
  подмышки — плавно к `side_*`. Кофта — прежняя формула, доля руки на
  `side_*` («прежняя рука»). Отворот, нижний слой и тень — веса капюшона.
- **Порядок (Р3), постоянный, без ключей.** Отворот > тени > накладка
  полосы, рукав и лапа слева > справа > копии теней (`paws_under`) >
  голова и капюшон (с `hood_low_*`) > сердце > кофта.
- **Доводка 01.12 (без рисунков).** Шапка не торчит на подъёме
  (`arm_keys.cap_flatten`, щель кофты — свой слой `shirt_crack_<s>`,
  `crack_install`, с силой P30 лестницы); тень кромки на
  подъёме переходит в копию под руками; складка у внутреннего края —
  накладкой `sleeve_flat_<s>` с расчищенной полосой (`flatband.py`),
  ластовица — от расчищенного рукава и под передом.
- **Заплатка меха лапы (проверка «Ура» 05.12).** Дырки в мехе лапы под
  манжетой закрывает свой слой `paw_plug_<s>` (`paw_plug_install`) — он
  проявляется вместе с углом кофты (`aop_<s>_fill`); картинка лапы прежняя.
- **Кухня и кровать.** `BODY_IMAGES` пополнены тенями, копиями теней,
  накладками и заливкой щели — `pose_body_off` прячет их вместе с телом; отворот не
  прячется (это капюшон).
- **Проверки (Р8)** — `tool/paws/checks.py`, после сборки; сборка падает,
  если не прошла любая.
"""
import copy
import json
import math
import os
import shutil
import sys
import xml.etree.ElementTree as ET

import cv2
import numpy as np
import triangle
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
import crease  # noqa: E402
import rebuild_rig as rr  # noqa: E402
import underpaint  # noqa: E402
from mesh_refine import _read_indices, _write_indices, VERT_TAGS  # noqa: E402

GEOMETRY = json.load(open(os.path.join(HERE, 'geometry.json')))
PARTS = os.path.join(ROOT, 'assets_src', 'rive', 'paws')
OUT = os.path.join(ROOT, 'assets', 'rive', 'bear_boy_v3.riv')

SIDES = ('l', 'r')
NAME = {'l': 'left', 'r': 'right'}
# картинка шага А1 → файл проекта
SHIRTS = ('shirt_img', 'shirt_flat_l_img', 'shirt_flat_r_img')
SLEEVES = {'sleeve_left_img': 'l', 'sleeve_right_img': 'r'}

# Рукав (Р5): доли длины от оси плеча до конца предплечья (arm_*3, у
# манжеты): `arm_*1` целиком до 0,6, потом к `arm_*2`, потом к `arm_*3`;
# полосы не перекрываются — не больше двух костей.
SLEEVE_SPANS = [(0.6, 0.68), (0.68, 0.76)]
CORNER_R = 35.0          # зона угла подмышки, ед. (п. 2.8)
# Доля `side_*` в самом углу. Ключи формы есть на P30…P100 (лестница),
# ниже 8° и выше 100° (держится P100) угол на `side_*` отстаёт от руки:
# при 1,0 растяжение угла на 10° и 110° — 1,38 и 2,9 (предел 1,35), при
# 0,2 — в пределе на всех углах; держит угол у тела рисунок (ключи формы).
CORNER_MAX = 0.2
# Сетка рукава (Р2): шаг по контуру и наибольший треугольник внутри, px текстуры
SLEEVE_EDGE, SLEEVE_AREA = 10.0, 140.0
SHIRT_EDGE, SHIRT_AREA = 13.0, 84.0
DENSE_PX = 3.2           # шаг точек кофты у сварки плеча с капюшоном, px
WELD_PX = 6.0            # шаг точек рукава у сварок `SEAMS`, px (~3,8 ед.)
SHADE_EDGE, SHADE_AREA = 7.0, 30.0
# Отворот (п. 2.6, решение 30.11): капюшон ближе FLAP_REACH ед. к рукаву
# покоя (в утверждённых клипах с наклоном головы капюшон сходит на рукав до
# 20 ед.). Переключение отворот → нижний слой — `checks.FLAP_SWITCH` (θ):
# рука касается капюшона с 28–32° (`checks.check_motion`, запас ±5°).
FLAP_REACH = 30.0

ST = {}                  # bear, g (геометрия), project, stats


def build(run):
    """run(out) собирает .riv во временный файл; потом проверки Р8
    (`checks.py`) — и только если прошли все, файл кладётся в assets.
    PAWS_CHECKS=0 — без проверок, файл остаётся во временной папке."""
    import tempfile
    tmp = os.path.join(tempfile.mkdtemp(prefix='paws_out_'), os.path.basename(OUT))
    run(tmp)
    if os.environ.get('PAWS_CHECKS', '1') == '0':
        print('лапки: без проверок, файл —', tmp, '; проект —', ST['project'])
        return tmp
    import checks
    checks.run(ST['project'], tmp)                   # не прошла любая — SystemExit
    shutil.copy(tmp, OUT)
    print('лапки: проверки прошли, готово:', OUT)
    return OUT


# --- установка в риг ----------------------------------------------------------------------
def install(bear='boy'):
    assert bear == 'boy', 'девочка — свой шаг'
    assert rr.PAWS, 'лапки — только при rr.PAWS (лицо v2)'
    ST.update(bear=bear, g=GEOMETRY[bear], stats={})
    g = ST['g']
    # кости: хвост ключицы и голова плеча — в новую ось
    chain = []
    for name, parent, start, end in rr.CHAIN:
        for s in SIDES:
            if name == f'clav_{s}':
                end = tuple(float(v) for v in g['axis'][s])
            elif name == f'arm_{s}1':
                start = tuple(float(v) for v in g['axis'][s])
        chain.append((name, parent, start, end))
    # локоть (замечание заказчика 02.12, `elbow.py`): предплечье
    # поворачивается вокруг начала `arm_<s>3` — кости не двигаются; кости
    # веера `fan_<s>1…5` — в конце цепочки
    import elbow
    rr.CHAIN[:] = elbow.chain_extra(elbow.check_pivot(chain))
    # швы: строки плеча (капюшон + кофта + рукав) — как были: рукав у
    # нижнего угла капюшона ходит с ним, как в 31e1897 (дыхание, осмотр,
    # эмоции); при подъёме его ставят ключи формы. Строки подмышек (кофта +
    # рукав) — долой: рука отходит от бока, кофта берёт долю `side_*`.
    seams = []
    ARMPIT_LINES.clear()
    ARMPIT_ROWS.clear()
    exp_armpit = os.environ.get('PAWS_X_ARMPIT', '0') == '1'
    exp_shoulder = os.environ.get('PAWS_X_SHOULDER', '1') == '1'
    for line, members, reps in rr.SEAMS:
        if not exp_shoulder and set(reps) == {'hood_img', 'shirt_img'}:
            seams.append((line, tuple(m for m in members if not m.startswith('sleeve_')), reps))
            continue
        if not exp_armpit and any(m.startswith('sleeve_') for m in members) and set(reps) != {'hood_img', 'shirt_img'}:
            ARMPIT_LINES.append(line)
            ARMPIT_ROWS.append((line, reps))
            continue
        if any(m.startswith('sleeve_') for m in members) and set(reps) != {'hood_img', 'shirt_img'}:
            # подмышка (кофта + рукав): рукав у угла по-прежнему берёт
            # половину весов кофты (в покое угол ходит с боком, как в
            # 31e1897; при подъёме — ключи формы), кофта сама руку не берёт
            # (её доля сварки — на `side_*`, `ARMPIT_LINES`)
            ARMPIT_LINES.append(line)
            seams.append((line, tuple(m for m in members if m.startswith('sleeve_')), reps))
            continue
        seams.append((line, members, reps))
    rr.SEAMS[:] = seams
    # веса
    wf0, wfi0 = rr.weights_for, rr._weights_for

    def elbow_bones(layer, B):
        # деталь локтя: сухожилия всех костей веера и рукава; сами веса ставит
        # `elbow.set_weights` после сборки (у вершины — свои слагаемые и f)
        s = 'l' if layer.endswith('_l_img') else 'r'
        names = [f'arm_{s}1', f'arm_{s}2', f'arm_{s}3', f'side_{s}', f'hood_s{s}', 'chest', 'belly', 'head',
                 'breath'] + [f'fan_{s}{k}' for k in range(1, elbow.FAN_N)]
        names = [n for n in names if n in B]
        return {n: 1.0 / len(names) for n in names}

    def weights_for(layer, x, y, B):
        if elbow.is_part(layer):
            return elbow_bones(layer, B)
        if layer.startswith(('hood_flap_', 'hood_low_', 'hood_shade_')):
            return wf0('hood_img', x, y, B)             # тот же капюшон в той же точке
        if layer.startswith('shirt_fill_'):
            return wf0('shirt_img', x, y, B)            # та же кофта в той же точке
        if layer.startswith('shirt_crack_'):           # заливка щели у шапки — расправленная кофта
            return weights_for(f'shirt_flat_{layer[12]}_img', x, y, B)
        if layer.startswith('sleeve_tail_'):
            w = old_sleeve_weights(layer[12], x, y)     # «хвост» угла — как прежний рукав
            return w if w is not None else wf0(f'sleeve_{NAME[layer[12]]}_img', x, y, B)
        if layer.startswith('sleeve_flat_'):           # накладка полосы — тот же рукав в той же точке
            return weights_for(f'sleeve_{NAME[layer[12]]}_img', x, y, B)
        if layer in SLEEVES:
            return armpit_weld(SLEEVES[layer], x, y, B, sleeve_merge(SLEEVES[layer], x, y, wf0(layer, x, y, B)))
        return wf0(layer, x, y, B)

    def _weights_for(layer, x, y, B):
        if elbow.is_part(layer):
            return elbow_bones(layer, B)
        if layer.startswith('sleeve_flat_'):
            layer = f'sleeve_{NAME[layer[12]]}_img'
        if layer.startswith('shirt_crack_'):
            layer = f'shirt_flat_{layer[12]}_img'
        if layer in SHIRTS:
            return shirt_weights(x, y, B)
        if layer in SLEEVES:
            return sleeve_weights(SLEEVES[layer], x, y, B)
        return wfi0(layer, x, y, B)
    rr.weights_for = weights_for
    rr._weights_for = _weights_for
    # кухня и кровать: тени и угол кофты гаснут с телом (отворот и нижний
    # слой — это капюшон)
    rr.BODY_IMAGES = rr.BODY_IMAGES + tuple(f'hood_shade_{s}_img' for s in SIDES) + \
        tuple(f'hood_shade_low_{s}_img' for s in SIDES) + tuple(f'sleeve_flat_{s}_img' for s in SIDES) + \
        tuple(f'shirt_fill_{s}_img' for s in SIDES) + tuple(f'sleeve_tail_{s}_img' for s in SIDES) + \
        tuple(n for s in SIDES for n in elbow.layers(s))
    # слои — свои картинки; дорисовка под капюшоном уже внутри. Кофта без
    # тени руки (`shirt_flat_*`) — заново от кофты сборки (`rest_pass`
    # перешивает скрытое), зоны шага А1, мелкая фактура в тени — лоскутами
    # своей ткани (`knit.flatten`), а не плиткой 48×48
    underpaint.build = lambda project, root, byname: 0
    zones = json.load(open(os.path.join(PARTS, bear, 'parts.json'), encoding='utf-8'))['shirt_flat']['zones']

    def flatten(rgba):
        # ластовица берёт свет расправленной кофты у бока раньше, чем её кладёт
        # `crease.build` (`side_light`): та же кофта — тот же результат
        import hashlib
        import knit
        key = hashlib.md5(np.ascontiguousarray(rgba).tobytes()).hexdigest()
        hit = ST.get('flat_cache')
        if hit and hit[0] == key:
            return hit[1]
        out = knit.flatten(rgba, {s: [tuple(z) for z in zones[s]] for s in SIDES})
        ST['flat_cache'] = (key, out)
        return out
    crease.flatten = flatten
    build0 = crease.build

    def crease_build(project, rive_root, ab, byname, next_id):
        ids = build0(project, rive_root, ab, byname, next_id)
        crack_install(project, rive_root, ab, byname, next_id)
        return ids
    crease.build = crease_build
    rr.HOOKS.append(hook)
    main0 = rr.main

    def main(project):
        ST['project'] = project
        r = main0(project)
        # локоть: рукав — на своей кости вместо `b_arm_<s>3` (не сгибается с
        # локтем, в покое и петлях ходит, как раньше); веса детали локтя — по
        # весам рукава у края и по вееру дальше
        stats = elbow.free_sleeve(project)
        print('лапки, локоть: рукав на своей кости', json.dumps(stats, ensure_ascii=False))
        print('лапки, локоть: веса детали', json.dumps(elbow.set_weights(project), ensure_ascii=False))
        return r
    rr.main = main
    import arm_clips                          # этап А2: клипы лапок — после сборки рига
    arm_clips.install()


CRACK_UP_PX = 12        # заливка щели у шапки: не выше стольких px над тканью
CRACK_RING = 2          # px: кольцо своей ткани вокруг заливки (стык без полупрозрачной нити)


def cap_crack_fill(flat, shirt_a, s):
    """Щель кофты у верха шапки (доводка 01.12). У кофты сборки над осью
    плеча прозрачная щель и вырез (справа: px y 1066–1070, x 915–950), в
    покое их закрывает шапка рукава. На подъёме полудиск шапки сплющивается
    (`arm_keys.cap_flatten`), и щель открылась бы — её закрывает слой
    `shirt_crack_<s>` (`crack_install`): своя ткань, отражение столбца от
    ткани под щелью (вязка и свет — те же), α = 1, и кольцо CRACK_RING px
    расправленной кофты вокруг. flat — RGBA 0..1 расправленной кофты
    `shirt_flat_<s>`. → (RGBA 0..1 только заливки, число px щели)."""
    g = ST['g']
    H, W = shirt_a.shape
    A = np.array(g['axis'][s], float)
    u = np.array(g['arm_dir'][s], float)
    yy, xx = np.mgrid[0:H, 0:W]
    wx, wy = xx * rr.TEX_K + rr.TEX_T[0], yy * rr.TEX_K + rr.TEX_T[1]
    zone = (np.hypot(wx - A[0], wy - A[1]) <= g['r_cap'][s] + 4.0) & \
        ((wx - A[0]) * u[0] + (wy - A[1]) * u[1] <= 2.0) & (wy <= A[1])
    solid = flat[..., 3] >= 250 / 255
    gap = zone & (flat[..., 3] < 13 / 255) & (shirt_a < 250 / 255)
    out = np.zeros_like(flat)
    filled = np.zeros((H, W), bool)
    for x in np.unique(np.nonzero(gap)[1]):
        col = np.flatnonzero(gap[:, x])
        for y in col:
            below = np.flatnonzero(solid[y:y + CRACK_UP_PX + 1, x])
            if not len(below):
                continue
            yb = y + int(below[0])                     # первая ткань под щелью
            if not solid[yb:yb + 2 * CRACK_UP_PX, x].all():
                continue
            src = 2 * yb - y - 1
            out[y, x, :3] = flat[src, x, :3]
            out[y, x, 3] = 1.0
            filled[y, x] = True
    n = int(filled.sum())
    ring = cv2.dilate(filled.astype(np.uint8), np.ones((2 * CRACK_RING + 1,) * 2, np.uint8)).astype(bool) & \
        ~filled & solid
    out[ring] = flat[ring]
    out[ring, 3] = 1.0
    return out, n


def crack_install(project, rive_root, ab, byname, next_id):
    """Слой `shirt_crack_<s>_img` (доводка 01.12, замечание проверки: заливка
    щели прямо в `shirt_flat_<s>` просвечивала в утверждённых клипах, где у
    расправленной кофты прозрачность 0,01–0,05): треугольники
    `shirt_flat_<s>` у щели, своя картинка — только заливка с кольцом, в
    файле прозрачность 0. Проявляется с силой P30 лестницы
    (`arm_clips.ladder_opacity`) — так же, как сплющивается шапка; в покое и
    в утверждённых клипах её нет. Сразу над `shirt_flat_<s>`."""
    W, H = 1333, 2000
    assets = {a.get('id'): a for a in rive_root.iter('ImageAsset')}
    parent = {c: p for p in ab.iter() for c in p}
    images = {e.get('name'): e for e in ab.iter('Image')}
    shirt_a = np.asarray(Image.open(os.path.join(project, assets[byname['shirt_img'].get('assetId')].get('file')))
                         .convert('RGBA'), np.float64)[..., 3] / 255
    for i, s in enumerate(SIDES):
        flat_img = images[f'shirt_flat_{s}_img']
        flat = np.asarray(Image.open(os.path.join(project, assets[flat_img.get('assetId')].get('file')))
                          .convert('RGBA'), np.float64) / 255
        tex, n = cap_crack_fill(flat, shirt_a, s)
        ST['stats'][f'cap_crack_{s}'] = n
        if not n:
            continue
        fn = f'paws_shirt_crack_{s}.png'
        Image.fromarray(np.clip(np.round(tex * 255), 0, 255).astype(np.uint8), 'RGBA').save(os.path.join(project, fn))
        asset = ET.SubElement(rive_root, 'ImageAsset', {'file': fn, 'height': str(H), 'width': str(W),
                                                        'assetId': str(9900420 + i), 'name': fn[:-4], 'id': next_id()})
        _, vxy, vtri = mesh_px(flat_img.find('Mesh'), W, H)
        near = cv2.dilate((tex[..., 3] > 0).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
        Q = np.concatenate([vxy[vtri], vxy[vtri].mean(1, keepdims=True)], 1)
        keep = near[np.clip(np.round(Q[..., 1]).astype(int), 0, H - 1),
                    np.clip(np.round(Q[..., 0]).astype(int), 0, W - 1)].any(1)
        crack = copy_subset(flat_img, keep, f'shirt_crack_{s}_img', next_id)
        crack.set('assetId', asset.get('id'))
        crack.set('opacity', '0')
        pa = parent[flat_img]
        pa.insert(list(pa).index(flat_img), crack)            # сразу над расправленной кофтой
        if crack.get('name') not in rr.BODY_IMAGES:           # кухня и кровать: гаснет с телом
            rr.BODY_IMAGES = rr.BODY_IMAGES + (crack.get('name'),)
        ST['stats'][f'shirt_crack_{s}'] = dict(triangles=int(keep.sum()), texels=int((tex[..., 3] > 0).sum()))


# --- заплатка меха лапы под манжетой ----------------------------------------------------------
# Проверка «Ура» 05.12: у картинки лапы шага А1 (`parts.clean_paw`) под
# манжетой дырки в мехе — крестик 6 × 6 px у внутреннего угла левой манжеты,
# выемка 10 × 8 px у правой, точки у наружных углов. В покое их закрывает
# манжета, но на подъёме лапа поворачивается относительно манжеты, угол
# выходит из-под неё, и сквозь дырку у щеки мигает тёмная подкладка
# капюшона (у 230 — на подъёме `paw_up_both`, у «Ура» — на удержании и
# взмахах). Картинку лапы не трогаем: покой и утверждённые клипы остаются
# байт в байт прежними. Дырки закрывает свой слой `paw_plug_<s>_img`.
PLUG_R = 3               # px: дырка — по серому замыканию прозрачности лапы кругом этого радиуса
PLUG_GAP = 0.25          # …где лапа прозрачнее замыкания больше чем на столько
PLUG_SLEEVE = 0.2        # …и рукав в покое закрывает её хотя бы на столько (только под манжетой)
PLUG_RING = 2            # px: вокруг заливки заплатка подгоняется и над мехом лапы
PLUG_PAD = 2             # px: пустая кайма картинки (выборка у края — clamp, там прозрачно)
PLUG_SHIFT = (6, 18)     # px: откуда берётся мелкая фактура меха (сдвиг куска)
PLUG_LF = 3.0            # px: σ среднего цвета меха (крупнее — фактура пятнами, как у соседей)
PLUG_SUB = 4             # подгонка: выборок на тексель по каждой оси
PLUG_LAM = 1e-3          # подгонка: где всё равно — пусто


def paw_plug_want(paw, sleeve_a, drawn):
    """Лапа с залитыми дырками меха под манжетой — то, что должно быть видно
    на подъёме. paw — RGBA 0..1 картинки лапы, sleeve_a — прозрачность
    рукава в покое, drawn — область рисования рукава (`rest_pass`). Дырка —
    где прозрачность лапы ниже её серого замыкания кругом PLUG_R px больше
    чем на PLUG_GAP, а рукав в покое закрывает хотя бы PLUG_SLEEVE; заливка —
    дырка и её край (с пикселем запаса). Прозрачность заливки — продолжение
    прозрачности вокруг (`cv2.inpaint`): крестик внутри меха — сплошной, а
    выемка у мягкого края лапы уходит в этот край, а не торчит плотным
    пятном. Цвет — средний мех вокруг (по сплошному меху, σ PLUG_LF px) плюс
    фактура соседнего сплошного куска меха (свой сдвиг у каждой дырки — где
    средний цвет ближе всего). → (RGBA 0..1, маска заливки, отчёт)."""
    from scipy import ndimage
    H, W = sleeve_a.shape
    a0 = paw[..., 3]
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * PLUG_R + 1,) * 2)
    gap = cv2.morphologyEx(a0.astype(np.float32), cv2.MORPH_CLOSE, k).astype(np.float64) - a0
    hole = (gap > PLUG_GAP) & (sleeve_a >= PLUG_SLEEVE) & drawn
    fill = (cv2.dilate(hole.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0) & (gap > 1 / 255)
    rep = dict(holes_px=int(hole.sum()), fill_px=int(fill.sum()))
    want = paw.copy()
    if not fill.any():
        return want, fill, rep
    solid = (a0 >= 0.98) & ~fill
    wv = ((a0 >= 0.9) & ~fill).astype(np.float64)
    w = ndimage.gaussian_filter(wv, PLUG_LF)
    lf = np.stack([ndimage.gaussian_filter(paw[..., c] * wv, PLUG_LF) for c in range(3)], -1)
    lf = np.clip(lf / np.maximum(w, 1e-9)[..., None], 0, 1)
    n, lab = cv2.connectedComponents(fill.astype(np.uint8), connectivity=8)
    shifts = [(dx, dy) for dy in range(-PLUG_SHIFT[1], PLUG_SHIFT[1] + 1) for dx in range(-PLUG_SHIFT[1], PLUG_SHIFT[1] + 1)
              if PLUG_SHIFT[0] <= math.hypot(dx, dy) <= PLUG_SHIFT[1]]
    rep.update(holes=n - 1, grain=0)
    for i in range(1, n):
        ys, xs = np.nonzero(lab == i)
        want[ys, xs, :3] = lf[ys, xs]
        best = None
        for dx, dy in shifts:
            sy, sx = ys + dy, xs + dx
            if sy.min() < 2 or sx.min() < 2 or sy.max() >= H - 2 or sx.max() >= W - 2:
                continue
            # кусок с кольцом 2 px вокруг — сплошной мех (фактура не с края)
            if not all(solid[sy + ey, sx + ex].all() for ey, ex in ((0, 0), (-2, 0), (2, 0), (0, -2), (0, 2))):
                continue
            err = float(np.abs(lf[sy, sx] - lf[ys, xs]).mean())
            if best is None or err < best[0]:
                best = (err, dx, dy)
        if best is not None:
            _, dx, dy = best
            want[ys, xs, :3] = np.clip(lf[ys, xs] + paw[ys + dy, xs + dx, :3] - lf[ys + dy, xs + dx], 0, 1)
            rep['grain'] += 1
    ai = cv2.inpaint(np.round(a0 * 255).astype(np.uint8), fill.astype(np.uint8), PLUG_R,
                     cv2.INPAINT_NS).astype(np.float64) / 255
    want[fill, 3] = np.maximum(a0, ai)[fill]
    return want, fill, rep


def paw_plug_fit(paw, want, zone):
    """Заплатка над лапой: при билинейной выборке (как в рантайме, с
    премультиплированной альфой) «заплатка поверх лапы» как можно ближе к
    `want` — по PLUG_SUB × PLUG_SUB выборок на тексель (наименьшие квадраты
    по RGBA, значения 0…1). Поверх лапы слой нельзя просто «вклеить»: на
    границе заливки с полупрозрачным мехом лапы две выборки смешиваются
    «поверх», и по контуру дырки выходила бы тёмная нить (прозрачнее на
    долю ≈ q·a/4); подгонка сама решает, сколько меха положить вокруг.
    zone — тексели заплатки; каждый кусок zone решается отдельно. → RGBA 0..1."""
    from scipy import sparse
    from scipy.optimize import lsq_linear
    H, W = zone.shape
    P, T = _pm(paw), _pm(want)
    out = np.zeros_like(paw)
    n, lab = cv2.connectedComponents((cv2.dilate(zone.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0).astype(np.uint8))
    offs = (np.arange(PLUG_SUB) + 0.5) / PLUG_SUB
    for i in range(1, n):
        zy, zx = np.nonzero(zone & (lab == i))
        idx = -np.ones((H, W), np.int64)
        idx[zy, zx] = np.arange(len(zy))
        nv = len(zy)
        y0, y1, x0, x1 = zy.min() - 1, zy.max() + 2, zx.min() - 1, zx.max() + 2
        sy = (np.arange(y0, y1)[:, None] + offs[None]).ravel()
        sx = (np.arange(x0, x1)[:, None] + offs[None]).ravel()
        SY, SX = [v.ravel() for v in np.meshgrid(sy, sx, indexing='ij')]
        fy, fx = SY - 0.5, SX - 0.5
        iy, ix = np.floor(fy).astype(np.int64), np.floor(fx).astype(np.int64)
        ty, tx = fy - iy, fx - ix
        corners = [(iy, ix, (1 - ty) * (1 - tx)), (iy, ix + 1, (1 - ty) * tx), (iy + 1, ix, ty * (1 - tx)),
                   (iy + 1, ix + 1, ty * tx)]
        touch = np.zeros(len(SY), bool)
        for cy, cx, _ in corners:
            touch |= idx[cy, cx] >= 0
        corners = [(cy[touch], cx[touch], w[touch]) for cy, cx, w in corners]
        ns = int(touch.sum())
        Ps = sum(w[:, None] * P[cy, cx] for cy, cx, w in corners)
        Ts = sum(w[:, None] * T[cy, cx] for cy, cx, w in corners)
        rows, cols, vals = [], [], []
        for c in range(4):
            for cy, cx, w in corners:
                kk = idx[cy, cx]
                ok = kk >= 0
                r = np.flatnonzero(ok) + c * ns
                if c < 3:            # Q_c − Ps_c·Q_α (поверх: Qs + (1 − Qs_α)·Ps)
                    rows += [r, r]
                    cols += [kk[ok] * 4 + c, kk[ok] * 4 + 3]
                    vals += [w[ok], -Ps[ok, c] * w[ok]]
                else:
                    rows += [r]
                    cols += [kk[ok] * 4 + 3]
                    vals += [w[ok] * (1 - Ps[ok, 3])]
        A = sparse.csr_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))),
                              shape=(4 * ns, 4 * nv))
        A = sparse.vstack([A, sparse.identity(4 * nv) * PLUG_LAM]).tocsr()
        b = np.concatenate([(Ts - Ps).T.ravel(), np.zeros(4 * nv)])
        q = lsq_linear(A, b, bounds=(0, 1), lsmr_tol='auto', max_iter=5000).x.reshape(-1, 4)
        a = q[:, 3]
        out[zy, zx, 3] = a
        out[zy, zx, :3] = np.where(a[:, None] > 1e-6, np.minimum(q[:, :3], a[:, None]) / np.maximum(a, 1e-6)[:, None], 0)
    return out


def paw_plug_texture(paw, sleeve_a, drawn):
    """Заплатка меха лапы под манжетой: лапа с заливкой (`paw_plug_want`) и
    слой, который поверх лапы её даёт (`paw_plug_fit`, заливка и PLUG_RING px
    вокруг). → (RGBA 0..1 той же величины, отчёт)."""
    want, fill, rep = paw_plug_want(paw, sleeve_a, drawn)
    if not fill.any():
        return np.zeros_like(paw), rep
    zone = cv2.dilate(fill.astype(np.uint8), np.ones((2 * PLUG_RING + 1,) * 2, np.uint8)) > 0
    out = paw_plug_fit(paw, want, zone)
    q8 = np.round(out * 255) / 255
    comp = _pm(q8) + (1 - q8[..., 3:4]) * _pm(paw)              # в центрах текселей
    rep['zone_px'] = int(zone.sum())
    rep['texel_err_max'] = round(float(np.abs(comp - _pm(want))[zone].max() * 255), 1)
    rep['texel_alpha_up_max'] = round(float((comp[..., 3] - want[..., 3])[zone & ~fill].max() * 255), 1)
    return out, rep


def paw_plug_install(project, root, byname, nid):
    """Слой `paw_plug_<s>_img` (проверка «Ура» 05.12): заливка дырок меха
    лапы под манжетой (`paw_plug_texture`) — своя маленькая картинка
    (вырезка с пустой каймой PLUG_PAD px) рядом с лапой, в том же узле
    кисти, с тем же поворотом и масштабом, текселями ровно на текселях лапы;
    сразу над лапой (под рукавом). У лапы сетки нет — она ходит с узлом
    кисти, заплатка тоже. В файле прозрачность 0: в покое и в утверждённых
    клипах её нет (покой — байт в байт прежний). Проявляется вместе с углом
    кофты — клип `aop_<s>_fill` с силой `checks.fill_law` (3,5–4,5°,
    `arm_clips.write_aop`), гаснет с `aop_<s>_tail`; приложение их уже
    ставит (`_resolveArms`). Кухня и кровать: гаснет с телом."""
    W, H = 1333, 2000
    assets = {a.get('id'): a for a in root.iter('ImageAsset')}
    parent = {c: p for p in root.iter() for c in p}
    rep = {}

    def rgba(img):
        fn = os.path.join(project, assets[img.get('assetId')].get('file'))
        return np.asarray(Image.open(fn).convert('RGBA'), np.float64) / 255
    for i, s in enumerate(SIDES):
        paw_img = byname[f'paw_{NAME[s]}_img']
        assert paw_img.find('Mesh') is None, 'у лапы сетка — заплатке нужна та же сетка'
        paw = rgba(paw_img)
        assert paw.shape[:2] == (H, W)
        tex, r = paw_plug_texture(paw, rgba(byname[f'sleeve_{NAME[s]}_img'])[..., 3], ST['sleeve_drawn'][s])
        rep[s] = r
        ys, xs = np.nonzero(tex[..., 3] > 0)
        if not len(ys):
            continue
        x0, y0 = int(xs.min()) - PLUG_PAD, int(ys.min()) - PLUG_PAD
        x1, y1 = int(xs.max()) + 1 + PLUG_PAD, int(ys.max()) + 1 + PLUG_PAD
        crop = tex[y0:y1, x0:x1]
        h, w = crop.shape[:2]
        fn = f'paws_paw_plug_{s}.png'
        Image.fromarray(np.clip(np.round(crop * 255), 0, 255).astype(np.uint8), 'RGBA').save(os.path.join(project, fn))
        asset = ET.SubElement(root, 'ImageAsset', {'file': fn, 'height': str(h), 'width': str(w),
                                                   'assetId': str(9900430 + i), 'name': fn[:-4], 'id': nid()})
        # центр вырезки в пикселях картинки лапы (её начало — середина, origin 0,5)
        ox, oy = x0 + w / 2 - W / 2, y0 + h / 2 - H / 2
        a = float(paw_img.get('rotation', '0'))
        sx, sy = float(paw_img.get('scaleX', '1')), float(paw_img.get('scaleY', '1'))
        px = float(paw_img.get('x', '0')) + math.cos(a) * sx * ox - math.sin(a) * sy * oy
        py = float(paw_img.get('y', '0')) + math.sin(a) * sx * ox + math.cos(a) * sy * oy
        plug = ET.Element('Image', dict(paw_img.attrib))
        plug.set('name', f'paw_plug_{s}_img')
        plug.set('id', nid())
        plug.set('assetId', asset.get('id'))
        plug.set('x', f'{px:.8g}')
        plug.set('y', f'{py:.8g}')
        plug.set('opacity', '0')
        pa = parent[paw_img]
        pa.insert(list(pa).index(paw_img), plug)               # сразу над лапой (первый — сверху)
        if plug.get('name') not in rr.BODY_IMAGES:            # кухня и кровать: гаснет с телом
            rr.BODY_IMAGES = rr.BODY_IMAGES + (plug.get('name'),)
        r['box'] = [x0, y0, w, h]
    return rep


# --- веса -----------------------------------------------------------------------------------
ARMPIT_LINES = []        # прежние строки `SEAMS` подмышек (кофта + рукав) — для кофты
ARMPIT_WELD = 1.0        # доля прежней сварки подмышки у кофты (1 — как была)
ARMPIT_ROWS = []         # (строка, слои-образцы) прежних сварок подмышки
# Рукав у подмышки — половина прежней сварки (fix_boy 30.11): с полной
# сваркой угол рукава между позами лестницы тянулся до 1,39 (предел 1,35),
# без неё — дыхание у P 0,53 ед. (предел 0,5).
ARMPIT_SLEEVE = 0.5


def armpit_weld(s, x, y, B, w):
    for line, reps in ARMPIT_ROWS:
        if (line[0][0] < 512) != (s == 'l'):
            continue
        k = ARMPIT_SLEEVE * (1 - rr.smooth(*rr.SEAM_R, rr._seg_dist((x, y), line)))
        if k <= 0:
            continue
        avg = {}
        for r in reps:
            for b, v in rr._pinned(r, x, y, B).items():
                avg[b] = avg.get(b, 0) + v / len(reps)
        w = {b: w.get(b, 0) * (1 - k) + avg.get(b, 0) * k for b in set(w) | set(avg)}
        w = {b: v for b, v in w.items() if v > 1e-4}
    return w


# «Прежняя рука» (fix_boy, 30.11). У 31e1897 кофта у шва, рукав у шва и
# нижние углы капюшона (сварка с кофтой, `hood_neck`) брали долю `arm_*1` с
# осью в прежней точке. Кость бока `side_*` начинается ровно там и во всех
# утверждённых движениях поворачивается как `arm_*1`: в покое и во сне —
# теми же ключами (размах и запаздывание те же), в эмоциях — автоключом
# `Emo.track` (подъём, но не больше SIDE_CAP = 0,08 рад; клипы поворачивают
# руку не больше чем на 0,06). Поэтому доля прежней руки у кофты и у
# капюшона — на `side_*`: дыхание, эмоции и кухня — как у 31e1897, а при
# подъёме руки бок держится закона бока (≤ 0,08 рад), капюшон и плечо
# кофты стоят, руку ведёт новая ось. Рамка `e_side_*` повёрнута по
# прежнему плечу (`side_frames`), и посадка за стол (приложение,
# `_seatApply`: поворот и укорочение по оси плеча) ставит ей то же, что
# руке, — нижние углы капюшона на кухне и в кровати прежние.
OLD_ARM_END = {'l': (342, 591), 'r': (682, 591)}    # конец прежнего `arm_*1` (= начало `arm_*2`)


def old_sleeve_weights(s, x, y):
    """Веса рукава 31e1897 в точке покоя (x, y) — по его сетке, барицентрически
    (для «хвоста» угла рукава, `sleeve_tail_<s>`: ходит ровно как прежний
    рукав). None — точка вне прежней сетки."""
    cache = ST.setdefault('old_sleeve', {})
    if s not in cache:
        import render
        ref = render.load(ST['ref_project'])
        cid = ref.find(f'sleeve_{NAME[s]}_img')
        m = ref.meshes[cid]
        P = render.mapply(m.skin, m.xy)
        names = []
        for bid, _ in m.tendons:
            n = ref.comps[bid].name
            n = n[2:] if n.startswith(('b_', 'e_')) else n
            names.append(n)
        cache[s] = (P, m.tri, m.wi, m.wv, names)
    P, tri, wi, wv, names = cache[s]
    A, Bv, C = P[tri[:, 0]], P[tri[:, 1]], P[tri[:, 2]]
    den = (Bv[:, 1] - C[:, 1]) * (A[:, 0] - C[:, 0]) + (C[:, 0] - Bv[:, 0]) * (A[:, 1] - C[:, 1])
    ok = np.abs(den) > 1e-9
    l1 = np.where(ok, ((Bv[:, 1] - C[:, 1]) * (x - C[:, 0]) + (C[:, 0] - Bv[:, 0]) * (y - C[:, 1])) / np.where(ok, den, 1), -1)
    l2 = np.where(ok, ((C[:, 1] - A[:, 1]) * (x - C[:, 0]) + (A[:, 0] - C[:, 0]) * (y - C[:, 1])) / np.where(ok, den, 1), -1)
    l3 = 1 - l1 - l2
    inside = ok & (l1 >= -1e-6) & (l2 >= -1e-6) & (l3 >= -1e-6)
    if not inside.any():
        return None
    k = int(np.flatnonzero(inside)[0])
    w = {}
    for vi, lam in zip(tri[k], (l1[k], l2[k], l3[k])):
        for j in range(4):
            if wv[vi, j] > 0:
                n = 'identity' if wi[vi, j] == 0 else names[wi[vi, j] - 1]
                w[n] = w.get(n, 0) + lam * wv[vi, j]
    w.pop('identity', None)
    tot = sum(w.values())
    return {b: v / tot for b, v in w.items()} if tot > 0 else None


def shirt_weights(x, y, B):
    """Кофта — прежняя формула (туловище + доля руки `armness('shirt')` +
    бок `side_share`), доля руки — на `side_*` («прежняя рука»). У прежней
    сварки подмышки (строки `SEAMS` кофта + рукав, их больше нет) кофта
    брала половину весов рукава — теперь ту же долю `side_*`. «Хвост» угла
    рукава у P (в кофте с 30.11) ходит как прежний рукав (`old_sleeve_weights`)."""
    return _shirt_weights(x, y, B, 'l' if x < 512 else 'r')


def _shirt_weights(x, y, B, side):
    w = rr.stretch(rr.torso_weights(x, y), {f'side_{side}': 1.0}, rr.armness('shirt', x, y))
    k = rr.side_share(x, y)
    if k > 0:
        w = {b: v * (1 - k) for b, v in w.items()}
        w[f'side_{side}'] = w.get(f'side_{side}', 0) + k
    for line in ARMPIT_LINES:
        kw = ARMPIT_WELD * (1 - rr.smooth(*rr.SEAM_R, rr._seg_dist((x, y), line))) / 2
        if kw > 0 and (line[0][0] < 512) == (side == 'l'):
            w = {b: v * (1 - kw) for b, v in w.items()}
            w[f'side_{side}'] = w.get(f'side_{side}', 0) + kw
    return {b: v for b, v in w.items() if v > 1e-4}


def corner_share(s, x, y):
    px, py = ST['g']['P'][s]
    return CORNER_MAX * (1 - rr.smooth(0, CORNER_R, math.hypot(x - px, y - py)))


def sleeve_arm(s, x, y, B):
    """Доля костей руки в рукаве: `arm_*1` до 60 % длины, дальше `arm_*2` →
    `arm_*3` (полосы не перекрываются — не больше двух костей руки)."""
    t = rr.along((x, y), B[f'arm_{s}1']['start'], B[f'arm_{s}3']['end'])
    return rr.blend_chain(t, [f'arm_{s}1', f'arm_{s}2', f'arm_{s}3'], SLEEVE_SPANS)


def sleeve_weights(s, x, y, B):
    """Рукав: у шва реглана — прежняя растяжка 31e1897 (`armness('sleeve')`:
    на шве половина туловища, к 35 ед. в рукав — рука целиком; ниже
    подмышки рукав от бока отходит), чтобы в покое, во сне и в эмоциях шов
    ходил, как раньше (fix_boy: рукав целиком на руке сдвигал шов на 1–5
    ед.). Рука — `sleeve_arm`; у угла подмышки — к `side_*`. Дальше 35 ед.
    от шва — только кости руки (и бок у угла). Сварка с капюшоном у плеча
    (строки `SEAMS`) — в `rr.weights_for`, как была. При подъёме доли
    туловища и капюшона гасят ключи формы (`aop_*`, обратный скининг к
    руке, п. 2.2)."""
    w = rr.stretch(rr.torso_weights(x, y), sleeve_arm(s, x, y, B), rr.armness('sleeve', x, y))
    k = corner_share(s, x, y)
    if k > 0:
        w = {b: v * (1 - k) for b, v in w.items()}
        w[f'side_{s}'] = w.get(f'side_{s}', 0) + k
    return {b: v for b, v in w.items() if v > 1e-4}


def sleeve_merge(s, x, y, w):
    """Сварка рукава с капюшоном и кофтой у плеча (`SEAMS`) приносит долю
    `side_*` из кофты («прежняя рука», `shirt_weights`); у рукава 31e1897
    это была та же `arm_*1` — одна кость. Вне зоны угла подмышки доля бока
    рукава — снова `arm_*1`: костей не пять, а четыре, как было (иначе
    упаковка весов `rr.pack` роняла пятую — капюшонную — и рукав у угла
    капюшона ходил на 1,3 ед. иначе), и при подъёме меньше работы ключам."""
    px, py = ST['g']['P'][s]
    if math.hypot(x - px, y - py) > CORNER_R + 1 and f'side_{s}' in w:
        w = dict(w)
        w[f'arm_{s}1'] = w.get(f'arm_{s}1', 0) + w.pop(f'side_{s}')
    return w


def side_frames(ab, B):
    """Рамка `e_side_*` — по прежнему плечу (`arm_*1` 31e1897: начало в
    прежней оси, она же начало бока, направление — к прежнему локтю).
    Поворот самой кости бока `b_side_*` — остаток до её направления: мир
    кости бока и её сухожилия прежние, покой тот же. Посадка приложения
    (поворот и `scaleX` по оси) на `e_side_*` даёт ровно то же, что давала
    на прежнем `e_arm_*1`."""
    names = {e.get('name'): e for e in ab.iter() if e.get('name')}
    out = {}
    for s in SIDES:
        sx, sy = B[f'side_{s}']['start']
        ex, ey = OLD_ARM_END[s]
        a_old = math.atan2(ey - sy, ex - sx)
        e_rot = a_old - B[f'clav_{s}']['angle']
        own = B[f'side_{s}']['angle'] - a_old
        names[f'e_side_{s}'].set('rotation', rr.fmt(e_rot))
        names[f'b_side_{s}'].set('rotation', rr.fmt(own))
        rr.E_REST[f'side_{s}']['rotation'] = e_rot
        B[f'side_{s}']['local']['rotation'] = own
        out[s] = dict(e_rotation=round(e_rot, 6), own=round(own, 6))
    return out


# --- сетки ------------------------------------------------------------------------------------
def _resample(poly, step):
    pts = []
    for a, b in zip(poly, np.roll(poly, -1, 0)):
        n = max(1, int(math.ceil(np.hypot(*(b - a)) / step)))
        for k in range(n):
            pts.append(a + (b - a) * k / n)
    return np.array(pts)


def _contours(mask, step, eps=1.0):
    cs, _ = cv2.findContours(mask.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    out = []
    for c in cs:
        if cv2.contourArea(c) < 30:
            continue
        poly = cv2.approxPolyDP(c, eps, True)[:, 0, :].astype(np.float64)
        out.append(_resample(poly, step))
    return out


def _vertex(px, py, W, H, next_id, contour):
    el = ET.Element('ContourMeshVertex' if contour else 'MeshVertex',
                    {'u': f'{px / W:.8g}', 'v': f'{py / H:.8g}', 'x': f'{px - W / 2:.8g}',
                     'y': f'{py - H / 2:.8g}', 'name': 'Component', 'id': next_id()})
    ET.SubElement(el, 'Weight', {'indices': '1', 'name': 'Component', 'id': next_id(), 'values': '255'})
    return el


def mesh_px(mesh, W, H):
    """Вершины сетки в пикселях текстуры и треугольники."""
    verts = [v for v in mesh if v.tag in VERT_TAGS]
    xy = np.array([(float(v.get('u')) * W, float(v.get('v')) * H) for v in verts])
    tri = np.array(_read_indices(mesh.get('triangleIndexBytes')), np.int64).reshape(-1, 3)
    return verts, xy, tri


def set_mesh(mesh, V, T, contour, W, H, next_id):
    """Сетка заново: точки V (px), треугольники T, contour — флаги контура
    (точки контура — первыми)."""
    used = np.unique(T)
    order = [i for i in used if contour[i]] + [i for i in used if not contour[i]]
    remap = {o: n for n, o in enumerate(order)}
    for v in [v for v in mesh if v.tag in VERT_TAGS]:
        mesh.remove(v)
    for at, i in enumerate(order):
        mesh.insert(at, _vertex(V[i][0], V[i][1], W, H, next_id, contour[i]))
    mesh.set('triangleIndexBytes', _write_indices([remap[int(i)] for t in T for i in t]))
    return len(order), len(T)


def weld_points(mask, layer, step=WELD_PX):
    """Точки сгущения у сварок `SEAMS`, где слой — участник: веса там
    меняются на 13 ед. (SEAM_R), и крупные треугольники рукава (~11 ед.)
    ходили иначе, чем прежняя сетка (fix_boy: до 1,6 ед. в покое у угла
    капюшона). Шаг ~2 ед., не ближе 2 px к краю маски."""
    H, W = mask.shape
    din = cv2.distanceTransform(mask.astype(np.uint8), cv2.DIST_L2, 5)
    out = []
    for line, members, reps in rr.SEAMS:
        if not layer.startswith(members):
            continue
        pl = [((x - rr.TEX_T[0]) / rr.TEX_K, (y - rr.TEX_T[1]) / rr.TEX_K) for x, y in line]
        r = (rr.SEAM_R[1] + 6) / rr.TEX_K
        xs = np.arange(min(p[0] for p in pl) - r, max(p[0] for p in pl) + r, step)
        ys = np.arange(min(p[1] for p in pl) - r, max(p[1] for p in pl) + r, step)
        for yy in ys:
            for xx in xs:
                ix, iy = int(xx), int(yy)
                if 0 <= ix < W and 0 <= iy < H and din[iy, ix] > 2.0 and rr._seg_dist((xx, yy), pl) <= r:
                    out.append((xx, yy))
    return out


def band_line(s, step_px=6.0, reach=260.0):
    """Край области руки R у шва реглана (px текстуры): прямая через ось
    поперёк руки вне круга шапки и полуокружность шапки со стороны плеча
    (там же, где край рукава у шага А1, `parts.arm_field`)."""
    g = ST['g']
    A, u, r = np.array(g['axis'][s], float), np.array(g['arm_dir'][s], float), float(g['r_cap'][s])
    n = np.array([u[1], -u[0]])
    st = step_px * rr.TEX_K
    pts = [A + t * n for t in np.arange(reach, r, -st)]
    for phi in np.linspace(0, math.pi, max(8, int(math.pi * r / st))):
        pts.append(A + r * math.cos(phi) * n - r * math.sin(phi) * u)
    pts += [A + t * n for t in np.arange(-r - st, -reach, -st)]
    P = np.array(pts)
    return np.stack([(P[:, 0] - rr.TEX_T[0]) / rr.TEX_K, (P[:, 1] - rr.TEX_T[1]) / rr.TEX_K], 1)


def sd_points(s, pts_px):
    """`arm_sd` в точках (px текстуры)."""
    g = ST['g']
    A, u, r = np.array(g['axis'][s], float), np.array(g['arm_dir'][s], float), g['r_cap'][s]
    w = pts_px * rr.TEX_K + np.array(rr.TEX_T)
    return np.maximum(r - np.hypot(*(w - A).T), (w - A) @ u) / rr.TEX_K


def _clean_pslg(verts, segs, tol=0.25):
    """Точки ближе tol px — одна точка, отрезки без нулевой длины и повторов:
    Triangle падает (segfault) на почти совпадающих точках края прежней
    сетки и линий шва / манжеты."""
    V = np.asarray(verts, np.float64)
    key = {}
    remap = np.zeros(len(V), int)
    out = []
    for i, p in enumerate(V):
        k = (int(round(p[0] / tol)), int(round(p[1] / tol)))
        hit = None
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                j = key.get((k[0] + dx, k[1] + dy))
                if j is not None and np.hypot(*(out[j] - p)) < tol:
                    hit = j
                    break
            if hit is not None:
                break
        if hit is None:
            hit = len(out)
            out.append(p)
            key[k] = hit
        remap[i] = hit
    S = set()
    for a_, b_ in segs:
        a2, b2 = remap[a_], remap[b_]
        if a2 != b2:
            S.add((min(a2, b2), max(a2, b2)))
    return {'vertices': np.array(out), 'segments': np.array(sorted(S))}


def sleeve_mesh(s, cut, layer, W, H, area=SLEEVE_AREA):
    """Рукав (fix_boy 30.11): край — РЁБРА ПРЕЖНЕЙ СЕТКИ (31e1897), а не
    контур альфы: в покое сетка режет ту же ткань там же, и сглаживание края
    на любом экране прежнее (у шага А1 край по альфе давал до 95/255 на
    контуре в `rive --screenshot`). У шва реглана — край области руки R
    (`band_line`), под капюшоном — добавка шапки (`ST['sleeve_ext']`), внутри
    — линия манжеты `cut` и сгущение у сварок. Треугольники: центр в прежней
    сетке или в добавке и по ту сторону края R, что рука. → V, T, contour."""
    oxy, otri = old_mesh_px(ST['ref_project'], layer, W, H)
    bed = boundary_edges(otri)
    used = sorted({i for e in bed for i in e})
    idx = {o: k for k, o in enumerate(used)}
    verts = [oxy[i] for i in used]
    segs = [(idx[a_], idx[b_]) for a_, b_ in bed]
    ext = cv2.dilate(ST['sleeve_ext'][s].astype(np.uint8), np.ones((3, 3), np.uint8))
    for p in _contours(ext, SLEEVE_EDGE, eps=1.0):
        b0 = len(verts)
        verts += list(p)
        segs += [(b0 + i, b0 + (i + 1) % len(p)) for i in range(len(p))]
    wm = ST.get('wedge', {}).get(s)
    if wm is not None and wm.any():                  # край «хвоста» угла — ребром сетки
        for p in _contours(wm, 4.0, eps=0.7):
            b0 = len(verts)
            verts += list(p)
            segs += [(b0 + i, b0 + (i + 1) % len(p)) for i in range(len(p))]
    for line in (band_line(s), np.asarray(cut)):
        b0 = len(verts)
        verts += list(line)
        segs += [(b0 + i, b0 + i + 1) for i in range(len(line) - 1)]
    region = np.zeros((H, W), np.uint8)
    for t in otri:
        cv2.fillPoly(region, [np.round(oxy[t] * 16).astype(np.int32)], 1, shift=4)
    region = np.maximum(region, ext)
    cut_d = np.asarray(cut)
    for q in weld_points(region > 0, layer):
        if np.min(np.hypot(*(cut_d - q).T)) > 3.0:
            verts.append(np.array(q))
    # без требования к углам: у прежней сетки на краю есть вырожденные места
    # (защемления, рёбра 0,1 px), и уточнение по углам там не сходится
    t = triangle.triangulate(_clean_pslg(verts, segs), f'pa{area:.1f}Q')
    V, T = t['vertices'], t['triangles']
    cen = V[T].mean(1)
    cx = np.clip(cen[:, 0].astype(int), 0, W - 1)
    cy = np.clip(cen[:, 1].astype(int), 0, H - 1)
    keep = (_in_mesh(cen, oxy, otri) | (ext[cy, cx] > 0)) & (sd_points(s, cen) >= 0)
    T = T[keep]
    edges = {}
    for tr in T:
        for a_, c_ in ((tr[0], tr[1]), (tr[1], tr[2]), (tr[2], tr[0])):
            k = (min(a_, c_), max(a_, c_))
            edges[k] = edges.get(k, 0) + 1
    contour = np.zeros(len(V), bool)
    for (a_, c_), n in edges.items():
        if n == 1:
            contour[a_] = contour[c_] = True
    return V, T, contour


def cuff_cut(mask, alpha, side):
    """Внутренняя граница полосы манжеты на рукаве — ломаная через рукав
    (px), с выходом за край на 12 px."""
    g = ST['g']
    u = np.array(g['arm_dir'][side])
    inner = mask & (cv2.dilate((alpha > 0).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0)
    # граница маски, обращённая к плечу: пиксель маски, сосед которого ближе к оси не в маске
    k = np.ones((3, 3), np.uint8)
    edge = inner & ~(cv2.erode(mask.astype(np.uint8), k) > 0)
    ys, xs = np.nonzero(edge)
    ax, ay = g['axis_px'][side]
    along = (xs - ax) * u[0] + (ys - ay) * u[1]
    across = (xs - ax) * u[1] - (ys - ay) * u[0]
    # ближняя к плечу граница: в каждом отрезке поперёк — наименьшая «вдоль»
    bins = np.round(across / 6).astype(int)
    pts = []
    for bnum in sorted(set(bins)):
        sel = bins == bnum
        if sel.sum() < 2:
            continue
        i = np.argmin(np.where(sel, along, 1e9))
        pts.append((across[i], along[i]))
    pts = np.array(pts)
    # гладкая линия: скользящее среднее «вдоль»
    a = np.convolve(pts[:, 1], np.ones(5) / 5, mode='same')
    a[:2], a[-2:] = pts[:2, 1], pts[-2:, 1]
    acr = pts[:, 0]
    ext = 12.0
    acr = np.concatenate([[acr[0] - ext], acr, [acr[-1] + ext]])
    a = np.concatenate([[a[0]], a, [a[-1]]])
    # обратно в px
    nx, ny = u[1], -u[0]
    X = ax + a * u[0] + acr * nx
    Y = ay + a * u[1] + acr * ny
    line = np.stack([X, Y], 1)
    # шаг ~ 8 px
    out = [line[0]]
    for p in line[1:]:
        if np.hypot(*(p - out[-1])) >= 8 or p is line[-1]:
            out.append(p)
    return np.array(out)


def extend_mesh(mesh, alpha, W, H, next_id, edge=SHIRT_EDGE, area=SHIRT_AREA):
    """Кофта: прежние точки и треугольники — как были; добавка (то, что
    прежняя сетка не покрывает) — новыми треугольниками, сшитыми с краем
    прежней сетки ровно по её рёбрам (без точек на них). → (+точек, +треуг.)"""
    verts, xy, tri = mesh_px(mesh, W, H)
    # край прежней сетки
    cnt = {}
    for t in tri:
        for a, c in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            k = (min(a, c), max(a, c))
            cnt[k] = cnt.get(k, 0) + 1
    bedges = [k for k, n in cnt.items() if n == 1]
    bverts = sorted({i for e in bedges for i in e})
    bidx = {o: n for n, o in enumerate(bverts)}
    old_cov = np.zeros((H, W), np.uint8)
    for t in tri:
        cv2.fillPoly(old_cov, [np.round(xy[t] * 16).astype(np.int32)], 1, shift=4)
    # добавка — только скрытое в покое (`rest_pass`: ST['shirt_ext']); у
    # видимого края прежней сетки новых треугольников нет — край прежний
    allow = cv2.dilate(ST['shirt_ext'].astype(np.uint8), np.ones((5, 5), np.uint8))
    new = allow
    union = np.maximum(new, old_cov)
    union = cv2.dilate(union, np.ones((9, 9), np.uint8))       # ≥ 4 px от прежней сетки
    union = cv2.morphologyEx(union, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
    polys = _contours(union, edge, eps=0.8)
    V = [xy[i] for i in bverts]
    segs = [(bidx[a], bidx[c]) for a, c in bedges]
    for p in polys:
        b = len(V)
        V += list(p)
        segs += [(b + i, b + (i + 1) % len(p)) for i in range(len(p))]
    # дырка — внутренность прежней сетки: зёрна только глубоко внутри (у края
    # прежней сетки бывают вывернутые треугольники — их центр снаружи)
    dt = cv2.distanceTransform(old_cov, cv2.DIST_L2, 5)
    cen0 = xy[tri].mean(1)
    deep = dt[np.clip(cen0[:, 1].astype(int), 0, H - 1), np.clip(cen0[:, 0].astype(int), 0, W - 1)] > 6
    holes = cen0[deep]
    # у сварки плеча с капюшоном (`SEAMS`, растяжка 3–16 ед.) веса меняются
    # быстро — там сетка гуще (шаг ~2 ед.), иначе полоса реглана «плыла»
    nb0 = len(V)
    dt_out = cv2.distanceTransform((1 - old_cov).astype(np.uint8), cv2.DIST_L2, 5)
    for line, members, reps in rr.SEAMS:
        if 'shirt_img' not in members or not any(m.startswith('hood') for m in members):
            continue
        a_, b_ = [((x - rr.TEX_T[0]) / rr.TEX_K, (y - rr.TEX_T[1]) / rr.TEX_K) for x, y in line[:2]]
        r = (rr.SEAM_R[1] + 6) / rr.TEX_K
        xs = np.arange(min(a_[0], b_[0]) - r, max(a_[0], b_[0]) + r, DENSE_PX)
        ys = np.arange(min(a_[1], b_[1]) - r, max(a_[1], b_[1]) + r, DENSE_PX)
        for yy in ys:
            for xx in xs:
                if rr._seg_dist((xx, yy), [a_, b_]) > r:
                    continue
                ix, iy = int(xx), int(yy)
                if 0 <= ix < W and 0 <= iy < H and union[iy, ix] and dt_out[iy, ix] > 2.0:
                    V.append(np.array([xx, yy]))
    t = triangle.triangulate({'vertices': np.array(V), 'segments': np.array(segs), 'holes': holes},
                             f'pq25a{area:.1f}YYQ')
    TV, TT = t['vertices'], t['triangles']
    # треугольники внутри прежней сетки (если дырка не съела) — долой; точно,
    # по самим треугольникам (растр с запасом съедал клинья у их края)
    cen = TV[TT].mean(1)
    cx = np.clip(cen[:, 0].astype(int), 0, W - 1)
    cy = np.clip(cen[:, 1].astype(int), 0, H - 1)
    TT = TT[~_in_mesh(cen, xy, tri) & (union[cy, cx] > 0) & (allow[cy, cx] > 0)]
    nb = len(bverts)
    assert np.allclose(TV[:nb], np.array([xy[i] for i in bverts])), 'точки края сдвинулись'
    # новые точки
    last = list(mesh).index(verts[-1]) + 1
    remap = {i: bverts[i] for i in range(nb)}
    add = sorted({int(i) for i in np.unique(TT) if i >= nb})
    edges2 = {}
    for tr in TT:
        for a, c in ((tr[0], tr[1]), (tr[1], tr[2]), (tr[2], tr[0])):
            k = (min(a, c), max(a, c))
            edges2[k] = edges2.get(k, 0) + 1
    outer = {i for (a, c), n in edges2.items() if n == 1 for i in (a, c)}
    for j, i in enumerate(add):
        remap[i] = len(verts) + j
        mesh.insert(last + j, _vertex(TV[i][0], TV[i][1], W, H, next_id, False))
    old = list(_read_indices(mesh.get('triangleIndexBytes')))
    mesh.set('triangleIndexBytes', _write_indices(old + [remap[int(i)] for t in TT for i in t]))
    # сшито: у каждого ребра края прежней сетки теперь два треугольника, кроме наружных
    return len(add), len(TT), len(outer & set(add))


def _in_mesh(pts, xy, tri, cell=24):
    """Какие точки лежат внутри хотя бы одного треугольника сетки (строго)."""
    A, B, C = xy[tri[:, 0]], xy[tri[:, 1]], xy[tri[:, 2]]
    lo = np.floor(np.minimum(np.minimum(A, B), C) / cell).astype(int)
    hi = np.floor(np.maximum(np.maximum(A, B), C) / cell).astype(int)
    grid = {}
    for i in range(len(tri)):
        for gx in range(lo[i, 0], hi[i, 0] + 1):
            for gy in range(lo[i, 1], hi[i, 1] + 1):
                grid.setdefault((gx, gy), []).append(i)
    out = np.zeros(len(pts), bool)
    for k, p in enumerate(pts):
        cand = grid.get((int(p[0] // cell), int(p[1] // cell)))
        if not cand:
            continue
        c = np.array(cand)
        a, b, cc = A[c], B[c], C[c]
        d1 = (p[0] - b[:, 0]) * (a[:, 1] - b[:, 1]) - (a[:, 0] - b[:, 0]) * (p[1] - b[:, 1])
        d2 = (p[0] - cc[:, 0]) * (b[:, 1] - cc[:, 1]) - (b[:, 0] - cc[:, 0]) * (p[1] - cc[:, 1])
        d3 = (p[0] - a[:, 0]) * (cc[:, 1] - a[:, 1]) - (cc[:, 0] - a[:, 0]) * (p[1] - a[:, 1])
        neg = (d1 < 0) | (d2 < 0) | (d3 < 0)
        pos = (d1 > 0) | (d2 > 0) | (d3 > 0)
        out[k] = bool((~(neg & pos)).any())
    return out


def split_off(img, keep, name, next_id):
    """Перенос треугольников: копия картинки `img` (та же текстура, те же
    точки и кожа) с треугольниками `keep` (bool по треугольникам), у
    исходной они убираются. Лишние точки копии — долой."""
    mesh = img.find('Mesh')
    tris = np.array(_read_indices(mesh.get('triangleIndexBytes')), np.int64).reshape(-1, 3)
    part = copy.deepcopy(img)
    for el in part.iter():
        if 'id' in el.attrib:
            el.set('id', next_id())
    part.set('name', name)
    mesh.set('triangleIndexBytes', _write_indices([int(i) for t in tris[~keep] for i in t]))
    pm = part.find('Mesh')
    pm.set('triangleIndexBytes', _write_indices([int(i) for t in tris[keep] for i in t]))
    verts = [v for v in pm if v.tag in VERT_TAGS]
    used = sorted(set(int(i) for i in tris[keep].ravel()))
    remap = {o: n for n, o in enumerate(used)}
    keep_v = set(used)
    for i, v in enumerate(verts):
        if i not in keep_v:
            pm.remove(v)
    pm.set('triangleIndexBytes', _write_indices([remap[int(i)] for t in tris[keep] for i in t]))
    return part


def copy_subset(img, keep, name, next_id):
    """Копия картинки `img` (та же сетка, точки и кожа) только с
    треугольниками `keep`; у исходной всё остаётся."""
    part = copy.deepcopy(img)
    for el in part.iter():
        if 'id' in el.attrib:
            el.set('id', next_id())
    part.set('name', name)
    pm = part.find('Mesh')
    tris = np.array(_read_indices(pm.get('triangleIndexBytes')), np.int64).reshape(-1, 3)
    verts = [v for v in pm if v.tag in VERT_TAGS]
    used = sorted(set(int(i) for i in tris[keep].ravel()))
    remap = {o: n for n, o in enumerate(used)}
    keep_v = set(used)
    for i, v in enumerate(verts):
        if i not in keep_v:
            pm.remove(v)
    pm.set('triangleIndexBytes', _write_indices([remap[int(i)] for t in tris[keep] for i in t]))
    return part


SIDE_BAND = (9.0, 15.0)  # ед. от края кофты: вязка расправленной кофты (за гладкой каймой `knit.flatten`)


def side_light(project, shirt_file):
    """Цвет расправленной кофты у бока (`shirt_flat_*` — она на подъёме
    поверх кофты): медиана по полосе SIDE_BAND от края, от верха бока до
    угла P. → {сторона: RGB 0..1} — к нему уходит свет ластовицы у корня
    руки (`underarm.paint`)."""
    from scipy import ndimage
    rgba = np.asarray(Image.open(os.path.join(project, shirt_file)).convert('RGBA'), np.float64) / 255
    flat = crease.flatten(rgba)
    H, W = rgba.shape[:2]
    d = ndimage.distance_transform_edt(rgba[..., 3] > 0.5) * rr.TEX_K
    yy, xx = np.mgrid[0:H, 0:W]
    wx, wy = xx * rr.TEX_K + rr.TEX_T[0], yy * rr.TEX_K + rr.TEX_T[1]
    out = {}
    for s in SIDES:
        Cs = np.array(ST['g']['C'][s], float)
        band = (d >= SIDE_BAND[0]) & (d <= SIDE_BAND[1]) & (wy >= Cs[:, 1].min()) & (wy <= ST['g']['P'][s][1]) & \
            (np.abs(wx - Cs[:, 0].mean()) < 40) & (flat[s][..., 3] > 0.9)
        out[s] = np.median(flat[s][..., :3][band], 0)
    return out


def underarm_install(img, s, project, tex_file, W, H, nid, light=None):
    """Ластовица подмышки (`underarm.py`): развёртка в системе руки покоя,
    рисунок в картинке рукава (над рукавом, там пусто), точки — в конце
    списка сетки (в покое каждая — в точке внутреннего края рукава, площадь
    треугольников 0), треугольники — под передом (доводка 01.12). Рисует и
    накладку полосы `sleeve_flat_<s>`
    (`ST['flat_layers']`, ставит `hook`). Веса
    точкам ставит сборка, как всем (`weights_for` в той же точке, что и край
    рукава). → метаданные для ключей формы (`arm_keys`)."""
    import underarm as U
    import render as R
    g = ST['g']
    mesh = img.find('Mesh')
    verts, vpx, tri = mesh_px(mesh, W, H)
    TT = np.array(rr.TEX_T, float)
    P = vpx * rr.TEX_K + TT
    rgba0 = np.asarray(Image.open(os.path.join(project, tex_file)).convert('RGBA'))
    a, nrm, e0 = U.attachment(P, tri, g, s, U.alpha_contour(rgba0[..., 3] / 255.0))
    clav = next(st for n, _, st, _ in rr.CHAIN if n == f'clav_{s}')
    k_, start, cap = R.RHYTHM

    def rhythm(th):
        return min(k_ * max(th - start, 0.0), cap)
    poses = (30, 55, 80, 100, 110)
    fs = [U.rigid_analytic(g, s, t, clav, rhythm) for t in poses]
    Cs = np.array(g['C'][s], float)
    reach = U.reach_needed(a, nrm, e0, s, fs, [Cs] * len(poses))
    lay, col_pt = U.layout(a, nrm, e0, s, reach)
    N, KR = lay.shape[:2]
    uv = (lay.reshape(-1, 2) - TT) / rr.TEX_K + np.array(U.SHIFT_PX)
    assert uv.min() >= 2 and uv[:, 0].max() < W - 2 and uv[:, 1].max() < H - 2, 'развёртка ластовицы вне картинки'
    wtri = U.triangles(N)
    # рисунок: вязка своей ткани, свет — от края рукава (полоса 20 px)
    fn = os.path.join(project, tex_file)
    rgba = np.asarray(Image.open(fn).convert('RGBA')).astype(np.float64) / 255
    # точка покоя столбца — ряд 0 (на INSET внутрь рукава от края): на углах
    # между покоем и P30 (ключи смешиваются линейно) сжатая ластовица лежит
    # на самом рукаве у края, а не тонкой полосой над щелью у подмышки
    apx = (a + U.INSET * nrm - TT) / rr.TEX_K
    busy = rgba[..., 3] > 0
    cuff_raw = np.asarray(Image.open(os.path.join(PARTS, ST['bear'], f'cuff_{s}_mask.png'))) > 127
    cuff = cv2.dilate(cuff_raw.astype(np.uint8), np.ones((21, 21), np.uint8)) > 0     # подгибка — рубчик полосами
    # полоса у внутреннего края (доводка 01.12, `flatband.py`): ластовица
    # рисуется от расчищенного рукава; в картинку идёт только развёртка —
    # рукав покоя не меняется
    import flatband as FB
    flog = {}
    clean = FB.band_clean(rgba, s, g, a, cuff_raw, log=flog)
    out, dom = U.paint(clean, uv, wtri, KR - 1, U.SHIFT_PX, exclude=cuff, light=light)
    assert not (busy & (cv2.dilate(dom.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0)).any(), \
        'развёртка ластовицы легла на рисунок рукава'
    domain = cv2.dilate(dom.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0      # как в `underarm.paint`
    res = rgba.copy()
    res[domain] = out[domain]
    _, d_edge, _ = FB.edge_frame(rgba, a)
    yy_ = np.arange(H)[:, None] * np.ones((1, W))
    front = (rgba[..., 3] > 0.94) & (yy_ >= FB.SOLID_Y) & (d_edge >= 25) & ~cuff
    res, k_boost = FB.boost(res, dom, front)
    flog['boost'] = round(k_boost, 3)
    # накладка `sleeve_flat_<s>` (П2): треугольники переда ближе BAND_WU ед. к
    # краю (кроме круга шапки), рисунок — копия расчищенной полосы в пустом
    # месте той же картинки (сдвиг FLAT_SHIFT по x), прозрачность 0 в файле
    ov = FB.overlay(clean, s, g, a, nrm, cuff_raw)
    cen = vpx[tri].mean(1)
    ci = np.clip(np.round(cen).astype(int), 0, [W - 1, H - 1])
    A_px = (np.array(g['axis'][s], float) - TT) / rr.TEX_K
    in_cap = np.hypot(*(cen - A_px).T) * rr.TEX_K < g['r_cap'][s] + FB.CAP_PAD
    keep_t = (d_edge[ci[:, 1], ci[:, 0]] <= FB.BAND_WU) & ~in_cap & (cen[:, 1] >= FB.SOLID_Y)
    band = np.zeros((H, W), np.uint8)
    for t in tri[keep_t]:
        cv2.fillPoly(band, [np.round(vpx[t] * 16).astype(np.int32)], 1, shift=4)
    band = cv2.dilate(band, np.ones((9, 9), np.uint8)) > 0
    dx = FLAT_SHIFT[s]
    ys, xs = np.nonzero(band)
    assert xs.min() + dx >= 0 and xs.max() + dx < W, 'накладка вне картинки'
    dest = np.zeros((H, W), bool)
    dest[ys, xs + dx] = True
    assert not (cv2.dilate(dest.astype(np.uint8), np.ones((61, 61), np.uint8)).astype(bool) & (res[..., 3] > 0)).any(), \
        'копия полосы легла на рисунок рукава'
    res[ys, xs + dx] = ov[ys, xs]
    Image.fromarray(np.clip(np.round(res * 255), 0, 255).astype(np.uint8), 'RGBA').save(fn)
    flat = copy_subset(img, keep_t, f'sleeve_flat_{s}_img', nid)
    for v in flat.find('Mesh'):
        if v.tag in VERT_TAGS:
            v.set('u', f'{float(v.get("u", 0)) + dx / W:.8g}')
    flat.set('opacity', '0')
    ST.setdefault('flat_layers', {})[s] = flat
    flog.update(triangles=int(keep_t.sum()), texels=int(band.sum()))
    ST['stats'][f'sleeve_flat_{s}'] = flog
    # точки: столбец i — в своей точке ряда 0 (покой), uv — развёртка
    last = max(i for i, c in enumerate(mesh) if c.tag in VERT_TAGS)
    base = len(verts)
    for n, (ux, uy) in enumerate(uv):
        px, py = apx[col_pt[n // KR]]
        el = ET.Element('MeshVertex', {'u': f'{ux / W:.8g}', 'v': f'{uy / H:.8g}', 'x': f'{px - W / 2:.8g}',
                                       'y': f'{py - H / 2:.8g}', 'name': 'Component', 'id': nid()})
        ET.SubElement(el, 'Weight', {'indices': '1', 'name': 'Component', 'id': nid(), 'values': '255'})
        mesh.insert(last + 1 + n, el)
    # ластовица — ПОД передом (доводка 01.12): на 5–30° сжатая ластовица
    # уходит под перед (светлой нити вдоль края нет), кайму края переда на
    # подъёме закрывает накладка `sleeve_flat_<s>`; в покое ластовица
    # нулевой площади, порядок не виден. Первые GUSSET_OVER столбцов у угла
    # манжеты могут лечь поверх переда; сейчас 0 (вторая проверка 01.12:
    # светлая ластовица поверх нерасправленного переда давала на 12–25°
    # светлую плашку у угла левой манжеты и вспышку на 6→7°)
    over = np.arange(len(wtri)) < GUSSET_OVER * U.ROWS * 2
    tris = [int(i) for t in wtri[~over] + base for i in t] + [int(i) for t in tri for i in t] + \
        [int(i) for t in wtri[over] + base for i in t]
    mesh.set('triangleIndexBytes', _write_indices(tris))
    return dict(base=base, N=int(N), C=int(N), rows=int(KR - 1), reach=round(float(reach), 2), tilt=U.TILT[s],
                a=np.round(a, 5).tolist(), nrm=np.round(nrm, 6).tolist(), e0=[float(v) for v in e0],
                layout=np.round(lay.reshape(-1, 2), 5).tolist(), texels=int(dom.sum()))


def elbow_install(img, flat, s, ms, W, H, nid, emeta):
    """Локоть (`elbow.py`, замечание 02.12): деталь `elbow_<s>` из
    треугольников рукава (перед — за `elbow.B`, ластовица — за
    `elbow.B_GUSSET`) и её накладка `elbow_flat_<s>` из треугольников накладки
    полосы, с разрезом-вытачкой и подкладкой; те же картинка и uv,
    прозрачность 0 в файле (её ставят лестница и клип `aop_<s>_eoff`).
    Слагаемые и f вершин детали — в `emeta['derived']` (веса —
    `elbow.set_weights`, ключи формы — из целей исходных точек).
    → {имя детали: элемент}."""
    import elbow as E
    TT = np.array(rr.TEX_T, float)
    out = {}
    for tmpl, key in E.PARTS:
        src = img if key == 'sleeve' else flat
        mesh = src.find('Mesh')
        verts = [v for v in mesh if v.tag in VERT_TAGS]
        local = np.array([(float(v.get('x', 0)), float(v.get('y', 0))) for v in verts])
        uv = np.array([(float(v.get('u', 0)) * W, float(v.get('v', 0)) * H) for v in verts])
        tri = np.array(_read_indices(mesh.get('triangleIndexBytes')), np.int64).reshape(-1, 3)
        Q = (local + (W / 2, H / 2)) * rr.TEX_K + TT          # мир в покое (перед рукава — на месте)
        gus = np.zeros(len(Q), bool)
        if src is img:                                        # ластовица — в своей развёртке (рука поднята)
            n = ms['N'] * (ms['rows'] + 1)
            Q[ms['base']:ms['base'] + n] = np.array(ms['layout'], float).reshape(-1, 2)
            gus[ms['base']:ms['base'] + n] = True
        name = tmpl.format(s=s)
        V, T, contour, f = E.piece_mesh(s, Q, uv, local, tri, gus)
        el = copy.deepcopy(src)
        for e in el.iter():
            if 'id' in e.attrib:
                e.set('id', nid())
        el.set('name', name)
        el.set('opacity', '0')
        em = el.find('Mesh')
        for v in [v for v in em if v.tag in VERT_TAGS]:
            em.remove(v)
        order = [i for i in range(len(V)) if contour[i]] + [i for i in range(len(V)) if not contour[i]]
        remap = {o: k for k, o in enumerate(order)}
        for at, i in enumerate(order):
            lo, u_ = V[i][0], V[i][1]
            ve = ET.Element('ContourMeshVertex' if contour[i] else 'MeshVertex',
                            {'u': f'{u_[0] / W:.8g}', 'v': f'{u_[1] / H:.8g}', 'x': f'{lo[0]:.8g}',
                             'y': f'{lo[1]:.8g}', 'name': 'Component', 'id': nid()})
            ET.SubElement(ve, 'Weight', {'indices': '1', 'name': 'Component', 'id': nid(), 'values': '255'})
            em.insert(at, ve)
        em.set('triangleIndexBytes', _write_indices([remap[int(i)] for t in T for i in t]))
        emeta['derived'][name] = dict(src=src.get('name'), side=s,
                                      terms=[[[int(j), round(float(w), 9)] for j, w in V[i][2]] for i in order],
                                      f=[round(float(f[i]), 7) for i in order])
        out[name] = el
    return out


def elbow_cut_install(ab, B, s, layers, nid):
    """Срез рукава у локтя (`elbow.py`): фигура `elbow_cut_<s>` без заливки
    (многоугольник `elbow.cut_polygon` жёстко на `arm_<s>1`, в покое край за
    манжетой) в начале артборда и ClippingShape на неё у рукава и его
    накладки полосы. Край к локтю ставит клип `aop_<s>_cut`. → сводка."""
    import elbow as E
    sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
    import vec
    pts = E.cut_polygon(s)
    shape = vec.shape(E.cut_name(s), pts, bones=B, weights=lambda x, y: {f'arm_{s}1': 1.0}, pack=rr.pack,
                      next_id=nid, closed=True)
    ab.insert(0, shape)
    for img in layers:
        ET.SubElement(img, 'ClippingShape', {'sourceId': shape.get('id'), 'name': 'elbow_cut', 'id': nid()})
    return dict(shape=shape.get('id'), layers=[img.get('name') for img in layers],
                rest_far=[round(v, 2) for v in pts[0]])


# Угол кофты у подмышки (fix_boy 30.11, находка проверки А1: у P ступенька,
# полупрозрачный клин и точки фона на поднятой руке). У 31e1897 в углу P
# кофта нарисована полупрозрачной бухтой с крапинами (в покое за ней мех
# лапы, а сквозь неё — фон): покой обязан совпасть, поэтому в самой кофте
# бухта остаётся. Поверх кофты — слой `shirt_fill_<s>` (та же сетка и веса,
# свой рисунок): сплошная ткань кофты до контура бока C_s в круге FILL_R
# у P. Прозрачность — `checks.fill_law(θ)`: 0 до 3,5° (утверждённые клипы —
# до 3,4°), 1 с 4,5° (приложение, `_resolveArms`, этап А2); «хвост» угла
# рукава `sleeve_tail_<s>` — наоборот.
FILL_R = 16.0            # ед.
GUSSET_OVER = 0          # столбцов ластовицы у угла манжеты — поверх переда (было 8 ≈ 24 ед.)
FLAT_SHIFT = {'l': 400, 'r': -400}   # px: копия полосы накладки — в пустом месте картинки рукава


def shirt_fill_texture(shirt, W, H):
    """Рисунок слоя угла: где кофта у P прозрачнее контура C_s — ткань
    соседней сплошной кофты, прозрачность до сплошной в сумме с кофтой.
    → {сторона: RGBA 0..1}, {сторона: маска зоны}."""
    from scipy import ndimage
    a_s = shirt[..., 3]
    out, zones = {}, {}
    for s in SIDES:
        inside, wx, wy = body_side(s, H, W)
        Px, Py = ST['g']['P'][s]
        zone = np.hypot(wx - Px, wy - Py) <= FILL_R
        dist = np.hypot(wx - Px, wy - Py)
        target = ndimage.gaussian_filter((inside & zone).astype(np.float64), 0.8)
        target *= np.clip((FILL_R - dist) / 3.0, 0, 1)                         # к краю круга — на нет
        a_f = np.clip((target - a_s) / np.maximum(1 - a_s, 1e-3), 0, 1)
        a_f[target <= a_s + 1 / 255] = 0
        # цвет — расправленная кофта (`knit.flatten`: без запечённой тени руки
        # и лапы, своя вязка), и в круге она лежит и поверх сплошной кофты:
        # серое пятно от лапы и тёмная выемка у P уходят вместе с лапой
        # (как `shirt_flat`, только сразу); к краю круга — плавно на нет
        import knit
        k = 1 / rr.TEX_K
        flat = knit.flatten(shirt, {s: [(float((Px - rr.TEX_T[0]) * k), float((Py - rr.TEX_T[1]) * k),
                                         FILL_R * 1.4 * k, FILL_R * 1.4 * k)]})[s]
        solid = (a_s > 0.97) & inside
        _, (iy, ix) = ndimage.distance_transform_edt(~solid, return_indices=True)
        col = np.where((flat[..., 3] > 0.05)[..., None], flat[..., :3],
                       np.where((a_s > 0.1)[..., None], shirt[..., :3], shirt[iy, ix, :3]))
        cover = target * np.clip((FILL_R - dist) / 6.0, 0, 1)                    # своя ткань поверх — мягко к краю
        a_f = np.maximum(a_f, cover * (a_s > 0.5))
        rgba = np.zeros((H, W, 4))
        rgba[..., :3] = col
        rgba[..., 3] = a_f
        rgba[a_f <= 0] = 0
        out[s] = rgba
        zones[s] = a_f > 0
    return out, zones


# --- покой: композит 31e1897 до уровня, вязка скрытого — своя ------------------------------
def _rgba(path):
    return np.asarray(Image.open(path).convert('RGBA'))


def _over(top, bot):
    """Премультиплированное «поверх» (…×4)."""
    return top + (1 - top[..., 3:4]) * bot


def _pm(rgba):
    return np.concatenate([rgba[..., :3] * rgba[..., 3:4], rgba[..., 3:4]], -1)


def _straight(pm):
    a = pm[..., 3:4]
    return np.concatenate([np.where(a > 1e-6, pm[..., :3] / np.maximum(a, 1e-6), 0), a], -1)


def arm_sd(s, H, W):
    """Знаковое расстояние (px холста) до края области руки R = круг шапки ∪
    полуплоскость за осью (как `parts.arm_field`): > 0 — рука."""
    g = ST['g']
    yy, xx = np.mgrid[0:H, 0:W]
    wx, wy = rr.TEX_K * (xx + 0.5) + rr.TEX_T[0], rr.TEX_K * (yy + 0.5) + rr.TEX_T[1]
    A, u, r = np.array(g['axis'][s], float), np.array(g['arm_dir'][s], float), g['r_cap'][s]
    sd = np.maximum(r - np.hypot(wx - A[0], wy - A[1]), (wx - A[0]) * u[0] + (wy - A[1]) * u[1])
    return sd / rr.TEX_K


def body_side(s, H, W):
    """Пиксели по ту сторону контура бока C_s, что тело (внутри кофты)."""
    C = np.array(ST['g']['C'][s], float)
    yy, xx = np.mgrid[0:H, 0:W]
    wx, wy = rr.TEX_K * (xx + 0.5) + rr.TEX_T[0], rr.TEX_K * (yy + 0.5) + rr.TEX_T[1]
    order = np.argsort(C[:, 1])
    cx = np.interp(wy, C[order, 1], C[order, 0], left=np.nan, right=np.nan)
    inside = (wx > cx) if s == 'l' else (wx < cx)
    return np.where(np.isnan(cx), False, inside), wx, wy


def old_mesh_px(ref_project, name, W, H):
    """Сетка слоя `name` у 31e1897: точки (px текстуры) и треугольники."""
    root = ET.parse(os.path.join(ref_project, 'scene.rml')).getroot()
    img = next(e for e in root.iter('Image') if e.get('name') == name)
    _, xy, tri = mesh_px(img.find('Mesh'), W, H)
    return xy, tri


def boundary_edges(tri):
    cnt = {}
    for t in tri:
        for a_, c_ in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            k = (min(a_, c_), max(a_, c_))
            cnt[k] = cnt.get(k, 0) + 1
    return [k for k, n in cnt.items() if n == 1]


REST_TOL = 0.5 / 255     # покой: премультиплированный композит тела против 31e1897
BODY_OLD = ['shirt_img', 'sleeve_left_img', 'sleeve_right_img', 'paw_left_img', 'paw_right_img']


def rest_pass(project, root, byname, src, W, H):
    """Картинки шага А1 → картинки сборки, чтобы покой совпал с 31e1897 не
    только в центрах текселей, но и при любой выборке (телефон, стенд,
    `rive --screenshot`), и чтобы скрытое было своей вязкой без заплаток
    (fix_boy 30.11, находки проверки А1):

    1. Лапа: новый мех — только под рукавом (как было).
    2. Рукав: где у шва реглана рука кончается (край области R), прозрачность
       рукава — прежняя ткань ещё 3 px за краем: край рисует сетка (как
       наружный край прежней сетки), а не обрезанная по пикселям альфа.
       «Хвост» угла рукава у P по ту сторону контура бока (складка на боку,
       которую прежний рукав рисовал поверх кофты) — в кофту: при подъёме он
       остаётся на боку, а не висит «зубом» с щелью.
    3. Кофта: всё, что в покое лежит под рукавом (бок до C_s, плечо под
       шапкой, след прежнего края рукава), — заново лоскутами своей
       видимой ткани (`knit.quilt`), свет — продолжение своего; край бока в
       скрытом — гладкий. Где кофта видна мимо рукава (сквозь край
       капюшона, головы, у подола) и отличается от прежней — прежние
       тексели; за краем сетки — тоже прежние (выборка у края та же).
    4. Рукав поверх изменённой кофты: цвет рукава подбирается так, чтобы
       рукав + тень кромки + лапа + новая кофта дали ровно прежний композит
       тела (премультиплированный, без фона): рукав пропускает 1–2 %, и
       вязка под ним иначе была бы видна на 2–6 уровней.
    Возвращает отчёт; ST — маски для сеток (`ext` — добавка, скрытая в
    покое)."""
    import checks
    import knit
    import render
    from scipy import ndimage
    ref_proj = checks.ref_project()
    ref = render.load(ref_proj)
    g = ST['g']
    rep = {}

    def tex(name):
        return np.asarray(ref.texture(ref.find(name)), np.float64) / 255
    old = {n: tex(n) for n in BODY_OLD}
    cov = {n: render.coverage(ref, n) >= 0 for n in BODY_OLD[:3]}
    T_old = render.render(ref, only=BODY_OLD, premultiplied=True).astype(np.float64)
    t_head = 1 - render.render(ref, only=checks.layers_above(ref, 'sleeve_left_img'),
                               premultiplied=True)[..., 3].astype(np.float64)
    assets = {a_.get('id'): a_ for a_ in root.iter('ImageAsset')}

    def fn(name):
        return os.path.join(project, assets[byname[name].get('assetId')].get('file'))

    def load(f):
        return np.asarray(Image.open(os.path.join(src, f)).convert('RGBA'), np.float64) / 255
    shirt = load('shirt.png')
    sleeve = {s: load(f'sleeve_{NAME[s]}.png') for s in SIDES}
    paw = {s: load(f'paw_{NAME[s]}.png') for s in SIDES}
    shade = {s: load(f'hood_shade_{s}.png') for s in SIDES}
    sd = {s: arm_sd(s, H, W) for s in SIDES}
    side_of = np.zeros((H, W), bool)
    side_of[:, :W // 2] = True                        # левая половина холста — левая рука

    def under(s):
        """Прежний композит тела без лапы и тени кромки над ним: то, что
        должны дать рукав и кофта (лапа и тень лежат сверху)."""
        P, Sh = _pm(paw[s]), _pm(shade[s])
        V = (T_old - P) / np.maximum(1 - P[..., 3:4], 1e-6)
        return np.clip((V - Sh) / np.maximum(1 - Sh[..., 3:4], 1e-6), 0, 1)

    # 1. лапа: новый мех плотнее прежнего — только под рукавом
    for s in SIDES:
        vis = (1 - sleeve[s][..., 3]) >= 0.025
        diff = vis & (paw[s][..., 3] > old[f'paw_{NAME[s]}_img'][..., 3] + 1 / 255)
        paw[s][diff] = old[f'paw_{NAME[s]}_img'][diff]
        rep[f'paw_{s}_restored'] = int(diff.sum())

    # 2. рукав: область рисования (как будет у сетки), край у шва — сеткой
    drawn = {}
    ext = {}
    carry = np.zeros((H, W), bool)       # кофта несёт прежний композит (полоса реглана, хвост угла)
    for s in SIDES:
        S = sleeve[s]
        O = old[f'sleeve_{NAME[s]}_img']
        oc = cov[f'sleeve_{NAME[s]}_img']
        band = (sd[s] > -3) & (sd[s] < 2.5) & oc
        S[band, :3] = np.where(S[band, 3:4] > 1e-3, S[band, :3], O[band, :3])
        S[band, 3] = np.maximum(S[band, 3], O[band, 3])
        # под краем руки и сразу за ним кофта — прежний пиксель покоя (вместо
        # «вычтенной» руки шага А1): на подъёме открывается ровная полоса шва
        shirt[band] = _straight(under(s))[band]
        # добавка (шапка под капюшоном): только где в покое её не видно
        # (край добавки — там, где капюшон не пропускает и 0,4 %: её контур
        # в сетке — по растру, и в видимом месте сдвиг на пиксель был бы виден)
        a1 = cv2.dilate((S[..., 3] > 0).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        e0 = a1 & ~oc & (t_head < 0.004) & (sd[s] >= 0)
        ext[s] = (cv2.dilate(e0.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0) & ~oc & (sd[s] >= 0)
        drawn[s] = (oc | ext[s]) & (sd[s] >= 0)
        # хвост угла у P по ту сторону контура бока — в кофту
        inside, wx, wy = body_side(s, H, W)
        Px, Py = g['P'][s]
        wedge = drawn[s] & inside & (np.hypot(wx - Px, wy - Py) <= 35) & (wy >= Py - 12) & (S[..., 3] > 0)
        wedge &= paw[s][..., 3] < 0.02                  # над лапой — манжета, её не трогаем
        # «хвост» остаётся в рукаве: свой слой `sleeve_tail_<s>` (прежние веса и
        # край — покой и дыхание прежние); это складка рукава на боку — на
        # подъёме (3,5–4,5°, пока бок идёт за рукой) она гаснет, под ней —
        # своя кофта (скрытая зона). Край маски гладкий (по нему режется сетка)
        wedge = (ndimage.gaussian_filter(wedge.astype(np.float64), 1.5) > 0.5) & drawn[s] & (S[..., 3] > 0)
        ST.setdefault('wedge', {})[s] = wedge
        rep[f'sleeve_{s}_wedge_px'] = int(wedge.sum())
        # вне области рисования — прежние тексели (выборка у края как была)
        outside = ~drawn[s] & ~band
        S[outside] = O[outside]

    # где прежний рукав рисовал, а новый — нет (полоса реглана за краем R),
    # кофта показывает прежний композит тела (рукав над прежней кофтой)
    for s in SIDES:
        sel = cov[f'sleeve_{NAME[s]}_img'] & ~drawn[s] & (old[f'sleeve_{NAME[s]}_img'][..., 3] > 0)
        sel &= (side_of if s == 'l' else ~side_of)
        shirt[sel] = _straight(under(s))[sel]
        carry |= sel
        rep[f'shirt_band_{s}_px'] = int(sel.sum())

    # что видно на кофте в покое (над ней: рукава в своей области, лапы, голова)
    t_up = t_head.copy()
    for s in SIDES:
        t_up *= 1 - sleeve[s][..., 3] * drawn[s]
        t_up *= 1 - paw[s][..., 3]
    under_sleeve = np.zeros((H, W), bool)
    for s in SIDES:
        under_sleeve |= drawn[s] & (sleeve[s][..., 3] >= 0.95) & (sd[s] >= 3)

    # у края рукава (2,5 px внутрь, кроме шва реглана) кофта — прежняя, если
    # прежняя там была: край рукава на телефоне смешивает его с тем, что под
    # ним, и там должно быть прежнее
    from scipy import ndimage
    edge_strip = np.zeros((H, W), bool)
    for s in SIDES:
        din = ndimage.distance_transform_edt(drawn[s])
        edge_strip |= drawn[s] & (din <= 2.5) & (sd[s] >= 2.5)
    keep_old = edge_strip & (old['shirt_img'][..., 3] > 0.9) & ~carry     # полупрозрачный прежний край (зазубрина у P) — нет
    shirt[keep_old] = old['shirt_img'][keep_old]
    rep['shirt_edge_strip_old_px'] = int(keep_old.sum())

    # 3. кофта: скрытое под рукавом — лоскутами своей ткани
    sa = shirt[..., 3]
    known = (sa > 0.97) & ~under_sleeve
    dom = under_sleeve & (sa > 0.5) & ~keep_old
    vis_src = (t_up > 0.5) & (old['shirt_img'][..., 3] > 0.97)
    excl = (np.abs(np.mgrid[0:H, 0:W][1] * rr.TEX_K + rr.TEX_T[0] - 516) < 45)   # планка, пуговицы
    srcm = knit.clean_source(old['shirt_img'][..., :3], old['shirt_img'][..., 3], vis_src, excl)
    lf, hf = knit.split(shirt[..., :3], sa > 0.97)
    hf_q, n = knit.quilt(hf, dom, knit.local_source(srcm, dom), seed=11, valid=known, cand=900)
    hf_q = knit.match_amplitude(hf_q, hf, known, dom)
    lf2 = knit.continue_light(lf, known, dom)
    level = float(np.median(sa[known]))
    shirt[dom, :3] = np.clip(lf2[dom] + hf_q[dom], 0, 1)
    shirt[dom, 3] = level
    rep['shirt_quilted_px'] = int(dom.sum())
    rep['shirt_quilt_patches'] = n
    # край кофты в скрытом (под рукавом, под лапой) — гладкий: закрытие и
    # открытие кругом 3 px, мягкий край σ 1 px, как у прежней ткани
    hidden = under_sleeve | ((t_up < 0.03) & (t_head >= 0.03))
    hidden &= ~keep_old
    sa = shirt[..., 3]
    m = sa >= 0.5
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    ms = cv2.morphologyEx(cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_CLOSE, k), cv2.MORPH_OPEN, k) > 0
    soft = ndimage.gaussian_filter(ms.astype(np.float64), 1.0) * level
    near = ndimage.distance_transform_edt(ms) <= 3
    near &= ndimage.distance_transform_edt(~ms) <= 3
    zone = hidden & (near | (ms != m))
    grow = zone & (sa < 0.5) & (soft > 0.5 * level)
    if grow.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~m, return_indices=True)
        shirt[grow, :3] = shirt[iy[grow], ix[grow], :3]
    shirt[zone, 3] = soft[zone]
    rep['shirt_edge_smoothed_px'] = int(zone.sum())

    # под полупрозрачным краем «хвоста» угла — прежняя кофта (покой там —
    # прежний «хвост» над прежней кофтой, плотность та же)
    for s in SIDES:
        wm = ST.get('wedge', {}).get(s)
        if wm is not None:
            soft = cv2.dilate(wm.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
            soft &= sleeve[s][..., 3] < 0.97
            shirt[soft] = old['shirt_img'][soft]
            rep[f'shirt_under_tail_edge_old_{s}_px'] = int(soft.sum())

    # под подкладкой капюшона (середина, где руки кофту не открывают) —
    # прежняя ткань: подкладка — картинка без сетки, `rive --screenshot` её не
    # рисует, и там видна кофта; в приложении — та же, что у 31e1897
    lining = render.render(ref, only=['hood_lining_img'], premultiplied=True)[..., 3] > 0.01
    xs_art = np.mgrid[0:H, 0:W][1] * rr.TEX_K + rr.TEX_T[0]
    ys_art = np.mgrid[0:H, 0:W][0] * rr.TEX_K + rr.TEX_T[1]
    lin_zone = lining & ((np.abs(xs_art - 517) < 150) | (ys_art < 515))    # и новых треугольников там нет
    lin = lin_zone & ~carry
    for s in SIDES:
        lin &= ~drawn[s]
    shirt[lin] = old['shirt_img'][lin]
    rep['shirt_under_lining_old_px'] = int(lin.sum())

    # кофта рисуется: прежняя сетка + добавка, скрытая в покое
    oc = cov['shirt_img']
    a1 = cv2.dilate((shirt[..., 3] > 0).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    # то, что кофта несёт за краем прежней кофты (полоса реглана, хвост угла),
    # рисует сама кофта (добавка сетки): отдельный слой на треугольниках
    # прежнего рукава повторил бы край точнее, но на стыке двух картинок при
    # выборке не по текселям — щель в волос (проверено 30.11), а это хуже
    carry_out = carry & ~oc
    ST['shirt_ext'] = (a1 & ~oc & ((t_up < 0.03) | under_sleeve) & ~lin_zone) | carry_out
    shirt_drawn = oc | ST['shirt_ext']
    # за краем рисования — прежние тексели
    shirt[~shirt_drawn] = old['shirt_img'][~shirt_drawn]

    def body_new():
        """Композит тела в порядке (А): тень кромки (в `paws_top`, над рукой)
        > рукав > лапа (рукав над лапой, как у 31e1897) > кофта."""
        out = _pm(shirt) * shirt_drawn[..., None]
        for s in SIDES:
            S1 = _pm(sleeve[s]) * drawn[s][..., None]
            body_s = _over(_pm(shade[s]), _over(S1, _over(_pm(paw[s]), out)))
            sel = side_of if s == 'l' else ~side_of
            out = np.where(sel[..., None], body_s, out)
        return out

    # видимая кофта мимо рукава отличается от прежней — прежние тексели
    for _ in range(2):
        Bn = body_new()
        bad = (np.abs(Bn - T_old).max(-1) * t_head > REST_TOL)
        no_sleeve = np.ones((H, W), bool)
        for s in SIDES:
            no_sleeve &= ~(drawn[s] & (sleeve[s][..., 3] > 0.01))
        fix = bad & no_sleeve & shirt_drawn
        for s in SIDES:                                   # ровно прежний композит (без лапы и тени)
            fs = fix & (side_of if s == 'l' else ~side_of)
            shirt[fs] = _straight(under(s))[fs]
        rep.setdefault('shirt_restored_visible', 0)
        rep['shirt_restored_visible'] += int(fix.sum())

    # где прежнее тело было пусто, рукав не рисует, а кофта видна (в т.ч.
    # краем, выращенным при сглаживании) — пусто и у кофты
    for s in SIDES:
        sel = (side_of if s == 'l' else ~side_of) & (under(s)[..., 3] < 1 / 255) & ~drawn[s] & (t_head > 0.002)
        sel &= shirt[..., 3] > 0
        shirt[sel, 3] = 0
        rep[f'shirt_empty_{s}_px'] = int(sel.sum())

    # 4. цвет рукава поверх изменённой кофты — под прежний композит
    S0 = _pm(shirt) * shirt_drawn[..., None]
    for s in SIDES:
        S = sleeve[s]
        sel_side = side_of if s == 'l' else ~side_of
        P, Sh = _pm(paw[s]), _pm(shade[s])
        a_ = S[..., 3:4]
        # (А): Sh ⊕ S1 ⊕ P ⊕ S0 = T_old → S1 ⊕ (P ⊕ S0) = T_old ⊖ Sh
        U = (T_old - Sh) / np.maximum(1 - Sh[..., 3:4], 1e-6)
        S1rgb = U[..., :3] - (1 - a_) * _over(P, S0)[..., :3]
        solve = (drawn[s] | ((sd[s] > -3) & cov[f'sleeve_{NAME[s]}_img'])) & (a_[..., 0] > 0.01) & sel_side
        solve &= (P[..., 3] < 0.995)
        col = np.clip(S1rgb / np.maximum(a_, 1e-6), 0, 1)
        S[solve, :3] = col[solve]
        rep[f'sleeve_{s}_solved_px'] = int(solve.sum())
    Bn = body_new()
    d = np.abs(Bn[..., :3] - T_old[..., :3]).max(-1) * t_head
    da = (Bn[..., 3] - T_old[..., 3]) * t_head
    rep['rest_body_rgb_pm_max'] = round(float(d.max() * 255), 3)
    rep['rest_body_rgb_pm_over_0.5'] = int((d > REST_TOL).sum())
    # прозрачность: где прежний покой был одним слоем ткани (α 0,988, сквозь
    # неё 1,2 % фона), а теперь под рукавом кофта — композит плотнее на
    # долю, которую пропускал прежний рукав; это нельзя убрать, не сделав
    # кофту под рукой прозрачной (тогда на подъёме дыра)
    rep['rest_body_alpha_max_up'] = round(float(da.max() * 255), 3)
    rep['rest_body_alpha_max_down'] = round(float(-da.min() * 255), 3)
    rep['rest_body_alpha_over_0.5'] = int((np.abs(da) > REST_TOL).sum())
    ST['rest_residual'] = d
    if ST.get('dbg'):
        ST['dbg_masks'] = dict(carry=carry, shirt_drawn=shirt_drawn, drawn_l=drawn['l'], drawn_r=drawn['r'], dom=dom,
                               under_sleeve=under_sleeve, edge_strip=edge_strip, T_old=T_old, Bn=Bn,
                               ext_l=ext['l'])
    ST['rest_residual_alpha'] = da

    def save(name, rgba):
        Image.fromarray(np.clip(np.round(rgba * 255), 0, 255).astype(np.uint8), 'RGBA').save(fn(name))
    rep['shirt_carry_px'] = int(carry_out.sum())
    save('shirt_img', shirt)
    for s in SIDES:
        save(f'sleeve_{NAME[s]}_img', sleeve[s])
        save(f'paw_{NAME[s]}_img', paw[s])
    ST['sleeve_drawn'] = drawn
    ST['sleeve_ext'] = ext
    ST['sleeve_sd'] = sd
    ST['ref_project'] = ref_proj
    return rep


# --- хук сборки -----------------------------------------------------------------------------
def hook(ctx):
    """После лица v2, до дорисовки, весов и клипов (rr.HOOKS)."""
    project, root, ab, byname, nid = ctx['project'], ctx['root'], ctx['ab'], ctx['byname'], ctx['next_id']
    bear, g = ST['bear'], ST['g']
    stats = ST['stats']
    src = os.path.join(PARTS, bear)
    assets = {a.get('id'): a for a in root.iter('ImageAsset')}
    parent = {c: p for p in root.iter() for c in p}
    W, H = 1333, 2000
    stats['rest_pass'] = rest_pass(project, root, byname, src, W, H)
    stats['paw_plug'] = paw_plug_install(project, root, byname, nid)
    stats['side_frames'] = side_frames(ab, ctx['B'])

    def tex_alpha(fn):
        return np.asarray(Image.open(os.path.join(project, fn)).convert('RGBA'))[..., 3]

    # рукава: сетка заново, с линией манжеты (подгибка + 20 ед.: ряд точек для
    # ключей формы и слоёв света этапов Б–В)
    sleeves = {}
    for s in SIDES:
        img = byname[f'sleeve_{NAME[s]}_img']
        alpha = tex_alpha(f'bear_sleeve_{NAME[s]}.png')
        cm = np.asarray(Image.open(os.path.join(src, f'cuff_{s}_mask.png'))) > 127
        cut = cuff_cut(cm, alpha, s)
        V, T, contour = sleeve_mesh(s, cut, f'sleeve_{NAME[s]}_img', W, H)
        n = set_mesh(img.find('Mesh'), V, T, contour, W, H, nid)
        stats[f'sleeve_{s}_mesh'] = dict(vertices=n[0], triangles=n[1])
        sleeves[s] = img
        wm = ST.get('wedge', {}).get(s)
        if wm is not None and wm.any():               # «хвост» угла — свой слой (перенос)
            _, vxy, vtri = mesh_px(img.find('Mesh'), W, H)
            cen = vxy[vtri].mean(1)
            keep = wm[np.clip(np.round(cen[:, 1]).astype(int), 0, H - 1), np.clip(np.round(cen[:, 0]).astype(int), 0, W - 1)]
            tail = split_off(img, keep, f'sleeve_tail_{s}_img', nid)
            pa = parent[img]
            pa.insert(list(pa).index(img) + 1, tail)
            stats[f'sleeve_tail_{s}_triangles'] = int(keep.sum())
    # ластовица подмышки (замечание 30.11, план п. 1.8): в той же сетке рукава
    meta = {}
    light = side_light(project, assets[byname['shirt_img'].get('assetId')].get('file'))
    for s in SIDES:
        img = sleeves[s]
        meta[s] = underarm_install(img, s, project, assets[img.get('assetId')].get('file'), W, H, nid, light[s])
        stats[f'underarm_{s}'] = dict(columns=meta[s]['N'], rows=meta[s]['rows'], reach=meta[s]['reach'],
                                      texels=meta[s]['texels'], light=np.round(light[s] * 255, 1).tolist())
    import underarm
    underarm.save_meta(project, meta)
    for s in SIDES:                           # накладка полосы — сразу над рукавом
        img = sleeves[s]
        pa = parent[img]
        pa.insert(list(pa).index(img), ST['flat_layers'][s])
    # локоть (замечание заказчика 02.12, `elbow.py`): деталь локтя и её
    # накладка — над накладкой полосы (первый в документе — сверху); рукав и
    # накладку обрезает фигура среза `elbow_cut_<s>` (в покое — за манжетой)
    import elbow
    emeta = dict(derived={})
    for s in SIDES:
        flat = ST['flat_layers'][s]
        parts = elbow_install(sleeves[s], flat, s, meta[s], W, H, nid, emeta)
        pa = parent[sleeves[s]]
        above = flat                          # сверху вниз: накладка детали, деталь
        for name in reversed(elbow.layers(s)):
            pa.insert(list(pa).index(above), parts[name])
            above = parts[name]
        cut = elbow_cut_install(ab, ctx['B'], s, (sleeves[s], flat), nid)
        stats[f'elbow_{s}'] = dict(vertices={n: len(emeta['derived'][n]['terms']) for n in elbow.layers(s)},
                                   cut=cut, center=[round(v, 2) for v in elbow.center_world(s)])
    elbow.save_meta(project, emeta)
    # кофта: добавка к прежней сетке
    shirt = byname['shirt_img']
    add = extend_mesh(shirt.find('Mesh'), tex_alpha('bear_shirt.png'), W, H, nid)
    stats['shirt_added'] = dict(vertices=add[0], triangles=add[1], outer=add[2])
    # угол кофты у подмышки: слой поверх кофты, та же сетка (треугольники у P)
    shirt_rgba = np.asarray(Image.open(os.path.join(project, assets[shirt.get('assetId')].get('file'))).convert('RGBA'),
                            np.float64) / 255
    fills, fzone = shirt_fill_texture(shirt_rgba, W, H)
    sp = parent[shirt]
    for i, s in enumerate(SIDES):
        fn = f'paws_shirt_fill_{s}.png'
        Image.fromarray(np.clip(np.round(fills[s] * 255), 0, 255).astype(np.uint8), 'RGBA').save(
            os.path.join(project, fn))
        asset = ET.SubElement(root, 'ImageAsset', {'file': fn, 'height': str(H), 'width': str(W),
                                                   'assetId': str(9900410 + i), 'name': fn[:-4], 'id': nid()})
        _, sxy, stri = mesh_px(shirt.find('Mesh'), W, H)
        near = cv2.dilate(fzone[s].astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
        Q = np.concatenate([sxy[stri], sxy[stri].mean(1, keepdims=True)], 1)
        keep = near[np.clip(np.round(Q[..., 1]).astype(int), 0, H - 1),
                    np.clip(np.round(Q[..., 0]).astype(int), 0, W - 1)].any(1)
        fill = copy_subset(shirt, keep, f'shirt_fill_{s}_img', nid)
        fill.set('assetId', asset.get('id'))
        fill.set('opacity', '0')
        sp.insert(list(sp).index(shirt), fill)                 # сразу над кофтой
        stats[f'shirt_fill_{s}'] = dict(triangles=int(keep.sum()), texels=int(fzone[s].sum()))

    # тени кромки: своя сетка на своей картинке, веса капюшона
    shades = {}
    for i, s in enumerate(SIDES):
        fn = f'paws_hood_shade_{s}.png'
        shutil.copy(os.path.join(src, f'hood_shade_{s}.png'), os.path.join(project, fn))
        asset = ET.SubElement(root, 'ImageAsset', {'file': fn, 'height': str(H), 'width': str(W),
                                                   'assetId': str(9900400 + i), 'name': fn[:-4], 'id': nid()})
        img = copy.deepcopy(sleeves[s])
        for c in img.findall('ClippingShape'):        # срез рукава у локтя тени не нужен
            img.remove(c)
        for el in img.iter():
            if 'id' in el.attrib:
                el.set('id', nid())
        img.set('assetId', asset.get('id'))
        img.set('name', f'hood_shade_{s}_img')
        a = tex_alpha(fn)
        m = cv2.dilate((a > 0).astype(np.uint8), np.ones((5, 5), np.uint8))
        polys = _contours(m, SHADE_EDGE, eps=0.8)
        verts, segs = [], []
        for p in polys:
            b = len(verts)
            verts += list(p)
            segs += [(b + k, b + (k + 1) % len(p)) for k in range(len(p))]
        t = triangle.triangulate({'vertices': np.array(verts), 'segments': np.array(segs)},
                                 f'pq28a{SHADE_AREA:.1f}Q')
        Vt, Tt = t['vertices'], t['triangles']
        cen = Vt[Tt].mean(1)
        Tt = Tt[m[np.clip(cen[:, 1].astype(int), 0, H - 1), np.clip(cen[:, 0].astype(int), 0, W - 1)] > 0]
        contour = np.zeros(len(Vt), bool)
        contour[:len(verts)] = True
        set_mesh(img.find('Mesh'), Vt, Tt, contour, W, H, nid)
        shades[s] = img
    # копия тени под руками (доводка 01.12, план п. 2.5 «На подъёме»): та же
    # картинка, сетка и веса капюшона; в файле прозрачность 0. На подъёме
    # тень переходит из слоя над рукой в копию под ней по силе P30 лестницы
    # (ключи прозрачности в `aop_<s>_<k>`, `arm_clips.write_aop`): на шапке
    # поднятого рукава тёмной «коробки» нет, а полоса кофты у кромки темнеет,
    # как в покое
    shade_lows = {}
    for s in SIDES:
        low = copy.deepcopy(shades[s])
        for el in low.iter():
            if 'id' in el.attrib:
                el.set('id', nid())
        low.set('name', f'hood_shade_low_{s}_img')
        low.set('opacity', '0')
        shade_lows[s] = low

    # отворот (п. 2.6, решение 30.11): треугольники капюшона ближе FLAP_REACH
    # ед. к рукаву покоя (по прозрачности капюшона и области рисования
    # рукава) — два слоя на тех же точках и той же картинке: `hood_flap_<s>`
    # над рукой (виден до θ_s) и `hood_low_<s>` на месте капюшона (с θ_s).
    # Треугольник берётся, если в зоне хоть одна его точка или центр: граница
    # не видна (видим один из двух одинаковых слоёв), сетка капюшона та же.
    hood = byname['hood_img']
    hm = hood.find('Mesh')
    hood_a = tex_alpha(assets[hood.get('assetId')].get('file')) > 0
    from scipy import ndimage
    flaps, lows = {}, {}
    for s in SIDES:
        far = ndimage.distance_transform_edt(~ST['sleeve_drawn'][s]) * rr.TEX_K
        zone = hood_a & (far <= FLAP_REACH)
        _, hxy, htri = mesh_px(hm, W, H)
        Q = np.concatenate([hxy[htri], hxy[htri].mean(1, keepdims=True)], 1)       # точки и центр
        qx = np.clip(np.round(Q[..., 0]).astype(int), 0, W - 1)
        qy = np.clip(np.round(Q[..., 1]).astype(int), 0, H - 1)
        keep = zone[qy, qx].any(1)
        flaps[s] = split_off(hood, keep, f'hood_flap_{s}_img', nid)
        low = copy.deepcopy(flaps[s])
        for el in low.iter():
            if 'id' in el.attrib:
                el.set('id', nid())
        low.set('name', f'hood_low_{s}_img')
        low.set('opacity', '0')
        lows[s] = low
        stats[f'hood_flap_{s}_triangles'] = int(keep.sum())
    hp = parent[hood]
    for s in SIDES:                           # сразу под капюшоном, в том же узле
        hp.insert(list(hp).index(hood) + 1, lows[s])

    # порядок отрисовки (первый в документе — сверху):
    # отворот > тени > рука слева > рука справа > голова > …
    names = {}
    for e in ab.iter():
        if e.get('name'):
            names.setdefault(e.get('name'), e)
    arm = {s: names[f'root_arm_{NAME[s]}'] for s in SIDES}
    head = names['root_body']
    body = parent[head]                       # узел `root` (бывшая корневая кость)
    assert parent[arm['l']] is body and parent[arm['r']] is body

    def node(name):
        return ET.Element('Node', {'x': '0', 'y': '0', 'name': name, 'id': nid()})
    for s in SIDES:
        body.remove(arm[s])
    at = list(body).index(head)
    top = node('paws_top')
    for s in SIDES:
        top.append(flaps[s])
    for s in SIDES:
        top.append(shades[s])
    body.insert(at, top)
    body.insert(at + 1, arm['l'])
    body.insert(at + 2, arm['r'])
    under = node('paws_under')                # копии теней: под руками, над головой и кофтой
    for s in SIDES:
        under.append(shade_lows[s])
    body.insert(at + 3, under)
    print('лапки:', json.dumps(stats, ensure_ascii=False))
