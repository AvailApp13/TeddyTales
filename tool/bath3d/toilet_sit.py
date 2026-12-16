"""Мальчик на унитазе (п. 29, заказчик 16.12, вариант «облачко»): картинка
сидящего боком мишка над прежним нарисованным унитазом ванной.

Исходник — `assets_src/rooms/bath3d/toilet_sit_boy.png`: поза «сидит в
профиль» из листа ElevenLabs 01.12 (`assets_src/rive/boy/refs/D/
03_sit_profile_left.png`), ухо — как у рига (ширина та же, высота ×0,72).
Унитаз не трогаем: облачко пара (`BathToilet.lobes`) закрывает мишка от пояса
вниз вместе с крышкой — так решил заказчик (макет 29-4).

Голова наклоняется целиком: картинка делится на «тело» (от линии шеи вниз,
непрозрачно) и «голову» (выше шеи; в полосе шеи тает к низу). При наклоне 0
голова поверх тела даёт ровно исходную картинку.

    python3 tool/bath3d/toilet_sit.py

Пишет `assets/rooms/bath3d/toilet_sit_boy_body.webp`, `…_head.webp` и печатает
место слоя (доли кадра 941 × 1672) и точку шеи для `lib/game/bath_toilet.dart`.
"""
import numpy as np
from PIL import Image

SRC = 'assets_src/rooms/bath3d/toilet_sit_boy.png'
OUT = 'assets/rooms/bath3d/toilet_sit_boy_%s.webp'
FW, FH = 941, 1672
S = 589 / 1052                 # px кадра на px исходника (рост как в макете 29-4)
ANC = (655, 1192)              # низ шорт в исходнике…
AT = (806, 1146)               # …на верху крышки, px кадра
NECK = (600, 705)              # опора наклона головы, px исходника
BAND = (670, 730)              # полоса шеи, px исходника
Q = 1.5                        # px слоя на px кадра (как у унитаза)

im = Image.open(SRC).convert('RGBA')
a = np.asarray(im)[..., 3]
ys, xs = np.nonzero(a > 2)
x0, x1, y0, y1 = xs.min() - 4, xs.max() + 5, ys.min() - 4, ys.max() + 5
crop = im.crop((x0, y0, x1, y1))
k = S * Q
W, H = round(crop.width * k), round(crop.height * k)
big = np.asarray(crop.resize((W, H), Image.LANCZOS)).astype(np.float64)
yy = (np.arange(H) + 0.5) / k + y0          # ряд слоя → ряд исходника
w = np.clip((BAND[1] - yy) / (BAND[1] - BAND[0]), 0, 1)
head = big.copy()
head[..., 3] *= w[:, None]
body = big.copy()
body[..., 3] *= (yy >= BAND[0])[:, None]
for name, arr in (('head', head), ('body', body)):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA').save(
        OUT % name, 'WEBP', quality=90, method=6)
# место слоя в кадре
fx0 = AT[0] - (ANC[0] - x0) * S
fy0 = AT[1] - (ANC[1] - y0) * S
fw, fh = crop.width * S, crop.height * S
print('rect: Rect.fromLTWH(%.6f, %.6f, %.6f, %.6f)' % (fx0 / FW, fy0 / FH, fw / FW, fh / FH))
print('neck: Offset(%.4f, %.4f)' % ((NECK[0] - x0) / crop.width, (NECK[1] - y0) / crop.height))
print('band: %.4f…%.4f' % ((BAND[0] - y0) / crop.height, (BAND[1] - y0) / crop.height))
print('size', W, H)
