"""Вид за окном игровой — «Двор» (вариант Б, утверждён заказчиком 08.12).

Только Blender, без генераций. Камера и солнце — из scene.py: улица видна
той же камерой, что и комната, и освещена тем же солнцем. Свет комнаты
здесь не считается — он в scene.py (light.exr) и от вида за окном не зависит.

Сцена (глубина Y от камеры, столбец u кадра 941 × 1672; стекло u 107…221):
  двор    — низкий деревянный забор (Y 12), цветущие кусты за ним (yard);
  дерево  — дерево двора справа, крона заходит в правую створку (tree);
  улица   — фонарь, подпорная стенка, два дома на террасе (Y 58…80, street);
  даль    — второй ряд крыш на склоне, лесистые холмы в дымке (far);
  небо    — Nishita, солнце в верхней левой створке (sky); облака — объёмные
            (clouds), во всю ширину кадра и с запасом EXT по бокам, чтобы
            window_pack.py свернул их в бесшовную ленту.

Слои — PNG ×scale по рамке u 60…300, v 100…820 (облака — u −EXT…941+EXT).
Дальше — window_pack.py: обрезка по стеклу, маска стекла, ореол солнца,
лента облаков, ласточки → assets/rooms/nursery/window/.

Запуск (из scene.py: --only outdoor, или сам):
    python tool/nursery3d/outdoor_yard.py --out <папка> [--scale 2]
        [--samples 128] [--only sky,clouds,far,street,yard,tree]
Полный рендер ×2 на 4 ядрах — около часа (облака — ~25 мин).
Новый вид за окном — свой скрипт с теми же слоями и рамкой (docs/nursery3d.md,
«Окно»).
"""
import argparse
import math
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import scene as S  # noqa: E402

U0, U1, V0, V1 = S.VIEW_RECT            # рамка рендера вокруг окна, px кадра
EXT = 160                               # запас облаков слева и справа, px кадра
EYE = S.EYE
SUN_UV = S.SUN_UV
CAM_SKY = 0.14
LEAF_FROM = {77: 3}
CLUSTER = {77}          # дерево двора: листья гроздьями на веточках
LAYERS = ['far', 'street', 'yard', 'tree', 'clouds', 'sky']


def at(u, Y, z=0.0):
    """Точка в столбце u кадра на глубине Y."""
    return np.array([(u - S.VP[0]) / S.F_PX * Y, Y, z])


def v_of(Y, z):
    return S.VP[1] - S.F_PX * (z - EYE) / Y


# --- материалы ----------------------------------------------------------------
HAZE = (0.66, 0.74, 0.84)
MATS = {}


def lin(rgb):
    return tuple(float(x) for x in S.srgb_to_linear(rgb))


def haze_wrap(m, k=420.0, near=25.0):
    """Воздушная перспектива: к дымке по расстоянию от камеры."""
    nt = m.node_tree
    out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
    if not out.inputs['Surface'].links:
        return
    src = out.inputs['Surface'].links[0].from_socket
    cam = nt.nodes.new('ShaderNodeCameraData')
    sub = nt.nodes.new('ShaderNodeMath'); sub.operation = 'SUBTRACT'
    nt.links.new(cam.outputs['View Distance'], sub.inputs[0]); sub.inputs[1].default_value = near
    mx = nt.nodes.new('ShaderNodeMath'); mx.operation = 'MAXIMUM'
    nt.links.new(sub.outputs[0], mx.inputs[0]); mx.inputs[1].default_value = 0
    dv = nt.nodes.new('ShaderNodeMath'); dv.operation = 'DIVIDE'
    nt.links.new(mx.outputs[0], dv.inputs[0]); dv.inputs[1].default_value = -k
    ex = nt.nodes.new('ShaderNodeMath'); ex.operation = 'EXPONENT'
    nt.links.new(dv.outputs[0], ex.inputs[0])
    f = nt.nodes.new('ShaderNodeMath'); f.operation = 'SUBTRACT'
    f.inputs[0].default_value = 1.0; nt.links.new(ex.outputs[0], f.inputs[1])
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = (*HAZE, 1)
    em.inputs['Strength'].default_value = 1.0
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(f.outputs[0], mix.inputs[0])
    nt.links.new(src, mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs['Surface'])


def pmat(name, rgb, rough=0.8, spec=0.3, metal=0.0, noise=0.0, nscale=4.0):
    """Простой материал; rgb в sRGB 0…255. noise — пятнистость цвета."""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes['Principled BSDF']
    c = lin(rgb)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Specular IOR Level'].default_value = spec
    b.inputs['Metallic'].default_value = metal
    if noise > 0:
        n = nt.nodes.new('ShaderNodeTexNoise')
        n.inputs['Scale'].default_value = nscale
        n.inputs['Detail'].default_value = 6
        r = nt.nodes.new('ShaderNodeValToRGB')
        r.color_ramp.elements[0].color = (*[x * (1 - noise) for x in c], 1)
        r.color_ramp.elements[1].color = (*[min(1, x * (1 + noise * 0.5)) for x in c], 1)
        nt.links.new(n.outputs['Fac'], r.inputs['Fac'])
        nt.links.new(r.outputs['Color'], b.inputs['Base Color'])
    else:
        b.inputs['Base Color'].default_value = (*c, 1)
    MATS[name] = m
    return m


def roof_mat(name, rgb):
    """Черепица: ряды по высоте (волна по z), разнотон плиток."""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    nt.links.new(tc.outputs['Object'], sep.inputs[0])
    wave = nt.nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'Z'
    wave.inputs['Scale'].default_value = 0.55
    wave.inputs['Distortion'].default_value = 0.6
    nt.links.new(tc.outputs['Object'], wave.inputs['Vector'])
    vor = nt.nodes.new('ShaderNodeTexVoronoi')
    vor.inputs['Scale'].default_value = 3.5
    nt.links.new(tc.outputs['Object'], vor.inputs['Vector'])
    c = lin(rgb)
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (*[x * 0.55 for x in c], 1)
    ramp.color_ramp.elements[1].position = 0.55
    ramp.color_ramp.elements[1].color = (*c, 1)
    mixc = nt.nodes.new('ShaderNodeMath'); mixc.operation = 'MULTIPLY_ADD'
    nt.links.new(vor.outputs['Distance'], mixc.inputs[0])
    mixc.inputs[1].default_value = 0.35
    nt.links.new(wave.outputs['Fac'], mixc.inputs[2])
    nt.links.new(mixc.outputs[0], ramp.inputs['Fac'])
    nt.links.new(ramp.outputs['Color'], b.inputs['Base Color'])
    bump = nt.nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.6
    nt.links.new(wave.outputs['Fac'], bump.inputs['Height'])
    nt.links.new(bump.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Roughness'].default_value = 0.75
    b.inputs['Specular IOR Level'].default_value = 0.2
    MATS[name] = m
    return m


def glass_mat():
    if 'glass' in MATS:
        return MATS['glass']
    m = bpy.data.materials.new('glass')
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*lin((52, 66, 82)), 1)
    b.inputs['Roughness'].default_value = 0.06
    b.inputs['Specular IOR Level'].default_value = 0.9
    b.inputs['Coat Weight'].default_value = 0.6
    MATS['glass'] = m
    return m


