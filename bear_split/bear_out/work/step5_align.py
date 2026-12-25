"""Шаг 5: привести части к холсту 1422x2223 и совместить с исходником (ORB + RANSAC, запасной — ECC)."""
import sys, os, json, glob
import numpy as np, cv2
from PIL import Image
W, H = 1422, 2223
src = np.array(Image.open('../bear_front.png').convert('RGBA'))
sg = cv2.cvtColor(src[..., :3], cv2.COLOR_RGB2GRAY); sa = src[..., 3]
orb = cv2.ORB_create(nfeatures=12000, scaleFactor=1.15, nlevels=10, edgeThreshold=15, patchSize=31, fastThreshold=8)
ks, ds = orb.detectAndCompute(sg, (sa > 128).astype(np.uint8) * 255)
names = sys.argv[1:] or [os.path.basename(p)[:-4] for p in sorted(glob.glob('raw/*.png'))]
res = json.load(open('work/align.json')) if os.path.exists('work/align.json') else {}
for n in names:
    im = Image.open(f'raw/{n}.png').convert('RGBA')
    if im.size != (W, H):
        im = im.resize((W, H), Image.LANCZOS)
    p = np.array(im); im.save(f'work/resized/{n}.png')
    pg = cv2.cvtColor(p[..., :3], cv2.COLOR_RGB2GRAY); pa = p[..., 3]
    kp, dp = orb.detectAndCompute(pg, (cv2.erode((pa > 200).astype(np.uint8), np.ones((5, 5))) * 255))
    M = None; info = {}
    if dp is not None and len(kp) > 20:
        bf = cv2.BFMatcher(cv2.NORM_HAMMING)
        mm = bf.knnMatch(dp, ds, k=2)
        good = [m for m, nn in (x for x in mm if len(x) == 2) if m.distance < 0.8 * nn.distance]
        if len(good) >= 12:
            A = np.float32([kp[m.queryIdx].pt for m in good]); B = np.float32([ks[m.trainIdx].pt for m in good])
            M, inl = cv2.estimateAffinePartial2D(A, B, method=cv2.RANSAC, ransacReprojThreshold=3.0, maxIters=20000, confidence=0.999)
            if M is not None:
                inl = int(inl.sum())
                s = float(np.hypot(M[0, 0], M[1, 0])); r = float(np.degrees(np.arctan2(M[1, 0], M[0, 0])))
                info = dict(method='orb', matches=len(good), inliers=inl, scale=round(s, 4), rot=round(r, 3), tx=round(float(M[0, 2]), 2), ty=round(float(M[1, 2]), 2))
                if inl < 12 or abs(s - 1) > 0.12 or abs(r) > 6:
                    info['rejected'] = True; M = None
    if M is None:
        info = dict(info, method='ecc_pending')
    else:
        out = cv2.warpAffine(p, M, (W, H), flags=cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))
        Image.fromarray(out).save(f'work/aligned/{n}.png')
        info['M'] = M.round(5).tolist()
    res[n] = info
    print(n, {k: v for k, v in info.items() if k != 'M'})
json.dump(res, open('work/align.json', 'w'), indent=1)
