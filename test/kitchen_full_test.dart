// «Я сыт!» (КП 6.4; макет 12.12, вариант А, порог 95 %): сытый мишка
// отказывается от блюда, рецепта и бутылочки — порог с сервера
// (`food_rules.refuse_at`), 0 — всё как раньше; облачко на кухне — слева у
// окна и не поверх ленты и лапы.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/game/food.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/home_screen.dart'
    show kitchenBubbleSpot, kitchenFullBubble;
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/home_zones.dart';
import 'package:teddy_tales/widgets/paw_zone.dart';
import 'package:teddy_tales/widgets/pet_speech_bubble.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

({BearController bear, GameState game, List<String> server}) _kitchen({
  required double food,
  int coins = 100,
}) {
  final bear = BearController(
    initialState: BearState(stats: BearCareStats(food: food)),
  );
  final game = GameState(
    bear: bear,
    profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
    walletFloor: 0,
  )..earn(coins);
  final server = <String>[];
  game.onDish = (id) async {
    server.add('dish:$id');
    return FoodAnswer.fed;
  };
  game.onRecipe = (id) async {
    server.add('recipe:$id');
    return FoodAnswer.fed;
  };
  game.onBottle = () => server.add('bottle');
  return (bear: bear, game: game, server: server);
}

void main() {
  tearDown(FoodRules.reset);

  group('Порог с сервера (food_rules.refuse_at)', () {
    test('нет настройки — отказа нет', () {
      expect(FoodRules.refuseAt, 0);
      expect(FoodRules.refuses(100), isFalse);
    });

    test('95: сыт с 95, на 94,9 — ещё ест (как check_hungry)', () {
      FoodRules.apply({
        'food_rules': {'refuse_at': 95},
      });
      expect(FoodRules.refuseAt, 95);
      expect(FoodRules.refuses(95), isTrue);
      expect(FoodRules.refuses(100), isTrue);
      expect(FoodRules.refuses(94.9), isFalse);
    });

    test('0 после 95 — снова выключено; чужой формат порог не трогает', () {
      FoodRules.apply({
        'food_rules': {'refuse_at': 95},
      });
      FoodRules.apply({'food_rules': 'x'});
      FoodRules.apply(const {});
      expect(FoodRules.refuseAt, 95);
      FoodRules.apply({
        'food_rules': {'refuse_at': 0},
      });
      expect(FoodRules.refuses(100), isFalse);
    });
  });

  group('Сытый отказывается (порог 95)', () {
    setUp(
      () => FoodRules.apply({
        'food_rules': {'refuse_at': 95},
      }),
    );

    test('блюдо: отказ — монеты, «Еда» и сервер не тронуты', () {
      final it = _kitchen(food: 96);
      final dish = FoodCatalog.dishes.first;

      expect(it.game.full, isTrue);
      expect(it.game.offerDish(dish), FoodOffer.full);
      expect(it.game.coins, 100);
      expect(it.bear.stats.food, 96);
      expect(it.server, isEmpty);
    });

    test('блюдо: «Еда» 94 — ест, как раньше', () {
      final it = _kitchen(food: 94);
      final dish = FoodCatalog.dishes.first;

      expect(it.game.full, isFalse);
      expect(it.game.offerDish(dish), FoodOffer.fed);
      expect(it.game.coins, 100 - dish.price);
      expect(it.server, ['dish:${dish.id}']);
    });

    test('блюдо: не хватает монет — «не хватает», а не «сыт»', () {
      final it = _kitchen(food: 50, coins: 0);
      expect(it.game.offerDish(FoodCatalog.dishes.last), FoodOffer.noCoins);
    });

    test('рецепт и бутылочка: сытому — отказ (full), голодному — можно', () {
      // Рецепт кухня отказывает до начала готовки, бутылочку — до того, как
      // она появится: по тому же [GameState.full].
      expect(_kitchen(food: 95).game.full, isTrue);
      expect(_kitchen(food: 100).game.full, isTrue);
      expect(_kitchen(food: 30).game.full, isFalse);
    });

    test('«Еда» упала ниже порога — снова ест', () {
      final it = _kitchen(food: 96);
      expect(it.game.full, isTrue);
      it.bear.takeBackFood(2);
      expect(it.game.full, isFalse);
      expect(it.game.offerDish(FoodCatalog.dishes.first), FoodOffer.fed);
    });
  });

  group('Порог 0 — всё как раньше', () {
    test('сытый на 100 ест блюдо, готовит и пьёт бутылочку', () async {
      final it = _kitchen(food: 100);
      final dish = FoodCatalog.dishes.first;
      final recipe = FoodCatalog.recipes.first;

      expect(it.game.full, isFalse);
      expect(it.game.offerDish(dish), FoodOffer.fed);
      it.game.completeRecipe(recipe);
      it.game.feedWithBottle();
      await Future<void>.delayed(Duration.zero);

      expect(it.server, ['dish:${dish.id}', 'recipe:${recipe.id}', 'bottle']);
      expect(it.game.coins, 100 - dish.price + recipe.reward);
      expect(it.game.fullRefused, isNull);
    });
  });

  group('Облачко «Я сыт!»', () {
    Widget app(Widget child, {Locale locale = const Locale('ru')}) =>
        MaterialApp(
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        );

    testWidgets('появилось — молчит; номер вырос — печатает и тает', (
      tester,
    ) async {
      Widget bubble(int serial) => app(
        Center(
          child: SayBubble(text: 'Спасибо, я сыт!', serial: serial),
        ),
      );

      // Вернулись на кухню после отказа — прошлый не повторяется.
      await tester.pumpWidget(bubble(3));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.descendant(
          of: find.byType(SayBubble),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
      expect(find.textContaining('Спасибо'), findsNothing);

      await tester.pumpWidget(bubble(4));
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pump(const Duration(milliseconds: 35 * 20));
      expect(find.textContaining('Спасибо, я сыт!'), findsOneWidget);

      // 3,5 с держится, потом тает за 320 мс.
      await tester.pump(const Duration(seconds: 3));
      expect(find.textContaining('Спасибо, я сыт!'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Спасибо, я сыт!'), findsNothing);
    });

    testWidgets('касаний не ловит', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        app(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const Center(child: SayBubble(text: 'Сыт', serial: 0)),
          ),
        ),
      );
      await tester.pumpWidget(
        app(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const Center(child: SayBubble(text: 'Сыт', serial: 1)),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(SayBubble), warnIfMissed: false);
      expect(taps, 1, reason: 'касание ушло под облачко');
      await tester.pump(const Duration(seconds: 5));
    });

    // Экраны, как в проверках главного экрана: телефоны и планшет.
    const phones = [Size(375, 667), Size(390, 844), Size(430, 932)];
    const tablet = Size(820, 1180);

    for (final (size, isTablet) in [
      for (final s in phones) (s, false),
      (tablet, true),
    ]) {
      for (final baby in [false, true]) {
        for (final locale in const [Locale('ru'), Locale('en'), Locale('zh')]) {
          testWidgets('${size.width.toInt()}×${size.height.toInt()} '
              '${baby ? 'малыш' : '«ребёнок»'} ${locale.languageCode}: '
              'слева от головы, не поверх ленты, лапы и кнопок', (
            tester,
          ) async {
            await tester.binding.setSurfaceSize(size);
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final frame = RoomFrame.of(
              size,
              RoomKind.kitchen,
              tablet: isTablet,
            );
            Widget scene(int serial) => app(
              Builder(
                builder: (context) => Stack(
                  children: [
                    kitchenFullBubble(
                      frame: frame,
                      baby: baby,
                      // самая длинная реплика — рецепту
                      text: context.l10n.kitchenFullCook,
                      serial: serial,
                    ),
                  ],
                ),
              ),
              locale: locale,
            );
            await tester.pumpWidget(scene(0));
            await tester.pumpWidget(scene(1));
            await tester.pump(const Duration(seconds: 2));

            final box = tester.getRect(find.byType(SayBubble));
            final spot = kitchenBubbleSpot(frame, baby: baby);
            // У края экрана, правым краем к голове, не выше верха места.
            expect(box.left, greaterThanOrEqualTo(8 - 0.5));
            expect(box.right, lessThanOrEqualTo(spot.right + 0.5));
            expect(box.top, closeTo(spot.top, 0.5));
            // Хвостик тянется к голове — правее и ниже облачка.
            expect(spot.tail.dx, greaterThan(box.right - 40));
            expect(spot.tail.dy, greaterThan(box.top));
            // Лапа и лента (на кухне ленты нет — облачко выше места, где
            // она стоит в игровой) и кнопки кухни внизу.
            final paw = PawZone.rect(size);
            expect(box.overlaps(paw), isFalse);
            final stripTop =
                size.height -
                (isTablet
                    ? HomeZones.stripBottomTablet
                    : HomeZones.stripBottomPhone) -
                EmotionTestStrip.height;
            expect(box.bottom, lessThan(stripTop));
            // Кнопки кухни и строка-просьба над ними: низ 34, две по 44.
            expect(box.bottom, lessThan(size.height - 34 - 44 - 12 - 44));
            await tester.pump(const Duration(seconds: 5));
          });
        }
      }
    }
  });
}
