"""Раскадровка с размерной сеткой: кто куда заходит и что чем закрыто.

Заказчик 01.12: «сделал раскадровку и наложил на неё сетку размерную, увидел,
кто где что за что заходит». Кадры — из настоящего приложения (ux.py),
сетка — в точках экрана (CSS px), подписи координат по краям, поверх — рамки
«нельзя закрывать» (лапа, лента эмоций, кнопки, кольца) из узлов доступности
страницы.

    import grid
    grid.overlay('кадр.png', 'кадр_сетка.png', dpr=2, zones=zones)
    grid.sheet('папка_съёмки', 'лист.jpg', times=[0, 150, 300, 600], dpr=2)

Запуск с недоверенными картинками: python3 -I.
"""
import json
import os

from PIL import Image, ImageDraw, ImageFont

_FONTS = ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
          '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf']


def _font(size):
    for p in _FONTS:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def overlay(src, out=None, dpr=2, step=50, bold=100, origin=(0, 0), zones=None, title=None, draw_grid=True):
    """Сетка поверх кадра. step/bold — шаг тонких и жирных линий в точках экрана;
    origin — координаты левого верхнего угла кадра на экране (если кадр вырезан);
    zones — [(имя, x, y, w, h, цвет)] в точках экрана. Возвращает картинку."""
    im = (Image.open(src) if isinstance(src, str) else src).convert('RGBA')
    w, h = im.size
    lay = Image.new('RGBA', im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    f = _font(max(10, int(9 * dpr)))
    ox, oy = origin
    x = (step - ox % step) % step if draw_grid else w
    while x * dpr < w:
        gx = int(round(x * dpr))
        val = int(round(x + ox))
        strong = val % bold == 0
        d.line([(gx, 0), (gx, h)], fill=(255, 255, 255, 150 if strong else 70), width=1)
        d.line([(gx + 1, 0), (gx + 1, h)], fill=(0, 0, 0, 110 if strong else 40), width=1)
        if strong:
            d.rectangle([gx + 2, 2, gx + 2 + int(26 * dpr * 0.5) + 14, 2 + int(11 * dpr)], fill=(0, 0, 0, 150))
            d.text((gx + 4, 2), str(val), font=f, fill=(255, 255, 120, 255))
        x += step
    y = (step - oy % step) % step if draw_grid else h
    while y * dpr < h:
        gy = int(round(y * dpr))
        val = int(round(y + oy))
        strong = val % bold == 0
        d.line([(0, gy), (w, gy)], fill=(255, 255, 255, 150 if strong else 70), width=1)
        d.line([(0, gy + 1), (w, gy + 1)], fill=(0, 0, 0, 110 if strong else 40), width=1)
        if strong:
            d.rectangle([2, gy + 2, 2 + int(26 * dpr * 0.5) + 14, gy + 2 + int(11 * dpr)], fill=(0, 0, 0, 150))
            d.text((4, gy + 2), str(val), font=f, fill=(120, 255, 255, 255))
        y += step
    for z in zones or []:
        name, zx, zy, zw, zh = z[:5]
        col = z[5] if len(z) > 5 else (255, 60, 60)
        r = [int((zx - ox) * dpr), int((zy - oy) * dpr), int((zx - ox + zw) * dpr), int((zy - oy + zh) * dpr)]
        d.rectangle(r, outline=col + (255,), width=max(2, int(dpr)))
        d.rectangle([r[0], r[1], r[0] + int(len(name) * 5.6 * dpr) + 8, r[1] + int(11 * dpr)], fill=col + (200,))
        d.text((r[0] + 3, r[1]), name, font=f, fill=(255, 255, 255, 255))
    if title:
        ft = _font(int(11 * dpr))
        d.rectangle([0, h - int(15 * dpr), w, h], fill=(0, 0, 0, 170))
        d.text((6, h - int(14 * dpr)), title, font=ft, fill=(255, 255, 255, 255))
    res = Image.alpha_composite(im, lay).convert('RGB')
    if out:
        res.save(out, quality=90)
    return res


def zones_from_nodes(nodes, want=None):
    """Рамки «нельзя закрывать» из узлов страницы (ux.UX.nodes()).

    want — {подстрока подписи: (имя, цвет)}; по умолчанию лапа («Главная»),
    кольца ухода, кнопки комнаты и плитки ленты эмоций (общей рамкой)."""
    want = want or {
        'Главная': ('лапа', (255, 60, 60)),
        'Home': ('лапа', (255, 60, 60)),
        '首页': ('лапа', (255, 60, 60)),
        'Показать уход': ('кольца', (255, 160, 0)),
        'Свернуть уход': ('кольца', (255, 160, 0)),
        'Show care': ('кольца', (255, 160, 0)),
        'Hide care': ('кольца', (255, 160, 0)),
        'Искупаться': ('кнопка', (60, 160, 255)),
        'Горшок': ('кнопка', (60, 160, 255)),
        'В туалет': ('кнопка', (60, 160, 255)),
        'Подгузник': ('кнопка', (60, 160, 255)),
        'Бутылочка': ('кнопка', (60, 160, 255)),
        'Готовые блюда': ('кнопка', (60, 160, 255)),
        'Приготовить': ('кнопка', (60, 160, 255)),
        'Уложить спать': ('кнопка', (60, 160, 255)),
        'Разбудить': ('кнопка', (60, 160, 255)),
    }
    out = []
    tiles = []
    for n in nodes:
        t = (n.get('label') or n.get('text') or '')
        if n.get('role') != 'button':
            continue
        first = t.split('\n')[0].strip()
        if first.isdigit() or first in ('Мальчик', 'Девочка', 'Подрос', 'Подросла') \
                or first in ('Малыш', 'Ребёнок', 'Новорождённый'):
            tiles.append(n)
            continue
        for key, (name, col) in want.items():
            if t.startswith(key):
                out.append((name, n['x'], n['y'], n['w'], n['h'], col))
                break
    if tiles:
        x0 = min(n['x'] for n in tiles); y0 = min(n['y'] for n in tiles)
        x1 = max(n['x'] + n['w'] for n in tiles); y1 = max(n['y'] + n['h'] for n in tiles)
        out.append(('лента', max(0, x0), y0, x1 - max(0, x0), y1 - y0, (200, 60, 255)))
    return out


def sheet(folder, out, times=None, every=None, cols=4, cell_w=393, dpr=None, step=50, bold=100,
          zones=None, title=None, crop=None):
    """Лист кадров съёмки стенда с сеткой.

    times — список моментов (мс от действия) — берётся ближайший кадр; или every — каждый N-й кадр.
    crop — (x, y, w, h) в точках экрана: вырезать область (сетка сохранит настоящие координаты)."""
    meta = json.load(open(os.path.join(folder, 'meta.json'), encoding='utf-8'))
    frames = meta['frames']
    dpr = dpr or meta.get('dpr', 2)
    css = meta.get('clip_css') or meta.get('css') or [0, 0, 0, 0]
    base = (css[0], css[1])
    if times is not None:
        pick = [min(frames, key=lambda fr: abs(fr['t_rel_ms'] - t)) for t in times]
    else:
        pick = frames[::(every or 3)]
    cells = []
    for fr in pick:
        im = Image.open(os.path.join(folder, fr['file'])).convert('RGB')
        org = base
        if crop:
            cx, cy, cw, ch = crop
            box = [int((cx - base[0]) * dpr), int((cy - base[1]) * dpr),
                   int((cx - base[0] + cw) * dpr), int((cy - base[1] + ch) * dpr)]
            im = im.crop(box)
            org = (cx, cy)
        g = overlay(im, dpr=dpr, step=step, bold=bold, origin=org, zones=zones,
                    title='кадр %d · %+.0f мс' % (fr['i'], fr['t_rel_ms']))
        k = cell_w / g.width
        cells.append(g.resize((cell_w, int(g.height * k)), Image.LANCZOS))
    if not cells:
        raise ValueError('нет кадров')
    ch = max(c.height for c in cells)
    rows = (len(cells) + cols - 1) // cols
    head = 34 if title else 0
    page = Image.new('RGB', (cols * (cell_w + 6) + 6, head + rows * (ch + 6) + 6), (18, 18, 20))
    if title:
        ImageDraw.Draw(page).text((8, 6), title, font=_font(18), fill=(235, 235, 235))
    for i, c in enumerate(cells):
        page.paste(c, (6 + (i % cols) * (cell_w + 6), head + 6 + (i // cols) * (ch + 6)))
    page.save(out, quality=88)
    return out
