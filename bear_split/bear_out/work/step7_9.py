"""Шаги 7–9: перекрытие туловища, сборка и сравнение с исходником, тест поворотов на дыры,
PSD (psd-tools), parts/*.png, parts.json с точками вращения."""
import json
import os

import cv2
import numpy as np
from PIL import Image, ImageDraw

W, H = 1422, 2223
os.makedirs('rig_test', exist_ok=True)
os.makedirs('parts', exist_ok=True)


def rgba(p):
    return np.array(Image.open(p).convert('RGBA')).astype(np.float32) / 255.0


def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


# исходник с поправками в Higgsfield (решение заказчика 13.12: пунктир по краю капюшона, рваный
# воротник, угол штанины); bear_front.png не меняется
SRC_PATH = '../bear_front_fixed.png' if os.path.exists('../bear_front_fixed.png') else '../bear_front.png'
SRC = rgba(SRC_PATH)
# снизу вверх, по группам (п. 8 задания)
GROUPS = [
    ('Body', ['leg_left', 'leg_right', 'torso', 'arm_left', 'arm_right']),
    ('Clothes_lower', ['shorts']),
    ('Clothes_upper', ['shirt', 'sleeve_left', 'sleeve_right']),
    ('Head', ['hood_back', 'ear_left', 'ear_right', 'head_base', 'eye_left', 'eye_right', 'nose', 'mouth']),
    ('Hood_front', ['hood_rim']),
]
SHADOWS = json.load(open('work/shadows.json')) if os.path.exists('work/shadows.json') else []
GROUPS = [(g, [x for n in names for x in ((['shadow_' + n] if 'shadow_' + n in SHADOWS else []) + [n])])
          for g, names in GROUPS]
ORDER = [n for _, g in GROUPS for n in g]
LY = {n: rgba(f'layers/{n}.png') for n in ORDER + ['head', 'bear_nude']}
REPORT = {}


def solid(n):
    return LY[n][..., 3] > 0.5


# --- перекрытие туловища (не меньше 15 % ширины руки, ноги, головы) ----------
def limb_axis(m):
    ys, xs = np.nonzero(m)
    pts = np.stack([xs, ys], 1).astype(np.float32)
    c = pts.mean(0)
    u, s, vt = np.linalg.svd(pts - c, full_matrices=False)
    ax = vt[0]
    proj_minor = (pts - c) @ vt[1]
    width = float(np.percentile(proj_minor, 98) - np.percentile(proj_minor, 2))
    return c, ax, vt[1], width


def overlap_depth(torso, part, axis):
    ov = torso & part
    if ov.sum() == 0:
        return 0.0, ov
    ys, xs = np.nonzero(ov)
    pr = np.stack([xs, ys], 1) @ axis
    return float(np.percentile(pr, 99) - np.percentile(pr, 1)), ov


def check_torso(torso_m):
    res = {}
    for n in ('arm_left', 'arm_right', 'leg_left', 'leg_right'):
        c, ax, mn, wdt = limb_axis(solid(n))
        d, _ = overlap_depth(torso_m, solid(n), ax)
        res[n] = dict(width=round(wdt, 1), overlap=round(d, 1), ratio=round(d / wdt, 3))
    hm = solid('head_base')
    xs = np.nonzero(hm.any(0))[0]
    wdt = float(xs.max() - xs.min())
    d, _ = overlap_depth(torso_m, hm, np.array([0.0, 1.0]))
    res['head_base'] = dict(width=round(wdt, 1), overlap=round(d, 1), ratio=round(d / wdt, 3))
    return res


t0 = check_torso(solid('torso'))
REPORT['torso_overlap_before'] = t0
print('torso overlap', t0)


