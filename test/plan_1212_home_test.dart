// Список по TestFlight 12.12, пункты 8–10, на настоящем главном экране:
// дуга блюд после еды (п. 8), кольца ухода открыты, пока их не свернули
// (п. 9), свайп по комнатам с остановкой на краях (п. 10). Три телефона и
// планшет, мальчик и девочка, все стадии.
@Tags(['rive'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/bear/bear_action.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_phrases.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/game/app_section.dart';
import 'package:teddy_tales/game/food.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/home_screen.dart';
import 'package:teddy_tales/theme/app_theme.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/dish_carousel.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/feed_burst.dart';
import 'package:teddy_tales/widgets/furnish_bar.dart';
import 'package:teddy_tales/widgets/paw_menu.dart';
import 'package:teddy_tales/widgets/paw_zone.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';
import 'package:teddy_tales/widgets/sleeping_elsewhere.dart';
import 'package:teddy_tales/widgets/tablet_scale.dart';

/// Экраны проверки: три телефона и планшет (только вертикально).
const screens = <(String, Size, EdgeInsets)>[
  ('375×667', Size(375, 667), EdgeInsets.only(top: 20)),
  ('390×844', Size(390, 844), EdgeInsets.only(top: 47, bottom: 34)),
  ('430×932', Size(430, 932), EdgeInsets.only(top: 59, bottom: 34)),
  ('820×1180', Size(820, 1180), EdgeInsets.only(top: 24, bottom: 20)),
];

final ringFood = find.byIcon(Icons.restaurant);
final toggle = find.byKey(const ValueKey('care.toggle'));

class Home {
  Home._(this.tester, this.bear, this.game, this.size);

  final WidgetTester tester;
  final BearController bear;
  final GameState game;
  final Size size;

  static Future<Home> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
    BearSkin skin = BearSkin.boy,
    BearStage stage = BearStage.growing,
    double food = 60,
    double hygiene = 100,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = FakeViewPadding(top: padding.top, bottom: padding.bottom);
    addTearDown(tester.view.reset);
    final bear = BearController(
      initialState: BearState(
        stage: stage,
        skin: skin,
        stats: BearCareStats(food: food, hygiene: hygiene),
      ),
    );
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 12, 1)),
      walletFloor: 0,
    )..earn(200);
    game.onDish = (_) async => FoodAnswer.fed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => TabletScale(child: child!),
        home: HomeScreen(
          controller: bear,
          game: game,
          language: BearLanguage.ru,
          onLanguageChanged: (_) {},
        ),
      ),
    );
    final home = Home._(tester, bear, game, size);
    // комната проявилась, окна запуска закрыты
    await home.wait(const Duration(seconds: 5));
    return home;
  }

  Future<void> wait(Duration time) async {
    for (
      var t = Duration.zero;
      t < time;
      t += const Duration(milliseconds: 100)
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  RoomKind get room =>
      tester.widget<RoomSceneBackdrop>(find.byType(RoomSceneBackdrop)).room;

  bool get ringsOpen => ringFood.evaluate().isNotEmpty;

  /// Перейти в комнату — как кольцо ухода наверху.
  Future<void> ring(BearAction action) async {
    tester.widget<CareStatsPanel>(find.byType(CareStatsPanel)).onAction!(
      action,
    );
    await wait(const Duration(milliseconds: 700));
  }

  /// Пункт лапы — как нажатие в её веере.
  Future<void> paw(AppSection section) async {
    tester.widget<PawMenu>(find.byType(PawMenu)).onSelected(section);
    await wait(const Duration(milliseconds: 700));
  }

  /// Кнопка комнаты по подписи — как нажатие пальцем (её колбэк).
  Future<void> press(String label) async {
    final tappable = find
        .ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate(
            (w) =>
                (w is InkWell && w.onTap != null) ||
                (w is GestureDetector && w.onTap != null),
          ),
        )
        .first;
    final w = tester.widget(tappable);
    if (w is InkWell) {
      w.onTap!();
    } else {
      (w as GestureDetector).onTap!();
    }
    await wait(const Duration(milliseconds: 600));
  }

  /// Быстрый свайп пальцем по комнате: [left] — справа налево. [y] — доля
  /// высоты экрана, где ведут палец.
  Future<void> flick({required bool left, double y = 0.42}) async {
    final w = size.width;
    final from = Offset(left ? 0.78 * w : 0.22 * w, y * size.height);
    await tester.flingFrom(from, Offset(left ? -0.5 * w : 0.5 * w, 0), 1400);
    await wait(const Duration(milliseconds: 600));
  }

  /// Быстрый свайп, начатый в точке [from].
  Future<void> flickFrom(Offset from, {required bool left}) async {
    await tester.flingFrom(
      from,
      Offset(left ? -0.4 * size.width : 0.4 * size.width, 0),
      1400,
    );
    await wait(const Duration(milliseconds: 600));
  }

  /// Медленный свайп по стене (0,6 с).
  Future<void> slowSwipe({required bool left, double y = 0.30}) async {
    final w = size.width;
    await tester.timedDragFrom(
      Offset(left ? 0.8 * w : 0.2 * w, y * size.height),
      Offset(left ? -0.55 * w : 0.55 * w, 0),
      const Duration(milliseconds: 600),
    );
    await wait(const Duration(milliseconds: 600));
  }

  /// Стол с блюдами: нажали на тарелку перед мишкой.
  void pick(Dish dish) {
    tester
        .widget<DishCarousel<Dish>>(find.byType(DishCarousel<Dish>))
        .onBuy(dish);
  }

  bool get dishesShown => find.byType(DishCarousel<Dish>).evaluate().isNotEmpty;

  List<String> get table => [
    for (final d
        in tester
            .widget<DishCarousel<Dish>>(find.byType(DishCarousel<Dish>))
            .dishes)
      d.id,
  ];

  DishArc get arc =>
      tester.widget<DishCarousel<Dish>>(find.byType(DishCarousel<Dish>)).arc;

  /// Блюдо перед мишкой.
  String get front => table[arc.current];

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    game.dispose();
    bear.dispose();
  }
}

