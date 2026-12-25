"""Ванная в 3D: коробка комнаты (стены, пол, потолок, окно) по меркам
assets/rooms/bath.jpg.

Заказчик 03.12: ванную собрать как 3D-игровую — отделка стен (плитка разных
цветов или белая стена без плитки), пол, коврик, шторка и т. п. сменные,
нынешний вид и размеры сохраняются, а по паспорту размеров будущие варианты
(раковины, лампы, полки, унитазы, ванны, шторки) встают на то же место и в тот
же размер без новых замеров.

Этот файл — только КОРОБКА комнаты. Сантехника, полки, окно, зеркало, лампа,
коврик — «вещи-картинки в 3D» (как tool/nursery3d/items.py build_standee):
вырезаны из утверждённого исходника и стоят на своих местах, Blender даёт им
только тень. Поэтому коробка считается целиком, без дыр под вещи.

Запуск (Blender как модуль Python, `pip install bpy==4.5.14`):

    python3 tool/bath3d/scene.py --out <папка> [--scale 2] [--samples 32]
        [--only light,plain,masks,solo]

Рендер в 2× (1882 × 3344) — шов 4 мм выходит в 3 px, сборка уменьшает до
кадра; 32 сэмпла + OIDN, около 45 мин на 4 ядрах за всё.

Что считается (все стены и пол — белые, альбедо NEUTRAL; цвет и узор
кладёт tool/bath3d/compose.py):
  light.exr        — свет комнаты, стены с рельефом плитки (шов, скруглённая
                     кромка); потолок и вид в окне — в своём цвете;
  light_plain.exr  — то же, стены гладкие (для «белой стены без плитки»);
                     отношение light / light_plain — рельеф кромок плитки;
  mask_<класс>.png — покрытие класса с учётом того, что перед ним:
                     walls, floor, ceiling, view (вид в окне) и по граням
                     стен: back, left, right, reveal_head, reveal_far
                     (откосы окна).

Камера (обмер — assets_src/rooms/bath3d/measure.json): смотрит прямо на
заднюю стену, точка схода (480, 683) кадра 941 × 1672, потолок у задней стены
v = 147, пол у задней стены v = 1130,5, углы задней стены u = 177,6 и 812,0.
При потолке 2,6 м: K = 378,27 px/м, глаз 1,183 м, левая стена 0,799 м левее
камеры, правая 0,878 м правее. Фокус F не определяется по одной задней
стене, а картинка нарисована не в одной перспективе (пол — как при
F ≈ 1160, боковые стены и ванна — как при F ≈ 1710–1780); взят компромисс
F = 1450 px (60° по вертикали), задняя стена — в 3,833 м от камеры. Все
высоты и поперечные размеры от F не зависят, глубины ей пропорциональны.

Плитка — по картинке (швы сняты МНК, расхождение ≤ 1,3 px): задняя стена —
ровно 8 плиток 0,2096 м между углами, ряды 0,2225 м от потолка вниз (первый
шов на 5,7 мм ниже потолка); на боковых стенах ряды те же, а ширина плитки
вдоль стены 0,1789 м, первый шов — за 1,27 см до заднего угла (так столбцы
правой стены совпадают с картинкой при F = 1450: на картинке боковые стены
нарисованы «длиннее», чем позволяет одна перспектива). Ряды правой стены на
картинке сходятся в свою точку (464, 678): у края кадра (u 941) они
расходятся с 3D до 10 px — эту полосу телефоны срезают.

Свет (LIGHTS) подобран по картинке МНК: каждый источник считался отдельно
(--only solo), силы — по яркости чистых мест bath.jpg.
"""

import argparse
import math
import pathlib
import sys

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

# --- обмер кадра (px) --------------------------------------------------------
W_PX, H_PX = 941, 1672
VP = (480.0, 683.0)           # точка схода (глаз камеры) в кадре
F_PX = 1450.0                 # фокус, px (компромисс 1450 ± 300)
CEIL_V = 147.0                # потолок у задней стены
FLOOR_V = 1130.5              # пол у задней стены (виден в щели у тумбы)
CORNER_L, CORNER_R = 177.6, 812.0   # углы задней стены

