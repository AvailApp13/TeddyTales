import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teddytales_admin/kitchen.dart';
import 'package:teddytales_admin/models.dart';

import 'sample_data.dart';

/// Кухня (0047): модель без потерь и те же проверки, что на сервере.
void main() {
  test('seed → модель → JSON без потерь', () {
    final seed = seedKitchen();
    final k = Kitchen(seed);
    expect(k.dishes, hasLength(10));
    expect(k.recipes, hasLength(5));
    expect(k.ingredients, hasLength(24));
    // Сравнение через JSON-текст: числа 20.0 и порядок ключей не важны.
    expect(jsonDecode(jsonEncode(k.toJson())), jsonDecode(jsonEncode(seed)));
    expect(kitchenProblems(k), isEmpty, reason: 'сервер принимает первую версию как есть');
  });

  test('правка одного поля меняет только его', () {
    final k = Kitchen(seedKitchen());
    k.dishes.firstWhere((d) => d.id == 'pasta').price = 13;
    final out = asMap(jsonDecode(jsonEncode(k.toJson())));
    final seed = seedKitchen();
    final pasta = asList(out['dishes']).firstWhere((d) => d['id'] == 'pasta');
    expect(pasta['price'], 13);
    expect(pasta['desc'], asList(seed['dishes']).firstWhere((d) => d['id'] == 'pasta')['desc']);
    expect(out['recipes'], jsonDecode(jsonEncode(seed['recipes'])));
  });

  test('цена с цифрой 4 — нельзя', () {
    final k = Kitchen(seedKitchen());
    k.dishes.first.price = 14;
    expect(kitchenProblems(k).single, contains('цифры 4'));
    expect(checkPrice(13), isNull);
    expect(checkPrice(40), isNotNull);
    expect(checkPrice(0), isNotNull);
  });

  test('шаг из продукта, которого нет', () {
    final k = Kitchen(seedKitchen());
    k.recipes.first.steps.add('unicorn');
    expect(kitchenProblems(k).single, contains('нет в списке продуктов'));
  });

  test('продукт и в шагах, и в обманках', () {
    final k = Kitchen(seedKitchen());
    final cookie = k.recipes.firstWhere((r) => r.id == 'cookie');
    cookie.decoys.add(cookie.steps.first);
    expect(checkComposition(cookie, k.ingredients.map((i) => i.id)), contains('и в нужных, и в обманках'));
  });

  test('нет китайского названия', () {
    final k = Kitchen(seedKitchen());
    k.dishes[1].name['zh'] = ' ';
    expect(kitchenProblems(k).single, allOf(contains('Суп'), contains('中文')));
  });

  test('на столе будет шаги + обманки', () {
    final k = Kitchen(seedKitchen());
    final cookie = k.recipes.firstWhere((r) => r.id == 'cookie');
    expect(cookie.onTable, 8);
    cookie.steps.removeLast();
    expect(cookie.onTable, 7);
  });

  test('скрыть все блюда нельзя', () {
    final k = Kitchen(seedKitchen());
    for (final d in k.dishes) {
      d.hidden = true;
    }
    expect(kitchenProblems(k), contains('На кухне должно остаться хотя бы одно блюдо'));
  });

  test('код из английского названия', () {
    expect(suggestId('Rice porridge', const []), 'rice_porridge');
    expect(suggestId('Pasta', const ['pasta']), 'pasta_2');
    expect(suggestId('', const []), 'item');
    expect(checkId('Rice', const []), isNotNull);
    expect(checkId('rice', const ['rice']), 'Такой код уже есть');
  });
}
