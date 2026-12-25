#!/usr/bin/env python3
"""Все китайские тексты приложения — в PDF для вычитки носителем (21.12).

Заказчик 21.12: «выписать полностью весь текст, который у нас на китайском…
с левой стороны наш текст, с правой они поправят», в заголовке — просьба
проверить и писать разборчиво. Слева — наш китайский текст (под ним серым —
английский смысл, для понимания), справа — пустое поле для рукописной
правки. Строки пронумерованы: по номеру правка находится в
`zh-proofread-pdf-map.csv` (номер → ключ → источник).

Источники — те же, что у `tool/zh_proofread.py` (интерфейс ARB, реплики
мишки, уведомления, обучение, системные окна iOS), плюс правовые тексты в
приложении (`assets/legal/*_zh.md`) и страница магазинов
(`docs/release/store-listing.zh.md`). Тексты сервера (реплики, задания,
кухня, зодиак) 21.12 совпадают с этими — сверено по md5. Не берутся: ключи
ARB, которых нет в коде, и проверочная лента (`test…`, уберётся перед
публикацией). Одинаковый китайский текст — одна строка.

    python3 tool/zh_proofread_pdf.py docs/release 2026-12-21

Выходит два файла: zh-proofread-app.pdf (приложение) и
zh-proofread-legal-store.pdf (правовые тексты и страница магазинов), к
каждому — таблица номеров *-map.csv.
"""

from __future__ import annotations

import csv
import html
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'tool'))
import zh_proofread as zp  # noqa: E402

# Разделы: (китайский, английский), префиксы ключей ARB.
SECTIONS = [
    ('start', '启动、登录与小熊出生', 'Start, sign-in and birth',
     ['app', 'loading', 'sign', 'email', 'link', 'legal', 'birth', 'skin']),
    ('home', '主界面与儿童房', 'Home screen and nursery',
     ['home', 'nav', 'nursery', 'care', 'stats', 'mood', 'room', 'furnish',
      'photo', 'common', 'bonus', 'reward', 'welcome']),
    ('phrases', '小熊说的话（气泡）', 'What the bear says (speech bubble)', []),
    ('kitchen', '厨房', 'Kitchen',
     ['kitchen', 'feed', 'dish', 'dishes', 'cook', 'recipe', 'ingredient', 'craving']),
    ('bath', '浴室', 'Bathroom', ['bath']),
    ('bedroom', '卧室、睡觉与闹钟', 'Bedroom, sleep and alarm', ['bedroom', 'sleep', 'wake']),
    ('shop', '商店与物品', 'Shop and items', ['shop', 'category', 'buy', 'item', 'catalog']),
    ('daily', '每日礼物与任务', 'Daily gift and tasks', ['daily', 'gift']),
    ('learn', '学习与游戏', 'Learning and games', ['learn', 'game']),
    ('edu', '学习题目', 'Learning questions', []),
    ('growth', '成长', 'Growth', ['growth', 'stage']),
    ('profile', '“我的”：小熊资料', 'Profile', ['profile', 'diary', 'zodiac', 'trait',
                                          'name', 'age', 'pet']),
    ('share', '分享与邀请', 'Share and invite', ['share', 'invite', 'friend']),
    ('settings', '设置与通知开关', 'Settings and notification switches',
     ['settings', 'notify', 'delete', 'restore']),
    ('push', '推送通知', 'Push notifications', []),
    ('ios', 'iPhone 系统权限提示', 'iPhone system permission prompts', []),
    ('terms', '使用条款（应用内）', 'Terms of use (inside the app)', []),
    ('privacy', '隐私政策（应用内）', 'Privacy policy (inside the app)', []),
    ('store', '应用商店页面（不在应用内）', 'App Store / Google Play page (outside the app)', []),
]
PREFIX_TO_SECTION = {p: s[0] for s in SECTIONS for p in s[3]}

