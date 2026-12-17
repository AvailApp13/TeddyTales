"""Лист замечаний к нарезке: в покое | при повороте, проблемные места обведены красным."""
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
exec(open('/tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/seams.py').read().split("crops = {")[0])
F = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
FB = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
ft = ImageFont.truetype(FB, 34); fd = ImageFont.truetype(F, 25); fl = ImageFont.truetype(FB, 24)
REST = comp({})
FR = {k: comp(v) for k, v in T.items()}

def crack(im):
    m = (im[..., 3] > 0.5).astype(np.uint8)
    ff = m.copy(); mk = np.zeros((H + 2, W + 2), np.uint8); cv2.floodFill(ff, mk, (0, 0), 1)
    inter = cv2.erode(m | (ff == 0), np.ones((7, 7), np.uint8)).astype(bool)
    return inter & (im[..., 3] < 0.97)
RC = crack(REST)

def view(im, box, scale, mark_cracks=False):
    x0, y0, x1, y1 = box
    v = onbg(im)[y0:y1, x0:x1].copy()
    if mark_cracks:
        c = crack(im) & ~cv2.dilate(RC.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
        c = cv2.dilate(c.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)[y0:y1, x0:x1]
        v[c] = (255, 30, 30)
    p = Image.fromarray(v)
    return p.resize((int(p.size[0] * scale), int(p.size[1] * scale)), Image.LANCZOS)

def layer_view(name, box, scale):
    a = np.array(Image.open(f'layers/{name}.png').convert('RGBA')).astype(np.float32) / 255
    x0, y0, x1, y1 = box
    chk = np.zeros((y1 - y0, x1 - x0, 3), np.float32)
    yy, xx = np.mgrid[0:y1 - y0, 0:x1 - x0]
    chk[:] = np.where((((yy // 24) + (xx // 24)) % 2)[..., None] == 0, 0.86, 0.72)
    s = a[y0:y1, x0:x1]
    v = (s[..., :3] * s[..., 3:4] + chk * (1 - s[..., 3:4])) * 255
    p = Image.fromarray(v.astype(np.uint8))
    return p.resize((int(p.size[0] * scale), int(p.size[1] * scale)), Image.LANCZOS)

def wrap(text, font, width, d):
    out, line = [], ''
    for w in text.split(' '):
        t = (line + ' ' + w).strip()
        if d.textlength(t, font=font) > width:
            out.append(line); line = w
        else:
            line = t
    out.append(line)
    return out

def panel(num, title, imgs, labels, ellipses, text, width=1500):
    """imgs: список картинок; ellipses: {индекс картинки: [(x0,y0,x1,y1) в пикселях картинки]}"""
    gap = 24
    h_img = max(i.size[1] for i in imgs)
    tmp = ImageDraw.Draw(Image.new('RGB', (10, 10)))
    lines = wrap(text, fd, width - 60, tmp)
    H_ = 70 + 34 + h_img + 20 + len(lines) * 34 + 30
    P = Image.new('RGB', (width, H_), (250, 248, 245))
    d = ImageDraw.Draw(P)
    d.rectangle([0, 0, width - 1, H_ - 1], outline=(200, 195, 190), width=2)
    d.ellipse([24, 16, 72, 64], fill=(210, 30, 30)); d.text((48, 40), str(num), font=ft, fill='white', anchor='mm')
    d.text((88, 20), title, font=ft, fill=(30, 30, 30))
    total = sum(i.size[0] for i in imgs) + gap * (len(imgs) - 1)
    x = (width - total) // 2; y = 104
    for k, (im, lab) in enumerate(zip(imgs, labels)):
        d.text((x, 74), lab, font=fl, fill=(90, 90, 90))
        P.paste(im, (x, y))
        for (ex0, ey0, ex1, ey1) in ellipses.get(k, []):
            for t in range(4):
                d.ellipse([x + ex0 - t, y + ey0 - t, x + ex1 + t, y + ey1 + t], outline=(230, 20, 20))
        x += im.size[0] + gap
    ty = y + h_img + 20
    for ln in lines:
        d.text((30, ty), ln, font=fd, fill=(40, 40, 40)); ty += 34
    return P

panels = []
# 1. линия на стыке капюшона
b = (250, 400, 760, 760); s = 0.92
panels.append(panel(1, 'Тонкая линия поперёк капюшона при повороте головы',
    [view(REST, b, s), view(FR['head+12'], b, s), view(FR['head+12'], b, s, True)],
    ['в покое', 'голова +12°', 'то же, щели красным'],
    {1: [(14, 40, 470, 160)], 2: [(14, 40, 470, 160)]},
    'Передний край капюшона и задняя часть только касаются друг друга, нахлёста нет. При любом повороте на стыке '
    'появляется полупрозрачная линия толщиной 1 px — она видна как тёмная «трещина». Хочу исправить: задняя часть '
    'капюшона целиком лежит под передним краем.'))
# 2. рваный край у подбородка
b = (380, 1020, 1050, 1290); s = 1.05
panels.append(panel(2, 'Рваный край низа капюшона у подбородка',
    [view(REST, b, s), view(FR['head+12'], b, s)],
    ['в покое', 'голова +12°'],
    {1: [(10, 90, 700, 280)]},
    'Там, где в покое капюшон закрыт кофтой или головой, я обрезал его по границе цвета — точка за точкой, '
    'поэтому край неровный. При повороте головы этот край выходит наружу и выглядит рваным, с пятнами. '
    'Хочу исправить: сгладить границы между частями (в покое картинка не изменится — по обе стороны границы '
    'остаются точные пиксели исходника).'))
# 3. тень шорт на стопе
b = (250, 1780, 1150, 2223); s = 0.82
panels.append(panel(3, 'Подгиб шорт на стопе и просвет в шагу при повороте ног',
    [view(REST, b, s), view(FR['legs+15'], b, s)],
    ['в покое', 'ноги +15°'],
    {1: [(135, 140, 425, 245), (350, 20, 435, 215)]},
    'Слева: в слой ноги попал край подгиба шорт со строчкой и тень от него — при повороте они едут поперёк стопы. '
    'Справа: в шортах в шагу вырезана полоска (в покое там видна нога) — при повороте через неё просвечивает мех. '
    'Хочу исправить: подгиб и тень — в шорты мягкой кромкой, на стопе чистый мех из генерации; шорты в шагу '
    'целые, нога под ними.'))
# 4. рукав отходит от плеча
b = (20, 1040, 560, 1480); s = 1.0
panels.append(panel(4, 'Рукав отходит от плеча кофты, у манжеты линия',
    [view(REST, b, s), view(FR['arms-60'], b, s)],
    ['в покое', 'руки −60°'],
    {1: [(280, 160, 540, 440), (95, 40, 175, 260)]},
    'В тесте рука и рукав поворачиваются целиком, без изгиба: верх рукава с прямым срезом отходит от кофты, '
    'под ним видна пройма кофты. Это ожидаемо без сетки — в Rive рукав должен гнуться (задача рига, сообщаю '
    'заранее). У манжеты между кистью и рукавом тонкая тёмная линия — её исправлю нахлёстом.'))
# 5. правый рукав: прямой край и точки
b = (880, 1120, 1300, 1480); s = 1.15
panels.append(panel(5, 'Прямой срез и тёмные точки на повёрнутом рукаве',
    [view(REST, b, s), view(FR['arms-60'], b, s)],
    ['в покое', 'руки −60°'],
    {1: [(180, 110, 300, 230), (270, 60, 340, 420)]},
    'Правый рукав, повёрнутый внутрь, показывает прямой вертикальный край и тёмные точки — это места, где рукав '
    'был обрезан под соседней частью. Хочу исправить тем же: нахлёст и ровные края.'))
sheet1 = panels

# скрытые места (в покое не видно)
P2 = []
P2.append(panel(6, 'Голова без лица: на месте носа — выпуклая мордочка',
    [layer_view('head_base', (420, 820, 1010, 1180), 1.1)], ['слой head_base'],
    {0: [(250, 160, 420, 330)]},
    'Нарисовала модель, когда убирала глаза, нос и рот. В покое закрыто носом. Видно, только если нос сдвинуть '
    'или спрятать. Можно оставить, можно заменить ровным мехом.'))
P2.append(panel(7, 'Туловище: стык под шеей и голубая полоса внизу',
    [layer_view('torso', (330, 1040, 1100, 1840), 0.7)], ['слой torso'],
    {0: [(60, 0, 490, 90), (150, 480, 440, 560)]},
    'Под шеей — продолжение туловища, которое я достроил (копия его же меха): виден слабый стык. Внизу — '
    'голубая полоска, её нарисовала модель. Оба места всегда закрыты головой, кофтой и шортами.'))
P2.append(panel(8, 'Ноги: угловатый верх бедра',
    [layer_view('leg_left', (280, 1490, 760, 2190), 0.6), layer_view('leg_right', (700, 1490, 1180, 2190), 0.6)],
    ['слой leg_left', 'слой leg_right'],
    {0: [(5, 0, 280, 120)], 1: [(0, 0, 280, 120)]},
    'Верх бёдер получился угловатым блоком (модель нарисовала ноги одним куском с плоским верхом, я разрезал '
    'и скруглил углы). Закрыто шортами; при больших углах ног углы могут выглянуть.'))
d = np.abs(REST[..., :3] * REST[..., 3:4] - SRC[..., :3] * SRC[..., 3:4]).max(-1)
dv = np.clip(d * 8, 0, 1)
x0, y0, x1, y1 = 500, 820, 920, 1130
dimg = Image.fromarray((np.dstack([dv, dv * 0.15, dv * 0.15])[y0:y1, x0:x1] * 255).astype(np.uint8)).resize((588, 434))
P2.append(panel(9, 'Тонкие кольца вокруг глаз, носа и рта (мелочь)',
    [view(REST, (x0, y0, x1, y1), 1.4), dimg], ['сборка в покое', 'разница с исходником ×8'],
    {},
    'Мягкая кромка глаз и носа лежит на дорисованном мехе, а не на настоящем — отличие от исходника до 3–8 '
    'из 255, глазом почти не видно. Править не обязательно.'))

def stack(ps, path):
    Wd = max(p.size[0] for p in ps); Ht = sum(p.size[1] for p in ps) + 20 * (len(ps) + 1)
    S = Image.new('RGB', (Wd + 40, Ht), (235, 232, 228)); y = 20
    for p in ps:
        S.paste(p, (20, y)); y += p.size[1] + 20
    S.save(path)
stack(sheet1, 'review/review_1_motion.png')
stack(P2, 'review/review_2_hidden.png')
print('ok')
