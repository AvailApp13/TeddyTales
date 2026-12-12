// Кадры «было / стало» к списку по TestFlight 12.12, пункты 8–10: главный
// экран в тестовом рендере, PNG в папку из переменной TT_FRAMES_OUT. Без неё
// тест пропускается — в обычном прогоне ничего не пишет.
//
// Один и тот же файл гоняется на коде до правок («было») и после
// («стало»): берёт только то, что есть в обоих (главный экран, кольца,
// лапа, дуга блюд, жесты пальцем). Листы собирает
// `tool/plan_1212_sheets.py`.
//
// Rive-мишка в тестовом рендере не рисуется (движка Rive без графики здесь
// нет) — комнаты, кольца, блюда, кнопки и тело малыша настоящие.
@Tags(['rive'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/home_screen.dart';
import 'package:teddy_tales/theme/app_theme.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/dish_carousel.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/furnish_bar.dart';
import 'package:teddy_tales/widgets/paw_menu.dart';
import 'package:teddy_tales/widgets/tablet_scale.dart';

final String? _out = Platform.environment['TT_FRAMES_OUT'];

const _screens = <String, (Size, EdgeInsets)>{
  '375x667': (Size(375, 667), EdgeInsets.only(top: 20)),
  '390x844': (Size(390, 844), EdgeInsets.only(top: 47, bottom: 34)),
  '430x932': (Size(430, 932), EdgeInsets.only(top: 59, bottom: 34)),
  '820x1180': (Size(820, 1180), EdgeInsets.only(top: 24, bottom: 20)),
};

Future<void> _fonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  for (final (family, files) in [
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
    (
      'MaterialIcons',
      [
        '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ],
    ),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      if (!File(file).existsSync()) continue;
      loader.addFont(
        Future.value(ByteData.sublistView(File(file).readAsBytesSync())),
      );
    }
    await loader.load();
  }
}

/// Главный экран для съёмки.
class _Shot {
  _Shot(this.tester, this.name, this.size);

  final WidgetTester tester;
  final String name;
  final Size size;
  final GlobalKey _frame = GlobalKey();
  late BearController bear;
  late GameState game;
  final List<Map<String, Object?>> frames = [];

  Future<void> open({
    BearSkin skin = BearSkin.boy,
    BearStage stage = BearStage.growing,
    double food = 60,
    EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = FakeViewPadding(top: padding.top, bottom: padding.bottom);
    addTearDown(tester.view.reset);
    bear = BearController(
      initialState: BearState(
        stage: stage,
        skin: skin,
        stats: BearCareStats(food: food, hygiene: 80, sleep: 70, play: 90),
      ),
    );
    game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 12, 1)),
      walletFloor: 0,
    )..earn(200);
    game.onDish = (_) async => FoodAnswer.fed;
    await tester.pumpWidget(
      RepaintBoundary(
        key: _frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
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
      ),
    );
    await wait(const Duration(milliseconds: 1500));
  }

  /// Ждать [time] игрового времени, давая картинкам раскодироваться.
  Future<void> wait(Duration time) async {
    for (
      var t = Duration.zero;
      t < time;
      t += const Duration(milliseconds: 100)
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> snap(String file, String caption, {List<double>? arrow}) async {
    final out = _out;
    if (out == null) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    final boundary =
        _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data!.buffer.asUint8List();
    });
    Directory('$out/$name').createSync(recursive: true);
    File('$out/$name/$file.png').writeAsBytesSync(bytes!);
    frames.add({'file': '$name/$file.png', 'caption': caption, 'arrow': arrow});
  }

  void save() {
    final out = _out;
    if (out == null) return;
    File(
      '$out/$name.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(frames));
  }

  Future<void> ring(BearAction action) async {
    tester.widget<CareStatsPanel>(find.byType(CareStatsPanel)).onAction!(
      action,
    );
    await wait(const Duration(milliseconds: 900));
  }

  Future<void> paw(AppSection section) async {
    tester.widget<PawMenu>(find.byType(PawMenu)).onSelected(section);
    await wait(const Duration(milliseconds: 900));
  }

  Future<void> press(String label) async {
    final tappable = find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate(
        (w) =>
            (w is InkWell && w.onTap != null) ||
            (w is GestureDetector && w.onTap != null),
      ),
    );
    if (tappable.evaluate().isEmpty) return;
    final w = tester.widget(tappable.first);
    if (w is InkWell) {
      w.onTap!();
    } else {
      (w as GestureDetector).onTap!();
    }
    await wait(const Duration(milliseconds: 700));
  }

  final toggle = find.byKey(const ValueKey('care.toggle'));
  bool get ringsOpen => find.byIcon(Icons.restaurant).evaluate().isNotEmpty;

  Future<void> tapToggle() async {
    await tester.tap(toggle);
    await wait(const Duration(milliseconds: 600));
  }

  /// Быстрый свайп по комнате; возвращает стрелку для листа.
  Future<List<double>> flick({
    required bool left,
    double y = 0.42,
    Offset? from,
  }) async {
    final w = size.width;
    final start = from ?? Offset(left ? 0.78 * w : 0.22 * w, y * size.height);
    final by = Offset(left ? -0.5 * w : 0.5 * w, 0);
    await tester.flingFrom(start, by, 1400);
    await wait(const Duration(milliseconds: 900));
    return [start.dx, start.dy, start.dx + by.dx, start.dy + by.dy];
  }

  DishCarousel<Dish>? get carousel {
    final f = find.byType(DishCarousel<Dish>);
    return f.evaluate().isEmpty ? null : tester.widget<DishCarousel<Dish>>(f);
  }

  bool pickFront() {
    final c = carousel;
    if (c == null || c.dishes.isEmpty) return false;
    c.onBuy(c.dishes[c.arc.current]);
    return true;
  }

  Future<void> close() async {
    save();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    game.dispose();
    bear.dispose();
  }
}

