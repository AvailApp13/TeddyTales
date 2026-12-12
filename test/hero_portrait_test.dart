// Строит настоящего Rive-мишка (rive_native) — метка «rive», см. dart_test.yaml.
@Tags(['rive'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/hero_portrait.dart';

/// Портрет в профиле (тест 06.12, U-18): тот же Rive-мишка, что в комнате,
/// свой герой, без своих движений и касаний.
void main() {
  testWidgets('портрет — игровой мишка своего героя, в круге', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: HeroPortrait(skin: BearSkin.girl, trait: BearTrait.calm),
          ),
        ),
      ),
    );
    await tester.pump();

    final bear = tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));
    expect(bear.skin, BearSkin.girl);
    expect(bear.trait, BearTrait.calm);
    // плитка «Мальчик / Девочка» портрет не меняет
    expect(bear.keepSkin, isTrue);
    // ни разбивок покоя, ни эмоций «сам по себе» — голова не уходит из круга
    expect(bear.holdStill, isTrue);

    expect(
      find.ancestor(
        of: find.byType(RiveBearTrial),
        matching: find.byType(ClipOval),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byType(RiveBearTrial),
        matching: find.byWidgetPredicate(
          (w) => w is IgnorePointer && w.ignoring,
        ),
      ),
      findsWidgets,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('profile-portrait'))),
      const Size(96, 96),
    );
  });
}
