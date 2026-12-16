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

Вверху файла, сразу под заголовком, — блок «важно для носителя»
(заказчик 12.12): кальки и смысловые места, которые мы сами не правим
(NATIVE_NOTES), и строки, где правка стиля задела формулировку
(STYLE_CHECK). Правила стиля — docs/zh-text-rules.md. Ключи ARB, которых
нет в коде приложения, помечены «не показывается — можно не вычитывать».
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
    'photo': 'Игровая: своё фото в рамке «мишка с сердцем» (16.12)',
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

# Важно для носителя (заказчик 12.12): кальки и смысловые места. Мы их не
# правим — решает носитель. Номер К… — как в макете стиля 12.12.
NATIVE_NOTES = [
    ('К1', ['zodiacInfluenceAquarius'],
     'ВЫСОКИЙ ПРИОРИТЕТ. «小自由派» — «маленький либерал»: у 自由派 политический '
     'оттенок. Нужна замена со смыслом «выдумщик, вольная душа»'),
    ('К2', ['nameDialogNote', 'nameErrorCharacters'],
     'ВЫСОКИЙ ПРИОРИТЕТ. «字母» для китайца — латинские буквы, а имя иероглифами '
     'разрешено (泰迪): игрок решит, что китайское имя нельзя. Подсказка: «汉字、字母…»'),
    ('К3', ['signInLegalPrefix'],
     'В китайских приложениях обычно «同意», а не «接受» (строка: …《使用条款》和《隐私政策》)'),
    ('К4', ['zodiacInfluenceGemini'], '«两只爪子一起扑上去» — калька «обеими лапами»'),
    ('К5', ['cravingAffectionateCookie', 'cravingCuriousOmelette'],
     '«拿» — калька «возьмём» (взять в руки); про еду естественнее «吃»'),
    ('К6', ['traitAffectionate', 'traitAffectionateGirl'],
     '«亲昵» как черта характера звучит непривычно; обычно 黏人 / 爱撒娇 / 温柔'),
    ('К7', ['birthIntroTrait'],
     '«第一个性格» — калька «первая черта»; варианты: 第一个性格特点 (как в описании '
     'для магазина), 初始性格'),
    ('К8', ['emailLeadLink', 'emailLeadLinkTablet'],
     '«小熊不会改变» — калька «останется тем же»; ближе «还是原来那只小熊»'),
    ('К9', ['growthUnlockRoom'], '«与房间互动» — канцелярит («взаимодействие с комнатой»)'),
    ('К10', ['learnAdultLogicSubtitle'], '«品牌配色的2048» — «в фирменных цветах» звучит как реклама'),
    ('К11', ['notify.miss.1.body'], '«哪怕一分钟» — калька «хоть на минутку»'),
    ('К12', ['profileStubBadge'],
     '«占位» — слово разработчика («заглушка»); видно в профиле, пока рост и вес не '
     'пришли с сервера'),
    ('К13', ['nameDialogHint'], '«宠物名字» — «питомец», а везде мишка — 宝宝; вариант «宝宝的名字»'),
    ('К14', ['stageNewborn', 'stageCrawling', 'stageFirstSteps', 'stageGrowing', 'stageAdult'],
     'Названия стадий разного вида (прилагательное, существительное, идиома, «период»); '
     'в строке «到“爬行宝宝”阶段解锁». Нужен ли один вид?'),
    ('К15', ['profileBirthFur'],
     'Цвет меха латиницей: «毛色 Milk Tea» / «毛色 White» — название с сайта или перевести '
     '(奶茶色 / 白色)?'),
    ('К16', ['itemArmchairBean'], '«豆袋椅» — в Китае чаще «懒人沙发»'),
    ('К17', ['statsHide', 'statsShow'],
     '«收起照顾 / 显示照顾» — калька «свернуть уход»; слышно только с экранным диктором'),
]

# Правка стиля 12.12 задела формулировку — посмотреть, естественно ли.
STYLE_CHECK = [
    ('notifyAskLead', '«安静时段不打扰» → «免打扰时段内不提醒» (тихие часы — 免打扰时段, как в настройках)'),
    ('zodiacInfluenceSagittarius', '«…是他的最爱» → «最爱…»: «他» видела и девочка'),
    ('careFootnote', '«轻点它» → «点击»: без местоимения, нажать — 点击'),
    ('nameFirstLead', '«给它» → «给宝宝», «在个人资料里» → «在“我的”里» (вкладка профиля)'),
    ('sleepAwayLetSleep', '«它» → «小熊» и в кнопках «叫醒小熊…» (sleepAwayWake*)'),
]

