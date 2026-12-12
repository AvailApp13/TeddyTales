// «Я сыт!» на главном экране (КП 6.4; макет 12.12, вариант А): кухня с
// настоящим мишкой — сытый не ест блюдо, не начинает готовку, не берёт
// бутылочку; облачко печатает реплику; при пороге 0 — ест, как раньше.
@Tags(['rive'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/bear/bear_action.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_phrases.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart' show BearFace;
import 'package:teddy_tales/game/food.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/home_screen.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/dish_carousel.dart';
import 'package:teddy_tales/widgets/kitchen_baby.dart';
import 'package:teddy_tales/widgets/kitchen_bear.dart';
import 'package:teddy_tales/widgets/kitchen_cooking.dart';
import 'package:teddy_tales/widgets/kitchen_hint.dart';
import 'package:teddy_tales/widgets/pet_speech_bubble.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(FoodRules.reset);

  Future<({BearController bear, GameState game, List<String> server})> open(
    WidgetTester tester, {
    required double food,
    BearStage stage = BearStage.firstSteps,
  }) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final bear = BearController(
      initialState: BearState(
        stats: BearCareStats(food: food),
        stage: stage,
      ),
    );
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
      walletFloor: 0,
    )..earn(100);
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
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(
          controller: bear,
          game: game,
          language: BearLanguage.ru,
          onLanguageChanged: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    return (bear: bear, game: game, server: server);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  /// Кольца ухода → «Еда»: кухня (как нажатие на кольцо).
  Future<void> toKitchen(WidgetTester tester) async {
    tester.widget<CareStatsPanel>(find.byType(CareStatsPanel)).onAction!(
      BearAction.feed,
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Кнопка кухни по подписи — как нажатие пальцем (её колбэк).
  Future<void> press(WidgetTester tester, String label) async {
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
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Стол с блюдами или рецептами: нажали на тарелку перед мишкой.
  void pick(WidgetTester tester, Object plate) {
    final dynamic carousel = tester.widget(
      find.byWidgetPredicate((w) => w is DishCarousel).last,
    );
    // ignore: avoid_dynamic_calls
    carousel.onBuy(plate);
  }

  List<String> table(WidgetTester tester) => [
    for (final w in tester.widgetList(
      find.byWidgetPredicate((w) => w is DishCarousel),
    ))
      for (final TablePlate d in (w as DishCarousel).dishes) d.id,
  ];

  String? said(WidgetTester tester) {
    final bubble = find.byType(SayBubble);
    if (bubble.evaluate().isEmpty) return null;
    final text = find.descendant(of: bubble, matching: find.byType(TypedText));
    if (text.evaluate().isEmpty) return null;
    return tester.widget<TypedText>(text).text;
  }

  testWidgets('блюдо у сытого: мотает головой, «Спасибо, я сыт!», '
      'тарелка и монеты на месте', (tester) async {
    FoodRules.apply({
      'food_rules': {'refuse_at': 95},
    });
    final it = await open(tester, food: 97);
    await toKitchen(tester);
    await press(tester, 'Готовые блюда');
    // Сытый не просит любимое блюдо — просьба спорила бы с «Я сыт!».
    expect(find.byType(KitchenHint), findsNothing);

    final bear = tester.widget<KitchenBear>(find.byType(KitchenBear));
    final faces = <BearFace?>[];
    bear.cue.addListener(() => faces.add(bear.cue.face));
    final dish = FoodCatalog.dishes.first;
    pick(tester, dish);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 1));

    expect(faces, contains(BearFace.bonusShake), reason: '№23 «Встряхнулся»');
    expect(said(tester), 'Спасибо, я сыт!');
    expect(it.game.coins, 100);
    expect(it.bear.stats.food, 97);
    expect(it.server, isEmpty);
    expect(table(tester), contains(dish.id), reason: 'тарелка на столе');
    await close(tester);
  });

  testWidgets('рецепт у сытого: готовка не начинается, '
      '«Я уже наелся. Давайте попозже?»', (tester) async {
    FoodRules.apply({
      'food_rules': {'refuse_at': 95},
    });
    final it = await open(tester, food: 99);
    await toKitchen(tester);
    await press(tester, 'Приготовить');
    pick(tester, FoodCatalog.recipes.first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(KitchenCooking), findsNothing);
    expect(said(tester), 'Я уже наелся. Давайте попозже?');
    expect(tester.widget<KitchenBear>(find.byType(KitchenBear)).refuse, 1);
    expect(it.game.coins, 100);
    expect(it.server, isEmpty);
    await close(tester);
  });

  testWidgets('бутылочка у сытого новорождённого: не появляется, '
      '«Спасибо, я сыт!»', (tester) async {
    FoodRules.apply({
      'food_rules': {'refuse_at': 95},
    });
    final it = await open(tester, food: 96, stage: BearStage.newborn);
    await toKitchen(tester);
    await press(tester, 'Бутылочка');

    final baby = tester.widget<KitchenBaby>(find.byType(KitchenBaby));
    expect(baby.bottle, 0, reason: 'бутылочка не появилась');
    expect(baby.refuse, 1, reason: 'мотает головой');
    expect(said(tester), 'Спасибо, я сыт!');
    expect(it.bear.stats.food, 96);
    expect(it.server, isEmpty);
    await close(tester);
  });

  testWidgets('порог 0: сытый ест, как раньше — облачка нет', (tester) async {
    final it = await open(tester, food: 97);
    await toKitchen(tester);
    await press(tester, 'Готовые блюда');
    final dish = FoodCatalog.dishes.first;
    pick(tester, dish);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 1));

    expect(it.server, ['dish:${dish.id}']);
    expect(it.game.coins, 100 - dish.price);
    expect(said(tester), isNull);
    expect(tester.widget<KitchenBear>(find.byType(KitchenBear)).refuse, 0);
    await tester.pump(const Duration(seconds: 10));
    await close(tester);
  });

  testWidgets('сервер сказал «сыт» (TT409), телефон порога не знал: '
      'монеты назад, блюдо снова на столе, тот же отказ', (tester) async {
    final it = await open(tester, food: 90);
    it.game.onDish = (id) async {
      it.server.add('dish:$id');
      return FoodAnswer.full;
    };
    await toKitchen(tester);
    await press(tester, 'Готовые блюда');
    final dish = FoodCatalog.dishes.first;
    pick(tester, dish);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 1));

    expect(it.server, ['dish:${dish.id}']);
    expect(it.game.coins, 100, reason: 'списания нет');
    expect(it.bear.stats.food, closeTo(90, 1e-9), reason: 'не съедено');
    expect(it.game.fullRefused, isNull, reason: 'экран забрал отказ');
    expect(said(tester), 'Спасибо, я сыт!');
    await tester.pump(const Duration(seconds: 10));
    if (find.text('Готовые блюда').evaluate().isNotEmpty &&
        table(tester).isEmpty) {
      await press(tester, 'Готовые блюда');
    }
    expect(table(tester), contains(dish.id), reason: 'блюдо вернулось');
    await close(tester);
  });
}
