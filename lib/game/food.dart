/// Еда: 10 готовых блюд и 5 рецептов с мини-играми (КП 8).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../bear/bear_rig_spec.dart' show BearTrait;

/// То, что ставится на стол кухни дугой: готовое блюдо или рецепт. У
/// каждого — картинка тарелки без фона в ракурсе кухни.
abstract interface class TablePlate {
  String get id;
  String get image;
}

/// Цены блюд и награды рецептов с сервера (КП 15.3, 15.4): настройки
/// `dishes` и `recipes` в `game_config`, их правят в панели управления.
/// Списывает и начисляет монеты всё равно сервер — здесь только то, что
/// приложение показывает, чтобы на табло стояло то же число, что спишется.
abstract final class FoodPrices {
  static Map<String, dynamic> _dishes = const {};
  static Map<String, dynamic> _recipes = const {};

  /// Взять цены из настроек сервера: `{dishes: {id: {price, food}},
  /// recipes: {id: {reward, food}}}`. Чего нет — остаётся из каталога.
  static void apply(Map<String, dynamic> config) {
    final dishes = config['dishes'];
    final recipes = config['recipes'];
    if (dishes is Map) _dishes = Map<String, dynamic>.from(dishes);
    if (recipes is Map) _recipes = Map<String, dynamic>.from(recipes);
  }

  /// Забыть цены сервера — для тестов.
  static void reset() {
    _dishes = const {};
    _recipes = const {};
  }

  static num? _field(Map<String, dynamic> table, String id, String field) {
    final row = table[id];
    if (row is! Map) return null;
    final value = row[field];
    return value is num ? value : null;
  }

  static int? dishPrice(String id) => _field(_dishes, id, 'price')?.round();
  static double? dishFood(String id) => _field(_dishes, id, 'food')?.toDouble();
  static int? recipeReward(String id) =>
      _field(_recipes, id, 'reward')?.round();
  static double? recipeFood(String id) =>
      _field(_recipes, id, 'food')?.toDouble();
}

/// «Я сыт!» (КП 6.4; макет 12.12, заказчик: вариант А, порог 95 %): с какой
/// «Еды» сытый мишка отказывается от блюда, рецепта и бутылочки.
///
/// Порог — на сервере, `game_config.food_rules.refuse_at` (миграция 0016):
/// там же им пользуется `check_hungry` в `feed_dish` и `complete_recipe`
/// (отказ — ошибка `TT409` «Мишка сыт», ничего не списано и не начислено).
/// Приложение читает его вместе с ценами при входе и отказывает само, до
/// всяких списаний: мишка мотает головой, облачко «Спасибо, я сыт!»
/// (`docs/rive-bear.md`, «Я сыт!»). `0` — отказа нет, как до 12.12; пока на
/// сервере 0, сборка с отказом ведёт себя по-прежнему. Порог правится в
/// панели, без сборки.
///
/// Сервер ответил «сыт», а телефон думал иначе (порог поставили, пока
/// приложение было открыто) — мост к серверу перечитывает настройки
/// (`ProgressSync`), и дальше отказ — сразу на телефоне.
abstract final class FoodRules {
  static double _refuseAt = 0;

  /// Порог «Еды», 0–100; `0` — отказ выключен.
  static double get refuseAt => _refuseAt;

  /// Взять порог из настроек сервера: `{food_rules: {refuse_at: 95}}`. Нет
  /// настройки или она не числом — остаётся прежний.
  static void apply(Map<String, dynamic> config) {
    final rules = config['food_rules'];
    if (rules is! Map) return;
    final at = rules['refuse_at'];
    if (at is num) _refuseAt = at.toDouble().clamp(0.0, 100.0);
  }

  /// Сыт ли мишка при «Еде» [food] — так же, как считает сервер
  /// (`food >= refuse_at`, порог больше нуля).
  static bool refuses(double food) => _refuseAt > 0 && food >= _refuseAt;

  /// Забыть порог сервера — для тестов.
  static void reset() => _refuseAt = 0;
}

