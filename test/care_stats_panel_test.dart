import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_action.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/feed_burst.dart';

/// Показатели и кнопка, которая их прячет (решение заказчика 20.09).
///
/// «Вместо любви мы делаем эту кнопку, она будет прятать все». С 21.09 ряд
/// открыт с запуска: «при открытии приложения это меню должно быть всегда
/// раскрыто». С 10.10 до 12.12 ряд сам сворачивался через 3 с и
/// раскрывался при входе в комнату; с 12.12 (список по TestFlight, п. 9)
/// сворачивает и раскрывает его только нажатие на кнопку, выбор держится
/// до перезапуска. Общий круг стоит на месте всегда, тап по нему раскрывает
/// ряд и подсвечивает самый низкий показатель. Здесь проверяется само
/// поведение, а ещё — что любви среди колец больше нет и что её показатель
/// не потерялся: он в общем проценте на кнопке.
// Полоски и крест на кнопке рисуются кистью, а не иконкой, — ищем её по
// ключу. Открыта она или нет, видно по самим кольцам.
final button = find.byKey(const ValueKey('care.toggle'));
final food = find.byIcon(Icons.restaurant);
final love = find.byIcon(Icons.favorite);

/// Подсвеченное кольцо — самый низкий показатель после тапа по кругу.
final lit = find.byWidgetPredicate((w) => w is AnimatedScale && w.scale > 1);

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required List<BearAction> tapped,
    BearCareStats stats = const BearCareStats(),
    ValueNotifier<bool>? shown,
    bool collapsed = false,
    FeedFx? fx,
    bool withPanel = true,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ru'),
        home: Scaffold(
          body: withPanel
              ? CareStatsPanel(
                  stats: stats,
                  stage: BearStage.adult,
                  onAction: tapped.add,
                  shown: shown,
                  collapsed: collapsed,
                  fx: fx,
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }

  group('Кнопка ухода', () {
    testWidgets('при запуске показатели на виду', (tester) async {
      // Главное требование заказчика 21.09: «они должны быть видны сразу».
      await pump(tester, tapped: []);

      expect(button, findsOneWidget);
      expect(food, findsOneWidget);
    });

    testWidgets('крестик прячет ряд, второе нажатие возвращает', (
      tester,
    ) async {
      await pump(tester, tapped: []);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(food, findsNothing);
      expect(button, findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(food, findsOneWidget);
    });

    testWidgets('сам ряд не сворачивается — ни через 3 с, ни через минуту', (
      tester,
    ) async {
      // Заказчик 12.12 (п. 9): «Всё меню всегда открыто при открытии
      // приложения». До 12.12 ряд прятался сам через 3 с без касаний.
      await pump(tester, tapped: []);
      for (final wait in const [
        Duration(seconds: 3),
        Duration(milliseconds: 200),
        Duration(seconds: 10),
        Duration(minutes: 1),
      ]) {
        await tester.pump(wait);
        await tester.pumpAndSettle();
        expect(food, findsOneWidget, reason: 'через $wait');
      }
    });

    testWidgets(
      'свёрнутый сам не раскрывается — ни через 3 с, ни через минуту',
      (tester) async {
        await pump(tester, tapped: []);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(minutes: 1));
        await tester.pumpAndSettle();
        expect(food, findsNothing);
      },
    );

    testWidgets('свёрнутый круг стоит на месте, тап раскрывает ряд', (
      tester,
    ) async {
      // Заказчик 10.10, повторно: общий круг «двигать никак не нужно» — ни
      // к краю, ни меньше. Тап по нему раскрывает показатели, самый низкий
      // коротко подсвечен; ряд остаётся открытым (12.12).
      await pump(
        tester,
        tapped: [],
        stats: const BearCareStats(food: 70, hygiene: 20, sleep: 90, play: 60),
      );
      final open = tester.getRect(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final before = tester.getRect(button);
      expect(before, open, reason: 'круг на том же месте и того же размера');

      // Сколько ни жди — круг там же и того же размера.
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(tester.getRect(button), before);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(food, findsOneWidget);
      // Подсвечен самый низкий — гигиена.
      expect(lit, findsOneWidget);
      expect(
        find.descendant(of: lit, matching: find.byIcon(Icons.bathtub_outlined)),
        findsOneWidget,
      );

      // Подсветка гаснет, ряд остаётся открытым.
      await tester.pump(CareStatsPanel.highlightFor);
      await tester.pumpAndSettle();
      expect(lit, findsNothing);
      expect(food, findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(food, findsOneWidget);
    });

    testWidgets('показатель ниже 30 % — свёрнутый круг его цвета и качается', (
      tester,
    ) async {
      await pump(
        tester,
        tapped: [],
        stats: const BearCareStats(food: 20, hygiene: 80, sleep: 90, play: 60),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      final rect = tester.getRect(button);

      double wobble() => tester
          .widgetList<Transform>(
            find.ancestor(of: button, matching: find.byType(Transform)),
          )
          .map((t) => t.transform.storage[1].abs())
          .fold(0.0, (a, b) => a > b ? a : b);

      // Раз в 4 с круг покачивается на месте.
      await tester.pump(CareStatsPanel.pulseEvery);
      await tester.pump(const Duration(milliseconds: 150));
      expect(wobble(), greaterThan(0), reason: 'качается');
      await tester.pumpAndSettle();
      expect(tester.getRect(button), rect, reason: 'на своём месте');
    });

    testWidgets('выбор держится, когда панель строится заново (смена комнат, '
        'обустройство) — до перезапуска', (tester) async {
      final shown = ValueNotifier(true);
      addTearDown(shown.dispose);
      await pump(tester, tapped: [], shown: shown);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(shown.value, isFalse);

      // обустройство: панели нет — потом она строится заново
      await pump(tester, tapped: [], shown: shown, withPanel: false);
      await pump(tester, tapped: [], shown: shown);
      await tester.pumpAndSettle();
      expect(food, findsNothing, reason: 'свёрнутый так и остался');

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(shown.value, isTrue);
      await pump(tester, tapped: [], shown: shown, withPanel: false);
      await pump(tester, tapped: [], shown: shown);
      expect(food, findsOneWidget, reason: 'открытый так и остался');
    });

    testWidgets('сцена роста сворачивает ряд, после неё — как выбрали', (
      tester,
    ) async {
      // Главный экран держит ряд свёрнутым, пока идёт анимация роста (макет
      // 05.12, план: «кольца сворачиваются»).
      await pump(tester, tapped: []);
      await pump(tester, tapped: [], collapsed: true);
      await tester.pumpAndSettle();
      expect(food, findsNothing);
      await pump(tester, tapped: [], collapsed: false);
      await tester.pumpAndSettle();
      expect(food, findsOneWidget, reason: 'выбор «открыт» вернулся');

      // свёрнутый человеком после сцены остаётся свёрнутым
      await tester.tap(button);
      await tester.pumpAndSettle();
      await pump(tester, tapped: [], collapsed: true);
      await tester.pumpAndSettle();
      await pump(tester, tapped: [], collapsed: false);
      await tester.pumpAndSettle();
      expect(food, findsNothing);
    });

    testWidgets('искупали, поиграли — свёрнутый ряд сам не раскрывается, '
        'открытый остаётся открытым', (tester) async {
      // Решение 12.12: свёрнутые кольца раскрывает только нажатие.
      const before = BearCareStats(hygiene: 30, play: 40);
      const after = BearCareStats(hygiene: 70, play: 70);
      await pump(tester, tapped: [], stats: before);
      await pump(tester, tapped: [], stats: after);
      await tester.pumpAndSettle();
      expect(food, findsOneWidget, reason: 'открытый — открыт');

      await tester.tap(button);
      await tester.pumpAndSettle();
      await pump(tester, tapped: [], stats: before);
      await pump(tester, tapped: [], stats: after);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        expect(food, findsNothing, reason: 'свёрнутый — свёрнут');
      }
    });

    testWidgets('пузырь сытости: ряд открыт — летит в кольцо «Еда», свёрнут — '
        'в общий круг, и ряд не раскрывается', (tester) async {
      final fx = FeedFx();
      addTearDown(fx.dispose);
      await pump(tester, tapped: [], fx: fx);
      expect(fx.targetBox, isNotNull);
      expect(
        fx.targetBox,
        same(fx.foodRing.currentContext!.findRenderObject()),
        reason: 'открыт — в «Еду»',
      );

      await tester.tap(button);
      await tester.pumpAndSettle();
      fx
        ..hold(food: 100, coins: 0)
        ..launch(FeedLaunch(origin: (_) => Offset.zero, gain: 20, coins: -5));
      await tester.pump(const Duration(milliseconds: 300));
      expect(fx.busy, isTrue);
      expect(food, findsNothing, reason: 'не раскрылся ради пузыря');
      expect(fx.foodRing.currentContext, isNull);
      final total = fx.totalRing.currentContext!.findRenderObject()!;
      expect(fx.targetBox, same(total), reason: 'свёрнут — в общий круг');
      expect(
        tester.getCenter(find.byKey(fx.totalRing)).dx,
        closeTo(tester.getCenter(button).dx, 0.5),
      );
    });

    testWidgets('выбор показателя уводит в комнату, но ряд остаётся', (
      tester,
    ) async {
      // До 21.09 ряд после выбора уезжал. Заказчик: «как он поел, сколько
      // ему нужно поесть ещё — должно быть видно сразу», а видеть это можно
      // только по тем самым кольцам.
      final tapped = <BearAction>[];
      await pump(tester, tapped: tapped);

      await tester.tap(food);
      await tester.pump(const Duration(milliseconds: 500));

      expect(tapped, [BearAction.feed]);
      expect(food, findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(food, findsOneWidget);
    });
  });

  group('Что на экране осталось', () {
    testWidgets('любви среди колец нет', (tester) async {
      // Кольцо «Любовь» никуда не вело: ласка происходит там, где мишка
      // стоит. Заказчик 20.09: «любовь мы вообще убираем, она не нужна».
      await pump(tester, tapped: []);

      expect(love, findsNothing);
      expect(find.textContaining('Любовь'), findsNothing);
    });

    testWidgets('подпись и процент стоят одной строкой', (tester) async {
      // Заказчик 20.09: проценты сохраняем, но мелко и не громоздко.
      await pump(tester, tapped: [], stats: const BearCareStats(food: 60));

      expect(find.textContaining('Еда'), findsWidgets);
      expect(find.textContaining('60%'), findsWidgets);
    });

    testWidgets('общий уход подписан под самой кнопкой', (tester) async {
      await pump(
        tester,
        tapped: [],
        stats: const BearCareStats(
          food: 100,
          hygiene: 100,
          sleep: 100,
          play: 100,
          love: 0,
        ),
      );

      expect(find.textContaining('80%'), findsWidgets);
    });
  });

  group('Общий уход', () {
    test('считается по всем пяти показателям, включая любовь', () {
      // Любви нет на экране, но заброшенная ласка так же тормозит рост
      // (КП 5.7), как несъеденный обед. Если её однажды выкинут из счёта,
      // кнопка станет врать: мишке плохо, а по ней всё хорошо.
      const stats = BearCareStats(
        food: 100,
        hygiene: 100,
        sleep: 100,
        play: 100,
        love: 0,
      );

      expect(CareStatsPanel.totalCare(stats), 80);
      expect(CareStatsPanel.totalCare(const BearCareStats()), 100);
    });
  });
}
