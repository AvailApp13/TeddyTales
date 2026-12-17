#!/usr/bin/env python3
"""Каталог вещей для приложения TeddyTales Admin.

Читает каталог игры `lib/game/shop_items.dart` (id, группа, вид, название,
цена, есть ли картинка, снята ли) и пишет `admin_app/assets/catalog.json`;
картинки вещей копирует в `admin_app/assets/items/` — так же, как их находит
игра (`ShopItem.image`): стены и полы — `assets/rooms/nursery/swatches/<id>.webp`,
остальное — `assets/shop/items/<id>.webp`.

Ещё (заказчик 17.12, «Товары» в четыре раздела):
- одежда (`ItemCatalog.clothes`) — `clothes` в catalog.json: группа, вид,
  стадия `suitsFrom`, значок вместо картинки (картинок одежды ещё нет);
- ванная — `bath`: стены, полы и коврик из `lib/game/bath_layers.dart`,
  превью вырезается из слоя (`assets/items/bath_<id>.webp`);
- кухня — картинки блюд, рецептов и продуктов игры копируются в
  `admin_app/assets/kitchen/` (в данных кухни они — `asset:<путь>`).

Запуск из корня репозитория: python3 tool/admin_catalog.py
Каталог меняется в игре — запустить снова и закоммитить admin_app/assets.
"""
import json
import re
import shutil
import sys
from pathlib import Path

from PIL import Image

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
            'suitsFrom': field('suitsFrom', r'BearStage\.(\w+)') or 'newborn',
        })
    return items


# Одежда: группы магазина и значок вместо картинки.
CLOTHES_GROUPS = [
    ('outfits', 'Комплекты'),
    ('tops', 'Верх'),
    ('bottoms', 'Низ'),
    ('hats', 'Головные уборы'),
    ('shoes', 'Обувь'),
    ('extras', 'Аксессуары'),
]
CLOTHES_ICONS = {
    'out_yellow': '👕', 'out_sailor': '⚓', 'out_bear': '🐻', 'out_berry': '🍓',
    'out_bee': '🐝', 'out_glasses': '👓', 'out_winter': '🧣', 'out_sport': '⚽',
    'top_rose': '🧶', 'top_sage': '🧥', 'top_blue': '👕', 'bot_yellow': '🩳',
    'bot_blue': '👖', 'bot_skirt': '👗', 'hat_cap': '🧢', 'acc_bow': '🎀',
}
KIND_ICONS = {'outfit': '👕', 'top': '👚', 'bottom': '👖', 'headwear': '🧢',
              'shoes': '👟', 'accessory': '🎀'}

# Ванная: названия вариантов (слои — lib/game/bath_layers.dart).
BATH_TITLES = {
    'wall_tile_blue': 'Голубая плитка', 'wall_tile_mint': 'Мятная плитка',
    'wall_tile_rose': 'Розовая плитка', 'wall_tile_lavender': 'Лавандовая плитка',
    'wall_tile_cream': 'Кремовая плитка', 'wall_tile_cornflower': 'Васильковая плитка',
    'wall_tile_white': 'Белая плитка', 'wall_plain_white': 'Белая стена',
    'floor_tile_sand': 'Песочная плитка', 'floor_tile_cream': 'Кремовая плитка',
    'floor_tile_white': 'Белая плитка', 'floor_tile_checker': 'Плитка «шахматка»',
    'floor_tile_peach': 'Персиковая плитка', 'floor_tile_grey': 'Серая плитка',
    'rug': 'Коврик',
}
# Сейчас в игре — фон ванной собран из них (bath_layers.dart).
BATH_DEFAULT = {'wall_tile_blue', 'floor_tile_sand', 'rug'}


def bath_items():
    text = (ROOT / 'lib/game/bath_layers.dart').read_text(encoding='utf-8')

    def keys(name):
        body = re.search(rf'{name} = \{{(.*?)\n\}};', text, re.S).group(1)
        return re.findall(r"^  '(\w+)': BathLayer", body, re.M)

    out = []
    images = OUT / 'items'
    for kind, ids in (('wall', keys('bathWalls')), ('floor', keys('bathFloors')), ('rug', ['rug'])):
        for layer in ids:
            src = ROOT / 'assets/rooms/bath3d' / f'{layer}.webp'
            im = Image.open(src).convert('RGBA')
            w, h = im.size
            if kind == 'wall':
                # Середина верхней части: плитка с тенями, без предметов.
                box = (int(w * 0.36), int(h * 0.08), int(w * 0.64), int(h * 0.27))
            elif kind == 'floor':
                # Середина нижней части пола.
                box = (int(w * 0.36), int(h * 0.55), int(w * 0.64), int(h * 0.98))
            else:
                box = im.getchannel('A').getbbox()
            crop = im.crop(box)
            crop.thumbnail((320, 320), Image.LANCZOS)
            name = f'bath_{layer}.webp'
            crop.save(images / name, 'WEBP', quality=88)
            out.append({
                'id': f'bath_{layer}',
                'layer': layer,
                'kind': kind,
                'title': BATH_TITLES.get(layer, layer),
                'price': 0,
                'image': f'assets/items/{name}',
                'default': layer in BATH_DEFAULT,
            })
    return out


def copy_kitchen():
    """Картинки кухни игры — как `asset:<путь>` в данных кухни."""
    src = ROOT / 'assets/rooms/kitchen'
    dst = OUT / 'kitchen'
    n = 0
    for sub in ('dishes', 'recipes', 'ingredients'):
        (dst / sub).mkdir(parents=True, exist_ok=True)
        for old in (dst / sub).glob('*.webp'):
            old.unlink()
        for f in sorted((src / sub).glob('*.webp')):
            shutil.copyfile(f, dst / sub / f.name)
            n += 1
    return n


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

    clothes = [
        {
            'id': it['id'],
            'group': it['group'],
            'kind': it['kind'],
            'title': it['title'],
            'price': it['price'],
            'suitsFrom': it['suitsFrom'],
            'icon': CLOTHES_ICONS.get(it['id'], KIND_ICONS.get(it['kind'], '👕')),
        }
        for it in items if it['kind'] in WEARABLE_KINDS
    ]
    bath = bath_items()
    kitchen_images = copy_kitchen()

    catalog = {
        'sections': [{'key': k, 'title': t} for k, t, _ in SECTIONS],
        'items': out,
        'clothesGroups': [{'key': k, 'title': t} for k, t in CLOTHES_GROUPS],
        'clothes': clothes,
        'bath': bath,
    }
    (OUT / 'catalog.json').write_text(
        json.dumps(catalog, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    shown = sum(1 for i in out if i['section'] and i['image'] and not i['withdrawn'])
    print(f'Вещей: {len(out)}, с картинкой скопировано: {copied}, в разделах админки: {shown}; '
          f'одежда: {len(clothes)}, ванная: {len(bath)}, картинок кухни: {kitchen_images}')


if __name__ == '__main__':
    main()