/// Название на языке игрока из названий кухни с сервера (`{ru, en, zh}`);
/// `null` — названий нет, берётся из переводов приложения.
String? kitchenName(Map<String, String>? names, String locale) {
  if (names == null) return null;
  final lang = locale.split(RegExp('[_-]')).first;
  final text = names[lang] ?? names['ru'];
  return (text == null || text.trim().isEmpty) ? null : text;
}

/// Картинка кухни по ссылке с сервера: `asset:<путь под
/// assets/rooms/kitchen/>` — встроенная в игру, `https://…` — загруженная
/// из админки в хранилище `kitchen` (заказчик 17.12).
String kitchenImage(String ref) {
  if (ref.startsWith('http://') || ref.startsWith('https://')) return ref;
  final path = ref.startsWith('asset:') ? ref.substring(6) : ref;
  return 'assets/rooms/kitchen/$path';
}

/// Картинка из сети, а не из сборки.
bool isNetworkImage(String path) =>
    path.startsWith('http://') || path.startsWith('https://');

/// Готовое блюдо из вкладки «Готовые блюда» (КП 8.2).
class Dish implements TablePlate {
  const Dish({
    required this.id,
    required this.emoji,
    required this.title,
    required int price,
    required double foodGain,
    this.names,
    this.descriptions,
    this.imageRef,
    this.likes,
  }) : _price = price,
       _foodGain = foodGain;

  @override
  final String id;
  final String emoji;
  final String title;

  /// Названия и описания на трёх языках — у блюд с сервера (админка).
  final Map<String, String>? names;
  final Map<String, String>? descriptions;

  /// Картинка с сервера ([kitchenImage]); `null` — встроенная по [id].
  final String? imageRef;

  /// У каких характеров это любимое блюдо (с сервера).
  final List<String>? likes;

  final int _price;
  final double _foodGain;

  /// Цена в монетах. КП 8.2 задаёт вилку 5–15. Правится в панели
  /// управления (КП 15.3, 15.4) и приезжает с сервера ([FoodPrices]);
  /// значение здесь — на случай, когда сервера нет.
  int get price => FoodPrices.dishPrice(id) ?? _price;

  /// Насколько поднимается показатель «Еда» — тоже с сервера.
  double get foodGain => FoodPrices.dishFood(id) ?? _foodGain;

  /// Картинка блюда для стола на кухне: тарелка без фона, в стиле и
  /// ракурсе кухни (Higgsfield, 24.09).
  @override
  String get image => imageRef != null
      ? kitchenImage(imageRef!)
      : 'assets/rooms/kitchen/dishes/$id.webp';
}

/// Ингредиент мини-игры готовки.
class Ingredient {
  const Ingredient(
    this.id,
    this.emoji,
    this.title, {
    this.names,
    this.imageRef,
  });

  final String id;
  final String emoji;
  final String title;

  /// Названия на трёх языках — у продуктов с сервера (админка).
  final Map<String, String>? names;

  /// Картинка с сервера ([kitchenImage]); `null` — встроенная по [id].
  final String? imageRef;

  /// Картинка продукта под столом кухни (Higgsfield, 24.09; заказчик
  /// утвердил все 23).
  String get image => imageRef != null
      ? kitchenImage(imageRef!)
      : 'assets/rooms/kitchen/ingredients/$id.webp';
}

/// Рецепт из вкладки «Приготовить» (КП 8.3, 8.5).
class Recipe implements TablePlate {
  const Recipe({
    required this.id,
    required this.emoji,
    required this.title,
    required this.difficulty,
    required int reward,
    required double foodGain,
    required this.steps,
    required this.distractors,
    this.names,
    this.imageRef,
  }) : _reward = reward,
       _foodGain = foodGain;

  /// Названия на трёх языках — у рецептов с сервера (админка).
  final Map<String, String>? names;

  /// Картинка с сервера ([kitchenImage]); `null` — встроенная.
  final String? imageRef;