def leaf_mat(name, dark, mid, light, transl=0.4, glow=0.0):
    """Листва: оттенок листа из атрибута tint, на просвет светится."""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    at_ = nt.nodes.new('ShaderNodeAttribute'); at_.attribute_name = 'tint'
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    els = ramp.color_ramp.elements
    els[0].position, els[0].color = 0.0, (*lin(dark), 1)
    els[1].position, els[1].color = 1.0, (*lin(light), 1)
    e = els.new(0.5); e.color = (*lin(mid), 1)
    nt.links.new(at_.outputs['Fac'], ramp.inputs['Fac'])
    b = nt.nodes.new('ShaderNodeBsdfPrincipled')
    b.inputs['Roughness'].default_value = 0.62
    b.inputs['Specular IOR Level'].default_value = 0.22
    nt.links.new(ramp.outputs['Color'], b.inputs['Base Color'])
    tr = nt.nodes.new('ShaderNodeBsdfTranslucent')
    nt.links.new(ramp.outputs['Color'], tr.inputs['Color'])
    mix = nt.nodes.new('ShaderNodeMixShader')
    mix.inputs[0].default_value = transl
    nt.links.new(b.outputs[0], mix.inputs[1])
    nt.links.new(tr.outputs[0], mix.inputs[2])
    last = mix.outputs[0]
    if glow > 0:
        last = S._emission_mix(nt, last, ramp.outputs['Color'], glow)
    nt.links.new(last, out.inputs['Surface'])
    m.use_backface_culling = False
    MATS[name] = m
    return m


# --- накопитель мешей ------------------------------------------------------------

class Acc:
    def __init__(self):
        self.d = {}

    def add(self, coll, mat, V, F, tint=None):
        k = (coll, mat.name)
        e = self.d.setdefault(k, {'mat': mat, 'V': [], 'F': [], 'n': 0, 't': []})
        V = np.asarray(V, dtype=np.float64)
        F = np.asarray(F, dtype=np.int64)
        e['V'].append(V)
        e['F'].append(F + e['n'])
        e['n'] += len(V)
        if tint is not None:
            e['t'].append(np.asarray(tint, dtype=np.float32))

    def flush(self):
        for (coll, mname), e in self.d.items():
            V = np.vstack(e['V'])
            Fs = e['F']
            me = bpy.data.meshes.new(f'{coll}_{mname}')
            me.vertices.add(len(V))
            me.vertices.foreach_set('co', V.astype(np.float32).ravel())
            sizes = np.concatenate([np.full(len(f), f.shape[1]) for f in Fs])
            loops = np.concatenate([f.ravel() for f in Fs])
            me.loops.add(len(loops))
            me.loops.foreach_set('vertex_index', loops.astype(np.int32))
            me.polygons.add(len(sizes))
            starts = np.concatenate([[0], np.cumsum(sizes)[:-1]])
            me.polygons.foreach_set('loop_start', starts.astype(np.int32))
            me.update(calc_edges=True)
            me.validate()
            if e['t']:
                t = np.concatenate(e['t'])
                a = me.attributes.new('tint', 'FLOAT', 'FACE')
                a.data.foreach_set('value', t[:len(me.polygons)])
            ob = bpy.data.objects.new(f'{coll}_{mname}', me)
            ob.data.materials.append(e['mat'])
            bpy.data.collections[coll].objects.link(ob)
        self.d.clear()


ACC = Acc()
BOX_F = np.array([(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])


def box_v(lo, hi):
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    return np.array([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                     (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], float)


class Frame:
    """Локальная система дома: поворот вокруг z и перенос."""
    def __init__(self, origin, angle):
        self.o = np.asarray(origin, float)
        c, s = math.cos(angle), math.sin(angle)
        self.R = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])

    def tf(self, V):
        return np.asarray(V) @ self.R.T + self.o

    def box(self, coll, mat, lo, hi):
        ACC.add(coll, mat, self.tf(box_v(lo, hi)), BOX_F)

    def mesh(self, coll, mat, V, F, tint=None):
        ACC.add(coll, mat, self.tf(V), F, tint)


WORLD = Frame((0, 0, 0), 0.0)


def cyl_segments(segs, sides=6):
    """Сегменты веток (p0, p1, r0, r1) → вершины и грани."""
    Vs, Fs = [], []
    n = 0
    ang = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    for p0, p1, r0, r1 in segs:
        d = p1 - p0
        L = np.linalg.norm(d)
        if L < 1e-6:
            continue
        d = d / L
        a = np.array([0, 0, 1.0]) if abs(d[2]) < 0.9 else np.array([1.0, 0, 0])
        u = np.cross(d, a); u /= np.linalg.norm(u)
        w = np.cross(d, u)
        ring = np.cos(ang)[:, None] * u + np.sin(ang)[:, None] * w
        Vs.append(np.vstack([p0 + ring * r0, p1 + ring * r1]))
        for i in range(sides):
            j = (i + 1) % sides
            Fs.append((n + i, n + j, n + sides + j, n + sides + i))
        n += 2 * sides
    return np.vstack(Vs), np.array(Fs)


# --- деревья и кусты ------------------------------------------------------------

def norm(v):
    return v / (np.linalg.norm(v) + 1e-9)


