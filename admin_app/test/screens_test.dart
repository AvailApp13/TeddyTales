import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddytales_admin/main.dart';
import 'package:teddytales_admin/screens/errors.dart';
import 'package:teddytales_admin/models.dart';
import 'package:teddytales_admin/screens/goods.dart';
import 'package:teddytales_admin/screens/kitchen.dart';
import 'package:teddytales_admin/screens/home.dart';
import 'package:teddytales_admin/screens/player_card.dart';
import 'package:teddytales_admin/theme.dart';

import 'sample_data.dart';

/// Снимок экрана для себя (не заказчику): `SHOTS=<папка> flutter test`.
final _shots = Platform.environment['SHOTS'];

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    var any = false;
    for (final f in files) {
      final file = File(f);
      if (file.existsSync()) {
        loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
        any = true;
      }
    }
    if (any) await loader.load();
  }

  await load('Inter', [
    '/usr/share/fonts/opentype/inter/Inter-Regular.otf',
    '/usr/share/fonts/opentype/inter/Inter-SemiBold.otf',
    '/usr/share/fonts/opentype/inter/Inter-Bold.otf',
  ]);
  await load('CJK', ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc']);
  await load('Emoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
}

Widget _app(FakeData data, Widget home) => AdminApp(
  data: data,
  catalog: sampleCatalog(),
  home: home,
  theme: _shots == null ? null : adminTheme(fontFamily: 'Inter', fallback: const ['CJK', 'Emoji']),
);

Future<void> _pump(WidgetTester tester, Widget w) async {
  tester.view.physicalSize = const Size(402 * 2, 874 * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(w);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = _shots;
  if (dir == null) return;
  await tester.runAsync(() async {
    for (final el in find.byType(Image).evaluate()) {
      await precacheImage((el.widget as Image).image, el);
    }
  });
  await tester.pump();
  // Открытый поверх экран или шторка — снимок всего окна.
  final home = find.byKey(const Key('shot'));
  final view = tester.binding.renderViews.first;
  final bytes = await tester.runAsync(() async {
    final img = home.evaluate().isNotEmpty
        ? await tester.renderObject<RenderRepaintBoundary>(home).toImage(pixelRatio: 2)
        : await (view.debugLayer! as OffsetLayer).toImage(Offset.zero & (view.size * 2), pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  File('$dir/$name.png').writeAsBytesSync(bytes!);
}

Widget _wrap(Widget child) => RepaintBoundary(key: const Key('shot'), child: child);

/// Прокрутить экран редактора до [target] (список строится лениво).
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.dragUntilVisible(target, find.byType(ListView).first, const Offset(0, -250));
  await tester.pump();
}

/// Чип ленты может уехать за край (в тестах шрифт шире).
Future<void> _tapChip(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    if (_shots != null) await _loadFonts();
  });

  testWidgets('игроки: плитки, фильтры, карточки как в макете', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const HomeScreen(initialTab: 1, pollBadge: false))));
    expect(find.text('Игроки'), findsWidgets);
    expect(find.text('+3'), findsOneWidget);
    expect(find.text('740'), findsOneWidget);
    expect(find.text('Все · 740'), findsOneWidget);
    expect(find.text('糖糖'), findsOneWidget);
    expect(find.text('Тедди'), findsOneWidget);
    expect(find.text('● в игре'), findsNWidgets(2));
    expect(find.text('🛍 2 покупки'), findsOneWidget);
    expect(find.textContaining('гость'), findsOneWidget);
    await _shot(tester, 'players');
  });

  testWidgets('карточка игрока: мишка, покупки, устройство, активность', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(PlayerCardScreen('fb928ad8', now: now))));
    expect(find.text('Тедди'), findsWidgets);
    expect(find.text('● в игре сейчас'), findsOneWidget);
    expect(find.text('Первые шаги'), findsOneWidget);
    expect(find.text('Зайчик'), findsOneWidget);
    expect(find.text('Обои «Облака и радуги»'), findsOneWidget);
    expect(find.text('Коврик'), findsNothing);
    await _shot(tester, 'card_top');
    await tester.drag(find.byType(ListView).first, const Offset(0, -700));
    await tester.pump();
    expect(find.text('iPhone 15 Pro · iOS 18.2'), findsOneWidget);
    expect(find.text('TeddyTales 1.0.0 (42)'), findsOneWidget);
    expect(find.text('можно'), findsOneWidget);
    await _shot(tester, 'card_bottom');
  });

  testWidgets('дашборд: плитки, мишки, страны', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const HomeScreen(initialTab: 0, pollBadge: false))));
    expect(find.text('46%'), findsOneWidget);
    expect(find.text('🕘 Пекин · UTC+8 ▾'), findsOneWidget);
    expect(find.textContaining('Китай'), findsOneWidget);
    expect(find.textContaining('не определена'), findsOneWidget);
    await _shot(tester, 'dashboard');
  });

  testWidgets('ошибки: новые, статусы, подробности и отметка', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(Scaffold(body: ErrorsScreen(active: true, now: now)))));
    expect(find.text('Мишка не загрузился'), findsOneWidget);
    expect(find.text('новая'), findsOneWidget);
    expect(find.text('в работе'), findsOneWidget);
    expect(find.text('исправлено в 1.0.1'), findsOneWidget);
    await _shot(tester, 'errors');
    await tester.tap(find.text('Мишка не загрузился'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('В работе'));
    await tester.pump();
    expect(data.statuses['a1'], 'work');
    // Таймер опроса — остановить вместе с экраном.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('товары: цена с 4 не сохраняется, без 4 — сохраняется', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const Scaffold(body: GoodsScreen()))));
    await tester.pump();
    expect(find.text('Обои «Облака и радуги»'), findsOneWidget);
    expect(find.text('купили 34'), findsOneWidget);
    await _shot(tester, 'goods');
    final room = find.descendant(of: find.byKey(const Key('pane-room')), matching: find.byType(CustomScrollView));
    await tester.drag(room, const Offset(0, -400));
    await tester.pump();
    expect(find.text('скрыта'), findsOneWidget);
    await tester.drag(room, const Offset(0, 400));
    await tester.pump();
    await tester.tap(find.text('60 🪙 ✎').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '140');
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(find.textContaining('Без цифры 4'), findsOneWidget);
    expect(data.writes, isEmpty);
    await tester.enterText(find.byType(TextField).last, '130');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    final prices = data.writes['item_prices'] as Map;
    expect(prices.values, contains(130));
    expect(prices['wall_clouds'], 60, reason: 'остальные цены остаются');
  });

  testWidgets('товары: четыре раздела — одежда и ванная', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const Scaffold(body: GoodsScreen()))));
    await tester.pump();
    expect(find.text('Игровая'), findsOneWidget);
    expect(find.text('Кухня'), findsOneWidget);
    expect(find.text('10 · 5 · 24'), findsOneWidget);
    expect(find.text('16 вещей'), findsOneWidget);
    await tester.tap(find.text('Одежда'));
    await tester.pumpAndSettle();
    expect(find.text('Все · 16'), findsOneWidget);
    expect(find.text('Комплект жёлтый'), findsOneWidget);
    expect(find.textContaining('с «Первых шагов»'), findsWidgets);
    await _shot(tester, 'goods_clothes');
    await tester.dragUntilVisible(
        find.text('⚠ не зелёная (Китай)'),
        find.descendant(of: find.byKey(const Key('pane-clothes')), matching: find.byType(CustomScrollView)),
        const Offset(0, -200));
    await tester.pump();
    expect(find.text('⚠ не зелёная (Китай)'), findsOneWidget);
    await tester.tap(find.text('Ванная'));
    await tester.pumpAndSettle();
    expect(find.text('Стены · 8'), findsOneWidget);
    expect(find.text('Пол · 6'), findsOneWidget);
    expect(find.text('Голубая плитка'), findsOneWidget);
    expect(find.text('сейчас в игре'), findsOneWidget);
    await _shot(tester, 'goods_bath');
    await tester.tap(find.text('бесплатно ✎').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '30');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect((data.writes['item_prices'] as Map)['bath_wall_tile_blue'], 30);
  });

  testWidgets('кухня: блюда сеткой, правка цены блюда — проверка 4 и сохранение целиком', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const Scaffold(body: GoodsScreen(initialPart: GoodsPart.kitchen)))));
    await tester.pumpAndSettle();
    expect(find.text('Блюда · 10'), findsOneWidget);
    expect(find.text('Каша'), findsOneWidget);
    expect(find.text('+ Блюдо'), findsOneWidget);
    await _shot(tester, 'kitchen_dishes');
    await tester.tap(find.text('Каша'));
    await tester.pumpAndSettle();
    expect(find.text('Картинка блюда'), findsOneWidget);
    expect(find.text('麦片粥'), findsOneWidget);
    await _shot(tester, 'kitchen_dish');
    final price = find.widgetWithText(TextField, '5');
    await tester.enterText(price, '14');
    await tester.pump();
    expect(find.text('Без цифры 4 (Китай, ТЗ 10.9)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '14'), '13');
    await tester.pump();
    await _scrollTo(tester, find.text('Сохранить'));
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(data.savedKitchens, hasLength(1));
    final dishes = asList(data.savedKitchens.single['dishes']);
    expect(dishes.firstWhere((d) => d['id'] == 'porridge')['price'], 13);
    expect(dishes, hasLength(10));
    expect(asList(data.savedKitchens.single['ingredients']), hasLength(24));
  });

  testWidgets('кухня: рецепт — нужные продукты без порядка, обманки, выбор продукта', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const Scaffold(body: GoodsScreen(initialPart: GoodsPart.kitchen)))));
    await tester.pumpAndSettle();
    await _tapChip(tester, 'Рецепты · 5');
    expect(find.text('+ Рецепт'), findsOneWidget);
    await _shot(tester, 'kitchen_recipes');
    await tester.tap(find.text('Печенье'));
    await tester.pumpAndSettle();
    expect(find.text('НУЖНЫЕ ПРОДУКТЫ · 5'), findsOneWidget);
    await _shot(tester, 'kitchen_recipe');
    await _scrollTo(tester, find.textContaining('На столе будет'));
    expect(find.textContaining('На столе будет 8 продуктов'), findsOneWidget);
    // Убрать «Шоколад» (пятый нужный) — на столе 7.
    await tester.tap(find.text('✕').at(4));
    await tester.pump();
    expect(find.textContaining('На столе будет 7 продуктов'), findsOneWidget);
    // Добавить продукт: шторка со всеми продуктами, взять «Шоколад» обратно.
    await _scrollTo(tester, find.text('＋ Добавить продукт'));
    await tester.tap(find.text('＋ Добавить продукт'));
    await tester.pumpAndSettle();
    expect(find.text('Добавить нужный продукт'), findsOneWidget);
    await _shot(tester, 'kitchen_picker');
    final choc = find.descendant(of: find.byType(IngredientPicker), matching: find.text('Шоколад'));
    await tester.dragUntilVisible(choc, find.byType(GridView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(choc);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.textContaining('На столе будет'));
    expect(find.textContaining('На столе будет 8 продуктов'), findsOneWidget);
    await _scrollTo(tester, find.text('Сохранить рецепт'));
    await tester.tap(find.text('Сохранить рецепт'));
    await tester.pumpAndSettle();
    final cookie = asList(data.savedKitchens.single['recipes']).firstWhere((r) => r['id'] == 'cookie');
    expect(cookie['steps'], ['butter', 'sugar', 'egg', 'flour', 'chocolate']);
    expect(cookie['decoys'], ['bread', 'cheese', 'yogurt']);
  });

  testWidgets('кухня: продукт в рецептах удалить нельзя', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const Scaffold(body: GoodsScreen(initialPart: GoodsPart.kitchen)))));
    await tester.pumpAndSettle();
    await _tapChip(tester, 'Продукты · 24');
    await _shot(tester, 'kitchen_ingredients');
    await tester.tap(find.text('Масло'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Удалить нельзя — продукт в рецептах'));
    expect(find.text('Печенье'), findsOneWidget);
    expect(find.text('Удалить нельзя — продукт в рецептах'), findsOneWidget);
  });
}
