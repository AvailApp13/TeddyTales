"""Горшок малышу стадии 2 (п. 26 docs/plan-2026-12-12.md): модель в комнате
ванной, камера и свет — tool/bath3d/scene.py (bpy 4.5 в системном python3).
Три прохода на каждый цвет, слой собирает tool/bath3d/potty_layer.py:

    python3 tool/bath3d/potty.py -- <out.png> <r,g,b> <x м> <y м> <A|B|alpha>

A — комната с горшком, B — без горшка (для тени), alpha — только горшок
(и след дна на полу <out.png>.foot.json). Нынешние: x -0,02, y 2,40;
мальчик 140,190,232, девочка 242,172,198. Паспорт — docs/bath3d.md, «Горшок».
"""
import math
import sys


import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
import scene  # noqa: E402

argv = sys.argv[sys.argv.index('--') + 1:]
OUT = argv[0]
RGB = [int(c) for c in argv[1].split(',')]
X0 = float(argv[2])
Y0 = float(argv[3])
MODE = argv[4]          # A | B | alpha

scene.build()
scene.lights()
cam = scene.camera()
scene.setup_render(1.0, 96)
sc = bpy.context.scene
sc.render.film_transparent = MODE == 'alpha'

coll = bpy.data.collections.new('potty')
sc.collection.children.link(coll)


def lin(c):
    return scene.srgb_to_linear(c)


def plastic(name, rgb, rough=0.32):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*lin(rgb), 1)
    b.inputs['Roughness'].default_value = rough
    # мягкий «рисованный» пластик: часть цвета светится сама — тени не
    # уходят в черноту, как у предметов на картинке комнаты
    b.inputs['Emission Color'].default_value = (*lin(rgb), 1)
    b.inputs['Emission Strength'].default_value = 0.3
    if 'Coat Weight' in b.inputs:
        b.inputs['Coat Weight'].default_value = 0.25
        b.inputs['Coat Roughness'].default_value = 0.2
    return m


def tint(rgb, k):
    """k > 0 — светлее к белому, k < 0 — темнее."""
    if k >= 0:
        return tuple(int(c + (255 - c) * k) for c in rgb)
    return tuple(int(c * (1 + k)) for c in rgb)


body_m = plastic('body', tuple(RGB))
rim_m = plastic('rim', tint(RGB, 0.35), rough=0.28)
inner_m = plastic('inner', tint(RGB, -0.12), rough=0.4)


def link(ob):
    coll.objects.link(ob)
    return ob


def ellipse_ring(bm, rx, ry, z, n=96):
    return [bm.verts.new((rx * math.cos(2 * math.pi * i / n), ry * math.sin(2 * math.pi * i / n), z))
            for i in range(n)]