def extend_torso(t0):
    """Где перекрытие меньше 15 %, туловище продолжается под часть: та же шерсть туловища,
    сдвинутая из его же тела (без размытия), край мягкий."""
    T = LY['torso'].copy()
    tm = T[..., 3] > 0.5
    add = np.zeros((H, W), bool)
    for n, r in t0.items():
        if r['ratio'] >= 0.15:
            continue
        need = 0.15 * r['width'] - r['overlap'] + 12
        pm = solid(n)
        if n == 'head_base':
            # шея: сплошная полоса от верха туловища вверх под голову, средняя треть ширины головы,
            # верх — дугой; до нужной глубины перекрытия (+12 px запаса)
            xs = np.nonzero(pm.any(0))[0]; x0, x1 = xs.min(), xs.max()
            cx = (x0 + x1) / 2; half = (x1 - x0) * 0.33
            head_bot = np.nonzero(pm.any(1))[0].max()
            y_goal = head_bot - 0.15 * r['width'] - 12
            for x in range(int(cx - half), int(cx + half) + 1):
                col = np.nonzero(tm[:, x])[0]
                if not len(col):
                    continue
                t = (x - cx) / half
                y0 = int(y_goal + 60 * (1 - np.sqrt(max(0.0, 1 - t * t))))
                if y0 < col.min():
                    add[y0:col.min() + 2, x] = True
            add &= ~tm
        else:
            c, ax, mn, wdt = limb_axis(pm)
            # конец части, ближний к туловищу
            ys, xs = np.nonzero(pm)
            pts = np.stack([xs, ys], 1).astype(np.float32)
            tc = np.array(np.nonzero(tm)[::-1]).mean(1)
            pr = (pts - c) @ ax
            end = c + ax * (pr.max() if np.dot(ax, tc - c) > 0 else pr.min())
            m = np.zeros((H, W), np.uint8)
            cv2.circle(m, (int(end[0]), int(end[1])), int(wdt * 0.45), 1, -1)
            m &= cv2.dilate(pm.astype(np.uint8), disk(int(need)))
            add |= m.astype(bool) & ~tm
    if not add.any():
        return False
    # текстура: та же шерсть туловища, сдвинутая целым куском (без полос и размытия)
    region = cv2.dilate(add.astype(np.uint8), disk(3)).astype(bool)
    ys, xs = np.nonzero(region)
    fill = np.zeros((H, W, 4), np.float32)
    tc = np.array(np.nonzero(tm)[::-1]).mean(1)
    for d in range(60, 900, 20):
        v = tc - np.array([xs.mean(), ys.mean()])
        v = v / (np.linalg.norm(v) + 1e-6) * d
        sy = np.clip((ys + v[1]).astype(int), 0, H - 1); sx = np.clip((xs + v[0]).astype(int), 0, W - 1)
        if (T[sy, sx, 3] > 0.97).mean() > 0.995:
            break
    fill[ys, xs] = T[sy, sx]
    REPORT['torso_extension_texture_shift'] = [round(float(v[0]), 1), round(float(v[1]), 1)]
    a_add = cv2.GaussianBlur(add.astype(np.float32), (0, 0), 1.0)
    # мягкий стык: в 14 px внутри прежнего туловища шерсть плавно переходит в сдвинутую копию
    din = cv2.distanceTransform((~add).astype(np.uint8), cv2.DIST_L2, 5)
    blend = tm & (din <= 14)
    ys2, xs2 = np.nonzero(blend | region)
    sy2 = np.clip((ys2 + v[1]).astype(int), 0, H - 1); sx2 = np.clip((xs2 + v[0]).astype(int), 0, W - 1)
    fill[ys2, xs2] = T[sy2, sx2]
    wgt = np.where(add, 1.0, np.where(blend, 1 - din / 14.0, 0.0))[..., None]
    T[..., :3] = wgt * fill[..., :3] + (1 - wgt) * T[..., :3]
    T[..., 3] = np.maximum(T[..., 3], a_add)
    LY['torso'] = T
    Image.fromarray(np.clip(T * 255 + .5, 0, 255).astype(np.uint8)).save('layers/torso.png')
    REPORT['torso_extended_px'] = int(add.sum())
    return True


if extend_torso(t0):
    REPORT['torso_overlap_after'] = check_torso(solid('torso'))
    print('torso overlap after', REPORT['torso_overlap_after'])


