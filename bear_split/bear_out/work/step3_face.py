"""Шаг 3: глаза, нос и рот — прямо из исходника, по маскам цвета."""
from PIL import Image
import numpy as np, cv2, os
OUT = 'bear_out/layers'; os.makedirs(OUT, exist_ok=True)
src = np.array(Image.open('bear_front.png').convert('RGBA')).astype(np.float32)
H, W = src.shape[:2]
rgb, a = src[..., :3], src[..., 3]
lum = rgb.mean(-1)
dark = ((lum < 70) & (a > 200)).astype(np.uint8)
n, lab, st, cen = cv2.connectedComponentsWithStats(dark, 8)
def comp_at(x, y):
    return lab == lab[y, x]
def fill(m):
    m = m.astype(np.uint8)
    ff = m.copy(); h, w = m.shape
    mask = np.zeros((h + 2, w + 2), np.uint8)
    cv2.floodFill(ff, mask, (0, 0), 1)
    return (m | (1 - ff)).astype(bool)
k = lambda r: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))
def layer(core, name, ring=4):
    core = fill(core)
    near = cv2.dilate(core.astype(np.uint8), k(ring)).astype(bool)
    far = cv2.dilate(core.astype(np.uint8), k(ring + 10)).astype(bool) & ~cv2.dilate(core.astype(np.uint8), k(ring + 4)).astype(bool)
    F = np.median(rgb[far & (a > 250)], axis=0)            # мех вокруг
    Fl = F.mean()
    Cl = np.median(lum[core])
    al = np.clip((Fl - lum) / max(Fl - Cl, 1), 0, 1)
    al[core] = 1.0
    al[~near] = 0
    al = cv2.GaussianBlur(al, (3, 3), 0.6) * near           # мягкий край ~1 px
    al[core] = 1.0
    C = rgb.copy()
    m = (al > 0.02) & ~core
    C[m] = np.clip((rgb[m] - (1 - al[m, None]) * F) / al[m, None], 0, 255)
    out = np.zeros((H, W, 4), np.uint8)
    out[..., :3] = np.clip(C, 0, 255).astype(np.uint8)
    out[..., 3] = (al * 255).round().astype(np.uint8)
    out[out[..., 3] == 0, :3] = 0
    Image.fromarray(out).save(f'{OUT}/{name}.png')
    ys, xs = np.nonzero(out[..., 3]); print(name, 'bbox', xs.min(), ys.min(), xs.max(), ys.max(), 'fur', F.round())
    return out
# левая/правая — с точки зрения зрителя
eye_l = comp_at(585, 893)  # левый по кадру глаз
eye_r = comp_at(836, 892)
print('eye comps', lab[893, 585], lab[892, 836])
nm = lab == lab[990, 700]
rows = np.arange(H)[:, None]
nose = nm & (rows <= 1036)
mouth = nm & (rows > 1036)
layer(eye_l, 'eye_left'); layer(eye_r, 'eye_right')
layer(nose, 'nose'); layer(mouth, 'mouth', ring=3)
