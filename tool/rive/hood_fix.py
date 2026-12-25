"""Капюшон мальчика у щёк и под подбородком — замечания TestFlight 12.12
(`docs/plan-2026-12-12.md`, пункты 3.1, 3.3, 3.6, 3.9, 3.10, 3.12 и 4).

    PYTHONHASHSEED=0 python3 tool/rive/face_v2.py        # сборка мальчика — правки ставятся сами

Девочку это не трогает: у неё капюшона нет, её сборка (`face_v2_girl.py`)
модуль не вызывает.

1. **Нижние углы капюшона — на груди, а не на кости бока** (`install`).
   Углы капюшона над плечами пришиты к кофте (`rebuild_rig.hood_neck`), а
   кофта у плеча с лапками (`paws_rig`, «прежняя рука») почти целиком на
   кости бока `side_*` — она дочь ключицы. Плечи вверх (вздох, потянулся,
   ушко о плечо: ключица до 0,2 рад) — угол капюшона уезжал вверх на 15–26
   ед. вместе с плечом, а капюшон в 20–40 ед. от угла (на голове и груди) —
   на 5–8 ед.: край капюшона у щеки ломался ступенькой, в «Ушко о плечо» —
   складкой. Наклон головы к плечу давал то же. Теперь доля кости бока (и
   руки, ключицы, если есть) у углов капюшона — на груди `chest`: плечо
   поднимается под капюшон, контур капюшона — плавный, как в покое. Зона —
   круг CORNER_R вокруг угла (полная доля до CORNER_R[0], к CORNER_R[1] —
   на нет). Отворот, нижний слой и тени капюшона (`paws_rig`) берут веса
   капюшона в той же точке — модуль ставится до `paws_rig.install`.
   Сидя (малыш, кухня, кровать) посадка приложения (`_seatApply`) подбирает
   руки поворотом и укорочением `e_side_*` — углы капюшона за ней больше не
   ходят (прежде их сминало и сидя в покое, пункт 3.12).
   Верх рукава у угла (`sleeve_pin`) — тоже частью на груди: рукав
   рисуется над капюшоном, и в «Ушко о плечо» (грудь наклоняется, угол
   капюшона уходит вниз, плечо стоит) он выходил из-под отворота светлым
   осколком у щеки.
3. **Низ боковины у углов — с подгибкой** (`hem_corners`, та же поздняя
   правка). Подгибка боковины была обрезана прямым низом картинки: голова
   приподнимается или поворачивается — у плеча срезанный уголок. Угол
   скруглён, подгибка (лента с внешнего края боковины) заворачивает по
   прямому низу.
2. **Верх полосы капюшона под подбородком — мехом мордочки** (`band`,
   поздняя правка `rr.LATE`). Под подбородком из мордочки на полосу
   капюшона свисал серо-голубой ворс фото, а край мордочки — срез
   ступеньками: от щеки до щеки читалась серая линия. Образец заказчика —
   лист ракурсов (кадр «голова вверх»): мех под подбородком плавно уходит в
   капюшон. Пиксели листа не берутся: по каждому столбцу полосы цвет верха
   полосы на BAND_L пикселей текстуры плавно переходит от цвета меха
   мордочки в этом столбце (над её нижним краем) к ткани, фактура ткани
   сохраняется. Только верх полосы у мордочки (BAND_U); бока капюшона у щёк
   не трогаются. То же — у копии полосы в заднике капюшона (`hood_back`, под
   мордочкой): её серый ворс просвечивал сквозь край полосы. В
   треугольниках отворота (`paws_rig`, та же картинка над мордочкой) мех
   не наращивается — только цвет (`flap_cover`).

Проверки лапок (`tool/paws/checks.py`) сравнивают покой и дыхание с 31e1897
— полосу (`band_zone`), углы капюшона (`CORNERS`, CORNER_R) и верх рукава
у них (`sleeve_pin`, SLEEVE_PIN_R) они не сравнивают: здесь капюшон и
плечо под ним намеренно другие.
"""
import math
import os

import numpy as np

