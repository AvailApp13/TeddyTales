"""Шторка ванной в 3D: две половинки на латунной штанге с кольцами (Blender).

Заказчик 03.12: ванна закрыта шторкой («ванная сама чем-то перекрыта, чтобы
сразу не было видно пены»), шторка из двух половинок, раздвигается с
середины («если в середине, то не цельная… соединение посередине»). Ткань
белая с голубыми звёздочками (как вариант 3 правки ванной,
assets_src/rooms/bath_v2/gen/curtain_c3.png — звёздочки нарисованы здесь
кодом, без генерации), мягкие вертикальные складки.

Место (кадр 941 × 1672, обмер — scene.py):
  плоскость шторки y = 3,18 м — перед ванной (передние ножки на 3,245 м);
  штанга на высоте 1,413 м — v 578: сразу под нижней полкой (кронштейны
  кончаются на v 555) и над капюшоном мишки в ванне (v 610); от стены до
  стены (u 116…880), у стен — фланцы, рядом наконечники-шарики; кольца
  собираются до внутренней стороны наконечника (stopLeft/stopRight);
  подол на высоте 0,05 м — v ≈ 1196: над полом, кончики золотых ножек ванны
  (низ v 1211) видны; левая половинка заходит на правую на ~10 px (2,2 см)
  и висит на 1,2 см ближе, у обеих подшитый край.

Складки — по кольцам: у кольца ткань ближе к камере (гребень), посередине
между кольцами — дальше (ложбина); так же складки собирает приложение
(lib/widgets/bath_curtain.dart): гребень светлее, ложбина темнее.

Рендер — свет комнаты (коробка scene.py, сама камере не видна), три слоя
RGBA без вырезов под раковину и унитаз (они в приложении рисуются поверх):
  left.exr, right.exr — половинка с кольцами сверху (вторая половинка и
                        штанга спрятаны: тень кромки рисует приложение);
  rod.exr             — штанга с фланцами и наконечниками;
и curtain.json — места колец, штанги, наконечников (м и px кадра).
Сборка слоёв и чисел BathCurtainSpec — tool/bath3d/assemble.py.

    python3 tool/bath3d/curtain.py --out <папка> [--scale 1.5] [--samples 96]
"""

import argparse
import json
import math
import pathlib
import sys

import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import scene as room  # noqa: E402

F, (U0, V0), EYE = room.F_PX, room.VP, room.EYE

# --- размеры (м) ---------------------------------------------------------------
Y_C = 3.18                     # плоскость шторки
ROD_V = 578.0                  # штанга в кадре (центр трубы)
Z_ROD = EYE + (V0 - ROD_V) * Y_C / F      # 1,413
R_ROD = 0.011                  # труба Ø 22 мм
FLANGE_R, FLANGE_T = 0.026, 0.008
FINIAL_R = 0.021               # шарик наконечника
FINIAL_X = 0.036               # центр шарика от стены
STOP = FINIAL_X + FINIAL_R     # докуда собираются кольца (от стены)
RING_IN, RING_TUBE = 0.017, 0.0024        # кольцо: внутренний радиус, толщина
RING_TILT = 40.0               # поворот кольца от «ребром к камере», градусы
N_RINGS = 8                    # колец на половинку
OVERLAP = 0.022                # нахлёст левой половинки на правую (~10 px)
LEFT_DY = -0.012               # левая половинка ближе к камере
EDGE_GAP = 0.012               # от наконечника до края ткани
RING_FROM_EDGE = 0.032         # первое/последнее кольцо от края половинки
Z_TOP = Z_ROD - 0.022          # верх ткани (между кольцами провисает); кольцо видно
                               # между трубой и тканью
Z_HEM = 0.05                   # подол
SAG = 0.006                    # провис верха между кольцами
FOLD_TOP, FOLD_BOT = 0.008, 0.019        # глубина складки вверху и у подола
HEM_WAVE = 0.004
BOUNCE_K = 0.35                # доля света «от пола» для шторки (см. main)

