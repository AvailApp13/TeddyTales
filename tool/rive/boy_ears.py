"""Уши мальчика по игрушке (макет v4, решение заказчика 08.12).

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py        # сборка мальчика — уши ставятся сами
    python3 tool/rive/boy_ears.py sheets <проект RML>    # листы ушей заново из макета v4

Заказчик 08.12 утвердил макет v4: уши мальчика — как у настоящей игрушки
с eBay (фото 47c4ef49): правое ухо — обвод уха игрушки, залитый нашим мехом,
с «чашечкой» к зрителю; левое — зеркало правого относительно середины лица,
больше на 6 %, на 3 px наружу и на 6 px ниже, щель у края капюшона
заполнена мехом. Ухо ниже и короче прежнего (видимая часть — ~0,7 прежней
площади, цепочка костей на 8–12 % короче). Девочку это не трогает: её
сборка (`face_v2_girl.py`) этот модуль не вызывает.

Что меняется в риге (только мальчик, лицо v2, `face_v2.main`):

1. Картинки `bear_ear_left.png`, `bear_ear_right.png` — листы 1333 × 2000 в
   кадре слоёв (как у всех слоёв тела), из `assets_src/rive/boy/ears_v4/`:
   видимая часть и основание под краем капюшона (основание закрыто
   капюшоном и мордочкой, при движении уха срез не вылезает).
2. Сетки этих картинок — заново по прозрачности (`girl_rig.make_mesh`, как
   у девочки); веса считает `rebuild_rig` по цепочке уха.
3. Кости `ear_*1…3` — от того же основания под капюшоном, концы — по новому
   уху (перенос прежних точек: до стыка с капюшоном — та же доля пути, за
   стыком — по новому выступу; поворот на направление кончика, ±1,5°).
4. Стык уха с конусом капюшона — `EAR_HOOD_CONTACTS` и швы `SEAMS`
   сдвинуты на новый верхний стык (+2…3 px вниз, к середине); радиус стыка
   `EAR_PIN_R` — 4–30 px (у прежних 4–62).
5. Основание под капюшоном — мехом (`_under_hood`): в макете там растянутый
   ворс заливки щели, он выходил из-под капюшона, когда ухо никнет.

Запасные уши `cup` / `droop` из исходника не видны (прозрачность 0, ключей
нет) — оставлены как есть. Пружины ушей в приложении и ключи ушей в клипах
— повороты (рад) и сжатие вдоль оси (доли): на коротком ухе кончик проходит
во столько же раз меньший путь, отдельно ничего не уменьшается.
"""
import os
import sys
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, 'assets_src/rive/boy/ears_v4')
FILES = {'ear_left_img': 'bear_ear_left.png', 'ear_right_img': 'bear_ear_right.png'}
SPACING = 7            # шаг сетки уха, px текстуры (плотность — как у прежней сетки уха)

# Кости уха (мир 1024): основание прежнее, концы — по новому уху.
# Было: l1 (420, 322)→(388, 290), l2 →(362, 261), l3 →(340, 238);
#       r1 (605, 322)→(637, 290), r2 →(665, 260), r3 →(688, 236).
CHAIN = {
    'ear_l1': ((420, 322), (390, 290)),
    'ear_l2': (None, (365, 261)),
    'ear_l3': (None, (349, 243)),
    'ear_r1': ((605, 322), (635, 291)),
    'ear_r2': (None, (661, 262)),
    'ear_r3': (None, (676, 245)),
}
# Верхний стык уха с конусом капюшона (по контурам слоёв в покое): слева
# (392,2; 208,9) → (394,1; 212,0), справа (619,5; 208,0) → (616,3; 211,3).
EAR_HOOD_CONTACTS = [(396, 207), (616, 208)]
SEAM_L = [(368, 227), (403, 208), (414, 201)]
SEAM_R = [(618, 211), (636, 219), (644, 213)]
# Радиус стыка уха с капюшоном (`rebuild_rig.pin`): у прежних ушей 4–62 px.
# Новое ухо короче, его верх у самого стыка: при 62 px, когда ухо никнет
# (грусть, обида), верх уха оставался на капюшоне «шишкой». Пробы 08.12 —
# 2, 16, 30, 62, 90 px, с общими весами шва и без: 30 — меньше всего
# заметно (на 2–16 px сварка шва тянет за ухом угол капюшона, без сварки
# у угла открывается край изнанки).
EAR_PIN_R = (4.0, 30.0)

# Макет v4 — нормированный кадр 1000 × 1000 (глаза в (400, 600) и
# (600, 600)); кадр слоёв → макет: подобие по центрам глаз текстуры лица
# (588, 896) и (765, 896): норм = 200/177 · пиксель − (264,41; 412,43).
NORM_K = 200.0 / 177.0
NORM_T = (400.0 - 588.0 * NORM_K, 600.0 - 896.0 * NORM_K)


def install(rr):
    """Кости, стыки и швы ушей мальчика — в `rebuild_rig` до сборки."""
    for i, c in enumerate(rr.CHAIN):
        if c[0] in CHAIN:
            start, end = CHAIN[c[0]]
            rr.CHAIN[i] = (c[0], c[1], start, end)
    rr.EAR_HOOD_CONTACTS[:] = EAR_HOOD_CONTACTS
    rr.EAR_PIN_R = EAR_PIN_R
    for i, (line, members, reps) in enumerate(rr.SEAMS):
        if reps == ('ear_left_img', 'hood_img'):
            rr.SEAMS[i] = (SEAM_L, members, reps)
        elif reps == ('ear_right_img', 'hood_img'):
            rr.SEAMS[i] = (SEAM_R, members, reps)


