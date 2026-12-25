"""Ванная в 3D: предметы на своих местах и их тени (Blender).

Заказчик 03.12: ванную собрать как 3D-игровую. Предметы — «вещи-картинки в
3D» (как `build_standee` в tool/nursery3d/items.py): вид — сама вырезка из
утверждённого исходника (tool/bath3d/cut_fixtures.py), её кадр не меняется,
поэтому мишка и все замеры приложения остаются на месте. Blender даёт только
тень: невидимый силуэт предмета стоит в коробке комнаты (tool/bath3d/scene.py)
на замеренном месте и в настоящем размере, комната — «ловец теней».

Силуэт — стопка тонких срезов: каждый срез — плоскость с прозрачностью
вырезки (просветы между полотенцами, листья, щель под тумбой остаются
просветами), срезы идут от плоскости-носителя в глубину предмета. Носитель:

  y      — плоскость, параллельная задней стене (смотрит на камеру), на
           глубине y0; срезы вглубь (+y) на depth. Так стоят ванна,
           раковина с тумбой, унитаз, держатель бумаги, полки;
  xl/xr  — плоскость, параллельная левой/правой стене, в off от неё; срезы
           к стене. Зеркало, окно (подоконник и цветок);
  floor  — плоскость пола на высоте h; срезы вниз. Коврик.

Плафон тени не даёт: в нём самом свет (`lamp`, `lamp_up` в scene.py). Пена
и смеситель ванны тоже (силуэт ванны — ниже v 905): на картинке над пеной
стена чистая. У окна
в силуэт идёт только подоконник с цветком (ниже стекла): стекло с рамой
заслонило бы весь свет неба.

Места (м; кадр — px 941 × 1672; формулы проекции — scene.project_np):
  ванна    — передние ножки на полу v 1211 → y0 3,245; до задней стены 0,57;
  раковина — ближние ножки v 1388 → y0 2,433; дальняя ножка v 1301 → 0,34;
  унитаз   — низ основания v 1392 → y0 2,419; ширина 0,30; бачок срезан
             кадром — силуэт дотянут до правой стены;
  бумага   — корень держателя (904, 1008) на правой стене → y 3,003;
  полки    — кронштейны входят в стену на v 409,5 / 517,5, передние кромки
             досок v 397,5 / 509,5 → глубина 0,17 м, низ досок 1,906 / 1,62 м.

Запуск:
    python3 tool/bath3d/fixtures.py --out <папка> [--scale 1] [--samples 64]
        [--only tub,sink,...]

Пишет shadow.exr (проход Shadow Catcher: доля света, оставшаяся стенам и
полу) и casters.json (носители и рамки). Сборка — tool/bath3d/assemble.py.
"""

import argparse
import json
import pathlib
import sys

import bpy
import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import scene as room  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
CUTS = pathlib.Path('/tmp/bath3d_cuts')     # переопределяется --cuts

F, (U0, V0), EYE = room.F_PX, room.VP, room.EYE


def floor_y(v):
    """Глубина точки пола, видной в строке v."""
    return F * EYE / (v - V0)


# Предметы: носитель, глубина, срезы. 'pad_right' — дотянуть вырезку вправо
# до стены (px кадра); 'v_min' — брать вырезку только ниже строки v.
FIXTURES = {
    'tub': dict(file='tub_back.png', plane='y', y0=floor_y(1211.0), depth=room.D - 0.015 - floor_y(1211.0),
                slices=14, v_min=905.0),
    'sink': dict(file='sink.png', plane='y', y0=floor_y(1388.0), depth=0.34, slices=10),
    'toilet': dict(file='toilet.png', plane='y', y0=floor_y(1392.0), depth=0.30, slices=9,
                   pad_right=70),
    'paper': dict(file='paper.png', plane='y', y0=2.95, depth=0.11, slices=4),
    'shelves': dict(file='shelves.png', plane='y', y0=room.D - 0.172, depth=0.165, slices=8),
    'mirror': dict(file='mirror.png', plane='xl', off=0.024, depth=0.021, slices=3),
    'window': dict(file='window.png', plane='xl', off=0.11, depth=0.107, slices=5, v_min=488.0),
    'rug': dict(file='rug.png', plane='floor', h=0.02, depth=0.017, slices=3),
}


