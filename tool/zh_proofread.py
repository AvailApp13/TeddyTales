#!/usr/bin/env python3
"""Все китайские строки приложения — в один файл для вычитки носителем.

План показа Ирине 12.12, п. 10а. Колонки: ключ; русский; китайский; где на
экране. Разделитель — точка с запятой, UTF-8 с BOM (Excel открывает
иероглифы без настройки).

Источники:
  * lib/l10n/app_ru.arb и app_zh.arb — все надписи интерфейса, субтитры
    рождения, рост, кухня, магазин, обучение, уведомления о монетах;
  * lib/bear/bear_phrases.dart — реплики мишки в облачке (30 по КП 13.3 и
    две «забыли»);
  * lib/notifications/smart_texts.dart — живые тексты уведомлений;
  * lib/game/learning_content.dart — вопросы 300 заданий обучения (без
    повторов: одинаковый вопрос — одна строка, сколько раз встречается —
    в колонке «где»);
  * мелочи из кода (возраст мишки, название языка) и системный текст iOS.

Строки панели управления (реплики, задания, знаки зодиака) на сервере 12.12
совпадают с этими (сверено по md5), тексты уведомлений панели — стартовый
набор, игрок видит живые тексты. Запуск из корня репозитория:

    python3 tool/zh_proofread.py docs/release/zh-proofread.csv
"""

from __future__ import annotations

import collections
import csv
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Где на экране — по началу ключа ARB.
PLACES = {
    'app': 'Название приложения',
    'age': 'Возраст мишки (шапка, профиль)',
    'bath': 'Ванная',
    'bedroom': 'Спальня',
    'birth': 'Рождение малыша (первый запуск): субтитры и карточка',
    'bonus': 'Плашка сверху: монеты-бонус',
    'buy': 'Магазин: покупка',
    'care': 'Кольца ухода наверху',
    'catalog': 'Раздел «Мишки» (витрина сайта; сейчас спрятан)',
    'category': 'Магазин: категории',
    'common': 'Общие кнопки',
    'cook': 'Кухня: готовка',
    'craving': 'Кухня: подсказка, чего хочет мишка',
    'daily': 'Окно «Сегодня»: подарок и задания дня',
    'delete': 'Настройки: удаление аккаунта',
    'diary': 'Профиль: дневник',
    'dish': 'Кухня: готовые блюда',
    'dishes': 'Кухня: готовые блюда',
    'email': 'Вход и регистрация по почте',
    'feed': 'Кухня: кормление',
    'friend': 'Код друга',
    'furnish': 'Обустройство комнаты',
    'game': 'Игры',
    'gift': 'Подарок дня',
    'growth': 'Профиль → «Рост и развитие», сцена роста',
    'home': 'Главный экран',
    'ingredient': 'Кухня: продукты для готовки',
    'invite': 'Поделиться → «Пригласить друга»',
    'item': 'Магазин и обустройство: названия вещей',
    'kitchen': 'Кухня',
    'learn': 'Обучение',
    'legal': 'Правовые документы',
    'link': 'Настройки: привязать почту или Apple',
    'loading': 'Экран загрузки',
    'mood': 'Настроение мишки',
    'name': 'Имя мишки',
    'nav': 'Нижнее меню (лапа)',
    'notify': 'Уведомления: разрешение и каналы',
    'nursery': 'Игровая',
    'pet': 'Имя мишки по умолчанию',
    'profile': 'Профиль',
    'recipe': 'Кухня: рецепты',
    'restore': 'Настройки: восстановить покупки / подарок',
    'reward': 'Праздник монет',
    'room': 'Комнаты',
    'settings': 'Настройки',
    'share': 'Поделиться',
    'shop': 'Магазин',
    'sign': 'Стартовая страница входа',
    'skin': 'Мальчик / девочка',
    'sleep': 'Сон',
    'stage': 'Стадии роста',
    'stats': 'Показатели ухода',
    'test': 'Проверочная лента — уберётся перед публикацией, можно не вычитывать',
    'trait': 'Характер мишки',
    'wake': 'Будильник «Давайте проснёмся вместе»',
    'welcome': 'Плашка сверху «гостил у бабушки»',
    'zodiac': 'Профиль: знак зодиака',
}

