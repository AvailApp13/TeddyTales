"""Раскадровка п. 36: кадры заказчика — «было», те же кадры с глазами из
нового рига — «стало» (сонный купол, ровный низ)."""
import json, math, subprocess, sys
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont

UP = '/root/.claude/uploads/80e45046-6c08-58de-a596-b9d2149c09f8/'
RW = '/tmp/claude-0/s/793529669649/scratchpad/riveweb/'
OUT = sys.argv[1]
RIV = sys.argv[2] if len(sys.argv) > 2 else 'riv/boy_new.riv'
FRAMES = {
    'Кухня': ('9bd6543c-image.jpg', [(525, 549, 1404, 1413), (611, 635, 1403, 1412)], (470, 1330, 690, 1470)),
    'Кровать': ('abf0891f-image.jpg', [(546, 564, 1321, 1326), (618, 635, 1316, 1321)], (500, 1262, 680, 1380)),
    'Ванная': ('d3ec03a6-image.jpg', [(486, 517, 1668, 1680), (597, 629, 1657, 1671)], (430, 1590, 690, 1750)),
}
# глаза рига в покое (мир): центры бусин, ширина бусины
BEADS = {'l': (457.0, 415.3), 'r': (567.2, 414.9)}
BEAD_W = 33.4
SS = 4

# сонный купол из рига — на прозрачном фоне по яркости
crop = [420, 395, 170, 50]
job = [{"riv": RIV, "artboard": "Bear_Boy", "anims": [["idle_life", 0.5, 1], ["mood_sleepy", 0.5, 1]],
        "crop": crop, "scale": SS * 2, "out": "story_eyes.png"}]
json.dump(job, open(RW + 'j_story.json', 'w'))
subprocess.run(['node', 'render.js', 'j_story.json'], cwd=RW, check=True, capture_output=True)
eyes = np.array(Image.open(RW + 'story_eyes.png').convert('RGB')).astype(float)
lum = eyes.mean(2)
alpha = np.clip((175 - lum) / (175 - 40), 0, 1)
rgba = np.dstack([eyes, alpha * 255]).astype(np.uint8)
eyes_img = Image.fromarray(rgba, 'RGBA')
k_rig = SS * 2  # пикселей картинки на единицу мира


def place(name):
    f, ev, box = FRAMES[name]
    img = Image.open(UP + f).convert('RGB')
    a = np.array(img)
    mask = np.zeros(a.shape[:2], np.uint8)
    for x0, x1, y0, y1 in ev:
        cv2.ellipse(mask, ((x0 + x1) // 2, (y0 + y1) // 2), ((x1 - x0) // 2 + 3, (y1 - y0) // 2 + 3), 0, 0, 360, 255, -1)
    clean = Image.fromarray(cv2.inpaint(a, mask, 5, cv2.INPAINT_TELEA)).convert('RGBA')
    (lx0, lx1, ly0, ly1), (rx0, rx1, ry0, ry1) = ev
    lc = ((lx0 + lx1) / 2, (ly0 + ly1) / 2)
    rc = ((rx0 + rx1) / 2, (ry0 + ry1) / 2)
    # масштаб кадра: ширина сонного глаза в кадре ≈ ширина бусины рига
    w_frame = ((lx1 - lx0) + (rx1 - rx0)) / 2
    s = w_frame / BEAD_W
    ang = math.degrees(math.atan2(rc[1] - lc[1], rc[0] - lc[0]))
    # низ глаза в кадре — по низу нынешнего глаза (как в макете Б)
    for (ex0, ex1, ey0, ey1), side in zip(ev, 'lr'):
        bx, by = BEADS[side]
        # кусок картинки рига вокруг этого глаза
        x0 = (bx - 22 - crop[0]) * k_rig; x1 = (bx + 22 - crop[0]) * k_rig
        y0 = (by - 8 - crop[1]) * k_rig; y1 = (by + 26 - crop[1]) * k_rig
        piece = eyes_img.crop((int(x0), int(y0), int(x1), int(y1)))
        scale = s / k_rig
        piece = piece.resize((max(1, int(piece.width * scale)), max(1, int(piece.height * scale))), Image.LANCZOS)
        piece = piece.rotate(-ang, resample=Image.BICUBIC, expand=False)
        # низ купола в куске: by+18 мира → (18+8)/(34) высоты
        base_y = ey1 + 0.5
        cx = (ex0 + ex1) / 2
        px = int(round(cx - piece.width / 2))
        py = int(round(base_y - piece.height * (26 / 34)))
        clean.alpha_composite(piece, (px, py))
    return img.crop(box), clean.convert('RGB').crop(box)


font = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-SemiBold.otf', 30)
small = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Regular.otf', 24)
title = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Bold.otf', 40)
cw = 760
rows = []
for n in FRAMES:
    was, now = place(n)
    was = was.resize((cw, int(was.height * cw / was.width)), Image.LANCZOS)
    now = now.resize((cw, int(now.height * cw / now.width)), Image.LANCZOS)
    rows.append((n, was, now))
H = 150 + sum(r[1].height + 60 for r in rows) + 40
W = 60 + 2 * (cw + 40)
sh = Image.new('RGB', (W, H), (236, 232, 226))
d = ImageDraw.Draw(sh)
d.text((40, 30), 'П. 36 — сонные глаза: ровный низ (вариант Б)', fill=(40, 34, 30), font=title)
d.text((40, 95), 'Было — ваш кадр из TestFlight', fill=(40, 34, 30), font=font)
d.text((40 + cw + 40, 95), 'Стало — глаз из нового рига на том же кадре', fill=(40, 34, 30), font=font)
y = 150
for n, was, now in rows:
    d.text((40, y), n, fill=(90, 82, 74), font=small)
    y += 35
    sh.paste(was, (40, y)); sh.paste(now, (40 + cw + 40, y))
    y += was.height + 25
sh.save(OUT, quality=90)
print(sh.size)
