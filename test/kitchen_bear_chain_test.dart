import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/kitchen_bear.dart';
import 'package:teddy_tales/widgets/kitchen_scene.dart';

/// Цепочка еды на кухне: «Жуёт» → реакция. Аудит 29.11: шаги шли по
/// настенным таймерам (4,2 с), а «Жуёт» (4,1 с) — по кадрам: любая
/// задержка срезала конец жевания. Теперь следующий шаг — когда мишка
/// доиграл ([RiveBearTrial.onDone]).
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

  Widget kitchen({KitchenMeal? meal, int pet = 0}) => MaterialApp(
    home: SizedBox(
      width: 400,
      height: 700,
      child: KitchenBear(
        cue: cue,
        mood: BearMood.normal,
        trait: BearTrait.active,
        meal: meal,
        pet: pet,
      ),
    ),
  );

  /// Мишка на кухне доиграл то, что играл.
  void bearDone(WidgetTester tester) =>
      tester.widget<RiveBearTrial>(find.byType(RiveBearTrial)).onDone!();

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
}
