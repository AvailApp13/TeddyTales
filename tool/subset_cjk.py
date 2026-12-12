#!/usr/bin/env python3
"""Собирает CJK-сабсет под иероглифы, которые приложение может показать.

Зачем. Roboto покрывает кириллицу и латиницу, но не иероглифы: китайская
локаль без CJK-шрифта рисуется квадратами. Полный CJK-шрифт — десятки
мегабайт, для приложения и тем более для упаковки в один файл это
неприемлемо. Сабсет ровно под использованные символы — пара сотен
килобайт. Тот же приём, что в tool/subset_emoji.py.

Источники символов (05.12 — все тексты, которые бывают на экране):

- китайский ARB (lib/l10n/app_zh.arb) — интерфейс;
- китайские строки в lib/**/*.dart — реплики питомца, умные тексты
  уведомлений, обучение, зодиак, каталог, имена;
- правовые тексты assets/legal/*.md (открываются в приложении) и прочие
  текстовые файлы assets/ (.json, .txt);
- тексты с сервера, которые лежат в репозитории: начальные данные
  supabase/migrations/*.sql (фразы, обучающие задания, знаки зодиака);
- тексты самого Flutter на китайском: кнопки и подсказки Material и
  Cupertino (material_zh.arb, cupertino_zh.arb, widgets_zh.arb) и даты
  (блок 'zh' в generated_date_localizations.dart — «2026年12月5日»,
  дни недели). Путь к flutter_localizations берётся из
  .dart_tool/package_config.json, поэтому перед запуском нужен
  `flutter pub get`.

Из китайских строк интерфейса берутся и знаки вне блока CJK, которых нет
ни в Roboto, ни в эмодзи-шрифте (например, «→» в «设置 → 通知»): шрифт CJK
стоит запасным для всего текста, иначе стрелка рисуется квадратом.

Запускать после каждого пополнения переводов и китайских текстов:

    python3 tool/subset_cjk.py

Проверка, что шрифт ничего не пропустил, — tool/check_cjk_font.py.

Требует fonttools и исходный шрифт WenQuanYi Zen Hei (лицензия GPL с
font-embedding exception — встраивание в приложение разрешено явно).
В Debian/Ubuntu — пакет fonts-wqy-zenhei.

Жирное начертание (тест 06.12, U-40: китайские заголовки и кнопки были
тонкими и бледными рядом с жирными русскими) — тот же набор знаков из
Noto Sans CJK SC Bold (лицензия SIL OFL 1.1, assets/fonts/NotoSansCJK_LICENSE.txt):

    python3 tool/subset_cjk.py --bold --source <путь>/NotoSansCJK-Bold.ttc

Файл — пакет fonts-noto-cjk (Debian/Ubuntu: `apt-get download
fonts-noto-cjk`, достать NotoSansCJK-Bold.ttc через `dpkg-deb -x`). Из
коллекции берётся начертание «Noto Sans CJK SC». Набор знаков у жирного и
обычного одинаковый: если в жирном знака нет, запасной шрифт его не
подхватит — получится квадрат. После пополнения китайских текстов
пересобирать оба файла.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse

DEFAULT_SOURCE = Path('/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc')
DEFAULT_OUT = Path('assets/fonts/CJK-Subset.ttf')
BOLD_OUT = Path('assets/fonts/CJK-Bold-Subset.otf')
BOLD_FAMILY = 'Noto Sans CJK SC'
ROBOTO = Path('assets/fonts/Roboto-Regular.ttf')
EMOJI = Path('assets/fonts/NotoColorEmoji-Subset.ttf')

# Подписи клавиш клавиатуры Mac («⌘») — только в меню на компьютере, на
# телефоне и планшете Flutter их не показывает, а в исходном шрифте таких
# знаков нет.
_FLUTTER_SKIP = re.compile(r'^keyboardKey')


def is_cjk(code: int) -> bool:
    return (
        0x3000 <= code <= 0x303F  # знаки препинания CJK
        or 0x4E00 <= code <= 0x9FFF  # основной массив иероглифов
        or 0x3400 <= code <= 0x4DBF  # расширение A
        or 0xFF00 <= code <= 0xFFEF  # полноширинные формы
    )


def _arb_values(path: Path, skip: re.Pattern[str] | None = None) -> str:
    data = json.loads(path.read_text(encoding='utf-8'))
    return ''.join(
        value
        for key, value in data.items()
        if not key.startswith('@')
        and isinstance(value, str)
        and not (skip and skip.search(key))
    )


def _package_root(root: Path, name: str) -> Path:
    config = root / '.dart_tool' / 'package_config.json'
    if not config.exists():
        raise SystemExit(f'Нет {config} — сначала flutter pub get')
    data = json.loads(config.read_text(encoding='utf-8'))
    for package in data['packages']:
        if package['name'] != name:
            continue
        uri = package['rootUri']
        if uri.startswith('file:'):
            return Path(unquote(urlparse(uri).path))
        return (config.parent / uri).resolve()
    raise SystemExit(f'Пакет {name} не найден в {config}')


def _date_block(text: str, key: str) -> str:
    """Все записи `'zh': …` верхнего уровня — символы дат и шаблоны."""
    blocks = []
    for match in re.finditer(rf"^  '{key}': ", text, re.M):
        end = re.compile(r'^  [\'}\]]', re.M).search(text, match.end())
        blocks.append(text[match.end():end.start() if end else len(text)])
    if not blocks:
        raise SystemExit(f'В датах Flutter нет блока {key!r}')
    return ''.join(blocks)


def flutter_texts(root: Path) -> str:
    """Китайские тексты, которые рисует сам Flutter (локаль 'zh')."""
    l10n = _package_root(root, 'flutter_localizations') / 'lib/src/l10n'
    parts = [
        _arb_values(l10n / f'{kind}_zh.arb', _FLUTTER_SKIP)
        for kind in ('material', 'cupertino', 'widgets')
    ]
    dates = (l10n / 'generated_date_localizations.dart').read_text(
        encoding='utf-8')
    parts.append(_date_block(dates, 'zh'))
    return ''.join(parts)


def collect_sources(root: Path) -> dict[str, str]:
    """Тексты по источникам: имя → строка со всеми символами источника.

    Ключи с префиксом `zh:` — чисто китайские строки, из них в шрифт
    идут и знаки вне блока CJK, которых нет в Roboto и эмодзи-шрифте.
    """
    sources: dict[str, str] = {}

    arb = root / 'lib' / 'l10n' / 'app_zh.arb'
    sources['zh:lib/l10n/app_zh.arb'] = _arb_values(arb)

    for path in sorted((root / 'lib').rglob('*.dart')):
        sources[str(path.relative_to(root))] = path.read_text(encoding='utf-8')

    # Правовые тексты (условия, политика) открываются в приложении —
    # китайская версия тоже рисуется этим шрифтом (проверка 17.11).
    for pattern in ('*.md', '*.json', '*.txt'):
        for path in sorted((root / 'assets').rglob(pattern)):
            sources[str(path.relative_to(root))] = path.read_text(
                encoding='utf-8')

    # Тексты, которые приходят с сервера: фразы, обучение, зодиак.
    for path in sorted((root / 'supabase' / 'migrations').glob('*.sql')):
        sources[str(path.relative_to(root))] = path.read_text(encoding='utf-8')

    sources['zh:flutter_localizations'] = flutter_texts(root)
    return sources


def _invisible(code: int) -> bool:
    """Служебные знаки без своего рисунка: ZWJ, селекторы вариантов."""
    return 0x200B <= code <= 0x200F or 0xFE00 <= code <= 0xFE0F


def needed(sources: dict[str, str], elsewhere: set[int]) -> dict[int, str]:
    """Символы, которые должен содержать шрифт CJK: код → первый источник.

    `elsewhere` — то, что уже рисуют Roboto и эмодзи-шрифт.
    """
    found: dict[int, str] = {}
    for name, text in sources.items():
        chinese = name.startswith('zh:')
        for char in text:
            code = ord(char)
            if code in found:
                continue
            if is_cjk(code):
                found[code] = name
            elif (chinese and code > 0x7F and code not in elsewhere
                  and not _invisible(code)):
                found[code] = name
    return found


def covered_elsewhere(root: Path) -> set[int]:
    """Знаки, которые рисуют Roboto и эмодзи-шрифт, — им CJK не нужен."""
    from fontTools.ttLib import TTFont

    codes: set[int] = set()
    for path in (ROBOTO, EMOJI):
        codes |= set(TTFont(str(root / path)).getBestCmap())
    return codes


def collect(root: Path) -> set[int]:
    return set(needed(collect_sources(root), covered_elsewhere(root)))


def face_index(source: Path, family: str | None) -> int:
    """Номер начертания в коллекции .ttc: по имени семейства или первое."""
    if family is None or source.suffix.lower() != '.ttc':
        return 0
    from fontTools.ttLib import TTCollection

    for i, font in enumerate(TTCollection(str(source)).fonts):
        if font['name'].getDebugName(1) == family:
            return i
    raise SystemExit(f'В {source} нет начертания {family!r}')


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--root', default=Path('.'), type=Path)
    ap.add_argument('--source', default=None, type=Path)
    ap.add_argument('--out', default=None, type=Path)
    ap.add_argument('--bold', action='store_true',
                    help='жирное начертание из Noto Sans CJK SC Bold')
    args = ap.parse_args()
    if args.bold and args.source is None:
        print('Для --bold укажите --source …/NotoSansCJK-Bold.ttc',
              file=sys.stderr)
        return 1
    source_path = args.source or DEFAULT_SOURCE
    out = args.out or (BOLD_OUT if args.bold else DEFAULT_OUT)

    try:
        from fontTools import subset
        from fontTools.ttLib import TTFont
    except ImportError:
        print('Нужен fonttools: pip install fonttools', file=sys.stderr)
        return 1

    if not source_path.exists():
        print(f'Нет исходного шрифта: {source_path}', file=sys.stderr)
        return 1

    index = face_index(source_path, BOLD_FAMILY if args.bold else None)
    available = set(TTFont(str(source_path), fontNumber=index).getBestCmap())
    codepoints = collect(args.root)
    if not codepoints:
        print('Иероглифов не найдено — сабсет не нужен.')
        return 0

    absent = sorted(c for c in codepoints if c not in available)
    if absent:
        print('Нет в исходном шрифте: '
              + ''.join(chr(c) for c in absent), file=sys.stderr)
        return 1

    print(f'Найдено символов: {len(codepoints)}')
    out.parent.mkdir(parents=True, exist_ok=True)

    # .ttc — коллекция начертаний; вынимаем нужное в отдельный файл,
    # subset с коллекциями не работает.
    source = source_path
    single = None
    if source.suffix.lower() == '.ttc':
        single = out.parent / f'_cjk_face{index}{out.suffix}'
        TTFont(str(source), fontNumber=index).save(str(single))
        source = single

    # Жирному — без таблиц подстановок и вертикальной раскладки: без них
    # вдвое меньше (170 КБ вместо 311), а горизонтальному китайскому тексту
    # Flutter они не нужны — подстановки там добавляли вертикальные и
    # региональные варианты знаков.
    lean = ['--layout-features=', '--drop-tables+=vhea,vmtx,VORG,BASE']
    subset.main([
        str(source),
        '--unicodes=' + ','.join(f'U+{c:04X}' for c in sorted(codepoints)),
        '--output-file=' + str(out),
        '--drop-tables+=DSIG',
        '--no-hinting',
        *(lean if args.bold else []),
    ])

    if single is not None:
        single.unlink()

    size = out.stat().st_size
    print(f'Готово: {out} — {size / 1024:.0f} КБ')
    return 0


if __name__ == '__main__':
    sys.exit(main())
