"""Ласточка для оживления окна — спрайты взмаха крыльев (Blender, без генераций).

Деревенская ласточка: тёмно-синяя спина, рыжее горлышко, кремовое брюшко,
вильчатый хвост с косицами. Вид чуть снизу-сбоку, летит вправо.
Кадры: swallow_0…5.png (цикл взмаха) + swallow_glide.png, 160 × 128, прозрачный фон.
window_pack.py собирает их в одну ленту swallows.webp (кадр 80 × 64).

Запуск:  python tool/nursery3d/outdoor_swallow.py <папка>
"""
import math
import pathlib
import sys

import bpy
import numpy as np
from mathutils import Vector, Euler

OUT = pathlib.Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def mat(name, rgb, rough=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    c = [((x / 255 + 0.055) / 1.055) ** 2.4 for x in rgb]
    b.inputs['Base Color'].default_value = (*c, 1)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Specular IOR Level'].default_value = 0.5
    return m


BACK = mat('back', (34, 42, 66), 0.35)
THROAT = mat('throat', (168, 72, 46))
BELLY = mat('belly', (232, 214, 186))


def ellipsoid(name, loc, scale, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = scale
    ob.rotation_euler = rot
    ob.data.materials.append(m)
    bpy.ops.object.shade_smooth()
    return ob


def flat(name, pts, m, thick=0.01):
    """Пластина по контуру (крыло, хвост) с небольшой толщиной."""
    me = bpy.data.meshes.new(name)
    n = len(pts)
    V = [(x, y, z) for x, y, z in pts] + [(x, y, z - thick) for x, y, z in pts]
    F = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    F += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    me.from_pydata(V, [], F)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    ob.data.materials.append(m)
    return ob


# тело вдоль +x (голова к +x), размах крыльев по y
body = ellipsoid('body', (0, 0, 0), (0.55, 0.16, 0.15), BACK)
belly = ellipsoid('belly', (-0.02, 0, -0.035), (0.46, 0.13, 0.11), BELLY)
head = ellipsoid('head', (0.5, 0, 0.03), (0.16, 0.13, 0.13), BACK)
throat = ellipsoid('throat', (0.55, 0, -0.04), (0.10, 0.09, 0.07), THROAT)
beak = ellipsoid('beak', (0.67, 0, 0.02), (0.05, 0.025, 0.02), BACK)
# хвост: вилка с косицами
tail = flat('tail', [(-0.45, 0.05, 0), (-1.25, 0.20, 0), (-0.85, 0.03, 0), (-0.85, -0.03, 0),
                     (-1.25, -0.20, 0), (-0.45, -0.05, 0)], BACK, 0.012)


def wing(side):
    s = 1 if side > 0 else -1
    # серповидное крыло: передний край выгнут, кончик острый, отведён назад
    pts = [(0.18, 0.08 * s, 0), (0.25, 0.45 * s, 0), (0.12, 0.85 * s, 0), (-0.15, 1.25 * s, 0),
           (-0.32, 1.32 * s, 0), (-0.22, 1.05 * s, 0), (-0.18, 0.6 * s, 0), (-0.15, 0.08 * s, 0)]
    if s < 0:
        pts = pts[::-1]
    ob = flat(f'wing{side}', pts, BACK, 0.015)
    piv = bpy.data.objects.new(f'wpiv{side}', None)
    sc.collection.objects.link(piv)
    piv.location = (0.02, 0.07 * s, 0.02)
    ob.parent = piv
    ob.location = (-0.02, -0.07 * s, -0.02)
    return piv


wl, wr = wing(1), wing(-1)
bird = bpy.data.objects.new('bird', None)
sc.collection.objects.link(bird)
for ob in list(sc.collection.objects):
    if ob is not bird and ob.parent is None and ob.type in ('MESH', 'EMPTY'):
        ob.parent = bird
# вид чуть снизу-сбоку, летит вправо
bird.rotation_euler = Euler((math.radians(-24), math.radians(4), math.radians(-6)), 'XYZ')

cam = bpy.data.cameras.new('cam')
cam.type = 'ORTHO'
cam.ortho_scale = 3.4
co = bpy.data.objects.new('cam', cam)
co.location = (0, 0, -10)
co.rotation_euler = (math.radians(180), 0, 0)
sc.collection.objects.link(co)
sc.camera = co

sun = bpy.data.lights.new('sun', 'SUN')
sun.energy = 3.5
sun.color = (1.0, 0.94, 0.84)
so = bpy.data.objects.new('sun', sun)
so.rotation_euler = Vector((0.5, 0.6, -1.0)).normalized().to_track_quat('-Z', 'Y').to_euler()
sc.collection.objects.link(so)
world = bpy.data.worlds.new('w')
world.use_nodes = True
world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.55, 0.68, 0.9, 1)
world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.8
sc.world = world

sc.render.engine = 'CYCLES'
sc.cycles.samples = 48
sc.cycles.use_denoising = True
sc.render.film_transparent = True
sc.render.resolution_x, sc.render.resolution_y = 160, 128
sc.view_settings.view_transform = 'Standard'
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGBA'

poses = [(70, 'swallow_0'), (35, 'swallow_1'), (0, 'swallow_2'), (-35, 'swallow_3'), (-60, 'swallow_4'),
         (-20, 'swallow_5'), (12, 'swallow_glide')]
for ang, name in poses:
    wl.rotation_euler = (math.radians(ang), 0, 0)
    wr.rotation_euler = (math.radians(-ang), 0, 0)
    # в планировании крылья чуть назад
    sweep = math.radians(-18 if name == 'swallow_glide' else 0)
    wl.rotation_euler.z = sweep
    wr.rotation_euler.z = -sweep
    sc.render.filepath = str(OUT / f'{name}.png')
    bpy.ops.render.render(write_still=True)
print('ok')