# Места, в которых мы сами не уверены (блок «важно для носителя»,
# tool/zh_proofread.py) — пометка ★ и пояснение по-английски.
NOTES_EN = {
    'К1': '自由派 may sound political (“liberal”). Intended meaning: a dreamer, a free spirit.',
    'К2': '字母 may read as “Latin letters only”, but Chinese characters are allowed in the name (e.g. 泰迪).',
    'К3': 'Do Chinese apps usually say 同意 rather than 接受 here?',
    'К4': '两只爪子一起扑上去 is a literal “with both paws”. Natural?',
    'К5': '拿 is a literal “take”. For food, is 吃 more natural?',
    'К6': '亲昵 as a character trait may sound unusual. Alternatives: 黏人 / 爱撒娇 / 温柔?',
    'К7': '第一个性格 is a literal “first trait”. Alternatives: 第一个性格特点 / 初始性格?',
    'К8': '小熊不会改变 is a literal “stays the same”. Maybe 还是原来那只小熊?',
    'К9': '与房间互动 may sound bureaucratic.',
    'К10': '品牌配色的2048 (“in brand colours”) may sound like an advert.',
    'К11': '哪怕一分钟 is a literal “even for a minute”. Natural?',
    'К12': '占位 is developer jargon (“placeholder”); shown in the profile until height and weight load.',
    'К13': '宠物名字 means “pet name”; elsewhere the bear is 宝宝. Maybe 宝宝的名字?',
    'К14': 'The five stage names are of different kinds. Should they be uniform? Also used as 到“爬行宝宝”阶段解锁.',
    'К15': 'Fur colour is in Latin letters (Milk Tea / White). Keep, or translate (奶茶色 / 白色)?',
    'К16': '豆袋椅 — is 懒人沙发 more common in China?',
    'К17': '收起照顾 / 显示照顾 is a literal “collapse care” (heard only with the screen reader).',
}
STYLE_EN = 'Wording was changed during a style edit. Does it sound natural?'

# Подписи на странице — для носителя, по-китайски (заказчик 21.12: «прошу
# вас проверить на правильность написания… справа есть поля… пишите
# разборчиво»).
# Два PDF (заказчик 21.12: «пришли мне PDF-ки»): приложение — отдельно,
# правовые тексты и страница магазинов — отдельно (их правим и сдаём
# своим порядком).
DOCS = [
    ('app', 'TeddyTales 应用中文文本校对',
     ['start', 'home', 'phrases', 'kitchen', 'bath', 'bedroom', 'shop', 'daily', 'learn',
      'edu', 'growth', 'profile', 'share', 'settings', 'push', 'ios']),
    ('legal-store', 'TeddyTales 法律文本与应用商店页面中文校对', ['terms', 'privacy', 'store']),
]
REQUEST = ('您好！请您检查以下中文文本的书写是否正确。如需修改，请写在右侧的空白栏中。'
           '请字迹工整、清晰，以便我们誊写和修改。非常感谢！')
RULES = [
    '左栏是应用中现在的中文文本，下面的灰色小字是英文原意，仅供参考。',
    '右栏：文本无误请留空；需要修改时，请写出完整的正确文本。',
    '花括号 {…} 中的内容由程序自动替换（名字、数字、金币数量等），请保持不变。',
    '[待填写] 是之后才填写的内容（公司名称、日期、网址等），无需校对。',
    '标有 ★ 的行是我们特别不确定的地方，请重点查看。',
    '面向中国大陆用户，使用简体字；称呼玩家用“你”，法律文本用“您”。',
    '其他意见可写在最后一页。',
]


def icu(text: str) -> str:
    """ICU `{n, plural, …}` → форма other: в китайском форма одна."""
    out, i = [], 0
    while True:
        m = re.compile(r'\{(\w+),\s*(plural|select),').search(text, i)
        if not m:
            out.append(text[i:])
            break
        out.append(text[i:m.start()])
        j, forms = m.end(), {}
        while True:
            fm = re.compile(r'\s*(=?\w+)\s*\{').match(text, j)
            if not fm:
                break
            depth, k = 1, fm.end()
            while depth:
                depth += {'{': 1, '}': -1}.get(text[k], 0)
                k += 1
            forms[fm.group(1)] = text[fm.end():k - 1]
            j = k
        end = text.index('}', j) + 1
        out.append(icu(forms.get('other') or next(iter(forms.values()), '')))
        i = end
    return ''.join(out).replace("''", "'")