# --- комната (м): x вправо, y вглубь от камеры, z вверх ------------------------
CEIL = 2.60                   # высота потолка
K = (FLOOR_V - CEIL_V) / CEIL         # px на метр у задней стены, 378,27
EYE = (FLOOR_V - VP[1]) / K           # высота глаза, 1,183
D = F_PX / K                          # задняя стена, 3,833
WL = (VP[0] - CORNER_L) / K           # левая стена левее камеры, 0,799
WR = (CORNER_R - VP[0]) / K           # правая стена правее камеры, 0,878
FRONT = -0.9                  # стена за камерой — за кадром

# Плитка стен (см. шапку). Ряды — от потолка вниз.
TILE_BACK = (CORNER_R - CORNER_L) / 8 / K    # 0,2096 — ширина на задней стене
TILE_SIDE = 0.1789                           # ширина вдоль боковых стен (МНК по
                                             # швам правой стены, ±0,6 px)
SIDE_S0 = -0.0127                            # первый шов боковой стены — «за» углом:
                                             # у угла столбец 0,166 м
TILE_Z = 84.18 / K                           # 0,2225 — высота ряда (МНК по швам)
TILE_Z0 = 0.0057                             # первый шов — на 5,7 мм ниже потолка
GROUT = 0.004                 # шов
EDGE = 0.0035                 # скругление кромки плитки
BUMP = 0.0016                 # глубина кромки для рельефа

# Окно в левой стене (обмер: проём на лице стены u 42…140, верх v 135…248,
# низ v 495…520; откос до рамы 0,08 м — по полосе верхнего откоса и по
# видимому дальнему откосу u 107…140, обе оценки сходятся).
WIN_Y0 = F_PX * WL / (VP[0] - 42.0)   # ближний край проёма, 2,646
WIN_Y1 = F_PX * WL / (VP[0] - 140.0)  # дальний край, 3,409
WIN_Z0 = 1.545                # низ проёма (подоконник)
WIN_Z1 = 2.195                # верх проёма
REVEAL = 0.08                 # глубина откоса до плоскости рамы

# Узор плитки по граням: s = P·a_s + b_s (м вдоль грани), t = P·a_t + b_t (м вниз
# от верхнего шва; у верхнего откоса окна — вглубь откоса); швы — на кратных
# size_s и size_t. Задняя стена — от левого угла; боковые — от заднего угла к
# камере; ряды на всех стенах общие.
FACE_MAP = {
    'back': ((1, 0, 0), WL, (0, 0, -1), CEIL - TILE_Z0, TILE_BACK, TILE_Z),
    'left': ((0, -1, 0), D - SIDE_S0, (0, 0, -1), CEIL - TILE_Z0, TILE_SIDE, TILE_Z),
    'right': ((0, -1, 0), D - SIDE_S0, (0, 0, -1), CEIL - TILE_Z0, TILE_SIDE, TILE_Z),
    'reveal_head': ((0, -1, 0), D - SIDE_S0, (-1, 0, 0), -WL, TILE_SIDE, TILE_Z),
    'reveal_far': ((-1, 0, 0), -WL, (0, 0, -1), CEIL - TILE_Z0, TILE_BACK, TILE_Z),
}
# Плоскости граней: (ось, значение) — по ним сборка находит точку под пикселем.
FACE_PLANE = {'back': (1, D), 'left': (0, -WL), 'right': (0, WR),
              'reveal_head': (2, WIN_Z1), 'reveal_far': (1, WIN_Y1)}

# Плафон (обмер: u 391…581, v 20…130; центр x 0,012, y 2,908; низ плафона
# z 2,292 — нарисован глубоким). Сам плафон — вещь-картинка; здесь его свет.
LAMP = (0.012, 2.908, 2.292)

NEUTRAL = 0.55                # альбедо стен и пола при расчёте света: ближе к
                              # плитке, чем белое, — меньше «белого» отражённого
                              # света в углах (на картинке углы темнее)

CLASSES = ('walls', 'floor', 'ceiling', 'view')
FACES = ('back', 'left', 'right', 'reveal_head', 'reveal_far')


def depth_left(u):
    """Глубина точки левой стены, видной в столбце u кадра."""
    return F_PX * WL / (VP[0] - u)


def depth_right(u):
    return F_PX * WR / (u - VP[0])


# --- сцена ---------------------------------------------------------------------

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for coll in CLASSES + ('shell',):
        c = bpy.data.collections.new(coll)
        bpy.context.scene.collection.children.link(c)