# --- сборка и сравнение -------------------------------------------------------
def over(dst, src):
    a = src[..., 3:4]
    out = dst.copy()
    out[..., :3] = src[..., :3] * a + dst[..., :3] * dst[..., 3:4] * (1 - a)
    out[..., 3:4] = a + dst[..., 3:4] * (1 - a)
    nz = out[..., 3:4] > 1e-6
    out[..., :3] = np.where(nz, out[..., :3] / np.maximum(out[..., 3:4], 1e-6), 0)
    return out


def compose(layers, xf=None):
    out = np.zeros((H, W, 4), np.float32)
    for n in ORDER:
        L = layers[n]
        key = n[len('shadow_'):] if n.startswith('shadow_') else n
        if xf and key in xf:
            L = cv2.warpAffine(L, xf[key], (W, H), flags=cv2.INTER_LINEAR, borderValue=(0, 0, 0, 0))
        if n.startswith('shadow_'):                       # обрезка по тому, что под тенью
            L = L.copy(); L[..., 3] *= out[..., 3]
        out = over(out, L)
    return out


comp = compose(LY)
pm = lambda im: im[..., :3] * im[..., 3:4]
diff = np.abs(pm(comp) - pm(SRC)).max(-1)
inside = SRC[..., 3] > 0.02
REPORT['compare'] = dict(mean_abs_diff_255=round(float(diff[inside].mean() * 255), 3),
                         p99_diff_255=round(float(np.percentile(diff[inside], 99) * 255), 2),
                         px_diff_over_8=int((diff > 8 / 255).sum()),
                         alpha_mean_abs_diff=round(float(np.abs(comp[..., 3] - SRC[..., 3]).mean()), 5))
print('compare', REPORT['compare'])


def on_bg(im, bg=(255, 255, 255)):
    b = np.array(bg, np.float32) / 255
    return (np.clip(im[..., :3] * im[..., 3:4] + b * (1 - im[..., 3:4]), 0, 1) * 255).astype(np.uint8)


dvis = np.clip(diff * 8, 0, 1)
dimg = (np.dstack([dvis, dvis * 0.2, dvis * 0.2]) * 255).astype(np.uint8)
dimg[~inside] = (dimg[~inside] * 0 + 30).astype(np.uint8)
row = np.concatenate([on_bg(SRC), on_bg(comp), dimg], 1)
cv = Image.fromarray(row)
d = ImageDraw.Draw(cv)
for i, t in enumerate(['source', 'assembled layers', 'difference x8']):
    d.text((20 + i * W, 20), t, fill=(0, 0, 0) if i < 2 else (255, 255, 255))
