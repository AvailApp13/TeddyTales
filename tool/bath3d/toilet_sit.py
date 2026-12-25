"""Мишка на унитазе (п. 29, 32, 34; заказчик 16.12, вариант «облачко»):
картинка сидящего боком мишка над прежним нарисованным унитазом ванной.

Исходники:
- мальчик — `assets_src/rooms/bath3d/toilet_sit_boy.png`: поза «сидит в
  профиль» из листа ElevenLabs 01.12, цвет и ухо — по ригу
  (`tool/bath3d/toilet_sit_fix.py`, п. 32);
- девочка — `assets_src/rooms/bath3d/toilet_sit_girl.png`: генерация 16.12,
  цвет по её ригу (`tool/bath3d/toilet_sit_girl.py`, п. 34).
Обе картинки — в одном масштабе: 1,168 px на px рига.

Голова наклоняется целиком: картинка делится на «тело» (от линии шеи вниз,
непрозрачно) и «голову» (выше шеи; в полосе шеи тает к низу). При наклоне 0
голова поверх тела даёт ровно исходную картинку.

Место на экране считает приложение (`BathToilet.place`): размер — от
стоящего мишка ×0,92 (унитаз дальше коврика), сиденье — на крышке, сидит
глубже на лишнее «глаза → сиденье» против рига, облачко — ниже на столько
же, на сколько ниже пояс.

    python3 tool/bath3d/toilet_sit.py

Пишет `assets/rooms/bath3d/toilet_sit_<герой>_body.webp`, `…_head.webp` и
печатает замеры для `lib/game/bath_toilet.dart` (px картинки-слоя).
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HEROES = {
    # px исходника: сиденье (низ шорт / юбки у крышки), глаз, низ кофты
    # (пояс), опора наклона головы, полоса шеи (голова тает к низу)
    'boy': dict(seat=(655, 1192), eye=571, hem=1040, neck=(600, 705), band=(670, 730)),
    # девочка: ноги длиннее — носки ниже пояса левее 330 px от сиденья вышли
    # бы из облачка слева; там слой тает (под облачком их всё равно не видно)
    'girl': dict(seat=(447, 868), eye=260, hem=673, neck=(378, 392), band=(382, 408), legs=330),
}


def build(hero, cfg):
    src = os.path.join(ROOT, 'assets_src/rooms/bath3d/toilet_sit_%s.png' % hero)
    out = os.path.join(ROOT, 'assets/rooms/bath3d/toilet_sit_%s_%%s.webp' % hero)
    im = Image.open(src).convert('RGBA')
    a = np.asarray(im)[..., 3]
    ys, xs = np.nonzero(a > 2)
    x0, x1, y0, y1 = xs.min() - 4, xs.max() + 5, ys.min() - 4, ys.max() + 5
    crop = im.crop((x0, y0, x1, y1))
    big = np.asarray(crop).astype(np.float64)
    yy = np.arange(crop.height) + y0 + 0.5
    b0, b1 = cfg['band']
    w = np.clip((b1 - yy) / (b1 - b0), 0, 1)
    head = big.copy()
    head[..., 3] *= w[:, None]
    body = big.copy()
    body[..., 3] *= (yy >= b0)[:, None]
    if cfg.get('legs'):
        xx = np.arange(crop.width) + x0 + 0.5
        below = np.clip((yy - cfg['hem'] - 30) / 30, 0, 1)[:, None]
        keep = np.clip((xx - (cfg['seat'][0] - cfg['legs'])) / 40, 0, 1)[None, :]
        body[..., 3] *= 1 - below * (1 - keep)
    for name, arr in (('head', head), ('body', body)):
        Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA').save(
            out % name, 'WEBP', quality=90, method=6)
    sx, sy = cfg['seat']
    nx, ny = cfg['neck']
    print('%s: слой %d × %d' % (hero, crop.width, crop.height))
    print('  seat: Offset(%.1f, %.1f), eyeY: %.1f, hemY: %.1f,' % (sx - x0, sy - y0, cfg['eye'] - y0, cfg['hem'] - y0))
    print('  neck: Offset(%.4f, %.4f), size: Size(%d, %d)' % ((nx - x0) / crop.width, (ny - y0) / crop.height, crop.width, crop.height))


for hero, cfg in HEROES.items():
    build(hero, cfg)