def lofted(name, rings, mat, cap_bottom=True, crease=0):
    """Тело вращения по эллипсам: rings = [(rx, ry, z), …] снизу вверх.
    crease — сколько нижних колец не сглаживать (плоская ножка на полу)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    loops = [ellipse_ring(bm, *r) for r in rings]
    n = len(loops[0])
    for a, b in zip(loops, loops[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    if cap_bottom:
        bm.faces.new(list(reversed(loops[0])))
    if crease:
        cl = bm.edges.layers.float.new('crease_edge')
        bm.edges.ensure_lookup_table()
        keep = {v for loop in loops[:crease] for v in loop}
        for e in bm.edges:
            if all(v in keep for v in e.verts):
                e[cl] = 1.0
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.use_smooth = True
    sub = ob.modifiers.new('sub', 'SUBSURF')
    sub.levels = sub.render_levels = 2
    return ob


# Размеры горшка (м): ширина 0,40, глубина 0,34, сиденье 0,19.
W, DPT, H = 0.265, 0.215, 0.215
# Ножка-основание чуть шире, тело к верху расширяется, сверху — валик.
body = lofted('body', [
    # ножка — плоская: самая широкая кромка лежит прямо на полу (без
    # поднутрения, иначе под кромкой виден пол и горшок «парит»)
    (W * 0.84, DPT * 0.84, 0.0),
    (W * 0.84, DPT * 0.84, 0.010),
    (W * 0.80, DPT * 0.80, 0.030),
    (W * 0.88, DPT * 0.88, 0.09),
    (W * 0.97, DPT * 0.97, 0.15),
    (W * 1.00, DPT * 1.00, H - 0.014),
], body_m, crease=2)

# Валик сиденья — тор по эллипсу.
bpy.ops.mesh.primitive_torus_add(major_segments=96, minor_segments=24,
                                 major_radius=1.0, minor_radius=0.075,
                                 location=(0, 0, 0))
rim = bpy.context.active_object
bpy.context.scene.collection.objects.unlink(rim)
for c in rim.users_collection:
    c.objects.unlink(rim)
link(rim)
rim.scale = (W * 0.93, DPT * 0.93, 0.32)
rim.location = (0, 0, H - 0.004)
rim.data.materials.append(rim_m)
for p in rim.data.polygons:
    p.use_smooth = True

# Чаша внутри — тёмнее.
inner = lofted('inner', [
    (W * 0.55, DPT * 0.52, H - 0.10),
    (W * 0.80, DPT * 0.78, H - 0.02),
], inner_m)

# Спинка: дуга позади, от бока до бока, чуть отклонена назад.
me = bpy.data.meshes.new('back')
bm = bmesh.new()
arc = [math.radians(a) for a in range(20, 161, 4)]
rows = []
for z, k, lean in ((H - 0.02, 1.0, 0.0), (H + 0.06, 1.02, 0.015), (H + 0.12, 1.03, 0.03)):
    rows.append([bm.verts.new((W * k * math.cos(t), DPT * k * math.sin(t) + lean, z)) for t in arc])
for a, b in zip(rows, rows[1:]):
    for i in range(len(arc) - 1):
        bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
bm.to_mesh(me)
bm.free()
back = link(bpy.data.objects.new('back', me))
back.data.materials.append(body_m)
sol = back.modifiers.new('sol', 'SOLIDIFY')
sol.thickness = 0.022
sol.offset = 0
bev = back.modifiers.new('bev', 'BEVEL')
bev.width = 0.009
bev.segments = 4
sub = back.modifiers.new('sub', 'SUBSURF')
sub.levels = sub.render_levels = 2
for p in back.data.polygons:
    p.use_smooth = True

# Ручки по бокам — полукольца.
for side in (-1, 1):
    bpy.ops.mesh.primitive_torus_add(major_segments=48, minor_segments=16,
                                     major_radius=0.042, minor_radius=0.014)
    h = bpy.context.active_object
    for c in h.users_collection:
        c.objects.unlink(h)
    link(h)
    h.rotation_euler = (math.radians(90), 0, math.radians(90))
    h.location = (side * (W + 0.006), 0.0, H - 0.035)
    h.data.materials.append(rim_m)
    for p in h.data.polygons:
        p.use_smooth = True


# Брызговик спереди — язычок над валиком (так горшок узнаётся сразу).
def blob(name, loc, scale, mat, seg=32):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=1.0)
    ob = bpy.context.active_object
    for c in ob.users_collection:
        c.objects.unlink(ob)
    link(ob)
    ob.name = name
    ob.location = loc
    ob.scale = scale
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


blob('guard', (0, -DPT * 0.90, H + 0.012), (0.075, 0.03, 0.05), rim_m)

# Мордочка мишки спереди: кремовый круг, ушки, глазки и носик.
face_m = plastic('face', (250, 236, 214), rough=0.4)
dark_m = plastic('dark', (92, 64, 52), rough=0.3)
FY = -DPT * 0.935
blob('face', (0, FY, 0.098), (0.058, 0.012, 0.047), face_m)
for sx in (-1, 1):
    blob('ear', (sx * 0.045, FY + 0.004, 0.14), (0.02, 0.01, 0.02), face_m)
    blob('eye', (sx * 0.02, FY - 0.011, 0.108), (0.0065, 0.004, 0.0075), dark_m, seg=16)
blob('nose', (0, FY - 0.012, 0.09), (0.009, 0.004, 0.0065), dark_m, seg=16)

# Горшок — ровно на пол: сглаживание (Subdivision) подтягивает нижнюю кромку
# вверх, поэтому опускаем по настоящей (вычисленной) нижней точке.
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
low = 1e9
foot = []
for ob in coll.objects:
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    for v in me.vertices:
        co = ob.matrix_world @ v.co
        low = min(low, co.z)
        foot.append((co.x, co.y, co.z))
    ev.to_mesh_clear()
for ob in coll.objects:
    ob.location.z -= low
# след дна на полу: точки модели не выше 3 мм над полом
import json
ring = [(x, y) for x, y, z in foot if z - low < 0.003]
json.dump({'low_before': low, 'ring': ring}, open(OUT + '.foot.json', 'w'))
print('нижняя точка была на %.4f м, точек следа дна: %d' % (low, len(ring)))

# Горшок — на место.
for ob in coll.objects:
    ob.location = (ob.location.x + X0, ob.location.y + Y0, ob.location.z)

# A — всё видно; B — горшка нет; alpha — камере виден только горшок.
for c in bpy.data.collections:
    for ob in c.objects:
        if c.name == 'potty':
            ob.hide_render = MODE == 'B'
            ob.visible_camera = True
        elif MODE == 'alpha':
            ob.visible_camera = False
        elif c.name in ('walls', 'floor', 'ceiling'):
            ob.visible_camera = True

# Рамка рендера — вокруг горшка (быстрее).
bpy.context.view_layer.update()
us, vs = [], []
for ob in coll.objects:
    if ob.hide_render and MODE != 'B':
        continue
    for co in ob.bound_box:
        u, v = scene.project(cam, ob.matrix_world @ Vector(co))
        us.append(u)
        vs.append(v)
pad = 90
u0, u1 = max(0, min(us) - pad), min(scene.W_PX, max(us) + pad)
v0, v1 = max(0, min(vs) - pad), min(scene.H_PX, max(vs) + pad)
sc.render.use_border = True
sc.render.use_crop_to_border = False
sc.render.border_min_x = u0 / scene.W_PX
sc.render.border_max_x = u1 / scene.W_PX
sc.render.border_min_y = 1 - v1 / scene.H_PX
sc.render.border_max_y = 1 - v0 / scene.H_PX
print('горшок в кадре: u %.0f…%.0f, v %.0f…%.0f' % (min(us), max(us), min(vs), max(vs)))
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGBA'
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print('готово', OUT)
