"""Риг поднятых лапок мальчика (`docs/paws/plan.md`, разд. 2 и 3: Р2–Р5),
шаг А1 — локальные слои без генерации.

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py               # вариант А → assets/rive/bear_boy_v3.riv
    PAWS_VARIANT=B PYTHONHASHSEED=0 python3 tool/rive/face_v2.py # вариант Б → assets/rive/bear_boy_v3_b.riv
    PAWS=0 PYTHONHASHSEED=0 python3 tool/rive/face_v2.py         # без лапок: bear_boy_v3.riv байт в байт 31e1897

Файл пишется, только если прошли все проверки Р8 (`checks.py`; эталон —
PAWS_REF или кэш сборки 31e1897); PAWS_CHECKS=0 — без проверок, файл
остаётся во временной папке. 29.11: вариант А не проходит `flap`
(в утверждённых клипах рука выходит на капюшон вне круга отворота) —
по п. 1.6.2 плана основной путь Б.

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
OUT = {'A': os.path.join(ROOT, 'assets/rive/bear_boy_v3.riv'),
       'B': os.path.join(ROOT, 'assets/rive/bear_boy_v3_b.riv')}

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
SHADE_EDGE, SHADE_AREA = 7.0, 30.0
FLAP_EDGE = 1.6          # у дуги отворота рёбра капюшона не длиннее, ед. (сгущение делением)

ST = {}                  # bear, variant, g (геометрия), project, stats


def variant_from_env():
    v = os.environ.get('PAWS_VARIANT', 'A').strip().upper() or 'A'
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
    # швы: из строк плеча — без рукава, строки подмышек — долой
    seams = []
    ARMPIT_LINES.clear()
    for line, members, reps in rr.SEAMS:
        if any(m.startswith('sleeve_') for m in members):
            if set(reps) == {'hood_img', 'shirt_img'}:
                seams.append((line, tuple(m for m in members if not m.startswith('sleeve_')), reps))
            else:                                       # подмышка (кофта + рукав)
                ARMPIT_LINES.append(line)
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
            return wf0(f'sleeve_{NAME[layer[5]]}_img', x, y, B)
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
    # слои — свои картинки; дорисовка и расправленная ткань уже внутри
    underpaint.build = lambda project, root, byname: 0
    flat = {s: np.asarray(Image.open(os.path.join(PARTS, bear, f'shirt_flat_{s}.png')).convert('RGBA'),
                          np.float64) / 255 for s in SIDES}

    def flatten(rgba):
        cut = ST.get('shirt_cut')
        out = {}
        for s, f in flat.items():
            f = f.copy()
            if cut is not None:
                f[cut, 3] = 0               # где кофта снята под покой — и копия
            if 'shirt_edge' in ST:          # и край — как у кофты
                zone, sa = ST['shirt_edge']
                f[zone, 3] = np.minimum(f[zone, 3], sa[zone] / 255.0)
            out[s] = f
        return out
    crease.flatten = flatten
    rr.HOOKS.append(hook)
    main0 = rr.main

    def main(project):
        ST['project'] = project
        return main0(project)
    rr.main = main


# --- веса -----------------------------------------------------------------------------------
CLAV_IN = 60.0           # растяжка доли ключицы вглубь кофты, ед. (у прежней доли руки — 50)


def clav_share(x, y):
    """Доля ключицы в кофте — профиль прежней доли руки (`armness('shirt')`):
    0,5 на прежнем шве, к 1 в полосу реглана за 35 ед., вглубь — к 0 за
    CLAV_IN ед. (на 10 шире прежнего: плечевой ритм поднимает ключицу на
    0,12 рад, вчетверо больше вдоха, и у 50 ед. кофта на виду тянулась до
    1,156; дыхание от этого меняется на сотые доли ед.)."""
    out = abs(x - 512) - rr.seam_half(y)
    g = 0.5 + 0.5 * rr.smooth(0, rr.STRETCH_OUT, out) if out >= 0 else 0.5 * (1 - rr.smooth(0, CLAV_IN, -out))
    return rr.smooth(470, 495, y) * (1 - rr.smooth(588, 725, y)) * g


ARMPIT_LINES = []        # прежние строки `SEAMS` подмышек (кофта + рукав) — для кофты
ARMPIT_WELD = 0.5        # доля прежней сварки подмышки (1 — как была): дыхание ↔ растяжение бока


def shirt_weights(x, y, B):
    """Кофта: туловище, доля ключицы — прежний профиль доли руки у шва
    (`armness('shirt')`: 0,5 на прежнем шве, к 0 вглубь на 50 ед., к 1 в
    полосу реглана на 35 ед.; низ бока — к подолу слабее), бок — `side_*`.
    У прежней сварки подмышки (строки `SEAMS` кофта + рукав, их больше нет)
    кофта брала половину весов рукава — теперь ту же долю `side_*` (в покое
    и во сне бок ходит так же, как плечо): дыхание у подмышки прежнее."""
    side = 'l' if x < 512 else 'r'
    w = rr.stretch(rr.torso_weights(x, y), {f'clav_{side}': 1.0}, clav_share(x, y))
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


def sleeve_weights(s, x, y, B):
    """Рукав: `arm_*1` до 60 % длины, дальше `arm_*2` → `arm_*3`; у угла
    подмышки — к `side_*`; не больше двух костей (лишняя — в соседнюю)."""
    t = rr.along((x, y), B[f'arm_{s}1']['start'], B[f'arm_{s}3']['end'])
    w = rr.blend_chain(t, [f'arm_{s}1', f'arm_{s}2', f'arm_{s}3'], SLEEVE_SPANS)
    k = corner_share(s, x, y)
    if k > 0:
        w = {b: v * (1 - k) for b, v in w.items()}
        w[f'side_{s}'] = w.get(f'side_{s}', 0) + k
    if len(w) > 2:                                      # две кости руки + бок: младшую — в старшую
        arm = sorted((b for b in w if b.startswith('arm_')), key=lambda b: -w[b])
        w[arm[0]] += sum(w.pop(b) for b in arm[1:])
    return {b: v for b, v in w.items() if v > 1e-4}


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


def sleeve_mesh(alpha, cut, edge=SLEEVE_EDGE, area=SLEEVE_AREA):
    """Рукав: контур по прозрачности (alpha > 0, запас 2 px) и линия манжеты
    `cut` (ломаная px, выходит за край) — сегментами. → V, T, contour, inside."""
    m = cv2.dilate((alpha > 0).astype(np.uint8), np.ones((5, 5), np.uint8))
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    polys = _contours(m, edge, eps=1.0)
    verts, segs = [], []
    for p in polys:
        b = len(verts)
        verts += list(p)
        segs += [(b + i, b + (i + 1) % len(p)) for i in range(len(p))]
    b = len(verts)
    verts += list(cut)
    segs += [(b + i, b + i + 1) for i in range(len(cut) - 1)]
    t = triangle.triangulate({'vertices': np.array(verts), 'segments': np.array(segs)},
                             f'pq28a{area:.1f}Q')
    V, T = t['vertices'], t['triangles']
    cen = V[T].mean(1)
    H, W = alpha.shape
    ins = m[np.clip(cen[:, 1].astype(int), 0, H - 1), np.clip(cen[:, 0].astype(int), 0, W - 1)] > 0
    T = T[ins]
    # контур — точки на границе сетки (рёбра одного треугольника)
    edges = {}
    for tr in T:
        for a, c in ((tr[0], tr[1]), (tr[1], tr[2]), (tr[2], tr[0])):
            k = (min(a, c), max(a, c))
            edges[k] = edges.get(k, 0) + 1
    contour = np.zeros(len(V), bool)
    for (a, c), n in edges.items():
        if n == 1:
            contour[a] = contour[c] = True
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
    new = cv2.dilate((alpha > 0).astype(np.uint8), np.ones((5, 5), np.uint8))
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
    TT = TT[~_in_mesh(cen, xy, tri) & (union[cy, cx] > 0)]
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


# --- покой: что прежняя сборка не рисовала, то и новая не рисует ------------------------
def _rgba(path):
    return np.asarray(Image.open(path).convert('RGBA'))


def rest_clip(project, root, byname, src, W, H):
    """Картинки шага А1 сверены с прежними ТЕКСТУРАМИ, а прежние сетки рисуют
    не всю текстуру: край рукава, ткань под капюшоном и у подола местами за
    контуром сетки (кофта — 12 937 px, рукава — по ~5 800), а у подмышки и
    у манжеты в покое просвечивал фон. Чтобы покой остался прежним до
    пикселя, новые картинки кладутся в проект по прежнему покою — его
    рисует тем же рендером эталон 31e1897 (`checks.ref_project`); «виден» —
    сквозь слои над ним проходит ≥ 2,5 %, «пусто» — прежний покой прозрачен:
    - рукав — только там, где рисовала прежняя сетка рукава и не пусто;
    - лапа: новый мех (где лапа плотнее прежней) — только под рукавом, где
      его не видно;
    - кофта: где прежняя кофта видна и рукав над ней ничего не добавлял —
      прежние пиксели; ничего там, где пиксель виден, а прежняя сборка не
      рисовала ни кофту, ни рукав или там было пусто.
    Скрытое в покое (ткань под капюшоном, под рукавом, под лапой) остаётся.
    Возвращает, сколько пикселей снято / возвращено."""
    import checks
    import render
    ref = render.load(checks.ref_project())

    def alpha(names):
        return render.render(ref, only=names, premultiplied=True)[..., 3].astype(np.float64)

    def ref_tex(name):
        return np.asarray(ref.texture(ref.find(name)))
    assets = {a.get('id'): a for a in root.iter('ImageAsset')}

    def fn(name):
        return os.path.join(project, assets[byname[name].get('assetId')].get('file'))
    cov = {n: render.coverage(ref, n) >= 0 for n in ('shirt_img', 'sleeve_left_img', 'sleeve_right_img')}
    t_head = 1 - alpha(checks.layers_above(ref, 'sleeve_left_img'))      # голова над рукавами
    empty = render.render(ref, premultiplied=True)[..., 3] < 1 / 255.0
    old_sleeve_a = {s: alpha([f'sleeve_{NAME[s]}_img']) for s in SIDES}
    old_paw = {s: ref_tex(f'paw_{NAME[s]}_img') for s in SIDES}
    old_shirt = ref_tex('shirt_img')
    out = {}
    sleeve_a = {}
    for s in SIDES:
        rgba = _rgba(os.path.join(src, f'sleeve_{NAME[s]}.png')).copy()
        cut = (rgba[..., 3] > 0) & (~cov[f'sleeve_{NAME[s]}_img'] | empty)
        rgba[cut, 3] = 0
        out[f'sleeve_{s}'] = int(cut.sum())
        Image.fromarray(rgba, 'RGBA').save(fn(f'sleeve_{NAME[s]}_img'))
        sleeve_a[s] = rgba[..., 3] / 255.0
    paw_a = {}
    for s in SIDES:
        rgba = _rgba(os.path.join(src, f'paw_{NAME[s]}.png')).copy()
        vis = (1 - sleeve_a[s]) >= 0.025
        # новый мех (плотнее прежнего) — только под рукавом; где шаг А1 снял
        # пиксели лапы (вшиты в рукав) — как у него
        diff = vis & (rgba[..., 3].astype(int) > old_paw[s][..., 3].astype(int))
        rgba[diff] = old_paw[s][diff]
        out[f'paw_{s}'] = int(diff.sum())
        Image.fromarray(rgba, 'RGBA').save(fn(f'paw_{NAME[s]}_img'))
        paw_a[s] = rgba[..., 3] / 255.0
    rgba = _rgba(os.path.join(src, 'shirt.png')).copy()
    # прежняя кофта, видная в прежнем покое, где прежний рукав над ней ничего
    # не рисовал, — как была (шаг А1 считал её скрытой там, где есть прежняя
    # текстура рукава, а сетка рукава её не рисовала)
    t_old_up = t_head.copy()
    for s in SIDES:
        t_old_up *= (1 - old_sleeve_a[s]) * (1 - old_paw[s][..., 3] / 255.0)
    no_sleeve = (old_sleeve_a['l'] <= 0) & (old_sleeve_a['r'] <= 0)
    keep_old = cov['shirt_img'] & (old_shirt[..., 3] > 0) & (t_old_up >= 0.025) & no_sleeve & \
        (np.abs(rgba.astype(int) - old_shirt.astype(int)).max(-1) > 0)
    rgba[keep_old] = old_shirt[keep_old]
    out['shirt_restored'] = int(keep_old.sum())
    drawn = (cov['shirt_img'] | cov['sleeve_left_img'] | cov['sleeve_right_img']) & ~empty
    t_up = t_head
    for s in SIDES:
        t_up = t_up * (1 - sleeve_a[s]) * (1 - paw_a[s])
    cut = (rgba[..., 3] > 0) & ~drawn & (t_up >= 0.025)
    rgba[cut, 3] = 0
    out['shirt'] = int(cut.sum())
    ST['shirt_cut'] = cut
    out['shirt_edge'] = smooth_hidden_edge(rgba, t_up < 0.025)
    Image.fromarray(rgba, 'RGBA').save(fn('shirt_img'))
    return out


def smooth_hidden_edge(rgba, hidden, close_px=3, sigma=1.0):
    """Край кофты, дорисованный шагом А1 (бок до C_s, плечо), — бинарный:
    на поднятой руке он виден «лесенкой», а у угла подмышки — ступенькой в
    прежний мягкий край. В скрытой в покое части края: мелкие выемки
    закрываются (кругом close_px), край сглаживается, как у прежней ткани
    (Гаусс σ px по маске). Видимые в покое пиксели не меняются."""
    from scipy import ndimage
    a = rgba[..., 3].astype(np.float64)
    m = a >= 128
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * close_px + 1,) * 2)
    mc = cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_CLOSE, k) > 0
    edge = mc & ~(cv2.erode(mc.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0)
    near = cv2.dilate(edge.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0
    zone = hidden & near & (cv2.erode(hidden.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0)
    level = np.median(a[m]) if m.any() else 252.0
    soft = ndimage.gaussian_filter(mc.astype(np.float64), sigma) * level
    new_a = np.where(zone, soft, a)
    # цвет новых пикселей — от ближайшего плотного
    grow = zone & (a < 128) & (new_a > 0.5)
    if grow.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~m, return_indices=True)
        rgba[grow, :3] = rgba[iy[grow], ix[grow], :3]
    # внутри дорисовки (дальше 3 px от края) — без просветов: в ткани под
    # капюшоном есть дырочки прозрачности исходника (их закрывал прежний
    # рукав, приваренный к капюшону), и когда край капюшона приподнимается
    # (наклоны головы), там светился фон
    inside = hidden & (cv2.erode(mc.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0) & \
        (cv2.erode(hidden.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0)
    fill = inside & (new_a < level)
    holes = fill & (a < 128)
    if holes.any():                     # дырочки в прозрачности (из исходника) — цвет от соседей
        _, (iy, ix) = ndimage.distance_transform_edt(~m | holes, return_indices=True)
        rgba[holes, :3] = rgba[iy[holes], ix[holes], :3]
    new_a = np.where(fill, level, new_a)
    zone = zone | fill
    rgba[..., 3] = np.clip(np.round(new_a), 0, 255).astype(np.uint8)
    ST['shirt_edge'] = (zone, rgba[..., 3].copy())
    return int(zone.sum())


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
    stats['rest_clip'] = rest_clip(project, root, byname, src, W, H)

    def tex_alpha(fn):
        return np.asarray(Image.open(os.path.join(project, fn)).convert('RGBA'))[..., 3]

    # рукава: сетка заново, с линией манжеты
    sleeves, cuffs = {}, {}
    for s in SIDES:
        img = byname[f'sleeve_{NAME[s]}_img']
        alpha = tex_alpha(f'bear_sleeve_{NAME[s]}.png')
        cm = np.asarray(Image.open(os.path.join(src, f'cuff_{s}_mask.png'))) > 127
        cut = cuff_cut(cm, alpha, s)
        V, T, contour = sleeve_mesh(alpha, cut)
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
