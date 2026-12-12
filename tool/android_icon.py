#!/usr/bin/env python3
"""Иконка Android из иконки iPhone (заказчик 12.12, макет «вариант 1»).

Без генераций: утверждённая иконка App Store (1024×1024) раскладывается на
слои адаптивной иконки Android, и рядом рисуется белый знак «голова мишки»
для строки уведомлений и тематических значков Android 13+.

Что пишет:
  android/app/src/main/res/mipmap-*dpi/
      ic_launcher_foreground.png  передний план 108 dp: картинка 76 dp по
                                  центру, край растушёван за видимыми 72 dp;
      ic_launcher_background.png  фон 108 dp: та же картинка, размыта —
                                  при сдвиге и увеличении иконки нет шва;
      ic_launcher.png             Android 7: скруглённый квадрат 48 dp;
      ic_launcher_round.png       Android 7: круг 48 dp.
  android/app/src/main/res/mipmap-anydpi-v26/ic_launcher(_round).xml
  android/app/src/main/res/drawable/ic_launcher_monochrome.xml
                                  монохромный слой (Android 13+), вектор;
  android/app/src/main/res/drawable/ic_stat_teddy.xml
                                  значок строки уведомлений, белый вектор;
  docs/release/google-play-icon-512.png
                                  иконка страницы Google Play (квадрат,
                                  маску Google накладывает сам).

Запуск из корня репозитория: python3 tool/android_icon.py
Макет и разбор — docs/release-android.md, «Иконка».
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'
RES = ROOT / 'android/app/src/main/res'
PLAY = ROOT / 'docs/release/google-play-icon-512.png'

# Плотности Android: пикселей на dp.
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}

LAYER_DP = 108     # слой адаптивной иконки
VIEW_DP = 72       # видимая середина под маской
PICTURE_DP = 76    # картинка на переднем плане: вся видна под квадратом,
                   # мордочка и ушки — в «безопасном» круге 66 dp
FEATHER_DP = 2     # растушёвка края переднего плана (за видимой зоной)
BLUR_DP = 10       # размытие фона
LEGACY_DP = 48     # иконка Android 7
LEGACY_INSET_DP = 1

# Знак «голова мишки» в единичном квадрате (x вправо, y вниз). Дырки ушек
# не задевают голову, а глаза и нос лежат внутри неё — поэтому в векторе
# хватает правила evenOdd в пределах одной фигуры.
HEAD = ((0.5, 0.595), (0.39, 0.33))                     # центр, радиусы
EARS = [((0.21, 0.245), 0.17), ((0.79, 0.245), 0.17)]   # центр, радиус
EAR_HOLES = [((0.19, 0.22), 0.075), ((0.81, 0.22), 0.075)]
EYES = [((0.37, 0.555), 0.055), ((0.63, 0.555), 0.055)]
NOSE = ((0.5, 0.715), (0.07, 0.05))


def picture():
    return Image.open(SRC).convert('RGB')


def foreground(px):
    size = round(LAYER_DP * px)
    n = round(PICTURE_DP * px)
    pic = picture().resize((n, n), Image.LANCZOS).convert('RGBA')
    f = max(1, round(FEATHER_DP * px))
    alpha = Image.new('L', (n, n), 0)
    ImageDraw.Draw(alpha).rectangle([f, f, n - 1 - f, n - 1 - f], fill=255)
    pic.putalpha(alpha.filter(ImageFilter.GaussianBlur(f / 2)))
    layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    layer.alpha_composite(pic, ((size - n) // 2, (size - n) // 2))
    return layer


def background(px):
    size = round(LAYER_DP * px)
    return picture().resize((size, size), Image.LANCZOS).filter(
        ImageFilter.GaussianBlur(BLUR_DP * px))


def legacy(px, round_shape):
    """Иконка Android 7: вся картинка в круге или скруглённом квадрате."""
    size = round(LEGACY_DP * px)
    inset = round(LEGACY_INSET_DP * px)
    inner = size - 2 * inset
    k = 4  # сглаживание края маски
    mask = Image.new('L', (inner * k, inner * k), 0)
    d = ImageDraw.Draw(mask)
    if round_shape:
        d.ellipse([0, 0, inner * k - 1, inner * k - 1], fill=255)
    else:
        d.rounded_rectangle([0, 0, inner * k - 1, inner * k - 1],
                            radius=round(inner * k * 0.18), fill=255)
    mask = mask.resize((inner, inner), Image.LANCZOS)
    pic = picture().resize((inner, inner), Image.LANCZOS).convert('RGBA')
    pic.putalpha(mask)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.alpha_composite(pic, (inset, inset))
    return out


# ------------------------------------------------------------ векторы

def _ellipse(cx, cy, rx, ry):
    return (f'M{cx - rx:.3f},{cy:.3f} '
            f'a{rx:.3f},{ry:.3f} 0 1,0 {2 * rx:.3f},0 '
            f'a{rx:.3f},{ry:.3f} 0 1,0 {-2 * rx:.3f},0 z')


def bear_paths(box, ox, oy):
    """Пути знака в квадрате box × box со сдвигом (ox, oy)."""
    def e(c, r):
        rx, ry = (r, r) if isinstance(r, (int, float)) else r
        return _ellipse(ox + c[0] * box, oy + c[1] * box, rx * box, ry * box)
    head = ' '.join([e(*HEAD)] + [e(*eye) for eye in EYES] + [e(*NOSE)])
    ears = [f'{e(*ear)} {e(*hole)}' for ear, hole in zip(EARS, EAR_HOLES)]
    return [head] + ears


def vector(width_dp, viewport, box, color, comment):
    off = (viewport - box) / 2
    paths = '\n'.join(
        f'    <path\n        android:fillColor="{color}"\n'
        f'        android:fillType="evenOdd"\n        android:pathData="{p}" />'
        for p in bear_paths(box, off, off))
    return (f'<?xml version="1.0" encoding="utf-8"?>\n'
            f'<!-- {comment}\n'
            f'     Создано tool/android_icon.py — руками не править. -->\n'
            f'<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            f'    android:width="{width_dp}dp"\n'
            f'    android:height="{width_dp}dp"\n'
            f'    android:viewportWidth="{viewport}"\n'
            f'    android:viewportHeight="{viewport}">\n'
            f'{paths}\n'
            f'</vector>\n')


ADAPTIVE = '''<?xml version="1.0" encoding="utf-8"?>
<!-- Адаптивная иконка (Android 8+): фон и передний план — картинка иконки
     iPhone, монохромный слой — знак «голова мишки» для тематических
     значков Android 13+. Создано tool/android_icon.py — руками не править. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
'''


def save_png(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


def main():
    for name, px in DENSITIES.items():
        folder = RES / f'mipmap-{name}'
        save_png(foreground(px), folder / 'ic_launcher_foreground.png')
        save_png(background(px), folder / 'ic_launcher_background.png')
        save_png(legacy(px, round_shape=False), folder / 'ic_launcher.png')
        save_png(legacy(px, round_shape=True), folder / 'ic_launcher_round.png')

    anydpi = RES / 'mipmap-anydpi-v26'
    anydpi.mkdir(parents=True, exist_ok=True)
    for name in ('ic_launcher.xml', 'ic_launcher_round.xml'):
        (anydpi / name).write_text(ADAPTIVE, encoding='utf-8')

    drawable = RES / 'drawable'
    # Монохромный слой: 108 dp, знак — в квадрате 48 dp по центру (внутри
    # «безопасного» круга 66 dp). Цвет любой: Android перекрашивает сам.
    (drawable / 'ic_launcher_monochrome.xml').write_text(vector(
        108, 108, 48, '#FF000000',
        'Монохромный слой иконки (тематические значки Android 13+): знак '
        '«голова мишки».'), encoding='utf-8')
    # Значок строки уведомлений: 24 dp, знак — 20 dp, белый (Android берёт
    # только прозрачность).
    (drawable / 'ic_stat_teddy.xml').write_text(vector(
        24, 24, 20, '#FFFFFFFF',
        'Значок строки уведомлений: белый знак «голова мишки». Фото-иконка '
        'здесь была бы белым квадратом.'), encoding='utf-8')

    save_png(picture().resize((512, 512), Image.LANCZOS), PLAY)
    print('Иконка Android записана:', RES.relative_to(ROOT), 'и', PLAY.relative_to(ROOT))


if __name__ == '__main__':
    main()