def srgb_to_linear(c):
    c = np.asarray(c, dtype=np.float64) / 255.0
    return tuple(np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4))


def material(name, color, rough=0.9, spec=0.2):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (*color, 1)
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Specular IOR Level'].default_value = spec
    return m


def _math(nt, op, a, b=None):
    n = nt.nodes.new('ShaderNodeMath')
    n.operation = op
    for k, x in enumerate((a, b)):
        if x is None:
            continue
        if isinstance(x, (int, float)):
            n.inputs[k].default_value = x
        else:
            nt.links.new(x, n.inputs[k])
    return n.outputs[0]


def _edge_dist(nt, coord, size):
    """Расстояние (м) от точки до ближайшего шва по одной оси."""
    f = _math(nt, 'FRACT', _math(nt, 'DIVIDE', coord, size))
    return _math(nt, 'MULTIPLY', _math(nt, 'MINIMUM', f, _math(nt, 'SUBTRACT', 1.0, f)), size)


def tile_material(name, a_s, b_s, a_t, b_t, size_s, size_t):
    """Белая стена с рельефом плитки: шов и скруглённая кромка — Bump по
    расстоянию до шва. Узор по точке стены: s = P·a_s + b_s (вдоль стены, м),
    t = P·a_t + b_t (вниз от потолка, м); швы — на кратных size_s, size_t.
    Цвета плитки и шва здесь нет — их кладёт сборка (compose.py) по тем же
    формулам, поэтому шов в свете и в цвете совпадает. Свойство материала
    `relief` (0/1) включает рельеф — для прохода гладкой стены его гасят."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (NEUTRAL, NEUTRAL, NEUTRAL, 1)
    bsdf.inputs['Roughness'].default_value = 0.9
    bsdf.inputs['Specular IOR Level'].default_value = 0.2
    geo = nt.nodes.new('ShaderNodeNewGeometry')

    def coord(a, b):
        dot = nt.nodes.new('ShaderNodeVectorMath')
        dot.operation = 'DOT_PRODUCT'
        nt.links.new(geo.outputs['Position'], dot.inputs[0])
        dot.inputs[1].default_value = a
        return _math(nt, 'ADD', dot.outputs['Value'], b)

    ds = _edge_dist(nt, coord(a_s, b_s), size_s)
    dt = _edge_dist(nt, coord(a_t, b_t), size_t)
    d = _math(nt, 'MINIMUM', ds, dt)
    h = nt.nodes.new('ShaderNodeMapRange')
    h.interpolation_type = 'SMOOTHSTEP'
    h.inputs['From Min'].default_value = GROUT / 2
    h.inputs['From Max'].default_value = GROUT / 2 + EDGE
    nt.links.new(d, h.inputs['Value'])
    bump = nt.nodes.new('ShaderNodeBump')
    bump.name = 'relief'
    bump.inputs['Distance'].default_value = BUMP
    bump.inputs['Strength'].default_value = 1.0
    nt.links.new(h.outputs['Result'], bump.inputs['Height'])
    nt.links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return m


def set_relief(on):
    for m in bpy.data.materials:
        if m.node_tree and 'relief' in m.node_tree.nodes:
            m.node_tree.nodes['relief'].inputs['Strength'].default_value = 1.0 if on else 0.0


def quad(name, coll, pts, mat, face=None):
    """Плоский четырёхугольник (вершины против часовой, если смотреть из
    комнаты — нормаль внутрь комнаты)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in pts], [], [(0, 1, 2, 3)])
    me.update()
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(mat)
    bpy.data.collections[coll].objects.link(ob)
    if face:
        ob['face'] = face
    return ob


def box(name, coll, lo, hi, mat):
    lo, hi = Vector(lo), Vector(hi)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(lo + hi) / 2)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = hi - lo
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(mat)
    for c in ob.users_collection:
        c.objects.unlink(ob)
    bpy.data.collections[coll].objects.link(ob)
    return ob