def arb_rows() -> list[dict]:
    zh = json.loads((ROOT / 'lib/l10n/app_zh.arb').read_text(encoding='utf-8'))
    en = json.loads((ROOT / 'lib/l10n/app_en.arb').read_text(encoding='utf-8'))
    unused = zp.unused_arb_keys()
    rows = []
    for key in sorted(k for k in zh if not k.startswith('@')):
        prefix = re.match(r'[a-z]+', key).group(0)
        if key in unused or prefix == 'test':
            continue
        rows.append(dict(
            section=PREFIX_TO_SECTION.get(prefix, 'home'), key=key,
            zh=icu(zh[key]), en=icu(en.get(key, '')),
        ))
    return rows


def phrase_rows() -> list[dict]:
    src = (ROOT / 'lib/bear/bear_phrases.dart').read_text(encoding='utf-8')
    s = zp.STR
    pattern = re.compile(
        r'BearPhrase\(\s*(' + s + r'),\s*BearPhraseContext\.(\w+),\s*(' + s
        + r'),\s*(' + s + r'),\s*(' + s + r'),?\s*\)', re.S)
    return [dict(section='phrases', key=f'phrase.{zp.unquote(pid)}',
                 zh=zp.unquote(zh), en=zp.unquote(en))
            for pid, _ctx, _ru, en, zh in pattern.findall(src)]


def notify_rows() -> list[dict]:
    src = (ROOT / 'lib/notifications/smart_texts.dart').read_text(encoding='utf-8')
    rows = []
    block = zp._section(
        src, 'const Map<BearLanguage, Map<String, List<(String, String)>>> _variants',
        '/// «Скучает» по характеру')
    en, zh = (zp._variants(zp._lang_block(block, lang)) for lang in ('en', 'zh'))
    for kind, items in zh.items():
        for i, (title, body) in enumerate(items, 1):
            et, eb = en[kind][i - 1]
            rows.append(dict(section='push', key=f'notify.{kind}.{i}.title', zh=title, en=et))
            rows.append(dict(section='push', key=f'notify.{kind}.{i}.body', zh=body, en=eb))
    traits = zp._section(
        src, 'const Map<BearLanguage, Map<BearTrait, String>> _missByTrait', '};\n\n') + '};'
    by = {lang: dict(re.findall(r'BearTrait\.(\w+): (' + zp.STR + ')',
                                zp._lang_block(traits, lang))) for lang in ('en', 'zh')}
    for trait, text in by['zh'].items():
        rows.append(dict(section='push', key=f'notify.miss.trait.{trait}',
                         zh=zp.unquote(text), en=zp.unquote(by['en'][trait])))
    need = zp._section(src, 'const _need = {', '/// Варианты')
    needs = {lang: dict(re.findall(r"'(\w+)': (" + zp.STR + ')', zp._lang_block(need, lang)))
             for lang in ('en', 'zh')}
    for kind, text in needs['zh'].items():
        rows.append(dict(section='push', key=f'notify.bundle.need.{kind}',
                         zh=zp.unquote(text), en=zp.unquote(needs['en'][kind])))
    for name in ('_bundleTitle', '_bundleBody'):
        texts = dict(re.findall(r'BearLanguage\.(\w+): (' + zp.STR + ')',
                                zp._section(src, f'const {name} = {{', '};')))
        rows.append(dict(section='push', key=f'notify.bundle.{name[7:].lower()}',
                         zh=zp.unquote(texts['zh']), en=zp.unquote(texts['en'])))
    default = re.search(r"BearLanguage\.zh => ('[^']*')",
                        zp._section(src, 'String notificationName', '}'))
    rows.append(dict(section='push', key='notify.default_name',
                     zh=zp.unquote(default.group(1)), en='Your little one (bear has no name yet)'))
    return rows


