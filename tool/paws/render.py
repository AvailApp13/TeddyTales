"""Питоновский рендер собранного рига мишки — для проверок и подложек лапок.

Зачем. План лапок (`docs/paws/plan.md`, п. 5.2 и Р8) требует «тот же
питоновский рендер» для подложек генерации и для проверок сборки
(`check_rest_identity`, `check_idle_drift`, `check_holes`, `check_stretch`).
Снимки `rive --screenshot` (CLI 1.1.1) для этого не годятся: они не рисуют
картинки без сетки (лапы, стопы, бусины глаз, подкладку капюшона) и векторный
шов рта, каждый кадр — 25 с, и в нём нельзя поставить позу без новой сборки.

Что читает. RML-проект, который собирает `build_bear.py` (`scene.rml` и
картинки рядом; `face_v2.py` / `face_v2_girl.py` печатают путь, последний
лежит в `/tmp/rive_bear_*/bear`). Вместо пути можно написать `boy` / `girl` —
возьмётся самая свежая сборка нового лица (v3 / girl_v2) во временной папке.

Как считает (как рантайм Rive):
- кости: `RootBone` — свои x/y (ключи 90/91), `Bone` стоит на конце родителя
  (x = длина родителя, ключ 89), поворот 15, масштаб 16/17; узлы и картинки —
  x/y 13/14; мир = мир родителя · T·R·S; `TransformConstraint` (лапы, стопы,
  голова, подкладка) — мир цели со своей силой;
- сетки со скином: вершина = Σ wᵢ/255 · мирᵢ · bindᵢ⁻¹ · (Skin · v), слот 0 —
  единичная матрица, веса не нормируются (как `Weight::deform`); ключи вершин
  24/25 — до скина; картинки без сетки — квадрат текстуры от origin;
- треугольники: покрытие по центрам пикселей с правилом «верх-лево» в
  фиксированной точке 1/256 px (общий край не рисуется дважды, щелей нет),
  текстура — билинейно, с премультиплицированной альфой, края — clamp;
  внутри одной сетки перекрытия кладутся по порядку треугольников, как на GPU;
- порядок: первый в документе — сверху (обход в глубину, рисуется с конца);
  прозрачность — произведение по предкам; режимы srcOver / multiply / screen
  (для будущих слоёв света, п. 2.3);
- векторные фигуры (шов рта, брови, белки, блики): заливка и обводка
  ломаных и эллипсов с суперсэмплингом 4×4, обрезка `ClippingShape`, мягкий
  край `Feather` — гауссом. Это приближение (скругления углов вершин не
  считаются), для тела и рук не нужно;
- клипы: `LinearAnimation` в момент времени — hold / linear / cubic
  (CSS cubic-bezier, как `CubicEaseInterpolator`), петля / один раз / пинг-понг,
  смешивание слоёв с силой (`mix`) — как `KeyFrameDouble::applyDouble`.

Как вызывать:

    import render
    rig = render.load('boy')                       # или путь к проекту
    img = render.render(rig)                       # поза привязки, холст слоёв 1333×2000
    img = render.render(rig, animation='idle_life', time=1.5, view='artboard', size=1024)
    img = render.render(rig, pose={'e_arm_l1': {'drot': math.radians(40)}})
    img = render.render(rig, animation=[('idle_life', 2.0), ('emo_joy', 0.4, 1.0)])
    for th, img in render.sweep(rig, 'l', range(0, 111, 5)): ...

Вид (`view`): `'canvas'` — холст слоёв 1333×2000, пиксель в пиксель с
картинками слоёв (покой — тождество текстур, для `check_rest_identity`);
`'artboard'` — артборд 1024×1024 в размере `size` (как `rive --screenshot`);
`View.window(x0, y0, x1, y1, scale)` — рамка артборда (подложки, крупные
планы). `ss` — суперсэмплинг (n×n отсчётов на пиксель, усреднение).

Результат — RGBA float32 0…1 (цвет не умножен на альфу; `premultiplied=True`
— умножен). `bg` — подложить цвет (`'#808080'`).

Помощники для проверок: `silhouette` (альфа выбранных слоёв), `closing` и
`holes` (морфологическое закрытие, щели внутри силуэта), `stretch` (главные
растяжения треугольников против позы привязки), `vertices` (вершины слоя в
единицах артборда), `bone_world`, `theta`, `arm_pose`, `sweep` (развёртка θ для
стороны по п. 1.1, с плечевым ритмом Р4), `compare` (разница двух кадров).

Командная строка:

    python3 tool/paws/render.py <проект|boy|girl> <out.png> [--anim idle_life --time 1.5]
        [--pose e_arm_l1:drot=0.7,e_hand_l:rot=0.1] [--theta l:40] [--view canvas|artboard]
        [--size 1024] [--ss 2] [--hide a,b] [--only a,b] [--bg 808080] [--list]

Проверка рендера против `rive --screenshot` и кадров приложения —
`tool/paws/test_render.py`. Сверено 29.11 на сборках 31e1897 (v3, girl_v2):
- холст, поза привязки: внутри сетки каждый слой = своя текстура (≤ 0,12/255),
  лапы и стопы — вся текстура; это и нужно `check_rest_identity`;
- против `rive --screenshot` (артборд 1024): слои с сеткой — в среднем
  ≈ 0,5–1/255 (ткань внутри ≈ 0,5: CLI тоже без мип-мапов, `ss=1` ближе всего);
  рука +40° — контур рукава совпал до 0,1 px; кадр n `preview.py` — это
  n/60 с клипа, кадры `idle_life` и разбивок совпали так же;
- особенности CLI 1.1.1: не рисует картинки без сетки (лапы, стопы, бусины,
  подкладку) и векторы со скином (шов рта, обрезку бусин); с подставленной
  сеткой-квадратом рисует, но цепочки с `TransformConstraint` пересчитывает,
  только если их кости ключованы в кадре — иначе лапы и стопы стоят не там.
  Приложение ключует их каждый кадр, и там они там же, где у этого рендера.
"""
import base64
import glob
import math
import os
import sys
import tempfile
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

# --- Mat2D (как в рантайме Rive): [a, b, c, d, tx, ty], x' = a·x + c·y + tx ----------
IDENT = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)


def mmul(m, n):
    a, b, c, d, tx, ty = m
    e, f, g, h, ux, uy = n
    return (a * e + c * f, b * e + d * f, a * g + c * h, b * g + d * h,
            a * ux + c * uy + tx, b * ux + d * uy + ty)


def minv(m):
    a, b, c, d, tx, ty = m
    det = a * d - b * c
    if det == 0:
        return IDENT
    i = 1.0 / det
    return (d * i, -b * i, -c * i, a * i, (c * ty - d * tx) * i, (b * tx - a * ty) * i)


def mapply(m, pts):
    pts = np.asarray(pts, np.float64)
    a, b, c, d, tx, ty = m
    return np.stack([a * pts[..., 0] + c * pts[..., 1] + tx, b * pts[..., 0] + d * pts[..., 1] + ty], -1)


def trs(x, y, rot, sx, sy):
    c, s = math.cos(rot), math.sin(rot)
    return (c * sx, s * sx, -s * sy, c * sy, x, y)


def decompose(m):
    a, b, c, d, tx, ty = m
    rot = math.atan2(b, a)
    den = a * a + b * b
    sx = math.sqrt(den)
    sy = (a * d - c * b) / sx if sx else 0.0
    skew = math.atan2(a * c + b * d, den)
    return dict(x=tx, y=ty, rot=rot, sx=sx, sy=sy, skew=skew)


def compose(p):
    m = list(trs(p['x'], p['y'], p['rot'], p['sx'], p['sy']))
    if p['skew']:
        m[2] = m[0] * p['skew'] + m[2]
        m[3] = m[1] * p['skew'] + m[3]
    return tuple(m)