# --- ткань -------------------------------------------------------------------------
PX_PER_M = 1000                # текстура: 1 px = 1 мм
FABRIC = (238, 243, 248)
STAR = (118, 166, 220)         # голубые звёздочки
STITCH = (190, 205, 222)
STAR_R = 0.0115                # звёздочка: внешний радиус
STAR_DX, STAR_DY = 0.066, 0.060           # шаг звёздочек (ряды со сдвигом в полшага)
HEM_SIDE, HEM_BOTTOM, HEADER = 0.022, 0.034, 0.028
BRASS = (0.78, 0.55, 0.25)


def x_walls():
    return -room.WL, room.WR


def panel_x(left):
    """Края половинки по x (м)."""
    xl, xr = x_walls()
    s_l, s_r = xl + STOP, xr - STOP
    mid = (s_l + s_r) / 2
    if left:
        return s_l + EDGE_GAP, mid + OVERLAP / 2
    return mid - OVERLAP / 2, s_r - EDGE_GAP


def rings_x(left):
    x0, x1 = panel_x(left)
    a, b = x0 + RING_FROM_EDGE, x1 - RING_FROM_EDGE
    return [a + (b - a) * i / (N_RINGS - 1) for i in range(N_RINGS)]


def proj(x, y, z):
    return room.project_np(x, y, z)


# --- текстура ткани --------------------------------------------------------------------