def view_material():
    """Вид в окне: небо сверху, светлая зелень снизу — только для камеры
    (окно с рамой, стеклом и цветком — вещь-картинка поверх)."""
    m = bpy.data.materials.new('view')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    geo = nt.nodes.new('ShaderNodeNewGeometry')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    nt.links.new(geo.outputs['Position'], sep.inputs[0])
    rng = nt.nodes.new('ShaderNodeMapRange')
    rng.inputs['From Min'].default_value = WIN_Z0
    rng.inputs['From Max'].default_value = WIN_Z1
    nt.links.new(sep.outputs['Z'], rng.inputs['Value'])
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    els = ramp.color_ramp.elements
    els[0].position, els[0].color = 0.0, (*srgb_to_linear((176, 214, 140)), 1)
    els[1].position, els[1].color = 1.0, (*srgb_to_linear((214, 236, 252)), 1)
    e = els.new(0.45)
    e.color = (*srgb_to_linear((222, 240, 246)), 1)
    nt.links.new(rng.outputs['Result'], ramp.inputs['Fac'])
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Strength'].default_value = 1.0
    nt.links.new(ramp.outputs['Color'], em.inputs['Color'])
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    return m


def build():
    """Коробка комнаты. Видимые грани — отдельные плоскости со своим узором
    плитки (classes walls/floor/ceiling/view, свойство `face`); за ними —
    толстые коробки `shell`, невидимые камере: держат свет, чтобы он не
    просачивался в щели на углах."""
    reset()
    neutral = material('neutral', (NEUTRAL,) * 3)
    ceiling = material('ceiling', srgb_to_linear((236, 226, 216)), rough=0.95)
    shell = material('shell', (0.6, 0.6, 0.6))
    e = 0.01   # плоскости чуть заходят друг за друга на углах

    # Узор плитки каждой грани — FACE_MAP (тот же читает compose.py).
    back = tile_material('tile_back', *FACE_MAP['back'])
    quad('wall_back', 'walls', [(-WL - e, D, -e), (WR + e, D, -e), (WR + e, D, CEIL + e),
                                (-WL - e, D, CEIL + e)], back, 'back')
    # Левая стена x = −WL — с проёмом окна.
    left = tile_material('tile_left', *FACE_MAP['left'])
    x = -WL
    me = bpy.data.meshes.new('wall_left')
    y0, y1, z0, z1 = WIN_Y0, WIN_Y1, WIN_Z0, WIN_Z1
    vs = [(x, FRONT, -e), (x, D + e, -e), (x, D + e, CEIL + e), (x, FRONT, CEIL + e),
          (x, y0, -e), (x, y1, -e), (x, y1, CEIL + e), (x, y0, CEIL + e),
          (x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)]
    fs = [(0, 4, 7, 3),            # ближе окна
          (5, 1, 2, 6),            # дальше окна
          (4, 5, 9, 8),            # под окном
          (11, 10, 6, 7)]          # над окном
    me.from_pydata(vs, [], fs)
    me.update()
    ob = bpy.data.objects.new('wall_left', me)
    ob.data.materials.append(left)
    bpy.data.collections['walls'].objects.link(ob)
    ob['face'] = 'left'
    # Откосы окна — та же плитка: верхний (смотрит вниз) и дальний (смотрит
    # к камере) видны; ближний и нижний камере не видны, но держат свет.
    xi = -WL - REVEAL
    head = tile_material('tile_head', *FACE_MAP['reveal_head'])
    quad('reveal_head', 'walls', [(xi, y0, z1), (xi, y1, z1), (x, y1, z1), (x, y0, z1)],
         head, 'reveal_head')
    far = tile_material('tile_far', *FACE_MAP['reveal_far'])
    quad('reveal_far', 'walls', [(x, y1, z0), (xi, y1, z0), (xi, y1, z1), (x, y1, z1)],
         far, 'reveal_far')
    quad('reveal_near', 'walls', [(xi, y0, z0), (x, y0, z0), (x, y0, z1), (xi, y0, z1)],
         neutral, 'reveal_near')
    quad('reveal_sill', 'walls', [(x, y0, z0), (xi, y0, z0), (xi, y1, z0), (x, y1, z0)],
         neutral, 'reveal_sill')
    # Правая стена x = WR.
    right = tile_material('tile_right', *FACE_MAP['right'])
    quad('wall_right', 'walls', [(WR, D + e, -e), (WR, FRONT, -e), (WR, FRONT, CEIL + e),
                                 (WR, D + e, CEIL + e)], right, 'right')
    # Пол и потолок.
    quad('floor', 'floor', [(-WL - e, FRONT, 0), (WR + e, FRONT, 0), (WR + e, D + e, 0),
                            (-WL - e, D + e, 0)], neutral)
    quad('ceiling', 'ceiling', [(-WL - e, FRONT, CEIL), (-WL - e, D + e, CEIL),
                                (WR + e, D + e, CEIL), (WR + e, FRONT, CEIL)], ceiling)
    # Вид в окне — плоскость в плоскости рамы, только для камеры.
    v = quad('view', 'view', [(xi - 0.002, y0 - e, z0 - e), (xi - 0.002, y1 + e, z0 - e),
                              (xi - 0.002, y1 + e, z1 + e), (xi - 0.002, y0 - e, z1 + e)],
             view_material())
    for attr in ('visible_diffuse', 'visible_glossy', 'visible_transmission',
                 'visible_volume_scatter', 'visible_shadow'):
        setattr(v, attr, False)

    # Оболочка — держит свет (камере не видна).
    T = 0.3
    xo = -WL - REVEAL - 0.002
    box('shell_back', 'shell', (-WL - 1, D + 0.004, -1), (WR + 1, D + T, CEIL + 1), shell)
    box('shell_right', 'shell', (WR + 0.004, FRONT - 1, -1), (WR + T, D + 1, CEIL + 1), shell)
    box('shell_front', 'shell', (-WL - 1, FRONT - T, -1), (WR + 1, FRONT - 0.004, CEIL + 1), shell)
    box('shell_floor', 'shell', (-WL - 1, FRONT - 1, -T), (WR + 1, D + 1, -0.004), shell)
    box('shell_ceil', 'shell', (-WL - 1, FRONT - 1, CEIL + 0.004), (WR + 1, D + 1, CEIL + T), shell)
    box('shell_left_front', 'shell', (xo - T, FRONT - 1, -1), (xo, y0, CEIL + 1), shell)
    box('shell_left_back', 'shell', (xo - T, y1, -1), (xo, D + 1, CEIL + 1), shell)
    box('shell_left_low', 'shell', (xo - T, y0 - 0.01, -1), (xo, y1 + 0.01, z0), shell)
    box('shell_left_high', 'shell', (xo - T, y0 - 0.01, z1), (xo, y1 + 0.01, CEIL + 1), shell)


