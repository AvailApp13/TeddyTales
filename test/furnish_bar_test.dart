import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/game/room_slots.dart';
import 'package:teddy_tales/game/shop_items.dart';
import 'package:teddy_tales/l10n/catalog_l10n.dart';
import 'package:teddy_tales/l10n/gen/app_localizations.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/scene_label.dart';
import 'package:teddy_tales/widgets/furnish_bar.dart';

/// Лента своих вещей в режиме обустройства.
///
/// Заказчик 21.09: «если расстановку сделали, например, двух картин — они из
/// списка должны исчезнуть, а они остаются, будто одну и ту же вещь можно
/// поставить дважды». Вещь одна: она либо стоит в комнате, либо лежит в
/// ленте.
void main() {
  late BearController bear;
  late GameState game;

  setUp(() {
    bear = BearController();
    game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
      owned: {'armchair', 'pic_bear', 'pic_heart', 'wardrobe', 'ball'},
      placed: const {},
    );
  });

  tearDown(() {
    game.dispose();
    bear.dispose();
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ru'),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          // Как на экране: лента перерисовывается вслед за комнатой.
          child: AnimatedBuilder(
            animation: game,
            builder: (context, _) => FurnishBar(
              game: game,
              room: RoomKind.nursery,
              picked: null,
              onPick: (_) {},
              onShop: () {},
              onDone: () {},
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('поставленная вещь уходит из ленты', (tester) async {
    await pump(tester);
    expect(find.text('Картина мишка'), findsOneWidget);

    game.placeInSlot('nursery.wall_pic_left', 'pic_bear');
    await tester.pump();

    expect(find.text('Картина мишка'), findsNothing);
    // Вторая картина на месте: ушла именно поставленная.
    expect(find.text('Картина с сердцем'), findsOneWidget);
  });

  testWidgets('убранная из комнаты вещь возвращается в ленту', (tester) async {
    game.placeInSlot('nursery.wall_pic_left', 'pic_bear');
    await pump(tester);
    expect(find.text('Картина мишка'), findsNothing);

    game.clearSlot('nursery.wall_pic_left');
    await tester.pump();

    expect(find.text('Картина мишка'), findsOneWidget);
  });

  testWidgets('вещей без картинки в ленте нет', (tester) async {
    await pump(tester);

    // Шкаф и мячик куплены, но картинок у них нет: в ленте они выглядели
    // серыми коробками, а поставить их было всё равно нечем.
    expect(find.text('Шкаф'), findsNothing);
    expect(find.text('Мячик'), findsNothing);
    expect(find.text('Кресло'), findsOneWidget);
  });

  test('в ленте только то, чему в этой комнате есть место', () {
    final bar = FurnishBar(
      game: game,
      room: RoomKind.nursery,
      picked: null,
      onPick: (_) {},
      onShop: () {},
      onDone: () {},
    );

    expect(
      bar.items.map((item) => item.id),
      containsAll(<String>['armchair', 'pic_bear', 'pic_heart']),
    );
    for (final item in bar.items) {
      expect(item.photo, isTrue, reason: item.id);
      expect(ItemCatalog.byId(item.id).id, item.id);
    }
  });

  testWidgets('тюль и потолок — кнопки «скоро», выбора пока нет', (
    tester,
  ) async {
    // Заказчик 09.10: показать сейчас, чтобы предложить Ирине доделать в
    // следующем обновлении (docs/irina-wishes.md, строка 3).
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ru'),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: FurnishBar(
              game: game,
              room: RoomKind.nursery,
              picked: null,
              onPick: (_) {},
              onShop: () {},
              onDone: () {},
              onSurface: (_) {},
            ),
          ),
        ),
      ),
    );

    if (!kRoomSurfacesShown) return;
    expect(find.text('Тюль'), findsOneWidget);
    expect(find.text('Потолок'), findsOneWidget);
    expect(find.text('скоро'), findsNWidgets(2));

    await tester.tap(find.text('Тюль'));
    await tester.pump();
    expect(find.text('Тюль — в следующем обновлении'), findsOneWidget);
    // Лента не переключилась: по-прежнему интерьер.
    expect(find.text('Выберите предмет интерьера'), findsOneWidget);
  });

  testWidgets('названия в ленте — до двух строк, без многоточия (U-49)', (
    tester,
  ) async {
    // Шрифты приложения: в тестах по умолчанию шрифт-заглушка, а ширина
    // названия зависит от настоящих букв.
    for (final (family, file) in const [
      ('Nunito', 'assets/fonts/Nunito.ttf'),
      ('CJK', 'assets/fonts/CJK-Subset.ttf'),
    ]) {
      final bytes = File(file).readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    // Всё, что может оказаться в ленте игровой: вещи с местом, стены, пол.
    final shown = [
      for (final item in ItemCatalog.all)
        if (item.onSale &&
            (item.isSurface ||
                roomSlots.any(
                  (s) => s.room == RoomKind.nursery && s.takes(item),
                )))
          item,
    ];
    expect(shown, isNotEmpty);
    for (final code in const ['ru', 'en', 'zh']) {
      final l10n = lookupAppLocalizations(Locale(code));
      for (final item in shown) {
        final name = shopItemName(l10n, item.id);
        final painter = TextPainter(
          text: TextSpan(
            text: name,
            style: sceneText(
              size: 10,
              weight: 800,
            ).copyWith(fontFamilyFallback: const ['CJK']),
          ),
          maxLines: 2,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 92 - 12);
        expect(
          painter.didExceedMaxLines,
          isFalse,
          reason: '$code: «$name» не помещается в две строки',
        );
        painter.dispose();
      }
    }
  });

  testWidgets('карточка ленты выше на строку — картинки прежние (U-49)', (
    tester,
  ) async {
    await pump(tester);
    final card = tester.getSize(
      find
          .ancestor(
            of: find.text('Картина мишка'),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    expect(card.height, FurnishBar.cardHeight);
    // Место под название — две строки по 12.
    final name = tester.getSize(
      find
          .ancestor(
            of: find.text('Картина мишка'),
            matching: find.byType(SizedBox),
          )
          .first,
    );
    expect(name.height, 24);
  });
}