def grow(base, seed, height, crown_c, crown_r, trunk_r, levels=4, kids=(3, 5),
         leaf=0.12, leaf_den=1.0, stems=1, tropism=0.25, spread=0.9, leaf_from=None,
         gravity=0.0):
    leaf_from = LEAF_FROM.get(seed, leaf_from)
    cluster = seed in CLUSTER
    """Ветвящееся дерево/куст. crown_c — центр кроны, crown_r — радиусы (x, y, z).
    Возвращает сегменты веток и точки листьев (позиция, нормаль-подсказка)."""
    rng = np.random.default_rng(seed)
    base = np.asarray(base, float)
    crown_c = np.asarray(crown_c, float)
    crown_r = np.asarray(crown_r, float)
    segs, leafs = [], []
    leaf_from = levels - 1 if leaf_from is None else leaf_from

    def inside(p):
        return np.sum(((p - crown_c) / crown_r) ** 2)

    def branch(p, d, L, r, lvl):
        nseg = max(2, int(L / (0.45 if lvl == 0 else 0.25)))
        pts = [p.copy()]
        cur = p.copy()
        dd = d.copy()
        for i in range(nseg):
            out = norm(cur - crown_c)
            dd = norm(dd + rng.normal(0, 0.18, 3) + np.array([0, 0, tropism]) * (1 if lvl else 0.4)
                      - np.array([0, 0, gravity]) * lvl / levels
                      - out * max(0, inside(cur) - 0.8) * 0.8)
            nxt = cur + dd * L / nseg
            if cluster and lvl >= 2 and inside(nxt) > 1.0:
                break                      # ветка не вылезает голой за крону
            t0, t1 = i / nseg, (i + 1) / nseg
            segs.append((cur, nxt, r * (1 - 0.55 * t0), r * (1 - 0.55 * t1)))
            pts.append(nxt)
            cur = nxt
        pts = np.array(pts)
        if cluster and lvl >= leaf_from and len(pts) > 1:
            # гроздья: по самой ветке (по ломаной), листья сидят у веточки
            seg_l = np.linalg.norm(np.diff(pts, axis=0), axis=1)
            cum = np.concatenate([[0], np.cumsum(seg_l)])
            step = leaf * (0.9 if lvl == levels else 1.3)
            for sdist in np.arange(cum[-1] * (0.1 if lvl == levels else 0.3), cum[-1], step):
                j = min(np.searchsorted(cum, sdist) - 1, len(seg_l) - 1)
                j = max(j, 0)
                f = (sdist - cum[j]) / max(seg_l[j], 1e-6)
                q = pts[j] + (pts[j + 1] - pts[j]) * f
                tdir = norm(pts[j + 1] - pts[j])
                nlc = int(rng.integers(5, 9) * leaf_den)
                for _ in range(nlc):
                    off = norm(rng.normal(0, 1, 3) + tdir * 0.4) * leaf * rng.uniform(0.35, 0.8)
                    leafs.append(q + off)
            # кончик веточки — пучок
            for _ in range(int(8 * leaf_den)):
                leafs.append(pts[-1] + norm(rng.normal(0, 1, 3) + d * 0.6) * leaf * rng.uniform(0.3, 0.9))
        elif lvl >= leaf_from:
            nl = int(leaf_den * L * 26 * (0.12 / leaf) ** 2 * (0.6 if lvl < levels else 1.0))
            for _ in range(nl):
                t = rng.uniform(0.15, 1.0)
                q = pts[0] + (pts[-1] - pts[0]) * t
                off = rng.normal(0, 1, 3) * leaf * 1.6
                leafs.append(q + off)
        if lvl < levels:
            nk = rng.integers(kids[0], kids[1] + 1)
            for k in range(nk):
                t = rng.uniform(0.35, 0.95) if lvl else rng.uniform(0.55, 1.0)
                idx = t * (len(pts) - 1)
                i0 = int(idx)
                q = pts[min(i0, len(pts) - 1)]
                az = rng.uniform(0, 2 * np.pi)
                perp = norm(np.cross(d, [math.cos(az), math.sin(az), 0.3]))
                ang = rng.uniform(0.45, 0.95) * spread
                cd = norm(d * math.cos(ang) + perp * math.sin(ang))
                # тянуться к пустым местам кроны
                tgt = crown_c + crown_r * norm(rng.normal(0, 1, 3)) * 0.9
                cd = norm(cd + 0.6 * norm(tgt - q))
                cl = L * rng.uniform(0.5, 0.75)
                # не выходить за крону
                for _ in range(4):
                    if inside(q + cd * cl) < 1.15:
                        break
                    cl *= 0.75
                branch(q, cd, cl, r * 0.58, lvl + 1)

    trunk_top = crown_c - np.array([0, 0, crown_r[2] * 0.35])
    for s in range(stems):
        if stems > 1:
            az = 2 * np.pi * s / stems + rng.uniform(-0.3, 0.3)
            d0 = norm(np.array([math.cos(az) * 0.5, math.sin(az) * 0.5, 1.0]))
            branch(base + rng.normal(0, 0.05, 3) * [1, 1, 0], d0,
                   np.linalg.norm(trunk_top - base) * rng.uniform(0.8, 1.1), trunk_r, 1)
        else:
            d0 = norm(trunk_top - base)
            branch(base, d0, np.linalg.norm(trunk_top - base), trunk_r, 0)
    P = np.array(leafs) if leafs else np.zeros((0, 3))
    if cluster and len(P):
        P = P[np.sum(((P - crown_c) / crown_r) ** 2, axis=1) < 1.08]   # ни одного листа вне силуэта
    return segs, P


def leaves_mesh(P, seed, leaf, crown_c, sun=(-1.1, 1.9, 1.6), shape='ellipse'):
    """Листья-ромбики со сгибом по жилке: 5 вершин, 4 треугольника."""
    rng = np.random.default_rng(seed + 1000)
    n = len(P)
    if n == 0:
        return np.zeros((0, 3)), np.zeros((0, 3), int), np.zeros(0)
    crown_c = np.asarray(crown_c, float)
    out = P - crown_c
    out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-9
    nrm = out * 0.6 + np.array([0, 0, 0.7]) + rng.normal(0, 0.55, (n, 3))
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
    tang = np.cross(nrm, rng.normal(0, 1, (n, 3)))
    tang /= np.linalg.norm(tang, axis=1, keepdims=True) + 1e-9
    side = np.cross(nrm, tang)
    s = leaf * rng.uniform(0.7, 1.3, n)[:, None]
    wdt = 0.36 if shape == 'ellipse' else 0.22
    base = P - tang * s * 0.5
    tip = P + tang * s * 0.5
    left = P + side * s * wdt - tang * s * 0.05
    right = P - side * s * wdt - tang * s * 0.05
    mid = P + nrm * s * 0.06
    V = np.stack([base, left, tip, right, mid], 1).reshape(-1, 3)
    o = (np.arange(n) * 5)[:, None]
    F = np.concatenate([o + [0, 1, 4], o + [1, 2, 4], o + [2, 3, 4], o + [3, 0, 4]], 0)
    # оттенок: снаружи и к солнцу светлее, внутри темнее, плюс разнотон
    sd = np.asarray(sun) / np.linalg.norm(sun)
    depth = np.linalg.norm(P - crown_c, axis=1)
    depth = depth / (depth.max() + 1e-9)
    t = np.clip(0.05 + 0.7 * depth ** 1.6 + 0.22 * (out @ sd) + rng.normal(0, 0.12, n), 0, 1)
    tint = np.concatenate([t, t, t, t])
    return V, F, tint


def tree(coll, name, base, seed, height, crown_c, crown_r, trunk_r, leafm, barkm,
         leaf=0.12, leaf_den=1.0, levels=4, kids=(3, 5), stems=1, tropism=0.25,
         spread=0.9, gravity=0.0, shape='ellipse', flowers=None):
    segs, P = grow(base, seed, height, crown_c, crown_r, trunk_r, levels, kids, leaf,
                   leaf_den, stems, tropism, spread, gravity=gravity)
    V, F = cyl_segments(segs, 6 if trunk_r > 0.05 else 4)
    ACC.add(coll, barkm, V, F)
    V, F, t = leaves_mesh(P, seed, leaf, crown_c, shape=shape)
    if len(P) > 3000:
        print('tree', name, 'leaves', len(P), 'segs', len(segs), flush=True)
    if len(V):
        ACC.add(coll, leafm, V, F, t)
    if flowers:
        color_mat, count, size = flowers
        rng = np.random.default_rng(seed + 7)
        idx = rng.choice(len(P), min(count, len(P)), replace=False)
        Q = P[idx]
        d = Q - np.asarray(crown_c)
        d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
        Q = Q + d * leaf * 0.6
        fan_flowers(coll, color_mat, Q, d, size, rng)
    return len(P)


def fan_flowers(coll, mat, Q, N, size, rng):
    """Цветок: пять лепестков-треугольников вокруг серединки."""
    Vs, Fs = [], []
    k = 0
    for q, n in zip(Q, N):
        n = norm(n + np.array([0, 0, 0.5]) + rng.normal(0, 0.3, 3))
        u = norm(np.cross(n, [0.3, 0.2, 1.0]))
        w = np.cross(n, u)
        s = size * rng.uniform(0.7, 1.3)
        pts = [q + n * s * 0.15]
        for i in range(10):
            a = 2 * np.pi * i / 10
            rr = s if i % 2 == 0 else s * 0.45
            pts.append(q + (u * math.cos(a) + w * math.sin(a)) * rr)
        Vs.append(np.array(pts))
        Fs += [(k, k + 1 + i, k + 1 + (i + 1) % 10) for i in range(10)]
        k += 11
    ACC.add(coll, mat, np.vstack(Vs), np.array(Fs))


