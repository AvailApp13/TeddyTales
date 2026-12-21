import 'format.dart';
import 'models.dart';

/// Кухня игры — `game_config.kitchen` (миграция 0047, заказчик 17.12):
/// блюда, рецепты (нужные продукты — без порядка, заказчик 21.12 — и обманки), продукты. Формат —
/// `supabase/seed/kitchen.json`. Сохраняет сервер — `admin_kitchen_save`
/// (проверяет то же, что [kitchenProblems], и переносит цены в
/// `game_config.dishes` / `recipes`).
///
/// Поля, которых админка не знает, не теряются: каждая запись хранит
/// исходный JSON и при сохранении только правит в нём свои поля.

const langs = ['ru', 'en', 'zh'];
const langLabels = {'ru': 'RU', 'en': 'EN', 'zh': '中文'};

/// Характеры игры (`BearTrait`) — для «любимое у характеров».
const traits = ['active', 'curious', 'affectionate', 'calm', 'independent', 'reserved'];

final _idPattern = RegExp(r'^[a-z][a-z0-9_]{1,31}$');

List<String> _strings(Object? v) => v is List ? [for (final x in v) '$x'] : <String>[];

/// Название на трёх языках.
class LText {
  LText([Map<String, String>? v]) : v = {...?v};
  factory LText.of(Object? j) => LText({
    for (final e in asMap(j).entries)
      if (e.value != null) e.key: '${e.value}',
  });

  final Map<String, String> v;

  String operator [](String lang) => v[lang] ?? '';
  void operator []=(String lang, String text) => v[lang] = text;

  bool get isEmpty => langs.every((l) => this[l].trim().isEmpty);
  String get ru => this['ru'];

  Json toJson() => Map<String, dynamic>.from(v);
  LText copy() => LText(v);
}

abstract class KItem {
  KItem(Json raw)
    : raw = Map<String, dynamic>.from(raw),
      id = '${raw['id'] ?? ''}',
      emoji = '${raw['emoji'] ?? ''}',
      name = LText.of(raw['name']),
      image = '${raw['image'] ?? ''}';

  final Json raw;
  String id;
  String emoji;
  LText name;
  String image;

  Json toJson() => {
    ...raw,
    'id': id,
    if (emoji.isNotEmpty || raw.containsKey('emoji')) 'emoji': emoji,
    'name': name.toJson(),
    'image': image,
  };
}

class KIngredient extends KItem {
  KIngredient(super.raw);
  factory KIngredient.blank() => KIngredient({'id': '', 'name': {}, 'image': ''});
  KIngredient copy() => KIngredient(toJson());
}

class KDish extends KItem {
  KDish(super.raw)
    : price = toInt(raw['price']),
      food = raw['food'] is num ? raw['food'] as num : num.tryParse('${raw['food']}') ?? 0,
      likes = _strings(raw['likes']),
      hidden = raw['hidden'] == true,
      desc = raw['desc'] == null ? null : LText.of(raw['desc']);

  factory KDish.blank() => KDish({'id': '', 'name': {}, 'image': '', 'price': 5, 'food': 20, 'likes': [], 'hidden': false});

  int price;
  num food;
  List<String> likes;
  bool hidden;
  LText? desc;

  @override
  Json toJson() {
    final j = {
      ...super.toJson(),
      'price': price,
      'food': food,
      'likes': likes,
      'hidden': hidden,
    };
    final d = desc;
    if (d == null || d.isEmpty) {
      if (raw.containsKey('desc') && d != null) j.remove('desc');
    } else {
      j['desc'] = d.toJson();
    }
    return j;
  }

  KDish copy() => KDish(toJson());
}

class KRecipe extends KItem {
  KRecipe(super.raw)
    : difficulty = toInt(raw['difficulty']),
      reward = toInt(raw['reward']),
      food = raw['food'] is num ? raw['food'] as num : num.tryParse('${raw['food']}') ?? 0,
      steps = _strings(raw['steps']),
      decoys = _strings(raw['decoys']),
      hidden = raw['hidden'] == true;

  factory KRecipe.blank() => KRecipe({
    'id': '', 'name': {}, 'image': '', 'difficulty': 1, 'reward': 8, 'food': 20,
    'steps': [], 'decoys': [], 'hidden': false,
  });

  int difficulty;
  int reward;
  num food;
  List<String> steps;
  List<String> decoys;
  bool hidden;

  /// Сколько продуктов будет на столе в мини-игре.
  int get onTable => steps.length + decoys.length;

  @override
  Json toJson() => {
    ...super.toJson(),
    'difficulty': difficulty,
    'reward': reward,
    'food': food,
    'steps': steps,
    'decoys': decoys,
    'hidden': hidden,
  };

  KRecipe copy() => KRecipe(toJson());
}

class Kitchen {
  Kitchen(Json j)
    : raw = Map<String, dynamic>.from(j),
      dishes = asList(j['dishes']).map(KDish.new).toList(),
      recipes = asList(j['recipes']).map(KRecipe.new).toList(),
      ingredients = asList(j['ingredients']).map(KIngredient.new).toList();

  final Json raw;
  final List<KDish> dishes;
  final List<KRecipe> recipes;
  final List<KIngredient> ingredients;