# Углы капюшона в мире (артборд 1024, поза покоя): нижний угол над плечом
# слева и его зеркало справа (середина 517).
CORNERS = {'l': (338.0, 522.0), 'r': (696.0, 522.0)}
CORNER_R = (50.0, 110.0)
# текстуры тела (1333 × 2000) → мир артборда: мир = TEX_K · px + TEX_T
TEX_K, TEX_T = 0.6298, (85.9289, -149.3001)
HOOD_LAYERS = ('hood_img', 'hood_back_img')
SHOULDER = ('side_{s}', 'arm_{s}1', 'arm_{s}2', 'arm_{s}3', 'clav_{s}')
# Верх рукава у угла капюшона (`sleeve_pin`): рукав рисуется над капюшоном,
# закрывает его только отворот. Угол капюшона теперь на груди, и в «Ушко о
# плечо» грудь с углом уходит вниз (наклон), а плечо стоит: верх рукава
# выходил из-под отворота на капюшон светлым осколком. Доля плеча у верха
# рукава — SLEEVE_PIN на груди: у края капюшона полностью, к SLEEVE_PIN_R[1]
# ед. ниже края — на нет.
SLEEVE_LAYERS = {'sleeve_left_img': 'l', 'sleeve_right_img': 'r'}
SLEEVE_PIN = 0.6
SLEEVE_PIN_R = (4.0, 22.0)

# Полоса под подбородком — столбцы текстуры 1333 × 2000 (мир = 0,6298 · px
# + (85,9; −149,3)): x мира ≈ 382…656. Переход меха в ткань — BAND_L px
# текстуры (≈ 19 ед.), степень кривой BAND_P.
BAND_U = (470, 905)
BAND_V = (1000, 1150)
BAND_L = 30.0
BAND_P = 1.4
# верх полосы наращивается вверх на BAND_UP px цветом меха (полоса — поверх
# мордочки): низ мордочки и верх полосы — ступеньки, в щёлках между ними
# была видна кофта, когда мордочка уходит вверх («Потянулся»)
BAND_UP = 6