def constrain_blend(a, b, t):
    """TransformConstraint::constrain: мир a → мир цели b с силой t."""
    if t >= 1.0:
        return compose(decompose(b))
    pa, pb = decompose(a), decompose(b)
    ra, rb = math.fmod(pa['rot'], 2 * math.pi), math.fmod(pb['rot'], 2 * math.pi)
    diff = rb - ra
    if diff > math.pi:
        diff -= 2 * math.pi
    elif diff < -math.pi:
        diff += 2 * math.pi
    ti = 1.0 - t
    return compose(dict(x=pa['x'] * ti + pb['x'] * t, y=pa['y'] * ti + pb['y'] * t, rot=ra + diff * t,
                        sx=pa['sx'] * ti + pb['sx'] * t, sy=pa['sy'] * ti + pb['sy'] * t,
                        skew=pa['skew'] * ti + pb['skew'] * t))


# --- свойства и ключи ------------------------------------------------------------
_T = {15: 'rotation', 16: 'scaleX', 17: 'scaleY', 18: 'opacity'}
_NXY = {13: 'x', 14: 'y'}
_PAR = {20: 'width', 21: 'height', 123: 'originX', 124: 'originY'}
PROPS = {   # тег → {ключ свойства: имя}; чужой ключ рантайм молча пропускает — и мы
    'Node': {**_NXY, **_T}, 'Shape': {**_NXY, **_T}, 'PointsPath': {**_NXY, **_T},
    'Image': {**_NXY, **_T, 380: 'originX', 381: 'originY'},
    'Ellipse': {**_NXY, **_T, **_PAR}, 'Rectangle': {**_NXY, **_T, **_PAR, 31: 'cornerRadiusTL'},
    'Bone': {**_T, 89: 'length'}, 'RootBone': {90: 'x', 91: 'y', 89: 'length', **_T},
    'MeshVertex': {24: 'x', 25: 'y'}, 'ContourMeshVertex': {24: 'x', 25: 'y'},
    'StraightVertex': {24: 'x', 25: 'y', 26: 'radius'},
    'Stroke': {47: 'thickness'}, 'TransformConstraint': {172: 'strength'}, 'Feather': {749: 'strength'},
}
DEFAULTS = {'x': 0.0, 'y': 0.0, 'rotation': 0.0, 'scaleX': 1.0, 'scaleY': 1.0, 'opacity': 1.0,
            'length': 0.0, 'originX': 0.5, 'originY': 0.5, 'width': 0.0, 'height': 0.0,
            'radius': 0.0, 'thickness': 1.0, 'cornerRadiusTL': 0.0}
TRANSFORM_TAGS = {'Artboard', 'Node', 'Image', 'Shape', 'PointsPath', 'Ellipse', 'Rectangle', 'Bone',
                  'RootBone', 'Solo'}
VERTEX_TAGS = ('ContourMeshVertex', 'MeshVertex')
PATH_TAGS = ('PointsPath', 'Ellipse', 'Rectangle')
BLEND = {'3': 'srcOver', 'srcOver': 'srcOver', '14': 'screen', 'screen': 'screen',
         '24': 'multiply', 'multiply': 'multiply'}
INTERP = {'hold': 0, '0': 0, 'linear': 1, '1': 1, 'cubic': 2, '2': 2}
LOOP = {'oneShot': 0, '0': 0, 'loop': 1, '1': 1, 'pingPong': 2, '2': 2}
_FLOAT_ATTRS = set(DEFAULTS) | {'xx', 'xy', 'yx', 'yy', 'tx', 'ty', 'strength', 'u', 'v'}


def _f(e, k, d=0.0):
    v = e.get(k)
    return float(v) if v is not None else d


def _varuints(data):
    out, cur, shift = [], 0, 0
    for byte in data:
        cur |= (byte & 0x7F) << shift
        if byte & 0x80:
            shift += 7
        else:
            out.append(cur)
            cur, shift = 0, 0
    return out


class Comp:
    __slots__ = ('id', 'tag', 'name', 'parent', 'children', 'a', 'raw')

    def __init__(self, cid, tag, name, parent, a, raw):
        self.id, self.tag, self.name, self.parent = cid, tag, name, parent
        self.children, self.a, self.raw = [], a, raw


class Mesh:
    """Сетка картинки (или квадрат картинки без сетки): вершины в своей системе
    картинки, uv в долях текстуры, треугольники, скин."""
    __slots__ = ('xy', 'uv', 'tri', 'wi', 'wv', 'skin', 'tendons', 'vids', 'contour')


class PathGeo:
    __slots__ = ('kind', 'xy', 'closed', 'wi', 'wv', 'skin', 'tendons', 'vids')


class Anim:
    __slots__ = ('name', 'fps', 'duration', 'loop', 'speed', 'work', 'keys')


