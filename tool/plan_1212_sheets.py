#!/usr/bin/env python3
"""Листы кадров «было / стало» к списку по TestFlight 12.12, пункты 8–10.

Кадры снимает `test/frames/plan_1212_frames_test.dart` (переменная
TT_FRAMES_OUT) — один раз на коде до правок («было»), один раз после
(«стало»). Этот скрипт раскладывает их по листам:

    python3 tool/plan_1212_sheets.py <папка «было»> <папка «стало»> <куда>

Rive-мишка в тестовом рендере не рисуется — об этом строка внизу листа.
"""

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
BOLD = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'

BG = (250, 246, 240)
INK = (52, 40, 32)
MUTED = (120, 104, 92)
WAS = (190, 70, 60)
NOW = (60, 140, 80)
ARROW = (230, 40, 90)

FRAME_H = 520
GAP = 18
LABEL_W = 240
CAPTION_H = 64
NOTE = ('Кадры — тестовый рендер приложения (flutter test, тот же код, что в '
        'сборке). Rive-мишка в нём не рисуется (движка Rive без графики здесь '
        'нет): мишки не видно или видна только кофта и лапы. Комнаты, кольца, '
        'блюда, кнопки и окна — настоящие.')


def font(size, bold=False):
    return ImageFont.truetype(BOLD if bold else FONT, size)


def frames(root: Path, scenario: str):
    path = root / f'{scenario}.json'
    if not path.exists():
        return []
    return [dict(f, path=root / f['file']) for f in json.loads(path.read_text())]


def wrap(draw, text, fnt, width):
    lines, line = [], ''
    for word in text.split():
        probe = f'{line} {word}'.strip()
        if draw.textlength(probe, font=fnt) <= width:
            line = probe
        else:
            if line:
                lines.append(line)
            line = word
    if line:
        lines.append(line)
    return lines


def tile(frame, height):
    img = Image.open(frame['path']).convert('RGB')
    k = height / img.height
    img = img.resize((round(img.width * k), height), Image.LANCZOS)
    arrow = frame.get('arrow')
    if arrow:
        d = ImageDraw.Draw(img)
        x0, y0, x1, y1 = (v * k for v in arrow)
        d.line([(x0, y0), (x1, y1)], fill=ARROW, width=5)
        d.ellipse([x0 - 8, y0 - 8, x0 + 8, y0 + 8], outline=ARROW, width=4)
        sign = 1 if x1 > x0 else -1
        d.polygon([(x1, y1), (x1 - sign * 18, y1 - 11), (x1 - sign * 18, y1 + 11)],
                  fill=ARROW)
    return img


def sheet(title, rows, out: Path, subtitle='', frame_h=FRAME_H):
    """rows: [(подпись ряда, цвет, [кадры])]."""
    rows = [r for r in rows if r[2]]
    if not rows:
        return None
    tiles = [[tile(f, frame_h) for f in r[2]] for r in rows]
    width = LABEL_W + max(sum(t.width for t in ts) + GAP * len(ts) for ts in tiles) + GAP
    head = 96 if subtitle else 70
    height = head + sum(frame_h + CAPTION_H + GAP for _ in rows) + 90
    img = Image.new('RGB', (width, height), BG)
    d = ImageDraw.Draw(img)
    d.text((GAP, 18), title, fill=INK, font=font(28, bold=True))
    if subtitle:
        d.text((GAP, 58), subtitle, fill=MUTED, font=font(17))
    y = head
    for (label, color, fs), ts in zip(rows, tiles):
        for i, line in enumerate(wrap(d, label, font(20, bold=True), LABEL_W - 2 * GAP)):
            d.text((GAP, y + 12 + i * 26), line, fill=color, font=font(20, bold=True))
        x = LABEL_W
        for f, t in zip(fs, ts):
            img.paste(t, (x, y))
            d.rectangle([x - 1, y - 1, x + t.width, y + frame_h], outline=(210, 200, 190))
            for i, line in enumerate(wrap(d, f['caption'], font(16), t.width)[:3]):
                d.text((x, y + frame_h + 6 + i * 19), line, fill=INK, font=font(16))
            x += t.width + GAP
        y += frame_h + CAPTION_H + GAP
    for i, line in enumerate(wrap(d, NOTE, font(15), width - 2 * GAP)):
        d.text((GAP, y + i * 19), line, fill=MUTED, font=font(15))
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out, optimize=True)
    return out


