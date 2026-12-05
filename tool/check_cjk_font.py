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
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from subset_cjk import (  # noqa: E402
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

    font = args.font or args.root / DEFAULT_OUT
    cmap = set(TTFont(str(font)).getBestCmap())
    sources = collect_sources(args.root)
    want = needed(sources, covered_elsewhere(args.root))

    missing = {code: name for code, name in want.items() if code not in cmap}
    print(f'Шрифт: {font} — {len(cmap)} знаков')
    print(f'Нужно китайским текстам: {len(want)} знаков')
    if not missing:
        print('Все знаки на месте.')
        return 0

    print(f'Не хватает {len(missing)}:', file=sys.stderr)
    for code, name in sorted(missing.items(), key=lambda kv: (kv[1], kv[0])):
        print(f'  {chr(code)} U+{code:04X} — {name}', file=sys.stderr)
    print('Пересобрать: python3 tool/subset_cjk.py', file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main())
