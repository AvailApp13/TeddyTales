"""Облегчение файла мишки без изменения картинки (ТЗ аниматора 4.11).

    python3 tool/rive/slim.py <вход.riv> <выход.riv>      # облегчить и проверить
    python3 tool/rive/slim.py --verify <прежний.riv> <новый.riv>

Сборка (`build_bear.main`) зовёт [slim_file] сама: Rive CLI пишет
`bear.riv`, отсюда в приложение уходит облегчённый файл. `RIV_SLIM=0` —
файл CLI как есть (байт в байт прежние md5 до 05.12, `docs/rive-bear.md`).

Что делается (замер на стенде — `docs/rive-bear.md`, «Облегчение файла»):

1. **Картинки на сетках обрезаются по нарисованному.** 27 картинок мальчика
   и 23 девочки лежали во весь холст 1333 × 2000, хотя рисунок занимает
   малую часть: в памяти телефона это ≈285 и ≈244 МБ текстур. Рамка —
   рамка непрозрачных пикселей плюс поле `PAD` прозрачных текселей, углы —
   по сетке `ALIGN`; режется только ось, длина которой делится на `ALIGN`
   (у 1333 × 2000 — только по высоте): тогда уровни mip-карт (рантайм
   рисует с `GL_LINEAR_MIPMAP_NEAREST`) у прежней и новой текстуры — те же
   тексели, а билинейная выборка у края рисунка берёт те же прозрачные
   соседи. Каждый тексель внутри рамки — тот же, что был (PNG без потерь),
   снаружи рамки в исходнике только альфа 0. У сеток пересчитываются UV
   (u' = (u·W − x0) / w): на экран тот же тексель ложится в ту же точку,
   с точностью округления float32 (≈1e-4 текселя). Картинки без сетки
   (лапы, стопы, подкладка капюшона) по умолчанию не режутся (`CROP_MODES`).
2. **Одинаковые картинки — одной.** У девочки половина картинок — точные
   копии; ссылки переводятся на первую.
3. **Одинаковые кривые — одной.** 90–94 тыс. кривых `CubicEaseInterpolator`,
   различных — 5. Кривые лежат последним блоком компонентов артборда,
   поэтому номера остальных компонентов не сдвигаются; ключи ссылаются на
   первую кривую с теми же параметрами.
4. **Ключи внутри ровного участка.** Ключ, у которого соседи с тем же
   значением (побитно), ничего не добавляет: рантайм между двумя равными
   ключами считает `a + (b − a)·f = a` при любой кривой. От серии равных
   ключей остаются крайние (на краю дорожки — один). Значение −0.0 и NaN
   не трогаются (у −0.0 середина отрезка даёт +0.0).

WebP без потерь здесь не годится, хотя меньше PNG на 37–40 %: на iOS картинки
раскрывает ImageIO, а он понимает WebP только с iOS 14; в этой ветке
приложение ставится с iOS 13 (в основной с 8ff993e — с iOS 15, но и там
декодер WebP на iOS другой, и совпадение до текселя сначала проверить на
устройстве). Сжатие с потерями, упрощение сеток и правка клипов меняют
картинку — только с согласия заказчика.

Кривые и ключи на стенде дают ноль отличий, обрезка картинок на сетках —
отдельные пиксели на уровне сглаживания (числа — в памятке).

[verify] сверяет прежний и новый файл и падает на любом отличии сверх
перечисленного: все объекты, кроме разрешённых правок, — те же; каждая
дорожка каждой анимации даёт побитно те же значения в каждый момент
(сначала доказательство по ключам, потом расчёт на частой сетке времени);
тексели внутри рамки — те же, снаружи — прозрачные; UV и опоры дают тот
же тексель с точностью 1e-3 текселя.
"""
from __future__ import annotations

import hashlib
import io
import math
import os
import struct
import sys
from collections import defaultdict

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from riv_paint import find_runtime, load_registry  # noqa: E402
from riv_rig import Rig  # noqa: E402

ALIGN = 16      # углы рамки — по сетке 16 текселей (уровни mip 0–4 совпадают)
PAD = 16        # поле прозрачных текселей вокруг рисунка (край mip 4 — прозрачный)
# режется только ось, длина которой делится на ALIGN (`crop_box`)