class Rig:
    """Разобранный проект: компоненты, порядок отрисовки, сетки, клипы."""

    def __init__(self, project):
        self.project = os.path.abspath(project)
        self._tex = {}
        self._parse()

    # .......................................................................... разбор
    def _parse(self):
        scene = os.path.join(self.project, 'scene.rml')
        root = ET.parse(scene).getroot()
        self.assets = {}
        for ia in root.iter('ImageAsset'):
            self.assets[ia.get('id')] = dict(file=ia.get('file'), w=_f(ia, 'width'), h=_f(ia, 'height'),
                                             name=ia.get('name'))
        ab = root.find('Artboard')
        self.artboard = dict(name=ab.get('name'), w=_f(ab, 'width'), h=_f(ab, 'height'),
                             ox=_f(ab, 'originX'), oy=_f(ab, 'originY'))
        self.comps, self.order, self.meshes, self.paths = {}, [], {}, {}
        self.vertex_index = {}      # id вершины → (id владельца, номер)
        self.clips = {}             # id компонента → [id ClippingShape]
        anims = []
        n_auto = [0]

        def walk(e, parent):
            tag = e.tag
            if tag in ('LinearAnimation',):
                anims.append(e)
                return
            if tag in ('StateMachine', 'ViewModel', 'ViewModelInstance', 'DataEnumCustom'):
                return
            if tag in VERTEX_TAGS or tag in ('StraightVertex', 'Weight', 'Tendon', 'CubicWeight'):
                return
            cid = e.get('id')
            if cid is None:
                n_auto[0] += 1
                cid = f'_auto{n_auto[0]}'
            a = {k: float(v) for k, v in e.attrib.items() if k in _FLOAT_ATTRS}
            c = Comp(cid, tag, e.get('name', ''), parent, a, dict(e.attrib))
            self.comps[cid] = c
            if parent is not None:
                self.comps[parent].children.append(cid)
            self.order.append(cid)
            if tag == 'Mesh':
                self.meshes[parent] = self._mesh(e)
            elif tag in PATH_TAGS:
                self.paths[cid] = self._path(e, tag)
            elif tag == 'ClippingShape':
                self.clips.setdefault(parent, []).append(cid)
            for ch in e:
                walk(ch, cid)

        walk(ab, None)
        self.artboard_id = ab.get('id')
        # картинки без сетки — квадрат текстуры
        for cid in self.order:
            c = self.comps[cid]
            if c.tag == 'Image' and cid not in self.meshes:
                self.meshes[cid] = None
        self.by_name = {}
        for cid in self.order:
            self.by_name.setdefault(self.comps[cid].name, []).append(cid)
        # отрисовка: первый в документе — сверху
        self.draw_order = [cid for cid in reversed(self.order) if self.comps[cid].tag in ('Image', 'Shape')]
        self.anims = {}
        for an in anims:
            a = self._anim(an)
            self.anims[a.name] = a

    def _weights(self, verts):
        wi = np.zeros((len(verts), 4), np.int32)
        wv = np.zeros((len(verts), 4), np.float64)
        for i, v in enumerate(verts):
            w = v.find('Weight')
            if w is None:
                w = v.find('CubicWeight')
            vals = int(w.get('values', '255')) if w is not None else 255
            idx = int(w.get('indices', '1')) if w is not None else 0
            for s in range(4):
                wv[i, s] = ((vals >> (8 * s)) & 255) / 255.0
                wi[i, s] = (idx >> (8 * s)) & 255
        return wi, wv

    @staticmethod
    def _skin(e):
        sk = e.find('Skin')
        if sk is None:
            return None, []
        m = (_f(sk, 'xx', 1), _f(sk, 'xy'), _f(sk, 'yx'), _f(sk, 'yy', 1), _f(sk, 'tx'), _f(sk, 'ty'))
        tendons = []
        for t in sk.findall('Tendon'):
            bind = (_f(t, 'xx', 1), _f(t, 'xy'), _f(t, 'yx'), _f(t, 'yy', 1), _f(t, 'tx'), _f(t, 'ty'))
            tendons.append((t.get('boneId'), minv(bind)))
        return m, tendons

    def _mesh(self, e):
        m = Mesh()
        verts = [v for v in e if v.tag in VERTEX_TAGS]
        m.xy = np.array([(_f(v, 'x'), _f(v, 'y')) for v in verts], np.float64).reshape(-1, 2)
        m.uv = np.array([(_f(v, 'u'), _f(v, 'v')) for v in verts], np.float64).reshape(-1, 2)
        m.contour = sum(1 for v in verts if v.tag == 'ContourMeshVertex')
        idx = _varuints(base64.b64decode(e.get('triangleIndexBytes', '')))
        m.tri = np.array(idx, np.int64).reshape(-1, 3)
        m.skin, m.tendons = self._skin(e)
        m.wi, m.wv = self._weights(verts)
        m.vids = [v.get('id') for v in verts]
        return m

    def _path(self, e, tag):
        p = PathGeo()
        p.kind = tag
        p.closed = e.get('isClosed') == 'true'
        p.skin, p.tendons = self._skin(e)
        verts = [v for v in e if v.tag.endswith('Vertex')]
        bad = [v.tag for v in verts if v.tag != 'StraightVertex']
        if bad:
            print(f'render: {e.get("name")}: вершины {set(bad)} рисуются ломаной', file=sys.stderr)
        p.xy = np.array([(_f(v, 'x'), _f(v, 'y')) for v in verts], np.float64).reshape(-1, 2)
        p.wi, p.wv = self._weights(verts)
        p.vids = [v.get('id') for v in verts]
        return p

    def _anim(self, e):
        a = Anim()
        a.name = e.get('name')
        a.fps = _f(e, 'fps', 60.0) or 60.0
        a.duration = _f(e, 'duration', 60.0)
        a.loop = LOOP.get(e.get('loopValue', 'oneShot'), 0)
        a.speed = _f(e, 'speed', 1.0)
        a.work = None
        if e.get('enableWorkArea') == 'true':
            a.work = (_f(e, 'workStart', 0), _f(e, 'workEnd', a.duration))
        a.keys = []
        for ko in e.findall('KeyedObject'):
            oid = ko.get('objectId')
            for kp in ko.findall('KeyedProperty'):
                pk = int(kp.get('propertyKey'))
                frames = []
                for kf in kp:
                    if kf.tag != 'KeyFrameDouble':
                        continue
                    it = INTERP.get(kf.get('interpolationType', 'hold'), 0)
                    cub = None
                    ce = kf.find('CubicEaseInterpolator')
                    if it == 2:
                        cub = (_f(ce, 'x1', 0.42), _f(ce, 'y1', 0.0), _f(ce, 'x2', 0.58), _f(ce, 'y2', 1.0)) \
                            if ce is not None else (0.42, 0.0, 0.58, 1.0)
                    frames.append((_f(kf, 'frame') / a.fps, _f(kf, 'value'), it, cub))
                if frames:
                    a.keys.append((oid, pk, frames))
        return a

    # ........................................................................ доступ
    def find(self, name, tag=None):
        """id компонента по имени (или id); неоднозначное имя — ошибка."""
        if name in self.comps:
            return name
        ids = [i for i in self.by_name.get(name, []) if tag is None or self.comps[i].tag == tag]
        if len(ids) != 1:
            raise KeyError(f'{name}: найдено {len(ids)}')
        return ids[0]

    def texture(self, cid):
        """RGBA uint8 текстуры картинки (кэш)."""
        aid = self.comps[cid].raw.get('assetId')
        if aid not in self._tex:
            path = os.path.join(self.project, self.assets[aid]['file'])
            self._tex[aid] = np.ascontiguousarray(np.asarray(Image.open(path).convert('RGBA')))
        return self._tex[aid]

    def alpha_box(self, cid):
        """Рамка непрозрачной части текстуры (пиксели, с полем 1 px)."""
        aid = self.comps[cid].raw.get('assetId')
        box = self._boxes.get(aid) if hasattr(self, '_boxes') else None
        if box is None:
            if not hasattr(self, '_boxes'):
                self._boxes = {}
            a = self.texture(cid)[..., 3]
            th, tw = a.shape
            ys, xs = np.nonzero(a.any(1))[0], np.nonzero(a.any(0))[0]
            if len(ys) == 0:
                box = (0, 0, 0, 0)
            else:
                box = (max(xs[0] - 1, 0), max(ys[0] - 1, 0), min(xs[-1] + 2, tw), min(ys[-1] + 2, th))
            self._boxes[aid] = box
        return box

    def layer_names(self):
        return [self.comps[c].name for c in self.draw_order]


_RIGS = {}


def load(project):
    """Rig по пути проекта или `boy` / `girl` (свежая сборка нового лица).
    Разобранный проект держится в памяти, пока `scene.rml` не изменится."""
    if isinstance(project, Rig):
        return project
    if project in ('boy', 'girl'):
        project = find_project(project)
    project = os.path.abspath(project)
    scene = os.path.join(project, 'scene.rml')
    key = (project, os.path.getmtime(scene), os.path.getsize(scene))
    rig = _RIGS.get(key)
    if rig is None:
        rig = Rig(project)
        if len(_RIGS) >= 2:            # текстуры одного проекта ~0,3 ГБ — больше двух не держим
            _RIGS.pop(next(iter(_RIGS)))
        _RIGS[key] = rig
    return rig


def find_project(bear):
    """Самая свежая сборка нового лица во временной папке: boy → Bear_Boy с
    лицом v2 (`face_seam_nose`), girl → Bear_Girl с лицом v2."""
    want = {'boy': 'Bear_Boy', 'girl': 'Bear_Girl'}[bear]
    best = None
    for scene in glob.glob(os.path.join(tempfile.gettempdir(), 'rive_bear_*', 'bear', 'scene.rml')):
        try:
            with open(scene, 'rb') as fh:
                head = fh.read(4096).decode('utf-8', 'replace')
            if f'name="{want}"' not in head:
                continue
            with open(scene, 'rb') as fh:
                if b'face_seam_nose' not in fh.read():
                    continue
        except OSError:
            continue
        t = os.path.getmtime(scene)
        if best is None or t > best[0]:
            best = (t, os.path.dirname(scene))
    if best is None:
        raise FileNotFoundError(f'нет сборки {bear} во {tempfile.gettempdir()}/rive_bear_*')
    return best[1]


# --- клипы ---------------------------------------------------------------------
def _bez(t, a, b):
    return 3 * (1 - t) ** 2 * t * a + 3 * (1 - t) * t * t * b + t ** 3


def _bez_slope(t, a, b):
    return 3 * (1 - t) ** 2 * a + 6 * (1 - t) * t * (b - a) + 3 * t * t * (1 - b)


def cubic_ease(x1, y1, x2, y2, f):
    """CubicEaseInterpolator::transform: доля времени → доля пути."""
    if f <= 0.0 or f >= 1.0:
        return _bez(min(max(f, 0.0), 1.0), y1, y2)
    t = f
    for _ in range(8):
        s = _bez_slope(t, x1, x2)
        if abs(s) < 1e-9:
            break
        t2 = t - (_bez(t, x1, x2) - f) / s
        if not 0.0 <= t2 <= 1.0:
            break
        t = t2
    if abs(_bez(t, x1, x2) - f) > 1e-9:
        lo, hi = 0.0, 1.0
        for _ in range(60):
            t = (lo + hi) / 2
            if _bez(t, x1, x2) < f:
                lo = t
            else:
                hi = t
    return _bez(t, y1, y2)