def edu_rows() -> list[dict]:
    src = (ROOT / 'lib/game/learning_content.dart').read_text(encoding='utf-8')
    rows = []
    for _ru, en, zh in re.findall(
            r'EduTask\(\s*(' + zp.STR + r'),\s*(' + zp.STR + r'),\s*(' + zp.STR + ')',
            src, re.S):
        # Картинки над вопросом одинаковы на всех языках — вычитывать вопрос.
        rows.append(dict(section='edu', key='edu', zh=zp.unquote(zh).split('\n')[-1],
                         en=zp.unquote(en).split('\n')[-1]))
    return rows


def misc_rows() -> list[dict]:
    calendar = (ROOT / 'lib/game/game_calendar.dart').read_text(encoding='utf-8')
    age = re.search(r"BearLanguage\.zh => '([^']*)'", calendar).group(1)
    rows = [
        dict(section='profile', key='code.pet_age',
             zh=age.replace('$months', '{months}').replace('$days', '{days}'),
             en='{months} months {days} days (bear age)'),
        dict(section='settings', key='code.language_name', zh='中文', en='Chinese (language name)'),
    ]
    zh = (ROOT / 'ios/Runner/zh-Hans.lproj/InfoPlist.strings').read_text(encoding='utf-8')
    en = (ROOT / 'ios/Runner/en.lproj/InfoPlist.strings').read_text(encoding='utf-8')
    for key in re.findall(r'"(NS\w+)" = ', zh):
        pat = rf'"{key}" = "([^"]*)"'
        e = re.search(pat, en)
        rows.append(dict(section='ios', key=f'ios.{key}', zh=re.search(pat, zh).group(1),
                         en=e.group(1) if e else ''))
    return rows


CYR = re.compile(r'\[[^\]]*[А-Яа-яЁё][^\]]*\]')


def md_lines(path: Path, section: str, tag: str) -> list[dict]:
    """Строки markdown с китайским текстом: заголовки, абзацы, пункты."""
    rows = []
    for n, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        text = line.strip()
        if not re.search(r'[\u4e00-\u9fff]', text):
            continue
        heading = text.startswith('#')
        text = re.sub(r'^(#+|[-*•]|>)\s*', '', text)
        text = CYR.sub('[待填写]', text).replace('**', '')
        rows.append(dict(section=section, key=f'{tag}:{n}', zh=text, en='', heading=heading))
    return rows


def store_rows() -> list[dict]:
    path = ROOT / 'docs/release/store-listing.zh.md'
    rows = []
    for n, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        text = line.strip()
        if not re.search(r'[\u4e00-\u9fff]', text) or text.startswith('#'):
            continue
        if text.startswith('|'):
            cells = [c.strip() for c in text.strip('|').split('|')]
            # Поле магазина | текст | лимит: вычитывать текст (кроме латиницы).
            if len(cells) >= 2 and re.search(r'[\u4e00-\u9fff]', cells[1]):
                rows.append(dict(section='store', key=f'store:{n}',
                                 zh=CYR.sub('[待填写]', cells[1]), en='', label=cells[0]))
            continue
        if text.startswith('**') or text.startswith('_') or re.search('[А-Яа-яЁё]', text):
            continue  # подписи полей и пояснения для нас
        text = re.sub(r'^(>|[-*•])\s*', '', text)
        rows.append(dict(section='store', key=f'store:{n}', zh=text, en=''))
    return rows


