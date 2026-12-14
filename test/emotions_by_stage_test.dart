import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';

/// Плитки ленты эмоций по стадиям (заказчик 13.12, таблица
/// `docs/emotions-by-stage.md`, «Убрать меньше», «Подряд на каждой
/// стадии»): у сидящего малыша стадий 1–2 нет «Покой: грязнуля», «Ушко о
/// плечо», «Переступил», шести характеров и «Злости» (плитка 33, 13.12);
/// номера — подряд на каждой стадии.
void main() {
  test('малыш — 23 плитки без 10, номера подряд', () {
    final baby = BearFace.stripFaces(overKpShown: false, baby: true);
    expect(BearFace.notForBaby, hasLength(10));
    expect(baby, isNot(contains(BearFace.anger)));
    expect(baby, hasLength(23));
    expect(baby.where(BearFace.notForBaby.contains), isEmpty);
    expect([for (final f in baby) emotionStripNumber(baby, f)], [
      for (var n = 1; n <= 23; n++) n,
    ]);
    // 1–16 те же; дальше — на месте убранных подряд
    expect(emotionStripNumber(baby, BearFace.moodSleepy), 16);
    expect(emotionStripNumber(baby, BearFace.moodNormal), 17);
    expect(emotionStripNumber(baby, BearFace.bonusStretch), 18);
    expect(emotionStripNumber(baby, BearFace.bonusListen), 19);
    expect(emotionStripNumber(baby, BearFace.bonusShake), 20);
    expect(emotionStripNumber(baby, BearFace.bonusSigh), 21);
    expect(emotionStripNumber(baby, BearFace.touch), 22);
    expect(emotionStripNumber(baby, BearFace.treat), 23);
    // «Жуёт» и движения новорождённого остаются (решение 13.12)
    for (final face in [
      BearFace.chew,
      BearFace.bonusListen,
      BearFace.bonusShake,
      BearFace.bonusSigh,
    ]) {
      expect(baby, contains(face), reason: face.name);
    }
    // стадии 3–5 — все 33: 32 и «Злость» (заказчик 13.12)
    expect(BearFace.stripFaces(overKpShown: false), hasLength(33));
  });

  test('группы у малыша: без «Характера», номера подряд', () {
    expect(
      emotionStripGroups(
        BearFace.stripFaces(overKpShown: false, baby: true),
      ).map((g) => g.$2).join(' | '),
      'Эмоции 1–12 | Покой с настроением 13–17 | Разнообразие покоя 18–21 | '
      'Реакции характера 22–23',
    );
  });

  testWidgets('лента: новорождённый без «Переступил», «Первые шаги» — с ним', (
    tester,
  ) async {
    // все плитки в один экран — лента строит каждую
    tester.view.physicalSize = const Size(4400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cue = BearFaceCue();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: EmotionTestStrip(
              cue: cue,
              serverStage: BearStage.newborn,
            ),
          ),
        ),
      ),
    );
    for (final gone in ['Переступил', 'Ушко о плечо', 'Активный']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.text('Прислушался'), findsOneWidget);
    expect(find.text('Жуёт'), findsOneWidget);
    expect(find.text('23'), findsOneWidget);
    expect(find.text('24'), findsNothing);

    expect(find.text('Злость'), findsNothing);

    // плитка стадии: «Первые шаги» — снова все, 33-я — «Злость»
    cue.stage.value = BearStage.firstSteps;
    await tester.pump();
    expect(find.text('Переступил'), findsOneWidget);
    expect(find.text('Активный'), findsOneWidget);
    expect(find.text('Злость'), findsOneWidget);
    expect(find.text('33'), findsOneWidget);
  });
}