PHRASE_PLACES = {
    'greeting': 'Облачко мишки: приветствие при входе',
    'greetingAfterBreak': 'Облачко мишки: приветствие после перерыва',
    'forgotten': 'Облачко мишки: давно не ухаживали',
    'idle': 'Облачко мишки: покой',
    'happy': 'Облачко мишки: радость',
    'sad': 'Облачко мишки: грусть',
    'hungry': 'Облачко мишки: голоден',
    'sleepy': 'Облачко мишки: хочет спать',
    'dirty': 'Облачко мишки: испачкался',
    'invitePlay': 'Облачко мишки: зовёт играть',
    'inviteLearn': 'Облачко мишки: зовёт учиться',
    'afterFeed': 'Облачко мишки: после еды',
    'afterWash': 'Облачко мишки: после купания',
    'afterPlay': 'Облачко мишки: после игры',
    'afterPet': 'Облачко мишки: после ласки',
    'afterWake': 'Облачко мишки: проснулся',
    'stageUp': 'Облачко мишки: подрос',
}

NOTIFY_KINDS = {
    'hungry': 'голоден',
    'play': 'хочет играть',
    'sleep': 'пора спать',
    'task': 'задание',
    'gift': 'подарок',
    'stage': 'новая стадия',
    'miss': 'сутки не заходили',
    'away': 'трое суток не заходили',
    'week': 'неделю не заходили',
    'event': 'событие',
}

TRAITS = {
    'active': 'активный',
    'curious': 'любознательный',
    'affectionate': 'ласковый',
    'calm': 'спокойный',
    'independent': 'самостоятельный',
    'reserved': 'замкнутый',
}

STR = r"""'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*\""""


def unquote(s: str) -> str:
    body = s[1:-1]
    return (
        body.replace("\\'", "'")
        .replace('\\"', '"')
        .replace('\\$', '$')
        .replace('\\n', '\n')
    )


def flat(text: str) -> str:
    """Перевод строки в ячейке — видимой чертой: так проще читать."""
    return text.replace('\n', ' ⏎ ')


def short(desc: str, limit: int = 140) -> str:
    one = ' '.join(desc.split())
    return one if len(one) <= limit else one[: limit - 1].rstrip() + '…'


def arb_rows() -> list[list[str]]:
    ru = json.loads((ROOT / 'lib/l10n/app_ru.arb').read_text(encoding='utf-8'))
    zh = json.loads((ROOT / 'lib/l10n/app_zh.arb').read_text(encoding='utf-8'))
    rows = []
    for key in sorted(k for k in zh if not k.startswith('@')):
        prefix = re.match(r'[a-z]+', key).group(0)
        place = PLACES.get(prefix, 'Интерфейс')
        meta = ru.get(f'@{key}') or zh.get(f'@{key}') or {}
        desc = meta.get('description') if isinstance(meta, dict) else None
        if desc:
            place += ' — ' + short(desc)
        rows.append([key, flat(ru.get(key, '')), flat(zh[key]), place])
    return rows


def phrase_rows() -> list[list[str]]:
    src = (ROOT / 'lib/bear/bear_phrases.dart').read_text(encoding='utf-8')
    pattern = re.compile(
        r'BearPhrase\(\s*(' + STR + r'),\s*BearPhraseContext\.(\w+),\s*('
        + STR + r'),\s*(' + STR + r'),\s*(' + STR + r'),?\s*\)',
        re.S,
    )
    rows = []
    for pid, ctx, ru, _en, zh in pattern.findall(src):
        place = PHRASE_PLACES.get(ctx, 'Облачко мишки')
        rows.append([f'phrase.{unquote(pid)}', unquote(ru), unquote(zh), place])
    return rows