def _aim(ob, direction):
    ob.rotation_euler = Vector(direction).normalized().to_track_quat('-Z', 'Y').to_euler()


def area(name, size, size_y, energy, color, loc, direction, shape='RECTANGLE',
         camera=False, shadow=True):
    li = bpy.data.lights.new(name, 'AREA')
    li.shape = shape
    li.size = size
    li.size_y = size_y
    li.energy = energy
    li.color = color
    li.use_shadow = shadow
    ob = bpy.data.objects.new(name, li)
    ob.location = loc
    _aim(ob, direction)
    ob.visible_camera = camera
    bpy.context.scene.collection.objects.link(ob)
    return ob


# Свет подобран по картинке: каждый свет считался отдельно (--only solo),
# силы — МНК по яркости чистых мест bath.jpg (стены, пол, потолок; рендер
# линеен по силам). Почти весь свет — небо через окно (мир через «портал»
# в проёме: так Cycles ищет его через окно, без шума); луч солнца — мягкий,
# на правую стену; плафон — слабое пятно вниз и свечение на потолок;
# тёплый отражённый свет от пола. Остаток (тёмные углы, луч на правой стене,
# пятна) догоняет поле поправки в compose.py.
LIGHTS = {
    'sun': dict(energy=0.15, angle=10.0, color=(1.0, 0.86, 0.68), direction=(0.85, 0.11, -0.58)),
    'lamp': dict(energy=0.08, color=(1.0, 0.85, 0.68), size=0.38),
    'lamp_up': dict(energy=0.29, color=(1.0, 0.86, 0.70)),
    'fill': dict(energy=0.33, color=(1.0, 0.95, 0.90)),
    'bounce': dict(energy=2.7, color=(1.0, 0.90, 0.80)),
    'world': 1.0,
}
SOLO = ('sun', 'lamp', 'lamp_up', 'fill', 'bounce')