# --- дом ----------------------------------------------------------------------

def hip_roof(fr, coll, mat, capm, w, d, z, rh, o=0.5):
    x0, x1, y0, y1 = -w / 2 - o, w / 2 + o, -d / 2 - o, d / 2 + o
    zz = z - 0.12
    if w >= d:
        r0, r1 = (x0 + (d / 2 + o), 0, zz + rh), (x1 - (d / 2 + o), 0, zz + rh)
    else:
        r0, r1 = (0, y0 + (w / 2 + o), zz + rh), (0, y1 - (w / 2 + o), zz + rh)
    V = [(x0, y0, zz), (x1, y0, zz), (x1, y1, zz), (x0, y1, zz), r0, r1]
    if w >= d:
        F = [(0, 1, 5, 4), (2, 3, 4, 5), (3, 0, 4), (1, 2, 5), (0, 3, 2, 1)]
        ridges = [(4, 5), (0, 4), (3, 4), (1, 5), (2, 5)]
    else:
        F = [(0, 1, 4), (1, 2, 5, 4), (2, 3, 5), (3, 0, 4, 5), (0, 3, 2, 1)]
        ridges = [(4, 5), (0, 4), (1, 4), (2, 5), (3, 5)]
    V = np.array(V, float)
    tris = [f for f in F]
    # грани с разным числом вершин — раздельно
    q = [f for f in tris if len(f) == 4]
    t = [f for f in tris if len(f) == 3]
    fr.mesh(coll, mat, V, q)
    fr.mesh(coll, mat, V, t)
    # коньки и рёбра — накладной валик
    segs = [(fr.tf(V[a]) + [0, 0, 0.04], fr.tf(V[b]) + [0, 0, 0.04], 0.09, 0.09) for a, b in ridges]
    cv, cf = cyl_segments(segs, 5)
    ACC.add(coll, capm, cv, cf)
    # карнизная доска
    fasc = MATS.get('fascia') or pmat('fascia', (120, 82, 60), 0.7)
    for a, b in [((x0, y0), (x1, y0)), ((x1, y0), (x1, y1))]:
        lo = (min(a[0], b[0]) - 0.02, min(a[1], b[1]) - 0.02, zz - 0.16)
        hi = (max(a[0], b[0]) + 0.02, max(a[1], b[1]) + 0.02, zz + 0.02)
        fr.box(coll, fasc, lo, hi)


def window(fr, coll, cx, fz, ww, wh, face, rng, curtain_p=0.5, flower_p=0.0, balcony=False):
    """Окно на грани face ('front' — y = −d/2, смотрит на −y; 'side' — x = +w/2)."""
    framem = pmat('win_frame', (92, 70, 56), 0.5)
    trim = pmat('trim', (232, 220, 198), 0.7)
    glass = glass_mat()
    curt = [pmat('curt_a', (226, 170, 120), 0.9), pmat('curt_b', (214, 196, 160), 0.9),
            pmat('curt_c', (200, 150, 140), 0.9)]

    def B(a0, a1, h0, h1, t0, t1, m):
        # a — вдоль стены, h — высота, t — наружу от стены
        if face == 'front':
            fr.box(coll, m, (cx + a0, -t1, fz + h0), (cx + a1, -t0, fz + h1))
        else:
            fr.box(coll, m, (t0, cx + a0, fz + h0), (t1, cx + a1, fz + h1))

    f = 0.07
    B(-ww / 2, ww / 2, 0, wh, 0.003, 0.010, glass)
    if rng.random() < curtain_p:
        side = rng.choice([-1, 1])
        a0, a1 = (-ww / 2, -ww * 0.1) if side < 0 else (ww * 0.1, ww / 2)
        B(a0, a1, 0.04, wh - 0.04, 0.010, 0.014, curt[rng.integers(3)])
    B(-ww / 2 - f, -ww / 2, -f, wh + f, 0, 0.06, framem)
    B(ww / 2, ww / 2 + f, -f, wh + f, 0, 0.06, framem)
    B(-ww / 2, ww / 2, wh, wh + f, 0, 0.06, framem)
    B(-ww / 2, ww / 2, -f, 0, 0, 0.06, framem)
    B(-0.025, 0.025, 0, wh, 0, 0.05, framem)
    B(-ww / 2, ww / 2, wh * 0.62, wh * 0.62 + 0.04, 0, 0.05, framem)
    B(-ww / 2 - 0.12, ww / 2 + 0.12, -f - 0.08, -f, 0, 0.18, trim)       # подоконник
    B(-ww / 2 - 0.1, ww / 2 + 0.1, wh + f, wh + f + 0.1, 0, 0.08, trim)    # бровка
    if rng.random() < flower_p:           # ящик с цветами
        box_m = pmat('planter', (150, 96, 70), 0.8)
        B(-ww / 2, ww / 2, -f - 0.3, -f - 0.08, 0.05, 0.3, box_m)
        rr = np.random.default_rng(int(rng.integers(1 << 30)))
        P = []
        for i in range(int(ww * 16)):
            a = rr.uniform(-ww / 2 + 0.05, ww / 2 - 0.05)
            P.append((a, rr.uniform(0.08, 0.27), -f - 0.04 + rr.uniform(0, 0.16)))
        P = np.array(P)
        if face == 'front':
            W = np.stack([cx + P[:, 0], -P[:, 1], fz + P[:, 2]], 1)
        else:
            W = np.stack([P[:, 1], cx + P[:, 0], fz + P[:, 2]], 1)
        W = fr.tf(W)
        V, F, t = leaves_mesh(W, int(rng.integers(1 << 20)), 0.09, W.mean(0) - [0, 0, 0.2])
        ACC.add(coll, MATS['leaf_garden'], V, F, t)
        col = rng.choice(['fl_pink', 'fl_red', 'fl_yellow', 'fl_coral'])
        N = np.tile([0, 0, 1.0], (len(W), 1))
        fan_flowers(coll, MATS[col], W[::2] + [0, 0, 0.05], N[::2], 0.045, rr)
    if balcony:
        rail = pmat('rail', (70, 66, 62), 0.4, metal=0.5)
        bw = ww + 0.9
        B(-bw / 2, bw / 2, -f - 0.18, -f - 0.02, 0, 0.9, trim)
        B(-bw / 2, bw / 2, -f + 0.92, -f + 0.97, 0.84, 0.9, rail)
        for a in np.arange(-bw / 2, bw / 2 + 1e-3, 0.12):
            B(a - 0.012, a + 0.012, -f - 0.02, -f + 0.94, 0.85, 0.88, rail)
        # горшки с цветами на балконе
        pot = pmat('pot', (176, 98, 66), 0.8)
        for s_ in (-1, 1):
            a = s_ * (bw / 2 - 0.25)
            B(a - 0.13, a + 0.13, -f - 0.02, -f + 0.25, 0.4, 0.66, pot)
            q = np.array([[cx + a, -0.53, fz - f + 0.45]]) if face == 'front' else \
                np.array([[0.53, cx + a, fz - f + 0.45]])
            q = fr.tf(q)
            rr = np.random.default_rng(int(rng.integers(1 << 30)))
            P = q + rr.normal(0, 1, (90, 3)) * [0.16, 0.16, 0.16]
            V, F, t = leaves_mesh(P, int(rr.integers(1 << 20)), 0.08, q[0])
            ACC.add(coll, MATS['leaf_garden'], V, F, t)


