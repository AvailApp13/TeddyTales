"""Макет: сонные глаза с ровным низом на кадрах заказчика (17.12)."""
import math
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter

UP = '/root/.claude/uploads/80e45046-6c08-58de-a596-b9d2149c09f8/'
OUT = '/tmp/claude-0/s/793529669649/scratchpad/eyes/'
# кадр: файл, глаза (x0,x1,y0,y1), рамка лица для показа
FRAMES = {
    'Кухня': ('9bd6543c-image.jpg', [(525, 549, 1404, 1413), (611, 635, 1403, 1412)], (470, 1340, 690, 1470)),
    'Кровать': ('abf0891f-image.jpg', [(546, 564, 1321, 1326), (618, 635, 1316, 1321)], (500, 1270, 680, 1380)),
    'Ванная': ('d3ec03a6-image.jpg', [(486, 517, 1668, 1680), (597, 629, 1657, 1671)], (430, 1600, 690, 1750)),
}
SS = 8  # сглаживание краёв


def erase(img, eyes):
    a = np.array(img)
    mask = np.zeros(a.shape[:2], np.uint8)
    for x0, x1, y0, y1 in eyes:
        cv2.ellipse(mask, ((x0 + x1) // 2, (y0 + y1) // 2), ((x1 - x0) // 2 + 3, (y1 - y0) // 2 + 3), 0, 0, 360, 255, -1)
    a = cv2.inpaint(a, mask, 5, cv2.INPAINT_TELEA)
    return Image.fromarray(a)


def eye_layer(size, cx, cy, w, h, angle, color):
    """Купол: верх — дуга, низ — прямая линия (по наклону головы)."""
    W, H = size
    big = Image.new('L', (W * SS, H * SS), 0)
    d = ImageDraw.Draw(big)
    pts = []
    n = 48
    for i in range(n + 1):
        t = math.pi * i / n  # 0..pi: верхняя половина эллипса
        x = -math.cos(t) * w / 2
        y = -math.sin(t) * h
        pts.append((x, y))
    ca, sa = math.cos(angle), math.sin(angle)
    poly = [((cx + x * ca - y * sa) * SS, (cy + x * sa + y * ca) * SS) for x, y in pts]
    d.polygon(poly, fill=255)
    m = big.resize((W, H), Image.LANCZOS)
    col = Image.new('RGBA', (W, H), color + (255,))
    col.putalpha(m)
    # блик — маленькая точка в верхней части купола
    hl = Image.new('L', (W * SS, H * SS), 0)
    dh = ImageDraw.Draw(hl)
    hx, hy = w * 0.16, -h * 0.62
    px, py = cx + hx * ca - hy * sa, cy + hx * sa + hy * ca
    r = max(0.9, w * 0.07)
    dh.ellipse(((px - r) * SS, (py - r) * SS, (px + r) * SS, (py + r) * SS), fill=230)
    hl = hl.resize((W, H), Image.LANCZOS)
    white = Image.new('RGBA', (W, H), (255, 255, 255, 255))
    white.putalpha(hl)
    return col, white


def render(name, openness):
    f, eyes, box = FRAMES[name]
    img = Image.open(UP + f).convert('RGB')
    a = np.array(img).astype(int)
    # цвет глаза — с самого глаза
    x0, x1, y0, y1 = eyes[0]
    patch = a[y0:y1, x0:x1].reshape(-1, 3)
    color = tuple(int(v) for v in np.median(patch[patch.sum(1) < 200], axis=0))
    (lx0, lx1, ly0, ly1), (rx0, rx1, ry0, ry1) = eyes
    angle = math.atan2(((ry0 + ry1) - (ly0 + ly1)) / 2, ((rx0 + rx1) - (lx0 + lx1)) / 2)
    clean = erase(img, eyes).convert('RGBA')
    for ex0, ex1, ey0, ey1 in eyes:
        w = ex1 - ex0
        h_now = ey1 - ey0
        h = h_now * openness
        cx = (ex0 + ex1) / 2
        base = (ey0 + ey1) / 2 + h_now * 0.5  # ровный низ — по нижнему краю нынешнего глаза
        col, white = eye_layer(clean.size, cx, base, w, h, angle, color)
        clean = Image.alpha_composite(clean, col)
        clean = Image.alpha_composite(clean, white)
    return clean.convert('RGB').crop(box)


def diagram(openness, label):
    W, H = 420, 230
    im = Image.new('RGB', (W, H), (233, 215, 190))
    col, white = eye_layer((W, H), W / 2, 165, 300, 116 * openness, 0.0, (26, 18, 16))
    im = Image.alpha_composite(im.convert('RGBA'), col)
    im = Image.alpha_composite(im, white).convert('RGB')
    d = ImageDraw.Draw(im)
    d.line((40, 168, 380, 168), fill=(214, 64, 64), width=3)
    return im


if __name__ == '__main__':
    font = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-SemiBold.otf', 30) if __import__('os').path.exists('/usr/share/fonts/opentype/inter/Inter-SemiBold.otf') else ImageFont.load_default()
    small = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Regular.otf', 24) if __import__('os').path.exists('/usr/share/fonts/opentype/inter/Inter-Regular.otf') else ImageFont.load_default()
    variants = [(1.0, 'А — как сейчас открыт, низ ровный'), (1.45, 'Б — чуть больше приоткрыт, низ ровный')]
    cell_w = 760
    rows = []
    for name in FRAMES:
        cells = []
        for op, _ in variants:
            c = render(name, op)
            c = c.resize((cell_w, int(c.height * cell_w / c.width)), Image.LANCZOS)
            cells.append(c)
        rows.append((name, cells))
    head_h = 330
    H = 120 + head_h + sum(r[1][0].height + 70 for r in rows) + 60
    W = 60 + 2 * (cell_w + 40)
    sheet = Image.new('RGB', (W, H), (236, 232, 226))
    d = ImageDraw.Draw(sheet)
    title = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Bold.otf', 40)
    d.text((40, 30), 'Сонные глаза: нижний край ровный, прямой линией', fill=(40, 34, 30), font=title)
    y = 110
    for i, (op, lab) in enumerate(variants):
        x = 40 + i * (cell_w + 40)
        d.text((x, y), lab, fill=(40, 34, 30), font=font)
        dg = diagram(op, lab)
        sheet.paste(dg, (x, y + 45))
        d.text((x + 440, y + 90), 'красная линия —\nровный низ глаза', fill=(150, 60, 60), font=small)
    y += head_h
    for name, cells in rows:
        d.text((40, y), name, fill=(40, 34, 30), font=font)
        y += 45
        for i, c in enumerate(cells):
            sheet.paste(c, (40 + i * (cell_w + 40), y))
        y += cells[0].height + 25
    d.text((40, y + 5), 'Только сонные глаза (низкий «Сон», дрёма). Ширина и место глаза — прежние; бровей нет. Глаза «^ ^» (смех, купание) не меняются.', fill=(90, 82, 74), font=small)
    sheet.save(OUT + 'sleepy_eyes_mock.jpg', quality=90)
    print(sheet.size)