# Какие картинки обрезать (замер 05.12 на стенде — настоящее веб-приложение,
# прежний и новый файл, один кадр в одно время, плотность 2):
# - none — ничего: ноль отличий;
# - mesh — только картинки на сетках (по умолчанию): у UV меняется
#   округление float32, и на краю выбора уровня mip отдельные пиксели
#   (в среднем 0,02 % экрана, больше 8/255 — до 6 точек в кадре) меняются
#   до 21/255 — на уровне сглаживания;
# - all — и картинки без сетки (лапы, стопы, подкладка капюшона), ⚠ ждёт
#   согласования: такая картинка рисуется прямоугольником `drawImage`, и
#   на стенде лапы и стопы меняются целиком на 1–9/255 (≈0,7 % экрана).
CROP_MODES = ('mesh', 'all', 'none')

# ключи свойств (из реестра rive_native 0.1.11, проверяются в [_keys])
NAME, PARENT = 4, 5
ANIM_NAME = 55
ASSET_ID_OF_IMAGE = 206
ASSET_W, ASSET_H = 208, 207
CONTENTS_BYTES = 212
ORIGIN_X, ORIGIN_Y = 380, 381
U, V = 215, 216
OBJECT_ID, PROPERTY_KEY = 51, 53
FRAME, VALUE, INTERP_TYPE, INTERP_ID = 67, 70, 68, 69
INTERP_REFS = (69, 350, 591, 714, 758)   # все *interpolatorId формата

INTERPOLATOR_TYPES = ('CubicEaseInterpolator', 'CubicValueInterpolator', 'ElasticInterpolator')
VERTEX_TYPES = ('MeshVertex', 'ContourMeshVertex')
ORIGIN_DEFAULT = 0.5

_REG = None


def registry():
    global _REG
    if _REG is None:
        fields, types = load_registry(find_runtime(None))
        _keys(fields)
        _REG = fields, types
    return _REG


def _keys(fields):
    """Номера свойств выше — из той же версии рантайма, что в приложении."""
    pk = load_registry.property_keys
    want = {
        'ImageBase::assetIdPropertyKey': ASSET_ID_OF_IMAGE,
        'DrawableAssetBase::widthPropertyKey': ASSET_W,
        'DrawableAssetBase::heightPropertyKey': ASSET_H,
        'FileAssetContentsBase::bytesPropertyKey': CONTENTS_BYTES,
        'ImageBase::originXPropertyKey': ORIGIN_X,
        'ImageBase::originYPropertyKey': ORIGIN_Y,
        'MeshVertexBase::uPropertyKey': U,
        'MeshVertexBase::vPropertyKey': V,
        'ComponentBase::namePropertyKey': NAME,
        'ComponentBase::parentIdPropertyKey': PARENT,
        'AnimationBase::namePropertyKey': ANIM_NAME,
        'KeyedObjectBase::objectIdPropertyKey': OBJECT_ID,
        'KeyedPropertyBase::propertyKeyPropertyKey': PROPERTY_KEY,
        'KeyFrameBase::framePropertyKey': FRAME,
        'KeyFrameDoubleBase::valuePropertyKey': VALUE,
        'InterpolatingKeyFrameBase::interpolationTypePropertyKey': INTERP_TYPE,
        'InterpolatingKeyFrameBase::interpolatorIdPropertyKey': INTERP_ID,
    }
    for name, key in want.items():
        assert pk.get(name) == key, f'в этой версии Rive {name} = {pk.get(name)}, ждали {key}'
    refs = sorted(v for k, v in pk.items() if k.endswith('::interpolatorIdPropertyKey'))
    assert tuple(refs) == tuple(sorted(INTERP_REFS)), f'ссылки на кривые: {refs}'


def get(props, key, default=None):
    for k, _, v in props:
        if k == key:
            return v
    return default


def put(props, key, field, value):
    for i, (k, f, _) in enumerate(props):
        if k == key:
            props[i] = (k, f, value)
            return
    props.append((key, field, value))


def f32(x):
    return struct.unpack('<f', struct.pack('<f', x))[0]


def bits(x):
    return struct.unpack('<I', struct.pack('<f', x))[0]