def main():
    was, now, out = (Path(a) for a in sys.argv[1:4])
    made = [
        sheet('Пункт 8. Дуга блюд после еды', [
            ('Было', WAS, frames(was, 'p8')),
            ('Стало', NOW, frames(now, 'p8')),
            ('Стало: сытый', NOW, frames(now, 'p8_full')),
        ], out / 'p8-dishes.png',
            '390×844, мальчик «Подрастающий», «Еда» 90 % — одно блюдо, и шкала полна'),
        sheet('Пункт 9. Кольца ухода', [
            ('Было', WAS, frames(was, 'p9')),
            ('Стало', NOW, frames(now, 'p9')),
            ('Было: свёрнуто, мишка поел', WAS, frames(was, 'p9_feed')),
            ('Стало: свёрнуто, мишка поел', NOW, frames(now, 'p9_feed')),
        ], out / 'p9-rings.png',
            '390×844: запуск, 3 с, крестик, смена комнаты, круг; ниже — пузырь '
            'сытости при свёрнутом ряде (стало: летит в общий круг, ряд не '
            'раскрывается)'),
        sheet('Пункт 9. Кольца через 4 с после запуска — все экраны', [
            ('Было', WAS, [f for s in ('375x667', '390x844', '430x932', '820x1180')
                           for f in frames(was, f'p9_screens_{s}')]),
            ('Стало', NOW, [f for s in ('375x667', '390x844', '430x932', '820x1180')
                            for f in frames(now, f'p9_screens_{s}')]),
        ], out / 'p9-rings-screens.png'),
        sheet('Пункт 10. Свайп по комнатам', [
            ('Было', WAS, frames(was, 'p10')),
            ('Стало', NOW, frames(now, 'p10')),
        ], out / 'p10-swipe.png',
            'Порядок как у колец: игровая → кухня → ванная → спальня; на краях — '
            'остановка (решение заказчика 12.12). Стрелка — путь пальца'),
        sheet('Пункт 10. Где свайп комнату не меняет (стало)', [
            ('Стало', NOW, frames(now, 'p10_blocked')[:5]),
            ('Стало', NOW, frames(now, 'p10_blocked')[5:]),
        ], out / 'p10-blocked.png',
            'Сам сон свайп не останавливает — как кольца; ждёт только засыпание '
            '(отсчёт) и пробуждение'),
        sheet('Пункт 10. Свайп на разных стадиях и экранах (стало)', [
            ('Мальчик, новорождённый', NOW, frames(now, 'p10_newborn_boy')),
            ('Девочка, новорождённая', NOW, frames(now, 'p10_newborn_girl')),
            ('Девочка, малышка (стадия 2)', NOW, frames(now, 'p10_baby_girl')),
            ('Девочка, «Взрослый»', NOW, frames(now, 'p10_adult_girl')),
            ('Мальчик, 375×667', NOW, frames(now, 'p10_small')),
            ('Мальчик, 430×932', NOW, frames(now, 'p10_large')),
            ('Мальчик, планшет 820×1180', NOW, frames(now, 'p10_tablet')),
        ], out / 'p10-stages-screens.png',
            'Свайп влево из игровой: кухня → ванная → спальня (у новорождённого — '
            'колыбель). Остальные стадии и экраны — в тестах', frame_h=400),
    ]
    for path in made:
        if path:
            print(path)


if __name__ == '__main__':
    main()
