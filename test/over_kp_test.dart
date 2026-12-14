import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/growth_scene.dart';

/// Сверх КП 22 000 $ (заказчик 11.12, `docs/over-kp.md`): 18 плиток ленты
/// эмоций — №13 «Вздрогнул», №34–45, №46–50 — скрыты одним переключателем
/// [kOverKpShown]; код остаётся. №1 «Улыбка» и №9 «Обида» — не сверх КП.
void main() {
  /// Номер плитки — `index + 1` (по номерам пишут правки).
  int number(BearFace face) => face.index + 1;

  test(
    'сверх КП — 16 плиток: №13, №34–45 без «Восторга» и «Злости», №46–50',
    () {
      // «Восторг» (№35) с 13.12 — плитка 6 вместо «Смакует», «Злость» (№42) —
      // плитка 33 в конце ленты (заказчик 13.12)
      expect(BearFace.overKp, hasLength(16));
      expect(BearFace.overKp.map(number).toList()..sort(), [
        13,
        for (var n = 34; n <= 50; n++)
          if (n != 35 && n != 42) n,
      ]);
      expect(BearFace.delight.isOverKp, isFalse);
      expect(BearFace.anger.isOverKp, isFalse);
      expect(BearFace.startle.isOverKp, isTrue);
      // 1 «Улыбка» и 9 «Обида» остаются (уже у Ирины)
      expect(BearFace.love.isOverKp, isFalse);
      expect(number(BearFace.love), 1);
      expect(BearFace.upset.isOverKp, isFalse);
      expect(number(BearFace.upset), 9);
      // эмоции КП 4.8: радость, огорчение, удивление, любовь
      for (final face in [
        BearFace.laugh,
        BearFace.sad,
        BearFace.surprised,
        BearFace.tenderness,
      ]) {
        expect(face.isOverKp, isFalse, reason: face.name);
      }
    },
  );

  test('переключатель выключен — сверх КП скрыто', () {
    expect(kOverKpShown, isFalse);
  });

  test('замены по КП: радость — «Смех», нежность — «Любовь», огорчение — '
      '«Грусть», остальное не играет', () {
    final expected = <BearFace, BearFace?>{
      BearFace.joy: BearFace.laugh,
      BearFace.tender: BearFace.tenderness,
      BearFace.sorry: BearFace.sad,
      BearFace.startle: null,
      BearFace.kiss: null,
      BearFace.cry: null,
      BearFace.wink: null,
      BearFace.fear: null,
      BearFace.doubt: null,
      BearFace.shy: null,
      BearFace.confused: null,
      BearFace.pawUpLeft: null,
      BearFace.pawUpRight: null,
      BearFace.pawUpBoth: null,
      BearFace.pawSweep: null,
      BearFace.pawCheer: null,
    };
    expect(expected.keys.toSet(), BearFace.overKp);
    for (final MapEntry(key: face, value: kp) in expected.entries) {
      expect(face.kpStandIn(overKpShown: false), kp, reason: face.name);
      // показано — играет само
      expect(face.kpStandIn(overKpShown: true), face, reason: face.name);
    }
    // замены — сами не сверх КП
    for (final kp in expected.values.whereType<BearFace>()) {
      expect(kp.isOverKp, isFalse, reason: kp.name);
    }
    // всё прочее играет само при любом переключателе
    for (final face in BearFace.values.where((f) => !f.isOverKp)) {
      expect(face.kpStandIn(overKpShown: false), face, reason: face.name);
    }
  });

  test(
    'плитки ленты: без сверх КП, номера подряд 1–33 (заказчик 11.12, 13.12)',
    () {
      final shown = BearFace.stripFaces(overKpShown: false);
      // 16 сверх КП, «Смакует» (на его месте — «Восторг», заказчик 13.12) и
      // «Сосёт» — только сцена бутылочки (п. 21, 14.12)
      expect(shown, hasLength(BearFace.values.length - 18));
      expect(shown, isNot(contains(BearFace.suck)));
      expect(shown.where((f) => f.isOverKp), isEmpty);
      expect(shown, isNot(contains(BearFace.lick)));
      // по месту в [BearFace] — прежние 1–12 (6 — «Восторг», №35), 14–33 и
      // «Злость» (№42) в конце…
      expect(shown.map(number), [
        for (var n = 1; n <= 12; n++) n == 6 ? 35 : n,
        for (var n = 14; n <= 33; n++) n,
        42,
      ]);
      expect(emotionStripNumber(shown, BearFace.delight), 6);
      // …а в ленте — подряд: 1–12 те же, «Покой: радость» 13, «Угощение» 32,
      // «Злость» 33
      expect(
        [for (final f in shown) emotionStripNumber(shown, f)],
        [for (var n = 1; n <= 33; n++) n],
      );
      expect(emotionStripNumber(shown, BearFace.love), 1);
      expect(emotionStripNumber(shown, BearFace.upset), 9);
      expect(emotionStripNumber(shown, BearFace.tickle), 12);
      expect(emotionStripNumber(shown, BearFace.moodHappy), 13);
      expect(emotionStripNumber(shown, BearFace.bonusStretch), 19);
      expect(emotionStripNumber(shown, BearFace.traitActive), 25);
      expect(emotionStripNumber(shown, BearFace.treat), 32);
      expect(emotionStripNumber(shown, BearFace.anger), 33);
      expect(BearFace.stripFaces(overKpShown: true), [
        for (final f in BearFace.values)
          if (!BearFace.sceneOnly.contains(f)) f,
      ]);
      expect(BearFace.stripFaces(), shown);
    },
  );

  test('группы ленты: пустых нет, «Эмоции 1–12» не обещают 13-ю', () {
    String labels(bool overKp) => emotionStripGroups(
      BearFace.stripFaces(overKpShown: overKp),
    ).map((g) => g.$2).join(' | ');
    expect(
      labels(false),
      'Эмоции 1–12 | Покой с настроением 13–18 | Разнообразие покоя 19–24 | '
      'Характер 25–30 | Реакции характера 31–32 | Злость 33',
    );
    expect(
      labels(true),
      'Эмоции 1–13 | Покой с настроением 14–19 | Разнообразие покоя 20–25 | '
      'Характер 26–31 | Реакции характера 32–33 | '
      'Мимика v2: новые эмоции 34–45 | Лапки 46–50',
    );
    // группа начинается с первого номера ленты
    expect(
      emotionStripGroups(
        BearFace.stripFaces(overKpShown: false),
      ).map((g) => g.$1),
      [1, 13, 19, 25, 31, 33],
    );
  });

  Future<ScrollPosition> strip(WidgetTester tester, BearFaceCue cue) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: EmotionTestStrip(cue: cue),
          ),
        ),
      ),
    );
    return tester.state<ScrollableState>(find.byType(Scrollable)).position;
  }

  testWidgets('лента у игрока: 18 плиток нет, номера подряд, подписи групп '
      'по ним', (tester) async {
    final cue = BearFaceCue();
    addTearDown(cue.dispose);
    final position = await strip(tester, cue);
    expect(find.text('Эмоции 1–12'), findsOneWidget);
    expect(find.text('Эмоции 1–13'), findsNothing);

    // все плитки по очереди: сверх КП нет ни одной
    const step = EmotionTestStrip.tileWidth + EmotionTestStrip.gap;
    final seen = <String>{};
    for (var x = 0.0; x <= position.maxScrollExtent + step; x += step * 3) {
      position.jumpTo(x.clamp(0, position.maxScrollExtent));
      await tester.pump();
      for (final face in BearFace.values) {
        if (find
            .byKey(ValueKey('emotion-test-${face.name}'))
            .evaluate()
            .isNotEmpty) {
          seen.add(face.name);
        }
      }
    }
    // «Смакует» — не плитка: на его месте «Восторг» (заказчик 13.12);
    // «Сосёт» — только сцена бутылочки (п. 21, 14.12)
    expect(seen, {
      for (final face in BearFace.values)
        if (!face.isOverKp &&
            face != BearFace.lick &&
            !BearFace.sceneOnly.contains(face))
          face.name,
    });

    // за «12 Щекотка» сразу «13 Покой: радость» («Вздрогнул» скрыт, номера
    // подряд)
    const lead = 2; // плитки без номера: герой и стадия
    position.jumpTo((10 + lead) * step);
    await tester.pump();
    final tickle = find.byKey(const ValueKey('emotion-test-tickle'));
    final happy = find.byKey(const ValueKey('emotion-test-moodHappy'));
    expect(
      find.descendant(of: tickle, matching: find.text('12')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: happy, matching: find.text('13')),
      findsOneWidget,
    );
    expect(
      tester.getRect(happy).left - tester.getRect(tickle).right,
      closeTo(EmotionTestStrip.gap, 0.01),
    );

    // подпись группы — по плитке слева: с «13» слева — «Покой с настроением»
    position.jumpTo((12 + lead) * step);
    await tester.pump();
    expect(find.text('Покой с настроением 13–18'), findsOneWidget);
    // в конце — «Злость» (плитка 33, заказчик 13.12), а не «Лапки»
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Злость 33'), findsOneWidget);
    expect(find.text('Лапки 46–50'), findsNothing);
    expect(find.textContaining('Мимика v2'), findsNothing);
  });

  test('сцены берут замены: радость роста и урока — «Смех», купание — без '
      '«Восторга», «Радости» и лапок', () {
    expect(GrowthDirector.joyLength, GrowthDirector.laughLength);
    expect(BathScene.faces.where((f) => f.isOverKp), isEmpty);
    expect(BathScene.finalFace.isOverKp, isFalse);
    expect(BathScene.faces, [BearFace.laugh, BearFace.tenderness]);
    expect(BathScene.finalFace, BearFace.laugh);
  });
}