def _section(src: str, start: str, end: str) -> str:
    a = src.index(start)
    b = src.find(end, a)
    return src[a:] if b < 0 else src[a:b]


def _lang_block(block: str, lang: str) -> str:
    marks = [m.start() for m in re.finditer(r'BearLanguage\.(ru|en|zh): \{', block)]
    names = re.findall(r'BearLanguage\.(ru|en|zh): \{', block)
    i = names.index(lang)
    end = marks[i + 1] if i + 1 < len(marks) else len(block)
    return block[marks[i]:end]


def _variants(block: str) -> dict[str, list[tuple[str, str]]]:
    out = {}
    parts = re.split(r"'(\w+)': \[", block)
    for i in range(1, len(parts), 2):
        pairs = re.findall(
            r'\(\s*(' + STR + r'),\s*(' + STR + r'),?\s*\)', parts[i + 1], re.S
        )
        out[parts[i]] = [(unquote(t), unquote(b)) for t, b in pairs]
    return out


def notify_rows() -> list[list[str]]:
    src = (ROOT / 'lib/notifications/smart_texts.dart').read_text(encoding='utf-8')
    rows = []
    note = ' ({name} — имя мишки, подставляет приложение)'

    variants = _section(src, 'const Map<BearLanguage, Map<String, List<(String, String)>>> _variants', '/// «Скучает» по характеру')
    ru, zh = (_variants(_lang_block(variants, lang)) for lang in ('ru', 'zh'))
    for kind, zh_list in zh.items():
        for i, (zt, zb) in enumerate(zh_list, 1):
            rt, rb = ru[kind][i - 1]
            place = f'Уведомление: {NOTIFY_KINDS.get(kind, kind)}, вариант {i}'
            rows.append([f'notify.{kind}.{i}.title', rt, zt, place + ', заголовок' + note])
            rows.append([f'notify.{kind}.{i}.body', rb, zb, place + ', текст' + note])

    traits = _section(src, 'const Map<BearLanguage, Map<BearTrait, String>> _missByTrait', '};\n\n') + '};'
    by_lang = {}
    for lang in ('ru', 'zh'):
        block = _lang_block(traits, lang)
        by_lang[lang] = {t: unquote(s) for t, s in re.findall(r'BearTrait\.(\w+): (' + STR + ')', block)}
    for trait, text in by_lang['zh'].items():
        rows.append([
            f'notify.miss.trait.{trait}', by_lang['ru'][trait], text,
            f'Уведомление «сутки не заходили», характер {TRAITS.get(trait, trait)}' + note,
        ])

    need = _section(src, 'const _need = {', '/// Варианты')
    needs = {lang: dict(re.findall(r"'(\w+)': (" + STR + ')', _lang_block(need, lang))) for lang in ('ru', 'zh')}
    for kind, text in needs['zh'].items():
        rows.append([
            f'notify.bundle.need.{kind}', unquote(needs['ru'][kind]), unquote(text),
            'Общее уведомление о нескольких нуждах: кусок «…{needs}»',
        ])
    for name in ('_bundleTitle', '_bundleBody'):
        block = _section(src, f'const {name} = {{', '};')
        texts = dict(re.findall(r'BearLanguage\.(\w+): (' + STR + ')', block))
        what = 'заголовок' if name == '_bundleTitle' else 'текст ({needs} — нужды через запятую)'
        rows.append([
            f'notify.bundle.{"title" if name == "_bundleTitle" else "body"}',
            unquote(texts['ru']), unquote(texts['zh']),
            f'Общее уведомление о нескольких нуждах: {what}' + note,
        ])
    default = re.search(r"BearLanguage\.zh => ('[^']*')", _section(src, 'String notificationName', '}'))
    rows.append([
        'notify.default_name', 'Малыш', unquote(default.group(1)),
        'Уведомления: имя мишки, если игрок его не дал',
    ])

    seed = _section(src, 'static const Map<String, List<String>> _seed', '};')
    for kind, body in re.findall(r"'(\w+)': \[(.*?)\],", seed, re.S):
        items = [unquote(s) for s in re.findall(STR, body)]
        rows.append([
            f'notify.panel.{kind}', f'{items[0]} / {items[1]}', f'{items[4]} / {items[5]}',
            'Панель управления, стартовый текст уведомления (заголовок / текст): '
            'игрок его не видит, пока текст в панели не изменят',
        ])
    return rows