def door(fr, coll, cx, w, rng, z=0.0):
    doorm = pmat('door_wood', (122, 74, 46), 0.6, noise=0.25, nscale=30)
    framem = pmat('win_frame', (92, 70, 56), 0.5)
    trim = pmat('trim', (232, 220, 198), 0.7)
    step = pmat('step_stone', (176, 166, 150), 0.9, noise=0.2, nscale=8)
    dw, dh = 1.0, 2.15
    fr.box(coll, doorm, (cx - dw / 2, -0.03, z + 0.3), (cx + dw / 2, 0.01, z + 0.3 + dh))
    for a0, a1, h0, h1 in [(-dw / 2 - 0.08, -dw / 2, 0, dh + 0.08), (dw / 2, dw / 2 + 0.08, 0, dh + 0.08),
                           (-dw / 2, dw / 2, dh, dh + 0.08)]:
        fr.box(coll, framem, (cx + a0, -0.07, z + 0.3 + h0), (cx + a1, 0.0, z + 0.3 + h1))
    # стекло-фрамуга над дверью и ручка
    fr.box(coll, glass_mat(), (cx - dw / 2 + 0.12, -0.045, z + 0.3 + dh - 0.45),
           (cx + dw / 2 - 0.12, -0.03, z + 0.3 + dh - 0.12))
    fr.box(coll, pmat('brass', (190, 150, 80), 0.3, metal=1.0), (cx + 0.32, -0.08, z + 1.25), (cx + 0.38, -0.03, z + 1.31))
    # козырёк, ступени, фонарик у двери
    fr.box(coll, trim, (cx - 0.9, -1.0, z + 0.3 + dh + 0.25), (cx + 0.9, 0.0, z + 0.3 + dh + 0.37))
    fr.box(coll, step, (cx - 0.8, -0.9, z), (cx + 0.8, 0.0, z + 0.15))
    fr.box(coll, step, (cx - 0.8, -0.55, z + 0.15), (cx + 0.8, 0.0, z + 0.3))
    fr.box(coll, pmat('lamp_warm', (250, 226, 170), 0.3), (cx + 0.75, -0.18, z + 2.0), (cx + 0.92, -0.04, z + 2.3))
    # горшок с деревцем у двери
    pot = pmat('pot', (176, 98, 66), 0.8)
    fr.box(coll, pot, (cx - 1.05, -0.75, z + 0.3), (cx - 0.7, -0.4, z + 0.75))
    q = fr.tf([[cx - 0.88, -0.58, z + 1.15]])
    rr = np.random.default_rng(int(rng.integers(1 << 30)))
    P = q + rr.normal(0, 1, (160, 3)) * [0.22, 0.22, 0.3]
    V, F, t = leaves_mesh(P, int(rr.integers(1 << 20)), 0.09, q[0])
    ACC.add(coll, MATS['leaf_garden'], V, F, t)


def house(coll, name, origin, angle, w, d, floors, wall_rgb, roof_rgb, rng, z0=0.0,
          door_at=0.0, balcony=True, side_windows=True, flowers=0.5):
    fr = Frame((origin[0], origin[1], z0), angle)
    wallm = pmat(f'wall_{name}', wall_rgb, 0.85, 0.2, noise=0.08, nscale=1.5)
    plinth = pmat('plinth', (150, 136, 118), 0.9, noise=0.2, nscale=6)
    trim = pmat('trim', (232, 220, 198), 0.7)
    roofm = roof_mat(f'roof_{name}', roof_rgb)
    capm = pmat(f'cap_{name}', tuple(int(c * 0.82) for c in roof_rgb), 0.6)
    fh = 3.0
    h = floors * fh + 0.3
    fr.box(coll, wallm, (-w / 2, -d / 2, -1.0), (w / 2, d / 2, h))
    fr.box(coll, plinth, (-w / 2 - 0.04, -d / 2 - 0.04, -1.0), (w / 2 + 0.04, d / 2 + 0.04, 0.45))
    for fl in range(1, floors):
        fr.box(coll, trim, (-w / 2 - 0.05, -d / 2 - 0.06, fl * fh + 0.2), (w / 2 + 0.05, d / 2 + 0.06, fl * fh + 0.36))
    fr.box(coll, trim, (-w / 2 - 0.08, -d / 2 - 0.08, h - 0.3), (w / 2 + 0.08, d / 2 + 0.08, h))
    hip_roof(fr, coll, roofm, capm, w, d, h, min(w, d) * 0.3)
    # водосточная труба на углу
    pipe = pmat('pipe', (130, 112, 96), 0.5)
    fr.box(coll, pipe, (w / 2 - 0.12, -d / 2 - 0.14, 0), (w / 2 - 0.02, -d / 2 - 0.04, h))
    # фасад: окна по этажам, дверь
    n = max(2, int(round(w / 2.4)))
    for fl in range(floors):
        for k in range(n):
            cx = -w / 2 + (k + 0.5) * w / n
            if fl == 0 and abs(cx - door_at) < w / n / 2:
                door(FrameOff(fr, (0, -d / 2, 0)), coll, cx, w, rng)
                continue
            bal = balcony and fl == floors - 1 and k == n // 2
            window(FrameOff(fr, (0, -d / 2, 0)), coll, cx, fl * fh + 0.95, 1.25 if fl else 1.4, 1.5, 'front',
                   rng, flower_p=flowers if not bal else 0, balcony=bal)
    if side_windows:
        m = max(1, int(round(d / 3.0)))
        for fl in range(floors):
            for k in range(m):
                cy = -d / 2 + (k + 0.5) * d / m
                window(FrameOff(fr, (w / 2, 0, 0)), coll, cy, fl * fh + 0.95, 1.0, 1.4, 'side', rng,
                       flower_p=flowers * 0.6)
    return fr


class FrameOff(Frame):
    """Та же система дома, сдвинутая к грани."""
    def __init__(self, parent, off):
        self.R = parent.R
        self.o = parent.tf([off])[0]


# --- рельеф и улица ---------------------------------------------------------------

def terrain_z(Y):
    """Высота земли от глубины: двор 0, улица 0,1…0,3, терраса 2,0 (Y≥49),
    склон ко второму ряду (5,5 при Y≥105), дальше холмы — отдельно."""
    Y = np.asarray(Y, float)
    z = np.where(Y < 30, 0.0, 0.15)
    z = np.where(Y >= 48.6, 2.0, z)
    ramp = np.clip((Y - 92) / 14, 0, 1)
    z = z + 3.5 * (3 * ramp ** 2 - 2 * ramp ** 3)
    return z


def ground(coll, Y0, Y1, n, mat, zfun, xs=(-0.62, -0.30), cols=36):
    Ys = np.geomspace(Y0, Y1, n)
    V = []
    for Y in Ys:
        for t in np.linspace(0, 1, cols):
            x = (xs[0] + (xs[1] - xs[0]) * t) * Y
            V.append((x, Y, float(zfun(Y, x))))
    V = np.array(V)
    F = []
    for i in range(n - 1):
        for j in range(cols - 1):
            a = i * cols + j
            F.append((a, a + 1, a + cols + 1, a + cols))
    ACC.add(coll, mat, V, np.array(F))


