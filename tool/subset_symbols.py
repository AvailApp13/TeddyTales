#!/usr/bin/env python3
"""Собирает маленький шрифт значков для веб-версии: курсор печати реплики
мишка «▏» и двенадцать знаков зодиака «♈…♓».

Зачем (тест 06.12, U-07). Ни в Nunito, ни в Roboto, ни в сабсетах CJK и
эмодзи этих знаков нет, и веб-движок Flutter докачивает их с
fonts.gstatic.com уже при показе: первые 1–2 с в карточке рождения «▯ Стрелец»
вместо «♐», а в облачке мишки — квадратик вместо курсора. В артефакте
запросы к чужим сайтам закрыты, там квадратик оставался бы всегда.
Шрифт лежит в сборке и грузится вместе с остальными до первого кадра.

Только веб: на телефоне эти знаки рисует система (зодиак — цветными эмодзи),
семейство подключается запасным только при kIsWeb (lib/theme/app_theme.dart).

Исходник — DejaVu Sans (лицензия Bitstream Vera, изменения DejaVu — общественное
достояние; изменённый шрифт нельзя называть «Bitstream» или «Vera», поэтому
семейство переименовано в «TeddyTales Symbols»). Лицензия — рядом,
assets/fonts/DejaVu_LICENSE.txt.

    python3 tool/subset_symbols.py
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

CODEPOINTS = [0x258F] + list(range(0x2648, 0x2654))
FAMILY = 'TeddyTales Symbols'


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        '--source',
        default=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'),
        type=Path,
    )
    ap.add_argument(
        '--out',
        default=Path('assets/fonts/Symbols-Subset.ttf'),
        type=Path,
    )
    args = ap.parse_args()

    try:
        from fontTools import subset
        from fontTools.ttLib import TTFont
    except ImportError:
        print('Нужен fonttools: pip install fonttools', file=sys.stderr)
        return 1

    if not args.source.exists():
        print(f'Нет исходного шрифта: {args.source}', file=sys.stderr)
        return 1

    options = subset.Options()
    options.name_IDs = ['*']
    font = TTFont(str(args.source))
    sub = subset.Subsetter(options)
    sub.populate(unicodes=CODEPOINTS)
    sub.subset(font)

    # Имя семейства — своё (условие лицензии Bitstream Vera для изменённых
    # шрифтов).
    for record in font['name'].names:
        if record.nameID in (1, 4, 16):
            record.string = FAMILY
        elif record.nameID == 6:
            record.string = FAMILY.replace(' ', '')
        elif record.nameID == 3:
            record.string = f'{FAMILY} subset'

    missing = [c for c in CODEPOINTS if c not in font.getBestCmap()]
    if missing:
        print('Нет знаков: ' + ', '.join(f'U+{c:04X}' for c in missing),
              file=sys.stderr)
        return 1

    args.out.parent.mkdir(parents=True, exist_ok=True)
    font.save(str(args.out))
    size = args.out.stat().st_size
    print(f'Готово: {args.out} — {size / 1024:.1f} КБ, знаков {len(CODEPOINTS)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