def edu_rows() -> list[list[str]]:
    src = (ROOT / 'lib/game/learning_content.dart').read_text(encoding='utf-8')
    names = {'colors': 'Цвета', 'count': 'Счёт', 'world': 'Мир вокруг'}
    rows = []
    blocks = re.split(r'const List<List<EduTask>> _(\w+)Tasks = \[', src)
    for i in range(1, len(blocks), 2):
        cat = blocks[i]
        levels = re.split(r'//\s*Уровень\s+(\d+)', blocks[i + 1])
        seen: dict[tuple[str, str], list[int]] = collections.OrderedDict()
        for j in range(1, len(levels), 2):
            level = int(levels[j])
            for ru, _en, zh in re.findall(
                r'EduTask\(\s*(' + STR + r'),\s*(' + STR + r'),\s*(' + STR + ')',
                levels[j + 1], re.S,
            ):
                # Картинки над вопросом не переводятся — вычитывать вопрос.
                key = (unquote(ru).split('\n')[-1], unquote(zh).split('\n')[-1])
                seen.setdefault(key, []).append(level)
        for n, ((ru, zh), lv) in enumerate(seen.items(), 1):
            span = sorted(set(lv))
            where = f'уровень {span[0]}' if len(span) == 1 else f'уровни {span[0]}–{span[-1]}'
            rows.append([
                f'edu.{cat}.{n:02d}', ru, zh,
                f'Обучение → «{names.get(cat, cat)}», {where}; заданий с этим '
                f'вопросом: {len(lv)} (варианты ответа — картинки и цифры)',
            ])
    return rows


def misc_rows() -> list[list[str]]:
    calendar = (ROOT / 'lib/game/game_calendar.dart').read_text(encoding='utf-8')
    age = re.search(r"BearLanguage\.zh => '([^']*)'", calendar).group(1)
    plist = (ROOT / 'ios/Runner/zh-Hans.lproj/InfoPlist.strings').read_text(encoding='utf-8')
    plist_ru = (ROOT / 'ios/Runner/ru.lproj/InfoPlist.strings').read_text(encoding='utf-8')
    alarm = re.search(r'"NSAlarmKitUsageDescription" = "([^"]*)"', plist).group(1)
    alarm_ru = re.search(r'"NSAlarmKitUsageDescription" = "([^"]*)"', plist_ru).group(1)
    return [
        ['code.pet_age', '{месяцы} мес. {дни} дн.', age.replace('$months', '{months}').replace('$days', '{days}'),
         'Возраст мишки ({months} — месяцы, {days} — дни)'],
        ['code.language_name', 'Китайский (название языка)', '中文', 'Настройки → «Язык»: строка выбора языка'],
        ['ios.NSAlarmKitUsageDescription', alarm_ru, alarm,
         'Системное окно iPhone: разрешение на будильник «Давайте проснёмся вместе»'],
    ]


def main() -> int:
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'docs/release/zh-proofread.csv'
    rows = arb_rows() + phrase_rows() + notify_rows() + edu_rows() + misc_rows()
    with out.open('w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f, delimiter=';', quoting=csv.QUOTE_ALL)
        writer.writerow(['ключ', 'русский', 'китайский', 'где на экране'])
        writer.writerows(rows)
    counts = collections.Counter(r[0].split('.')[0] if '.' in r[0] else 'arb' for r in rows)
    print(f'{out}: {len(rows)} строк', dict(counts))
    return 0


if __name__ == '__main__':
    sys.exit(main())
