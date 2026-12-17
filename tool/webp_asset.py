"""Картинки приложения — WebP без потерь (12.12, вес сборки).

    python3 tool/webp_asset.py <картинка.png> [...]   # → <картинка>.webp, PNG убрать

Заказчик 12.12 (список «лишнее в сборке», `docs/readiness.md`): слои сцен
(спальня, колыбель, кухня, ванная, малыш в игровой) лежали PNG — WebP без
потерь меньше на 30–40 %, а пиксели те же до бита: Flutter раскрывает WebP
тем же движком на всех телефонах (ванная и игровая на WebP с начала).

`save` — запись картинки приложения из скриптов нарезки: без потерь,
`exact` (цвет под полностью прозрачными пикселями тоже сохраняется —
билинейная выборка у края рисунка берёт тех же соседей, что из PNG).

Командой — перевод готового PNG: WebP пишется рядом, раскодированные
пиксели сверяются побитно (режим, размер, каждый байт RGBA), и только
тогда PNG удаляется. Не совпало — WebP не пишется, скрипт падает.
"""

from __future__ import annotations

import io
import os
import sys

from PIL import Image

# Pillow: lossless + quality 100 — самое сильное сжатие без потерь,
# method 6 — самый медленный и плотный перебор; exact — RGB под альфой 0
# не обнуляется.
OPTIONS = dict(lossless=True, quality=100, method=6, exact=True)


def encode(image: Image.Image) -> bytes:
    """Байты WebP без потерь для картинки (RGBA или RGB)."""
    if image.mode not in ('RGBA', 'RGB'):
        image = image.convert('RGBA')
    buf = io.BytesIO()
    image.save(buf, 'WEBP', **OPTIONS)
    return buf.getvalue()


def same_pixels(a: Image.Image, b: Image.Image) -> bool:
    """Побитно те же пиксели: тот же размер и те же байты RGBA."""
    return a.size == b.size and a.convert('RGBA').tobytes() == b.convert('RGBA').tobytes()


def save(image: Image.Image, path) -> None:
    """Записать картинку приложения: `.webp` — без потерь, иначе как есть
    (PNG с `optimize`)."""
    path = os.fspath(path)
    if path.endswith('.webp'):
        data = encode(image)
        if not same_pixels(image, Image.open(io.BytesIO(data))):
            raise SystemExit(f'{path}: WebP раскрылся не теми пикселями')
        with open(path, 'wb') as fh:
            fh.write(data)
    else:
        image.save(path, optimize=True)


def convert(png: str) -> tuple[int, int]:
    """PNG → WebP рядом, с проверкой пикселей; PNG удаляется.
    Возвращает (байт было, байт стало)."""
    assert png.endswith('.png'), png
    src = Image.open(png)
    src.load()
    data = encode(src)
    if not same_pixels(src, Image.open(io.BytesIO(data))):
        raise SystemExit(f'{png}: WebP раскрылся не теми пикселями — не трогаю')
    out = png[:-4] + '.webp'
    with open(out, 'wb') as fh:
        fh.write(data)
    before = os.path.getsize(png)
    os.remove(png)
    return before, len(data)


def main(paths: list[str]) -> None:
    if not paths:
        raise SystemExit(__doc__)
    total = [0, 0]
    for png in paths:
        before, after = convert(png)
        total[0] += before
        total[1] += after
        print(f'{png}: {before} → {after} Б ({after / before:.0%})')
    print(f'всего: {total[0]} → {total[1]} Б, −{(total[0] - total[1]) / 1e6:.2f} МБ')


if __name__ == '__main__':
    main(sys.argv[1:])