# --- разбор ------------------------------------------------------------------------------------
class Layout:
    """Где что лежит в потоке объектов одного артборда."""

    def __init__(self, rig, types):
        objs = rig.objects
        self.types = types
        name = [types.get(t) for t, _ in objs]
        self.name = name
        arts = [i for i, n in enumerate(name) if n == 'Artboard']
        assert len(arts) == 1, 'ждём один артборд'
        self.A = A = arts[0]
        self.assets = [i for i, n in enumerate(name[:A]) if n and n.endswith('Asset') and n != 'Asset']
        for i in self.assets:
            assert name[i] == 'ImageAsset', f'файл-ассет не картинка: {name[i]}'
            assert name[i + 1] == 'FileAssetContents', 'у картинки нет содержимого следом'
        # компоненты артборда — до первой анимации
        self.L = next(i for i in range(A, len(objs)) if name[i] == 'LinearAnimation')
        interp = [i for i in range(A, self.L) if name[i] in INTERPOLATOR_TYPES]
        self.interp = interp
        # блок кривых — в самом конце компонентов: удаление не сдвигает остальных
        assert not interp or interp == list(range(interp[0], self.L)), 'кривые не единым блоком в конце'
        assert all(name[i] not in INTERPOLATOR_TYPES for i in range(self.L, len(objs))), 'кривые после анимаций'
        assert not any(n and n.startswith('DataBind') for n in name), 'привязки данных: ключи не трогаем'

    def local(self, i):
        return i - self.A


def decode_png(b):
    from PIL import Image
    assert b[:8] == b'\x89PNG\r\n\x1a\n', 'не PNG'
    chunks, q = [], 8
    while q < len(b):
        ln = struct.unpack('>I', b[q:q + 4])[0]
        chunks.append(b[q + 4:q + 8])
        q += 12 + ln
    im = Image.open(io.BytesIO(b))
    im.load()
    return im, chunks


def encode_png(im):
    out = io.BytesIO()
    im.save(out, 'PNG', optimize=True)
    return out.getvalue()


