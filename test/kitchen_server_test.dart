import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart' show BearTrait;
import 'package:teddy_tales/game/food.dart';
import 'package:teddy_tales/l10n/food_l10n.dart';
import 'package:teddy_tales/l10n/gen/app_localizations.dart';

/// Кухня из админки (заказчик 17.12, `game_config.kitchen`, миграция 0047).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final seed =
      jsonDecode(File('supabase/seed/kitchen.json').readAsStringSync())
          as Map<String, dynamic>;
  Map<String, dynamic> copy() =>
      jsonDecode(jsonEncode(seed)) as Map<String, dynamic>;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FoodCatalog.reset();
  });
  tearDown(FoodCatalog.reset);

  test('первая кухня на сервере — точь-в-точь встроенная', () {
    final menu = KitchenMenu.parse(seed)!;
    expect(
      [for (final d in menu.dishes) (d.id, d.price, d.foodGain, d.image)],
      [
        for (final d in FoodCatalog.builtInDishes)
          (d.id, d.price, d.foodGain, d.image),
      ],
    );
    expect(
      [
        for (final r in menu.recipes)
          (
            r.id,
            r.difficulty,
            r.reward,
            r.foodGain,
            r.image,
            [for (final i in r.steps) '${i.id}=${i.image}'].join(','),
            [for (final i in r.distractors) i.id].join(','),
          ),
      ],
      [
        for (final r in FoodCatalog.builtInRecipes)
          (
            r.id,
            r.difficulty,
            r.reward,
            r.foodGain,
            r.image,
            [for (final i in r.steps) '${i.id}=${i.image}'].join(','),
            [for (final i in r.distractors) i.id].join(','),
          ),
      ],
    );
    for (final trait in BearTrait.values) {
      expect(
        (menu.likes[trait.name] ?? const <String>[]).toSet(),
        favouriteDishesByTrait[trait]!.toSet(),
        reason: trait.name,
      );
    }
  });

  test('названия с сервера совпадают с переводами игры на трёх языках', () {
    for (final lang in ['ru', 'en', 'zh']) {
      final l10n = lookupAppLocalizations(Locale(lang));
      final builtIn = {
        for (final d in FoodCatalog.builtInDishes)
          d.id: (dishName(l10n, d.id), dishDescription(l10n, d.id)),
        for (final r in FoodCatalog.builtInRecipes)
          'r:${r.id}': (recipeName(l10n, r.id), ''),
        for (final r in FoodCatalog.builtInRecipes)
          for (final i in r.allChoices)
            'i:${i.id}': (ingredientName(l10n, i), ''),
      };
      FoodCatalog.apply({'kitchen': seed});
      final server = {
        for (final d in FoodCatalog.dishes)
          d.id: (dishName(l10n, d.id), dishDescription(l10n, d.id)),
        for (final r in FoodCatalog.recipes)
          'r:${r.id}': (recipeName(l10n, r.id), ''),
        for (final r in FoodCatalog.recipes)
          for (final i in r.allChoices)
            'i:${i.id}': (ingredientName(l10n, i), ''),
      };
      expect(server, builtIn, reason: lang);
      FoodCatalog.reset();
    }
  });

  test('скрытое блюдо уходит со стола, новое — встаёт с картинкой из сети', () {
    final k = copy();
    (k['dishes'] as List)[0]['hidden'] = true;
    (k['dishes'] as List).add({
      'id': 'dumplings',
      'emoji': '🥟',
      'name': {'ru': 'Пельмени', 'en': 'Dumplings', 'zh': '饺子'},
      'price': 9,
      'food': 30,
      'image': 'https://example.com/kitchen/dishes/dumplings.png',
      'likes': ['calm'],
    });
    FoodCatalog.apply({'kitchen': k});
    final ids = [for (final d in FoodCatalog.dishes) d.id];
    expect(ids, isNot(contains('porridge')));
    expect(ids.last, 'dumplings');
    expect(
      FoodCatalog.dishes.last.image,
      'https://example.com/kitchen/dishes/dumplings.png',
    );
    expect(isFavouriteDish(BearTrait.calm, 'dumplings'), isTrue);
    final zh = lookupAppLocalizations(const Locale('zh'));
    expect(dishName(zh, 'dumplings'), '饺子');
    // Своей фразы у нового любимого нет — общая.
    expect(
      cravingText(
        lookupAppLocalizations(const Locale('ru')),
        BearTrait.calm,
        'dumplings',
      ),
      'Моё любимое — Пельмени! Можно?',
    );
  });

  test('пока кухня открыта, стол не меняется под рукой', () {
    FoodCatalog.open = true;
    final k = copy();
    (k['dishes'] as List).removeRange(1, 10);
    FoodCatalog.apply({'kitchen': k});
    expect(FoodCatalog.dishes.length, 10);
    FoodCatalog.open = false;
    expect(FoodCatalog.adoptPending(), isTrue);
    expect(FoodCatalog.dishes.length, 1);
  });

  test('сломанная кухня с сервера не ломает игру — остаётся прежняя', () {
    final k = copy();
    (k['recipes'] as List)[0]['steps'] = ['butter', 'unicorn'];
    FoodCatalog.apply({'kitchen': k});
    expect(identical(FoodCatalog.dishes, FoodCatalog.builtInDishes), isTrue);
    expect(KitchenMenu.parse({'dishes': []}), isNull);
    expect(KitchenMenu.parse('мусор'), isNull);
  });

  test('без сети — последняя кухня с сервера с телефона', () async {
    final k = copy();
    (k['dishes'] as List)[0]['price'] = 7;
    FoodCatalog.apply({'kitchen': k});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    FoodCatalog.reset();
    await FoodCatalog.loadCached();
    expect(FoodCatalog.dishes.first.price, 7);
  });

  test('ссылки на картинки', () {
    expect(
      kitchenImage('asset:dishes/pasta.webp'),
      'assets/rooms/kitchen/dishes/pasta.webp',
    );
    expect(kitchenImage('https://x/y.png'), 'https://x/y.png');
    expect(isNetworkImage('assets/rooms/kitchen/dishes/pasta.webp'), isFalse);
  });
}
