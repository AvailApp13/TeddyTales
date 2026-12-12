"""Общее для лапок (docs/paws/plan.md): кадр слоёв, настоящие источники
слоёв, композит покоя.

Кадр слоёв у обоих мишек один: 1333 × 2000 px, артборд = 0,6298 · px +
(85,93; −149,30) (`rebuild_rig.TEX_K`, `TEX_T`).

Откуда сборка берёт слои (проверено 29.11 против проектов сборки 31e1897):
- мальчик (`face_v2.py` → `build_bear.py`): `rive create` раскладывает
  `assets_src/rive/bear_boy_v2.rev`, потом `rebuild_rig.main` прогоняет
  `underpaint.build` — дорисовку ткани кофты и рукавов под капюшоном.
  Результат совпадает с картинками в `.riv` байт в байт (рукава, кофта,
  лапы, капюшон). У мордочки `face_v2` меняет только цвет (глаза, нос),
  прозрачность прежняя — для покрытия годится исходная;
- девочка (`face_v2_girl.py` → `build_girl.py`): `girl_rig.swap` кладёт
  `assets_src/rive/girl/layers/*.png` как есть; `underpaint` и `crease` у
  неё выключены. Голова — `head.png` (цвет глаз правит `face_v2_girl`,
  прозрачность прежняя).

Порядок отрисовки покоя (scene.rml, сверху вниз): … `hood_img` >
`face_img` > уши > `hood_back` > `hood_lining` > `sleeve_left` > `paw_left` >
`sleeve_right` > `paw_right` > сердечко (прозрачность 0) > `shirt_flat_l/r`
(0) > `shirt_img` > шорты/юбка > стопы. У девочки сверху ещё `bow_img`.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))

K, TX, TY = 0.6298, 85.9289, -149.3001
W, H = 1333, 2000
REV = os.path.join(ROOT, 'assets_src/rive/bear_boy_v2.rev')
GIRL_LAYERS = os.path.join(ROOT, 'assets_src/rive/girl/layers')
OUT_DIR = os.path.join(ROOT, 'assets_src/rive/paws')
GEOMETRY = os.path.join(HERE, 'geometry.json')

# имя слоя → файл проекта мальчика / слой девочки
BOY_FILES = {'shirt': 'bear_shirt', 'sleeve_l': 'bear_sleeve_left', 'sleeve_r': 'bear_sleeve_right',
             'paw_l': 'bear_paw_left', 'paw_r': 'bear_paw_right', 'hood': 'bear_hood', 'face': 'bear_face',
             'ear_l': 'bear_ear_left', 'ear_r': 'bear_ear_right', 'hood_back': 'bear_hood_back',
             'hood_lining': 'bear_hood_lining', 'shorts': 'bear_shorts', 'foot_l': 'bear_foot_left',
             'foot_r': 'bear_foot_right'}
GIRL_FILES = {'shirt': 'shirt', 'sleeve_l': 'sleeve_left', 'sleeve_r': 'sleeve_right', 'paw_l': 'arm_left',
              'paw_r': 'arm_right', 'face': 'head', 'ear_l': 'ear_left', 'ear_r': 'ear_right', 'bow': 'bow',
              'shorts': 'skirt', 'foot_l': 'foot_left', 'foot_r': 'foot_right'}
# покой, снизу вверх (у девочки нет капюшона, задника и подкладки; бант сверху)
REST_ORDER = ['foot_r', 'foot_l', 'shorts', 'shirt', 'paw_r', 'sleeve_r', 'paw_l', 'sleeve_l',
              'hood_lining', 'hood_back', 'ear_l', 'ear_r', 'face', 'hood', 'bow']
SIDES = ('l', 'r')
# пиксель слоя «скрыт» в покое, если сквозь слои над ним проходит меньше 2,5 %
# (внутренность вырезов мальчика — альфа 249–252, т. е. 1,2–2,4 % насквозь)
HIDDEN_T = 0.025


def to_art(px, py):
    return K * np.asarray(px, float) + TX, K * np.asarray(py, float) + TY


def to_px(ax, ay):
    return (np.asarray(ax, float) - TX) / K, (np.asarray(ay, float) - TY) / K


def grid():
    """(x, y) артборда для каждого пикселя кадра."""
    vv, uu = np.mgrid[0:H, 0:W]
    return K * uu + TX, K * vv + TY


def _read(path):
    return np.asarray(Image.open(path).convert('RGBA')).astype(np.float64) / 255.0


def _boy_project():
    """Проект RML мальчика с картинками, как их видит сборка: `rive create`
    + `underpaint`. Кэш во временной папке по md5 исходника."""
    md5 = hashlib.md5(open(REV, 'rb').read()).hexdigest()[:12]
    cache = os.path.join(tempfile.gettempdir(), f'paws_boy_src_{md5}')
    done = os.path.join(cache, '.done')
    if os.path.exists(done):
        return os.path.join(cache, 'bear')
    shutil.rmtree(cache, ignore_errors=True)
    os.makedirs(cache)
    shutil.copy(REV, os.path.join(cache, 'bear.rev'))
    env = dict(os.environ, RIVE_NO_TUI='1')
    subprocess.run(['rive', 'create', 'bear', '--from-rev=bear.rev'], cwd=cache, env=env, check=True,
                   stdout=subprocess.DEVNULL)
    project = os.path.join(cache, 'bear')
    import underpaint  # noqa: E402  (tool/rive)
    root = ET.parse(os.path.join(project, 'scene.rml')).getroot()
    byname = {i.get('name'): i for i in root.iter('Image')}
    underpaint.build(project, root, byname)
    open(done, 'w').write('ok')
    return project


def load_sources(bear):
    """{слой: RGBA float 0..1, H × W × 4} — те же пиксели, что в .riv 31e1897."""
    if bear == 'boy':
        project = _boy_project()
        return {k: _read(os.path.join(project, f + '.png')) for k, f in BOY_FILES.items()}
    if bear == 'girl':
        return {k: _read(os.path.join(GIRL_LAYERS, f + '.png')) for k, f in GIRL_FILES.items()}
    raise ValueError(bear)


def over(top, bottom):
    """Премультиплицированное наложение RGBA (0..1, цвет не умножен)."""
    ta, ba = top[..., 3:4], bottom[..., 3:4]
    a = ta + ba * (1 - ta)
    rgb = (top[..., :3] * ta + bottom[..., :3] * ba * (1 - ta)) / np.maximum(a, 1e-9)
    return np.concatenate([np.where(a > 1e-9, rgb, top[..., :3]), a], -1)


def composite(stack):
    """Наложение слоёв снизу вверх на прозрачном: (цвет · альфа, альфа)."""
    pm = np.zeros(stack[0].shape[:2] + (3,))
    a = np.zeros(stack[0].shape[:2])
    for lay in stack:
        la = lay[..., 3]
        pm = lay[..., :3] * la[..., None] + pm * (1 - la[..., None])
        a = la + a * (1 - la)
    return pm, a


def transmittance(layers, names):
    """Сколько света проходит сквозь слои `names` (покой)."""
    t = np.ones((H, W))
    for n in names:
        if n in layers:
            t *= 1 - layers[n][..., 3]
    return t


def lstar(rgb):
    """CIE L* из sRGB 0..1."""
    c = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    y = 0.2126 * c[..., 0] + 0.7152 * c[..., 1] + 0.0722 * c[..., 2]
    return np.where(y > 0.008856, 116 * np.cbrt(y) - 16, 903.3 * y)


def save_rgba(path, rgba, bleed=True):
    """RGBA 0..1 → PNG 8 бит. `bleed`: цвет совсем прозрачных пикселей —
    от ближайшего плотного (`girl_layers.bleed`: Rive смешивает соседние
    пиксели без учёта прозрачности, чёрный край дал бы серую кайму).
    Пиксели с альфой > 0 не трогаются — композит покоя от этого не меняется."""
    from scipy import ndimage
    out = np.clip(np.round(rgba * 255), 0, 255).astype(np.uint8)
    if bleed:
        a = out[..., 3]
        solid = a >= 128
        if solid.any():
            _, (iy, ix) = ndimage.distance_transform_edt(~solid, return_indices=True)
            empty = a == 0
            out[empty, :3] = out[iy[empty], ix[empty], :3]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(out, 'RGBA').save(path, optimize=True)
    return out


def save_mask(path, m):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(np.clip(np.round(m * 255), 0, 255).astype(np.uint8), 'L').save(path, optimize=True)