def _smooth(a, b, v):
    t = min(1.0, max(0.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def corner_share(x, y):
    """Доля переноса у угла: (сторона, 0…1) — ближайший угол."""
    best = (None, 0.0)
    for s, (cx, cy) in CORNERS.items():
        g = 1 - _smooth(CORNER_R[0], CORNER_R[1], math.hypot(x - cx, y - cy))
        if g > best[1]:
            best = (s, g)
    return best


def to_chest(w, x, y):
    """Веса точки капюшона: доля плеча (бок, рука, ключица) у угла → грудь."""
    s, g = corner_share(x, y)
    if g <= 0:
        return w
    out = dict(w)
    moved = 0.0
    for tmpl in SHOULDER:
        b = tmpl.format(s=s)
        v = out.get(b, 0.0)
        if v > 0:
            out[b] = v * (1 - g)
            moved += v * g
    if moved <= 0:
        return w
    out['chest'] = out.get('chest', 0.0) + moved
    return {b: v for b, v in out.items() if v > 1e-4}


def sleeve_pin(w, x, y, side, below):
    """Веса точки рукава у угла капюшона: доля плеча → грудь на
    SLEEVE_PIN · (доля угла) · (близость к краю капюшона). below —
    расстояние точки до капюшона покоя, ед. (0 — под капюшоном)."""
    s, g = corner_share(x, y)
    if s != side or g <= 0:
        return w
    k = SLEEVE_PIN * g * (1 - _smooth(SLEEVE_PIN_R[0], SLEEVE_PIN_R[1], below))
    if k <= 0:
        return w
    out = dict(w)
    moved = 0.0
    for tmpl in SHOULDER:
        b = tmpl.format(s=s)
        v = out.get(b, 0.0)
        if v > 0:
            out[b] = v * (1 - k)
            moved += v * k
    if moved <= 0:
        return w
    out['chest'] = out.get('chest', 0.0) + moved
    return {b: v for b, v in out.items() if v > 1e-4}


# расстояние до капюшона покоя (ед. мира) по текселям текстуры тела — ставит
# `hood_mask_hook` (до весов)
_HOOD_FAR = None


def hood_far(x, y):
    if _HOOD_FAR is None:
        return 1e9
    u = int(round((x - TEX_T[0]) / TEX_K))
    v = int(round((y - TEX_T[1]) / TEX_K))
    h, w = _HOOD_FAR.shape
    return float(_HOOD_FAR[v, u]) if 0 <= u < w and 0 <= v < h else 1e9


def hood_mask_hook(ctx):
    """Поле «расстояние до капюшона» по картинке капюшона (хук до весов)."""
    global _HOOD_FAR
    import cv2
    from PIL import Image
    root = ctx['root']
    assets = {a.get('id'): a for a in root.iter('ImageAsset')}
    hood = next(e for e in root.iter() if e.get('name') == 'hood_img')
    a = np.asarray(Image.open(os.path.join(ctx['project'], assets[hood.get('assetId')].get('file')))
                   .convert('RGBA'))[..., 3] > 127
    _HOOD_FAR = cv2.distanceTransform((~a).astype(np.uint8), cv2.DIST_L2, 5) * TEX_K


def install(rr):
    """Веса углов капюшона и верха рукавов у них — поверх `rr.weights_for`
    (до `paws_rig.install`) и полоса под подбородком — поздней правкой."""
    wf0 = rr.weights_for

    def weights_for(layer, x, y, B):
        w = wf0(layer, x, y, B)
        if layer in HOOD_LAYERS:
            w = to_chest(w, x, y)
        elif layer in SLEEVE_LAYERS:
            w = sleeve_pin(w, x, y, SLEEVE_LAYERS[layer], hood_far(x, y))
        return w
    rr.weights_for = weights_for
    rr.HOOKS.append(hood_mask_hook)
    rr.LATE.append(band_hook)


# --- полоса под подбородком ------------------------------------------------------
def band_rows(hood_a, face_a):
    """По столбцам полосы: (столбец, верх полосы, низ мордочки) — где полоса
    лежит прямо под мордочкой. hood_a, face_a — альфа 0…1 (2000 × 1333)."""
    v0, v1 = BAND_V
    out = []
    for u in range(*BAND_U):
        fb = np.nonzero(face_a[v0:v1, u] > 0.5)[0]
        if not len(fb):
            continue
        f_bot = v0 + int(fb[-1])
        hb = np.nonzero(hood_a[f_bot - 40:v1, u] > 0.5)[0]
        if not len(hb):
            continue
        top = f_bot - 40 + int(hb[0])
        if top > f_bot + 12:
            continue
        out.append((u, top, f_bot))
    return out


def _median_rows(rows):
    from scipy import ndimage
    us = np.array([r[0] for r in rows])
    tops = ndimage.median_filter(np.array([r[1] for r in rows], float), 9)
    return us, tops


def band_zone(hood_a, face_a):
    """Маска пикселей текстуры, которые перекрашивает `band` (для проверок)."""
    m = np.zeros(hood_a.shape, bool)
    rows = band_rows(hood_a, face_a)
    if not rows:
        return m
    us, tops = _median_rows(rows)
    for u, t in zip(us, tops):
        a, b = int(round(t)) - BAND_UP - 3, int(round(t + BAND_L)) + BAND_UP + 1   # верх — до или после наращивания
        m[a:b + 1, u] = True
    return m


def band(hood, face, keep_alpha=None):
    """Верх полосы капюшона под подбородком → мех мордочки (RGBA uint8);
    над верхом — BAND_UP px плотного меха (стык с мордочкой без щёлок).
    keep_alpha — маска пикселей, где прозрачность не меняется (только цвет):
    треугольники отворота `hood_flap_*` на той же картинке рисуются над
    мордочкой, наращённый мех в них был бы виден заплаткой.
    → (новая картинка, столбцов)."""
    from scipy import ndimage
    hood = hood.astype(np.float64)
    out = hood.copy()
    ha, fa = hood[..., 3] / 255, face[..., 3].astype(np.float64) / 255
    rows = band_rows(ha, fa)
    if not rows:
        return hood.astype(np.uint8), 0
    us, tops = _median_rows(rows)
    fur = np.array([np.median(face[fb - 14:fb - 3, max(0, u - 3):u + 4, :3].reshape(-1, 3), axis=0)
                    for u, _, fb in rows])
    fur = ndimage.uniform_filter1d(fur, 15, axis=0, mode='nearest')
    for k, u in enumerate(us):
        t0 = float(tops[k])
        top = int(round(t0))
        for v in range(top - BAND_UP, top + 3):
            if hood[v, u, 3] < 255:
                if keep_alpha is not None and keep_alpha[v, u]:
                    if hood[v, u, 3] > 0:
                        out[v, u, :3] = fur[k]
                    continue
                out[v, u, :3] = fur[k]
                out[v, u, 3] = 255
        for v in range(int(round(t0)) - 3, int(round(t0 + BAND_L)) + 1):
            if hood[v, u, 3] < 1:
                continue
            t = (v - t0) / BAND_L
            w = 1.0 if t < 0 else (1 - min(1.0, t)) ** BAND_P
            rgb = hood[v, u, :3]
            # фактура ткани остаётся: яркость пикселя чуть меняет мех
            tone = min(1.08, max(0.85, (rgb.mean() / 200.0) ** 0.25))
            out[v, u, :3] = rgb * (1 - w) + fur[k] * tone * w
    return np.clip(np.round(out), 0, 255).astype(np.uint8), len(us)


# --- низ боковины капюшона у угла --------------------------------------------------
# Подгибка (светлая строчёная кромка) боковины капюшона идёт по внешнему краю
# вниз и у угла обрезана прямым низом картинки (там же 3–4 ряда растянутых
# пикселей): голова приподнимается или поворачивается («Потянулся», «Зевок»,
# «Жуёт», «Облизнулся») — у плеча виден срезанный уголок. `hem_corners`:
# острый угол скруглён (радиус HEM_R px текстуры), подгибка той же ширины
# (HEM_W px) по расстоянию до края заворачивает по низу; профиль подгибки —
# у вершины — средний по расстоянию до края на внешнем крае боковины над
# углом, по прямому низу — настоящая подгибка с покатого низа за ним
# (HEM_SRC столбцов, вдоль края). Зона — HEM_ZONE px вокруг угла и прямой низ.
HEM_W = 12
HEM_R = 7
HEM_ZONE = 34
HEM_SRC = 24          # столбцов настоящей подгибки за внутренним концом прямого низа


def _corner_px(side):
    x, y = CORNERS[side]
    return (x - TEX_T[0]) / TEX_K, (y - TEX_T[1]) / TEX_K


def hem_vertex(alpha, side):
    """Угол низа боковины (пиксели текстуры): (x вершины — внешний конец
    прямого низа, y низа, x внутреннего конца прямого низа)."""
    cx, cy = _corner_px(side)
    s = -1 if side == 'l' else 1
    xs = np.arange(int(cx) - s * 100, int(cx) + s * 20, s)
    bot = []
    for x in xs:
        col = np.nonzero(alpha[int(cy) - 80:int(cy) + 60, x] > 127)[0]
        bot.append(int(cy) - 80 + col[-1] if len(col) else -1)
    bot = np.array(bot)
    vals, counts = np.unique(bot[bot > 0], return_counts=True)
    flat = int(vals[np.argmax(counts)])                       # прямой низ — самый частый
    run = np.nonzero(np.abs(bot - flat) <= 1)[0]
    # внешний конец самого длинного непрерывного прямого куска
    best, start = (0, 0, 0), run[0]
    for i, j in enumerate(run):
        if i and j != run[i - 1] + 1:
            start = j
        if j - start + 1 > best[0]:
            best = (j - start + 1, j, start)
    return int(xs[best[1]]), flat, int(xs[best[2]])


def _hem_weight(shape, vx, vy, ix, y0=0, x0=0):
    """Доля перерисовки: круг HEM_ZONE у вершины и полоса HEM_W + 4 px над
    прямым низом до его внутреннего конца (к нему — на нет за 10 px)."""
    yy, xx = np.mgrid[y0:y0 + shape[0], x0:x0 + shape[1]]
    disk = 1 - np.clip((np.hypot(xx - vx, yy - vy) - HEM_ZONE * 0.6) / (HEM_ZONE * 0.4), 0, 1)
    lo, hi = min(vx, ix), max(vx, ix)
    along = np.clip(np.minimum(xx - lo, hi - xx) / 10.0 + 0.5, 0, 1) * ((xx >= lo) & (xx <= hi))
    if ix > vx:                                               # левый угол: к середине — вправо
        along = np.where(xx < vx + 10, (xx >= lo) * 1.0, along)
    else:
        along = np.where(xx > vx - 10, (xx <= hi) * 1.0, along)
    strip = along * (yy >= vy - HEM_W - 4) * (yy <= vy + 2)
    return np.maximum(disk, strip)


def hem_zone(alpha, side):
    """Маска зоны правки угла (для проверок)."""
    vx, vy, ix = hem_vertex(alpha, side)
    return _hem_weight(alpha.shape, vx, vy, ix) > 0


def _hem_ribbon(src_img, m, dist0, jv, iv, s, length=40):
    """Лента подгибки: по точкам внешнего края боковины над углом (до length
    px вверх от вершины jv, iv — в координатах куска), для каждой — цвета
    внутрь по нормали на 0…HEM_W+3 px. → массив (точек, HEM_W+4, 3)."""
    from scipy import ndimage
    gy, gx = np.gradient(ndimage.gaussian_filter(dist0, 1.5))
    rows = []
    for i in range(iv - length, iv - 3):
        xs = np.nonzero(m[i])[0]
        if not len(xs):
            continue
        j = xs[0] if s < 0 else xs[-1]                       # внешний край в этом ряду
        if (j - jv) * s < -2:
            continue
        nx, ny = gx[i, j], gy[i, j]
        L = np.hypot(nx, ny)
        if L < 1e-6:
            continue
        nx, ny = nx / L, ny / L
        prof = []
        for d in range(HEM_W + 4):
            px, py = j + nx * (d + 0.5), i + ny * (d + 0.5)
            prof.append([ndimage.map_coordinates(src_img[..., c], [[py], [px]], order=1)[0] for c in range(3)])
        rows.append(prof)
    return np.array(rows[::-1])                                # от вершины вверх


def hem_corners(hood):
    """Угол низа боковины → скруглён, подгибка заворачивает по низу (RGBA
    uint8). → (новая картинка, маска изменённых пикселей)."""
    from scipy import ndimage
    out = hood.astype(np.float64).copy()
    a = hood[..., 3]
    changed = np.zeros(a.shape, bool)
    for side in ('l', 'r'):
        vx, vy, ix = hem_vertex(a, side)
        x0, x1, y0, y1 = min(vx, ix) - 70, max(vx, ix) + 71, vy - 90, vy + 12
        sub = hood[y0:y1, x0:x1].astype(np.float64)
        m = sub[..., 3] > 127
        yy, xx = np.mgrid[y0:y1, x0:x1]
        near = np.hypot(xx - vx, yy - vy) <= HEM_ZONE
        # скругление выпуклого угла: открытие диском — только у вершины
        disk = np.hypot(*np.mgrid[-HEM_R:HEM_R + 1, -HEM_R:HEM_R + 1]) <= HEM_R
        rounded = ndimage.binary_opening(m, structure=disk) | ~(np.hypot(xx - vx, yy - vy) <= HEM_R * 2.2)
        mr = m & rounded
        dist = ndimage.distance_transform_edt(mr)
        dist0 = ndimage.distance_transform_edt(m)
        # профиль подгибки: внешний край боковины над углом
        s = -1 if side == 'l' else 1
        samp = m & (yy < vy - 14) & (yy > vy - 80) & ((xx - vx) * s > -4) & (dist0 < HEM_W + 2)
        prof = np.zeros((HEM_W + 2, 3))
        for d in range(HEM_W + 2):
            sel = samp & (np.round(dist0) == d + 1)
            prof[d] = sub[sel][:, :3].mean(0) if sel.any() else (prof[d - 1] if d else sub[m][:, :3].mean(0))
        # у вершины — подгибка по расстоянию до нового края (средний профиль)
        lum = sub[..., :3].mean(-1)
        loc = ndimage.uniform_filter(lum, 7)
        tone = np.clip(lum / np.maximum(loc, 1), 0.9, 1.1)[..., None]
        di = np.clip(np.round(dist).astype(int) - 1, 0, HEM_W + 1)
        soft = np.clip((HEM_W + 2 - dist) / 3.0, 0, 1)            # к шву подгибки — на нет
        w_disk = 1 - np.clip((np.hypot(xx - vx, yy - vy) - HEM_ZONE * 0.6) / (HEM_ZONE * 0.4), 0, 1)
        w = (w_disk * soft * mr)[..., None]
        sub[..., :3] = sub[..., :3] * (1 - w) + prof[di] * tone * w
        # по прямому низу — настоящая подгибка боковины: лента вдоль её внешнего
        # края над углом (точки края, внутрь по нормали), уложенная вдоль низа
        ribbon = _hem_ribbon(src_img=sub, m=m, dist0=dist0, jv=vx - x0, iv=vy - y0, s=s)
        bot = np.array([int(np.nonzero(mr[:, j])[0][-1]) if mr[:, j].any() else -1 for j in range(m.shape[1])])
        jv, ji = vx - x0, ix - x0
        step = 1 if ji > jv else -1
        n = len(ribbon)
        for t, j in enumerate(range(jv, ji + step, step)):
            if bot[j] < 0 or not n:
                continue
            k = t % (2 * n)
            rib = ribbon[k if k < n else 2 * n - 1 - k]
            fade_end = min(1.0, (abs(ji - j) + 1) / 10.0)           # к внутреннему концу — на нет
            for r in range(HEM_W + 4):
                yd = bot[j] - r
                if yd < 0 or not mr[yd, j]:
                    continue
                wr = min(1.0, (HEM_W + 4 - r) / 4.0) * fade_end * max(0.0, 1 - w_disk[yd, j])
                sub[yd, j, :3] = sub[yd, j, :3] * (1 - wr) + rib[r] * wr
        w_strip = np.zeros(m.shape, bool)
        lo, hi = min(jv, ji), max(jv, ji)
        w_strip[:, lo:hi + 1] = (yy[:, lo:hi + 1] >= vy - HEM_W - 4)
        w = np.maximum(w, w_strip[..., None] * mr[..., None])
        # прозрачность за скруглением — долой (край сглажен на 1 px)
        cut = m & ~mr & near
        edge = ndimage.binary_dilation(mr) & ~mr & m & near
        sub[cut, 3] = 0
        sub[edge, 3] = np.minimum(sub[edge, 3], 120)
        out[y0:y1, x0:x1] = sub
        changed[y0:y1, x0:x1] |= (w[..., 0] > 0) | cut | edge
    return np.clip(np.round(out), 0, 255).astype(np.uint8), changed


def band_hook(ctx):
    """Поздняя правка сборки: картинка капюшона в проекте (`rr.LATE`)."""
    from PIL import Image
    project, root, byname = ctx['project'], ctx['root'], ctx['byname']
    assets = {a.attrib['id']: a for a in root.iter('ImageAsset')}

    def path(name):
        return os.path.join(project, assets[byname[name].attrib['assetId']].attrib['file'])
    face = np.asarray(Image.open(path('face_img')).convert('RGBA'))
    # полоса капюшона над мордочкой и её копия в заднике под мордочкой: серый
    # ворс задника иначе просвечивал сквозь полупрозрачный край полосы (в
    # «Потянулся» мордочка уходит вверх — тёмная черта под подбородком)
    for name in ('hood_img', 'hood_back_img'):
        p = path(name)
        hood = np.asarray(Image.open(p).convert('RGBA'))
        keep = flap_cover(root, byname, name, hood.shape[1], hood.shape[0])
        new, n = band(hood, face, keep)
        msg = ''
        if name == 'hood_img':                    # низ боковины у углов — подгибка
            new, hem = hem_corners(new)
            msg = f'; углы боковины: {int(hem.sum())} px'
        Image.fromarray(new, 'RGBA').save(p)
        print(f'{name} под подбородком: столбцов', n,
              f'(отворот: {int(keep.sum())} px без наращивания)' if keep is not None else '', msg)


def flap_cover(root, byname, name, W, H, grow=2):
    """Маска пикселей картинки слоя `name`, которые рисуют отвороты
    `hood_flap_*` (та же картинка, `paws_rig`), с запасом grow px на
    сглаживание; None — отворотов на этой картинке нет."""
    from PIL import Image, ImageDraw
    from scipy import ndimage
    from mesh_refine import _read_indices, VERT_TAGS
    asset = byname[name].get('assetId')
    flaps = [e for e in root.iter('Image') if (e.get('name') or '').startswith('hood_flap_')
             and e.get('assetId') == asset]
    if not flaps:
        return None
    cov = Image.new('L', (W, H), 0)
    d = ImageDraw.Draw(cov)
    for e in flaps:
        m = e.find('Mesh')
        xy = np.array([(float(v.get('u')) * W, float(v.get('v')) * H) for v in m if v.tag in VERT_TAGS])
        tri = np.array(_read_indices(m.get('triangleIndexBytes')), np.int64).reshape(-1, 3)
        for t in tri:
            d.polygon([tuple(p) for p in xy[t]], fill=255)
    return ndimage.binary_dilation(np.asarray(cov) > 0, iterations=grow)