def crop_box(alpha_bbox, w, h):
    """Рамка обрезки (x0, y0, x1, y1). Ось режется, только если её длина
    делится на `ALIGN`: тогда у исходной текстуры уровни mip 1–4 по этой оси
    — точные половины, как и у обрезанной, и тексели уровней совпадают.
    Нечётная длина (1333) у драйверов уменьшается не ровно вдвое
    (ANGLE/SwiftShader берут уровень линейной выборкой с шагом 1333/666), и
    любая обрезка по такой оси меняла бы мелкий мишка на уровне 1 — по ней
    картинка остаётся во всю ширину."""
    def axis(lo, hi, size):
        if size % ALIGN or lo is None:
            return 0, size
        return max(0, (lo - PAD) // ALIGN * ALIGN), min(size, -(-(hi + PAD) // ALIGN) * ALIGN)
    if alpha_bbox is None:              # пустая картинка — один угол сетки
        alpha_bbox = (None, None, None, None)
    x0, x1 = axis(alpha_bbox[0], alpha_bbox[2], w)
    y0, y1 = axis(alpha_bbox[1], alpha_bbox[3], h)
    return x0, y0, x1, y1


# --- облегчение ---------------------------------------------------------------------------------
def slim_bytes(data, log=print, steps=('images', 'interp', 'keys'), crop=None):
    """steps — что делать (для разбора по шагам): images (обрезка и
    одинаковые картинки), interp (одинаковые кривые), keys (ровные ключи).
    crop — какие картинки обрезать (`CROP_MODES`, по умолчанию `RIV_SLIM_CROP`
    или `mesh`)."""
    crop = crop or os.environ.get('RIV_SLIM_CROP', 'mesh')
    assert crop in CROP_MODES, f'RIV_SLIM_CROP: {crop}, можно {CROP_MODES}'
    crop_plain = crop == 'all'
    fields, types = registry()
    rig = Rig(data, fields)
    assert rig.dumps() == data, 'разбор не возвращает файл байт в байт'
    lay = Layout(rig, types)
    objs = rig.objects
    stats = defaultdict(int)

    # картинки без сетки (рисуются прямоугольником `drawImage`)
    meshed = {get(objs[i][1], PARENT) for i in range(lay.A, lay.L) if lay.name[i] == 'Mesh'}
    plain_assets = {get(objs[i][1], ASSET_ID_OF_IMAGE, 0) for i in range(lay.A, lay.L)
                    if lay.name[i] == 'Image' and lay.local(i) not in meshed}

    # 1–2. картинки: разбор, одинаковые, рамки
    infos = []
    keep_asset, asset_map = [], {}
    by_pixels = {}
    for n, ai in enumerate(lay.assets):
        b = get(objs[ai + 1][1], CONTENTS_BYTES)
        im, chunks = decode_png(b)
        ok = im.mode == 'RGBA' and set(chunks) <= {b'IHDR', b'IDAT', b'IEND'} and 'images' in steps
        key = (im.size, im.mode, hashlib.sha256(im.tobytes()).hexdigest())
        if key in by_pixels and 'images' in steps:
            asset_map[n] = asset_map[by_pixels[key]]
            stats['assets_dedup'] += 1
            continue
        by_pixels[key] = n
        asset_map[n] = len(keep_asset)
        keep_asset.append(n)
        W, H = im.size
        if ok and crop != 'none' and (crop_plain or n not in plain_assets):
            box = crop_box(im.getchannel('A').getbbox(), W, H)
        else:
            box = (0, 0, W, H)          # не RGBA или чужие блоки — как есть
        infos.append(dict(n=n, ai=ai, W=W, H=H, box=box, im=im, bytes=b, ok=ok))
    info_by_new = {asset_map[i['n']]: i for i in infos}

    for info in infos:
        W, H, (x0, y0, x1, y1) = info['W'], info['H'], info['box']
        stats['tex_old'] += W * H * 4
        stats['tex_new'] += (x1 - x0) * (y1 - y0) * 4
        if (x0, y0, x1, y1) == (0, 0, W, H):
            new = encode_png(info['im']) if info['ok'] else info['bytes']
            if 'images' not in steps:
                new = info['bytes']
            info['new_bytes'] = new if len(new) < len(info['bytes']) else info['bytes']
        else:
            info['new_bytes'] = encode_png(info['im'].crop((x0, y0, x1, y1)))
            stats['images_cropped'] += 1
        stats['png_old'] += len(info['bytes'])
        stats['png_new'] += len(info['new_bytes'])
        ap = objs[info['ai']][1]
        put(ap, ASSET_W, 'Double', float(x1 - x0))
        put(ap, ASSET_H, 'Double', float(y1 - y0))
        put(objs[info['ai'] + 1][1], CONTENTS_BYTES, 'Bytes', info['new_bytes'])
    for n, ai in enumerate(lay.assets):
        if n not in keep_asset:
            stats['png_old'] += len(get(objs[ai + 1][1], CONTENTS_BYTES))
            stats['tex_old'] += int(get(objs[ai][1], ASSET_W)) * int(get(objs[ai][1], ASSET_H)) * 4

    # картинки артборда: ссылка на ассет, UV сетки или опора
    keyed = set()
    cur = None
    for t, p in objs[lay.L:]:
        n = types.get(t)
        if n == 'KeyedObject':
            cur = get(p, OBJECT_ID)
        elif n == 'KeyedProperty':
            keyed.add((cur, get(p, PROPERTY_KEY)))
    mesh_of = {}
    for i in range(lay.A, lay.L):
        if lay.name[i] == 'Mesh':
            mesh_of[get(objs[i][1], PARENT)] = lay.local(i)
    verts = defaultdict(list)
    for i in range(lay.A, lay.L):
        if lay.name[i] in VERTEX_TYPES:
            verts[get(objs[i][1], PARENT)].append(i)
    for i in range(lay.A, lay.L):
        if lay.name[i] != 'Image':
            continue
        p = objs[i][1]
        old = get(p, ASSET_ID_OF_IMAGE, 0)
        new = asset_map[old]
        if new != old:
            put(p, ASSET_ID_OF_IMAGE, 'Uint', new)
        info = info_by_new[new]
        W, H, (x0, y0, x1, y1) = info['W'], info['H'], info['box']
        w, h = x1 - x0, y1 - y0
        if (w, h) == (W, H):
            continue
        li = lay.local(i)
        if li in mesh_of:
            mesh = mesh_of[li]
            assert verts[mesh], 'сетка без вершин'
            for vi in verts[mesh]:
                lv = lay.local(vi)
                assert (lv, U) not in keyed and (lv, V) not in keyed, 'UV в анимации'
                vp = objs[vi][1]
                u, v = get(vp, U, 0.0), get(vp, V, 0.0)
                put(vp, U, 'Double', f32((u * W - x0) / w))
                put(vp, V, 'Double', f32((v * H - y0) / h))
                stats['uv_remapped'] += 1
        else:
            assert (li, ORIGIN_X) not in keyed and (li, ORIGIN_Y) not in keyed, 'опора в анимации'
            ox, oy = get(p, ORIGIN_X, ORIGIN_DEFAULT), get(p, ORIGIN_Y, ORIGIN_DEFAULT)
            put(p, ORIGIN_X, 'Double', f32((ox * W - x0) / w))
            put(p, ORIGIN_Y, 'Double', f32((oy * H - y0) / h))
            stats['origins_moved'] += 1

    # 3. кривые: одна на каждый набор параметров. Оставшиеся встают в
    # начало блока по порядку первого появления: base + j
    firsts, kept_interp, remap = {}, [], {}
    base = lay.local(lay.interp[0]) if lay.interp else 0
    for i in lay.interp:
        sig = (objs[i][0], tuple((k, f, bits(v) if f == 'Double' else v) for k, f, v in sorted(objs[i][1])))
        if 'interp' not in steps:
            sig = i
        if sig not in firsts:
            firsts[sig] = base + len(kept_interp)
            kept_interp.append(i)
        remap[lay.local(i)] = firsts[sig]
    stats['interp_old'] = len(lay.interp)
    stats['interp_new'] = len(kept_interp)

    # 4. ключи внутри ровного участка
    drop = set()
    track = []

    def close_track():
        if len(track) < 2 or 'keys' not in steps:
            return
        if any(lay.name[k] != 'KeyFrameDouble' for k in track):
            return
        frames = [get(objs[k][1], FRAME, 0) for k in track]
        if not all(a < b for a, b in zip(frames, frames[1:])):
            # два ключа в одном кадре (скачок) или ключи не по порядку: рантайм
            # ищет по ним двоичным поиском как есть — такую дорожку не трогаем
            stats['tracks_unsorted_kept'] += 1
            return
        vb = [bits(get(objs[k][1], VALUE, 0.0)) for k in track]
        n = len(track)
        a = 0
        while a < n:
            b = a
            while b + 1 < n and vb[b + 1] == vb[a]:
                b += 1
            safe = vb[a] != 0x80000000 and (vb[a] & 0x7F800000) != 0x7F800000
            if b > a and safe:
                if a == 0 and b == n - 1:
                    keep = {a}
                elif a == 0:
                    keep = {b}
                elif b == n - 1:
                    keep = {a}
                else:
                    keep = {a, b}
                drop.update(track[j] for j in range(a, b + 1) if j not in keep)
            a = b + 1

    for i in range(lay.L, len(objs)):
        n = lay.name[i]
        if n and n.startswith('KeyFrame'):
            track.append(i)
        else:
            close_track()
            track = []
    close_track()
    stats['keys_old'] = sum(1 for n in lay.name if n and n.startswith('KeyFrame'))
    stats['keys_dropped'] = len(drop)

    # пересборка потока: без копий картинок, лишних кривых и ключей
    gone = set(drop)
    for n, ai in enumerate(lay.assets):
        if n not in keep_asset:
            gone.update((ai, ai + 1))
    kept_set = set(kept_interp)
    gone.update(i for i in lay.interp if i not in kept_set)
    out = []
    for i, (t, p) in enumerate(objs):
        if i in gone:
            continue
        for k in INTERP_REFS:
            v = get(p, k)
            if v is not None and v in remap:
                put(p, k, 'Uint', remap[v])
        out.append((t, p))
    rig.objects = out
    new = rig.dumps()
    stats['bytes_old'] = len(data)
    stats['bytes_new'] = len(new)
    log('облегчение: ' + ', '.join(f'{k} {v}' for k, v in sorted(stats.items())))
    return new, dict(stats)


# --- проверка -----------------------------------------------------------------------------------
def _cubic_transform(curve, f):
    """Кривая разгона по параметрам (x1, y1, x2, y2) для массива долей f:
    одинаковые параметры — одинаковый результат; на ровном участке
    множитель ноль, и кривая значения не меняет."""
    x1, y1, x2, y2 = curve

    def bez(t, a1, a2):
        return (((1 - 3 * a2 + 3 * a1) * t + (3 * a2 - 6 * a1)) * t + 3 * a1) * t
    f = f.astype(np.float64)
    lo, hi = np.zeros_like(f), np.ones_like(f)
    for _ in range(40):
        t = (lo + hi) / 2
        below = bez(t, x1, x2) < f
        lo = np.where(below, t, lo)
        hi = np.where(below, hi, t)
    return bez((lo + hi) / 2, y1, y2).astype(np.float32)


def _tracks(rig, types, lay):
    """{(анимация, объект, свойство): [(кадр, значение, тип, кривая)]}, fps."""
    objs = rig.objects
    by_local = {}
    for i in lay.interp:
        p = objs[i][1]
        by_local[lay.local(i)] = (get(p, 63, 0.42), get(p, 64, 0.0), get(p, 65, 0.58), get(p, 66, 1.0))
    tracks, fps, durs = {}, {}, {}
    anim = obj = prop = None
    for i in range(lay.L, len(objs)):
        t, p = objs[i]
        n = types.get(t)
        if n == 'LinearAnimation':
            anim = get(p, ANIM_NAME)
            fps[anim] = get(p, 56, 60)
            durs[anim] = get(p, 57, 60)
        elif n == 'KeyedObject':
            obj = get(p, OBJECT_ID)
        elif n == 'KeyedProperty':
            prop = get(p, PROPERTY_KEY)
            tracks[(anim, obj, prop)] = []
        elif n and n.startswith('KeyFrame'):
            it = get(p, INTERP_TYPE, 0)
            cid = get(p, INTERP_ID)
            curve = by_local.get(cid) if cid is not None else None
            tracks[(anim, obj, prop)].append((get(p, FRAME, 0), get(p, VALUE, 0.0), it, curve))
    return tracks, fps, durs


def _eval(keys, fps, s):
    """KeyedProperty::apply рантайма в float32 для массива моментов s
    (дорожка с кадрами по возрастанию)."""
    frames = np.array([k[0] for k in keys], np.float32)
    secs = frames / np.float32(fps)
    vals = np.array([k[1] for k in keys], np.float32)
    s = s.astype(np.float32)
    idx = np.searchsorted(secs, s, side='left')      # = closestFrameIndex
    out = np.empty_like(s)
    after = s > secs[-1]
    out[after] = vals[-1]
    first = (idx == 0) & ~after
    out[first] = vals[0]
    mid = ~after & ~first
    i = idx[mid]
    exact = secs[i] == s[mid]
    res = np.empty(i.shape, np.float32)
    res[exact] = vals[i[exact]]
    j = i[~exact]
    sj = s[mid][~exact]
    a, b = j - 1, j
    f = ((sj - secs[a]) / (secs[b] - secs[a])).astype(np.float32)
    seg = np.empty(j.shape, np.float32)
    for k in np.unique(a):
        m = a == k
        _, va, it, curve = keys[k]
        if it == 0:
            seg[m] = va
            continue
        fk = f[m]
        if curve is not None:
            fk = _cubic_transform(curve, fk)
        va32, vb32 = np.float32(va), np.float32(keys[k + 1][1])
        seg[m] = va32 + (vb32 - va32) * fk
    res[~exact] = seg
    out[mid] = res
    return out


def verify(old, new, log=print, step=1 / 240):
    fields, types = registry()
    ro, rn = Rig(old, fields), Rig(new, fields)
    lo, ln = Layout(ro, types), Layout(rn, types)
    oo, on = ro.objects, rn.objects
    stats = defaultdict(int)

    # компоненты (кроме блока кривых) — те же объекты; разрешены только
    # assetId/опора картинки и UV вершин
    comp_o = oo[lo.A:lo.interp[0] if lo.interp else lo.L]
    comp_n = on[ln.A:ln.interp[0] if ln.interp else ln.L]
    assert len(comp_o) == len(comp_n), 'число компонентов изменилось'
    for (to, po), (tn, pn) in zip(comp_o, comp_n):
        assert to == tn, 'тип компонента изменился'
        allowed = {'Image': {ASSET_ID_OF_IMAGE, ORIGIN_X, ORIGIN_Y}}.get(types.get(to), set())
        if types.get(to) in VERTEX_TYPES:
            allowed = {U, V}
        do = {k: v for k, f, v in po if k not in allowed}
        dn = {k: v for k, f, v in pn if k not in allowed}
        assert do == dn, f'компонент {types.get(to)} изменился сверх разрешённого'
    # до артборда: те же объекты, кроме убранных копий и содержимого картинок
    assert oo[0] == on[0] and ro.header == rn.header and ro.tail == rn.tail

    # картинки: каждая картинка артборда показывает те же тексели в тех же местах
    def assets(rig, lay):
        res = []
        for ai in lay.assets:
            im, _ = decode_png(get(rig.objects[ai + 1][1], CONTENTS_BYTES))
            res.append(im)
        return res
    ao, an = assets(ro, lo), assets(rn, ln)
    vo = defaultdict(list)
    vn = defaultdict(list)
    for lay, objs, vv in ((lo, oo, vo), (ln, on, vn)):
        for i in range(lay.A, lay.L):
            if lay.name[i] in VERTEX_TYPES:
                vv[get(objs[i][1], PARENT)].append(objs[i][1])
    mesh_o = {get(oo[i][1], PARENT): lo.local(i) for i in range(lo.A, lo.L) if lo.name[i] == 'Mesh'}
    checked = {}
    worst_uv = 0.0
    for k, ((to, po), (tn, pn)) in enumerate(zip(comp_o, comp_n)):
        if types.get(to) != 'Image':
            continue
        A_o, A_n = ao[get(po, ASSET_ID_OF_IMAGE, 0)], an[get(pn, ASSET_ID_OF_IMAGE, 0)]
        W, H = A_o.size
        w, h = A_n.size
        key = (id(A_o), id(A_n))
        if key not in checked:
            a = np.asarray(A_o.convert('RGBA'))
            b = np.asarray(A_n.convert('RGBA'))
            # рамку находим поиском: где новая картинка совпадает со старой
            box = _find_box(a, b)
            assert box is not None, 'тексели картинки изменились'
            x0, y0 = box
            outside = a[..., 3].copy()
            outside[y0:y0 + h, x0:x0 + w] = 0
            assert not outside.any(), 'вне рамки остались непрозрачные тексели'
            checked[key] = box
            stats['images_checked'] += 1
        x0, y0 = checked[key]
        li = k  # локальный номер компонента
        if li in mesh_o:
            for vpo, vpn in zip(vo[mesh_o[li]], vn[mesh_o[li]]):
                du = abs(get(vpo, U, 0.0) * W - (get(vpn, U, 0.0) * w + x0))
                dv = abs(get(vpo, V, 0.0) * H - (get(vpn, V, 0.0) * h + y0))
                worst_uv = max(worst_uv, du, dv)
        else:
            dx = abs(get(po, ORIGIN_X, ORIGIN_DEFAULT) * W - (get(pn, ORIGIN_X, ORIGIN_DEFAULT) * w + x0))
            dy = abs(get(po, ORIGIN_Y, ORIGIN_DEFAULT) * H - (get(pn, ORIGIN_Y, ORIGIN_DEFAULT) * h + y0))
            worst_uv = max(worst_uv, dx, dy)
    assert worst_uv < 1e-3, f'UV/опора сдвинулись на {worst_uv} текселя'
    stats['uv_worst_texel_e6'] = round(worst_uv * 1e6)

    # анимации и машина состояний: те же объекты вне ключей
    def non_keys(objs, lay):
        return [(t, p) for t, p in objs[lay.L:] if not (types.get(t) or '').startswith('KeyFrame')]
    assert non_keys(oo, lo) == non_keys(on, ln), 'анимации или машина состояний изменились'
    to_, fo, do_ = _tracks(ro, types, lo)
    tn_, fn, dn_ = _tracks(rn, types, ln)
    assert to_.keys() == tn_.keys() and fo == fn and do_ == dn_
    for key, ko in to_.items():
        kn = tn_[key]
        _prove(ko, kn)
        stats['tracks'] += 1
        if ko == kn:
            continue                    # дорожка не тронута
        fps = fo[key[0]]
        dur = do_[key[0]] / fps
        n_steps = int(math.ceil((dur + 0.5) / step))
        times = np.concatenate([np.arange(n_steps + 1) * step,
                                np.array([fr / fps for fr, *_ in ko])])
        times = np.concatenate([times, times - 1e-4, times + 1e-4]).astype(np.float32)
        a, b = _eval(ko, fps, times), _eval(kn, fps, times)
        bad = a.view(np.uint32) != b.view(np.uint32)
        if bad.any():
            k = int(np.argmax(bad))
            raise AssertionError(f'дорожка {key}: в {times[k]} с было {a[k]}, стало {b[k]}')
        stats['samples'] += len(times)
        stats['tracks_changed'] += 1
    log('проверка: ' + ', '.join(f'{k} {v}' for k, v in sorted(stats.items())))
    return dict(stats)


def _find_box(a, b):
    """Где в старой картинке лежит новая (поиск по сетке ALIGN)."""
    H, W = a.shape[:2]
    h, w = b.shape[:2]
    if (h, w) == (H, W):
        return (0, 0) if np.array_equal(a, b) else None
    ys, xs = np.nonzero(a[..., 3])
    cands = []
    for y0 in range(0, H - h + 1):
        if y0 % ALIGN and y0 != H - h:
            continue
        for x0 in range(0, W - w + 1):
            if x0 % ALIGN and x0 != W - w:
                continue
            cands.append((x0, y0))
    if len(ys):
        cands = [(x0, y0) for x0, y0 in cands
                 if x0 <= xs.min() and y0 <= ys.min() and xs.max() < x0 + w and ys.max() < y0 + h]
    for x0, y0 in cands:
        if np.array_equal(a[y0:y0 + h, x0:x0 + w], b):
            return x0, y0
    return None


def _prove(ko, kn):
    """Новые ключи — подмножество прежних; каждый убранный ключ лежит на
    ровном участке: между оставшимися соседями (или за краем) все прежние
    ключи побитно равны, не −0.0 и не NaN."""
    if ko == kn:
        return
    frames_o = [k[0] for k in ko]
    assert all(a < b for a, b in zip(frames_o, frames_o[1:])), 'тронута дорожка с ключами не по порядку'
    pos = {fr: i for i, fr in enumerate(frames_o)}
    idx = []
    for k in kn:
        i = pos.get(k[0])
        assert i is not None and ko[i][2:] == k[2:] and bits(ko[i][1]) == bits(k[1]), 'ключ изменился'
        idx.append(i)
    assert idx == sorted(idx) and idx, 'порядок ключей'

    def flat(lo_i, hi_i):
        vals = {bits(ko[j][1]) for j in range(lo_i, hi_i + 1)}
        assert len(vals) == 1, 'убран ключ не на ровном участке'
        v = vals.pop()
        assert v != 0x80000000 and (v & 0x7F800000) != 0x7F800000, 'убран ключ со значением −0.0/NaN'
    if idx[0] > 0:
        flat(0, idx[0])
    if idx[-1] < len(ko) - 1:
        flat(idx[-1], len(ko) - 1)
    for a, b in zip(idx, idx[1:]):
        if b > a + 1:
            flat(a, b)


def slim_file(src, out, log=print):
    data = open(src, 'rb').read()
    new, stats = slim_bytes(data, log)
    verify(data, new, log)
    with open(out, 'wb') as fh:
        fh.write(new)
    return stats


def main(argv):
    if argv[:1] == ['--verify']:
        verify(open(argv[1], 'rb').read(), open(argv[2], 'rb').read())
        return 0
    src, out = argv
    slim_file(src, out)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