def star_poly(cx, cy, r, rot, k=0.43):
    pts = []
    for i in range(10):
        a = rot + math.pi * i / 5 - math.pi / 2
        rr = r if i % 2 == 0 else r * k
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def fabric_texture(path, width_m, height_m, ring_s, inner_left, seed):
    """Ткань половинки: белая, голубые звёздочки, подшитые края, шапка с
    люверсами под кольца. ring_s — места колец вдоль ткани (м от левого
    края), inner_left — внутренний (подшитый внахлёст) край слева."""
    ss = 3                                   # сглаживание
    W, H = int(width_m * PX_PER_M), int(height_m * PX_PER_M)
    im = Image.new('RGB', (W * ss, H * ss), FABRIC)
    dr = ImageDraw.Draw(im)
    rng = np.random.default_rng(seed)
    k = PX_PER_M * ss
    row = 0
    y = STAR_DY * 0.55
    while y < height_m - HEM_BOTTOM - STAR_R:
        x = (STAR_DX / 2 if row % 2 else 0.0) + STAR_DX * 0.45
        while x < width_m:
            if (HEM_SIDE + STAR_R < x < width_m - HEM_SIDE - STAR_R) and y > HEADER + STAR_R:
                r = STAR_R * rng.uniform(0.92, 1.08)
                rot = rng.uniform(-0.3, 0.3)
                dr.polygon([(px * k, py * k) for px, py in
                            star_poly(x + rng.uniform(-0.004, 0.004), y + rng.uniform(-0.003, 0.003), r, rot)],
                           fill=STAR)
            x += STAR_DX
        y += STAR_DY
        row += 1
    # подшитые края: строчка пунктиром
    def stitch_v(xm):
        for yy in np.arange(HEADER, height_m - HEM_BOTTOM, 0.009):
            dr.line([(xm * k, yy * k), (xm * k, (yy + 0.005) * k)], fill=STITCH, width=int(1.1 * ss))

    def stitch_h(ym):
        for xx in np.arange(0.006, width_m - 0.006, 0.009):
            dr.line([(xx * k, ym * k), ((xx + 0.005) * k, ym * k)], fill=STITCH, width=int(1.1 * ss))

    stitch_v(HEM_SIDE * 0.75)
    stitch_v(width_m - HEM_SIDE * 0.75)
    stitch_h(height_m - HEM_BOTTOM * 0.8)
    stitch_h(HEADER * 0.95)
    # люверсы под кольца
    for s in ring_s:
        cx, cy = s * k, 0.007 * k + 0.0
        ro, ri = 0.0058 * k, 0.0036 * k
        dr.ellipse([cx - ro, cy - ro, cx + ro, cy + ro], fill=(196, 160, 98))
        dr.ellipse([cx - ri, cy - ri, cx + ri, cy + ri], fill=(150, 160, 175))
    im = im.resize((W, H), Image.LANCZOS)
    # подшитый край плотнее — чуть светлее; лёгкая фактура ткани
    a = np.asarray(im).astype(np.float32)
    xs = np.arange(W) / PX_PER_M
    band = ((xs < HEM_SIDE) | (xs > width_m - HEM_SIDE)).astype(np.float32)
    ys = np.arange(H) / PX_PER_M
    hb = ((ys > height_m - HEM_BOTTOM) | (ys < HEADER)).astype(np.float32)
    dense = np.clip(band[None, :] + hb[:, None], 0, 1)
    a = a * (1 + 0.025 * dense[..., None])
    noise = rng.normal(0, 1, (H // 2 + 1, W // 2 + 1)).astype(np.float32)
    noise = np.asarray(Image.fromarray(noise).resize((W, H), Image.BILINEAR))
    a = a * (1 + 0.012 * noise[..., None])
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(path)


# --- сцена ------------------------------------------------------------------------------

def link(ob, coll='curtain'):
    c = bpy.data.collections.get(coll) or bpy.data.collections.new(coll)
    if c.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(c)
    c.objects.link(ob)
    return ob


def brass_material():
    m = bpy.data.materials.new('brass')
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*BRASS, 1)
    b.inputs['Metallic'].default_value = 1.0
    b.inputs['Roughness'].default_value = 0.33
    return m


def fabric_material(name, tex):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexImage')
    t.image = bpy.data.images.load(str(tex))
    t.interpolation = 'Cubic'
    nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.78
    b.inputs['Specular IOR Level'].default_value = 0.25
    b.inputs['Sheen Weight'].default_value = 0.35
    # тонкая ткань чуть просвечивает
    tr = nt.nodes.new('ShaderNodeBsdfTranslucent')
    nt.links.new(t.outputs['Color'], tr.inputs['Color'])
    mix = nt.nodes.new('ShaderNodeMixShader')
    mix.inputs['Fac'].default_value = 0.12
    out = nt.nodes['Material Output']
    nt.links.new(b.outputs['BSDF'], mix.inputs[1])
    nt.links.new(tr.outputs['BSDF'], mix.inputs[2])
    nt.links.new(mix.outputs['Shader'], out.inputs['Surface'])
    return m


def build_panel(left, tex_dir):
    """Половинка: сетка по x (5 мм) и z (2 см), складки — смещение по y."""
    x0, x1 = panel_x(left)
    rx = rings_x(left)
    sp = rx[1] - rx[0]
    dy = LEFT_DY if left else 0.0
    nx = int((x1 - x0) / 0.005) + 1
    nz = int((Z_TOP - Z_HEM) / 0.02) + 1
    xs = np.linspace(x0, x1, nx)
    ph = 2 * math.pi * (xs - rx[0]) / sp
    ztop = Z_TOP - SAG * (1 - np.cos(ph)) / 2
    zhem = Z_HEM + HEM_WAVE * np.cos(ph)
    # длина ткани вдоль складок (по низу — складка глубже) — для текстуры
    amp_mid = (FOLD_TOP + FOLD_BOT) / 2
    yy = -amp_mid * np.cos(ph)
    seg = np.hypot(np.diff(xs), np.diff(yy))
    s = np.concatenate([[0], np.cumsum(seg)])
    width_m = float(s[-1])
    height_m = float(Z_TOP - (Z_HEM - HEM_WAVE)) + 0.004
    ring_s = [float(np.interp(r, xs, s)) for r in rx]
    tex = tex_dir / f'fabric_{"left" if left else "right"}.png'
    fabric_texture(tex, width_m, height_m, ring_s, inner_left=not left, seed=7 if left else 11)
    verts, uvs = [], []
    zb = Z_HEM - HEM_WAVE - 0.002
    for j in range(nz):
        t = j / (nz - 1)                     # 0 — подол, 1 — верх
        for i in range(nx):
            z = zhem[i] + (ztop[i] - zhem[i]) * t
            depth = (Z_TOP - z) / (Z_TOP - Z_HEM)
            amp = FOLD_TOP + (FOLD_BOT - FOLD_TOP) * depth ** 0.8
            y = Y_C + dy - amp * math.cos(ph[i])
            verts.append((xs[i], y, z))
            uvs.append((s[i] / width_m, (z - zb) / height_m))
    faces = [(j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i)
             for j in range(nz - 1) for i in range(nx - 1)]
    name = 'panel_left' if left else 'panel_right'
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    uv = me.uv_layers.new()
    for poly in me.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            uv.data[li].uv = uvs[me.loops[li].vertex_index]
    me.materials.append(fabric_material(name, tex))
    ob = link(bpy.data.objects.new(name, me))
    return ob, {'x': [x0, x1], 'rings_x': rx, 'ring_spacing': sp, 'y': Y_C + dy,
                'fabric_m': [width_m, height_m], 'texture': tex.name}


def torus(name, center, normal, mat):
    bpy.ops.mesh.primitive_torus_add(major_radius=RING_IN + RING_TUBE, minor_radius=RING_TUBE,
                                     major_segments=48, minor_segments=12, location=center)
    ob = bpy.context.active_object
    ob.name = name
    # тор лежит в плоскости XY (нормаль z) — повернуть нормаль в normal
    ob.rotation_euler = mathutils_rot((0, 0, 1), normal)
    ob.data.materials.append(mat)
    for c in ob.users_collection:
        c.objects.unlink(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return link(ob)


def mathutils_rot(a, b):
    from mathutils import Vector
    return Vector(a).rotation_difference(Vector(b)).to_euler()


def build_rings(left, mat):
    th = math.radians(RING_TILT)
    zc = Z_ROD + R_ROD - RING_IN
    obs = []
    for i, x in enumerate(rings_x(left)):
        n = (math.cos(th), math.sin(th) * (1 if left else -1), 0)
        obs.append(torus(f'ring_{"l" if left else "r"}{i}', (x, Y_C, zc), n, mat))
    return obs


def build_rod(mat):
    xl, xr = x_walls()
    obs = []
    bpy.ops.mesh.primitive_cylinder_add(radius=R_ROD, depth=xr - xl, vertices=48,
                                        location=((xl + xr) / 2, Y_C, Z_ROD), rotation=(0, math.pi / 2, 0))
    obs.append(bpy.context.active_object)
    for x, sgn in ((xl, 1), (xr, -1)):
        bpy.ops.mesh.primitive_cylinder_add(radius=FLANGE_R, depth=FLANGE_T, vertices=48,
                                            location=(x + sgn * FLANGE_T / 2, Y_C, Z_ROD),
                                            rotation=(0, math.pi / 2, 0))
        obs.append(bpy.context.active_object)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=FINIAL_R, segments=40, ring_count=20,
                                             location=(x + sgn * FINIAL_X, Y_C, Z_ROD))
        obs.append(bpy.context.active_object)
    for ob in obs:
        ob.data.materials.append(mat)
        for p in ob.data.polygons:
            p.use_smooth = True
        for c in ob.users_collection:
            c.objects.unlink(ob)
        link(ob)
    return obs


def screen_box(objs, pad=6):
    us, vs = [], []
    dg = bpy.context.evaluated_depsgraph_get()
    from mathutils import Vector
    for ob in objs:
        ev = ob.evaluated_get(dg)
        for c in ev.bound_box:
            p = ob.matrix_world @ Vector(c)
            u, v = proj(p.x, p.y, p.z)
            us.append(u)
            vs.append(v)
    return (max(0, min(us) - pad), min(room.W_PX, max(us) + pad),
            max(0, min(vs) - pad), min(room.H_PX, max(vs) + pad))


def render_part(objs, others, out_file, box, scale):
    sc = bpy.context.scene
    for ob in others:
        ob.hide_render = True
    for ob in objs:
        ob.hide_render = False
    u0, u1, v0, v1 = box
    sc.render.use_border = True
    sc.render.use_crop_to_border = False     # кадр целиком: место слоя — без пересчёта
    sc.render.image_settings.file_format = 'OPEN_EXR'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.render.image_settings.color_depth = '32'
    sc.render.image_settings.exr_codec = 'ZIP'
    sc.render.filepath = str(out_file)
    bpy.ops.render.render(write_still=True)
    return [round(u0, 1), round(v0, 1), round(u1, 1), round(v1, 1)]


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', required=True)
    ap.add_argument('--scale', type=float, default=1.5)
    ap.add_argument('--samples', type=int, default=96)
    ap.add_argument('--only', default='left,right,rod')
    args = ap.parse_args(argv)
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    room.build()
    room.lights()
    room.camera()
    room.setup_render(args.scale, args.samples)
    sc = bpy.context.scene
    sc.render.film_transparent = True
    # Свет «от пола» (bounce) — подделка отражённого света для стен: лампа у
    # самого пола под шторкой; в полную силу он выбеливал низ ткани.
    bpy.data.objects['bounce'].data.energy *= BOUNCE_K
    # комната светит и отражает, но камере не видна
    for coll in room.CLASSES + ('shell',):
        for ob in bpy.data.collections[coll].objects:
            ob.visible_camera = False
    brass = brass_material()
    left, info_l = build_panel(True, out)
    right, info_r = build_panel(False, out)
    rings_l = build_rings(True, brass)
    rings_r = build_rings(False, brass)
    rod = build_rod(brass)
    bpy.context.view_layer.update()
    parts = {'left': [left] + rings_l, 'right': [right] + rings_r, 'rod': rod}
    every = [ob for v in parts.values() for ob in v]
    xl, xr = x_walls()
    info = {
        'y_c': Y_C, 'z_rod': Z_ROD, 'rod_v': ROD_V, 'r_rod': R_ROD, 'z_top': Z_TOP, 'z_hem': Z_HEM,
        'walls_x': [xl, xr], 'stop_x': [xl + STOP, xr - STOP],
        'stop_u': [proj(xl + STOP, Y_C, Z_ROD)[0], proj(xr - STOP, Y_C, Z_ROD)[0]],
        'walls_u': [proj(xl, Y_C, Z_ROD)[0], proj(xr, Y_C, Z_ROD)[0]],
        'hem_v': proj(0, Y_C, Z_HEM)[1], 'floor_v_at_curtain': proj(0, Y_C, 0)[1],
        'ring': {'inner_r': RING_IN, 'tube': RING_TUBE, 'tilt_deg': RING_TILT, 'n_per_half': N_RINGS},
        'left': info_l, 'right': info_r,
    }
    for side, rs in (('left', rings_l), ('right', rings_r)):
        info[side]['rings_u'] = [proj(x, Y_C, Z_ROD)[0] for x in info[side]['rings_x']]
        b = screen_box([rs[0]], pad=0)
        info[side]['ring_box_px'] = list(b)
    # видимая ширина кольца: диаметр по средней линии × sin(поворота) + толщина
    w_m = 2 * (RING_IN + RING_TUBE) * math.sin(math.radians(RING_TILT)) + 2 * RING_TUBE
    info['ring_width_m'] = w_m
    info['ring_width_px'] = w_m * F / Y_C
    for name in args.only.split(','):
        box = screen_box(parts[name], pad=8)
        crop = render_part(parts[name], [o for o in every if o not in parts[name]],
                           out / f'{name}.exr', box, args.scale)
        info[name + '_border_px'] = crop
    (out / 'curtain.json').write_text(json.dumps(info, indent=1, ensure_ascii=False))
    print(json.dumps({k: v for k, v in info.items() if k not in ('left', 'right')}, indent=1))


if __name__ == '__main__':
    main()