def cut_rect(name):
    rects = json.loads((CUTS / 'rects.json').read_text())
    key = FIXTURES[name]['file'][:-4]
    return rects[key]['rect_frame']


def caster_texture(name, out):
    """Прозрачность вырезки для силуэта (PNG RGBA, белое): с поправками
    pad_right / v_min. Возвращает путь и рамку в кадре (u0, v0, u1, v1)."""
    f = FIXTURES[name]
    u0, v0, u1, v1 = cut_rect(name)
    im = np.asarray(Image.open(CUTS / f['file']).convert('RGBA'))
    a = im[..., 3].astype(np.float32) / 255
    k = a.shape[1] / (u1 - u0)
    if 'v_min' in f:
        rows = v0 + (np.arange(a.shape[0]) + 0.5) / k
        a[rows < f['v_min']] = 0
    if f.get('pad_right'):
        n = int(round(f['pad_right'] * k))
        a = np.concatenate([a, np.repeat(a[:, -1:], n, axis=1)], axis=1)
        u1 += f['pad_right']
    rgba = np.dstack([np.full(a.shape + (3,), 255, np.uint8), (a * 255 + 0.5).astype(np.uint8)])
    p = out / f'caster_{name}.png'
    Image.fromarray(rgba, 'RGBA').save(p)
    return p, (u0, v0, u1, v1)


def backproject(plane, u, v, f):
    """Точка носителя (м) под пикселем кадра (u, v)."""
    if plane == 'y':
        y = f['y0']
        return (u - U0) * y / F, y, EYE - (v - V0) * y / F
    if plane == 'xl':
        x = -room.WL + f['off']
        y = F * x / (u - U0)
        return x, y, EYE - (v - V0) * y / F
    if plane == 'xr':
        x = room.WR - f['off']
        y = F * x / (u - U0)
        return x, y, EYE - (v - V0) * y / F
    if plane == 'floor':
        y = F * (EYE - f['h']) / (v - V0)
        return (u - U0) * y / F, y, f['h']
    raise ValueError(plane)


SLICE_DIR = {'y': (0, 1, 0), 'xl': (-1, 0, 0), 'xr': (1, 0, 0), 'floor': (0, 0, -1)}


def caster_material(name, tex):
    """Серый рассеивающий там, где вырезка непрозрачна; насквозь — где
    прозрачна (тени Cycles проходят сквозь прозрачное)."""
    m = bpy.data.materials.new(f'caster_{name}')
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    tx = nt.nodes.new('ShaderNodeTexImage')
    tx.image = bpy.data.images.load(str(tex))
    tx.interpolation = 'Linear'
    tx.extension = 'CLIP'
    dif = nt.nodes.new('ShaderNodeBsdfDiffuse')
    dif.inputs['Color'].default_value = (0.5, 0.5, 0.5, 1)
    clear = nt.nodes.new('ShaderNodeBsdfTransparent')
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(tx.outputs['Alpha'], mix.inputs['Fac'])
    nt.links.new(clear.outputs['BSDF'], mix.inputs[1])
    nt.links.new(dif.outputs['BSDF'], mix.inputs[2])
    nt.links.new(mix.outputs['Shader'], out.inputs['Surface'])
    return m