def build():
    rng = np.random.default_rng(208)
    for c in LAYERS:
        if c not in bpy.data.collections:
            cc = bpy.data.collections.new(c)
            bpy.context.scene.collection.children.link(cc)

    # листва — четыре породы
    leaf_mat('leaf_yard', (24, 52, 14), (70, 118, 32), (150, 186, 70), transl=0.45, glow=0.05)
    leaf_mat('leaf_street', (28, 58, 22), (74, 116, 44), (140, 170, 80), transl=0.4, glow=0.06)
    leaf_mat('leaf_garden', (30, 66, 20), (78, 126, 40), (150, 190, 80), transl=0.4, glow=0.08)
    leaf_mat('leaf_far', (52, 80, 60), (84, 112, 78), (130, 150, 104), transl=0.3, glow=0.12)
    leaf_mat('leaf_hedge', (26, 60, 24), (60, 104, 40), (120, 160, 70), transl=0.35, glow=0.08)
    bark = pmat('bark', (88, 66, 50), 0.9, noise=0.35, nscale=20)
    bark_far = pmat('bark_far', (98, 84, 72), 0.9)
    for nm, rgb in [('fl_pink', (238, 128, 160)), ('fl_red', (214, 70, 64)), ('fl_yellow', (248, 200, 70)),
                    ('fl_coral', (244, 140, 100)), ('fl_lilac', (186, 140, 210))]:
        pmat(nm, rgb, 0.6)

    # ---- ДАЛЬ: холмы с лесом, второй ряд домов ----
    grass_far = pmat('grass_far', (96, 128, 66), 0.95, noise=0.3, nscale=0.05)

    def hill_z(Y, x):
        Y = float(Y)
        base = float(terrain_z(Y))
        if Y < 160:
            return base
        t = min(1.0, (Y - 160) / 260)
        ridge = 34 + 10 * math.sin(x * 0.021 + 1.3) + 6 * math.sin(x * 0.057 + 0.4)
        return base + ridge * (3 * t * t - 2 * t * t * t)
    ground('far', 95, 900, 70, grass_far, hill_z, xs=(-0.62, -0.32), cols=60)
    # лес по холмам: деревья-шапки из листьев (крупный лист, мало веток)
    k = 0
    for Y in np.geomspace(200, 620, 34):
        for u in np.linspace(70, 260, 9) + rng.uniform(-12, 12, 9):
            x = (u - S.VP[0]) / S.F_PX * Y
            z = hill_z(Y, x)
            hgt = rng.uniform(9, 15)
            cr = hgt * rng.uniform(0.28, 0.38)
            lf = 0.0042 * Y
            tree('far', f'ft{k}', (x, Y, z - 0.5), 1000 + k, hgt, (x, Y, z + hgt * 0.62),
                 (cr, cr, cr * 0.9), 0.3, MATS['leaf_far'], bark_far, leaf=lf, leaf_den=0.35,
                 levels=2, kids=(4, 6), tropism=0.4)
            k += 1
    # второй ряд домов на склоне — крыши выглядывают
    walls2 = [(236, 222, 194), (232, 206, 176), (240, 226, 186), (226, 210, 184), (238, 214, 180)]
    roofs2 = [(176, 88, 58), (160, 80, 54), (186, 104, 66), (150, 74, 52), (170, 96, 60)]
    for k, (u, Y, w, fl) in enumerate([(96, 118, 9.0, 2), (138, 126, 8.0, 3), (182, 116, 8.5, 2),
                                       (226, 128, 9.0, 2), (262, 120, 8.0, 3)]):
        p = at(u, Y)
        z = float(terrain_z(Y))
        house('far', f'r2_{k}', p, -math.pi / 2 * 0 + rng.uniform(-0.15, 0.15), w, 8.0, fl,
              walls2[k], roofs2[k], rng, z0=z, door_at=0.0, balcony=False, flowers=0.0)
    for k, (u, Y) in enumerate([(118, 108), (160, 112), (205, 110), (244, 114)]):
        p = at(u, Y)
        z = float(terrain_z(Y))
        h = rng.uniform(6, 8)
        tree('far', f'r2t{k}', p + [0, 0, z], 1100 + k, h, p + [0, 0, z + h * 0.62],
             (h * 0.3, h * 0.3, h * 0.28), 0.18, MATS['leaf_street'], bark, leaf=0.35, leaf_den=0.7,
             levels=3, kids=(3, 4))

    # ---- УЛИЦА: дорога, подпорная стенка, дома, фонарь, деревья ----
    asphalt = pmat('asphalt', (92, 92, 96), 0.9, noise=0.15, nscale=2)
    walk = pmat('sidewalk', (184, 172, 156), 0.9, noise=0.15, nscale=3)
    lawn = pmat('lawn', (92, 134, 48), 0.95, noise=0.35, nscale=0.4)
    stone = pmat('wall_stone', (176, 158, 134), 0.9, noise=0.35, nscale=2.5)
    ground('street', 28, 36, 6, walk, lambda Y, x: 0.16)
    ground('street', 36, 44, 6, asphalt, lambda Y, x: 0.12)
    ground('street', 44, 48.6, 4, walk, lambda Y, x: 0.16)
    ground('street', 48.6, 96, 30, lawn, lambda Y, x: 2.0 + 0.02 * math.sin(x))
    # подпорная стенка с лестницами к домам
    Yw = 48.6
    for i in range(14):
        u0 = 40 + i * 20
        a, b = at(u0, Yw), at(u0 + 20, Yw)
        ACC.add('street', stone, box_v((a[0], Yw - 0.4, 0), (b[0], Yw, 2.05)), BOX_F)
        ACC.add('street', pmat('coping', (204, 192, 172), 0.8), box_v((a[0], Yw - 0.5, 2.0), (b[0], Yw + 0.05, 2.18)), BOX_F)
    # дома первого ряда (фасад к улице, к −y, слегка развёрнуты к нам)
    H1 = at(58, 60.0)
    house('street', 'h1', H1 + [0, 3.5, 0], 0.30, 7.6, 7.0, 2,
          (240, 226, 196), (190, 92, 58), rng, z0=2.0, door_at=2.1, balcony=True, flowers=0.6)
    H2 = at(238, 90.0)
    house('street', 'h2', H2 + [0, 3.5, 0], 0.30, 8.0, 7.0, 2,
          (238, 212, 180), (172, 84, 56), rng, z0=2.0, door_at=-1.6, balcony=True, flowers=0.6)
    # лестницы в стенке к дверям
    stepm = pmat('step_stone', (176, 166, 150), 0.9, noise=0.2, nscale=8)
    for u in (112, 194):
        p = at(u, Yw)
        for s in range(7):
            ACC.add('street', stepm, box_v((p[0] - 0.7, Yw - 0.4 - (6 - s) * 0.3, 0), (p[0] + 0.7, Yw - 0.4 - (6 - s) * 0.3 + 0.3, (s + 1) * 0.29)), BOX_F)
    # живая изгородь кусками и деревья у домов
    hedge = MATS['leaf_hedge']
    for k, u in enumerate([75, 98, 150, 182, 238, 270]):
        p = at(u, 50.2)
        tree('street', f'hedge{k}', p + [0, 0, 2.0], 300 + k, 1.0, p + [0, 0, 2.55],
             (0.9, 0.6, 0.45), 0.04, hedge, bark, leaf=0.16, leaf_den=1.6, levels=2, kids=(4, 6),
             stems=5, tropism=0.4)
    for k, (u, Y, h) in enumerate([(178, 70.0, 7.5), (60, 72.0, 6.5), (268, 90.0, 8.0)]):
        p = at(u, Y)
        tree('street', f'st{k}', p + [0, 0, 2.0], 400 + k, h, p + [0, 0, 2.0 + h * 0.66],
             (h * 0.27, h * 0.27, h * 0.3), 0.16, MATS['leaf_street'], bark, leaf=0.2,
             leaf_den=1.0, levels=4, kids=(3, 4))
    # фонарь на тротуаре
    metal = pmat('lamp_metal', (64, 72, 70), 0.4, metal=0.6)
    lampg = pmat('lamp_glass', (252, 238, 200), 0.2)
    p = at(150, 38.5)
    segs = [(p + [0, 0, 0.1], p + [0, 0, 4.3], 0.07, 0.05)]
    for i in range(8):            # изогнутый кронштейн
        a0, a1 = i / 8 * math.pi / 2, (i + 1) / 8 * math.pi / 2
        c0 = p + [0, 0, 4.3] + np.array([0.45 * (1 - math.cos(a0)), 0, 0.45 * math.sin(a0)])
        c1 = p + [0, 0, 4.3] + np.array([0.45 * (1 - math.cos(a1)), 0, 0.45 * math.sin(a1)])
        segs.append((c0, c1, 0.035, 0.035))
    segs.append((p + [0.45, 0, 4.75], p + [0.9, 0, 4.75], 0.035, 0.035))
    V, F = cyl_segments(segs, 8)
    ACC.add('street', metal, V, F)
    hp = p + [0.9, 0, 4.75]
    ACC.add('street', metal, box_v(hp + [-0.22, -0.22, -0.1], hp + [0.22, 0.22, 0.02]), BOX_F)
    ACC.add('street', lampg, box_v(hp + [-0.16, -0.16, -0.42], hp + [0.16, 0.16, -0.1]), BOX_F)
    ACC.add('street', metal, box_v(p + [-0.14, -0.14, 0.1], p + [0.14, 0.14, 0.8]), BOX_F)

    # ---- ДВОР: забор, кусты с цветами ----
    wood = pmat('fence_wood', (176, 128, 84), 0.75, noise=0.25, nscale=12)
    wood2 = pmat('fence_wood2', (150, 106, 68), 0.8, noise=0.25, nscale=12)
    Yf = 13.0
    xa, xb = at(80, Yf)[0], at(280, Yf)[0]
    x = xa
    k = 0
    while x < xb:
        hk = 0.90 + 0.015 * math.sin(k * 1.7)
        ACC.add('yard', wood, box_v((x, Yf, 0), (x + 0.085, Yf + 0.025, hk)), BOX_F)
        # заострённый верх
        Vt = np.array([(x, Yf, hk), (x + 0.085, Yf, hk), (x + 0.0425, Yf, hk + 0.07),
                       (x, Yf + 0.025, hk), (x + 0.085, Yf + 0.025, hk), (x + 0.0425, Yf + 0.025, hk + 0.07)])
        ACC.add('yard', wood, Vt, np.array([(0, 1, 2), (3, 5, 4)]))
        ACC.add('yard', wood, Vt, np.array([(0, 2, 5, 3), (1, 4, 5, 2)]))
        x += 0.14
        k += 1
    for z in (0.3, 0.66):
        ACC.add('yard', wood2, box_v((xa, Yf + 0.025, z), (xb, Yf + 0.065, z + 0.08)), BOX_F)
    for x in np.arange(xa, xb, 1.8):
        ACC.add('yard', wood2, box_v((x, Yf + 0.025, 0), (x + 0.1, Yf + 0.11, 0.98)), BOX_F)
        ACC.add('yard', wood2, box_v((x - 0.01, Yf + 0.015, 0.98), (x + 0.11, Yf + 0.12, 1.02)), BOX_F)
    lawn_y = pmat('lawn_yard', (88, 134, 46), 0.95, noise=0.35, nscale=0.6)
    ground('yard', 6, 28, 12, lawn_y, lambda Y, x: 0.0)
    # кусты за забором — ветвистые, с цветами
    leafg = MATS['leaf_garden']
    for k, (u, Y, r, h, fl) in enumerate([
            (118, 16.0, 0.75, 1.45, ('fl_pink', 260, 0.05)),
            (146, 22.0, 0.6, 1.2, ('fl_yellow', 160, 0.05)),
            (204, 19.0, 0.8, 1.35, ('fl_coral', 220, 0.05)),
            (98, 24.0, 0.7, 1.5, ('fl_lilac', 200, 0.055))]):
        p = at(u, Y)
        tree('yard', f'bush{k}', p, 200 + k, h, p + [0, 0, h * 0.58], (r, r, h * 0.45),
             0.025, leafg, bark, leaf=0.065, leaf_den=1.7, levels=3, kids=(3, 5), stems=6,
             tropism=0.35, flowers=(MATS[fl[0]], fl[1], fl[2]))

    # ---- ДЕРЕВО ДВОРА: ствол правее окна, крона в правую створку ----
    p = at(292, 25.0)
    tree('tree', 'yard_tree', p, 77, 8.0, p + [-0.25, 0, 6.0], (2.5, 2.4, 2.0), 0.26,
         MATS['leaf_yard'], bark, leaf=0.085, leaf_den=1.0, levels=5, kids=(4, 6), tropism=0.15,
         spread=1.05, gravity=0.3)

    ACC.flush()
    for m in bpy.data.materials:
        if m.name.startswith(('cloud', 'sun_disc')):
            continue
        haze_wrap(m)
    for c in LAYERS:
        for ob in bpy.data.collections[c].objects:
            ob.visible_shadow = c not in ('clouds', 'sky', 'far') or ob.type == 'MESH'