def lights(cfg=None):
    cfg = cfg or LIGHTS
    sc = bpy.context.scene
    world = bpy.data.worlds.new('world')
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes['Background']
    bg.inputs['Color'].default_value = (0.88, 0.94, 1.0, 1)   # небо, чуть голубое
    bg.inputs['Strength'].default_value = cfg['world']
    sc.world = world

    s = cfg['sun']
    sun = bpy.data.lights.new('sun', 'SUN')
    sun.energy = s['energy']
    sun.angle = math.radians(s['angle'])
    sun.color = s['color']
    ob = bpy.data.objects.new('sun', sun)
    _aim(ob, s['direction'])
    sc.collection.objects.link(ob)

    # Портал в проёме окна: не светит сам, ведёт выборку неба через окно.
    portal = area('portal', WIN_Y1 - WIN_Y0 + 0.02, WIN_Z1 - WIN_Z0 + 0.02, 1.0, (1, 1, 1),
                  (-WL - REVEAL - 0.01, (WIN_Y0 + WIN_Y1) / 2, (WIN_Z0 + WIN_Z1) / 2), (1, 0, 0))
    portal.data.cycles.is_portal = True

    k = cfg['lamp']
    area('lamp', k['size'], k['size'], k['energy'], k['color'],
         (LAMP[0], LAMP[1], LAMP[2] + 0.01), (0, 0, -1), shape='DISK')
    k = cfg['lamp_up']
    area('lamp_up', 0.30, 0.30, k['energy'], k['color'],
         (LAMP[0], LAMP[1], LAMP[2] + 0.12), (0, 0, 1), shape='DISK')

    k = cfg['fill']
    area('fill', 2.6, 2.0, k['energy'], k['color'], (0.04, FRONT + 0.05, 1.35), (0, 1, 0))
    k = cfg['bounce']
    area('bounce', 1.4, 2.2, k['energy'], k['color'], (0.04, 2.7, 0.02), (0, 0, 1),
         shadow=False)

    # Камера в окне видит светлое небо (там всё равно вещь-картинка окна).
    bright = nt.nodes.new('ShaderNodeBackground')
    bright.inputs['Color'].default_value = (0.80, 0.90, 1.0, 1)
    bright.inputs['Strength'].default_value = 1.0
    path = nt.nodes.new('ShaderNodeLightPath')
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(path.outputs['Is Camera Ray'], mix.inputs[0])
    nt.links.new(bg.outputs[0], mix.inputs[1])
    nt.links.new(bright.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], nt.nodes['World Output'].inputs['Surface'])


def camera():
    sc = bpy.context.scene
    cam = bpy.data.cameras.new('cam')
    cam.sensor_fit = 'VERTICAL'
    cam.sensor_height = 36.0
    cam.lens = F_PX * cam.sensor_height / H_PX
    cam.shift_x = -(VP[0] - W_PX / 2) / H_PX
    cam.shift_y = -(H_PX / 2 - VP[1]) / H_PX
    cam.clip_start = 0.05
    cam.clip_end = 200
    ob = bpy.data.objects.new('cam', cam)
    ob.location = (0, 0, EYE)
    ob.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(ob)
    sc.camera = ob
    sc.render.resolution_x = W_PX
    sc.render.resolution_y = H_PX
    return ob


def project(cam, co):
    p = world_to_camera_view(bpy.context.scene, cam, Vector(co))
    return p.x * W_PX, (1 - p.y) * H_PX


def project_np(x, y, z):
    """Та же проекция формулой (без Blender): точка (м) → (u, v) кадра."""
    return VP[0] + F_PX * x / y, VP[1] - F_PX * (z - EYE) / y


def check_camera(cam):
    """Ключевые точки должны лечь туда же, где они на картинке."""
    bpy.context.view_layer.update()
    pts = {
        'левый угол у потолка (177.6, 147)': (-WL, D, CEIL),
        'правый угол у потолка (812, 147)': (WR, D, CEIL),
        'левый угол у пола (177.6, 1130.5)': (-WL, D, 0),
        'правый угол у пола (812, 1130.5)': (WR, D, 0),
        'точка схода (480, 683)': (0, 1000, EYE),
        'окно, верх у лица стены (42, 135)': (-WL, WIN_Y0, WIN_Z1),
        'окно, верх дальний (140, 248)': (-WL, WIN_Y1, WIN_Z1),
        'окно, верх у рамы (42, 185)': (-WL - REVEAL, depth_left(42) * (WL + REVEAL) / WL, WIN_Z1),
    }
    for name, co in pts.items():
        u, v = project(cam, co)
        print(f'  {name}: {u:7.1f} {v:7.1f}')