cv.resize((cv.size[0] // 2, cv.size[1] // 2), Image.LANCZOS).save('preview_compare.png')

# --- родители и точки вращения ----------------------------------------------
PARENT = {'leg_left': 'torso', 'leg_right': 'torso', 'arm_left': 'torso', 'arm_right': 'torso',
          'shorts': 'torso', 'shirt': 'torso', 'sleeve_left': 'arm_left', 'sleeve_right': 'arm_right',
          'head_base': 'torso', 'hood_back': 'head_base', 'hood_rim': 'head_base', 'ear_left': 'head_base',
          'ear_right': 'head_base', 'eye_left': 'head_base', 'eye_right': 'head_base', 'nose': 'head_base',
          'mouth': 'head_base', 'torso': None, 'head': 'torso', 'bear_nude': None}
PIVOT_KIND = {'leg_left': 'hip', 'leg_right': 'hip', 'arm_left': 'shoulder', 'arm_right': 'shoulder',
              'head_base': 'neck', 'head': 'neck', 'ear_left': 'ear_base', 'ear_right': 'ear_base',
              'hood_back': 'neck', 'hood_rim': 'neck', 'sleeve_left': 'shoulder', 'sleeve_right': 'shoulder',
              'shirt': 'torso_center', 'shorts': 'torso_center', 'torso': 'hips_center'}


def pivot(n):
    p = PARENT.get(n)
    m = LY[n][..., 3] > 0.5
    if p is None:
        ys, xs = np.nonzero(m)
        if n == 'torso':                                      # центр таза: середина низа
            return float(xs.mean()), float(np.percentile(ys, 85)), 'bottom_center'
        return float(xs.mean()), float(ys.mean()), 'center'
    if PIVOT_KIND.get(n) in ('neck',):
        # голова и капюшон вращаются вокруг шеи — та же точка, что у головы
        hm = LY['head_base'][..., 3] > 0.5
        ov = hm & (LY['torso'][..., 3] > 0.5)
        if ov.sum() > 200:
            ys, xs = np.nonzero(ov)
            return float(xs.mean()), float(ys.mean()), 'overlap_center'
        ys, xs = np.nonzero(hm)
        return float(xs.mean()), float(ys.max()), 'head_bottom'
    pmask = LY[p][..., 3] > 0.5
    ov = m & pmask
    if ov.sum() > 200:
        ys, xs = np.nonzero(ov)
        return float(xs.mean()), float(ys.mean()), 'overlap_center'
    ys, xs = np.nonzero(m)
    return float(xs.mean()), float(ys.mean()), 'center'


for _sh in SHADOWS:
    PARENT[_sh] = _sh[len('shadow_'):]
    PIVOT_KIND[_sh] = 'follows_' + _sh[len('shadow_'):]
PIV = {n: (pivot(n) if not n.startswith('shadow_') else None) for n in ORDER + ['head', 'bear_nude']}
for _sh in SHADOWS:
    _x, _y, _ = PIV[_sh[len('shadow_'):]]
    PIV[_sh] = (_x, _y, 'same_as_' + _sh[len('shadow_'):])

# --- тест поворотов -----------------------------------------------------------
HEAD_SET = ['hood_back', 'ear_left', 'ear_right', 'head_base', 'eye_left', 'eye_right', 'nose', 'mouth', 'hood_rim']


def rot(n, ang):
    x, y, _ = PIV[n]
    return cv2.getRotationMatrix2D((x, y), ang, 1.0)


def scale_y(n, k):
    x, y, _ = PIV[n]
    return np.float32([[1, 0, 0], [0, k, y * (1 - k)]])


def shift(dx, dy):
    return np.float32([[1, 0, dx], [0, 1, dy]])


def combo(*xfs):
    """Последовательные аффинные преобразования для разных частей (без пересечений ключей)."""
    out = {}
    for xf in xfs:
        out.update(xf)
    return out


def arms(a):
    return {'arm_left': rot('arm_left', a), 'arm_right': rot('arm_right', a),
            'sleeve_left': rot('arm_left', a), 'sleeve_right': rot('arm_right', a)}


def head(a):
    return {n: rot('head_base', a) for n in HEAD_SET}


def legs(a):
    return {'leg_left': rot('leg_left', a), 'leg_right': rot('leg_right', a)}


def mat3(M):
    return np.vstack([M, [0, 0, 1]])


def hood_lag(a, base=0):
    """Голова повёрнута на base, капюшон отстаёт: ещё a градусов вокруг шеи."""
    hb = rot('head_base', base)
    lag = cv2.getRotationMatrix2D((PIV['head_base'][0], PIV['head_base'][1]), a, 1.0)
    out = {n: hb for n in HEAD_SET}
    out['hood_back'] = (mat3(lag) @ mat3(hb))[:2]
    out['hood_rim'] = (mat3(lag) @ mat3(hb))[:2]
    return out


def ears(a):
    return {'ear_left': rot('ear_left', a), 'ear_right': rot('ear_right', -a)}


def breath(k=1.02):
    """Вдох: туловище и кофта растягиваются вверх от таза, голова, руки и рукава поднимаются."""
    hy = PIV['torso'][1]
    out = {'torso': scale_y('torso', k), 'shirt': np.float32([[1, 0, 0], [0, k, hy * (1 - k)]])}
    for n in HEAD_SET:
        out[n] = shift(0, (PIV['head_base'][1] - hy) * (k - 1))
    for n, pv in (('arm_left', 'arm_left'), ('arm_right', 'arm_right'), ('sleeve_left', 'arm_left'), ('sleeve_right', 'arm_right')):
        out[n] = shift(0, (PIV[pv][1] - hy) * (k - 1))
    return out


TESTS = {
    # по заданию
    'arms_minus60': arms(-60), 'arms_plus30': arms(30),
    'head_minus12': head(-12), 'head_plus12': head(12),
    'legs_minus15': legs(-15), 'legs_plus15': legs(15),
    # расширенная проверка
    'ext_arms_minus90': arms(-90), 'ext_arms_plus45': arms(45),
    'ext_head_minus20': head(-20), 'ext_head_plus20': head(20),
    'ext_legs_minus25': legs(-25), 'ext_legs_plus25': legs(25),
    'ext_ears_15': ears(15), 'ext_ears_minus15': ears(-15),
    'ext_hood_lag_plus5': hood_lag(5, 10), 'ext_hood_lag_minus5': hood_lag(-5, -10),
    'ext_breath': breath(1.02),
    'ext_combo': combo(arms(-40), legs(10), hood_lag(4, 8)),
}


def holes(img):
    m = (img[..., 3] > 0.5).astype(np.uint8)
    ff = m.copy(); mk = np.zeros((H + 2, W + 2), np.uint8)
    cv2.floodFill(ff, mk, (0, 0), 1)
    enclosed = (ff == 0)                                  # прозрачное, со всех сторон окружённое мишкой
    n, lab, st, _ = cv2.connectedComponentsWithStats(enclosed.astype(np.uint8), 8)
    big = [int(st[i, 4]) for i in range(1, n) if st[i, 4] >= 4]
    filled = (m | enclosed).astype(np.uint8)
    interior = cv2.erode(filled, disk(4)).astype(bool)
    body = SRC[..., 3] > 0.5                              # в покое здесь был мишка
    enclosed &= body                                      # просвет между ногами и т. п. — не дыра
    big = [int(s) for s in cv2.connectedComponentsWithStats(enclosed.astype(np.uint8), 8)[2][1:, 4] if s >= 4]
    semi = interior & (img[..., 3] < 0.9) & (SRC[..., 3] > 0.97)   # полупрозрачная щель внутри мишки
    return enclosed, big, semi


REPORT['rig_test'] = {}
e0, b0, s0 = holes(comp)
REPORT['rig_test']['rest'] = dict(enclosed_px=int(e0.sum()), holes=len(b0), semi_seam_px=int(s0.sum()))
for name, xf in TESTS.items():
    im = compose(LY, xf)
    enc, big, semi = holes(im)
    m_ = (im[..., 3] > 0.5).astype(np.uint8)
    ff_ = m_.copy(); mk_ = np.zeros((H + 2, W + 2), np.uint8); cv2.floodFill(ff_, mk_, (0, 0), 1)
    inter_ = cv2.erode(m_ | (ff_ == 0), disk(17)).astype(bool)        # без пушистой кромки меха по контуру
    hair = inter_ & (im[..., 3] < 0.97) & (comp[..., 3] >= 0.97)       # волосяные щели: в покое тут не было
    REPORT['rig_test'][name] = dict(enclosed_px=int(enc.sum()), holes=len(big), largest=max(big) if big else 0,
                                    semi_seam_px=int(semi.sum()), hairline_px=int(hair.sum()))
    vis = on_bg(im, (60, 60, 60)).copy()
    vis[enc] = (255, 0, 0)
    vis[semi & ~enc] = (255, 120, 0)
    for n in xf:
        x, y, _ = PIV[n]
        cv2.circle(vis, (int(x), int(y)), 8, (0, 255, 0), -1)
    Image.fromarray(vis).save(f'rig_test/{name}.png')
    print(name, REPORT['rig_test'][name])

# --- parts/*.png и parts.json ------------------------------------------------
PARTS = []
z = 0
for gname, names in GROUPS:
    for n in names:
        a = LY[n]
        ys, xs = np.nonzero(a[..., 3] > 0.004)
        x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
        Image.fromarray(np.clip(a[y0:y1, x0:x1] * 255 + .5, 0, 255).astype(np.uint8)).save(f'parts/{n}.png')
        px, py, how = PIV[n]
        PARTS.append(dict(name=n, file=f'parts/{n}.png', group=gname, x=x0, y=y0, width=x1 - x0, height=y1 - y0,
                          z_order=z, parent=PARENT.get(n), pivot_x=round(px, 1), pivot_y=round(py, 1),
                          pivot_kind=PIVOT_KIND.get(n, 'center'), pivot_rule=how, visible=True,
                          **({'note': 'contact shadow / fuzz of ' + n[len('shadow_'):] + ' on the part below: '
                              'bind to ' + n[len('shadow_'):] + ', clip to the parts below it (or fade out when it moves away)'}
                             if n.startswith('shadow_') else {})))
        z += 1
for n, grp in (('head', 'Head'), ('bear_nude', 'Reference')):
    a = LY[n]
    ys, xs = np.nonzero(a[..., 3] > 0.004)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    Image.fromarray(np.clip(a[y0:y1, x0:x1] * 255 + .5, 0, 255).astype(np.uint8)).save(f'parts/{n}.png')
    px, py, how = PIV[n]
    PARTS.append(dict(name=n, file=f'parts/{n}.png', group=grp, x=x0, y=y0, width=x1 - x0, height=y1 - y0,
                      z_order=None, parent=PARENT.get(n), pivot_x=round(px, 1), pivot_y=round(py, 1),
                      pivot_kind=PIVOT_KIND.get(n, 'center'), pivot_rule=how, visible=False))
# верх капюшона — точка для покачивания конуса
hb = LY['hood_back'][..., 3] > 0.5
ys, xs = np.nonzero(hb)
tip_y = ys.min(); tip_x = float(xs[ys == tip_y].mean())
meta = dict(canvas=dict(width=W, height=H), source='bear_front.png',
            left_right='left/right — as seen by the viewer (viewer\'s left = smaller x)',
            coordinates='pixels of the 1422x2223 canvas, origin top-left, y down',
            z_order='0 = bottom; hidden spares have z_order null',
            hood_tip=dict(x=round(tip_x, 1), y=int(tip_y), note='top of the hood cone, for a secondary sway pivot'),
            parts=PARTS)
json.dump(meta, open('parts.json', 'w'), indent=1, ensure_ascii=False)

# --- PSD ---------------------------------------------------------------------
from psd_tools import PSDImage                       # noqa: E402
from psd_tools.api.layers import Group, PixelLayer   # noqa: E402

psd = PSDImage.new('RGBA', (W, H), color=(0, 0, 0, 0), depth=8)


def add_layer(parent, n, visible=True):
    a = np.clip(LY[n] * 255 + .5, 0, 255).astype(np.uint8)
    ys, xs = np.nonzero(a[..., 3] > 0)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    lay = PixelLayer.frompil(Image.fromarray(a[y0:y1, x0:x1]), psd, n, y0, x0)
    lay.visible = visible
    parent.append(lay)
    return lay


ref = Group.new(psd, 'Reference', open_folder=False)
add_layer(ref, 'bear_nude', visible=False)
ref.visible = True
for gname, names in GROUPS:
    g = Group.new(psd, gname)
    for n in names:
        add_layer(g, n)
    if gname == 'Head':
        hl = add_layer(g, 'head', visible=False)
        g.remove(hl); g.insert(0, hl)                    # запасная голова с лицом — внизу группы, скрыта
psd.save('bear_parts.psd')
chk = PSDImage.open('bear_parts.psd')
REPORT['psd_layers'] = [(l.parent.name if l.parent is not chk else '', l.name, l.is_visible()) for l in chk.descendants()
                        if not l.is_group()]
REPORT['pivots'] = {n: [round(v[0], 1), round(v[1], 1), v[2]] for n, v in PIV.items()}
json.dump(REPORT, open('work/report.json', 'w'), indent=1, ensure_ascii=False, default=str)
print('psd', [l.name for l in chk.descendants()])