/// Шрифты приложения: в тестах по умолчанию шрифт-заглушка с квадратными
/// буквами, и подписи плиток ленты выходили бы за свои места.
Future<void> loadAppFonts() async {
  for (final (family, files) in const [
    ('Nunito', ['assets/fonts/Nunito.ttf']),
    (
      'Roboto',
      [
        'assets/fonts/Roboto-Light.ttf',
        'assets/fonts/Roboto-Regular.ttf',
        'assets/fonts/Roboto-Medium.ttf',
        'assets/fonts/Roboto-Bold.ttf',
      ],
    ),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(
        Future.value(ByteData.sublistView(File(file).readAsBytesSync())),
      );
    }
    await loader.load();
  }
}

void main() {
  setUpAll(loadAppFonts);
  tearDown(FoodRules.reset);

  group('П. 10: свайп по комнатам', () {
    for (final (name, size, padding) in screens) {
      for (final skin in BearSkin.values) {
        for (final stage in BearStage.values) {
          testWidgets('$name, ${skin.name}, ${stage.name}: '
              'игровая → кухня → ванная → спальня и обратно, края стоят', (
            tester,
          ) async {
            final home = await Home.open(
              tester,
              size: size,
              padding: padding,
              skin: skin,
              stage: stage,
            );
            expect(home.room, RoomKind.nursery);
            // с игровой вправо — край, ничего (заказчик 12.12)
            await home.flick(left: false);
            expect(home.room, RoomKind.nursery);
            for (final next in [
              RoomKind.kitchen,
              RoomKind.bath,
              RoomKind.bedroom,
            ]) {
              await home.flick(left: true);
              expect(home.room, next);
            }
            // со спальни влево — край, ничего
            await home.flick(left: true);
            expect(home.room, RoomKind.bedroom);
            for (final back in [
              RoomKind.bath,
              RoomKind.kitchen,
              RoomKind.nursery,
            ]) {
              await home.flick(left: false);
              expect(home.room, back);
            }
            await home.close();
          });
        }
      }
    }

    testWidgets('по стене медленно, по полу и над головой мишка — листает '
        '(комната целиком, не только у края)', (tester) async {
      final home = await Home.open(tester);
      await home.slowSwipe(left: true);
      expect(home.room, RoomKind.kitchen);
      for (final y in [0.32, 0.45, 0.58]) {
        await home.flick(left: true, y: y);
        expect(home.room, RoomKind.bath, reason: 'кухня, высота $y');
        await home.flick(left: false, y: y);
        expect(home.room, RoomKind.kitchen, reason: 'ванная, высота $y');
      }
      await home.close();
    });

    testWidgets('переход мягкий, 0,25 с — как у колец (U-46)', (tester) async {
      final home = await Home.open(tester);
      final w = home.size.width;
      await tester.flingFrom(
        Offset(0.78 * w, 0.42 * home.size.height),
        Offset(-0.5 * w, 0),
        1400,
      );
      await tester.pump();
      final fade = find.byWidgetPredicate(
        (w) =>
            w is FadeTransition &&
            find
                .descendant(
                  of: find.byWidget(w),
                  matching: find.byType(RoomSceneBackdrop),
                )
                .evaluate()
                .isNotEmpty,
      );
      double opacity() =>
          tester.widgetList<FadeTransition>(fade).last.opacity.value;
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacity(), inExclusiveRange(0, 1), reason: 'гаснет');
      expect(home.room, RoomKind.nursery);
      await tester.pump(const Duration(milliseconds: 100));
      expect(home.room, RoomKind.kitchen, reason: 'сменилась в тёмной точке');
      await tester.pump(const Duration(milliseconds: 150));
      expect(opacity(), 1);
      await home.close();
    });

    testWidgets('лента эмоций листается сама, комната стоит', (tester) async {
      final home = await Home.open(tester);
      final strip = tester.getCenter(find.byType(EmotionTestStrip));
      await home.flickFrom(strip, left: true);
      await home.flickFrom(strip, left: false);
      expect(home.room, RoomKind.nursery);
      await home.close();
    });

    testWidgets('кольца и лапа не листают', (tester) async {
      final home = await Home.open(tester);
      await home.flickFrom(tester.getCenter(toggle), left: true);
      await home.flickFrom(tester.getCenter(ringFood), left: true);
      // сама лапа — круг внизу справа
      await home.flickFrom(PawZone.rect(home.size).center, left: true);
      expect(home.room, RoomKind.nursery);
      await home.close();
    });

    testWidgets('дуга блюд крутится сама, комната стоит; мимо дуги — листает', (
      tester,
    ) async {
      final home = await Home.open(tester);
      await home.ring(BearAction.feed);
      await home.press('Готовые блюда');
      await home.wait(const Duration(seconds: 3));
      final before = home.front;
      final band = tester.getCenter(
        find.byKey(const ValueKey('dish-carousel-band')),
      );
      await home.flickFrom(band, left: true);
      await home.wait(const Duration(seconds: 1));
      expect(home.room, RoomKind.kitchen);
      expect(home.front, isNot(before), reason: 'дуга провернулась');
      // выше дуги — стена кухни: листает
      await home.flick(left: true, y: 0.3);
      expect(home.room, RoomKind.bath);
      await home.close();
    });

    testWidgets('тап по вещи и по комнате — как раньше, без смены комнаты', (
      tester,
    ) async {
      final home = await Home.open(tester);
      await tester.tapAt(Offset(home.size.width * 0.8, home.size.height * 0.4));
      await home.wait(const Duration(milliseconds: 600));
      expect(home.room, RoomKind.nursery);
      await home.close();
    });

    testWidgets('обустройство: не листает', (tester) async {
      final home = await Home.open(tester);
      await home.paw(AppSection.room);
      expect(find.byType(FurnishBar), findsOneWidget);
      await home.flick(left: true);
      await home.flick(left: true, y: 0.3);
      expect(home.room, RoomKind.nursery);
      await home.close();
    });

    testWidgets('магазин и урок поверх: не листает', (tester) async {
      final home = await Home.open(tester);
      for (final section in [AppSection.shop, AppSection.learning]) {
        await home.paw(section);
        await home.flick(left: true, y: 0.2);
        expect(home.room, RoomKind.nursery, reason: section.name);
        Navigator.of(tester.element(find.byType(EmotionTestStrip))).pop();
        await home.wait(const Duration(seconds: 1));
      }
      // окна закрыты — снова листает
      await home.flick(left: true);
      expect(home.room, RoomKind.kitchen);
      await home.close();
    });

    testWidgets('«Поиграть»: пока идёт игра — не листает', (tester) async {
      final home = await Home.open(tester);
      await home.press('Поиграть');
      await home.flick(left: true);
      expect(home.room, RoomKind.nursery);
      await home.close();
    });

    testWidgets('анимация роста: не листает', (tester) async {
      final home = await Home.open(tester);
      await home.press('Подрос');
      await home.flick(left: true, y: 0.3);
      expect(home.room, RoomKind.nursery);
      await home.wait(const Duration(seconds: 12));
      await home.close();
    });

    testWidgets('купание: не листает', (tester) async {
      final home = await Home.open(tester);
      await home.ring(BearAction.wash);
      await home.press('Искупаться');
      await home.flick(left: true);
      await home.flick(left: false);
      expect(home.room, RoomKind.bath);
      await home.close();
    });

    testWidgets('сон: засыпание и пробуждение — не листает; сам сон — '
        'листает, как кольца', (tester) async {
      // Решение 12.12: кольца во сне ведут по комнатам — значит, и свайп.
      final home = await Home.open(tester);
      await home.ring(BearAction.sleep);
      await home.press('Уложить спать');
      // идёт отсчёт до сна на одеяле (4 с)
      await home.flick(left: false);
      expect(home.room, RoomKind.bedroom, reason: 'засыпает');
      await home.wait(const Duration(seconds: 4));
      expect(home.game.asleep, isTrue);
      await home.flick(left: false);
      expect(home.room, RoomKind.bath, reason: 'спит — листает');
      expect(find.byType(SleepingElsewhere), findsOneWidget);
      await home.flick(left: false);
      expect(home.room, RoomKind.kitchen);
      await home.ring(BearAction.play);
      expect(home.room, RoomKind.nursery, reason: 'кольца ведут, как раньше');
      await home.flick(left: true);
      expect(home.room, RoomKind.kitchen);

      // разбудили — пробуждение (≈ 8 с): не листает
      tester.widget<SleepingElsewhere>(find.byType(SleepingElsewhere)).onWake();
      await home.wait(const Duration(milliseconds: 600));
      expect(home.game.asleep, isFalse);
      await home.flick(left: true);
      expect(home.room, RoomKind.kitchen, reason: 'просыпается');
      await home.wait(const Duration(seconds: 8));
      await home.flick(left: true);
      expect(home.room, RoomKind.bath, reason: 'проснулся — листает');
      await home.close();
    });

    testWidgets('еда: пока мишка ест блюдо — не листает, доел — листает', (
      tester,
    ) async {
      final home = await Home.open(tester);
      await home.ring(BearAction.feed);
      await home.press('Готовые блюда');
      await home.wait(const Duration(seconds: 3));
      home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == home.front));
      await home.wait(const Duration(milliseconds: 600));
      await home.flick(left: true, y: 0.3);
      expect(home.room, RoomKind.kitchen);
      // мишка доел (без рига — по сроку еды)
      await home.wait(const Duration(seconds: 13));
      await home.flick(left: true, y: 0.3);
      expect(home.room, RoomKind.bath);
      await home.close();
    });

    for (final skin in BearSkin.values) {
      testWidgets('новорождённый (${skin.name}): бутылочка и подгузник — не '
          'листает', (tester) async {
        final home = await Home.open(
          tester,
          skin: skin,
          stage: BearStage.newborn,
        );
        await home.ring(BearAction.feed);
        await home.press('Бутылочка');
        await home.flick(left: true, y: 0.3);
        expect(home.room, RoomKind.kitchen);
        await home.wait(const Duration(seconds: 1));
        await home.ring(BearAction.wash);
        await home.press('Подгузник');
        await home.flick(left: true);
        await home.flick(left: false);
        expect(home.room, RoomKind.bath);
        await home.close();
      });
    }
  });

  group('П. 8: дуга блюд после еды', () {
    for (final (name, size, padding) in screens) {
      for (final skin in BearSkin.values) {
        testWidgets('$name, ${skin.name}: съел — дуга на столе, съеденного '
            'нет, следующее подъехало; закрывает только крестик', (
          tester,
        ) async {
          // «Еда» 90: одно блюдо — и шкала полна; до 12.12 стол закрывался
          final home = await Home.open(
            tester,
            size: size,
            padding: padding,
            skin: skin,
            food: 90,
          );
          await home.ring(BearAction.feed);
          await home.press('Готовые блюда');
          await home.wait(const Duration(seconds: 3));
          final first = home.front;
          final next = home.table[(home.arc.current + 1) % home.table.length];
          home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == first));
          await home.wait(const Duration(milliseconds: 600));
          expect(home.bear.stats.food, 100);
          expect(home.dishesShown, isTrue, reason: 'дуга осталась');
          expect(home.table, isNot(contains(first)), reason: 'съеденного нет');
          expect(home.arc.gap, greaterThan(0), reason: 'место пустует, ест');

          // мишка доел (без рига — по сроку еды) — следующее подъехало
          await home.wait(const Duration(seconds: 13));
          expect(home.arc.gap, 0);
          expect(home.front, next);
          expect(home.dishesShown, isTrue);

          // и его можно сразу съесть — без «Готовых блюд»
          home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == next));
          await home.wait(const Duration(milliseconds: 600));
          expect(home.table, isNot(contains(next)));
          expect(home.dishesShown, isTrue);

          // ждём сколько угодно — дуга на месте
          await home.wait(const Duration(seconds: 20));
          expect(home.dishesShown, isTrue);

          // закрывает только крестик под табло
          await tester.tap(find.byKey(const ValueKey('dish-close')));
          await home.wait(const Duration(milliseconds: 600));
          expect(home.dishesShown, isFalse);
          await home.close();
        });
      }
    }

    testWidgets('касание стола, пока мишка ест, — следующее сразу (U-55)', (
      tester,
    ) async {
      final home = await Home.open(tester, food: 90);
      await home.ring(BearAction.feed);
      await home.press('Готовые блюда');
      await home.wait(const Duration(seconds: 3));
      home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == home.front));
      await home.wait(const Duration(milliseconds: 300));
      expect(home.arc.gap, greaterThan(0));
      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey('dish-carousel-band'))),
      );
      await home.wait(const Duration(seconds: 1));
      expect(home.arc.gap, 0);
      expect(home.dishesShown, isTrue);
      await home.close();
    });

    testWidgets('«Я сыт!» — дуга остаётся, тарелка на месте', (tester) async {
      FoodRules.apply({
        'food_rules': {'refuse_at': 95},
      });
      final home = await Home.open(tester, food: 97);
      await home.ring(BearAction.feed);
      await home.press('Готовые блюда');
      await home.wait(const Duration(seconds: 3));
      final dish = home.front;
      home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == dish));
      await home.wait(const Duration(seconds: 2));
      expect(home.dishesShown, isTrue);
      expect(home.table, contains(dish));
      expect(home.front, dish);
      await home.close();
    });

    testWidgets('проголодался — съеденное вернулось на открытую дугу', (
      tester,
    ) async {
      final home = await Home.open(tester, food: 90);
      await home.ring(BearAction.feed);
      await home.press('Готовые блюда');
      await home.wait(const Duration(seconds: 3));
      final dish = home.front;
      home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == dish));
      await home.wait(const Duration(seconds: 13));
      expect(home.table, isNot(contains(dish)));
      home.bear.setStats(const BearCareStats(food: 10));
      // стол проверяет голод раз в полминуты
      await home.wait(const Duration(seconds: 31));
      expect(home.dishesShown, isTrue);
      expect(home.table, contains(dish));
      await home.close();
    });

    testWidgets('съедено всё — пустой стол убирается, «Готовые блюда» '
        'говорят, что всё съедено', (tester) async {
      final home = await Home.open(tester, food: 50);
      await home.ring(BearAction.feed);
      await home.press('Готовые блюда');
      await home.wait(const Duration(seconds: 3));
      while (home.dishesShown) {
        home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == home.front));
        await home.wait(const Duration(milliseconds: 300));
        if (!home.dishesShown) break;
        await tester.tapAt(
          tester.getCenter(find.byKey(const ValueKey('dish-carousel-band'))),
        );
        await home.wait(const Duration(seconds: 1));
      }
      expect(home.game.coins, lessThan(200));
      expect(home.dishesShown, isFalse);
      await home.wait(const Duration(seconds: 13));
      await home.close();
    });
  });

  group('П. 9: кольца ухода — открыты, пока их не свернули', () {
    for (final (name, size, padding) in screens) {
      testWidgets('$name: при запуске открыты и сами не сворачиваются, ни при '
          'входе в комнату, ни по свайпу', (tester) async {
        final home = await Home.open(tester, size: size, padding: padding);
        expect(home.ringsOpen, isTrue);
        await home.wait(const Duration(seconds: 10));
        expect(home.ringsOpen, isTrue, reason: 'через 10 с');
        for (final action in [
          BearAction.feed,
          BearAction.wash,
          BearAction.sleep,
          BearAction.play,
        ]) {
          await home.ring(action);
          await home.wait(const Duration(seconds: 4));
          expect(home.ringsOpen, isTrue, reason: '${action.name}: вошли');
        }
        await home.flick(left: true);
        await home.wait(const Duration(seconds: 4));
        expect(home.room, RoomKind.kitchen);
        expect(home.ringsOpen, isTrue, reason: 'свайп');
        await home.close();
      });

      testWidgets('$name: свернули крестиком — так и держится в комнатах и '
          'после обустройства; тап по кругу — открыты', (tester) async {
        final home = await Home.open(tester, size: size, padding: padding);
        final open = tester.getRect(toggle);
        await tester.tap(toggle);
        await home.wait(const Duration(seconds: 1));
        expect(home.ringsOpen, isFalse);
        expect(tester.getRect(toggle), open, reason: 'круг на своём месте');

        await home.ring(BearAction.feed);
        await home.flick(left: true);
        await home.wait(const Duration(seconds: 4));
        expect(home.room, RoomKind.bath);
        expect(home.ringsOpen, isFalse, reason: 'смена комнат');

        await home.ring(BearAction.play);
        await home.paw(AppSection.room);
        tester.widget<FurnishBar>(find.byType(FurnishBar)).onDone();
        await home.wait(const Duration(seconds: 1));
        expect(find.byType(FurnishBar), findsNothing);
        expect(home.ringsOpen, isFalse, reason: 'после обустройства');
        expect(tester.getRect(toggle), open);

        await tester.tap(toggle);
        await home.wait(const Duration(seconds: 1));
        expect(home.ringsOpen, isTrue);
        await home.wait(const Duration(seconds: 10));
        expect(home.ringsOpen, isTrue);
        await home.close();
      });
    }

    testWidgets('после перезапуска — снова открыты', (tester) async {
      var home = await Home.open(tester);
      await tester.tap(toggle);
      await home.wait(const Duration(seconds: 1));
      expect(home.ringsOpen, isFalse);
      await home.close();
      home = await Home.open(tester);
      expect(home.ringsOpen, isTrue);
      await home.close();
    });

    testWidgets('свёрнуты, а мишка поел: ряд не раскрылся, пузырь сытости '
        'летит в общий круг', (tester) async {
      final home = await Home.open(tester, food: 50);
      final fx = tester.widget<FeedBurstLayer>(find.byType(FeedBurstLayer)).fx;
      // открыт — цель пузыря кольцо «Еда»
      expect(
        fx.targetBox,
        same(fx.foodRing.currentContext!.findRenderObject()),
      );
      await tester.tap(toggle);
      await home.wait(const Duration(seconds: 1));
      await home.ring(BearAction.feed);
      await home.press('Готовые блюда');
      await home.wait(const Duration(seconds: 3));
      home.pick(FoodCatalog.dishes.firstWhere((d) => d.id == home.front));
      for (var i = 0; i < 30; i++) {
        await home.wait(const Duration(milliseconds: 100));
        expect(home.ringsOpen, isFalse, reason: 'сам не раскрывается');
        if (fx.busy) {
          expect(
            fx.targetBox,
            same(fx.totalRing.currentContext!.findRenderObject()),
            reason: 'пузырь — в общий круг',
          );
        }
      }
      await home.wait(const Duration(seconds: 10));
      expect(home.ringsOpen, isFalse);
      expect(home.bear.stats.food, greaterThan(50));
      await home.close();
    });

    testWidgets('свёрнуты, а мишка искупался: ряд не раскрылся', (
      tester,
    ) async {
      final home = await Home.open(tester, hygiene: 30);
      await tester.tap(toggle);
      await home.wait(const Duration(seconds: 1));
      await home.ring(BearAction.wash);
      await home.press('Искупаться');
      for (var i = 0; i < 25; i++) {
        await home.wait(const Duration(seconds: 1));
        expect(home.ringsOpen, isFalse);
      }
      expect(home.bear.stats.hygiene, greaterThan(30), reason: 'докупался');
      await home.close();
    });

    testWidgets('анимация роста сворачивает ряд, после неё — снова открыт', (
      tester,
    ) async {
      final home = await Home.open(tester);
      await home.press('Подрос');
      await home.wait(const Duration(seconds: 1));
      expect(home.ringsOpen, isFalse);
      // сцена и карточка: пропустить касанием ленты, закрыть карточку
      for (var i = 0; i < 3 && home.ringsOpen == false; i++) {
        await tester.tapAt(tester.getCenter(find.byType(EmotionTestStrip)));
        await home.wait(const Duration(seconds: 2));
      }
      await home.wait(const Duration(seconds: 2));
      expect(home.ringsOpen, isTrue);
      await home.close();
    });
  });
}