def setup_render(scale, samples):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.015
    sc.cycles.use_denoising = True
    sc.cycles.denoiser = 'OPENIMAGEDENOISE'
    sc.cycles.max_bounces = 8
    sc.cycles.diffuse_bounces = 5
    sc.cycles.glossy_bounces = 3
    sc.cycles.transparent_max_bounces = 8
    sc.cycles.sample_clamp_indirect = 6
    sc.cycles.caustics_reflective = False
    sc.cycles.caustics_refractive = False
    sc.render.resolution_percentage = int(round(scale * 100))
    sc.render.threads_mode = 'AUTO'
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.look = 'None'
    sc.view_settings.exposure = 0
    sc.render.film_transparent = False


def visibility(camera_colls, holdout=None):
    """Видимость для камеры по коллекциям и «дыры» (holdout) — по коллекциям
    или по граням (свойство `face`). Свет и тени не трогаем."""
    holdout = holdout or (lambda ob, coll: False)
    for coll in bpy.data.collections:
        for ob in coll.objects:
            ob.visible_camera = coll.name in camera_colls     # shell — никогда
            ob.is_holdout = bool(holdout(ob, coll.name))


def render_exr(path, half=True):
    sc = bpy.context.scene
    sc.render.image_settings.file_format = 'OPEN_EXR'
    sc.render.image_settings.color_depth = '16' if half else '32'
    sc.render.image_settings.exr_codec = 'ZIP'
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def render_png(path):
    sc = bpy.context.scene
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.render.image_settings.color_depth = '16'
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def emission_override(on):
    sc = bpy.context.scene
    if on:
        m = bpy.data.materials.get('mask_white') or bpy.data.materials.new('mask_white')
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        em = nt.nodes.new('ShaderNodeEmission')
        nt.links.new(em.outputs[0], out.inputs['Surface'])
        sc.view_layers[0].material_override = m
    else:
        sc.view_layers[0].material_override = None


def render_masks(out):
    sc = bpy.context.scene
    keep = sc.cycles.samples
    sc.cycles.samples = 32
    sc.cycles.use_adaptive_sampling = False
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    emission_override(True)
    cams = set(CLASSES)
    for c in CLASSES:
        visibility(cams, lambda ob, coll, c=c: coll != c)
        render_png(out / f'mask_{c}.png')
    for f in FACES:
        visibility(cams, lambda ob, coll, f=f: ob.get('face') != f)
        render_png(out / f'mask_{f}.png')
    emission_override(False)
    sc.render.film_transparent = False
    sc.cycles.samples = keep
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.use_denoising = True


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', required=True)
    ap.add_argument('--scale', type=float, default=2.0)
    ap.add_argument('--samples', type=int, default=32)
    ap.add_argument('--only', default='light,plain,masks')
    args = ap.parse_args(argv)
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    jobs = set(args.only.split(','))

    build()
    lights()
    cam = camera()
    print(f'Комната: глаз {EYE:.3f} м, задняя стена {D:.3f} м ({WL + WR:.3f} × {CEIL:.2f}), '
          f'левая {WL:.3f} м, правая {WR:.3f} м; плитка {TILE_BACK:.4f}/{TILE_SIDE:.3f} × '
          f'{TILE_Z:.4f} м; окно y {WIN_Y0:.3f}…{WIN_Y1:.3f}')
    check_camera(cam)
    setup_render(args.scale, args.samples)
    cams = set(CLASSES)
    if 'light' in jobs:
        set_relief(True)
        visibility(cams)
        render_exr(out / 'light.exr')
    if 'plain' in jobs:
        set_relief(False)
        visibility(cams)
        render_exr(out / 'light_plain.exr')
        set_relief(True)
    if 'masks' in jobs:
        render_masks(out)
    if 'solo' in jobs:
        # Каждый свет отдельно (для подбора сил света по картинке: рендер
        # линеен по силам, compose.py --fit-lights решает МНК).
        set_relief(True)
        visibility(cams)
        names = list(SOLO)
        bg = bpy.context.scene.world.node_tree.nodes['Background']
        world = bg.inputs['Strength'].default_value
        for solo in names + ['world']:
            for n in names:
                bpy.data.objects[n].hide_render = n != solo
            bg.inputs['Strength'].default_value = world if solo == 'world' else 0.0
            render_exr(out / f'solo_{solo}.exr')
        for n in names:
            bpy.data.objects[n].hide_render = False
        bg.inputs['Strength'].default_value = world


if __name__ == '__main__':
    main()
