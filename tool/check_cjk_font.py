#!/usr/bin/env python3
"""Проверяет, что шрифт иероглифов рисует все китайские тексты приложения.

05.12: в assets/fonts/CJK-Subset.ttf не было 另 审 核 区 — строки
«名字未通过审核…» и «…区…» рисовались квадратами. Сабсет пересобирают
вручную (tool/subset_cjk.py) и об этом легко забыть, поэтому проверка:
собирает символы из тех же источников, что и сабсет (китайский ARB,
lib/**/*.dart, assets/, начальные данные supabase/migrations, тексты
Material/Cupertino и даты Flutter на китайском), и смотрит, что каждый
есть в таблице cmap шрифта.

    python3 tool/check_cjk_font.py

Код выхода 0 — всё покрыто; 1 — список недостающих знаков с
источником каждого (тогда запустить python3 tool/subset_cjk.py).

Без --font проверяются оба файла: обычный CJK-Subset.ttf и жирный
CJK-Bold-Subset.otf (тест 06.12, U-40) — набор знаков у них один.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from subset_cjk import (  # noqa: E402
    BOLD_OUT,
    DEFAULT_OUT,
    collect_sources,
    covered_elsewhere,
    needed,
)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--root', default=Path('.'), type=Path)
    ap.add_argument('--font', default=None, type=Path)
    args = ap.parse_args()

    from fontTools.ttLib import TTFont

    fonts = [args.font] if args.font else [
        args.root / DEFAULT_OUT,
        args.root / BOLD_OUT,
    ]
    sources = collect_sources(args.root)
    want = needed(sources, covered_elsewhere(args.root))
    failed = False
    for font in fonts:
        cmap = set(TTFont(str(font)).getBestCmap())
        missing = {code: name for code, name in want.items() if code not in cmap}
        print(f'Шрифт: {font} — {len(cmap)} знаков')
        print(f'Нужно китайским текстам: {len(want)} знаков')
        if not missing:
            print('Все знаки на месте.')
            continue
        failed = True
        print(f'Не хватает {len(missing)}:', file=sys.stderr)
        for code, name in sorted(missing.items(), key=lambda kv: (kv[1], kv[0])):
            print(f'  {chr(code)} U+{code:04X} — {name}', file=sys.stderr)
    if failed:
        print('Пересобрать: python3 tool/subset_cjk.py (и с --bold)',
              file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
