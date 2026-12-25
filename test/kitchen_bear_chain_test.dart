// Грузит настоящий риг мишки (rive_native) — метка «rive», см. dart_test.yaml.
@Tags(['rive'])
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/audio/sounds.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/kitchen_bear.dart';
import 'package:teddy_tales/widgets/kitchen_scene.dart';

/// Цепочка еды на кухне: «Жуёт» → реакция. Аудит 29.11: шаги шли по
/// настенным таймерам (4,2 с), а «Жуёт» (4,1 с) — по кадрам: любая
/// задержка срезала конец жевания. Теперь следующий шаг — когда мишка
/// доиграл ([RiveBearTrial.onDone]).
///
/// Второй способ поесть (ТЗ аниматора 5.6, `act_eat_s45_b`): наугад
/// поровну — сразу «Жуёт» или «Смакует» → «Жуёт». Выбор даёт
/// [KitchenBear.random]; прежние проверки идут первым способом.
///
/// Нативный Rive в тестах не поднимается: файл мишка не загружается и сам
/// мишка ничего не доигрывает — «доиграл» здесь говорит тест.
void main() {
  late BearFaceCue cue;
  late List<BearFace?> shown;

  setUp(() {
    cue = BearFaceCue();
    shown = [];
    cue.addListener(() => shown.add(cue.face));
  });
  tearDown(() => cue.dispose());

  Widget kitchen({
    KitchenMeal? meal,
    int pet = 0,
    math.Random? random,
    VoidCallback? onAte,
    VoidCallback? onDone,
  }) => MaterialApp(
    home: SizedBox(
      width: 400,
      height: 700,
      child: KitchenBear(
        cue: cue,
        mood: BearMood.normal,
        trait: BearTrait.active,
        meal: meal,
        pet: pet,
        onAte: onAte,
        onDone: onDone,
        // по умолчанию — первый способ: сразу «Жуёт»
        random: random ?? _Ways(const [false]),
      ),
    ),
  );

  /// Мишка на кухне доиграл то, что играл.
  void bearDone(WidgetTester tester) =>
      tester.widget<RiveBearTrial>(find.byType(RiveBearTrial)).onDone!();

  /// Насколько сейчас приподнята выше лежащая лапа, px (похлопывание).
  double pawLift(WidgetTester tester) {
    var lift = 0.0;
    for (final side in const ['left', 'right']) {
      final paw = find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName.endsWith('seat_paw_$side.webp'),
      );
      final move = tester.widget<Transform>(
        find.ancestor(of: paw, matching: find.byType(Transform)).first,
      );
      lift = math.max(lift, -move.transform.getTranslation().y);
    }
    return lift;
  }

  testWidgets('«Жуёт» не срезается: шаг — когда мишка доиграл, не по часам', (
    tester,
  ) async {
    await tester.pumpWidget(kitchen());
    await tester.pumpWidget(
      kitchen(meal: const KitchenMeal(id: 1, mood: KitchenMood.love)),
    );
    expect(cue.face, BearFace.chew);

    // прежние таймеры (4,2 с и 8 с) давно бы сработали — мишка ещё жуёт
    await tester.pump(const Duration(seconds: 9));
    expect(shown, [BearFace.chew]);

    bearDone(tester);
    expect(cue.face, BearFace.tenderness);

    // пока еда идёт, касание мимо мишка её не перебивает
    await tester.pumpWidget(
      kitchen(meal: const KitchenMeal(id: 1, mood: KitchenMood.love), pet: 1),
    );
    expect(cue.face, BearFace.tenderness);

    // доиграл «Любовь» — еда кончилась, касание снова работает
    bearDone(tester);
    await tester.pumpWidget(
      kitchen(meal: const KitchenMeal(id: 1, mood: KitchenMood.love), pet: 2),
    );
    expect(shown, [BearFace.chew, BearFace.tenderness, BearFace.touch]);
  });

  // Пробуждение за столом (12.12, «Разбудить и позвать завтракать»):
  // «доиграл» не еды уходит наружу — по нему `BearLife` ведёт пробуждение;
  // цепочку еды кухня держит у себя.
  testWidgets('«доиграл» не еды — наружу, еды — нет', (tester) async {
    var done = 0;
    await tester.pumpWidget(kitchen(onDone: () => done++));
    bearDone(tester);
    expect(done, 1);
    await tester.pumpWidget(
      kitchen(
        meal: const KitchenMeal(id: 1, mood: KitchenMood.love),
        onDone: () => done++,
      ),
    );
    expect(cue.face, BearFace.chew);
    // дожевал — реакция кухни, наружу ничего
    bearDone(tester);
    expect(cue.face, BearFace.tenderness);
    expect(done, 1);
    // доиграл реакцию — еда кончилась; дальше снова наружу
    bearDone(tester);
    expect(done, 1);
    bearDone(tester);
    expect(done, 2);
  });

  // Тест 06.12, U-55: следующее блюдо въезжает на стол, когда мишка доел, —
  // «доел» приходит, когда дожевал («Жуёт» — 4,1 с от своего начала).
  testWidgets('«доел» — когда дожевал, один раз на блюдо', (tester) async {
    var ate = 0;
    void onAte() => ate++;
    await tester.pumpWidget(kitchen(onAte: onAte));
    await tester.pumpWidget(
      kitchen(
        meal: const KitchenMeal(id: 1, mood: KitchenMood.happy),
        onAte: onAte,
      ),
    );
    expect(cue.face, BearFace.chew);
    await tester.pump(const Duration(milliseconds: 4000));
    expect(ate, 0, reason: 'ещё жуёт');
    await tester.pump(const Duration(milliseconds: 150));
    expect(ate, 1);
    // реакция после еды и срок еды «доел» не повторяют
    bearDone(tester);
    await tester.pump(const Duration(seconds: 21));
    expect(ate, 1);
  });

  testWidgets('«доел» вторым способом — после «Смакует» и «Жуёт»', (
    tester,
  ) async {
    var ate = 0;
    final ways = _Ways(const [true]);
    await tester.pumpWidget(kitchen(random: ways, onAte: () => ate++));
    await tester.pumpWidget(
      kitchen(
        meal: const KitchenMeal(id: 1, mood: KitchenMood.happy),
        random: ways,
        onAte: () => ate++,
      ),
    );
    expect(cue.face, BearFace.lick);
    await tester.pump(const Duration(seconds: 5));
    expect(ate, 0, reason: 'ещё облизывается — не начал жевать');
    bearDone(tester);
    expect(cue.face, BearFace.chew);
    await tester.pump(const Duration(milliseconds: 4150));
    expect(ate, 1);
  });

  testWidgets('мишка не доиграл «Смакует» — «доел» всё равно приходит', (
    tester,
  ) async {
    var ate = 0;
    final ways = _Ways(const [true]);
    await tester.pumpWidget(kitchen(random: ways, onAte: () => ate++));
    await tester.pumpWidget(
      kitchen(
        meal: const KitchenMeal(id: 1, mood: KitchenMood.happy),
        random: ways,
        onAte: () => ate++,
      ),
    );
    await tester.pump(const Duration(seconds: 19));
    expect(ate, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(ate, 1);
  });

  testWidgets('приготовил сам: «Жуёт» → «Удивление» → угощение', (
    tester,
  ) async {
    await tester.pumpWidget(kitchen());
    await tester.pumpWidget(
      kitchen(meal: const KitchenMeal(id: 1, mood: KitchenMood.surprise)),
    );
    await tester.pump(const Duration(seconds: 7));
    expect(shown, [BearFace.chew]);
    bearDone(tester);
    // «Удивление» (2,2 с по кадрам) тоже не срезается таймером
    await tester.pump(const Duration(seconds: 5));
    expect(shown, [BearFace.chew, BearFace.surprised]);
    bearDone(tester);
    expect(shown, [BearFace.chew, BearFace.surprised, BearFace.treat]);
    bearDone(tester);
    // цепочка кончилась: лишнее «доиграл» ничего не показывает
    bearDone(tester);
    expect(shown, [BearFace.chew, BearFace.surprised, BearFace.treat]);
  });

  testWidgets('мишка так и не доиграл — еда всё равно кончается', (
    tester,
  ) async {
    await tester.pumpWidget(kitchen());
    await tester.pumpWidget(
      kitchen(meal: const KitchenMeal(id: 1, mood: KitchenMood.happy)),
    );
    await tester.pump(const Duration(seconds: 21));
    // цепочку срок не двигает…
    expect(shown, [BearFace.chew]);
    // …но касания снова работают
    await tester.pumpWidget(
      kitchen(meal: const KitchenMeal(id: 1, mood: KitchenMood.happy), pet: 1),
    );
    expect(shown, [BearFace.chew, BearFace.touch]);
  });

  testWidgets('второй способ: «Смакует» → «Жуёт» → «Любовь»; звук жевания и '
      'лапы — с «Жуёт»', (tester) async {
    final played = <Sfx>[];
    Sounds.debugOnPlay = played.add;
    addTearDown(() => Sounds.debugOnPlay = null);
    final ways = _Ways(const [true]);
    await tester.pumpWidget(kitchen(random: ways));
    await tester.pumpWidget(
      kitchen(
        meal: const KitchenMeal(id: 1, mood: KitchenMood.love),
        random: ways,
      ),
    );
    expect(shown, [BearFace.lick]);
    // облизывается молча, лапы лежат (первый хлопок жевания — на 0,15–0,6 с)
    expect(played, isEmpty);
    await tester.pump(const Duration(milliseconds: 380));
    expect(pawLift(tester), 0);
    await tester.pump(const Duration(seconds: 5));
    expect(shown, [BearFace.lick]);
    expect(played, isEmpty);

    bearDone(tester);
    expect(shown, [BearFace.lick, BearFace.chew]);
    expect(played, [Sfx.chew]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 380));
    expect(pawLift(tester), greaterThan(1));

    bearDone(tester);
    expect(shown, [BearFace.lick, BearFace.chew, BearFace.tenderness]);
    bearDone(tester);
    // цепочка кончилась: касание снова работает
    await tester.pumpWidget(
      kitchen(
        meal: const KitchenMeal(id: 1, mood: KitchenMood.love),
        pet: 1,
        random: ways,
      ),
    );
    expect(shown, [
      BearFace.lick,
      BearFace.chew,
      BearFace.tenderness,
      BearFace.touch,
    ]);
    expect(played, [Sfx.chew]);
  });

  testWidgets('второй способ, приготовил сам: «Смакует» → «Жуёт» → '
      '«Удивление» → угощение', (tester) async {
    final ways = _Ways(const [true]);
    await tester.pumpWidget(kitchen(random: ways));
    await tester.pumpWidget(
      kitchen(
        meal: const KitchenMeal(id: 1, mood: KitchenMood.surprise),
        random: ways,
      ),
    );
    for (var i = 0; i < 4; i++) {
      bearDone(tester);
    }
    expect(shown, [
      BearFace.lick,
      BearFace.chew,
      BearFace.surprised,
      BearFace.treat,
    ]);
  });

  testWidgets('способ выбирается заново на каждое блюдо', (tester) async {
    final played = <Sfx>[];
    Sounds.debugOnPlay = played.add;
    addTearDown(() => Sounds.debugOnPlay = null);
    final ways = _Ways(const [true, false, false, true]);
    await tester.pumpWidget(kitchen(random: ways));
    Future<void> serve(int id) => tester.pumpWidget(
      kitchen(
        meal: KitchenMeal(id: id, mood: KitchenMood.happy),
        random: ways,
      ),
    );

    await serve(1);
    expect(shown.last, BearFace.lick);
    // следующее блюдо выбрали, пока мишка ещё смаковал первое
    await serve(2);
    expect(shown.last, BearFace.chew);
    expect(played, [Sfx.chew]);
    bearDone(tester);
    expect(shown.last, BearFace.treat);
    bearDone(tester);

    await serve(3);
    expect(shown.last, BearFace.chew);
    await serve(4);
    expect(shown.last, BearFace.lick);
    bearDone(tester);
    expect(shown.last, BearFace.chew);
    bearDone(tester);
    expect(shown.last, BearFace.treat);
    expect(shown, [
      BearFace.lick,
      BearFace.chew,
      BearFace.treat,
      BearFace.chew,
      BearFace.lick,
      BearFace.chew,
      BearFace.treat,
    ]);
    expect(played, [Sfx.chew, Sfx.chew, Sfx.chew]);
  });

  testWidgets('обычный случайный выбор — оба способа, примерно поровну', (
    tester,
  ) async {
    final random = math.Random(20261205);
    await tester.pumpWidget(kitchen(random: random));
    var savor = 0;
    const meals = 200;
    for (var id = 1; id <= meals; id++) {
      await tester.pumpWidget(
        kitchen(
          meal: KitchenMeal(id: id, mood: KitchenMood.happy),
          random: random,
        ),
      );
      final first = shown.last;
      expect(first, anyOf(BearFace.lick, BearFace.chew));
      if (first == BearFace.lick) savor++;
    }
    expect(savor, inInclusiveRange(70, 130));
  });
}

/// Способы поесть по списку: `true` — второй («Смакует» → «Жуёт»), по кругу.
class _Ways implements math.Random {
  _Ways(this.ways);

  final List<bool> ways;
  int _i = 0;

  @override
  bool nextBool() => ways[_i++ % ways.length];

  @override
  int nextInt(int max) => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}