  Json toJson() => {
    ...raw,
    'dishes': [for (final d in dishes) d.toJson()],
    'recipes': [for (final r in recipes) r.toJson()],
    'ingredients': [for (final i in ingredients) i.toJson()],
  };

  Kitchen copy() => Kitchen(toJson());

  KIngredient? ingredient(String id) {
    for (final i in ingredients) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// В каких рецептах есть продукт (нужным или обманкой).
  List<KRecipe> usingIngredient(String id) =>
      [for (final r in recipes) if (r.steps.contains(id) || r.decoys.contains(id)) r];

  int get visibleDishes => dishes.where((d) => !d.hidden).length;
  int get visibleRecipes => recipes.where((r) => !r.hidden).length;
}

/// Код из английского названия: «Rice porridge» → `rice_porridge`.
String suggestId(String english, Iterable<String> taken) {
  var base = english
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (base.isEmpty || !RegExp(r'^[a-z]').hasMatch(base)) base = 'item${base.isEmpty ? '' : '_$base'}';
  if (base.length > 28) base = base.substring(0, 28).replaceAll(RegExp(r'_+$'), '');
  if (base.length < 2) base = '${base}_x';
  var id = base;
  var n = 2;
  final set = taken.toSet();
  while (set.contains(id)) {
    id = '${base}_$n';
    n++;
  }
  return id;
}

// --- Проверки — те же, что делает сервер (admin_kitchen_save) -------------

String? checkId(String id, Iterable<String> others) {
  if (!_idPattern.hasMatch(id)) return 'Код — только латиница, цифры и «_», 2–32 знака, с буквы';
  if (others.contains(id)) return 'Такой код уже есть';
  return null;
}

String? checkName(LText name) {
  for (final l in langs) {
    final t = name[l].trim();
    if (t.isEmpty) return 'Нет названия (${langLabels[l]})';
    if (t.length > 40) return 'Название длиннее 40 знаков (${langLabels[l]})';
  }
  return null;
}

String? checkPrice(int price) {
  if (price < 1 || price > 999) return 'Цена от 1 до 999';
  if (priceHasFour(price)) return 'Без цифры 4 (Китай, ТЗ 10.9)';
  return null;
}

String? checkFood(num food) => food <= 0 || food > 100 ? 'Сытость от 1 до 100' : null;

/// Состав рецепта: нужных продуктов 2–8 без повторов, обманки ≤ 6 и не из нужных, все —
/// из списка продуктов.
String? checkComposition(KRecipe r, Iterable<String> ingredientIds) {
  final known = ingredientIds.toSet();
  if (r.steps.length < 2 || r.steps.length > 8) return 'Нужных продуктов от 2 до 8';
  if (r.steps.toSet().length != r.steps.length) return 'Один продукт дважды в нужных';
  if (r.decoys.length > 6) return 'Обманок не больше 6';
  if (r.steps.any(r.decoys.contains)) return 'Продукт и в нужных, и в обманках';
  if ([...r.steps, ...r.decoys].any((x) => !known.contains(x))) {
    return 'В составе продукт, которого нет в списке продуктов';
  }
  return null;
}

String? checkDish(KDish d, Iterable<String> otherIds) =>
    checkId(d.id, otherIds) ??
    checkName(d.name) ??
    (d.image.isEmpty ? 'Нет картинки' : null) ??
    checkPrice(d.price) ??
    checkFood(d.food) ??
    (d.likes.any((t) => !traits.contains(t)) ? 'Неизвестный характер' : null);

String? checkRecipe(KRecipe r, Iterable<String> otherIds, Iterable<String> ingredientIds) =>
    checkId(r.id, otherIds) ??
    checkName(r.name) ??
    (r.image.isEmpty ? 'Нет картинки' : null) ??
    (r.difficulty < 1 || r.difficulty > 3 ? 'Сложность 1–3' : null) ??
    (r.reward < 0 || r.reward > 999 ? 'Награда от 0 до 999' : null) ??
    checkFood(r.food) ??
    checkComposition(r, ingredientIds);

String? checkIngredient(KIngredient i, Iterable<String> otherIds) =>
    checkId(i.id, otherIds) ?? checkName(i.name) ?? (i.image.isEmpty ? 'Нет картинки' : null);

/// Все нарушения кухни целиком — пустой список, если сервер её примет.
List<String> kitchenProblems(Kitchen k) {
  final out = <String>[];
  final ingIds = <String>[];
  for (final i in k.ingredients) {
    final p = checkIngredient(i, ingIds);
    if (p != null) out.add('Продукт «${i.name.ru.isEmpty ? i.id : i.name.ru}»: $p');
    ingIds.add(i.id);
  }
  final dishIds = <String>[];
  for (final d in k.dishes) {
    final p = checkDish(d, dishIds);
    if (p != null) out.add('Блюдо «${d.name.ru.isEmpty ? d.id : d.name.ru}»: $p');
    dishIds.add(d.id);
  }
  if (k.visibleDishes == 0) out.add('На кухне должно остаться хотя бы одно блюдо');
  final recipeIds = <String>[];
  for (final r in k.recipes) {
    final p = checkRecipe(r, recipeIds, ingIds);
    if (p != null) out.add('Рецепт «${r.name.ru.isEmpty ? r.id : r.name.ru}»: $p');
    recipeIds.add(r.id);
  }
  return out;
}
