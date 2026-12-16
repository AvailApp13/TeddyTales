#!/usr/bin/env python3
"""Каталог вещей для приложения TeddyTales Admin.

Читает каталог игры `lib/game/shop_items.dart` (id, группа, вид, название,
цена, есть ли картинка, снята ли) и пишет `admin_app/assets/catalog.json`;
картинки вещей копирует в `admin_app/assets/items/` — так же, как их находит
игра (`ShopItem.image`): стены и полы — `assets/rooms/nursery/swatches/<id>.webp`,
остальное — `assets/shop/items/<id>.webp`.

Запуск из корня репозитория: python3 tool/admin_catalog.py
Каталог меняется в игре — запустить снова и закоммитить admin_app/assets.
"""
import json
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / 'lib/game/shop_items.dart'
OUT = ROOT / 'admin_app/assets'

# Вкладки админки: группа игры → раздел. Одежда — в конце (заказчик 10.10),
# в админке её пока нет.
SECTIONS = [
    ('walls', 'Обои', ['walls']),
    ('floors', 'Полы', ['floors']),
    ('rugs', 'Ковры', ['rugs']),
    ('furniture', 'Мебель', ['beds', 'chairs', 'seats', 'dressers', 'wardrobes',
                             'tables', 'baskets', 'shelves', 'lamps']),
    ('decor', 'Декор', ['pictures', 'clocks', 'garlands', 'plants', 'flowers',
                        'pillows']),
    ('toys', 'Игрушки', ['plush', 'houses', 'toys']),
]
SURFACE_KINDS = {'wallpaper', 'floor'}
WEARABLE_KINDS = {'outfit', 'top', 'bottom', 'headwear', 'shoes', 'accessory'}


def parse(text):
    items = []
    for block in re.finditer(r'ShopItem\((.*?)\n\s*\),', text, re.S):
        body = block.group(1)

        def field(name, pattern=r"'([^']*)'"):
            m = re.search(rf'\b{name}:\s*' + pattern, body)
            return m.group(1) if m else None

        item_id = field('id')
        if not item_id:
            continue
        items.append({
            'id': item_id,
            'group': field('group', r'ItemGroup\.(\w+)'),
            'kind': field('kind', r'ItemKind\.(\w+)'),
            'title': field('title'),
            'price': int(field('price', r'(\d+)') or 0),
            'photo': field('photo', r'(true|false)') == 'true',
            'withdrawn': field('withdrawn', r'(true|false)') == 'true',
        })
    return items


def main():
    items = parse(SRC.read_text(encoding='utf-8'))
    if len(items) < 50:
        sys.exit(f'Разобрано только {len(items)} вещей — формат shop_items.dart поменялся?')

    images = OUT / 'items'
    images.mkdir(parents=True, exist_ok=True)
    for old in images.glob('*.webp'):
        old.unlink()

    section_of = {g: key for key, _, groups in SECTIONS for g in groups}
    out = []
    copied = 0
    for it in items:
        image = None
        if it['photo']:
            src = (ROOT / 'assets/rooms/nursery/swatches' / f"{it['id']}.webp"
                   if it['kind'] in SURFACE_KINDS
                   else ROOT / 'assets/shop/items' / f"{it['id']}.webp")
            if src.exists():
                shutil.copyfile(src, images / src.name)
                image = f'assets/items/{src.name}'
                copied += 1
        out.append({
            'id': it['id'],
            'group': it['group'],
            'kind': it['kind'],
            'section': section_of.get(it['group']),
            'title': it['title'],
            'price': it['price'],
            'image': image,
            'withdrawn': it['withdrawn'],
            'wearable': it['kind'] in WEARABLE_KINDS,
        })

    catalog = {
        'sections': [{'key': k, 'title': t} for k, t, _ in SECTIONS],
        'items': out,
    }
    (OUT / 'catalog.json').write_text(
        json.dumps(catalog, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    shown = sum(1 for i in out if i['section'] and i['image'] and not i['withdrawn'])
    print(f'Вещей: {len(out)}, с картинкой скопировано: {copied}, в разделах админки: {shown}')


if __name__ == '__main__':
    main()
