"""Слой горшка (п. 26) из трёх проходов tool/bath3d/potty.py: A (с горшком),
B (без), alpha (только горшок и след дна). Цвет — A; тень — по следу дна на
полу (тёмная кромка вплотную + мягкая вокруг) и тень сцены A/B. Слой —
кадр 941 × 1672; в приложение — обрезка по рамке в webp
(assets/rooms/bath3d/potty_<герой>.webp, место — lib/game/bath_potty.dart).

    python3 tool/bath3d/potty_layer.py <A.png> <B.png> <alpha.png> <out.png>
"""
import sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

X0, Y0 = -0.02, 2.40          # место горшка, м (как в рендере)
RX, RY = 0.265 * 0.84, 0.215 * 0.84   # след дна на полу (ножка горшка)
A = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(float) / 255
B = np.asarray(Image.open(sys.argv[2]).convert('RGB')).astype(float) / 255
al = np.asarray(Image.open(sys.argv[3]).convert('RGBA')).astype(float)[..., 3] / 255


def lum(x):
    return x[..., 0] * 0.3 + x[..., 1] * 0.59 + x[..., 2] * 0.11


def project(x, y, z):
    return 480 + 1450 * x / y, 683 - 1450 * (z - 1.183) / y


inside = al > 0.98
g = 0.90 / np.percentile(lum(A)[inside], 97)
col = np.clip(A * g, 0, 1)

# след дна на полу — эллипс в перспективе
import json
from scipy.spatial import ConvexHull
ring = np.array(json.load(open(sys.argv[3] + '.foot.json'))['ring'])
ring = ring + [X0, Y0]
hull = ring[ConvexHull(ring).vertices]
pts = [project(x, y, 0.0) for x, y in hull]
fp = Image.new('L', (al.shape[1], al.shape[0]), 0)
ImageDraw.Draw(fp).polygon(pts, fill=255)
fp = np.asarray(fp).astype(float) / 255
# кромка вплотную к дну (контакт) и мягкая тень вокруг
contact = ndimage.gaussian_filter(fp, 2.2) * 0.62
soft = ndimage.gaussian_filter(ndimage.binary_dilation(fp > 0.5, iterations=4).astype(float), 9) * 0.22
# тень сцены (лампа, свет из окна) — отношение кадров с горшком и без
valid = lum(B) > 0.02
ratio = np.where(valid, lum(A) / np.maximum(lum(B), 1e-3), 1.0)
scene = np.where(valid, np.clip(1 - ratio, 0, 0.6), 0) * 0.6
# тень касания вплотную под видимым краем дна — только у следа на полу
near = ndimage.binary_dilation(fp > 0.5, iterations=10)
under = np.clip(ndimage.gaussian_filter(ndimage.shift(al, (2.5, 0), order=1), 1.7) - al, 0, 1)
under = np.clip(under * 1.6, 0, 1) * 0.5 * near
sh = 1 - (1 - contact) * (1 - soft) * (1 - scene) * (1 - under)
sh = sh * (1 - al)
alpha = al + sh * (1 - al)
rgb = np.where(alpha[..., None] > 1e-4, (col * al[..., None]) / np.maximum(alpha[..., None], 1e-4), 0)
out = np.dstack([np.clip(rgb, 0, 1) * 255, alpha * 255]).astype(np.uint8)
Image.fromarray(out, 'RGBA').save(sys.argv[4])
ys, xs = np.nonzero(al > 0.5)
print('усиление', round(g, 2), 'горшок x', xs.min(), xs.max(), 'низ', ys.max(),
      'след дна v', round(min(p[1] for p in pts)), round(max(p[1] for p in pts)))