def key_value(frames, sec):
    """KeyedProperty::apply: значение свойства в момент `sec` (секунды)."""
    n = len(frames)
    lo, hi = 0, n - 1
    idx = None
    while lo <= hi:                       # closestFrameIndex
        mid = (lo + hi) >> 1
        s = frames[mid][0]
        if s < sec:
            lo = mid + 1
        elif s > sec:
            hi = mid - 1
        else:
            idx = mid
            break
    if idx is None:
        idx = lo
    if idx == 0:
        return frames[0][1]
    if idx >= n:
        return frames[-1][1]
    s1, v1, _, _ = frames[idx]
    if sec == s1:
        return v1
    s0, v0, it, cub = frames[idx - 1]
    if it == 0:
        return v0
    f = (sec - s0) / (s1 - s0)
    if it == 2 and cub is not None:
        f = cubic_ease(*cub, f)
    return v0 + (v1 - v0) * f


def anim_time(anim, time=None, frame=None):
    """Секунды клипа с учётом петли: время больше длины — по `loopValue`."""
    fps = anim.fps
    sec = (frame / fps) if frame is not None else float(time or 0.0)
    start, end = (anim.work[0] / fps, anim.work[1] / fps) if anim.work else (0.0, anim.duration / fps)
    dur = end - start
    if dur <= 0:
        return start
    if anim.loop == 1:
        return start + (sec - start) % dur if sec >= end or sec < start else sec
    if anim.loop == 2:
        k = (sec - start) % (2 * dur)
        return start + (k if k <= dur else 2 * dur - k)
    return min(max(sec, start), end)


# --- состояние ---------------------------------------------------------------------
class State:
    """Значения свойств после клипов и позы, мировые матрицы, прозрачности."""

    def __init__(self, rig, animations=(), pose=None):
        self.rig = rig
        self.vals = {}
        self.vert = {}      # (id владельца) → {номер: [x, y]}
        for spec in animations:
            self._apply(spec)
        if pose:
            self._pose(pose)
        self.world = {}
        self.opac = {}

    def get(self, cid, attr):
        v = self.vals.get((cid, attr))
        if v is not None:
            return v
        return self.rig.comps[cid].a.get(attr, DEFAULTS.get(attr, 0.0))

    def set(self, cid, attr, v):
        self.vals[(cid, attr)] = v

    def _apply(self, spec):
        rig = self.rig
        name, t, mix = (spec + (1.0,))[:3] if len(spec) == 2 else spec
        anim = rig.anims[name]
        sec = anim_time(anim, time=t)
        for oid, pk, frames in anim.keys:
            c = rig.comps.get(oid)
            if c is None:
                vi = rig.vertex_index.get(oid)
                if vi is None:
                    vi = self._index_vertex(oid)
                if vi is None or pk not in (24, 25):
                    continue
                owner, i = vi
                v = key_value(frames, sec)
                d = self.vert.setdefault(owner, {})
                xy = d.get(i)
                if xy is None:
                    base = (rig.meshes[owner] if owner in rig.meshes else rig.paths[owner]).xy[i]
                    xy = d[i] = [float(base[0]), float(base[1])]
                k = pk - 24
                xy[k] = v if mix == 1.0 else xy[k] * (1 - mix) + v * mix
                continue
            attr = PROPS.get(c.tag, {}).get(pk)
            if attr is None:
                continue                   # чужой ключ — рантайм пропускает
            v = key_value(frames, sec)
            if mix != 1.0:
                v = self.get(oid, attr) * (1.0 - mix) + v * mix
            self.vals[(oid, attr)] = v

    def _index_vertex(self, vid):
        rig = self.rig
        if not rig.vertex_index:
            for owner, m in list(rig.meshes.items()) + list(rig.paths.items()):
                if m is None:
                    continue
                for i, v in enumerate(m.vids):
                    if v is not None:
                        rig.vertex_index[v] = (owner, i)
        return rig.vertex_index.get(vid)

    def _pose(self, pose):
        rig = self.rig
        for name, spec in pose.items():
            cid = rig.find(name)
            c = rig.comps[cid]
            for k, v in spec.items():
                if k in ('rot', 'rotation'):
                    self.set(cid, 'rotation', v)
                elif k == 'drot':
                    self.set(cid, 'rotation', self.get(cid, 'rotation') + v)
                elif k in ('x', 'y', 'length', 'opacity', 'scaleX', 'scaleY'):
                    if c.tag == 'Bone' and k in ('x', 'y'):
                        raise ValueError(f'{name}: у Bone нет своих x/y')
                    self.set(cid, k, v)
                elif k in ('dx', 'dy'):
                    a = k[1]
                    self.set(cid, a, self.get(cid, a) + v)
                elif k == 'scale':
                    self.set(cid, 'scaleX', v)
                    self.set(cid, 'scaleY', v)
                elif k == 'vertices':          # {номер: (x, y)} — до скина; картинка или путь
                    if cid not in rig.meshes and cid not in rig.paths:
                        raise KeyError(f'поза {name}: вершины бывают у картинки с сеткой или пути')
                    d = self.vert.setdefault(cid, {})
                    for i, xy in v.items():
                        d[int(i)] = [float(xy[0]), float(xy[1])]
                else:
                    raise KeyError(f'поза {name}: неизвестное {k}')

    # ......................................................................... мир
    def W(self, cid):
        w = self.world.get(cid)
        if w is not None:
            return w
        rig = self.rig
        c = rig.comps[cid]
        p = c.parent
        while p is not None and rig.comps[p].tag not in TRANSFORM_TAGS:
            p = rig.comps[p].parent
        if c.tag == 'Artboard':
            w = IDENT
        else:
            pw = self.W(p) if p is not None else IDENT
            if c.tag == 'Bone':
                x, y = (self.get(p, 'length') if rig.comps[p].tag in ('Bone', 'RootBone') else 0.0), 0.0
            else:
                x, y = self.get(cid, 'x'), self.get(cid, 'y')
            w = mmul(pw, trs(x, y, self.get(cid, 'rotation'), self.get(cid, 'scaleX'), self.get(cid, 'scaleY')))
            for ch in c.children:
                cc = rig.comps[ch]
                if cc.tag == 'TransformConstraint' and cc.raw.get('targetId') in rig.comps:
                    s = self.get(ch, 'strength') if 'strength' in cc.a or (ch, 'strength') in self.vals else 1.0
                    if s > 0:
                        if cc.raw.get('sourceSpaceValue', 'world') not in ('world', '0') or \
                                cc.raw.get('destSpaceValue', 'world') not in ('world', '0'):
                            raise NotImplementedError('TransformConstraint в локальном пространстве')
                        w = constrain_blend(w, self.W(cc.raw['targetId']), s)
        self.world[cid] = w
        return w

    def opacity(self, cid):
        o = self.opac.get(cid)
        if o is not None:
            return o
        rig = self.rig
        c = rig.comps[cid]
        o = self.get(cid, 'opacity') if c.tag in TRANSFORM_TAGS else 1.0
        if c.raw.get('hidden') == 'true':
            o = 0.0
        if c.parent is not None and o > 0:
            o *= self.opacity(c.parent)
        self.opac[cid] = o
        return o

    # ..................................................................... вершины
    def _local_xy(self, owner, geo):
        d = self.vert.get(owner)
        if not d:
            return geo.xy
        xy = geo.xy.copy()
        for i, v in d.items():
            xy[i] = v
        return xy

    def skinned(self, owner, geo, xy):
        """Вершины в мире артборда: скин или мир владельца."""
        if geo.skin is None:
            return None
        bm = np.empty((len(geo.tendons) + 1, 6))
        bm[0] = IDENT
        for k, (bone, inv_bind) in enumerate(geo.tendons):
            bm[k + 1] = mmul(self.W(bone), inv_bind)
        pw = mapply(geo.skin, xy)
        M = np.einsum('ns,nsj->nj', geo.wv, bm[geo.wi])
        return np.stack([M[:, 0] * pw[:, 0] + M[:, 2] * pw[:, 1] + M[:, 4],
                         M[:, 1] * pw[:, 0] + M[:, 3] * pw[:, 1] + M[:, 5]], -1)

    def image_geometry(self, cid):
        """(вершины в мире артборда, uv в пикселях текстуры, треугольники)."""
        rig = self.rig
        m = rig.meshes.get(cid)
        tex = rig.texture(cid)
        th, tw = tex.shape[:2]
        if m is None:
            # квадрат картинки, урезанный до непрозрачной части текстуры (+1 px):
            # за ней выборка даёт ровно ноль, а кадр считается в разы быстрее
            x0, y0, x1, y1 = rig.alpha_box(cid)
            ox, oy = self.get(cid, 'originX'), self.get(cid, 'originY')
            UV = np.array([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], np.float64)
            P = mapply(self.W(cid), UV - (tw * ox, th * oy))
            return P, UV, np.array([[0, 1, 2], [0, 2, 3]], np.int64)
        xy = self._local_xy(cid, m)
        P = self.skinned(cid, m, xy)
        if P is None:
            P = mapply(self.W(cid), xy)
        return P, m.uv * (tw, th), m.tri

    def path_polys(self, shape_id):
        """Ломаные фигуры в мире артборда: [(точки N×2, замкнута)]."""
        rig = self.rig
        out = []
        for ch in rig.comps[shape_id].children:
            c = rig.comps[ch]
            if c.tag not in PATH_TAGS:
                continue
            if c.raw.get('hidden') == 'true' or int(c.raw.get('pathFlags', '0')) & 1:
                continue
            g = rig.paths[ch]
            if c.tag == 'PointsPath':
                xy = self._local_xy(ch, g)
                P = self.skinned(ch, g, xy)
                if P is None:
                    P = mapply(self.W(ch), xy)
                out.append((P, g.closed))
            else:
                w, h = self.get(ch, 'width'), self.get(ch, 'height')
                ox, oy = self.get(ch, 'originX'), self.get(ch, 'originY')
                cx, cy = w * (0.5 - ox), h * (0.5 - oy)
                if c.tag == 'Ellipse':
                    t = np.linspace(0, 2 * np.pi, 97)[:-1]
                    loc = np.stack([cx + w / 2 * np.cos(t), cy + h / 2 * np.sin(t)], -1)
                else:
                    loc = np.array([[cx - w / 2, cy - h / 2], [cx + w / 2, cy - h / 2],
                                    [cx + w / 2, cy + h / 2], [cx - w / 2, cy + h / 2]])
                out.append((mapply(self.W(ch), loc), True))
        return out