def collect(sections: list[str]) -> list[dict]:
    rows = (arb_rows() + phrase_rows() + notify_rows() + edu_rows() + misc_rows()
            + md_lines(ROOT / 'assets/legal/terms_zh.md', 'terms', 'terms')
            + md_lines(ROOT / 'assets/legal/privacy_zh.md', 'privacy', 'privacy')
            + store_rows())
    notes = {}
    for code, keys, _ in zp.NATIVE_NOTES:
        for key in keys:
            notes[key] = NOTES_EN[code]
    for key, _ in zp.STYLE_CHECK:
        notes.setdefault(key, STYLE_EN)
    order = {s[0]: i for i, s in enumerate(SECTIONS)}
    rows = [r for r in rows if r['section'] in sections]
    rows.sort(key=lambda r: order[r['section']])  # sort стабильная
    seen, out = {}, []
    for r in rows:
        r['note'] = notes.get(r['key'], '')
        key = r['zh'].strip()
        if key in seen:  # одинаковый текст — одна строка
            first = seen[key]
            first['also'].append(r['key'])
            if r['note'] and not first['note']:
                first['note'] = r['note']
            continue
        r['also'] = []
        seen[key] = r
        out.append(r)
    return out


def esc(text: str) -> str:
    out = html.escape(text).replace('\n', '<br>')
    return re.sub(r'(\{\w+\}|\[待填写\])', r'<span class="ph">\1</span>', out)


CSS = """
@page { size: A4; margin: 13mm 12mm 16mm 12mm; }
* { box-sizing: border-box; }
body { font-family: 'Noto Sans SC', 'WenQuanYi Zen Hei', 'Noto Color Emoji', sans-serif;
  color: #1d1d1f; margin: 0; font-size: 10.5pt; }
.head { border: 1.4px solid #1d1d1f; border-radius: 6px; padding: 5mm 6mm; margin-bottom: 5mm; }
.head h1 { font-size: 17pt; margin: 0 0 2.5mm; }
.head .req { font-size: 12.5pt; line-height: 1.6; margin: 0 0 3mm; font-weight: 700; }
.head ol { margin: 0; padding-left: 5mm; font-size: 9.5pt; line-height: 1.55; color: #333; }
.head .meta { margin-top: 2.5mm; font-size: 8.5pt; color: #666; }
table { width: 100%; border-collapse: collapse; table-layout: fixed; }
thead th { font-size: 9pt; font-weight: 700; text-align: left; padding: 1.6mm 2mm;
  border-bottom: 1.4px solid #1d1d1f; background: #f2f2f4; }
thead { display: table-header-group; }
tr { break-inside: avoid; page-break-inside: avoid; }
td { vertical-align: top; padding: 1.6mm 2mm; border-bottom: 0.6px solid #c9c9cf; }
td.n { width: 11mm; font-size: 8pt; color: #777; text-align: right; padding-right: 2.5mm;
  font-variant-numeric: tabular-nums; padding-top: 2.6mm; }
td.zh { width: 47%; }
td.zh .t { font-size: 11.5pt; line-height: 1.5; }
td.zh .en { font-size: 7.8pt; color: #8a8a90; line-height: 1.35; margin-top: 0.6mm; }
td.zh .note { font-size: 7.8pt; color: #a3460f; line-height: 1.35; margin-top: 0.8mm; }
td.zh .lab { font-size: 7.8pt; color: #8a8a90; }
td.fix { padding: 1.2mm 0 1.2mm 2mm; }
td.fix .box { border: 0.9px solid #9a9aa2; border-radius: 3px; min-height: 13mm; height: 100%; }
tr.h td { border-bottom: none; padding: 4.5mm 0 1.5mm; }
tr.h .sec { font-size: 13pt; font-weight: 700; border-left: 2.2mm solid #2f6fd6; padding-left: 2.5mm; }
tr.h .sec small { font-size: 8.5pt; color: #777; font-weight: 400; margin-left: 2mm; }
tr.hd .t { font-weight: 700; }
.ph { background: #e8eefb; color: #24428f; border-radius: 2px; padding: 0 0.6mm; }
.star { color: #c2410c; font-weight: 700; }
.end { break-before: page; }
.end h2 { font-size: 14pt; margin: 0 0 4mm; }
.lines div { border-bottom: 0.8px solid #b5b5bb; height: 11mm; }
"""


