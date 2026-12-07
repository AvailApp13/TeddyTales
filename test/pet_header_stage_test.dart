import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart' show BearStage;
import 'package:teddy_tales/game/game_calendar.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/pet_header.dart';
import 'package:teddy_tales/widgets/scene_label.dart';

/// Шапка (КП 3.3): имя, стадия и день, баланс монет.
void main() {
  Widget header(BearStage stage, GameAge age, {double width = 393}) =>
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: PetHeader(
                profile: PetProfile(
                  name: 'Тедди',
                  birthAt: DateTime(2026, 11, 29),
                  coins: 5000,
                ),
                age: age,
                stage: stage,
                onShare: () {},
              ),
            ),
          ),
        ),
      );

  // С 06.12 (U-10) возраст — второй строкой, рядом со стадией.
  testWidgets('имя, под ним стадия и возраст, монеты', (tester) async {
    await tester.pumpWidget(
      header(BearStage.newborn, const GameAge(months: 0, days: 0)),
    );
    await tester.pump();

    expect(find.textContaining('Тедди'), findsOneWidget);
    // Не помещается — возраст сокращённо: «0 дн.» (U-10, 07.12).
    expect(find.textContaining(RegExp(r'0 дн(ей|\.)')), findsOneWidget);
    expect(find.text('Новорождённый'), findsOneWidget);
    expect(find.text('5000'), findsOneWidget);
  });

  testWidgets('шапка не выше кружка профиля и на узком телефоне', (
    tester,
  ) async {
    await tester.pumpWidget(
      header(
        BearStage.crawling,
        const GameAge(months: 3, days: 12),
        width: 344,
      ),
    );
    await tester.pump();

    // Две строки капсулы — не выше кружка профиля (40): шапка, а за ней
    // кольца ухода не сдвигаются.
    expect(
      tester.getSize(find.byType(SceneLabel)).height,
      lessThanOrEqualTo(40),
    );
    expect(tester.takeException(), isNull);
  });
}