  @override
  final String id;
  final String emoji;
  final String title;

  /// Уровень сложности 1–3, показывается звёздами (КП 8.3).
  final int difficulty;

  final int _reward;
  final double _foodGain;

  /// Награда в монетах за успешное приготовление. Правится в панели
  /// управления и приезжает с сервера ([FoodPrices]).
  int get reward => FoodPrices.recipeReward(id) ?? _reward;

  double get foodGain => FoodPrices.recipeFood(id) ?? _foodGain;

  /// Ингредиенты в правильном порядке. КП 8.4 требует именно
  /// последовательность, а не просто набор.
  final List<Ingredient> steps;

  /// Лишние ингредиенты — их выбор считается ошибкой.
  final List<Ingredient> distractors;

  /// Всё, что показывается на экране мини-игры.
  List<Ingredient> get allChoices => [...steps, ...distractors];

  /// Готовое блюдо на столе — того же размера и ракурса, что готовые блюда.
  /// Печенье, сэндвич и фруктовый салат берут картинки готовых блюд,
  /// «Курица с овощами» — готовое блюдо «Курица» (Ирина 28.09); пасты с
  /// грибами среди готовых нет — своя картинка.
  @override
  String get image => imageRef != null
      ? kitchenImage(imageRef!)
      : switch (id) {
          'meat' => 'assets/rooms/kitchen/dishes/chicken.webp',
          'veggie' => 'assets/rooms/kitchen/recipes/pasta_mushrooms.webp',
          'fruit_salad' => 'assets/rooms/kitchen/dishes/fruit.webp',
          _ => 'assets/rooms/kitchen/dishes/$id.webp',
        };
}

/// Кухня с сервера (заказчик 17.12, `game_config.kitchen`, миграция 0047):
/// блюда, рецепты с составом и продукты из админки, только видимые.
class KitchenMenu {
  const KitchenMenu({
    required this.dishes,
    required this.recipes,
    required this.likes,
  });

  final List<Dish> dishes;
  final List<Recipe> recipes;

  /// Любимые блюда характера — из отметок «любимое у характеров».
  final Map<String, List<String>> likes;

  /// Разобрать `game_config.kitchen`. Что-то не сходится (рецепт ссылается
  /// на неизвестный продукт, нет ни одного блюда) — `null`: игра остаётся
  /// на встроенной кухне, а не показывает сломанную.
  static KitchenMenu? parse(Object? raw) {
    try {
      if (raw is! Map) return null;
      Map<String, String>? names(Object? v) => v is Map
          ? {for (final e in v.entries) '${e.key}': '${e.value}'}
          : null;
      String text(Map<String, String>? n) => n?['ru'] ?? '';
      bool shown(Map m) => m['hidden'] != true;

      final ingredients = <String, Ingredient>{};
      for (final m in (raw['ingredients'] as List).cast<Map>()) {
        final id = m['id'] as String;
        final n = names(m['name']);
        ingredients[id] = Ingredient(
          id,
          (m['emoji'] as String?) ?? '🍽',
          text(n),
          names: n,
          imageRef: m['image'] as String?,
        );
      }
      final dishes = <Dish>[];
      final likes = <String, List<String>>{};
      for (final m in (raw['dishes'] as List).cast<Map>()) {
        if (!shown(m)) continue;
        final id = m['id'] as String;
        final n = names(m['name']);
        final like = [for (final t in (m['likes'] as List?) ?? const []) '$t'];
        for (final t in like) {
          (likes[t] ??= []).add(id);
        }
        dishes.add(
          Dish(
            id: id,
            emoji: (m['emoji'] as String?) ?? '🍽',
            title: text(n),
            price: (m['price'] as num).round(),
            foodGain: (m['food'] as num).toDouble(),
            names: n,
            descriptions: names(m['desc']),
            imageRef: m['image'] as String?,
            likes: like,
          ),
        );
      }
      final recipes = <Recipe>[];
      for (final m in (raw['recipes'] as List).cast<Map>()) {
        if (!shown(m)) continue;
        List<Ingredient> list(Object? ids) => [
          for (final id in (ids as List?) ?? const []) ingredients['$id']!,
        ];
        final n = names(m['name']);
        final steps = list(m['steps']);
        if (steps.length < 2) return null;
        recipes.add(
          Recipe(
            id: m['id'] as String,
            emoji: (m['emoji'] as String?) ?? '🍽',
            title: text(n),
            difficulty: ((m['difficulty'] as num?) ?? 1).round().clamp(1, 3),
            reward: ((m['reward'] as num?) ?? 0).round(),
            foodGain: ((m['food'] as num?) ?? 0).toDouble(),
            steps: steps,
            distractors: list(m['decoys']),
            names: n,
            imageRef: m['image'] as String?,
          ),
        );
      }
      if (dishes.isEmpty) return null;
      return KitchenMenu(dishes: dishes, recipes: recipes, likes: likes);
    } on Object {
      return null;
    }
  }
}