def prepare(project):
    """Картинки ушей и их сетки — в проекте до `rebuild_rig.main`."""
    import girl_rig
    path = os.path.join(project, 'scene.rml')
    tree = ET.parse(path)
    root = tree.getroot()
    ab = root.find('Artboard')
    assets = {a.attrib['id']: a for a in root.iter('ImageAsset')}
    ids = iter(range(10 ** 6, 10 ** 7))
    for img in ab.iter('Image'):
        name = img.attrib.get('name')
        if name not in FILES:
            continue
        fn = FILES[name]
        assert assets[img.attrib['assetId']].attrib['file'] == fn, (name, fn)
        rgba = np.asarray(Image.open(os.path.join(SRC, fn)).convert('RGBA'))
        assert rgba.shape == (2000, 1333, 4), rgba.shape
        Image.fromarray(rgba, 'RGBA').save(os.path.join(project, fn))
        nv, nt = girl_rig.make_mesh(img.find('Mesh'), rgba[..., 3], SPACING, lambda: f'7:{next(ids)}')
        print(f'уши v4: сетка {name}: {nv} точек, {nt} треугольников')
    tree.write(path, encoding='unicode')


def _under_hood(out, cover):
    """Мех основания под капюшоном (как у прежних ушей — отражением): в
    макете щель у края капюшона залита растянутым ворсом (полосы); пока ухо
    в покое, это закрыто капюшоном, но когда ухо никнет (грусть, обида),
    край у верхнего стыка выходит из-под капюшона. Под капюшоном и в 6 px
    от его края ворс заменён отражением ближайшего видимого меха; контур и
    прозрачность — прежние (дыр под краем капюшона нет)."""
    import cv2
    from scipy import ndimage
    al = out[..., 3].astype(np.float32) / 255
    rgb = out[..., :3].astype(np.float32)
    good = (al > 0.9) & ~ndimage.binary_dilation(cover, iterations=10)
    _, (iy, ix) = ndimage.distance_transform_edt(~good, return_indices=True)
    H, W = al.shape
    yy, xx = np.mgrid[0:H, 0:W]
    ry = np.clip(2 * iy - yy, 0, H - 1)
    rx = np.clip(2 * ix - xx, 0, W - 1)
    ok = good[ry, rx]
    ry, rx = np.where(ok, ry, iy), np.where(ok, rx, ix)
    t = cv2.GaussianBlur((~good).astype(np.float32), (0, 0), 1.5)[..., None]
    rgb = rgb * (1 - t) + rgb[ry, rx] * t
    return np.dstack([np.clip(rgb, 0, 255), out[..., 3]]).astype(np.uint8)


def sheets(project):
    """Листы ушей из утверждённого макета v4 (`ear_*_v4_norm.png` в той же
    папке): обратное подобие в кадр слоёв, премультиплированно (без тёмной
    каймы); основание под капюшоном — мехом (`_under_hood`; капюшон и
    мордочка — из RML-проекта любой сборки мальчика, `project`); цвет
    прозрачного края — от ближайшего меха (`girl_layers.bleed`)."""
    import cv2
    from scipy import ndimage
    from girl_layers import bleed

    def alpha(fn):
        return np.asarray(Image.open(os.path.join(project, fn)).convert('RGBA'))[..., 3] > 127
    cover = alpha('bear_hood.png') | alpha('bear_face.png')
    A = np.array([[NORM_K, 0, NORM_T[0]], [0, NORM_K, NORM_T[1]]])
    inv = cv2.invertAffineTransform(A)
    for side, fn in (('left', FILES['ear_left_img']), ('right', FILES['ear_right_img'])):
        n = np.asarray(Image.open(os.path.join(SRC, f'ear_{side}_v4_norm.png')).convert('RGBA')).astype(np.float32)
        a = n[..., 3:4] / 255
        pm = np.concatenate([n[..., :3] * a, a], 2)
        w = cv2.warpAffine(pm, inv, (1333, 2000), flags=cv2.INTER_LINEAR, borderValue=0)
        al = np.clip(w[..., 3:4], 0, 1)
        rgb = np.where(al > 1e-4, w[..., :3] / np.maximum(al, 1e-4), 0)
        out = np.dstack([np.clip(rgb, 0, 255), np.round(al[..., 0] * 255)]).round().astype(np.uint8)
        out[out[..., 3] == 0, :3] = 0
        # одна деталь: отдельные крошки меха у края капюшона (от заливки
        # щели в макете) — убрать, иначе при повороте уха вылезают
        solid = out[..., 3] > 48
        lab, n_ = ndimage.label(solid)
        if n_ > 1:
            sizes = ndimage.sum(solid, lab, range(1, n_ + 1))
            keep = ndimage.binary_dilation(lab == (int(np.argmax(sizes)) + 1), iterations=3)
            out[~keep] = 0
        out = _under_hood(out, cover)
        out[out[..., 3] == 0, :3] = 0
        out = bleed(out)
        # цвет под прозрачным — только у рисунка (8 px), дальше пусто
        near = ndimage.binary_dilation(out[..., 3] > 0, iterations=8)
        out[~near] = 0
        Image.fromarray(out, 'RGBA').save(os.path.join(SRC, fn), optimize=True)
        print(fn, Image.fromarray(out).getbbox())


if __name__ == '__main__':
    if sys.argv[1:2] == ['sheets'] and len(sys.argv) == 3:
        sheets(sys.argv[2])
    else:
        print(__doc__)
