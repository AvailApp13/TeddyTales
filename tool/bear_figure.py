"""Фигура мишки для касаний: где у мишки тело, а где пусто (U-22, 06.12).

Заказчик 06.12 (пункт U-22 журнала `docs/ux-test-2026-12-06.md`): мишка в
игровой ловил нажатие во всём своём большом квадрате — комод, растение в
углу, подлокотник кресла и даже пустая стена отвечали репликой мишка.
Решение: мишка ловит нажатие только по своей фигуре, на всех стадиях.

Два шага:

  capture — снять фигуру «ребёнка» (мальчик и девочка) в настоящем
            приложении: стенд `tool/ux_test` открывает веб-сборку, гость
            доходит до игровой, и холст Rive с мишкой снимается дважды —
            как есть и спрятанным (CSS), разница — сам мишка. Кадры через
            0,4 с складываются (дыхание, покачивания, моргание) →
            `assets_src/rive/<герой>/figure_child.png` — артборд 1024 × 1024,
            белое — мишка. Учётка гостя — в журнале стенда.
  pack    — сетки 32 × 32 (`lib/game/hit_mask.dart`): клетка — тело, если
            в ней больше 8 % тела (край фигуры и так чуть шире её);
            «ребёнок» мальчика и девочки (снимки выше), голова малыша
            (`assets_src/rive/boy/baby/rig_union.png` — голова рига по
            165 кадрам, `tool/cut_baby_body.py measure`; у девочки —
            `assets_src/rive/girl/baby/rig_union_girl.png`, 90 кадров
            холста Rive, `tool/cut_girl_baby.py`) и тело малыша — сидит
            (прозрачность `assets/rooms/nursery/baby_sit*.webp`)
            → `lib/game/bear_figure.dart` (файл генерируется, руками не
            править).

Запуск:
  UX_URL=http://127.0.0.1:8160/TeddyTales/ UX_TESTER=playroomfix \\
      python3 tool/bear_figure.py capture
  python3 tool/bear_figure.py pack
"""
from __future__ import annotations

import io
import os
import sys
import time

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
SIDE = 32
ART = 1024

FIGURE = {
    'boy': os.path.join(ROOT, 'assets_src/rive/boy/figure_child.png'),
    'girl': os.path.join(ROOT, 'assets_src/rive/girl/figure_child.png'),
}
BABY_HEAD = os.path.join(ROOT, 'assets_src/rive/boy/baby/rig_union.png')
BABY_HEAD_GIRL = os.path.join(ROOT, 'assets_src/rive/girl/baby/rig_union_girl.png')
BABY_BODY = {
    'sit': os.path.join(ROOT, 'assets/rooms/nursery/baby_sit.webp'),
    'sit_girl': os.path.join(ROOT, 'assets/rooms/nursery/baby_sit_girl.webp'),
}
OUT_DART = os.path.join(ROOT, 'lib/game/bear_figure.dart')

_JS_HIDE = """(hide) => { for (const c of document.querySelectorAll('canvas')) {
  if (c.id && c.id.startsWith('_rr_')) c.style.visibility = hide ? 'hidden' : ''; } }"""


def _grab(u, rect):
    from PIL import Image as _I
    png = u.shot(None, clip=rect, fmt='png')
    return np.asarray(_I.open(io.BytesIO(png)).convert('RGB')).astype(np.int16)


def _capture_one(u, hero, frames=12):
    c = u.bear_canvas()
    if not c:
        raise SystemExit('мишки на экране нет')
    rect = (c['x'], c['y'], c['w'], c['h'])
    W, H = u.viewport
    # видимая часть холста на экране (холст может выходить за край)
    x0, y0 = max(0, int(np.floor(c['x']))), max(0, int(np.floor(c['y'])))
    x1, y1 = min(W, int(np.ceil(c['x'] + c['w']))), min(H, int(np.ceil(c['y'] + c['h'])))
    union = None
    for _ in range(frames):
        shown = _grab(u, rect)
        u.page.evaluate(_JS_HIDE, True)
        time.sleep(0.05)
        hidden = _grab(u, rect)
        u.page.evaluate(_JS_HIDE, False)
        diff = np.abs(shown - hidden).max(axis=2) > 10
        union = diff if union is None else (union | diff)
        time.sleep(0.4)
    # экран → артборд: мишка вписан по меньшей стороне холста, прижат к низу
    s = min(c['w'], c['h']) / ART
    ox = c['x'] + (c['w'] - ART * s) / 2
    oy = c['y'] + c['h'] - ART * s
    art = np.zeros((ART, ART), dtype=bool)
    ys, xs = np.nonzero(union)
    ax = ((xs + x0 + 0.5 - ox) / s).astype(int)
    ay = ((ys + y0 + 0.5 - oy) / s).astype(int)
    ok = (ax >= 0) & (ax < ART) & (ay >= 0) & (ay < ART)
    art[ay[ok], ax[ok]] = True
    img = Image.fromarray((art * 255).astype(np.uint8))
    # точки экрана реже точек артборда — закрыть пробелы между ними
    k = max(3, int(round(2 / s)) | 1)
    img = img.filter(ImageFilter.MaxFilter(k)).filter(ImageFilter.MinFilter(k))
    os.makedirs(os.path.dirname(FIGURE[hero]), exist_ok=True)
    img.save(FIGURE[hero], optimize=True)
    print(hero, 'кадров', frames, 'рамка фигуры', img.getbbox(), '→', FIGURE[hero])


