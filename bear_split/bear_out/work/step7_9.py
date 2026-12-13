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


SRC = rgba('../bear_front.png')
# снизу вверх, по группам (п. 8 задания)
GROUPS = [
    ('Body', ['leg_left', 'leg_right', 'torso', 'arm_left', 'arm_right']),
    ('Clothes_lower', ['shorts']),
    ('Clothes_upper', ['shirt', 'sleeve_left', 'sleeve_right']),
    ('Head', ['hood_back', 'ear_left', 'ear_right', 'head_base', 'eye_left', 'eye_right', 'nose', 'mouth']),
    ('Hood_front', ['hood_rim']),
]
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
    newa = np.maximum(T[..., 3], a_add)
    w = (a_add > T[..., 3])[..., None]
    T[..., :3] = np.where(w, fill[..., :3], T[..., :3])
    T[..., 3] = newa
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
        if xf and n in xf:
            M = xf[n]
            L = cv2.warpAffine(L, M, (W, H), flags=cv2.INTER_LINEAR, borderValue=(0, 0, 0, 0))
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


PIV = {n: pivot(n) for n in ORDER + ['head', 'bear_nude']}

# --- тест поворотов -----------------------------------------------------------
HEAD_SET = ['hood_back', 'ear_left', 'ear_right', 'head_base', 'eye_left', 'eye_right', 'nose', 'mouth', 'hood_rim']


def rot(n, ang):
    x, y, _ = PIV[n]
    return cv2.getRotationMatrix2D((x, y), ang, 1.0)


TESTS = {
    'arms_minus60': {'arm_left': rot('arm_left', -60), 'arm_right': rot('arm_right', -60),
                     'sleeve_left': rot('arm_left', -60), 'sleeve_right': rot('arm_right', -60)},
    'arms_plus30': {'arm_left': rot('arm_left', 30), 'arm_right': rot('arm_right', 30),
                    'sleeve_left': rot('arm_left', 30), 'sleeve_right': rot('arm_right', 30)},
    'head_minus12': {n: rot('head_base', -12) for n in HEAD_SET},
    'head_plus12': {n: rot('head_base', 12) for n in HEAD_SET},
    'legs_minus15': {'leg_left': rot('leg_left', -15), 'leg_right': rot('leg_right', -15)},
    'legs_plus15': {'leg_left': rot('leg_left', 15), 'leg_right': rot('leg_right', 15)},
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
    REPORT['rig_test'][name] = dict(enclosed_px=int(enc.sum()), holes=len(big), largest=max(big) if big else 0,
                                    semi_seam_px=int(semi.sum()))
    vis = on_bg(im, (60, 60, 60)).copy()
    vis[enc] = (255, 0, 0)
    vis[semi & ~enc] = (255, 120, 0)
    for n in xf:
        x, y, _ = PIV[n]
        cv2.circle(vis, (int(x), int(y)), 8, (0, 255, 0), -1)
    Image.fromarray(vis).resize((W // 2, H // 2), Image.LANCZOS).save(f'rig_test/{name}.png')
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
                          pivot_kind=PIVOT_KIND.get(n, 'center'), pivot_rule=how, visible=True))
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
