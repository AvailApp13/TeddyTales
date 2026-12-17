import json, sys
import numpy as np, cv2
from PIL import Image
exec(open('work/step7_9.py').read().split("# --- parts/*.png")[0].split("REPORT['rig_test'] = {}")[0])
names = sys.argv[1:]
for name in names:
    im = compose(LY, TESTS[name])
    m_ = (im[..., 3] > 0.5).astype(np.uint8)
    ff_ = m_.copy(); mk_ = np.zeros((H + 2, W + 2), np.uint8); cv2.floodFill(ff_, mk_, (0, 0), 1)
    inter_ = cv2.erode(m_ | (ff_ == 0), np.ones((7, 7), np.uint8)).astype(bool)
    hair = inter_ & (im[..., 3] < 0.97) & (comp[..., 3] >= 0.97)
    vis = on_bg(im, (60, 60, 60)).copy()
    hv = cv2.dilate(hair.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
    vis[hv] = (255, 0, 0)
    ys, xs = np.nonzero(hair)
    print(name, int(hair.sum()), 'alpha of hair px: median', round(float(np.median(im[..., 3][hair])), 3) if hair.any() else '-')
    Image.fromarray(vis).resize((W // 2, H // 2), Image.LANCZOS).save(f'/tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/hair_{name}.png')
