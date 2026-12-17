"""Кухня из игры — в JSON для сервера (game_config.kitchen, заказчик 17.12).

Читает встроенный каталог `lib/game/food.dart`, названия и описания на трёх
языках из `lib/l10n/app_*.arb` и любимые блюда характеров. Пишет
`supabase/seed/kitchen.json` — первую версию кухни на сервере, точь-в-точь
как встроенная в игру (игрок разницы не увидит). Дальше кухню правят в
админке, а этот файл не трогают.

Картинки: `asset:<путь под assets/rooms/kitchen/>` — встроенная в игру,
`https://…` — загруженная из админки в хранилище `kitchen`.
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
FOOD = (ROOT / 'lib/game/food.dart').read_text(encoding='utf-8')
L10N = (ROOT / 'lib/l10n/food_l10n.dart').read_text(encoding='utf-8')
ARB = {lang: json.loads((ROOT / f'lib/l10n/app_{lang}.arb').read_text(encoding='utf-8'))
       for lang in ('ru', 'en', 'zh')}


def names(key):
    return {lang: ARB[lang][key] for lang in ('ru', 'en', 'zh')}


def switch_keys(func):
    body = re.search(rf'String {func}\(.*?\n\}};', L10N, re.S).group(0)
    return dict(re.findall(r"'([^']+)' => l10n\.(\w+)", body))


dish_key = switch_keys('dishName')
desc_key = switch_keys('dishDescription')
recipe_key = switch_keys('recipeName')
ingr_key = dict(re.findall(r"'([^']+)' => l10n\.(ingredient\w+)", L10N))  # русское → ключ

fav = {}
for trait, ids in re.findall(r'BearTrait\.(\w+): \[([^\]]*)\]', FOOD):
    for i in re.findall(r"'(\w+)'", ids):
        fav.setdefault(i, []).append(trait)

dishes = []
for m in re.finditer(r"Dish\(id: '(\w+)', emoji: '([^']+)', title: '([^']+)', price: (\d+), foodGain: ([\d.]+)\)", FOOD):
    i, emoji, title, price, food = m.groups()
    d = {'id': i, 'emoji': emoji, 'name': names(dish_key[i]), 'price': int(price),
         'food': float(food), 'image': f'asset:dishes/{i}.webp', 'likes': fav.get(i, []),
         'hidden': False}
    if i in desc_key:
        d['desc'] = names(desc_key[i])
    dishes.append(d)

recipe_images = {'meat': 'dishes/chicken.webp', 'veggie': 'recipes/pasta_mushrooms.webp',
                 'fruit_salad': 'dishes/fruit.webp'}
ingredients = {}
recipes = []
block = FOOD[FOOD.index('static const List<Recipe> recipes'):FOOD.index('static Dish dishById')]
for r in re.split(r'\n    Recipe\(', block)[1:]:
    get = lambda f: re.search(rf"{f}: '?([^',\n]+)'?,", r).group(1)
    i = get('id')

    def ingr(section):
        part = re.search(rf'{section}: \[(.*?)\]', r, re.S).group(1)
        out = []
        for iid, emoji, title in re.findall(r"Ingredient\('(\w+)', '([^']+)', '([^']+)'\)", part):
            ingredients.setdefault(iid, {'id': iid, 'emoji': emoji, 'name': names(ingr_key[title]),
                                         'image': f'asset:ingredients/{iid}.webp'})
            out.append(iid)
        return out

    recipes.append({'id': i, 'emoji': get('emoji'), 'name': names(recipe_key[i]),
                    'difficulty': int(get('difficulty')), 'reward': int(get('reward')),
                    'food': float(get('foodGain')),
                    'image': 'asset:' + recipe_images.get(i, f'dishes/{i}.webp'),
                    'steps': ingr('steps'), 'decoys': ingr('distractors'), 'hidden': False})

for iid in ingredients:
    assert (ROOT / f'assets/rooms/kitchen/ingredients/{iid}.webp').exists(), iid
out = {'version': 1, 'dishes': dishes, 'recipes': recipes,
       'ingredients': sorted(ingredients.values(), key=lambda x: x['name']['ru'])}
path = ROOT / 'supabase/seed/kitchen.json'
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
print(f'{len(dishes)} блюд, {len(recipes)} рецептов, {len(ingredients)} продуктов → {path.relative_to(ROOT)}')