/// Каталог еды.
abstract final class FoodCatalog {
  /// Кухня с сервера, которой игра пользуется сейчас; `null` — встроенная.
  static KitchenMenu? _server;

  /// Пришла с сервера, пока кухня была открыта: встанет при следующем
  /// входе на кухню ([adoptPending]), чтобы блюда на столе не поменялись
  /// под рукой.
  static KitchenMenu? _pending;

  static const _cacheKey = 'kitchen_menu_v1';

  /// Блюда на кухне: с сервера (из админки) или встроенные.
  static List<Dish> get dishes => _server?.dishes ?? builtInDishes;

  /// Рецепты на кухне: с сервера (из админки) или встроенные.
  static List<Recipe> get recipes => _server?.recipes ?? builtInRecipes;

  /// Любимые блюда характера: с сервера или встроенные (КП 7.4).
  static List<String> favourites(BearTrait trait) {
    final server = _server;
    if (server == null) return favouriteDishesByTrait[trait] ?? const [];
    return server.likes[trait.name] ?? const [];
  }

  /// Название блюда, рецепта или продукта с сервера на языке игрока.
  static String? dishNameIn(String id, String locale) =>
      kitchenName(_dish(id)?.names, locale);
  static String? dishDescriptionIn(String id, String locale) {
    final dish = _dish(id);
    if (dish?.names == null) return null;
    return kitchenName(dish!.descriptions, locale) ?? '';
  }

  static String? recipeNameIn(String id, String locale) {
    for (final r in recipes) {
      if (r.id == id) return kitchenName(r.names, locale);
    }
    return null;
  }

