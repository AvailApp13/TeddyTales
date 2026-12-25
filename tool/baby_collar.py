"""Ворот малыша под головой рига — кофта самого рига (замечания TestFlight
12.12, `docs/plan-2026-12-12.md`, пункты 3.1, 3.3, 3.9, 3.12 и 4).

    python3 -I tool/baby_collar.py patch <проект RML> <boy|girl>   # кофта рига → assets_src/…/rig_collar.png
    python3 -I tool/baby_collar.py apply                           # → assets/rooms/nursery/baby_sit*.webp

Сидя (малыш стадий 1–2: игровая, кухня, ванная) голова — риг без тела, под
ней — вырезка тела малыша (`lib/widgets/baby_body.dart`, `NurseryBaby`).
Под капюшоном у вырезки была ровная заливка, а плечи шли ниже краёв
капюшона: от щеки до щеки читалась линия (низ полосы капюшона на гладкой
заливке и строчка ворота листа), у углов капюшона — выемка с плоским срезом
капюшона над плечом (стоя этих мест не видно: там под капюшоном кофта
рига, дорисованная с запасом).

Теперь верх кофты малыша — кофта рига «ребёнка» в той же точке артборда
(у мальчика — кофта и рукава с лапками, у девочки — кофточка и рукава),
поза привязки: полоса капюшона ложится на ворот рига, как стоя, плечи рига
подходят под углы капюшона. Ниже COLLAR_Y[hero] кофта рига плавно (за
COLLAR_Y[1] − COLLAR_Y[0] ед.) переходит в кофту малыша; по ширине — только
середина и плечи у капюшона (COLLAR_X), рукава и бока — малыша. Пиксели
вырезки малыша, к которым кофта рига не прикасается, — прежние. Ткань рига,
закрытая головой в покое, — только ниже плеча, продолженного под голову, и
под подбородком (`trim_hidden`): голова уходит вбок — сбоку фон, как стоя,
а не стенка дорисовки.

`patch` снимает кофту рига питоновским рендером (`tool/paws/render.py`) в
рамке тела `BabyBody.sitBox` (180, 430)–(980, 1020), 1,1 px на ед. — как
картинки малыша; `apply` — из основы (`assets_src/rive/<герой>/baby/
baby_sit_base.webp` — вырезка `tool/cut_baby_body.py` / `cut_girl_baby.py`
до этого шага) и снятой кофты. Риг поменялся — заново `patch`; вырезку
перерезали — новую в основу и заново `apply`.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tool'))
import webp_asset  # noqa: E402

UP = 1.1
SIT_BOX = (180, 430, 980, 1020)
HEROES = {
    'boy': dict(src=os.path.join(ROOT, 'assets_src/rive/boy/baby'),
                out=os.path.join(ROOT, 'assets/rooms/nursery/baby_sit.webp')),
    'girl': dict(src=os.path.join(ROOT, 'assets_src/rive/girl/baby'),
                 out=os.path.join(ROOT, 'assets/rooms/nursery/baby_sit_girl.webp')),
}
# под головой (где она в покое малыша закрывает всегда — `head_always.png`,
# снимает `patch` по ALWAYS_FRAMES кадрам покоя, с отступом ALWAYS_IN px
# внутрь) кофта доходит до самой головы: голова в эмоциях приподнимается —
# под углом капюшона ткань, а не фон
ALWAYS_IN = 1
ALWAYS_FRAMES = 48
ALWAYS_CLIPS = ('s03_sit', 's19_sit', 's21_sit', 's24_sit')   # сидя: удивление, потянулся, прислушался, вздохнул
# промежуток между верхом кофты и головой — не больше GAP_UP px (выше — плечо
# не трогается: там голова не бывает)
GAP_UP = 14
# ткань рига, закрытая головой в покое, — не выше TRIM_UP px над верхом кофты,
# видимым в покое в том же столбце (`trim_hidden`)
TRIM_UP = 18
# запас TRIM_UP — только под подбородком (|x − 517| до TRIM_NECK[0] ед., к
# TRIM_NECK[1] — на нет): там голова приподнимается, а сбоку уходит вбок
TRIM_NECK = (90.0, 140.0)
# и там же клинья уже FIN_W px — долой, с полупрозрачной каймой в FRINGE px
FIN_W = 15
FIN_H = 5
FIN_PASSES = 6
FRINGE = 3
# плечо под головой (`shoulder_line_under`): верх свободного плеча (над ним
# в покое фон) у края головы — прямая по SLOPE_FIT столбцам, продолжается
# под голову (наклон не круче SLOPE_MAX); ниже неё ткань остаётся
SLOPE_FIT = 24
SLOPE_MAX = 1.2
SLOPE_GAP = 2
CALM_SPEED_BABY = 6.0 / 4.5          # покой малыша стадии 2: `idle_calm` на 4,5 с
BODY_LAYERS = ('shirt_img', 'shirt_fill_l_img', 'shirt_fill_r_img', 'sleeve_left_img', 'sleeve_right_img',
               'sleeve_tail_l_img', 'sleeve_tail_r_img', 'sleeve_flat_l_img', 'sleeve_flat_r_img')
# по высоте (артборд y): до y0 — кофта рига, к y1 — кофта малыша (над
# пуговицей малыша — у обоих она ниже y1)
COLLAR_Y = {'boy': (572.0, 606.0), 'girl': (560.0, 596.0)}
# по ширине (|x − 517|): до x0 — кофта рига, к x1 — малыша (углы капюшона —
# на |dx| ≈ 180…205 и ходят с головой, рукава малыша — дальше)
COLLAR_X = (225.0, 265.0)
CENTRE_X = 517.0


def paths(hero):
    h = HEROES[hero]
    return (os.path.join(h['src'], 'baby_sit_base.webp'), os.path.join(h['src'], 'rig_collar.png'), h['out'])


def always_path(hero):
    return os.path.join(HEROES[hero]['src'], 'head_always.png')


def idle_paths(hero):
    src = HEROES[hero]['src']
    return os.path.join(src, 'head_idle_all.png'), os.path.join(src, 'head_idle_any.png')


def patch(project, hero):
    """Кофта рига в покое в рамке тела малыша → rig_collar.png."""
    sys.path.insert(0, os.path.join(ROOT, 'tool', 'paws'))
    import render
    rig = render.load(project)
    only = [n for n in BODY_LAYERS if n in rig.by_name]
    view = render.View.window(*SIT_BOX, UP)
    img = render.render(rig, st=render.State(rig, []), view=view, only=only, ss=2)
    out = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
    _, collar, _ = paths(hero)
    out.save(collar, optimize=True)
    print(hero, 'кофта рига:', collar, out.size, only)
    # где голова малыша (риг без тела) закрывает всегда — покой 12 с и
    # сидячие клипы (кадры как в приложении, `tool/rive/hood_sheet.py`)
    sys.path.insert(0, os.path.join(ROOT, 'tool', 'rive'))
    import hood_sheet as hs
    dur = rig.anims['idle_calm'].duration / rig.anims['idle_calm'].fps / CALM_SPEED_BABY
    cover, ever = None, None

    def head(st):
        return render.render(rig, st=st, view=view, ss=1)[..., 3] > 0.5
    for i in range(ALWAYS_FRAMES):
        t = dur * i / ALWAYS_FRAMES
        a = head(render.State(rig, [('idle_calm', t * CALM_SPEED_BABY), ('mood_normal', t),
                                    ('pose_body_off', 0.0)]))
        cover = a if cover is None else cover & a
        ever = a if ever is None else ever | a
    # покой: где голова закрывает во всех кадрах и хоть в одном (`trim_hidden`)
    for path, m in zip(idle_paths(hero), (cover, ever)):
        Image.fromarray((m * 255).astype(np.uint8)).save(path, optimize=True)
    print(hero, 'голова в покое (всегда / хоть раз):', int(cover.sum()), int(ever.sum()), 'px')
    for key in ALWAYS_CLIPS:
        times, _ = hs.case_times(rig, key, 0.2)
        for t in times:
            cover &= head(hs.frame_state(rig, key, t)[0])
    Image.fromarray((cover * 255).astype(np.uint8)).save(always_path(hero), optimize=True)
    print(hero, 'голова закрывает всегда:', always_path(hero), int(cover.sum()), 'px')


def _smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def mask(hero, shape):
    """Доля кофты рига в пикселе (1 — риг, 0 — малыш)."""
    h, w = shape
    ay = SIT_BOX[1] + (np.arange(h) + 0.5) / UP
    ax = SIT_BOX[0] + (np.arange(w) + 0.5) / UP
    y0, y1 = COLLAR_Y[hero]
    mv = 1 - _smooth((ay - y0) / (y1 - y0))
    mh = 1 - _smooth((np.abs(ax - CENTRE_X) - COLLAR_X[0]) / (COLLAR_X[1] - COLLAR_X[0]))
    return mv[:, None] * mh[None, :]


def blend(base, rig, m):
    """Смесь двух RGBA (uint8) по доле m — премультиплицированно."""
    b = base.astype(np.float64) / 255
    r = rig.astype(np.float64) / 255
    m = m[..., None]
    a = r[..., 3:] * m + b[..., 3:] * (1 - m)
    pre = r[..., :3] * r[..., 3:] * m + b[..., :3] * b[..., 3:] * (1 - m)
    rgb = np.where(a > 1e-6, pre / np.maximum(a, 1e-6), b[..., :3])
    return np.clip(np.round(np.concatenate([rgb, a], -1) * 255), 0, 255).astype(np.uint8)


def top_rows(hero):
    """Сколько верхних рядов картинки — плечи (силуэт по линии, ниже —
    смесь): на 20 ед. ниже конца перехода по высоте."""
    return int((COLLAR_Y[hero][1] + 20 - SIT_BOX[1]) * UP)


def shoulder_line(base, rig, out, hero):
    """Силуэт плеч — без полупрозрачной полосы (плечи рига у капюшона до 8
    ед. выше плеч малыша). В плечевой полосе (верхние `top_rows` рядов): в
    середине — объединение силуэтов рига и малыша (где у малыша пусто —
    ткань рига); при переходе по ширине верх плеча — по линии, от плеча
    рига к плечу малыша; у края — цвет ткани на 3 px глубже (без каймы)."""
    h, w = base.shape[:2]
    ax = SIT_BOX[0] + (np.arange(w) + 0.5) / UP
    ab, ar = base[..., 3] / 255.0, rig[..., 3] / 255.0
    s = _smooth((np.abs(ax - CENTRE_X) - COLLAR_X[0]) / (COLLAR_X[1] - COLLAR_X[0]))
    top = top_rows(hero)
    rows = np.arange(top)
    res = out.copy()
    for x in np.nonzero(s < 1)[0]:
        rb = np.nonzero(ab[:top, x] > 0.5)[0]
        rr_ = np.nonzero(ar[:top, x] > 0.5)[0]
        if not len(rr_):
            continue
        yr = float(rr_[0])
        yb = float(rb[0]) if len(rb) else float(top)
        yn = yr * (1 - s[x]) + yb * s[x]
        a_new = np.clip(rows - yn + 0.5, 0, 1) * (np.maximum(ab[:top, x], ar[:top, x]) > 0.02)
        col = res[:top, x].astype(np.float64)
        only_rig = ab[:top, x] < 0.5
        col[only_rig, :3] = rig[:top, x][only_rig, :3]
        k = min(top - 1, int(yn) + 3)
        col[:k, :3] = col[k, :3]
        col[:, 3] = np.maximum(a_new * 255.0, np.where(only_rig, 0, col[:, 3]))
        res[:top, x] = np.clip(np.round(col), 0, 255).astype(np.uint8)
    return res


def under_head(out, hero, reach=40):
    """Ткань под головой: где голова малыша закрывает всегда (`head_always`,
    покой и сидячие клипы), и в промежутке до неё от верха кофты (не больше
    GAP_UP px) каждый не до конца плотный пиксель берёт цвет ткани ближайшей
    плотной точки ниже (не дальше reach px). Голова приподнялась (эмоция,
    вдох) — под углом капюшона ткань, а не фон; плечо подходит под угол
    капюшона, как стоя (у кофты рига под отворотом капюшона — щель и
    отвесный край дорисовки, стоя их закрывает капюшон)."""
    from scipy import ndimage
    alw = np.asarray(Image.open(always_path(hero)).convert('L')) > 127
    cover = ndimage.binary_erosion(alw, iterations=ALWAYS_IN)
    assert cover.shape == out.shape[:2], (hero, cover.shape)
    h = out.shape[0]
    res = out.copy()
    a = out[..., 3]
    for x in np.nonzero(cover.any(0))[0]:
        rows = np.nonzero(cover[:, x])[0]
        src, dist = None, 0
        for y in range(h - 1, -1, -1):
            if a[y, x] > 200:
                src, dist = res[min(h - 1, y + 2), x, :3].copy(), 0
                continue
            dist += 1
            if src is None or dist > reach:
                continue
            above = rows[rows <= y]
            if cover[y, x] or (len(above) and y - above[-1] <= GAP_UP):
                res[y, x, :3] = src
                res[y, x, 3] = 255
    return res


def close_cracks(out, hero, gap=3):
    """Волосные щели в кофте рига (под отворотом капюшона, стоя их закрывает
    капюшон): пиксель в плечевой полосе, у которого плотная ткань и выше, и
    ниже не дальше gap px, — ткань (средний цвет соседей по столбцу)."""
    res = out.copy()
    a = out[..., 3]
    top = top_rows(hero)
    for x in range(out.shape[1]):
        col = a[:top, x]
        thin = np.nonzero(col < 250)[0]
        for y in thin:
            up = np.nonzero(col[max(0, y - gap):y] > 200)[0]
            dn = np.nonzero(col[y + 1:y + 1 + gap] > 200)[0]
            if len(up) and len(dn):
                yu, yd = max(0, y - gap) + up[-1], y + 1 + dn[0]
                res[y, x, :3] = ((out[yu, x, :3].astype(int) + out[yd, x, :3].astype(int)) // 2).astype(np.uint8)
                res[y, x, 3] = 255
    return res


def shoulder_line_under(v, anyc, ax):
    """Верх плеча под головой: по каждой стороне — прямая по SLOPE_FIT
    столбцам свободного плеча у края головы (над верхом кофты в покое фон),
    продолжена к середине; вне головы — сам верх кофты. v — верх видимой
    кофты по столбцам (−1 — нет), anyc — где голова бывает в покое."""
    w = len(v)
    line = np.where(v >= 0, v, 0).astype(float)
    free = np.array([v[x] > 2 and not anyc[max(0, v[x] - 3):v[x], x].any() for x in range(w)])
    for side in (-1, 1):
        cols = np.nonzero(free & ((ax - CENTRE_X) * side > 0))[0]
        if len(cols) < SLOPE_FIT:
            continue
        inner = cols[np.argsort(np.abs(ax[cols] - CENTRE_X))[:SLOPE_FIT]]
        k, b = np.polyfit(inner.astype(float), v[inner].astype(float), 1)
        k = float(np.clip(k, -SLOPE_MAX, SLOPE_MAX))
        x0 = inner[np.argmin(np.abs(ax[inner] - CENTRE_X))]
        y0 = k * x0 + b
        span = np.nonzero(((ax - CENTRE_X) * side > 0) & (np.abs(ax - CENTRE_X) < abs(ax[x0] - CENTRE_X)))[0]
        line[span] = y0 + k * (span - x0)
    return line


def trim_hidden(out, base, hero, h_max=None):
    """Ткань рига над кофтой, которую в покое закрывает голова, — сбоку от
    головы долой (как у тела малыша): голова уходит вбок («Встряхнулся»,
    «Ушко о плечо») — сбоку не стенка дорисовки кофты рига (у девочки —
    «шея» во всю ширину головы, у мальчика — отвесные «плавники» у углов
    капюшона), а фон, как стоя. Остаётся: ткань не выше h_max px над верхом
    кофты, видимой во всём покое (под подбородком; к бокам — на нет,
    TRIM_NECK), и ниже плеча, продолженного под голову
    (`shoulder_line_under`: голова приподнялась или ушла вбок — под ней
    плечо, как стоя). Клинья и черты уже FIN_W px (по высоте — FIN_H) в
    плечевой полосе — долой, с полупрозрачной каймой."""
    from scipy import ndimage
    h_max = TRIM_UP if h_max is None else h_max
    hid, anyc = (np.asarray(Image.open(p).convert('L')) > 127 for p in idle_paths(hero))
    assert hid.shape == out.shape[:2], (hero, hid.shape)
    h, w = out.shape[:2]
    added = out[..., 3].astype(int) > base[..., 3].astype(int) + 2
    shoulders = np.zeros((h, w), bool)
    shoulders[:top_rows(hero)] = True

    def thin(m):                                  # уже FIN_W px по ширине или FIN_H по высоте
        wide = ndimage.binary_opening(m, structure=np.ones((1, FIN_W), bool))
        tall = ndimage.binary_opening(m, structure=np.ones((FIN_H, 1), bool))
        return m & ~(wide & tall)
    a = out[..., 3] > 127
    cut = added & shoulders & thin(a)              # черты остатка «плавника», видные и в покое
    seen = a & ~cut & ~anyc
    v = np.array([int(np.argmax(seen[:, x])) if seen[:, x].any() else -1 for x in range(w)])
    ax = SIT_BOX[0] + (np.arange(w) + 0.5) / UP
    up = h_max * (1 - _smooth((np.abs(ax - CENTRE_X) - TRIM_NECK[0]) / (TRIM_NECK[1] - TRIM_NECK[0])))
    line = shoulder_line_under(v, anyc, ax)
    hide = added & anyc
    for x in range(w):
        if v[x] < 0:
            continue
        top = int(min(v[x] - up[x], line[x] - SLOPE_GAP))
        if top > 0:
            cut[:top, x] |= hide[:top, x]
    for _ in range(FIN_PASSES):                    # что осталось узким клином
        more = added & shoulders & thin(a & ~cut) & ~cut
        if not more.any():
            break
        cut |= more
    ring = ndimage.binary_dilation(cut, iterations=FRINGE) & ~cut
    cut |= ring & added & (out[..., 3] < 200)      # полупрозрачная кайма срезанного
    res = out.copy()
    res[cut] = base[cut]
    return res


def compose(base, rig, hero):
    """Тело малыша с воротом рига: смесь, силуэт плеч, ткань под головой,
    без волосных щелей и без стенки сбоку от головы."""
    out = blend(base, rig, mask(hero, base.shape[:2]))
    out = shoulder_line(base, rig, out, hero)
    return trim_hidden(under_head(close_cracks(out, hero), hero), base, hero)


def apply(heroes=('boy', 'girl')):
    for hero in heroes:
        base_p, collar_p, out_p = paths(hero)
        base = np.asarray(Image.open(base_p).convert('RGBA'))
        rig = np.asarray(Image.open(collar_p).convert('RGBA'))
        assert base.shape == rig.shape, (hero, base.shape, rig.shape)
        out = compose(base, rig, hero)
        webp_asset.save(Image.fromarray(out, 'RGBA'), out_p)
        changed = int((np.abs(out.astype(int) - base.astype(int)).max(-1) > 2).sum())
        print(hero, 'ворот рига:', out_p, 'пикселей изменено', changed)


if __name__ == '__main__':
    if len(sys.argv) >= 4 and sys.argv[1] == 'patch':
        patch(sys.argv[2], sys.argv[3])
    elif len(sys.argv) >= 2 and sys.argv[1] == 'apply':
        apply(tuple(sys.argv[2:]) or ('boy', 'girl'))
    else:
        raise SystemExit(__doc__)
