"""Помощники Blender для ролика рождения: плоскости-слои 2,5D, камера, ключи.

Система координат: камера в покое в (0, 0, 0) смотрит вдоль -Z, кадр 9:16,
матрица 36 мм по ширине, фокус 50 мм — ширина кадра на глубине d = 0.72·d.
Пиксель (px, py) исходного кадра 1536 × 2752 на глубине d — это
x = (px − 768)·s, y = (1376 − py)·s, где s = 0.72·d / 1536.
"""
import math
import os

import bpy
import numpy as np

KW, KH = 1536, 2752
FPS = 30
RES = (720, 1280)
SENSOR, FOCAL = 36.0, 50.0


def px_scale(d):
    return (SENSOR / FOCAL) * d / KW


def px_to_world(px, py, d):
    s = px_scale(d)
    return ((px - KW / 2) * s, (KH / 2 - py) * s, -d)


def reset(frames, samples=8):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = False
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 2
    sc.cycles.diffuse_bounces = 0
    sc.cycles.glossy_bounces = 0
    sc.cycles.transmission_bounces = 0
    sc.cycles.volume_bounces = 0
    sc.cycles.transparent_max_bounces = 48
    sc.cycles.caustics_reflective = False
    sc.cycles.caustics_refractive = False
    sc.cycles.seed = 1
    sc.cycles.texture_limit_render = 'OFF'
    sc.render.resolution_x, sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.fps = FPS
    sc.render.use_persistent_data = True
    sc.frame_start, sc.frame_end = frames
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.look = 'None'
    sc.view_settings.exposure = 0
    sc.view_settings.gamma = 1
    sc.display_settings.display_device = 'sRGB'
    sc.render.image_settings.file_format = 'JPEG'
    sc.render.image_settings.quality = 93
    sc.render.film_transparent = False
    world = bpy.data.worlds.new('W')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (0, 0, 0, 1)
    sc.world = world
    cam_data = bpy.data.cameras.new('Cam')
    cam_data.sensor_fit = 'HORIZONTAL'
    cam_data.sensor_width = SENSOR
    cam_data.lens = FOCAL
    cam_data.clip_start = 0.1
    cam_data.clip_end = 500
    cam = bpy.data.objects.new('Cam', cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc, cam


_img_cache = {}


def image(path):
    if path not in _img_cache:
        img = bpy.data.images.load(path, check_existing=True)
        img.colorspace_settings.name = 'sRGB'
        img.alpha_mode = 'STRAIGHT'
        _img_cache[path] = img
    return _img_cache[path]


def material(name, img, kind):
    """kind: 'alpha' — обычный слой с прозрачностью (и цвет объекта как
    множитель непрозрачности); 'add' — свет поверх (прозрачный + свечение);
    'solid' — сплошной цвет объекта (альфа объекта)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    info = nt.nodes.new('ShaderNodeObjectInfo')
    tr = nt.nodes.new('ShaderNodeBsdfTransparent')
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Strength'].default_value = 1.0
    if kind == 'solid':
        mix = nt.nodes.new('ShaderNodeMixShader')
        nt.links.new(info.outputs['Alpha'], mix.inputs['Fac'])
        nt.links.new(info.outputs['Color'], em.inputs['Color'])
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs['Surface'])
        return m
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = img
    tex.extension = 'CLIP'
    tex.interpolation = 'Linear'
    if kind == 'alpha':
        mul = nt.nodes.new('ShaderNodeMath')
        mul.operation = 'MULTIPLY'
        nt.links.new(tex.outputs['Alpha'], mul.inputs[0])
        nt.links.new(info.outputs['Alpha'], mul.inputs[1])
        tint = nt.nodes.new('ShaderNodeMix')
        tint.data_type = 'RGBA'
        tint.blend_type = 'MULTIPLY'
        tint.inputs['Factor'].default_value = 1.0
        nt.links.new(tex.outputs['Color'], tint.inputs['A'])
        nt.links.new(info.outputs['Color'], tint.inputs['B'])
        nt.links.new(tint.outputs['Result'], em.inputs['Color'])
        mix = nt.nodes.new('ShaderNodeMixShader')
        nt.links.new(mul.outputs[0], mix.inputs['Fac'])
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs['Surface'])
    else:  # add
        tint = nt.nodes.new('ShaderNodeMix')
        tint.data_type = 'RGBA'
        tint.blend_type = 'MULTIPLY'
        tint.inputs['Factor'].default_value = 1.0
        nt.links.new(tex.outputs['Color'], tint.inputs['A'])
        nt.links.new(info.outputs['Color'], tint.inputs['B'])
        nt.links.new(tint.outputs['Result'], em.inputs['Color'])
        nt.links.new(info.outputs['Alpha'], em.inputs['Strength'])
        add = nt.nodes.new('ShaderNodeAddShader')
        nt.links.new(tr.outputs[0], add.inputs[0])
        nt.links.new(em.outputs[0], add.inputs[1])
        nt.links.new(add.outputs[0], out.inputs['Surface'])
    return m


def material_sky(name, sky_img, stars_img, tint=(1.0, 0.95, 0.9)):
    """Небо + звёзды одной плоскостью: каналы звёзд — группы мерцания,
    сила группы — свойства объекта tw0, tw1, tw2."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    t1 = nt.nodes.new('ShaderNodeTexImage'); t1.image = sky_img; t1.extension = 'EXTEND'
    t2 = nt.nodes.new('ShaderNodeTexImage'); t2.image = stars_img; t2.extension = 'CLIP'
    sep = nt.nodes.new('ShaderNodeSeparateColor')
    nt.links.new(t2.outputs['Color'], sep.inputs[0])
    acc = None
    for i, ch in enumerate(('Red', 'Green', 'Blue')):
        at = nt.nodes.new('ShaderNodeAttribute')
        at.attribute_type = 'OBJECT'
        at.attribute_name = f'tw{i}'
        mul = nt.nodes.new('ShaderNodeMath'); mul.operation = 'MULTIPLY'
        nt.links.new(sep.outputs[ch], mul.inputs[0])
        nt.links.new(at.outputs['Fac'], mul.inputs[1])
        if acc is None:
            acc = mul
        else:
            add = nt.nodes.new('ShaderNodeMath'); add.operation = 'ADD'
            nt.links.new(acc.outputs[0], add.inputs[0])
            nt.links.new(mul.outputs[0], add.inputs[1])
            acc = add
    star_col = nt.nodes.new('ShaderNodeMix'); star_col.data_type = 'RGBA'; star_col.blend_type = 'MULTIPLY'
    star_col.inputs['Factor'].default_value = 1.0
    star_col.inputs['A'].default_value = (*tint, 1)
    nt.links.new(acc.outputs[0], star_col.inputs['B'])
    tot = nt.nodes.new('ShaderNodeMix'); tot.data_type = 'RGBA'; tot.blend_type = 'ADD'
    tot.inputs['Factor'].default_value = 1.0
    nt.links.new(t1.outputs['Color'], tot.inputs['A'])
    nt.links.new(star_col.outputs['Result'], tot.inputs['B'])
    em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(tot.outputs['Result'], em.inputs['Color'])
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    return m


def material_glowlayer(name, img, glow_img):
    """Слой с прозрачностью и свечением вокруг (одна плоскость):
    mix(прозрачный + свет ореола, цвет слоя, альфа). Сила ореола —
    свойство объекта glow, непрозрачность — альфа цвета объекта."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    info = nt.nodes.new('ShaderNodeObjectInfo')
    t1 = nt.nodes.new('ShaderNodeTexImage'); t1.image = img; t1.extension = 'CLIP'
    t2 = nt.nodes.new('ShaderNodeTexImage'); t2.image = glow_img; t2.extension = 'CLIP'
    at = nt.nodes.new('ShaderNodeAttribute'); at.attribute_type = 'OBJECT'; at.attribute_name = 'glow'
    tr = nt.nodes.new('ShaderNodeBsdfTransparent')
    eg = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(t2.outputs['Color'], eg.inputs['Color'])
    nt.links.new(at.outputs['Fac'], eg.inputs['Strength'])
    add = nt.nodes.new('ShaderNodeAddShader')
    nt.links.new(tr.outputs[0], add.inputs[0])
    nt.links.new(eg.outputs[0], add.inputs[1])
    em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(t1.outputs['Color'], em.inputs['Color'])
    mul = nt.nodes.new('ShaderNodeMath'); mul.operation = 'MULTIPLY'
    nt.links.new(t1.outputs['Alpha'], mul.inputs[0])
    nt.links.new(info.outputs['Alpha'], mul.inputs[1])
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(mul.outputs[0], mix.inputs['Fac'])
    nt.links.new(add.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs['Surface'])
    return m


def custom_plane(name, mat, depth, ox, oy, size, subdiv=(1, 1), parent=None, props=None,
                 kind='', tex='', tex2=''):
    iw, ih = size
    s = px_scale(depth)
    me = plane_mesh(name, iw * s, ih * s, subdiv)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    ob.location = px_to_world(ox + iw / 2, oy + ih / 2, depth)
    ob.color = (1, 1, 1, 1)
    ob['kind'] = kind
    ob['tex'] = tex
    ob['tex2'] = tex2
    ob['wh'] = [iw * s, ih * s]
    for k, v in (props or {}).items():
        ob[k] = v
    if parent is not None:
        set_parent(ob, parent)
    return ob


def prop(ob, name, frame, value):
    ob[name] = value
    ob.keyframe_insert(f'["{name}"]', frame=frame)


def vis(ob, frames_on):
    """Видимость для рендера: frames_on — список (f0, f1) включительно."""
    ob.hide_render = True
    ob.keyframe_insert('hide_render', frame=0)
    for f0, f1 in frames_on:
        ob.hide_render = False
        ob.keyframe_insert('hide_render', frame=f0)
        ob.hide_render = True
        ob.keyframe_insert('hide_render', frame=f1 + 1)
    for fc in fcurves(ob):
        if fc.data_path == 'hide_render':
            for kp in fc.keyframe_points:
                kp.interpolation = 'CONSTANT'


def plane_mesh(name, w, h, subdiv=(1, 1)):
    nx, ny = subdiv
    verts, faces, uvs = [], [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            verts.append(((u - 0.5) * w, (v - 0.5) * h, 0.0))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    uv = me.uv_layers.new(name='UV')
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            x, y, _ = verts[vi]
            uv.data[li].uv = (x / w + 0.5, y / h + 0.5)
    me.update()
    return me


def layer(name, path, depth, kind='alpha', ox=0, oy=0, size=None, subdiv=(1, 1),
          parent=None, color=(1, 1, 1, 1)):
    """Слой-картинка: левый верхний угол картинки в пикселях кадра (ox, oy)."""
    img = image(path) if path else None
    if size is None:
        size = tuple(img.size)
    iw, ih = size
    s = px_scale(depth)
    me = plane_mesh(name, iw * s, ih * s, subdiv)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(material(name, img, kind))
    cx, cy = ox + iw / 2, oy + ih / 2
    ob.location = px_to_world(cx, cy, depth)
    ob.color = color
    ob.visible_shadow = False
    ob['kind'] = kind
    ob['tex'] = path or ''
    ob['wh'] = [iw * s, ih * s]
    if parent is not None:
        set_parent(ob, parent)
    return ob


def empty(name, px, py, depth, parent=None):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = px_to_world(px, py, depth)
    if parent is not None:
        set_parent(ob, parent)
    return ob


def set_parent(child, parent):
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()
    bpy.context.view_layer.update()
    child.matrix_world = mw


def key(ob, path, frame, value=None, index=-1, interp=None):
    if value is not None:
        if index >= 0:
            getattr(ob, path)[index] = value
        else:
            setattr(ob, path, value)
    ob.keyframe_insert(path, index=index, frame=frame)
    if interp:
        set_interp(ob, interp)


def set_interp(ob, interp='LINEAR'):
    ad = ob.animation_data
    if not ad or not ad.action:
        return
    for fc in fcurves(ob):
        if fc.data_path == 'hide_render':
            continue
        for kp in fc.keyframe_points:
            kp.interpolation = interp


def fcurves(ob):
    act = ob.animation_data.action
    if hasattr(act, 'fcurves') and len(act.fcurves):
        return list(act.fcurves)
    # слоистые действия (4.4+)
    out = []
    for lay in getattr(act, 'layers', []):
        for st in lay.strips:
            for cb in st.channelbags:
                out.extend(cb.fcurves)
    return out


def alpha(ob, frame, a, interp='LINEAR'):
    c = list(ob.color)
    c[3] = a
    ob.color = c
    ob.keyframe_insert('color', index=3, frame=frame)


def ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def ease_io(t):
    t = min(1.0, max(0.0, t))
    return 0.5 - 0.5 * math.cos(math.pi * t)


def bake(ob, path, fn, f0, f1, step=1, index=-1):
    """Ключи на каждом шаге по функции fn(frame) -> значение."""
    for f in range(f0, f1 + 1, step):
        v = fn(f)
        if index >= 0:
            getattr(ob, path)[index] = v
            ob.keyframe_insert(path, index=index, frame=f)
        else:
            setattr(ob, path, v)
            ob.keyframe_insert(path, frame=f)
    set_interp(ob, 'LINEAR')


def no_emission_sampling():
    for m in bpy.data.materials:
        try:
            m.cycles.emission_sampling = 'NONE'
        except Exception:
            pass


def render(out_dir, frames=None):
    no_emission_sampling()
    sc = bpy.context.scene
    os.makedirs(out_dir, exist_ok=True)
    if frames is None:
        sc.render.filepath = os.path.join(out_dir, 'f')
        bpy.ops.render.render(animation=True)
    else:
        for f in frames:
            sc.frame_set(f)
            sc.render.filepath = os.path.join(out_dir, f'f{f:04d}.jpg')
            bpy.ops.render.render(write_still=True)


def star_sprite(path, n=256, spikes=True):
    """Звёздочка: ядро, мягкий ореол и четыре луча (белая, тонируется цветом объекта)."""
    if os.path.exists(path):
        return path
    import cv2
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2
    dx, dy = (xx - c) / c, (yy - c) / c
    r = np.sqrt(dx * dx + dy * dy)
    core = np.exp(-(r / 0.07) ** 2)
    halo = np.exp(-(r / 0.30) ** 2) * 0.35
    img = core + halo
    if spikes:
        sp = np.exp(-(np.abs(dx) / 0.025) ** 2) * np.exp(-(np.abs(dy) / 0.75) ** 2) + \
             np.exp(-(np.abs(dy) / 0.025) ** 2) * np.exp(-(np.abs(dx) / 0.75) ** 2)
        img += sp * 0.9
    img = np.clip(img, 0, 1)
    # линейный свет -> sRGB
    srgb = np.where(img <= 0.0031308, img * 12.92, 1.055 * img ** (1 / 2.4) - 0.055)
    out = (np.clip(srgb, 0, 1) * 255).astype(np.uint8)
    cv2.imwrite(path, cv2.merge([out, out, out]))
    return path


def glow_sprite(path, n=512, sigma=0.45):
    if os.path.exists(path):
        return path
    import cv2
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2
    r = np.sqrt(((xx - c) / c) ** 2 + ((yy - c) / c) ** 2)
    img = np.exp(-(r / sigma) ** 2) * np.clip(1 - r, 0, 1)
    srgb = np.where(img <= 0.0031308, img * 12.92, 1.055 * img ** (1 / 2.4) - 0.055)
    out = (np.clip(srgb, 0, 1) * 255).astype(np.uint8)
    cv2.imwrite(path, cv2.merge([out, out, out]))
    return path


GOLD_TARGET = (246, 201, 111)  # #F6C96F — последний кадр, стык с карточкой в приложении
# что подать на вход, чтобы после YUV 4:2:0 BT.709 (8 бит) вышло ближе всего к #F6C96F:
# (246, 202, 112) → (245, 200, 111) — подобрано перебором (_cal)
GOLD = (246, 202, 112)


def gold_image(path, w=720, h=1280):
    """Сплошное золото #F6C96F (требование экрана ролика)."""
    if os.path.exists(path):
        return path
    import cv2
    img = np.zeros((h, w, 3), np.uint8)
    img[:] = GOLD[::-1]
    cv2.imwrite(path, img)
    return path


def sky_plane(name, sky_path, stars_path, depth, ox, oy, size=None, parent=None):
    simg = image(sky_path)
    size = size or tuple(simg.size)
    return custom_plane(name, material_sky(name, simg, image(stars_path)), depth, ox, oy, size,
                        parent=parent, props={'tw0': 1.0, 'tw1': 1.0, 'tw2': 1.0},
                        kind='sky', tex=sky_path, tex2=stars_path)


def glow_plane(name, tex_path, glow_path, depth, ox, oy, parent=None, subdiv=(1, 1)):
    img = image(tex_path)
    return custom_plane(name, material_glowlayer(name, img, image(glow_path)), depth, ox, oy,
                        tuple(img.size), parent=parent, props={'glow': 1.0}, subdiv=subdiv,
                        kind='glowlayer', tex=tex_path, tex2=glow_path)