# --- облака, небо, солнце -------------------------------------------------------

def cloud_material():
    m = bpy.data.materials.get('cloud_vol')
    if m:
        return m
    m = bpy.data.materials.new('cloud_vol')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    vol = nt.nodes.new('ShaderNodeVolumePrincipled')
    vol.inputs['Color'].default_value = (0.86, 0.86, 0.88, 1)
    vol.inputs['Anisotropy'].default_value = 0.4
    tc = nt.nodes.new('ShaderNodeTexCoord')
    noise = nt.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 0.13
    noise.inputs['Detail'].default_value = 10
    noise.inputs['Roughness'].default_value = 0.62
    nt.links.new(tc.outputs['Object'], noise.inputs['Vector'])
    # плотность: шум минус расстояние от центра шара (мягкий край)
    mr = nt.nodes.new('ShaderNodeMapRange')
    mr.inputs['From Min'].default_value = 0.42
    mr.inputs['From Max'].default_value = 0.62
    mr.inputs['To Max'].default_value = 0.5
    nt.links.new(noise.outputs['Fac'], mr.inputs['Value'])
    nt.links.new(mr.outputs['Result'], vol.inputs['Density'])
    nt.links.new(vol.outputs[0], out.inputs['Volume'])
    return m


def cloud(name, u, v, w, h, dist, seed):
    r = np.random.default_rng(seed)
    dvec = Vector(((u - S.VP[0]) / S.F_PX, 1.0, (S.VP[1] - v) / S.F_PX)).normalized()
    c = Vector((0, 0, EYE)) + dvec * dist
    side = Vector((1, 0, 0))
    m = cloud_material()
    lobes = 11
    for i in range(lobes):
        t = (i + 0.5) / lobes
        lx = (t - 0.5) * w * 0.9 + r.uniform(-2, 2)
        rr = h * (0.36 + 0.4 * math.sin(math.pi * t)) * r.uniform(0.75, 1.1)
        lz = rr * 0.5 + r.uniform(0, h * 0.18)
        loc = c + side * lx + Vector((0, r.uniform(-6, 6), lz - h * 0.3))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=rr, location=loc)
        ob = bpy.context.active_object
        ob.name = f'{name}_{i}'
        ob.scale = (1, 1, 0.72)
        ob.data.materials.append(m)
        for cc in ob.users_collection:
            cc.objects.unlink(ob)
        bpy.data.collections['clouds'].objects.link(ob)
        ob.visible_shadow = False


