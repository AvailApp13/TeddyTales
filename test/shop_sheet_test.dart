import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/shop_items.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/shop_screen.dart';

/// Магазин — стеклянной панелью снизу (заказчик 10.10).
///
/// Открывается списком категорий; «Назад» из категории ведёт к списку, а не
/// закрывает магазин; купленное сразу встаёт в комнату, и магазин остаётся
/// в той же категории; закрывает его крестик (или свайп вниз).
void main() {
  late BearController bear;
  late GameState game;

  final categories = find.byKey(const ValueKey('shop.categories'));
  final back = find.byKey(const ValueKey('shop.back'));
  final close = find.byKey(const ValueKey('shop.close'));

  setUp(() {
    bear = BearController();
    // Порога кошелька с 05.12 нет (`kTestWallet` = 0): на столик монеты
    // — в профиле, как пришли бы с сервера.
    game = GameState(
      bear: bear,
      profile: PetProfile(
        name: 'Тедди',
        birthAt: DateTime(2026, 6, 1),
        coins: ItemCatalog.byId('table').price,
      ),
      owned: const {},
      placed: const {},
    );
  });

  tearDown(() {
    game.dispose();
    bear.dispose();
  });

  Future<List<ShopItem>> open(
    WidgetTester tester, {
    Size screen = const Size(430, 880),
    ShopSection? section,
    ValueChanged<double>? onCover,
  }) async {
    final applied = <ShopItem>[];
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ru'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showShopSheet(
                  context,
                  game: game,
                  section: section,
                  onApplied: applied.add,
                  onCover: onCover,
                ),
                child: const Text('магазин'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('магазин'));
    await tester.pumpAndSettle();
    return applied;
  }

  testWidgets('открывается списком категорий', (tester) async {
    await open(tester);

    expect(categories, findsOneWidget);
    expect(find.text('Мебель'), findsOneWidget);
    expect(find.text('Декор'), findsOneWidget);
    expect(find.text('Игрушки'), findsOneWidget);
    // На верхнем уровне «назад» некуда.
    expect(back, findsNothing);
    expect(close, findsOneWidget);
  });

  testWidgets('«Назад» из категории — к списку, магазин открыт', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.text('Мебель'));
    await tester.pumpAndSettle();
    expect(categories, findsNothing);
    expect(back, findsOneWidget);

    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(categories, findsOneWidget);
    expect(back, findsNothing);
  });

  testWidgets('купленное встаёт в комнату, магазин остаётся в категории', (
    tester,
  ) async {
    final applied = await open(tester);

    await tester.tap(find.text('Мебель'));
    await tester.pumpAndSettle();
    // Столик ниже по витрине — долистать до него.
    await tester.ensureVisible(find.text('Стол'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Стол'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Купить'));
    await tester.pumpAndSettle();

    expect(game.isOwned('table'), isTrue);
    // Столик — в угол справа: место по его размеру, и оно свободно.
    expect(game.slotOf('table'), 'nursery.corner_right');
    expect(applied.map((i) => i.id), ['table']);
    // Магазин не закрылся и не ушёл из категории.
    expect(back, findsOneWidget);
    expect(find.text('Стол'), findsOneWidget);
  });

  testWidgets('короткий раздел — сверху панели, а не посередине', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.text('Декор'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Картины'));
    await tester.pumpAndSettle();

    // Витрина занимает панель до низа: две картины не висят посередине.
    final view = tester.getRect(find.byType(SingleChildScrollView));
    final sheet = tester.getRect(find.byType(ShopScreen));
    expect(view.bottom, moreOrLessEquals(sheet.bottom, epsilon: 1));
  });

  testWidgets('крестик закрывает магазин с любого уровня', (tester) async {
    await open(tester);

    await tester.tap(find.text('Игрушки'));
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();

    expect(close, findsNothing);
    expect(find.text('магазин'), findsOneWidget);
  });

  testWidgets('тап мимо панели не закрывает, свайп вниз — закрывает', (
    tester,
  ) async {
    await open(tester);

    // Над панелью — комната: тап туда магазин не прячет.
    await tester.tapAt(const Offset(215, 120));
    await tester.pumpAndSettle();
    expect(close, findsOneWidget);

    // Список категорий — панель по высоте плиток и выше не тянется:
    // пустая панель под тремя плитками (заказчик 17.11).
    final shop = find.text('Магазин');
    final rest = tester.getTopLeft(shop).dy;
    await tester.drag(shop, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(shop).dy, closeTo(rest, 2));

    // В категории — вверх за шапку во весь рост.
    await tester.tap(find.text('Мебель'));
    await tester.pumpAndSettle();
    final title = find.text('Мебель').first;
    final half = tester.getTopLeft(title).dy;
    expect(half, lessThan(rest), reason: 'в категорию панель поднимается');
    await tester.drag(title, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(title).dy, lessThan(half - 200));

    // Вниз — закрыть.
    await tester.fling(title, const Offset(0, 500), 1500);
    await tester.pumpAndSettle();
    expect(close, findsNothing);
  });

  testWidgets('«Купить ещё»: магазин сразу в разделе, без списка (U-20)', (
    tester,
  ) async {
    await open(tester, section: ShopSection.furniture);

    expect(categories, findsNothing);
    expect(back, findsOneWidget);
    expect(find.text('Кресло'), findsWidgets);
  });

  testWidgets('маленький телефон: первый ряд карточек виден целиком (U-50)', (
    tester,
  ) async {
    for (final screen in const [Size(375, 667), Size(430, 932)]) {
      await open(tester, screen: screen, section: ShopSection.furniture);
      final sheet = tester.getRect(find.byType(ShopScreen));
      final first = tester.getRect(
        find.byKey(const ValueKey('shop.item.0')).first,
      );
      expect(
        first.bottom,
        lessThanOrEqualTo(screen.height),
        reason: '$screen: карточка целиком над краем экрана',
      );
      expect(
        first.bottom - sheet.top,
        lessThanOrEqualTo(ShopScreen.firstRowBottom),
        reason: 'запас паспорта витрины не меньше настоящего',
      );
      if (screen.height > 900) {
        // Большой телефон — как было: панель на 0,45.
        expect(
          sheet.height / screen.height,
          moreOrLessEquals(ShopScreen.half, epsilon: 0.01),
        );
      }
      await tester.tap(close);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('панель сообщает, сколько закрывает снизу (U-23)', (
    tester,
  ) async {
    final covers = <double>[];
    await open(tester, section: ShopSection.furniture, onCover: covers.add);
    final sheet = tester.getRect(find.byType(ShopScreen));
    expect(covers, isNotEmpty);
    expect(covers.last, moreOrLessEquals(880 - sheet.top, epsilon: 2));

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(covers.last, 0, reason: 'закрыли — комната опускается');
  });
}
