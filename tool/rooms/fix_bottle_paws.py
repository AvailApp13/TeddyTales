"""Лапки с бутылочкой на кухне — правка по списку TestFlight, п. 21 (14.12).

    python3 tool/rooms/fix_bottle_paws.py

Источник — вырезки до правки (`assets_src/rooms/kitchen/bottle_paws_v1/`,
тот же вид, что выдавали `tool/cut_baby_body.py` и `tool/cut_girl_baby.py`),
результат — `assets/rooms/kitchen/bottle_paw_*.webp`. Скрипт можно гонять
сколько угодно раз: читает только исходники.

Заказчик 14.12 по раскадровке кормления:
- мальчик: «обрезки… слева справа это ужас», «рука что слева что справа в
  плече обрезана» — у вырезок рукав рваный (лоскут сверху справа) и косые
  куски рукава уходят в стороны: поверх кофты они читались обрезанной рукой.
  Решение по макету `docs/plan-2026-12-12/21-4-mock-drink.jpg` (заказчик:
  «Да, так — старт»): от лапки остаётся только мех, рукав — кофта самого
  мальчика; снизу и снаружи — мягкая тень складки, чтобы лапка не висела.
- девочка: «правая сторона, где плечо… когда двигается бутылочка к рту,
  некрасиво», при этом «руки, которые сейчас, намного лучше» — её лапки и хват
  не трогаем, картинки девочки скрипт не пишет. Плечо исправлено местом
  бутылочки на столе (`KitchenBaby.tableSpot`): стоя правее рта, она
  поворачивала лапки так, что горб рукава выходил за плечо на спинку стула.
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'assets_src', 'rooms', 'kitchen', 'bottle_paws_v1')
OUT = os.path.join(ROOT, 'assets', 'rooms', 'kitchen')

SHADOW = 0.30       # сила тени складки под лапкой мальчика
SHADOW_PX = 5.0     # размытие тени, px картинки


def load(name):
    return np.asarray(Image.open(os.path.join(SRC, name + '.webp')).convert('RGBA')).astype(np.float64)


def save(a, name):
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGBA').save(
        os.path.join(OUT, name + '.webp'), lossless=True, quality=100, method=6)


def fur_mask(a, girl):
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    if girl:   # белый мех: светлый и без зелени
        fur = ((r + g + b) / 3 > 170) & (g - r < 10) & (al > 60)
    else:      # бежевый мех: тёплый, рукав — голубой
        fur = (r - b > 12) & ((r + g + b) / 3 > 90) & (al > 60)
    fur = ndimage.binary_opening(fur, iterations=1)
    lab, n = ndimage.label(fur)
    if n:
        sizes = ndimage.sum(fur, lab, range(1, n + 1))
        fur = lab == (1 + int(np.argmax(sizes)))       # сама лапка, без крошек
    return ndimage.binary_fill_holes(fur)


def boy(name):
    a = load(name)
    fur = fur_mask(a, girl=False)
    soft = ndimage.gaussian_filter(fur.astype(np.float64), 0.8)
    out = a.copy()
    out[..., 3] = a[..., 3] * np.clip(soft * 1.15, 0, 1)
    # тень складки: снаружи и снизу лапки, на кофте под ней
    ys, xs = np.nonzero(fur)
    cy = ys.mean()
    halo = ndimage.gaussian_filter(fur.astype(np.float64), SHADOW_PX)
    halo = np.clip(halo * 1.6 - soft, 0, 1)
    rows = np.arange(a.shape[0])[:, None] * np.ones((1, a.shape[1]))
    halo *= np.clip((rows - (cy - 10)) / 30.0, 0, 1)
    sh_a = 255 * SHADOW * halo
    keep = out[..., 3]
    tot = keep + sh_a * (1 - keep / 255)
    for c, v in enumerate((38, 46, 64)):
        out[..., c] = np.where(tot > 0, (out[..., c] * keep + v * sh_a * (1 - keep / 255)) / np.maximum(tot, 1e-6),
                               out[..., c])
    out[..., 3] = tot
    save(out, name)
    print(f'{name}: мех {int(fur.sum())} px, рукав убран')


if __name__ == '__main__':
    boy('bottle_paw_l')
    boy('bottle_paw_r')