  static Dish? _dish(String id) {
    for (final d in dishes) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Кухня из `game_config` (при входе в игру). Встаёт сразу, если кухня
  /// ещё не открыта, иначе — при следующем входе на кухню; сохраняется на
  /// телефоне для запуска без сети.
  static void apply(Map<String, dynamic> config) {
    final raw = config['kitchen'];
    final menu = KitchenMenu.parse(raw);
    if (menu == null) return;
    _pending = menu;
    if (!_open) adoptPending();
    unawaited(_save(raw));
  }

  /// Открыта ли кухня (стол на экране).
  static bool _open = false;

  /// Кухня открылась или закрылась ([HomeScreen]).
  static set open(bool value) => _open = value;

  /// Взять кухню, пришедшую с сервера, — при входе на кухню.
  static bool adoptPending() {
    final next = _pending;
    if (next == null) return false;
    _pending = null;
    _server = next;
    return true;
  }

  /// Последняя кухня с сервера, сохранённая на телефоне, — до первого
  /// кадра игры (запуск без сети).
  static Future<void> loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_cacheKey);
      if (text == null) return;
      _server = KitchenMenu.parse(jsonDecode(text)) ?? _server;
    } on Object {
      // Нет сохранённой — встроенная кухня.
    }
  }

  static Future<void> _save(Object? raw) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(raw));
    } on Object {
      // Не сохранилась — в следующий раз придёт с сервера.
    }
  }

  /// Забыть кухню с сервера — для тестов.
  static void reset() {
    _server = null;
    _pending = null;
    _open = false;
  }

  /// Ровно 10 блюд, состав из КП 8.2 — встроенные в игру (без сервера).
  static const List<Dish> builtInDishes = <Dish>[
    Dish(id: 'porridge', emoji: '🥣', title: 'Каша', price: 5, foodGain: 20),
    Dish(id: 'soup', emoji: '🍲', title: 'Суп', price: 8, foodGain: 28),
    Dish(id: 'sandwich', emoji: '🥪', title: 'Сэндвич', price: 7, foodGain: 25),
    Dish(id: 'fruit', emoji: '🍓', title: 'Фрукты', price: 6, foodGain: 18),
    // Ирина 28.09: йогурт → рыба, пирог → курица (замены, количество по
    // КП 8.2 то же — 10). Старые id остаются на сервере для прежних сборок.
    Dish(id: 'fish', emoji: '🐟', title: 'Рыба', price: 11, foodGain: 32),
    Dish(id: 'cookie', emoji: '🍪', title: 'Печенье', price: 5, foodGain: 12),
    Dish(id: 'salad', emoji: '🥗', title: 'Салат', price: 9, foodGain: 22),
    Dish(id: 'pasta', emoji: '🍝', title: 'Паста', price: 12, foodGain: 35),
    Dish(id: 'omelette', emoji: '🍳', title: 'Омлет', price: 10, foodGain: 30),
    Dish(id: 'chicken', emoji: '🍗', title: 'Курица', price: 15, foodGain: 40),
  ];

  /// Ровно 5 рецептов (КП 8.5). Состав и порядок шагов — Ирины (ответы
  /// 28.09). Механика — по КП 8.4: верный порядок, ошибка — подсказка и
  /// повтор. Продукты-обманки правдоподобные, без «рыбы в печенье» (Ирина).
  /// id `meat` и `veggie` прежние — по ним сервер считает награду.
  static const List<Recipe> builtInRecipes = <Recipe>[
    Recipe(
      id: 'cookie',
      emoji: '🍪',
      title: 'Печенье',
      difficulty: 1,
      reward: 8,
      foodGain: 14,
      steps: [
        Ingredient('butter', '🧈', 'Масло'),
        Ingredient('sugar', '🍯', 'Сахар'),
        Ingredient('egg', '🥚', 'Яйцо'),
        Ingredient('flour', '🌾', 'Мука'),
        // На утверждённой картинке печенье шоколадное (заказчик 04.10:
        // блюда не меняем, продукты подгоняем под картинку).
        Ingredient('chocolate', '🍫', 'Шоколад'),
      ],
      distractors: [
        Ingredient('bread', '🍞', 'Хлеб'),
        Ingredient('cheese', '🧀', 'Сыр'),
        Ingredient('yogurt', '🥛', 'Йогурт'),
      ],
    ),
    Recipe(
      id: 'sandwich',
      emoji: '🥪',
      title: 'Сэндвич',
      difficulty: 1,
      reward: 9,
      foodGain: 26,
      steps: [
        // Как на картинке сэндвича (заказчик 04.10): хлеб, сыр, ветчина,
        // салатный лист, помидор.
        Ingredient('bread', '🍞', 'Хлеб'),
        Ingredient('cheese', '🧀', 'Сыр'),
        Ingredient('ham', '🥓', 'Ветчина'),
        Ingredient('lettuce', '🥬', 'Салатный лист'),
        Ingredient('tomato', '🍅', 'Помидор'),
      ],
      distractors: [
        Ingredient('flour', '🌾', 'Мука'),
        Ingredient('sugar', '🍯', 'Сахар'),
        Ingredient('mushrooms', '🍄', 'Грибы'),
      ],
    ),
    Recipe(
      id: 'fruit_salad',
      emoji: '🥗',
      title: 'Фруктовый салат',
      difficulty: 2,
      reward: 14,
      foodGain: 24,
      steps: [
        // Как на картинке салата (заказчик 04.10): йогурта на ней нет, есть
        // клубника, виноград и голубика.
        Ingredient('apple', '🍎', 'Яблоко'),
        Ingredient('banana', '🍌', 'Банан'),
        Ingredient('strawberry', '🍓', 'Клубника'),
        Ingredient('grapes', '🍇', 'Виноград'),
        Ingredient('blueberries', '🫐', 'Голубика'),
      ],
      distractors: [
        Ingredient('cheese', '🧀', 'Сыр'),
        Ingredient('bread', '🍞', 'Хлеб'),
        Ingredient('potato', '🥔', 'Картофель'),
      ],
    ),
    Recipe(
      id: 'meat',
      emoji: '🍗',
      title: 'Курица с овощами',
      difficulty: 3,
      reward: 20,
      foodGain: 38,
      steps: [
        Ingredient('chicken', '🍗', 'Курица'),
        Ingredient('broccoli', '🥦', 'Брокколи'),
        Ingredient('potato', '🥔', 'Картофель'),
        Ingredient('sauce', '🥫', 'Соус'),
      ],
      distractors: [
        Ingredient('flour', '🌾', 'Мука'),
        Ingredient('sugar', '🍯', 'Сахар'),
        Ingredient('banana', '🍌', 'Банан'),
      ],
    ),
    Recipe(
      id: 'veggie',
      emoji: '🍝',
      title: 'Паста с грибами',
      difficulty: 3,
      reward: 18,
      foodGain: 32,
      steps: [
        Ingredient('pasta', '🍝', 'Паста'),
        Ingredient('mushrooms', '🍄', 'Грибы'),
        Ingredient('sour_cream', '🥣', 'Сметана'),
        Ingredient('spoon', '🥄', 'Перемешать'),
      ],
      distractors: [
        Ingredient('bread', '🍞', 'Хлеб'),
        Ingredient('apple', '🍎', 'Яблоко'),
        Ingredient('sugar', '🍯', 'Сахар'),
      ],
    ),
  ];

  static Dish dishById(String id) => dishes.firstWhere((d) => d.id == id);

  static Recipe recipeById(String id) => recipes.firstWhere((r) => r.id == id);
}