def build_html(rows: list[dict], stamp: str, title: str) -> str:
    titles = {s[0]: (s[1], s[2]) for s in SECTIONS}
    body, current, n = [], None, 0
    for r in rows:
        if r['section'] != current:
            current = r['section']
            zh, en = titles[current]
            body.append(f'<tr class="h"><td colspan="3"><div class="sec">{esc(zh)}'
                        f'<small>{esc(en)}</small></div></td></tr>')
        n += 1
        r['n'] = n
        star = '<span class="star">★ </span>' if r['note'] else ''
        parts = [f'<div class="t">{star}{esc(r["zh"])}</div>']
        if r.get('label'):
            parts.insert(0, f'<div class="lab">{esc(r["label"])}</div>')
        if r['en']:
            parts.append(f'<div class="en">{esc(r["en"])}</div>')
        if r['note']:
            parts.append(f'<div class="note">★ {esc(r["note"])}</div>')
        cls = ' class="hd"' if r.get('heading') else ''
        body.append(f'<tr{cls}><td class="n">{n}</td><td class="zh">{"".join(parts)}</td>'
                    '<td class="fix"><div class="box"></div></td></tr>')
    rules = ''.join(f'<li>{esc(x)}</li>' for x in RULES)
    lines = '<div></div>' * 18
    return f"""<!doctype html><html lang="zh-Hans"><head><meta charset="utf-8">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+SC:wght@400;700&display=block" rel="stylesheet">
<title>{title}</title><style>{CSS}</style></head><body>
<div class="head"><h1>{title}</h1><p class="req">{esc(REQUEST)}</p><ol>{rules}</ol>
<div class="meta">共 {n} 条 · {stamp}</div></div>
<table><thead><tr><th style="width:11mm">#</th><th style="width:47%">我们的文本 Our text</th>
<th>修改（请写清楚）Correction</th></tr></thead><tbody>{''.join(body)}</tbody></table>
<div class="end"><h2>其他意见 Other comments</h2><div class="lines">{lines}</div></div>
</body></html>"""


PRINT_JS = r"""
const { chromium } = require('playwright');
(async () => {
  const [src, out] = process.argv.slice(2);
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.goto('file://' + src, { waitUntil: 'networkidle' });
  await page.evaluate(async () => {
    await document.fonts.ready;
    const text = document.body.innerText;
    await document.fonts.load('400 12px "Noto Sans SC"', text);
    await document.fonts.load('700 12px "Noto Sans SC"', text);
  });
  await page.pdf({
    path: out, format: 'A4', printBackground: true, preferCSSPageSize: true,
    displayHeaderFooter: true, headerTemplate: '<span></span>',
    footerTemplate: '<div style="width:100%;font-size:8px;color:#888;text-align:center;' +
      'font-family:sans-serif">TeddyTales · <span class="pageNumber"></span> / ' +
      '<span class="totalPages"></span></div>',
  });
  await browser.close();
})();
"""


def render(rows: list[dict], stamp: str, title: str, out: Path) -> None:
    page = build_html(rows, stamp, title)
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / 'zh.html'
        src.write_text(page, encoding='utf-8')
        js = Path(tmp) / 'print.js'
        js.write_text(PRINT_JS, encoding='utf-8')
        subprocess.run(['node', str(js), str(src), str(out.resolve())], check=True)
    mapping = out.with_name(out.stem + '-map.csv')
    with mapping.open('w', encoding='utf-8-sig', newline='') as f:
        w = csv.writer(f, delimiter=';', quoting=csv.QUOTE_ALL)
        w.writerow(['№', 'раздел', 'ключ', 'тот же текст ещё в', 'китайский'])
        for r in rows:
            w.writerow([r['n'], r['section'], r['key'], ' '.join(r['also']), r['zh']])
    counts = {}
    for r in rows:
        counts[r['section']] = counts.get(r['section'], 0) + 1
    print(f'{out}: {len(rows)} строк', counts)


def main() -> int:
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'docs/release'
    stamp = sys.argv[2] if len(sys.argv) > 2 else ''
    for name, title, sections in DOCS:
        render(collect(sections), stamp, title, folder / f'zh-proofread-{name}.pdf')
    return 0


if __name__ == '__main__':
    sys.exit(main())