# --- вид --------------------------------------------------------------------------
class View:
    """Перевод артборда в пиксели кадра: матрица (Mat2D) и размер."""

    def __init__(self, m, w, h):
        self.m, self.w, self.h = tuple(m), int(w), int(h)

    @staticmethod
    def artboard(rig, size=1024):
        k = size / rig.artboard['w']
        return View((k, 0, 0, k, 0, 0), size, round(rig.artboard['h'] * k))

    @staticmethod
    def canvas(rig, layer='shirt_img'):
        """Холст слоёв: пиксель кадра = пиксель картинки слоя в покое
        (обратная матрица Skin слоя `layer`)."""
        cid = rig.find(layer)
        m = rig.meshes[cid]
        tex_w, tex_h = rig.assets[rig.comps[cid].raw['assetId']]['w'], \
            rig.assets[rig.comps[cid].raw['assetId']]['h']
        return View(mmul((1, 0, 0, 1, tex_w / 2, tex_h / 2), minv(m.skin)), tex_w, tex_h)

    @staticmethod
    def window(x0, y0, x1, y1, scale=1.0):
        """Рамка артборда x0…x1, y0…y1, `scale` пикселей на единицу."""
        return View((scale, 0, 0, scale, -x0 * scale, -y0 * scale),
                    round((x1 - x0) * scale), round((y1 - y0) * scale))

    @staticmethod
    def canvas_window(rig, x0, y0, x1, y1, w, h=None):
        """Рамка холста слоёв (px 1333×2000) x0…x1, y0…y1 → кадр w×h."""
        h = h or round(w * (y1 - y0) / (x1 - x0))
        c = View.canvas(rig)
        sx, sy = w / (x1 - x0), h / (y1 - y0)
        return View(mmul((sx, 0, 0, sy, -x0 * sx, -y0 * sy), c.m), w, h)

    @staticmethod
    def frame_f(rig, size=1404):
        """Кадр генерации F (п. 1.3, `geometry.json`): px x −24…1380, y 460…1864."""
        import json
        with open(os.path.join(HERE, 'geometry.json'), encoding='utf-8') as fh:
            x0, y0, x1, y1 = json.load(fh)['frame_F']['px']
        return View.canvas_window(rig, x0, y0, x1, y1, size, size)

    def scaled(self, k):
        a, b, c, d, tx, ty = self.m
        return View((a * k, b * k, c * k, d * k, tx * k, ty * k), self.w * k, self.h * k)

    def to_art(self, px):
        return mapply(minv(self.m), px)


def make_view(rig, view='canvas', size=1024):
    if isinstance(view, View):
        return view
    if view == 'canvas':
        return View.canvas(rig)
    if view == 'artboard':
        return View.artboard(rig, size)
    raise ValueError(view)


# --- растр ------------------------------------------------------------------------
CHUNK = 1 << 20


def _sample(tex, U, V, filt):
    """Билинейная выборка текстуры (uint8 RGBA, без умножения) в точках U, V
    (пиксели текстуры, центры на +0,5), clamp; результат — премультиплицированный."""
    th, tw = tex.shape[:2]
    flat = tex.reshape(-1, 4)
    x = U - 0.5
    y = V - 0.5
    x0 = np.floor(x)
    y0 = np.floor(y)
    fx = (x - x0).astype(np.float32)[:, None]
    fy = (y - y0).astype(np.float32)[:, None]
    x0 = x0.astype(np.int64)
    y0 = y0.astype(np.int64)
    xa, xb = np.clip(x0, 0, tw - 1), np.clip(x0 + 1, 0, tw - 1)
    ya, yb = np.clip(y0, 0, th - 1) * tw, np.clip(y0 + 1, 0, th - 1) * tw
    k = np.float32(1 / 255)

    def g(i):
        t = flat[i].astype(np.float32) * k
        if filt == 'premul':
            t[:, :3] *= t[:, 3:4]
        return t
    c = (g(ya + xa) * ((1 - fx) * (1 - fy)) + g(ya + xb) * (fx * (1 - fy))
         + g(yb + xa) * ((1 - fx) * fy) + g(yb + xb) * (fx * fy))
    if filt != 'premul':
        c[:, :3] *= c[:, 3:4]
    return c


def _blend(src, dst, mode):
    if mode == 'srcOver':
        return src + dst * (1 - src[:, 3:4])
    sa, da = src[:, 3:4], dst[:, 3:4]
    if mode == 'multiply':
        rgb = src[:, :3] * (1 - da) + dst[:, :3] * (1 - sa) + src[:, :3] * dst[:, :3]
    elif mode == 'screen':
        rgb = src[:, :3] + dst[:, :3] - src[:, :3] * dst[:, :3]
    else:
        raise NotImplementedError(mode)
    return np.concatenate([rgb, sa + da - sa * da], 1)


