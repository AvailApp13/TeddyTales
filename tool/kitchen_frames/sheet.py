"""Листы раскадровки из кадров `shoot.py`.

    python3 tool/kitchen_frames/sheet.py overview <папка сценария> <лист.jpg> [шаг]
    python3 tool/kitchen_frames/sheet.py zoom <папка сценария> <лист.jpg> <кадр,…> [вид]
    python3 tool/kitchen_frames/sheet.py pair <было> <стало> <лист.jpg> <кадр,…> [вид]
    python3 tool/kitchen_frames/sheet.py grid <лист.png> <заголовок> <строки.json>
    python3 tool/kitchen_frames/sheet.py pairs <было> <стало> <лист.png> <заголовок> <сценарий:кадр,…> [вид] [×]
    python3 tool/kitchen_frames/sheet.py strip <было> <стало> <лист.png> <заголовок> <сценарий,…> [шаг] [вид]

overview — все кадры сценария (каждый [шаг]-й), голова и тело над столом;
zoom — выбранные кадры крупно: капюшон слева, посередине, справа (×2);
pair — те же кадры «было» и «стало» рядом, крупно (×2), слева / середина /
справа. strip — раскадровка: на каждый сценарий две строки, «было» и
«стало», кадры через [шаг] (по умолчанию 3 — 0,3 с), ×0,5, весь мишка над
столом (PNG 256 цветов — обзор). pairs — то же по нескольким сценариям (папки видов «было» и
«стало»), одной широкой рамкой низа капюшона с плечами (WIDE). grid — таблица кадров: строки.json — [[подпись строки, [[подпись,
путь кадра, рамка x0,y0,x1,y1 | null], …]], …] (сравнение мальчик / девочка). Подпись — сценарий, номер кадра и время. Вид — child | baby (у
малыша голова ниже и мельче, рамки капюшона свои).
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'

# рамки в кадре снимка (начало — (120, 560) кадра кухни): всё, капюшон
# слева, посередине (под подбородком), справа
BOXES = {
    'child': {'all': (60, 0, 640, 500), 'left': (110, 250, 290, 470),
              'mid': (230, 290, 470, 470), 'right': (410, 250, 590, 470)},
    'baby': {'all': (100, 120, 600, 500), 'left': (150, 300, 310, 470),
             'mid': (240, 340, 460, 470), 'right': (390, 300, 550, 470)},
}


# низ капюшона с плечами одной рамкой — слева, посередине и справа сразу
WIDE = {'child': (100, 235, 600, 470), 'baby': (130, 290, 570, 470)}


def font(size):
    try:
        return ImageFont.truetype(FONT, size)
    except OSError:
        return ImageFont.load_default()


def meta(d):
    with open(os.path.join(d, 'meta.json'), encoding='utf-8') as f:
        return json.load(f)


def label(im, text, size=16):
    dr = ImageDraw.Draw(im)
    dr.rectangle((0, 0, im.width, size + 6), fill=(0, 0, 0))
    dr.text((4, 2), text, fill=(255, 255, 255), font=font(size))
    return im


def overview(d, out, step=2, kind='child'):
    m = meta(d)
    box = BOXES[kind]['all']
    tiles = []
    for fr in m['frames'][::step]:
        im = Image.open(os.path.join(d, 'f%04d.jpg' % fr['i'])).crop(box)
        im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS)
        tiles.append(label(im, f"{fr['i']} · {fr['t']:.1f} с", 13))
    cols = 8
    w, h = tiles[0].size
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new('RGB', (w * cols, h * rows + 30), 'white')
    ImageDraw.Draw(sheet).text((6, 6), f"{m['hero']} · {m['look']} · {m['scenario']} · каждые "
                               f"{step / m['fps']:.1f} с", fill=(0, 0, 0), font=font(18))
    for k, t in enumerate(tiles):
        sheet.paste(t, ((k % cols) * w, 30 + (k // cols) * h))
    sheet.save(out, quality=90)


def strip(path, kind, zoom=2):
    """Один кадр: три крупных куска капюшона рядом."""
    im = Image.open(path)
    parts = []
    for key in ('left', 'mid', 'right'):
        p = im.crop(BOXES[kind][key])
        parts.append(p.resize((p.width * zoom, p.height * zoom), Image.LANCZOS))
    w = sum(p.width for p in parts) + 8 * (len(parts) - 1)
    out = Image.new('RGB', (w, parts[0].height), 'white')
    x = 0
    for p in parts:
        out.paste(p, (x, 0))
        x += p.width + 8
    return out


def zoom(d, out, frames, kind='child'):
    m = meta(d)
    rows = []
    for i in frames:
        fr = m['frames'][i]
        rows.append(label(strip(os.path.join(d, 'f%04d.jpg' % i), kind),
                          f"{m['hero']} · {m['scenario']} · кадр {i} · {fr['t']:.1f} с"))
    w = max(r.width for r in rows)
    sheet = Image.new('RGB', (w, sum(r.height + 6 for r in rows)), 'white')
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height + 6
    sheet.save(out, quality=90)


def pair(before, after, out, frames, kind='child'):
    mb, ma = meta(before), meta(after)
    rows = []
    for i in frames:
        b = label(strip(os.path.join(before, 'f%04d.jpg' % i), kind),
                  f"БЫЛО · {mb['hero']} · {mb['scenario']} · кадр {i} · {mb['frames'][i]['t']:.1f} с")
        a = label(strip(os.path.join(after, 'f%04d.jpg' % i), kind),
                  f"СТАЛО · {ma['hero']} · {ma['scenario']} · кадр {i} · {ma['frames'][i]['t']:.1f} с")
        row = Image.new('RGB', (b.width + a.width + 16, b.height), (90, 90, 90))
        row.paste(b, (0, 0))
        row.paste(a, (b.width + 16, 0))
        rows.append(row)
    w = max(r.width for r in rows)
    sheet = Image.new('RGB', (w, sum(r.height + 6 for r in rows)), 'white')
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height + 6
    sheet.save(out, quality=90)


def pairs(before, after, out, title, items, kind='child', zoom=2.0):
    box = WIDE[kind]
    rows = []
    for item in items:
        sc, i = item.rsplit(':', 1)
        i = int(i)
        side = []
        for tag, root in (('БЫЛО', before), ('СТАЛО', after)):
            m = meta(os.path.join(root, sc))
            im = Image.open(os.path.join(root, sc, 'f%04d.jpg' % i)).crop(box)
            im = im.resize((int(im.width * zoom), int(im.height * zoom)), Image.LANCZOS)
            side.append(label(im, f"{tag} · {sc} · кадр {i} · {m['frames'][i]['t']:.1f} с", 17))
        row = Image.new('RGB', (side[0].width * 2 + 16, side[0].height), (90, 90, 90))
        row.paste(side[0], (0, 0))
        row.paste(side[1], (side[0].width + 16, 0))
        rows.append(row)
    w = rows[0].width
    sheet = Image.new('RGB', (w, 40 + sum(r.height + 8 for r in rows)), 'white')
    ImageDraw.Draw(sheet).text((8, 8), title, fill=(0, 0, 0), font=font(20))
    y = 40
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height + 8
    sheet.save(out, optimize=True)


def strip_sheet(before, after, out, title, scenarios, step=3, kind='child'):
    box = BOXES[kind]['all']
    rows = []
    for sc in scenarios:
        for tag, root in (('было', before), ('стало', after)):
            m = meta(os.path.join(root, sc))
            tiles = []
            # не шире 16 кадров: длинный сценарий — реже (шаг кратен 3 —
            # кадры, где снят и слой тела)
            k = max(step, -(-len(m['frames']) // 16 // 3) * 3)
            for fr in m['frames'][::k]:
                im = Image.open(os.path.join(root, sc, 'f%04d.jpg' % fr['i'])).crop(box)
                im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS)
                tiles.append(label(im, f"{fr['t']:.1f} с", 12))
            rows.append((f'{sc}\n{tag}\nшаг {k / m["fps"]:.1f} с', tiles))
    cw, ch = rows[0][1][0].size
    ncol = max(len(t) for _, t in rows)
    left = 150
    sheet = Image.new('RGB', (left + ncol * (cw + 2), 40 + len(rows) * (ch + 4)), 'white')
    dr = ImageDraw.Draw(sheet)
    dr.text((8, 8), title, fill=(0, 0, 0), font=font(20))
    for k, (name, tiles) in enumerate(rows):
        y = 40 + k * (ch + 4)
        for j, line in enumerate(name.split('\n')):
            dr.text((6, y + 6 + j * 20), line, fill=(0, 0, 0), font=font(16))
        for j, t in enumerate(tiles):
            sheet.paste(t, (left + j * (cw + 2), y))
    sheet.quantize(colors=256, method=Image.Quantize.MEDIANCUT).save(out, optimize=True)


def grid(out, title, spec, zoom=1.0):
    with open(spec, encoding='utf-8') as f:
        rows = json.load(f)
    cells = []
    for name, items in rows:
        row = []
        for cap, path, box in items:
            im = Image.open(path).convert('RGB')
            if box:
                im = im.crop(tuple(box))
            if zoom != 1:
                im = im.resize((int(im.width * zoom), int(im.height * zoom)), Image.LANCZOS)
            row.append(label(im, cap, 15))
        cells.append((name, row))
    cw = max(c.width for _, r in cells for c in r)
    ch = max(c.height for _, r in cells for c in r)
    left = 230
    ncol = max(len(r) for _, r in cells)
    sheet = Image.new('RGB', (left + ncol * (cw + 8), 40 + len(cells) * (ch + 8)), 'white')
    dr = ImageDraw.Draw(sheet)
    dr.text((8, 8), title, fill=(0, 0, 0), font=font(20))
    for k, (name, row) in enumerate(cells):
        y = 40 + k * (ch + 8)
        for j, line in enumerate(name.split('\n')):
            dr.text((8, y + 8 + j * 22), line, fill=(0, 0, 0), font=font(17))
        for j, c in enumerate(row):
            sheet.paste(c, (left + j * (cw + 8), y))
    sheet.save(out, optimize=True)


def main():
    cmd = sys.argv[1]
    if cmd == 'overview':
        overview(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 2,
                 sys.argv[5] if len(sys.argv) > 5 else 'child')
    elif cmd == 'zoom':
        zoom(sys.argv[2], sys.argv[3], [int(x) for x in sys.argv[4].split(',')],
             sys.argv[5] if len(sys.argv) > 5 else 'child')
    elif cmd == 'pairs':
        pairs(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6].split(','),
              sys.argv[7] if len(sys.argv) > 7 else 'child', float(sys.argv[8]) if len(sys.argv) > 8 else 2.0)
    elif cmd == 'strip':
        strip_sheet(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6].split(','),
                    int(sys.argv[7]) if len(sys.argv) > 7 else 3, sys.argv[8] if len(sys.argv) > 8 else 'child')
    elif cmd == 'grid':
        grid(sys.argv[2], sys.argv[3], sys.argv[4], float(sys.argv[5]) if len(sys.argv) > 5 else 1.0)
    elif cmd == 'pair':
        pair(sys.argv[2], sys.argv[3], sys.argv[4], [int(x) for x in sys.argv[5].split(',')],
             sys.argv[6] if len(sys.argv) > 6 else 'child')


if __name__ == '__main__':
    main()
