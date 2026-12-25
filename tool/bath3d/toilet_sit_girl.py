"""Девочка на унитазе — картинка сидя боком (п. 34, заказчик 16.12).

Исходник — генерация ElevenLabs 16.12 (схема `VJPCB3tlIZnGwBFh5tER`, Gemini 3
Pro Image 16:9 4K, вариант 1 `GmOllEhy6xuNtVxkJIwt`, выбран заказчиком 16.12;
образец — только её оригинал IMG_3218, поза — лист D мальчика). Правая
ячейка вырезана (фон — гладкая поверхность по полям ячейки, GrabCut, цвет
края без примеси фона) и лежит в `assets_src/rive/girl/refs/sit_profile_left.png`
(×0,5 генерации; лист целиком — `sit_profile_sheet_v1.jpg`).

Что делается:
1. Цвет — как у её рига: средние меха, кофты с бантом и юбки сдвинуты в Lab к
   средним рига девочки (рендер рига, «Подрастающая», радость).
2. Масштаб — как у картинки мальчика: 1,168 px картинки на px рига (у мальчика
   «верх капюшона — глаза» 375 px рига = 438 px листа). В генерации фото стоит
   в том же масштабе, что и сидящая: «глаза — низ стоп» 1750 px генерации =
   566 px рига, то есть 3,092 px генерации (1,546 px исходника ×0,5) на px рига.
Уши — её, как на фото (не меняем, решение 12.12).

    python3 tool/bath3d/toilet_sit_girl.py

Пишет `assets_src/rooms/bath3d/toilet_sit_girl.png`; дальше —
`python3 tool/bath3d/toilet_sit.py` (слои приложения).
"""
import os

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'assets_src/rive/girl/refs/sit_profile_left.png')
OUT = os.path.join(ROOT, 'assets_src/rooms/bath3d/toilet_sit_girl.png')
# средние рига девочки: мех, кофта и бант, юбка
TARGET = [(231, 226, 223), (121, 180, 133), (231, 200, 201)]
PER_RIG_SRC = 1750 / 566 / 2       # px исходника (×0,5 генерации) на px рига
PER_RIG_OUT = 438 / 375            # как у картинки мальчика


def main():
    a = np.asarray(Image.open(SRC).convert('RGBA')).astype(float)
    hsv = cv2.cvtColor(np.ascontiguousarray(a[..., :3].astype(np.uint8)), cv2.COLOR_RGB2HSV_FULL).astype(float) / 255
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    op = a[..., 3] > 200
    masks = [(s < 0.10) & (v > 0.75) & op,
             (h > 0.22) & (h < 0.45) & (s > 0.18) & op,
             ((h > 0.88) | (h < 0.03)) & (s > 0.10) & (v > 0.6) & op]
    lab = cv2.cvtColor(np.ascontiguousarray(a[..., :3].astype(np.uint8)), cv2.COLOR_RGB2LAB).astype(float)
    lab1 = lambda c: cv2.cvtColor(np.uint8([[c]]), cv2.COLOR_RGB2LAB)[0, 0].astype(float)
    out = lab.copy()
    for k, m in enumerate(masks):
        src = tuple(int(c) for c in a[m][:, :3].mean(0))
        out += ndimage.gaussian_filter(m.astype(float), 3)[..., None] * (lab1(TARGET[k]) - lab1(src))
        print(['мех', 'кофта и бант', 'юбка'][k], src, '→', TARGET[k])
    a[..., :3] = cv2.cvtColor(np.clip(out, 0, 255).astype(np.uint8), cv2.COLOR_LAB2RGB)
    im = Image.fromarray(a.clip(0, 255).astype(np.uint8), 'RGBA')
    k = PER_RIG_OUT / PER_RIG_SRC
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    im.save(OUT, optimize=True)
    print('масштаб ×%.4f, размер %d × %d → %s' % (k, im.width, im.height, os.path.relpath(OUT, ROOT)))


if __name__ == '__main__':
    main()
