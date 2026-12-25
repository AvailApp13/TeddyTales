import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/shop_items.dart';

/// Цены без цифры 4 для китайской аудитории (заказчик 06.12, U-37): 40→38,
/// 45→48, 140→138, 240→238 — на сервере (миграция 0037) и в каталоге
/// приложения на случай запуска без сервера.
void main() {
  setUp(ItemPrices.reset);

  test('в каталоге нет цен 40, 45, 140, 240', () {
    final four = {
      for (final item in ItemCatalog.all)
        if (const {40, 45, 140, 240}.contains(item.price)) item.id: item.price,
    };
    expect(four, isEmpty);
  });

  test('цифра 4 осталась только в 48 — так решил заказчик', () {
    final four = {
      for (final item in ItemCatalog.all)
        if ('${item.price}'.contains('4')) item.price,
    };
    expect(four, {48});
  });

  test('цены те же, что на сервере после 0037', () {
    expect(ItemCatalog.byId('ball').price, 38);
    expect(ItemCatalog.byId('floor_light').price, 38);
    expect(ItemCatalog.byId('plant').price, 48);
    expect(ItemCatalog.byId('wardrobe').price, 138);
    expect(ItemCatalog.byId('out_bee').price, 238);
  });

  test('«Белёный дуб» — с «ё»', () {
    expect(ItemCatalog.byId('floor_light').title, 'Белёный дуб');
  });
}