# Новое 16.12 (заказчик): своё фото в рамке (п. 24) и надписи игровой от
# лица мишки (п. 25: 小熊 → 我, к игроку — 你). Вычитать в первую очередь.
NEW_1612 = [
    'bathActionPotty',
    'bathActionToilet',
    'photoFrameTitle',
    'photoFrameCamera',
    'photoFrameGallery',
    'photoFrameReset',
    'photoFrameResetDone',
    'photoFrameHint',
    'photoFrameHintSub',
    'photoFrameRetake',
    'photoFrameDone',
    'photoFrameSaved',
    'photoFrameError',
    'roomSlotEmpty',
    'roomSlotPut',
    'roomSheetReplace',
    'roomSheetRemove',
    'roomSheetOwned',
    'roomItemPlaced',
    'roomItemRemoved',
    'roomItemBought',
    'furnishPickWall',
    'furnishPickFloor',
    'furnishPickItem',
    'furnishPickSlot',
    'furnishNoSlot',
    'furnishPlaced',
    'furnishRemoved',
    'furnishSoonToast',
    'buyConfirmTitle',
    'buyConfirmBalance',
    'buyNotEnoughTitle',
    'buyNotEnoughOk',
    'shopBoughtInRoom',
    'shopGroupNow',
    'shopGroupLater',
    'dailyTaskPet',
    'dailyTaskPlay',
    'dailyTaskWash',
    'dailyTaskFeed',
    'dailyTaskCook',
    'dailyTaskLearn',
    'dailyTaskMealOnTime',
    'dailyTaskBedtime',
    'dailyGiftClaimed',
    'dailyGiftFailed',
    'dailyStreakBroken',
    'welcomeBackGrandma',
    'welcomeBackGrandmaGirl',
    'stageUpCelebrate',
    'stageUpCelebrateGirl',
    'notifyAskTitle',
    'notifyAskLead',
    'phrase.forgotten_1',
    'ios.NSCameraUsageDescription',
    'ios.NSPhotoLibraryUsageDescription',
]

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

    def ios(key: str) -> tuple[str, str]:
        pat = rf'"{key}" = "([^"]*)"'
        return re.search(pat, plist_ru).group(1), re.search(pat, plist).group(1)

    camera_ru, camera = ios('NSCameraUsageDescription')
    photos_ru, photos = ios('NSPhotoLibraryUsageDescription')
    return [
        ['code.pet_age', '{месяцы} мес. {дни} дн.', age.replace('$months', '{months}').replace('$days', '{days}'),
         'Возраст мишки ({months} — месяцы, {days} — дни)'],
        ['code.language_name', 'Китайский (название языка)', '中文', 'Настройки → «Язык»: строка выбора языка'],
        ['ios.NSAlarmKitUsageDescription', alarm_ru, alarm,
         'Системное окно iPhone: разрешение на будильник «Давайте проснёмся вместе»'],
        ['ios.NSCameraUsageDescription', camera_ru, camera,
         'Системное окно iPhone: разрешение на камеру (своё фото в рамке, 16.12)'],
        ['ios.NSPhotoLibraryUsageDescription', photos_ru, photos,
         'Системное окно iPhone: разрешение на фото (своё фото в рамке, 16.12)'],
    ]


def unused_arb_keys() -> set[str]:
    """Ключи ARB, которых нет в коде приложения: игрок их не видит."""
    zh = json.loads((ROOT / 'lib/l10n/app_zh.arb').read_text(encoding='utf-8'))
    code = '\n'.join(
        p.read_text(encoding='utf-8')
        for p in (ROOT / 'lib').rglob('*.dart')
        if 'l10n/gen' not in p.as_posix()
    )
    return {k for k in zh if not k.startswith('@') and not re.search(rf'\b{k}\b', code)}


def native_block(by_key: dict[str, list[str]]) -> list[list[str]]:
    """Блок «важно для носителя» — над всеми строками."""
    block = [[
        '⚠ ВАЖНО ДЛЯ НОСИТЕЛЯ',
        f'Кальки и смысловые места ({len(NATIVE_NOTES)}): мы их не правили — решает носитель',
        '',
        'Правила стиля (你, кавычки “”, числа вплотную, 小熊 без местоимения…) — '
        'docs/zh-text-rules.md. Все строки — ниже, после строки «ВСЕ СТРОКИ»',
    ]]
    for code, keys, note in NATIVE_NOTES:
        for key in keys:
            key_, ru, zh, _ = by_key[key]
            block.append([key_, ru, zh, f'⚠ {code}. {note}'])
    block.append(['⚠ ПРОВЕРИТЬ ФОРМУЛИРОВКУ', 'Правка стиля 12.12 задела слова — естественно ли звучит', '', ''])
    for key, note in STYLE_CHECK:
        key_, ru, zh, _ = by_key[key]
        block.append([key_, ru, zh, f'Стиль 12.12: {note}'])
    block.append(['⚠ НОВОЕ 16.12', 'Своё фото в рамке и надписи игровой от лица мишки (我, к игроку 你) — вычитать в первую очередь', '', ''])
    for key in NEW_1612:
        key_, ru, zh, place = by_key[key]
        block.append([key_, ru, zh, f'Новое 16.12 · {place}'])
    block.append(['— ВСЕ СТРОКИ —', '', '', ''])
    return block


def main() -> int:
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'docs/release/zh-proofread.csv'
    rows = arb_rows() + phrase_rows() + notify_rows() + edu_rows() + misc_rows()
    by_key = {r[0]: r for r in rows}
    flagged = {key for _, keys, _ in NATIVE_NOTES for key in keys}
    unused = unused_arb_keys()
    for r in rows:
        if r[0] in flagged:
            r[3] += ' · ⚠ см. блок «важно для носителя» вверху'
        if r[0] in unused:
            r[3] += ' · в приложении сейчас не показывается — можно не вычитывать'
    block = native_block(by_key)
    with out.open('w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f, delimiter=';', quoting=csv.QUOTE_ALL)
        writer.writerow(['ключ', 'русский', 'китайский', 'где на экране'])
        writer.writerows(block)
        writer.writerows(rows)
    counts = collections.Counter(r[0].split('.')[0] if '.' in r[0] else 'arb' for r in rows)
    print(f'{out}: {len(rows)} строк', dict(counts),
          f'· блок для носителя: {len(block) - 4} строк · не показываются: {len(unused)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