def clouds():
    # (u, v центра в кадре, ширина м, высота м, расстояние м, seed) — по всей ширине
    # кадра, чтобы приложение вело полосу облаков через окно.
    for k, (u, v, w, h, dist, seed) in enumerate([
            (40, 470, 52, 20, 400, 11), (199, 318, 11, 4.5, 430, 12), (150, 560, 30, 10, 330, 13),
            (330, 400, 58, 22, 420, 14), (480, 560, 40, 15, 350, 15), (600, 290, 70, 26, 450, 16),
            (760, 480, 50, 19, 400, 17), (880, 360, 46, 18, 380, 18)]):
        cloud(f'cl{k}', u, v, w, h, dist, seed)


def sky_world(strength=0.32, dust=0.6):
    sc = bpy.context.scene
    world = bpy.data.worlds.new('outdoor')
    world.use_nodes = True
    sc.world = world
    nt = world.node_tree
    sky = nt.nodes.new('ShaderNodeTexSky')
    sky.sky_type = 'NISHITA'
    sky.sun_disc = False
    sky.sun_elevation = math.radians(22)
    sky.sun_rotation = math.radians(115)
    sky.altitude = 200
    sky.air_density = 1.0
    sky.dust_density = dust
    sky.ozone_density = 1.0
    bg = nt.nodes['Background']
    bg.inputs['Strength'].default_value = strength
    nt.links.new(sky.outputs['Color'], bg.inputs['Color'])
    # для лучей камеры небо глубже (ярче не надо — белело у горизонта)
    cam_bg = nt.nodes.new('ShaderNodeBackground')
    cam_bg.inputs['Strength'].default_value = CAM_SKY
    nt.links.new(sky.outputs['Color'], cam_bg.inputs['Color'])
    lp = nt.nodes.new('ShaderNodeLightPath')
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(lp.outputs['Is Camera Ray'], mix.inputs[0])
    nt.links.new(bg.outputs[0], mix.inputs[1])
    nt.links.new(cam_bg.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], nt.nodes['World Output'].inputs['Surface'])


def sun_disc():
    m = bpy.data.materials.new('sun_disc')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = (1.0, 0.96, 0.84, 1)
    em.inputs['Strength'].default_value = 5.0
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    sdir = Vector(((SUN_UV[0] - S.VP[0]) / S.F_PX, 1.0, (S.VP[1] - SUN_UV[1]) / S.F_PX)).normalized()
    bpy.ops.mesh.primitive_uv_sphere_add(radius=500 * 0.0062, location=Vector((0, 0, EYE)) + sdir * 500)
    ob = bpy.context.active_object
    ob.name = 'sun_disc'
    ob.data.materials.append(m)
    for cc in ob.users_collection:
        cc.objects.unlink(ob)
    bpy.data.collections['sky'].objects.link(ob)
    ob.visible_shadow = False
    ob.visible_diffuse = False
    ob.visible_glossy = False


def lights():
    sc = bpy.context.scene
    # то же солнце, что светит в комнату (scene.lights)
    sun = bpy.data.lights.new('sun', 'SUN')
    sun.energy = 4.2
    sun.angle = math.radians(1.0)
    sun.color = (1.0, 0.92, 0.80)
    ob = bpy.data.objects.new('sun', sun)
    ob.rotation_euler = Vector((1.1, -1.9, -1.6)).normalized().to_track_quat('-Z', 'Y').to_euler()
    sc.collection.objects.link(ob)
    # отражённый свет улицы со стороны дома (только улица; комнату не трогает)
    f = bpy.data.lights.new('street_fill', 'SUN')
    f.energy = 0.9
    f.angle = math.radians(40)
    f.color = (1.0, 0.95, 0.88)
    f.use_shadow = False
    ob = bpy.data.objects.new('street_fill', f)
    ob.rotation_euler = Vector((-0.6, 1.0, -0.35)).normalized().to_track_quat('-Z', 'Y').to_euler()
    sc.collection.objects.link(ob)


def set_border(wide=False):
    """Рамка окна; wide — облака во всю ширину кадра и с запасом EXT по бокам.

    Запас — тот же кадр, только шире: фокус в пикселях не меняется
    (sensor_fit VERTICAL), сдвиг объектива пересчитан так, чтобы точка схода
    осталась в столбце VP[0] + EXT."""
    sc = bpy.context.scene
    cam = sc.camera.data
    width = S.W_PX + 2 * EXT if wide else S.W_PX
    sc.render.resolution_x = width
    cam.shift_x = -(S.VP[0] + (EXT if wide else 0) - width / 2) / max(width, S.H_PX)
    sc.render.use_border = True
    sc.render.use_crop_to_border = True
    sc.render.border_min_x = 0.0 if wide else U0 / S.W_PX
    sc.render.border_max_x = 1.0 if wide else U1 / S.W_PX
    sc.render.border_min_y = 1 - V1 / S.H_PX
    sc.render.border_max_y = 1 - V0 / S.H_PX


def show(colls):
    for c in LAYERS:
        for ob in bpy.data.collections[c].objects:
            ob.visible_camera = c in colls
            ob.hide_render = False


def render(out, scale=2.0, samples=128, jobs=('sky', 'clouds', 'far', 'street', 'yard', 'tree')):
    out = pathlib.Path(out)
    out.mkdir(parents=True, exist_ok=True)
    S.reset()
    for c in ('walls', 'floor', 'trim', 'ceiling', 'view', 'curtains', 'shell', 'bounce'):
        if c in bpy.data.collections:
            bpy.data.collections.remove(bpy.data.collections[c])
    build()
    clouds()
    sun_disc()
    lights()
    S.camera()
    sky_world()
    S.setup_render(scale, samples)
    sc = bpy.context.scene
    sc.cycles.volume_step_rate = 1.5
    sc.cycles.max_bounces = 6
    sc.cycles.transparent_max_bounces = 8
    for job in jobs:
        sc.render.film_transparent = job not in ('sky', 'full')
        set_border(wide=job == 'clouds')
        if job == 'full':
            show(set(LAYERS))
        else:
            show({job})
        S.render_png(out / f'{job}.png')
        print('слой', job, flush=True)


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', required=True)
    ap.add_argument('--scale', type=float, default=2.0)
    ap.add_argument('--samples', type=int, default=128)
    ap.add_argument('--only', default='sky,clouds,far,street,yard,tree')
    a = ap.parse_args(argv)
    render(a.out, a.scale, a.samples, a.only.split(','))


if __name__ == '__main__':
    main()