def build_caster(name, out):
    """Силуэт предмета — стопка срезов (коллекция `casters`)."""
    f = FIXTURES[name]
    tex, (u0, v0, u1, v1) = caster_texture(name, out)
    n = 2 if f['plane'] == 'y' else 24          # у плоскостей стен — сетка (перспектива)
    verts, uvs = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            s, t = i / n, j / n
            u, v = u0 + s * (u1 - u0), v0 + t * (v1 - v0)
            verts.append(backproject(f['plane'], u, v, f))
            uvs.append((s, 1 - t))
    faces = [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i)
             for j in range(n) for i in range(n)]
    coll = bpy.data.collections.get('casters') or bpy.data.collections.new('casters')
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    mat = caster_material(name, tex)
    d = np.array(SLICE_DIR[f['plane']], float)
    objs = []
    for k in range(f['slices']):
        off = d * f['depth'] * k / max(f['slices'] - 1, 1)
        me = bpy.data.meshes.new(f'{name}_{k}')
        me.from_pydata([tuple(np.array(p) + off) for p in verts], [], faces)
        uv = me.uv_layers.new()
        for poly in me.polygons:
            for li in poly.loop_indices:
                uv.data[li].uv = uvs[me.loops[li].vertex_index]
        me.materials.append(mat)
        ob = bpy.data.objects.new(f'{name}_{k}', me)
        coll.objects.link(ob)
        ob.visible_camera = False
        ob.visible_glossy = False
        ob.visible_transmission = False
        objs.append(ob)
    a, b = backproject(f['plane'], u0, v1, f), backproject(f['plane'], u1, v0, f)
    return {'name': name, 'file': f['file'], 'plane': f['plane'], 'frame_rect': [u0, v0, u1, v1],
            'near_corner_lo': [round(x, 4) for x in a], 'near_corner_hi': [round(x, 4) for x in b],
            'depth': round(f['depth'], 4), 'slices': f['slices'],
            **{k: round(f[k], 4) for k in ('y0', 'off', 'h') if k in f}}


def setup_shadow_pass(samples, scale):
    """Комната — ловец теней; на выходе проход Shadow Catcher (EXR)."""
    sc = bpy.context.scene
    room.setup_render(scale, samples)
    sc.render.film_transparent = True
    sc.cycles.transparent_max_bounces = 64
    for coll in bpy.data.collections:
        for ob in coll.objects:
            if coll.name == 'casters':
                continue
            ob.is_shadow_catcher = True
            if coll.name == 'view':
                ob.visible_camera = False
    vl = sc.view_layers[0]
    vl.cycles.use_pass_shadow_catcher = True
    sc.render.use_compositing = True
    sc.use_nodes = True
    tree = sc.node_tree
    tree.nodes.clear()
    rl = tree.nodes.new('CompositorNodeRLayers')
    fo = tree.nodes.new('CompositorNodeOutputFile')
    fo.format.file_format = 'OPEN_EXR'
    fo.format.color_depth = '32'
    fo.format.exr_codec = 'ZIP'
    fo.file_slots.clear()
    fo.file_slots.new('shadow')
    tree.links.new(rl.outputs['Shadow Catcher'], fo.inputs['shadow'])
    return fo


def main():
    global CUTS
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', required=True)
    ap.add_argument('--cuts', required=True, help='папка вырезок cut_fixtures.py')
    ap.add_argument('--scale', type=float, default=1.0)
    ap.add_argument('--samples', type=int, default=64)
    ap.add_argument('--only', default='')
    args = ap.parse_args(argv)
    CUTS = pathlib.Path(args.cuts)
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    names = args.only.split(',') if args.only else list(FIXTURES)

    room.build()
    room.lights()
    room.camera()
    # Свет «от пола» — подделка отражённого света лампой у самого пола; его
    # заслонял бы любой силуэт на полу (как в items.py), тени от него нет.
    bpy.data.objects['bounce'].data.use_shadow = False
    # Свет от стены за камерой (fill) светит из-за спины низко — тени от него
    # нет (как у bounce). Проверено: на итог почти не влияет (доля его света
    # мала); силуэт за полками гасит подгонка силы тени в assemble.py.
    # Связь теней Cycles (заслоняют только ванна и тумба) пробовал — проход
    # Shadow Catcher с ней ломается (тень под ванной пропадает).
    bpy.data.objects['fill'].data.use_shadow = False
    info = [build_caster(n, out) for n in names]
    fo = setup_shadow_pass(args.samples, args.scale)
    fo.base_path = str(out)
    bpy.context.scene.frame_set(1)
    bpy.ops.render.render(write_still=False)
    exr = next(out.glob('shadow*.exr'))
    exr.rename(out / 'shadow.exr')
    (out / 'casters.json').write_text(json.dumps(info, indent=1, ensure_ascii=False))
    print('готово:', out / 'shadow.exr')


if __name__ == '__main__':
    main()
