import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_slots.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/glass_panel.dart';
import 'package:teddy_tales/widgets/room_item_sheet.dart';

/// Окно вещи в комнате — выше лапы и ленты эмоций (заказчик 06.12, U-25).
///
/// Было: окно «Кресло мятное» с «Убрать из комнаты» и пятью строками
/// «Заменить на» ложилось на ленту и лапу (375 × 667 — целиком, 430 × 932
/// — верх ленты). Теперь окно встаёт выше них, список короче и листается.
void main() {
  late BearController bear;
  late GameState game;

  // Лапа и лента эмоций над ней на телефоне: низ ленты — 102, высота — 86,
  // зазор 8 (`_stripTop` главного экрана).
  const keep = 102.0 + 86 + 8;

  setUp(() {
    bear = BearController();
    game = GameState(
      bear: bear,
      profile: PetProfile(
        name: 'Тедди',
        birthAt: DateTime(2026, 6, 1),
        coins: 5000,
      ),
      owned: {'armchair_sage'},
      placed: const {},
    );
    game.placeInSlot('nursery.floor_left', 'armchair_sage');
  });

  tearDown(() {
    game.dispose();
    bear.dispose();
  });

  Future<void> open(WidgetTester tester, Size screen) async {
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
                onPressed: () => showSlotSheet(
                  context: context,
                  game: game,
                  slot: slotById('nursery.floor_left')!,
                  keepBottom: keep,
                ),
                child: const Text('кресло'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('кресло'));
    await tester.pumpAndSettle();
  }

  for (final screen in const [Size(375, 667), Size(430, 932)]) {
    testWidgets('$screen: окно выше ленты и лапы, список листается', (
      tester,
    ) async {
      await open(tester, screen);
      final panel = tester.getRect(find.byType(GlassPanel));
      expect(
        panel.bottom,
        lessThanOrEqualTo(screen.height - keep),
        reason: 'окно не заходит на ленту эмоций и лапу',
      );
      expect(find.text('Убери из моей комнаты'), findsOneWidget);

      // «Заменить на» — два с половиной ряда, остальное — прокруткой.
      final list = find.byKey(const ValueKey('slot-options'));
      expect(tester.getSize(list).height, lessThanOrEqualTo(131));
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      await tester.drag(list, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(0));
    });
  }
}
