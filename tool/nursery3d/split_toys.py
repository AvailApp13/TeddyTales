"""Игрушки у ковра для «Поиграть»: слой вещи делится на саму игрушку и её тень.

Заказчик 12.12 («Да, делай „Поиграть“», раскадровка `docs/rive-bear.md`,
раздел «Поиграть»): игрушка на месте у ковра подпрыгивает, а тень остаётся
на полу. Слой вещи (`assets/rooms/nursery/items/<место>__<вещь>.webp`,
посчитан `items.py`) — вещь вместе с тенью. Здесь из того же слоя, без
новых рисунков и без пересчёта в Blender, получаются два:

  play/<место>__<вещь>__toy.webp     — только игрушка: внутри её сетки
                                       нажатия (`room_renders.dart`, по
                                       самой вещи) и почти непрозрачное —
                                       тень вокруг неё слабее (альфа ≤ 130);
  play/<место>__<вещь>__shadow.webp  — только тень вокруг: у самой игрушки
                                       убрана и размыта, чтобы в прыжке не
                                       оставался её контур. Пятно под
                                       игрушкой в воздухе рисует приложение.

И таблица `lib/game/play_toys.dart`: где у игрушки низ (точка, от которой
она прыгает) и её высота — доли слоя.

Запуск из корня репозитория:

    python3 tool/nursery3d/split_toys.py

Места — `toy_left`, `toy_right` (игрушки у ковра, `docs/nursery3d.md`).
"""

import pathlib
import re

import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
ITEMS = ROOT / 'assets/rooms/nursery/items'
OUT = ITEMS / 'play'
RENDERS = ROOT / 'lib/game/room_renders.dart'
DART = ROOT / 'lib/game/play_toys.dart'
SPOTS = ('toy_left', 'toy_right')

# Тень вокруг игрушек — не плотнее 131 из 255 (замер 12.12 по 12 слоям),
# сама игрушка — непрозрачная; край — мягкий переход 140…200.
ITEM_FROM, ITEM_TO = 140.0, 200.0


def renders():
    src = RENDERS.read_text(encoding='utf-8')
    out = {}
    pattern = (r"'nursery\.([a-z_]+)/([a-z_]+)': RoomRender\(\s*([\d.]+),\s*([\d.]+),"
               r"\s*([\d.]+),\s*([\d.]+),\s*HitMask\('([0-9a-f]+)'\)")
    for m in re.finditer(pattern, src):
        out[(m.group(1), m.group(2))] = m.group(7)
    return out


def hit_mask(hexmask, size):
    n = int(round((len(hexmask) * 4) ** 0.5))
    bits = np.array([[int(c, 16) >> (3 - b) & 1
                      for c in hexmask[r * n // 4:(r + 1) * n // 4] for b in range(4)]
                     for r in range(n)], dtype=np.uint8)
    return Image.fromarray(bits * 255).resize(size, Image.NEAREST)


def split(spot, item, hexmask):
    src = ITEMS / ('%s__%s.webp' % (spot, item))
    im = Image.open(src).convert('RGBA')
    a = np.array(im).astype(np.float32)
    alpha = a[:, :, 3]
    # клетки сетки — грубые (32 × 32): на клетку шире, чтобы не срезать край
    cell = max(3, int(round(max(im.size) / 32)) | 1)
    near = np.array(hit_mask(hexmask, im.size).filter(ImageFilter.MaxFilter(cell))) > 0
    ramp = np.clip((alpha - ITEM_FROM) / (ITEM_TO - ITEM_FROM), 0, 1)
    item_a = np.where(near, alpha * ramp, 0)
    item_a = np.array(Image.fromarray(item_a.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)),
                      dtype=np.float32)
    item_a = np.minimum(item_a, alpha)
    # тень: всё, что не игрушка, без полосы у самой игрушки (там был её край)
    body = Image.fromarray(((item_a > 10) * 255).astype(np.uint8))
    halo = np.array(body.filter(ImageFilter.MaxFilter(cell + 4))) > 0
    shadow_a = np.where(halo, 0, np.clip(alpha - item_a, 0, 255))
    shadow_a = np.array(Image.fromarray(shadow_a.astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)))
    toy = a.copy()
    toy[:, :, 3] = item_a
    shadow = a.copy()
    shadow[:, :, 3] = shadow_a
    OUT.mkdir(exist_ok=True)
    Image.fromarray(toy.astype(np.uint8)).save(OUT / ('%s__%s__toy.webp' % (spot, item)),
                                               quality=92, method=6)
    Image.fromarray(shadow.astype(np.uint8)).save(OUT / ('%s__%s__shadow.webp' % (spot, item)),
                                                  quality=90, method=6)
    ys, xs = np.nonzero(item_a > 10)
    w, h = im.size
    return {
        'foot_x': (xs.min() + xs.max() + 1) / 2 / w,
        'foot_y': (ys.max() + 1) / h,
        'width': (xs.max() - xs.min() + 1) / w,
        'height': (ys.max() - ys.min() + 1) / h,
    }


def write_dart(rows):
    lines = [
        '// Сгенерировано tool/nursery3d/split_toys.py — не править руками.',
        '//',
        '// Игрушки у ковра для «Поиграть» (заказчик 12.12): слой вещи разделён на',
        '// саму игрушку (`…__toy.webp`) и её тень (`…__shadow.webp`), из того же',
        '// слоя, без новых рисунков. Числа — доли слоя вещи: низ игрушки (точка, от',
        '// которой она прыгает), её ширина и высота.',
        '',
        "import 'play_toy.dart';",
        '',
        'const Map<String, PlayToy> playToys = {',
    ]
    for (spot, item), r in sorted(rows.items()):
        lines.append("  'nursery.%s/%s': PlayToy(%.5f, %.5f, %.5f, %.5f)," % (
            spot, item, r['foot_x'], r['foot_y'], r['width'], r['height']))
    lines += ['};', '']
    DART.write_text('\n'.join(lines), encoding='utf-8')


def main():
    masks = renders()
    rows = {}
    for (spot, item), hexmask in sorted(masks.items()):
        if spot not in SPOTS:
            continue
        rows[(spot, item)] = split(spot, item, hexmask)
        print(spot, item, {k: round(v, 3) for k, v in rows[(spot, item)].items()})
    write_dart(rows)
    print('слоёв:', len(rows) * 2, '→', OUT.relative_to(ROOT), ';', DART.relative_to(ROOT))


if __name__ == '__main__':
    main()