def raster_triangles(dst, P, UV, tri, tex, alpha=1.0, mode='srcOver', clip=None, filt='premul',
                     coverage=None):
    """Текстурные треугольники в кадр `dst` (H×W×4, премультиплицированный float32).
    P — вершины в пикселях кадра, UV — в пикселях текстуры. `coverage` — вместо
    текстуры копить номер треугольника (массив H×W int32, −1 — пусто)."""
    H, W = dst.shape[:2] if dst is not None else coverage.shape
    if len(tri) == 0:
        return
    Q = np.rint(P * 256.0).astype(np.int64)
    ia, ib, ic = tri[:, 0], tri[:, 1].copy(), tri[:, 2].copy()
    ax, ay = Q[ia, 0], Q[ia, 1]
    bx, by = Q[ib, 0], Q[ib, 1]
    cx, cy = Q[ic, 0], Q[ic, 1]
    area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
    neg = area < 0
    ib[neg], ic[neg] = tri[neg, 2], tri[neg, 1]
    bx, by = Q[ib, 0], Q[ib, 1]
    cx, cy = Q[ic, 0], Q[ic, 1]
    area = np.abs(area)
    minx = np.minimum(np.minimum(ax, bx), cx)
    maxx = np.maximum(np.maximum(ax, bx), cx)
    miny = np.minimum(np.minimum(ay, by), cy)
    maxy = np.maximum(np.maximum(ay, by), cy)
    j0 = np.maximum(-((128 - minx) // 256), 0)
    j1 = np.minimum((maxx - 128) // 256, W - 1)
    i0 = np.maximum(-((128 - miny) // 256), 0)
    i1 = np.minimum((maxy - 128) // 256, H - 1)
    nx = j1 - j0 + 1
    ny = i1 - i0 + 1
    cnt = np.where((nx > 0) & (ny > 0) & (area > 0), nx * ny, 0)
    live = np.nonzero(cnt)[0]
    if len(live) == 0:
        return
    # рёбра: w = A·px + B·py + C; ребро s→e, ничьи берёт «верх-лево»
    def edge(sx, sy, ex, ey):
        dx, dy = ex - sx, ey - sy
        return -dy, dx, dy * sx - dx * sy, (dy < 0) | ((dy == 0) & (dx > 0))
    E = [edge(bx, by, cx, cy), edge(cx, cy, ax, ay), edge(ax, ay, bx, by)]
    Pf = P.astype(np.float64)
    flat = dst.reshape(-1, 4) if dst is not None else None
    cflat = coverage.reshape(-1) if coverage is not None else None
    cum = np.cumsum(cnt[live])
    starts = np.searchsorted(cum, np.arange(0, cum[-1], CHUNK), side='right')
    bounds = list(starts) + [len(live)]
    for s, e in zip(bounds[:-1], bounds[1:]):
        if e <= s:
            continue
        ts = live[s:e]
        c = cnt[ts]
        tot = int(c.sum())
        rep = np.repeat(np.arange(len(ts)), c)
        off = np.arange(tot) - np.repeat(np.cumsum(c) - c, c)
        t = ts[rep]
        nxt = nx[t]
        jj = j0[t] + off % nxt
        ii = i0[t] + off // nxt
        px = jj * 256 + 128
        py = ii * 256 + 128
        inside = np.ones(tot, bool)
        for A, B, C, bias in E:
            w = A[t] * px + B[t] * py + C[t]
            inside &= (w > 0) | ((w == 0) & bias[t])
        t = t[inside]
        if len(t) == 0:
            continue
        jj, ii = jj[inside], ii[inside]
        pid = ii * W + jj
        if coverage is not None:
            cflat[pid] = t                         # последний сверху
            continue
        # барицентрики — по точным (не округлённым) вершинам
        qx, qy = jj + 0.5, ii + 0.5
        a_, b_, c_ = ia[t], ib[t], ic[t]
        Ax, Ay = Pf[a_, 0], Pf[a_, 1]
        Bx, By = Pf[b_, 0], Pf[b_, 1]
        Cx, Cy = Pf[c_, 0], Pf[c_, 1]
        ar = (Bx - Ax) * (Cy - Ay) - (By - Ay) * (Cx - Ax)
        l1 = ((Ax - Cx) * (qy - Cy) - (Ay - Cy) * (qx - Cx)) / ar
        l2 = ((Bx - Ax) * (qy - Ay) - (By - Ay) * (qx - Ax)) / ar
        U = UV[a_, 0] + l1 * (UV[b_, 0] - UV[a_, 0]) + l2 * (UV[c_, 0] - UV[a_, 0])
        V = UV[a_, 1] + l1 * (UV[b_, 1] - UV[a_, 1]) + l2 * (UV[c_, 1] - UV[a_, 1])
        src = _sample(tex, U, V, filt)
        if alpha != 1.0:
            src *= np.float32(alpha)
        if clip is not None:
            src *= clip.reshape(-1)[pid][:, None]
        # перекрытия внутри сетки — по порядку треугольников
        order = np.argsort(pid, kind='stable')
        ps = pid[order]
        first = np.r_[True, ps[1:] != ps[:-1]]
        grp = np.cumsum(first) - 1
        rank = np.empty_like(order)
        rank[order] = np.arange(len(ps)) - np.flatnonzero(first)[grp]
        for r in range(int(rank.max()) + 1):
            sel = rank == r if r else (rank == 0)
            p = pid[sel]
            flat[p] = _blend(src[sel], flat[p], mode)


def _coverage(polys, H, W, ss=4, fill=True, width=1.0, cap='round', join='round', even_odd=False,
              feather=0.0):
    """Покрытие ломаных (заливка или обводка) 0…1 на кадре H×W."""
    if not polys:
        return None
    pts = np.concatenate([p for p, _ in polys])
    pad = (width if not fill else 1.0) + 3 * feather + 2
    x0 = int(max(math.floor(pts[:, 0].min() - pad), 0))
    y0 = int(max(math.floor(pts[:, 1].min() - pad), 0))
    x1 = int(min(math.ceil(pts[:, 0].max() + pad), W))
    y1 = int(min(math.ceil(pts[:, 1].max() + pad), H))
    if x1 <= x0 or y1 <= y0:
        return None
    im = Image.new('L', ((x1 - x0) * ss, (y1 - y0) * ss), 0)
    d = ImageDraw.Draw(im)
    for p, closed in polys:
        q = [((x - x0) * ss, (y - y0) * ss) for x, y in p]
        if fill:
            if len(q) >= 3:
                if even_odd:
                    m = Image.new('L', im.size, 0)
                    ImageDraw.Draw(m).polygon(q, fill=255)
                    im = Image.fromarray(np.bitwise_xor(np.asarray(im), np.asarray(m)))
                    d = ImageDraw.Draw(im)
                else:
                    d.polygon(q, fill=255)
        else:
            wpx = max(int(round(width * ss)), 1)
            line = q + ([q[0]] if closed and len(q) > 2 else [])
            if len(line) >= 2:
                d.line(line, fill=255, width=wpx, joint='curve' if join == 'round' else None)
            if cap == 'round' and not closed:
                r = wpx / 2
                for x, y in (q[0], q[-1]):
                    d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    a = np.asarray(im, np.float32).reshape(y1 - y0, ss, x1 - x0, ss).mean((1, 3)) / 255.0
    if feather > 0:
        from scipy import ndimage
        a = ndimage.gaussian_filter(a, feather)
    out = np.zeros((H, W), np.float32)
    out[y0:y1, x0:x1] = a
    return out


def _color(c):
    v = int(c, 16)
    return ((v >> 16) & 255) / 255.0, ((v >> 8) & 255) / 255.0, (v & 255) / 255.0, ((v >> 24) & 255) / 255.0


# --- главный вызов -------------------------------------------------------------------
def _norm_anims(animation, time, frame, rig):
    if animation is None:
        return []
    if isinstance(animation, str):
        a = rig.anims[animation]
        t = frame / a.fps if frame is not None else (time or 0.0)
        return [(animation, t, 1.0)]
    out = []
    for spec in animation:
        if isinstance(spec, str):
            out.append((spec, 0.0, 1.0))
        else:
            out.append(tuple(spec) + (1.0,) * (3 - len(spec)))
    return out


def state(rig, animation=None, time=None, frame=None, pose=None):
    rig = load(rig)
    return State(rig, _norm_anims(animation, time, frame, rig), pose)


def render(rig, pose=None, animation=None, time=None, frame=None, hide=(), only=None, view='canvas',
           size=1024, ss=1, bg=None, premultiplied=False, filt='premul', vectors=True, st=None,
           layers_out=None):
    """Кадр рига: RGBA float32 H×W×4 (0…1).

    pose — {имя кости/узла: {'rot'|'drot'|'x'|'y'|'dx'|'dy'|'scaleX'|'scaleY'|'scale'|
    'length'|'opacity'|'vertices': …}} поверх клипов; animation — имя клипа (с time
    в секундах или frame) или список (имя, время[, сила]) по порядку, как в
    приложении; hide / only — имена слоёв (картинок и фигур) или их предков;
    view — 'canvas' | 'artboard' | View; ss — суперсэмплинг; bg — цвет фона;
    filt — 'premul' (фильтрация умноженного цвета) или 'straight';
    vectors — рисовать векторные фигуры; st — готовое State вместо pose/animation;
    layers_out — словарь: сюда кладётся список нарисованных слоёв."""
    rig = load(rig)
    if st is None:
        st = State(rig, _norm_anims(animation, time, frame, rig), pose)
    v = make_view(rig, view, size)
    vs = v.scaled(ss) if ss != 1 else v
    H, Wd = vs.h, vs.w
    dst = np.zeros((H, Wd, 4), np.float32)
    hide_ids = set()
    for n in hide or ():
        hide_ids.update(rig.by_name.get(n, [n] if n in rig.comps else []))
    only_ids = None
    if only is not None:
        only_ids = set()
        for n in only:
            only_ids.update(rig.by_name.get(n, [n] if n in rig.comps else []))
    clip_cache = {}
    drawn = []
    for cid in rig.draw_order:
        c = rig.comps[cid]
        anc = _ancestors(rig, cid)
        if hide_ids and (cid in hide_ids or hide_ids & anc):
            continue
        if only_ids is not None and not (cid in only_ids or only_ids & anc):
            continue
        o = st.opacity(cid)
        if o <= 0:
            continue
        mode = BLEND.get(c.raw.get('blendModeValue', 'srcOver'), None)
        if mode is None:
            print(f'render: {c.name}: режим {c.raw.get("blendModeValue")} рисуется как srcOver', file=sys.stderr)
            mode = 'srcOver'
        clip = _clip_for(rig, st, cid, anc, vs, clip_cache)
        if c.tag == 'Image':
            P, UV, tri = st.image_geometry(cid)
            raster_triangles(dst, mapply(vs.m, P), UV, tri, rig.texture(cid), o, mode, clip, filt)
            drawn.append(c.name)
        elif c.tag == 'Shape' and vectors:
            if _draw_shape(rig, st, cid, dst, vs, o, mode, clip):
                drawn.append(c.name)
    if layers_out is not None:
        layers_out['drawn'] = drawn
    if ss != 1:
        dst = dst.reshape(v.h, ss, v.w, ss, 4).mean((1, 3))
    if bg is not None:
        col = np.array(_bg(bg), np.float32)
        dst = dst + np.concatenate([col, [1.0]]).astype(np.float32) * (1 - dst[..., 3:4])
    if premultiplied:
        return dst
    return unpremultiply(dst)


def _bg(bg):
    if isinstance(bg, str):
        s = bg.lstrip('#')
        return tuple(int(s[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    bg = tuple(bg)
    return tuple(x / 255.0 for x in bg) if max(bg) > 1 else bg


def unpremultiply(pm):
    a = pm[..., 3:4]
    rgb = np.where(a > 1e-8, pm[..., :3] / np.maximum(a, 1e-8), 0.0)
    return np.concatenate([np.clip(rgb, 0, 1), a], -1).astype(np.float32)


def _ancestors(rig, cid):
    out = set()
    p = rig.comps[cid].parent
    while p is not None:
        out.add(p)
        p = rig.comps[p].parent
    return out


def _clip_for(rig, st, cid, anc, vs, cache):
    mask = None
    for holder in [cid] + [a for a in anc]:
        for clip_id in rig.clips.get(holder, ()):
            cc = rig.comps[clip_id]
            if cc.raw.get('isVisible', 'true') == 'false':
                continue
            if clip_id not in cache:
                src = cc.raw.get('sourceId')
                polys = [(mapply(vs.m, p), cl) for p, cl in st.path_polys(src)] if src in rig.comps else []
                cov = _coverage(polys, vs.h, vs.w, even_odd=cc.raw.get('fillRule') in ('evenOdd', '1'))
                cache[clip_id] = cov if cov is not None else np.zeros((vs.h, vs.w), np.float32)
            mask = cache[clip_id] if mask is None else mask * cache[clip_id]
    return mask


def _draw_shape(rig, st, cid, dst, vs, o, mode, clip):
    polys_w = st.path_polys(cid)
    if not polys_w:
        return False
    k = math.sqrt(abs(vs.m[0] * vs.m[3] - vs.m[1] * vs.m[2]))
    polys = [(mapply(vs.m, p), cl) for p, cl in polys_w]
    skinned = any(rig.paths[ch].skin is not None for ch in rig.comps[cid].children if ch in rig.paths)
    sw = st.W(cid)
    wk = 1.0 if skinned else math.sqrt(abs(sw[0] * sw[3] - sw[1] * sw[2]))
    drew = False
    H, W = vs.h, vs.w
    flat = dst.reshape(-1, 4)
    for ch in rig.comps[cid].children:
        paint = rig.comps[ch]
        if paint.tag not in ('Fill', 'Stroke') or paint.raw.get('isVisible', 'true') == 'false':
            continue
        col = None
        feather = 0.0
        for g in paint.children:
            gc = rig.comps[g]
            if gc.tag == 'SolidColor':
                col = _color(gc.raw.get('colorValue', 'FF747474'))
            elif gc.tag == 'Feather':
                feather = st.get(g, 'strength') if 'strength' in gc.a else 12.0
        if col is None:
            continue
        if paint.tag == 'Fill':
            cov = _coverage(polys, H, W, fill=True, even_odd=paint.raw.get('fillRule') in ('evenOdd', '1'),
                            feather=feather * k / 2)
        else:
            th = (st.get(ch, 'thickness') if 'thickness' in paint.a else 1.0) * wk * k
            cov = _coverage(polys, H, W, fill=False, width=th, cap=paint.raw.get('cap', 'butt'),
                            join=paint.raw.get('join', 'miter'), feather=feather * k / 2)
        if cov is None:
            continue
        a = cov * (col[3] * o)
        if clip is not None:
            a = a * clip
        idx = np.flatnonzero(a > 0)
        if len(idx) == 0:
            continue
        av = a.reshape(-1)[idx][:, None]
        src = np.concatenate([np.array(col[:3], np.float32)[None] * av, av], 1).astype(np.float32)
        flat[idx] = _blend(src, flat[idx], mode)
        drew = True
    return drew


# --- помощники для проверок ---------------------------------------------------------------
def silhouette(rig, layers, **kw):
    """Альфа (H×W) только слоёв `layers` (имена картинок или их предков)."""
    return render(rig, only=layers, premultiplied=True, **kw)[..., 3]


def coverage(rig, layer, st=None, view='canvas', size=1024, **kw):
    """Какой треугольник сетки слоя покрывает пиксель (H×W int32, −1 — пусто)."""
    rig = load(rig)
    st = st or state(rig, **kw)
    v = make_view(rig, view, size)
    cid = rig.find(layer)
    P, UV, tri = st.image_geometry(cid)
    cov = -np.ones((v.h, v.w), np.int32)
    raster_triangles(None, mapply(v.m, P), UV, tri, None, coverage=cov)
    return cov


def disk(r):
    r = int(math.ceil(r))
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    return (xx * xx + yy * yy <= r * r + 1e-9).astype(np.uint8)


def closing(mask, r):
    """Морфологическое закрытие (расширение, затем сужение) кругом радиуса r px.
    Края кадра не считаются пустотой: поле r вокруг."""
    import cv2
    m = (np.asarray(mask) > 0).astype(np.uint8)
    p = int(math.ceil(r)) + 1
    m = cv2.copyMakeBorder(m, p, p, p, p, cv2.BORDER_CONSTANT, value=0)
    k = disk(r)
    out = cv2.erode(cv2.dilate(m, k), k)
    return out[p:-p, p:-p].astype(bool)


def holes(alpha, r, thr=0.5, region=None):
    """Щели: пиксели внутри закрытия силуэта (α ≥ thr) с α < thr.
    region — булева маска, где искать (круг у оси, полоса воротника)."""
    solid = np.asarray(alpha) >= thr
    h = closing(solid, r) & ~solid
    if region is not None:
        h &= region
    return h


def vertices(rig, layer, st=None, **kw):
    """Вершины слоя в единицах артборда (после клипов, позы и скина)."""
    rig = load(rig)
    st = st or state(rig, **kw)
    cid = rig.find(layer)
    if cid in rig.meshes:
        return st.image_geometry(cid)[0]
    return np.concatenate([p for p, _ in st.path_polys(cid)])


def bone_world(rig, name, st=None, **kw):
    """Мировая матрица кости или узла (Mat2D) и его начало/конец."""
    rig = load(rig)
    st = st or state(rig, **kw)
    cid = rig.find(name)
    w = st.W(cid)
    ln = st.get(cid, 'length')
    return w, (w[4], w[5]), (w[0] * ln + w[4], w[1] * ln + w[5])


def stretch(rig, layer, st=None, rest=None, **kw):
    """Главные растяжения треугольников слоя: (s_max, s_min, центры в покое, A).
    Покой — поза привязки (или State `rest`); растяжение — сингулярные числа
    F = [f1 f2]·[e1 e2]⁻¹ по рёбрам треугольника, в единицах артборда.
    Ключи вершин (формы) входят: вершины берутся после них."""
    rig = load(rig)
    st = st or state(rig, **kw)
    rest = rest or State(rig)
    cid = rig.find(layer)
    P1 = st.image_geometry(cid)[0]
    P0, _, tri = rest.image_geometry(cid)
    e1, e2 = P0[tri[:, 1]] - P0[tri[:, 0]], P0[tri[:, 2]] - P0[tri[:, 0]]
    f1, f2 = P1[tri[:, 1]] - P1[tri[:, 0]], P1[tri[:, 2]] - P1[tri[:, 0]]
    E = np.stack([e1, e2], -1)         # колонки — рёбра
    Fm = np.stack([f1, f2], -1)
    det = E[:, 0, 0] * E[:, 1, 1] - E[:, 0, 1] * E[:, 1, 0]
    ok = np.abs(det) > 1e-12
    Ei = np.zeros_like(E)
    Ei[ok, 0, 0], Ei[ok, 1, 1] = E[ok, 1, 1] / det[ok], E[ok, 0, 0] / det[ok]
    Ei[ok, 0, 1], Ei[ok, 1, 0] = -E[ok, 0, 1] / det[ok], -E[ok, 1, 0] / det[ok]
    A = Fm @ Ei
    s = np.linalg.svd(A, compute_uv=False)
    s[~ok] = np.nan
    cen = P0[tri].mean(1)
    return s[:, 0], s[:, 1], cen, A


SIDE_BONES = {'l': ('e_arm_l1', 'b_arm_l1', 'e_clav_l', 1.0), 'r': ('e_arm_r1', 'b_arm_r1', 'e_clav_r', -1.0)}
RHYTHM = (0.12, math.radians(30), 0.12)    # Р4: Δключицы = 0,12·(θ − 30°)₊, предел 0,12 рад


def theta(rig, side, st=None, **kw):
    """θ стороны (п. 1.1), градусы: (поворот b_arm − покой) + (e_arm − покой),
    у правой руки — со знаком минус. Покой — значения в файле."""
    rig = load(rig)
    st = st or state(rig, **kw)
    e, b, _, sgn = SIDE_BONES[side]
    t = 0.0
    for n in (e, b):
        cid = rig.find(n)
        t += st.get(cid, 'rotation') - rig.comps[cid].a.get('rotation', 0.0)
    return math.degrees(sgn * t)


def arm_pose(side, theta_deg, rhythm=True, pose=None):
    """Поза подъёма руки на θ° от покоя (п. 1.1) — поворот e_arm_*1 поверх
    клипов; с плечевым ритмом Р4 на e_clav_* (подъём плеча)."""
    e, _, clav, sgn = SIDE_BONES[side]
    pose = {k: dict(v) for k, v in (pose or {}).items()}
    th = math.radians(theta_deg)
    pose.setdefault(e, {})['drot'] = pose.get(e, {}).get('drot', 0.0) + sgn * th
    if rhythm:
        k, start, cap = RHYTHM
        d = min(k * max(th - start, 0.0), cap)
        if d:
            pose.setdefault(clav, {})['drot'] = pose.get(clav, {}).get('drot', 0.0) + sgn * d
    return pose


def sweep(rig, side, thetas, rhythm=True, pose=None, **kw):
    """Развёртка: для каждого θ (градусы) — (θ, кадр). side: 'l', 'r' или 'lr'
    (обе руки на один угол). Остальные параметры — как у render()."""
    rig = load(rig)
    for th in thetas:
        p = pose
        for s in side:
            p = arm_pose(s, th, rhythm, p)
        yield th, render(rig, pose=p, **kw)


def compare(a, b, mask=None):
    """Разница двух кадров RGBA: средняя и наибольшая по каналам (×255),
    доля пикселей с разницей > 1/255."""
    d = np.abs(np.asarray(a, np.float32) - np.asarray(b, np.float32)) * 255
    if mask is not None:
        d = d[np.asarray(mask, bool)]
    d = d.reshape(-1, d.shape[-1])
    m = d.max(1)
    return dict(mean=float(d.mean()) if d.size else 0.0, max=float(m.max()) if m.size else 0.0,
                over1=float((m > 1.0).mean()) if m.size else 0.0, n=int(len(m)))


def save_png(path, img, bg=None):
    a = np.asarray(img, np.float32)
    if bg is not None:
        col = np.array(_bg(bg), np.float32)
        a = np.concatenate([a[..., :3] * a[..., 3:4] + col * (1 - a[..., 3:4]), np.ones_like(a[..., 3:4])], -1)
    out = np.clip(np.round(a * 255), 0, 255).astype(np.uint8)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    Image.fromarray(out, 'RGBA').save(path)


# --- командная строка ------------------------------------------------------------------
def _parse_pose(s):
    pose = {}
    for item in filter(None, (s or '').split(',')):
        name, kv = item.split(':', 1)
        k, v = kv.split('=')
        pose.setdefault(name, {})[k] = float(v)
    return pose


def main(argv=None):
    import argparse
    ap = argparse.ArgumentParser(description='Питоновский рендер рига мишки (tool/paws/render.py)')
    ap.add_argument('project')
    ap.add_argument('out', nargs='?')
    ap.add_argument('--anim', action='append', default=[], help='имя клипа (можно несколько, по порядку)')
    ap.add_argument('--time', type=float, default=None, help='секунды')
    ap.add_argument('--frame', type=float, default=None)
    ap.add_argument('--pose', default='')
    ap.add_argument('--theta', default='', help='l:40 | r:30 | lr:100')
    ap.add_argument('--no-rhythm', action='store_true')
    ap.add_argument('--view', default='canvas')
    ap.add_argument('--size', type=int, default=1024)
    ap.add_argument('--window', default='', help='x0,y0,x1,y1[,scale] — рамка артборда')
    ap.add_argument('--ss', type=int, default=1)
    ap.add_argument('--hide', default='')
    ap.add_argument('--only', default='')
    ap.add_argument('--bg', default=None)
    ap.add_argument('--list', action='store_true', help='слои в порядке отрисовки (сверху вниз) и клипы')
    a = ap.parse_args(argv)
    rig = load(a.project)
    if a.list:
        st = State(rig)
        for cid in reversed(rig.draw_order):
            c = rig.comps[cid]
            print(f'{c.tag:6s} {c.name:28s} opacity={st.opacity(cid):.3g}')
        print('клипы:', ' '.join(sorted(rig.anims)))
        return
    t = a.time
    anims = None
    if a.anim:
        anims = [(n, (a.frame / rig.anims[n].fps) if a.frame is not None else (t or 0.0)) for n in a.anim]
    pose = _parse_pose(a.pose)
    if a.theta:
        side, th = a.theta.split(':')
        for s in side:
            pose = arm_pose(s, float(th), not a.no_rhythm, pose)
    view = a.view
    if a.window:
        w = [float(x) for x in a.window.split(',')]
        view = View.window(*w)
    img = render(rig, pose=pose, animation=anims, view=view, size=a.size, ss=a.ss,
                 hide=[x for x in a.hide.split(',') if x], only=[x for x in a.only.split(',') if x] or None,
                 bg=a.bg)
    save_png(a.out, img)
    print(a.out, img.shape[1], '×', img.shape[0])


if __name__ == '__main__':
    main()
