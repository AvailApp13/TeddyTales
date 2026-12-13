"""Раскадровка «было / стало»: те же пять мест и те же движения — прежняя нарезка (из коммита b82357c)
и нынешняя."""
import json
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
W, H = 1422, 2223
OLD = '/tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/old_cut'


def load(meta_path, parts_dir, layers_dir=None):
    meta = json.load(open(meta_path))
    order = [p['name'] for p in sorted([p for p in meta['parts'] if p['visible']], key=lambda p: p['z_order'])]
    piv = {p['name']: (p['pivot_x'], p['pivot_y']) for p in meta['parts']}
    ly = {}
    for p in meta['parts']:
        if not p['visible']:
            continue
        if layers_dir:
            ly[p['name']] = np.array(Image.open(f"{layers_dir}/{p['name']}.png").convert('RGBA')).astype(np.float32) / 255
        else:
            a = np.zeros((H, W, 4), np.float32)
            im = np.array(Image.open(f"{parts_dir}/{p['name']}.png").convert('RGBA')).astype(np.float32) / 255
            a[p['y']:p['y'] + im.shape[0], p['x']:p['x'] + im.shape[1]] = im
            ly[p['name']] = a
    return order, piv, ly


def over(d, s):
    a = s[..., 3:4]; o = d.copy()
    o[..., :3] = s[..., :3] * a + d[..., :3] * d[..., 3:4] * (1 - a)
    o[..., 3:4] = a + d[..., 3:4] * (1 - a)
    o[..., :3] = np.where(o[..., 3:4] > 1e-6, o[..., :3] / np.maximum(o[..., 3:4], 1e-6), 0)
    return o


HEAD = ['hood_back', 'ear_left', 'ear_right', 'head_base', 'eye_left', 'eye_right', 'nose', 'mouth', 'hood_rim']


def frame(order, piv, ly, test):
    rot = lambda n, a: cv2.getRotationMatrix2D(piv[n], a, 1.0)
    if test == 'head+12':
        xf = {n: rot('head_base', 12) for n in HEAD}
    elif test == 'legs+15':
        xf = {'leg_left': rot('leg_left', 15), 'leg_right': rot('leg_right', 15)}
    else:
        xf = {'arm_left': rot('arm_left', -60), 'arm_right': rot('arm_right', -60),
              'sleeve_left': rot('arm_left', -60), 'sleeve_right': rot('arm_right', -60)}
    o = np.zeros((H, W, 4), np.float32)
    for n in order:
        L = ly[n]
        key = n[len('shadow_'):] if n.startswith('shadow_') else n
        if key in xf:
            L = cv2.warpAffine(L, xf[key], (W, H), flags=cv2.INTER_LINEAR, borderValue=(0, 0, 0, 0))
        if n.startswith('shadow_'):                       # тень — по тому, что под ней
            L = L.copy(); L[..., 3] *= o[..., 3]
        o = over(o, L)
    b = np.array([70, 70, 70], np.float32) / 255
    return (np.clip(o[..., :3] * o[..., 3:4] + b * (1 - o[..., 3:4]), 0, 1) * 255).astype(np.uint8)


old = load(f'{OLD}/parts.json', f'{OLD}/parts')
new = load('parts.json', 'parts', 'layers')
F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 30)
Fs = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 24)
ROWS = [
    (1, 'Стык капюшона', 'head+12', 'голова +12°', (250, 400, 760, 760), 1.25,
     'было: тёмная «трещина» поперёк капюшона · стало: линии нет'),
    (2, 'Низ капюшона у подбородка', 'head+12', 'голова +12°', (380, 1020, 1050, 1290), 1.0,
     'было: рваный край с пятнами · стало: ровный край, чёрточки на воротнике убраны'),
    (3, 'Шорты и стопы', 'legs+15', 'ноги +15°', (250, 1780, 1150, 2223), 0.75,
     'было: подгиб шорт со строчкой едет по стопе · стало: по стопе ничего не едет'),
    (4, 'Рукав и манжета', 'arms-60', 'руки −60°', (20, 1040, 560, 1480), 1.2,
     'было: линия у манжеты · стало: линии нет'),
    (5, 'Повёрнутый правый рукав', 'arms-60', 'руки −60°', (880, 1120, 1300, 1480), 1.45,
     'было: прямой срез и тёмные точки · стало: ?'),
]
cache = {}
panels = []
for num, title, test, tl, box, s, note in ROWS:
    for tag, cut in (('old', old), ('new', new)):
        if (tag, test) not in cache:
            cache[(tag, test)] = frame(*cut, test)
    x0, y0, x1, y1 = box
    a = Image.fromarray(cache[('old', test)][y0:y1, x0:x1]); b = Image.fromarray(cache[('new', test)][y0:y1, x0:x1])
    a = a.resize((int(a.size[0] * s), int(a.size[1] * s)), Image.LANCZOS); b = b.resize(a.size, Image.LANCZOS)
    w = a.size[0] * 2 + 24 + 40; h = a.size[1] + 150
    P = Image.new('RGB', (max(w, 1300), h), (250, 248, 245)); d = ImageDraw.Draw(P)
    d.ellipse([20, 14, 64, 58], fill=(210, 30, 30)); d.text((42, 36), str(num), font=F, fill='white', anchor='mm')
    d.text((80, 18), f'{title} — {tl}', font=F, fill=(30, 30, 30))
    x = (P.size[0] - (a.size[0] * 2 + 24)) // 2
    d.text((x, 66), 'БЫЛО', font=F, fill=(190, 30, 30)); d.text((x + a.size[0] + 24, 66), 'СТАЛО', font=F, fill=(30, 140, 60))
    P.paste(a, (x, 104)); P.paste(b, (x + a.size[0] + 24, 104))
    d.text((24, 104 + a.size[1] + 12), note, font=Fs, fill=(50, 50, 50))
    panels.append(P)
Wd = max(p.size[0] for p in panels); Ht = sum(p.size[1] for p in panels) + 20 * (len(panels) + 1)
S = Image.new('RGB', (Wd + 40, Ht), (235, 232, 228)); y = 20
for p in panels:
    S.paste(p, (20, y)); y += p.size[1] + 20
S.save('review/before_after_motion.png'); print(S.size)
