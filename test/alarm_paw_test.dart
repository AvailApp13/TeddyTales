import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/alarm_sheet.dart';
import 'package:teddy_tales/widgets/glass_panel.dart';
import 'package:teddy_tales/widgets/paw_menu.dart';
import 'package:teddy_tales/widgets/paw_zone.dart';

/// Ничего не ложится на лапу (заказчик 10.10). Тест 06.12, U-28: на
/// маленьком телефоне низ окна будильника и «Готово» лежали на лапе — в
/// кровати и в колыбели.
void main() {
  Widget app(Widget home, {String locale = 'ru'}) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  void screen(WidgetTester tester, Size size, {EdgeInsets padding = EdgeInsets.zero}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(
      top: padding.top,
      bottom: padding.bottom,
    );
    addTearDown(tester.view.reset);
  }

  testWidgets('место лапы в PawZone — то, где она стоит', (tester) async {
    const size = Size(375, 667);
    screen(tester, size);
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Stack(
            children: [PawMenu(stage: BearStage.newborn, onSelected: (_) {})],
          ),
        ),
      ),
    );
    final paw = tester.getRect(
      find.bySemanticsLabel(RegExp('Главная')).first,
    );
    expect(paw, PawZone.rect(size));
  });

  group('окно будильника над лапой', () {
    for (final (name, size, padding) in [
      ('375×667', const Size(375, 667), EdgeInsets.zero),
      ('390×844, вырез и полоса «домой»', const Size(390, 844),
          const EdgeInsets.only(top: 47, bottom: 34)),
      ('430×932', const Size(430, 932), EdgeInsets.zero),
      ('320×568', const Size(320, 568), EdgeInsets.zero),
    ]) {
      for (final locale in const ['ru', 'en', 'zh']) {
        testWidgets('$name, $locale', (tester) async {
          screen(tester, size, padding: padding);
          late BuildContext ctx;
          await tester.pumpWidget(
            app(
              Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox.expand();
                },
              ),
              locale: locale,
            ),
          );
          final result = showAlarmSheet(
            context: ctx,
            initial: const TimeOfDay(hour: 7, minute: 30),
          );
          await tester.pumpAndSettle();
          final panel = tester.getRect(find.byType(GlassPanel));
          final paw = PawZone.rect(size);
          expect(
            panel.bottom,
            lessThanOrEqualTo(paw.top - PawZone.gap + 0.5),
            reason: 'низ окна на лапе',
          );
          final done = tester.getRect(find.byKey(const ValueKey('alarm-done')));
          expect(done.overlaps(paw.inflate(PawZone.gap)), isFalse);
          // и не уехало под шапку
          expect(panel.top, greaterThan(padding.top + 12 - 0.5));
          // высота окна посчитана верно — по ней окно и ставится
          final header = AlarmPanelSize.header(
            AppLocalizations.of(ctx).bedroomAlarmHelp,
            panelWidth: panel.width,
          );
          final place = AlarmPlace.of(
            screen: size,
            padding: padding,
            header: header,
          );
          expect(
            panel.height,
            closeTo(
              AlarmPanelSize.height(header: header, compact: place.compact),
              0.5,
            ),
          );
          // где места хватает — как было: на одеяле, 0,71 высоты
          if (!place.compact) expect(place.centerY, AlarmPlace.usualCenter);
          await tester.tap(find.byKey(const ValueKey('alarm-done')));
          await tester.pumpAndSettle();
          expect(await result, const TimeOfDay(hour: 7, minute: 30));
        });
      }
    }

    test('маленький телефон — барабан ниже, большой — как было', () {
      expect(
        AlarmPlace.of(screen: const Size(375, 667)).compact,
        isTrue,
      );
      final large = AlarmPlace.of(screen: const Size(430, 932));
      expect(large.compact, isFalse);
      expect(large.centerY, AlarmPlace.usualCenter);
    });
  });
}