def capture():
    sys.path.insert(0, os.path.join(ROOT, 'tool/ux_test'))
    import ux
    u = ux.open('large', lang='ru', fresh=True)
    try:
        u.start_guest('Тедди')
        u.wait_settle()
        for hero in ('girl', 'boy'):
            u.set_hero_via_tile(hero)
            u.set_stage_via_tile('child')
            u.wait_settle(quiet=2.0)
            time.sleep(2.0)
            _capture_one(u, hero)
    finally:
        u.close()


def _grid(mask: np.ndarray, pad_cells: int = 0) -> str:
    """Маска (bool, H × W) → сетка 32 × 32 hex: клетка занята, если в ней
    есть тело; запас — [pad_cells] клетки вокруг."""
    h, w = mask.shape
    cells = np.zeros((SIDE, SIDE), dtype=bool)
    for gy in range(SIDE):
        for gx in range(SIDE):
            y0, y1 = gy * h // SIDE, (gy + 1) * h // SIDE
            x0, x1 = gx * w // SIDE, (gx + 1) * w // SIDE
            cell = mask[y0:max(y1, y0 + 1), x0:max(x1, x0 + 1)]
            cells[gy, gx] = cell.mean() > 0.08
    if pad_cells:
        grown = cells.copy()
        for dy in range(-pad_cells, pad_cells + 1):
            for dx in range(-pad_cells, pad_cells + 1):
                if dx * dx + dy * dy > pad_cells * pad_cells + 1:
                    continue
                grown |= np.roll(np.roll(cells, dy, 0), dx, 1) & _shift_ok(dy, dx)
        cells = grown
    bits = cells.flatten()
    out = []
    for i in range(0, bits.size, 8):
        byte = 0
        for j, b in enumerate(bits[i:i + 8]):
            if b:
                byte |= 0x80 >> j
        out.append('%02x' % byte)
    return ''.join(out)


def _shift_ok(dy, dx):
    """Без переноса через край при np.roll."""
    ok = np.ones((SIDE, SIDE), dtype=bool)
    if dy > 0:
        ok[:dy, :] = False
    elif dy < 0:
        ok[dy:, :] = False
    if dx > 0:
        ok[:, :dx] = False
    elif dx < 0:
        ok[:, dx:] = False
    return ok


def _alpha(path):
    im = Image.open(path)
    if im.mode == 'L':
        return np.asarray(im) > 127
    return np.asarray(im.convert('RGBA'))[:, :, 3] > 40


def _hex_lines(name: str, doc: str, hexs: str) -> str:
    rows = [hexs[i:i + 64] for i in range(0, len(hexs), 64)]
    body = '\n'.join(f"    '{r}'" for r in rows)
    return f'{doc}\nconst HitMask {name} = HitMask(\n{body},\n);\n'


def pack():
    parts = []
    for hero, var in (('boy', 'childBoyFigure'), ('girl', 'childGirlFigure')):
        if not os.path.exists(FIGURE[hero]):
            raise SystemExit(f'нет {FIGURE[hero]} — сначала capture')
        parts.append(_hex_lines(
            var,
            f'/// «Ребёнок» ({"мальчик" if hero == "boy" else "девочка"}): артборд рига 1024 × 1024.',
            _grid(_alpha(FIGURE[hero]))))
    parts.append(_hex_lines(
        'babyHeadFigure',
        '/// Голова малыша (риг без тела): артборд головы 1024 × 1024.',
        _grid(_alpha(BABY_HEAD))))
    parts.append(_hex_lines(
        'babySitFigure',
        '/// Тело сидящего малыша: прямоугольник картинки `baby_sit.webp`.',
        _grid(_alpha(BABY_BODY['sit']))))
    parts.append(_hex_lines(
        'babyHeadGirlFigure',
        '/// Голова малышки девочки (риг без тела): артборд головы 1024 × 1024\n'
        '/// (`assets_src/rive/girl/baby/rig_union_girl.png`, `tool/cut_girl_baby.py`).',
        _grid(_alpha(BABY_HEAD_GIRL))))
    parts.append(_hex_lines(
        'babySitGirlFigure',
        '/// Тело сидящей малышки девочки: прямоугольник картинки `baby_sit_girl.webp`.',
        _grid(_alpha(BABY_BODY['sit_girl']))))
    head = (
        '// Файл генерирует `python3 tool/bear_figure.py pack` — руками не править.\n'
        '//\n'
        '// Фигура мишки для касаний (U-22, заказчик 06.12): мишка ловит нажатие\n'
        '// только по себе, а не во всём своём квадрате. Сетки 32 × 32: снимки\n'
        '// «ребёнка» из приложения (12 кадров покоя вместе) и прозрачность\n'
        '// картинок малыша (`tool/bear_figure.py`).\n'
        "import 'hit_mask.dart';\n\n"
    )
    with open(OUT_DART, 'w', encoding='utf-8') as f:
        f.write(head + '\n'.join(parts))
    print('→', OUT_DART)


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'capture':
        capture()
    elif cmd == 'pack':
        pack()
    else:
        raise SystemExit(__doc__)