void main() {
  final skip = _out == null ? 'кадры — только с TT_FRAMES_OUT' : null;
  setUpAll(_fonts);

  testWidgets('п. 9: кольца ухода', skip: skip != null, (tester) async {
    final s = _Shot(tester, 'p9', const Size(390, 844));
    await s.open();
    await s.snap('1', 'Запуск');
    await s.wait(const Duration(milliseconds: 3500));
    await s.snap('2', 'Через 3,5 с, ничего не трогали');
    final collapsedSelf = !s.ringsOpen;
    if (!collapsedSelf) await s.tapToggle();
    await s.snap(
      '3',
      collapsedSelf
          ? 'Свернулись сами (крестик не нажимали)'
          : 'Нажали крестик — свёрнуты',
    );
    await s.ring(BearAction.feed);
    await s.snap('4', 'Перешли на кухню (кольцо «Еда»)');
    await s.wait(const Duration(milliseconds: 3500));
    await s.snap('5', 'Ещё 3,5 с на кухне');
    await s.tapToggle();
    await s.snap('6', 'Нажали на общий круг');
    await s.wait(const Duration(milliseconds: 3500));
    await s.snap('7', 'Ещё 3,5 с, ничего не трогали');
    await s.close();
  });

  testWidgets('п. 9: пузырь сытости при свёрнутом ряде', skip: skip != null, (
    tester,
  ) async {
    final s = _Shot(tester, 'p9_feed', const Size(390, 844));
    await s.open(food: 50);
    await s.ring(BearAction.feed);
    await s.wait(const Duration(milliseconds: 3500));
    if (s.ringsOpen) await s.tapToggle();
    await s.press('Готовые блюда');
    await s.wait(const Duration(seconds: 3));
    await s.snap('1', 'Ряд свёрнут, на столе блюда');
    s.pickFront();
    await s.wait(const Duration(milliseconds: 1000));
    await s.snap('2', 'Нажали на блюдо — пузырь сытости летит');
    await s.wait(const Duration(milliseconds: 800));
    await s.snap('3', 'Пузырь ударил');
    await s.wait(const Duration(seconds: 4));
    await s.snap('4', 'Через 4 с');
    await s.close();
  });

  testWidgets('п. 9: кольца при запуске на всех экранах', skip: skip != null, (
    tester,
  ) async {
    for (final MapEntry(key: name, value: (size, padding))
        in _screens.entries) {
      final s = _Shot(tester, 'p9_screens_$name', size);
      await s.open(padding: padding);
      await s.wait(const Duration(seconds: 4));
      await s.snap('1', '$name: через 4 с после запуска');
      await s.close();
    }
  });

  testWidgets('п. 8: дуга блюд', skip: skip != null, (tester) async {
    final s = _Shot(tester, 'p8', const Size(390, 844));
    await s.open(food: 90);
    await s.ring(BearAction.feed);
    await s.press('Готовые блюда');
    await s.wait(const Duration(seconds: 3));
    await s.snap('1', '«Готовые блюда»: дуга, «Еда» 90 %');
    s.pickFront();
    await s.wait(const Duration(milliseconds: 700));
    await s.snap('2', 'Нажали на блюдо перед мишкой — мишка ест');
    await s.wait(const Duration(seconds: 13));
    await s.snap('3', 'Мишка доел');
    final picked = s.pickFront();
    await s.wait(const Duration(milliseconds: 700));
    await s.snap(
      '4',
      picked ? 'Сразу нажали на следующее блюдо' : 'Выбрать нечего',
    );
    await s.wait(const Duration(seconds: 13));
    final close = find.byKey(const ValueKey('dish-close'));
    if (close.evaluate().isNotEmpty) {
      await tester.tap(close);
      await s.wait(const Duration(milliseconds: 800));
      await s.snap('5', 'Нажали крестик под табло');
    } else {
      await s.snap('5', 'Крестика нет — стол уже пуст');
    }
    await s.close();
  });

  testWidgets('п. 8: «Я сыт!»', skip: skip != null, (tester) async {
    FoodRules.apply({
      'food_rules': {'refuse_at': 95},
    });
    addTearDown(FoodRules.reset);
    final s = _Shot(tester, 'p8_full', const Size(390, 844));
    await s.open(food: 97);
    await s.ring(BearAction.feed);
    await s.press('Готовые блюда');
    await s.wait(const Duration(seconds: 3));
    s.pickFront();
    await s.wait(const Duration(seconds: 2));
    await s.snap('1', 'Сытый (97 %, порог 95): «Я сыт!»');
    await s.close();
  });

  testWidgets('п. 10: свайп по комнатам', skip: skip != null, (tester) async {
    final s = _Shot(tester, 'p10', const Size(390, 844));
    await s.open();
    var arrow = await s.flick(left: false);
    await s.snap('0', 'Игровая, свайп вправо (край)', arrow: arrow);
    for (final (i, room) in const [
      (1, 'кухня'),
      (2, 'ванная'),
      (3, 'спальня'),
    ]) {
      arrow = await s.flick(left: true);
      await s.snap('$i', 'Свайп влево (следующая — $room)', arrow: arrow);
    }
    arrow = await s.flick(left: true);
    await s.snap('4', 'Свайп влево со спальни (край)', arrow: arrow);
    await s.close();
  });

  testWidgets('п. 10: где свайп не листает', skip: skip != null, (
    tester,
  ) async {
    final s = _Shot(tester, 'p10_blocked', const Size(390, 844));
    await s.open();
    // лента эмоций
    final strip = tester.getCenter(find.byType(EmotionTestStrip));
    var arrow = await s.flick(left: true, from: strip);
    await s.snap('1', 'По ленте эмоций — листается лента', arrow: arrow);
    // обустройство
    await s.paw(AppSection.room);
    arrow = await s.flick(left: true);
    await s.snap('2', 'Обустройство — не листает', arrow: arrow);
    tester.widget<FurnishBar>(find.byType(FurnishBar)).onDone();
    await s.wait(const Duration(milliseconds: 800));
    // магазин
    await s.paw(AppSection.shop);
    arrow = await s.flick(left: true, y: 0.22);
    await s.snap('3', 'Магазин открыт — не листает', arrow: arrow);
    Navigator.of(tester.element(find.byType(EmotionTestStrip))).pop();
    await s.wait(const Duration(seconds: 1));
    // «Поиграть»
    await s.press('Поиграть');
    arrow = await s.flick(left: true);
    await s.snap('4', 'Идёт «Поиграть» — не листает', arrow: arrow);
    await s.wait(const Duration(seconds: 12));
    // кухня: дуга блюд
    await s.ring(BearAction.feed);
    await s.press('Готовые блюда');
    await s.wait(const Duration(seconds: 3));
    final band = find.byKey(const ValueKey('dish-carousel-band'));
    arrow = await s.flick(left: true, from: tester.getCenter(band));
    await s.snap('5', 'По дуге блюд — крутится дуга', arrow: arrow);
    s.pickFront();
    await s.wait(const Duration(milliseconds: 600));
    arrow = await s.flick(left: true, y: 0.3);
    await s.snap('6', 'Мишка ест — не листает', arrow: arrow);
    await s.wait(const Duration(seconds: 13));
    // ванная: купание
    await s.ring(BearAction.wash);
    await s.press('Искупаться');
    arrow = await s.flick(left: true);
    await s.snap('7', 'Купание — не листает', arrow: arrow);
    await s.wait(const Duration(seconds: 15));
    // спальня: засыпание и сон
    await s.ring(BearAction.sleep);
    await s.press('Уложить спать');
    await s.wait(const Duration(milliseconds: 600));
    arrow = await s.flick(left: false);
    await s.snap('8', 'Засыпает (отсчёт до сна) — не листает', arrow: arrow);
    await s.wait(const Duration(seconds: 4));
    arrow = await s.flick(left: false);
    await s.snap('9', 'Спит — листает, как кольца (ванная)', arrow: arrow);
    await s.close();
  });

  testWidgets('п. 10: стадии и экраны', skip: skip != null, (tester) async {
    for (final (name, skin, stage, screen) in const [
      ('newborn_boy', BearSkin.boy, BearStage.newborn, '390x844'),
      ('newborn_girl', BearSkin.girl, BearStage.newborn, '390x844'),
      ('baby_girl', BearSkin.girl, BearStage.crawling, '390x844'),
      ('adult_girl', BearSkin.girl, BearStage.adult, '390x844'),
      ('small', BearSkin.boy, BearStage.growing, '375x667'),
      ('large', BearSkin.boy, BearStage.growing, '430x932'),
      ('tablet', BearSkin.boy, BearStage.growing, '820x1180'),
    ]) {
      final (size, padding) = _screens[screen]!;
      final s = _Shot(tester, 'p10_$name', size);
      await s.open(skin: skin, stage: stage, padding: padding);
      await s.snap('0', 'Игровая');
      for (final i in [1, 2, 3]) {
        final arrow = await s.flick(left: true);
        await s.snap('$i', 'Свайп влево', arrow: arrow);
      }
      await s.close();
    }
  });
}