/// Любимые блюда характера (КП 7.4 — характер влияет на предпочтения в
/// еде; заказчик 01.10). Кухня каждый раз называет одно из трёх — фразой
/// мишки ([cravingText] в `food_l10n.dart`), а съеденное любимое блюдо его
/// нежит.
const Map<BearTrait, List<String>> favouriteDishesByTrait = {
  BearTrait.active: ['pasta', 'chicken', 'omelette'],
  BearTrait.curious: ['fish', 'salad', 'omelette'],
  BearTrait.affectionate: ['cookie', 'fruit', 'porridge'],
  BearTrait.calm: ['soup', 'porridge', 'fish'],
  BearTrait.independent: ['sandwich', 'chicken', 'pasta'],
  BearTrait.reserved: ['fruit', 'cookie', 'soup'],
};

/// Любимое ли блюдо [dish] у характера [trait].
bool isFavouriteDish(BearTrait trait, String dish) =>
    FoodCatalog.favourites(trait).contains(dish);

/// Какое из любимых блюд мишка попросит сейчас: случайно, из тех, что ещё
/// стоят на столе ([available]); если ни одного нет — из всех любимых.
String pickCraving(
  BearTrait trait,
  Random random, {
  Iterable<String>? available,
}) {
  var all = FoodCatalog.favourites(trait);
  // Любимых нет (в админке не отмечены) — просит любое блюдо кухни.
  if (all.isEmpty) all = [for (final d in FoodCatalog.dishes) d.id];
  final onTable = available == null
      ? all
      : all.where(available.contains).toList();
  final from = onTable.isEmpty ? all : onTable;
  return from[random.nextInt(from.length)];
}
