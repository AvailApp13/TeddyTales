"""Помощники к стенду: сравнение прогонов, ряд «движение между кадрами», лист кадров.

    python3 tools.py compare <папка A> <папка B>     # попиксельно, кадр к кадру
    python3 tools.py motion  <папка>                 # средняя разница соседних кадров
    python3 tools.py sheet   <папка> <лист.png> [каждый=3] [столбцов=8] [ширина=220] [область x0,y0,x1,y1 в px кадра]
"""
from __future__ import annotations

import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'


def load_meta(folder):
    with open(os.path.join(folder, 'meta.json'), encoding='utf-8') as f:
        return json.load(f)


def _img(folder, name):
    return np.asarray(Image.open(os.path.join(folder, name)).convert('RGB'), dtype=np.int16)


def compare(a, b):
    """Кадр к кадру: сколько пикселей отличается и насколько. Возвращает сводку."""
    ma, mb = load_meta(a), load_meta(b)
    n = min(len(ma['frames']), len(mb['frames']))
    rows = []
    for i in range(n):
        fa, fb = ma['frames'][i], mb['frames'][i]
        if fa['md5'] == fb['md5']:
            rows.append((i, 0, 0, fa['t_ms'] == fb['t_ms']))
            continue
        x, y = _img(a, fa['file']), _img(b, fb['file'])
        if x.shape != y.shape:
            rows.append((i, -1, -1, False))
            continue
        d = np.abs(x - y).max(axis=2)
        rows.append((i, int((d > 0).sum()), int(d.max()), fa['t_ms'] == fb['t_ms']))
    same = sum(1 for r in rows if r[1] == 0)
    return {
        'frames_a': len(ma['frames']), 'frames_b': len(mb['frames']), 'compared': n,
        'identical': same, 'different': n - same,
        'times_equal': all(r[3] for r in rows),
        'worst': sorted([r for r in rows if r[1] != 0], key=lambda r: -r[1])[:10],
        'first_different': next((r[0] for r in rows if r[1] != 0), None),
    }


def motion(folder, box=None):
    """Средняя по пикселям разница соседних кадров (0…255) — видно, что движение
    идёт без пропусков и повторов. box — (x0, y0, x1, y1) в px кадра."""
    m = load_meta(folder)
    prev = None
    out = []
    for fr in m['frames']:
        x = _img(folder, fr['file'])
        if box:
            x = x[box[1]:box[3], box[0]:box[2]]
        if prev is not None:
            d = np.abs(x - prev)
            out.append({'i': fr['i'], 't_rel_ms': fr['t_rel_ms'], 'mean': float(d.mean()),
                        'changed': int((d.max(axis=2) > 8).sum())})
        prev = x
    return out


def sheet(folder, out, every=3, cols=8, width=220, box=None, first=None, last=None):
    """Лист кадров с подписями: номер кадра и время от нажатия (или от начала), мс."""
    m = load_meta(folder)
    frames = [f for f in m['frames'] if (first is None or f['i'] >= first) and (last is None or f['i'] <= last)]
    frames = frames[::every]
    tiles = []
    font = ImageFont.truetype(FONT, 13)
    for fr in frames:
        im = Image.open(os.path.join(folder, fr['file'])).convert('RGB')
        if box:
            im = im.crop(box)
        h = round(im.height * width / im.width)
        im = im.resize((width, h), Image.LANCZOS)
        d = ImageDraw.Draw(im)
        label = '%d  %+d мс' % (fr['i'], round(fr['t_rel_ms']))
        d.rectangle([0, 0, width, 17], fill=(255, 255, 255))
        d.text((4, 1), label, fill=(20, 20, 20), font=font)
        tiles.append(im)
    if not tiles:
        raise ValueError('нет кадров')
    rows = (len(tiles) + cols - 1) // cols
    th = tiles[0].height
    canvas = Image.new('RGB', (cols * width + (cols + 1) * 4, rows * th + (rows + 1) * 4), (60, 60, 60))
    for k, im in enumerate(tiles):
        canvas.paste(im, (4 + (k % cols) * (width + 4), 4 + (k // cols) * (th + 4)))
    canvas.save(out)
    return {'out': out, 'tiles': len(tiles), 'size': canvas.size}


def art_box(meta, x0, y0, x1, y1):
    """Рамка в координатах артборда 1024 → рамка в px кадра (обрезана по кадру)."""
    a = meta['artboard_to_frame_px']
    w, h = meta['frame_px']
    f = lambda v, o, lim: int(max(0, min(lim, round(o + v * a['k']))))  # noqa: E731
    return (f(x0, a['ox'], w), f(y0, a['oy'], h), f(x1, a['ox'], w), f(y1, a['oy'], h))


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'compare':
        print(json.dumps(compare(sys.argv[2], sys.argv[3]), ensure_ascii=False, indent=1))
    elif cmd == 'motion':
        for r in motion(sys.argv[2]):
            print('%4d %+8.1f мс  разница %.3f  пикселей %d' % (r['i'], r['t_rel_ms'], r['mean'], r['changed']))
    elif cmd == 'sheet':
        a = sys.argv[4:]
        box = tuple(int(v) for v in a[3].split(',')) if len(a) > 3 else None
        print(sheet(sys.argv[2], sys.argv[3], every=int(a[0]) if a else 3, cols=int(a[1]) if len(a) > 1 else 8,
                    width=int(a[2]) if len(a) > 2 else 220, box=box))
    else:
        print(__doc__)
