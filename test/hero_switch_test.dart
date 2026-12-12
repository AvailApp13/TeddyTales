import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';

/// Второй герой (заказчик 14.10): файл рига по полу и проверочная плитка
/// «Мальчик / Девочка» в ленте эмоций. Лицо — только новое, мимика v2
/// (заказчик 01.12: «Да, только новое»).
void main() {
  test('файл и артборд рига — по герою', () {
    expect(bearAsset(BearSkin.boy), kBoyFaceV2Asset);
    expect(bearAsset(BearSkin.girl), kGirlFaceV2Asset);
    expect(bearArtboard(BearSkin.boy), 'Bear_Boy');
    expect(bearArtboard(BearSkin.girl), 'Bear_Girl');
  });

  test('грузится новое лицо, прежние риги из сборки убраны', () {
    // мимика v2 по видео Ирины у обоих мишков (утверждено 01.12)
    expect(kBoyFaceV2Asset, 'assets/rive/bear_boy_v3.riv');
    expect(kGirlFaceV2Asset, 'assets/rive/bear_girl_v2.riv');
    for (final skin in BearSkin.values) {
      expect(File(bearAsset(skin)).existsSync(), isTrue, reason: '$skin');
    }
    // прежнее лицо (до 01.12) — ни в коде, ни в assets
    for (final old in ['bear_boy_v2.riv', 'bear_girl.riv']) {
      expect(File('assets/rive/$old').existsSync(), isFalse, reason: old);
    }
  });

  test('проверочный герой подменяет настоящего, пока выбран', () {
    final cue = BearFaceCue();
    addTearDown(cue.dispose);
    expect(cue.heroOr(BearSkin.boy), BearSkin.boy);
    cue.hero.value = BearSkin.girl;
    expect(cue.heroOr(BearSkin.boy), BearSkin.girl);
    cue.hero.value = null;
    expect(cue.heroOr(BearSkin.girl), BearSkin.girl);
  });

  testWidgets('плитка героя первая в ленте и переключает героя', (
    tester,
  ) async {
    final cue = BearFaceCue();
    addTearDown(cue.dispose);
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
    expect(find.text('Мальчик'), findsOneWidget);
    expect(find.text('Улыбка'), findsOneWidget);
    // плитки «Мимика v2 / Прежняя» больше нет (01.12), номера прежние:
    // сразу за героем — 1 «Улыбка», 2 «Смех»
    expect(find.byKey(const ValueKey('emotion-test-face-v2')), findsNothing);
    expect(find.text('Прежняя'), findsNothing);
    for (final (key, number) in [('love', '1'), ('laugh', '2')]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('emotion-test-$key')),
          matching: find.text(number),
        ),
        findsOneWidget,
      );
    }
    final hero = tester.getRect(
      find.byKey(const ValueKey('emotion-test-hero')),
    );
    final first = tester.getRect(
      find.byKey(const ValueKey('emotion-test-love')),
    );
    // между героем и «1 Улыбка» — плитка стадии (малыш, 01.12), без номера
    final stage = tester.getRect(
      find.byKey(const ValueKey('emotion-test-stage')),
    );
    expect(stage.left - hero.right, closeTo(EmotionTestStrip.gap, 0.01));
    expect(first.left - stage.right, closeTo(EmotionTestStrip.gap, 0.01));

    await tester.tap(find.byKey(const ValueKey('emotion-test-hero')));
    await tester.pump();
    expect(cue.hero.value, BearSkin.girl);
    expect(find.text('Девочка'), findsOneWidget);
    // эмоции не трогаются
    expect(cue.face, isNull);

    await tester.tap(find.byKey(const ValueKey('emotion-test-hero')));
    await tester.pump();
    expect(cue.hero.value, BearSkin.boy);
  });
}
