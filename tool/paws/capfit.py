# Замер осей плеча для лапок (docs/paws/plan.md, п. 1.2): наибольший круг
# шапки внутри «рукав ∪ капюшон/голова» у нынешней и у новой оси.
# Запуск: python3 tool/paws/capfit.py <папка, где лежат src_boy_v3/ и src_girl_v2/>
# (слои 1333×2000, как в assets_src/rive).
import sys, numpy as np
BASE = sys.argv[1] if len(sys.argv) > 1 else '..'
from PIL import Image
from scipy import ndimage as ndi
K, TX, TY = 0.6298, 85.9289, -149.3001
def a(src,n):
    try: return np.asarray(Image.open(f'{src}/{n}.png').convert('RGBA'))[...,3].astype(float)/255
    except FileNotFoundError: return np.zeros((2000,1333))
for bear, src, axes in (('boy',f'{BASE}/src_boy_v3',{'l':[(368,556),(358,548)],'r':[(656,556),(669,546)]}),
                        ('girl',f'{BASE}/src_girl_v2',{'l':[(368,556),(355,547)],'r':[(656,556),(670,546)]})):
    S={'l':a(src,'bear_sleeve_left')>0.5,'r':a(src,'bear_sleeve_right')>0.5}
    head = np.maximum.reduce([a(src,'bear_hood'), a(src,'bear_face'), a(src,'bear_hood_back')])>0.5
    vv, uu = np.mgrid[0:2000,0:1333]; wx, wy = K*uu+TX, K*vv+TY
    for s in 'lr':
        ok = S[s] | head
        for piv in axes[s]:
            d = np.hypot(wx-piv[0], wy-piv[1])
            # max R: disc fully inside ok (allow 0 px outside)
            bad = d[~ok]
            Rmax = bad.min()
            # largest inscribed circle centre in sleeve near pivot
            print(f'{bear} {s} axis {piv}: max cap radius inside sleeve∪hood/head = {Rmax:.1f} wu')
        # inscribed circle in sleeve-only near the root: distance transform restricted to region near old pivot
        dt = ndi.distance_transform_edt(ok)*K
        piv=axes[s][0]
        near = np.hypot(wx-piv[0], wy-piv[1])<35
        i = np.argmax(np.where(near, dt, 0)); y,x = np.unravel_index(i, dt.shape)
        print(f'   best centre within 35 wu of old axis: ({wx[y,x]:.0f},{wy[y,x]:.0f}) r={dt[y,x]:.1f}')
