"""Риг поднятых лапок мальчика (`docs/paws/plan.md`, разд. 2 и 3: Р2–Р5),
шаг А1 — локальные слои без генерации.

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py                        # без лапок: bear_boy_v3.riv байт в байт 31e1897
    PAWS=1 PYTHONHASHSEED=0 python3 tool/rive/face_v2.py                 # вариант Б → build/paws/bear_boy_v3_paws_b.riv
    PAWS=1 PAWS_VARIANT=A PYTHONHASHSEED=0 python3 tool/rive/face_v2.py  # вариант А → build/paws/bear_boy_v3_paws_a.riv

Лапки — только по явному PAWS=1, и файл кладётся не в `assets/rive/`
(приложение его не берёт), пока вариант и вид не утвердил заказчик (шаг
А3, п. 1.6). Файл пишется, только если прошли все проверки Р8
(`checks.py`; эталон — PAWS_REF или кэш сборки 31e1897, собирается сам);
PAWS_CHECKS=0 — без проверок, файл остаётся во временной папке.
Вариант А не проходит `flap` (в утверждённых клипах рука выходит на
капюшон вне круга отворота) — по п. 1.6.2 плана основной путь Б.

Включает `face_v2.main` (мальчик, лицо v2, `rr.PAWS`); прежние сборщики и
девочка этот модуль не трогают. Что делается поверх рига 31e1897:

- **Кости (Р4).** Новых нет. Переносятся только хвост `clav_*` и голова
  `arm_*1` — в новую ось плеча (`geometry.json`: (358, 548) и (669, 546)).
  Кисть, `side_*` и остальные суставы на месте.
- **Слои (Р1).** Кофта, расправленная кофта, рукава и лапы — картинки шага
  А1 (`assets_src/rive/paws/boy/`, `tool/paws/parts.py`) вместо прежних.
  `underpaint` и `crease.flatten` для них не запускаются: дорисовка под
  капюшоном и расправленная ткань уже внутри картинок.
- **Сетки (Р2).** Рукав — заново по прозрачности новой картинки (Triangle,
  300–400 точек), с линией манжеты внутри (подгибка + 20 ед.): манжета
  варианта Б — ровно её треугольники. Кофта — прежние точки и треугольники
  целиком, новые треугольники только в добавке (плечо, полоса реглана, бок
  до C_s), сшиты по краю прежней сетки без новых точек на нём. Отворот (А) —
  треугольники самого капюшона в зоне Z_s (сетка капюшона там сгущена
  делением рёбер — покой тот же), манжета (Б) — треугольники рукава:
  ПЕРЕНОС, а не копия — из своей сетки они убираются. Тень кромки —
  своя сетка на картинке `hood_shade_<s>` с весами капюшона.
- **Веса (Р5).** Рукав: шапка и рукав до 60 % длины — целиком `arm_*1`,
  дальше к `arm_*2` / `arm_*3`; в 35 ед. от угла подмышки — плавно к
  `side_*`; не больше двух костей на точку; ни головы, ни капюшона, ни
  груди. Кофта — `torso_weights` + доля `clav_*` вместо прежней доли руки
  (тот же профиль у шва: дыхание прежнее, костей руки в кофте нет) +
  прежний `side_*` на боку. Отворот и тень — веса капюшона в той же точке
  (`weights_for('hood_img', …)`: шов с кофтой, кромка у лица, `SEAMS`),
  манжета — веса рукава.
- **Швы.** В строках плеча `SEAMS` из слоёв убран только рукав (сварка
  капюшона с кофтой осталась, отворот варится как капюшон); строки
  подмышек удалены.
- **Порядок (Р3), постоянный, без ключей.** А: отворот > тени > рукав и лапа
  слева > справа > голова и капюшон > сердце > кофта. Б: манжета и лапа
  слева > справа > голова > тени > рукав слева > рукав справа > сердце >
  кофта. В покое рука головы и капюшона не касается — вид прежний.
- **Кухня и кровать.** `BODY_IMAGES` пополнены манжетами и тенями —
  `pose_body_off` прячет их вместе с телом; отворот не прячется (это
  капюшон).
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
OUT = {'A': os.path.join(ROOT, 'build/paws/bear_boy_v3_paws_a.riv'),
       'B': os.path.join(ROOT, 'build/paws/bear_boy_v3_paws_b.riv')}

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
FLAP_EDGE = 1.6          # у дуги отворота рёбра капюшона не длиннее, ед. (сгущение делением)

ST = {}                  # bear, variant, g (геометрия), project, stats


def variant_from_env():
    v = os.environ.get('PAWS_VARIANT', 'B').strip().upper() or 'B'
    if v not in OUT:
        raise SystemExit(f'PAWS_VARIANT={v}: бывает A или B')
    return v


def build(run):
    """run(out) собирает .riv во временный файл; потом проверки Р8
    (`checks.py`) — и только если прошли все, файл кладётся в assets.
    PAWS_CHECKS=0 — без проверок, файл остаётся во временной папке."""
    import tempfile
    tmp = os.path.join(tempfile.mkdtemp(prefix='paws_out_'), os.path.basename(OUT[ST['variant']]))
    run(tmp)
    if os.environ.get('PAWS_CHECKS', '1') == '0':
        print('лапки: без проверок, файл —', tmp, '; проект —', ST['project'])
        return tmp
    import checks
    checks.run(ST['project'], tmp, ST['variant'])    # не прошла любая — SystemExit
    os.makedirs(os.path.dirname(OUT[ST['variant']]), exist_ok=True)
    shutil.copy(tmp, OUT[ST['variant']])
    print('лапки: проверки прошли, готово:', OUT[ST['variant']])
    return OUT[ST['variant']]


# --- установка в риг ----------------------------------------------------------------------
def install(variant='A', bear='boy'):
    assert bear == 'boy', 'девочка — свой шаг'
    assert rr.PAWS, 'лапки — только при rr.PAWS (лицо v2)'
    ST.update(bear=bear, variant=variant, g=GEOMETRY[bear], stats={})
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
    rr.CHAIN[:] = chain
    # швы: строки плеча (капюшон + кофта + рукав) — как были: рукав у
    # нижнего угла капюшона ходит с ним, как в 31e1897 (дыхание, осмотр,
    # эмоции); при подъёме его ставят ключи формы. Строки подмышек (кофта +
    # рукав) — долой: рука отходит от бока, кофта берёт долю `side_*`.
    seams = []
    ARMPIT_LINES.clear()
    for line, members, reps in rr.SEAMS:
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

    def weights_for(layer, x, y, B):
        if layer.startswith(('hood_img', 'hood_flap_')) and _key((x, y)) in REFINED:
            w = {}                                      # точка сгущения: доли прежних точек
            for (px, py), c in REFINED[_key((x, y))]:
                for b, v in wf0('hood_img', px, py, B).items():
                    w[b] = w.get(b, 0) + v * c
            return {b: v for b, v in w.items() if v > 1e-4}
        if layer.startswith(('hood_flap_', 'hood_shade_')):
            return wf0('hood_img', x, y, B)             # тот же капюшон в той же точке
        if layer.startswith('cuff_'):
            return sleeve_merge(layer[5], x, y, wf0(f'sleeve_{NAME[layer[5]]}_img', x, y, B))
        if layer in SLEEVES:
            return sleeve_merge(SLEEVES[layer], x, y, wf0(layer, x, y, B))
        return wf0(layer, x, y, B)

    def _weights_for(layer, x, y, B):
        if layer in SHIRTS:
            return shirt_weights(x, y, B)
        if layer in SLEEVES:
            return sleeve_weights(SLEEVES[layer], x, y, B)
        return wfi0(layer, x, y, B)
    rr.weights_for = weights_for
    rr._weights_for = _weights_for
    # кухня и кровать: манжеты и тени гаснут с телом (отворот — это капюшон)
    extra = tuple(f'hood_shade_{s}_img' for s in SIDES)
    if variant == 'B':
        extra += tuple(f'cuff_{s}_img' for s in SIDES)
    rr.BODY_IMAGES = rr.BODY_IMAGES + extra
    # слои — свои картинки; дорисовка под капюшоном уже внутри. Кофта без
    # тени руки (`shirt_flat_*`) — заново от кофты сборки (`rest_pass`
    # перешивает скрытое), зоны шага А1, мелкая фактура в тени — лоскутами
    # своей ткани (`knit.flatten`), а не плиткой 48×48
    underpaint.build = lambda project, root, byname: 0
    zones = json.load(open(os.path.join(PARTS, bear, 'parts.json'), encoding='utf-8'))['shirt_flat']['zones']

    def flatten(rgba):
        import knit
        return knit.flatten(rgba, {s: [tuple(z) for z in zones[s]] for s in SIDES})
    crease.flatten = flatten
    rr.HOOKS.append(hook)
    main0 = rr.main

    def main(project):
        ST['project'] = project
        return main0(project)
    rr.main = main


# --- веса -----------------------------------------------------------------------------------
ARMPIT_LINES = []        # прежние строки `SEAMS` подмышек (кофта + рукав) — для кофты
ARMPIT_WELD = 1.0        # доля прежней сварки подмышки (1 — как была)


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


def shirt_weights(x, y, B):
    """Кофта — прежняя формула (туловище + доля руки `armness('shirt')` +
    бок `side_share`), доля руки — на `side_*` («прежняя рука»). У прежней
    сварки подмышки (строки `SEAMS` кофта + рукав, их больше нет) кофта
    брала половину весов рукава — теперь ту же долю `side_*`."""
    side = 'l' if x < 512 else 'r'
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
    t = triangle.triangulate({'vertices': np.array(verts), 'segments': np.array(segs)}, f'pa{area:.1f}Q')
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


def cuff_side(V, T, cut, side, H, W):
    """Треугольники на стороне манжеты от линии (по центру)."""
    g = ST['g']
    u = np.array(g['arm_dir'][side])
    far = cut + u * 400
    poly = np.concatenate([cut, far[::-1]])
    m = np.zeros((H, W), np.uint8)
    cv2.fillPoly(m, [np.round(poly * 16).astype(np.int32)], 1, shift=4)
    cen = V[T].mean(1)
    return m[np.clip(cen[:, 1].astype(int), 0, H - 1), np.clip(cen[:, 0].astype(int), 0, W - 1)] > 0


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


def refine_zone(mesh, W, H, inside, max_len, next_id, rounds=7):
    """Деление рёбер треугольников зоны пополам (красно-зелёное, края сетки
    тоже), пока рёбра в зоне длиннее max_len px. Новые точки на рёбрах, u/v
    — середины: в покое картинка та же. inside(точки 3×2 px) → bool."""
    verts, xy, tri = mesh_px(mesh, W, H)
    pts = [tuple(p) for p in xy]
    raw = [(float(v.get('x')), float(v.get('y')), float(v.get('u')), float(v.get('v'))) for v in verts]
    tris = [tuple(int(i) for i in t) for t in tri]
    n0 = len(pts)

    origin = {}

    def e(a, b):
        return (a, b) if a < b else (b, a)
    for _ in range(rounds):
        marked = set()
        for t in tris:
            if not inside(np.array([pts[i] for i in t])):
                continue
            for a, b in (e(t[0], t[1]), e(t[1], t[2]), e(t[2], t[0])):
                if math.dist(pts[a], pts[b]) > max_len:
                    marked.add((a, b))
        if not marked:
            break
        while True:                                        # два ребра — делим на четыре
            grown = False
            for t in tris:
                es = (e(t[0], t[1]), e(t[1], t[2]), e(t[2], t[0]))
                if sum(x in marked for x in es) == 2:
                    marked.update(es)
                    grown = True
            if not grown:
                break
        mid = {}
        for a, b in sorted(marked):
            mid[(a, b)] = len(pts)
            pts.append(tuple((np.array(pts[a]) + np.array(pts[b])) / 2))
            raw.append(tuple((raw[a][k] + raw[b][k]) / 2 for k in range(4)))
            # из каких прежних точек и с какой долей (веса — так же)
            mix = {}
            for q in (a, b):
                for o, c in (origin[q] if q in origin else {q: 1.0}).items():
                    mix[o] = mix.get(o, 0) + c / 2
            origin[len(pts) - 1] = mix
        new = []
        for a, b, c in tris:
            ab, bc, ca = e(a, b), e(b, c), e(c, a)
            m = [x in marked for x in (ab, bc, ca)]
            if all(m):
                x, y, z = mid[ab], mid[bc], mid[ca]
                new += [(a, x, z), (x, b, y), (z, y, c), (x, y, z)]
            elif m[0]:
                new += [(a, mid[ab], c), (mid[ab], b, c)]
            elif m[1]:
                new += [(a, b, mid[bc]), (a, mid[bc], c)]
            elif m[2]:
                new += [(a, b, mid[ca]), (mid[ca], b, c)]
            else:
                new.append((a, b, c))
        tris = new
    last = list(mesh).index(verts[-1]) + 1
    for j, (x, y, u, v) in enumerate(raw[n0:]):
        el = ET.Element('MeshVertex', {'u': f'{u:.8g}', 'v': f'{v:.8g}', 'x': f'{x:.8g}', 'y': f'{y:.8g}',
                                       'name': 'Component', 'id': next_id()})
        ET.SubElement(el, 'Weight', {'indices': '1', 'name': 'Component', 'id': next_id(), 'values': '255'})
        mesh.insert(last + j, el)
    mesh.set('triangleIndexBytes', _write_indices([i for t in tris for i in t]))
    # веса новых точек — те же доли весов прежних точек, что и положение:
    # сгущённая сетка гнётся как прежняя (иначе тонкий шов капюшона с кофтой
    # у плеча, `SEAMS` 3–16 px, ложился иначе и капюшон «плыл» в покое)
    sk = _skin_m(mesh)

    def world(i):                       # как сборка: из записанных x/y (8 знаков)
        return _apply(sk, (float(f'{raw[i][0]:.8g}'), float(f'{raw[i][1]:.8g}')))
    for i in range(n0, len(raw)):
        REFINED[_key(world(i))] = [(world(o), c) for o, c in origin[i].items()]
    return len(raw) - n0


REFINED = {}             # мир новой точки сгущения → [(мир прежней точки, доля)]


def _key(p):
    return (round(float(p[0]), 3), round(float(p[1]), 3))


def _skin_m(mesh):
    sk = mesh.find('Skin')
    return tuple(float(sk.get(k, d)) for k, d in (('xx', 1), ('xy', 0), ('yx', 0), ('yy', 1), ('tx', 0), ('ty', 0)))


def _apply(m, p):
    a, b, c, d, tx, ty = m
    return (a * p[0] + c * p[1] + tx, b * p[0] + d * p[1] + ty)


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
    if ST['variant'] == 'B':                          # манжета над лапой — по маске шага А1
        ST['cuff_mask'] = {s: np.asarray(Image.open(os.path.join(src, f'cuff_{s}_mask.png'))) > 127
                           for s in SIDES}
    else:                                             # А: рукав над лапой везде, как раньше
        ST['cuff_mask'] = {s: np.ones((H, W), bool) for s in SIDES}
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
        if wedge.any():
            shirt[wedge] = _straight(under(s))[wedge]     # кофта показывает прежний пиксель
            S[wedge, 3] = 0
            carry |= wedge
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
        """Композит тела в новом порядке: кофта, рукав, тень кромки, лапа;
        манжета (Б) — над лапой: в зоне манжеты рукав над лапой, как раньше."""
        out = _pm(shirt) * shirt_drawn[..., None]
        for s in SIDES:
            S1 = _pm(sleeve[s]) * drawn[s][..., None]
            P = _pm(paw[s])
            Sh = _pm(shade[s])
            cm = ST.get('cuff_mask', {}).get(s)
            body_s = _over(P, _over(Sh, _over(S1, out)))
            if cm is not None:
                body_c = _over(S1, _over(P, out))
                body_s = np.where(cm[..., None], body_c, body_s)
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
        cm = ST.get('cuff_mask', {}).get(s)
        # покрой рукава: P ⊕ Sh ⊕ S1 ⊕ S0 = T_old → S1 ⊕ S0 = U
        V = (T_old - P) / np.maximum(1 - P[..., 3:4], 1e-6)
        U = (V - Sh) / np.maximum(1 - Sh[..., 3:4], 1e-6)
        S1rgb = U[..., :3] - (1 - a_) * S0[..., :3]
        if cm is not None:                       # манжета: S1 ⊕ P ⊕ S0 = T_old
            S1c = T_old[..., :3] - (1 - a_) * _over(P, S0)[..., :3]
            S1rgb = np.where(cm[..., None], S1c, S1rgb)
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
                               cuff_l=ST['cuff_mask']['l'], ext_l=ext['l'])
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
    bear, variant, g = ST['bear'], ST['variant'], ST['g']
    stats = ST['stats']
    src = os.path.join(PARTS, bear)
    assets = {a.get('id'): a for a in root.iter('ImageAsset')}
    parent = {c: p for p in root.iter() for c in p}
    W, H = 1333, 2000
    stats['rest_pass'] = rest_pass(project, root, byname, src, W, H)
    stats['side_frames'] = side_frames(ab, ctx['B'])

    def tex_alpha(fn):
        return np.asarray(Image.open(os.path.join(project, fn)).convert('RGBA'))[..., 3]

    # рукава: сетка заново, с линией манжеты
    sleeves, cuffs = {}, {}
    for s in SIDES:
        img = byname[f'sleeve_{NAME[s]}_img']
        alpha = tex_alpha(f'bear_sleeve_{NAME[s]}.png')
        cm = np.asarray(Image.open(os.path.join(src, f'cuff_{s}_mask.png'))) > 127
        cut = cuff_cut(cm, alpha, s)
        V, T, contour = sleeve_mesh(s, cut, f'sleeve_{NAME[s]}_img', W, H)
        n = set_mesh(img.find('Mesh'), V, T, contour, W, H, nid)
        stats[f'sleeve_{s}_mesh'] = dict(vertices=n[0], triangles=n[1])
        sleeves[s] = img
        cuffs[s] = cuff_side(*mesh_px(img.find('Mesh'), W, H)[1:], cut, s, H, W)
        stats[f'cuff_{s}_triangles'] = int(cuffs[s].sum())
    # кофта: добавка к прежней сетке
    shirt = byname['shirt_img']
    add = extend_mesh(shirt.find('Mesh'), tex_alpha('bear_shirt.png'), W, H, nid)
    stats['shirt_added'] = dict(vertices=add[0], triangles=add[1], outer=add[2])

    # тени кромки: своя сетка на своей картинке, веса капюшона
    shades = {}
    for i, s in enumerate(SIDES):
        fn = f'paws_hood_shade_{s}.png'
        shutil.copy(os.path.join(src, f'hood_shade_{s}.png'), os.path.join(project, fn))
        asset = ET.SubElement(root, 'ImageAsset', {'file': fn, 'height': str(H), 'width': str(W),
                                                   'assetId': str(9900400 + i), 'name': fn[:-4], 'id': nid()})
        img = copy.deepcopy(sleeves[s])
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

    # отворот (А): треугольники капюшона в зоне Z_s — перенос. Зона — как в
    # плане (п. 2.6): ≤ 18 ед. над кромкой ∩ круг r_cap + 10 вокруг оси
    # (маска шага А1, `hood_flap_<s>_mask.png`); у её края сетка капюшона
    # сгущена делением рёбер (веса новых точек — доли прежних), выбор — по
    # центру треугольника: край отворота — по маске, а не ступеньками
    # прежних крупных треугольников.
    flaps = {}
    if variant == 'A':
        hood = byname['hood_img']
        hm = hood.find('Mesh')
        zone = {s: np.asarray(Image.open(os.path.join(src, f'hood_flap_{s}_mask.png'))) > 127 for s in SIDES}
        for s in SIDES:
            def mixed(P, z=zone[s]):
                """треугольник лежит и в отвороте, и вне его — делить"""
                Q = np.vstack([P, P.mean(0), (P + np.roll(P, 1, 0)) / 2]).astype(int)
                v = z[np.clip(Q[:, 1], 0, H - 1), np.clip(Q[:, 0], 0, W - 1)]
                return bool(v.any() and not v.all())
            stats[f'hood_refine_{s}'] = refine_zone(hm, W, H, mixed, FLAP_EDGE / 0.6298, nid)
        for s in SIDES:
            _, hxy, htri = mesh_px(hm, W, H)
            cen = hxy[htri].mean(1)
            cx = np.clip(np.round(cen[:, 0]).astype(int), 0, W - 1)
            cy = np.clip(np.round(cen[:, 1]).astype(int), 0, H - 1)
            keep = zone[s][cy, cx]
            flaps[s] = split_off(hood, keep, f'hood_flap_{s}_img', nid)
            stats[f'hood_flap_{s}_triangles'] = int(keep.sum())

    # манжета (Б): треугольники рукава в полосе манжеты — перенос
    cuff_imgs = {}
    if variant == 'B':
        for s in SIDES:
            cuff_imgs[s] = split_off(sleeves[s], cuffs[s], f'cuff_{s}_img', nid)

    # порядок отрисовки (первый в документе — сверху)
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
    if variant == 'A':
        # отворот > тени > рука слева > рука справа > голова > …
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
    else:
        # манжета и лапа слева > справа > голова > тени > рукав слева > справа
        top = node('paws_top')
        for s in SIDES:
            fa = names[f'forearm_{NAME[s]}']
            parent[fa].remove(fa)
            top.append(cuff_imgs[s])
            top.append(fa)
        body.insert(list(body).index(head), top)
        sh = node('paws_shade')
        for s in SIDES:
            sh.append(shades[s])
        body.insert(list(body).index(head) + 1, sh)
    print('лапки:', variant, json.dumps(stats, ensure_ascii=False))
