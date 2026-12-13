"""Вставка правки Higgsfield: совмещение по точкам, обратно — только полоса маски (мягко)."""
import sys
import numpy as np, cv2
from PIL import Image
gen, crop, mask_path, x0, y0, out = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5]), sys.argv[6]
c = np.array(Image.open(crop).convert('RGB'))
h, w = c.shape[:2]
g = np.array(Image.open(gen).convert('RGB').resize((w, h), Image.LANCZOS))
a = cv2.cvtColor(g, cv2.COLOR_RGB2GRAY); b = cv2.cvtColor(c, cv2.COLOR_RGB2GRAY)
orb = cv2.ORB_create(8000); k1, d1 = orb.detectAndCompute(a, None); k2, d2 = orb.detectAndCompute(b, None)
mm = cv2.BFMatcher(cv2.NORM_HAMMING).knnMatch(d1, d2, k=2)
good = [m for m, n in (x for x in mm if len(x) == 2) if m.distance < 0.8 * n.distance]
A = np.float32([k1[m.queryIdx].pt for m in good]); B = np.float32([k2[m.trainIdx].pt for m in good])
M, inl = cv2.estimateAffinePartial2D(A, B, method=cv2.RANSAC, ransacReprojThreshold=2.0)
print('matches', len(good), 'inliers', int(inl.sum()), 'scale', round(float(np.hypot(M[0, 0], M[1, 0])), 4), 'shift', np.round(M[:, 2], 2).tolist())
g2 = cv2.warpAffine(g, M, (w, h), flags=cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_REFLECT)
m = cv2.imread(mask_path, 0)[y0:y0 + h, x0:x0 + w].astype(np.float32) / 255
m = cv2.GaussianBlur(cv2.dilate(m, np.ones((3, 3), np.uint8)), (0, 0), 2.5)[..., None]
outside = m[..., 0] < 0.01
print('mean diff outside band (alignment check):', round(float(np.abs(g2.astype(int) - c.astype(int)).mean(-1)[outside].mean()), 2))
res = (g2 * m + c * (1 - m)).astype(np.uint8)
Image.fromarray(res).save(out)
np.save(out.replace('.png', '_m.npy'), m[..., 0])
