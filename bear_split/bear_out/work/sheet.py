import sys, glob, os
from PIL import Image, ImageDraw
import numpy as np
files = sys.argv[2:]; out = sys.argv[1]
th = 520
tiles = []
for p in files:
    im = Image.open(p).convert('RGBA')
    A = np.array(im)[..., 3]
    print(os.path.basename(p), im.size, 'alpha>0:', (A > 0).mean().round(3), 'alpha>200:', (A > 200).mean().round(3), 'semi(10..245):', ((A > 10) & (A < 245)).mean().round(3))
    bg = Image.new('RGBA', im.size, (255, 0, 255, 255)); bg.alpha_composite(im)
    w = int(im.size[0] * th / im.size[1]); t = bg.convert('RGB').resize((w, th))
    d = ImageDraw.Draw(t); d.text((6, 6), os.path.basename(p)[:18], fill=(0, 0, 0))
    tiles.append(t)
W = sum(t.size[0] for t in tiles) + 6 * len(tiles)
S = Image.new('RGB', (W, th), 'white'); x = 0
for t in tiles: S.paste(t, (x, 0)); x += t.size[0] + 6
S.save(out)
