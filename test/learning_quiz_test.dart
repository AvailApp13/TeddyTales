import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/edu_tasks.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/learning_screen.dart';
import 'package:teddy_tales/widgets/section_sheet.dart';

/// Обучение, U-33 (макет 06.12, вариант А «Лист ниже, мишка виден»):
/// лист по содержимому под подбородком мишки, комната не затемнена;
/// неверный — плитка гаснет и подсказка, после второй ошибки светится
/// верная; верный — плитка зелёная, «★ Верно!», мишка радуется.
void main() {
  late BearController bear;
  late GameState game;
  late int joys;

  Future<void> openQuiz(WidgetTester tester, Size screen) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    bear = BearController(
      initialState: BearState(
        stage: BearStage.newborn,
        stats: const BearCareStats(),
      ),
    );
    game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
    );
    game.setPlayerAge(6);
    joys = 0;
    addTearDown(() {
      game.dispose();
      bear.dispose();
    });

    await tester.pumpWidget(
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
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showSectionSheet<void>(
                  context: context,
                  fitContent: true,
                  builder: (_) =>
                      LearningScreen(game: game, onCorrect: () => joys++),
                ),
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Цвета и формы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
  }

  /// Верх листа: над содержимым раздела — полоска-ручка (17 точек).
  double sheetTop(WidgetTester tester) =>
      tester.getTopLeft(find.byType(LearningScreen)).dy - 17;

  /// Плитка варианта: её рамка и прозрачность подписи.
  BoxDecoration tileBox(WidgetTester tester, String label) {
    final box = tester.widget<AnimatedContainer>(
      find
          .ancestor(
            of: find.text(label),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    return box.decoration! as BoxDecoration;
  }

  double tileOpacity(WidgetTester tester, String label) => tester
      .widget<AnimatedOpacity>(
        find
            .ancestor(
              of: find.text(label),
              matching: find.byType(AnimatedOpacity),
            )
            .first,
      )
      .opacity;

  final task = EduTasks.levels('colors').first.first;
  final right = task.options[task.correct];
  final wrongs = [
    for (var i = 0; i < task.options.length; i++)
      if (i != task.correct) task.options[i],
  ];

  testWidgets('лист под подбородком мишки: 375×667 и 430×932', (tester) async {
    // На макете верх листа — 377 из 667 и 627 из 932: мишка над ним виден
    // до подбородка (маленький телефон) и до груди (большой).
    await openQuiz(tester, const Size(375, 667));
    expect(find.text('Задание 1 из 10'), findsOneWidget);
    expect(sheetTop(tester), greaterThanOrEqualTo(667 - 300));
    expect(sheetTop(tester), lessThanOrEqualTo(667 - 270));

    final route = ModalRoute.of(tester.element(find.byType(LearningScreen)));
    expect(
      (route! as ModalBottomSheetRoute<void>).barrierColor,
      Colors.transparent,
      reason: 'комната над листом обучения не затемняется (U-33)',
    );
  });

  testWidgets('касание комнаты над листом урок не сбрасывает', (tester) async {
    // Проверка 06.12: комната не затемнена, мишка над листом живой — ребёнок
    // трогает его, а лист молча закрывал уровень и сбрасывал прогресс.
    await openQuiz(tester, const Size(375, 667));
    await tester.tap(find.text(right));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(find.text('Задание 2 из 10'), findsOneWidget);

    final route = ModalRoute.of(tester.element(find.byType(LearningScreen)))!;
    expect(route.barrierDismissible, isFalse);
    // голова мишки над листом, середина комнаты, верхний угол
    for (final spot in const [
      Offset(187, 300),
      Offset(187, 120),
      Offset(20, 20),
    ]) {
      await tester.tapAt(spot);
      await tester.pumpAndSettle();
      expect(find.text('Задание 2 из 10'), findsOneWidget);
    }

    // Стрелка «назад» по-прежнему выходит из уровня к сетке уровней.
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.byType(LearningScreen), findsOneWidget);
    expect(find.textContaining('Задание'), findsNothing);
  });

  testWidgets('Escape — шаг назад, как стрелка: уровень → категории → закрыт', (
    tester,
  ) async {
    await openQuiz(tester, const Size(375, 667));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.textContaining('Задание'), findsNothing);
    expect(find.text('Цвета и формы'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Счёт и простая логика'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LearningScreen), findsNothing);
  });

  testWidgets('на большом телефоне плитки выше, лист всё равно ниже мишки', (
    tester,
  ) async {
    await openQuiz(tester, const Size(430, 932));
    expect(sheetTop(tester), greaterThanOrEqualTo(932 - 320));
    final tile = tester.getSize(
      find
          .ancestor(
            of: find.text(right),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    expect(tile.height, closeTo(50, 0.5));
  });

  testWidgets('ошибка: плитка гаснет, подсказка; вторая — верная светится', (
    tester,
  ) async {
    await openQuiz(tester, const Size(375, 667));
    const hint = 'Почти! Этот не подходит — выберите другой. Штрафа нет.';
    expect(find.text(hint), findsNothing);

    await tester.tap(find.text(wrongs[0]));
    await tester.pumpAndSettle();
    expect(find.text(hint), findsOneWidget);
    expect(tileOpacity(tester, wrongs[0]), 0.4);
    expect(tileOpacity(tester, right), 1);
    expect(tileBox(tester, right).boxShadow, isNull);
    expect(joys, 0);

    await tester.tap(find.text(wrongs[1]));
    await tester.pumpAndSettle();
    expect(tileOpacity(tester, wrongs[1]), 0.4);
    expect(tileBox(tester, right).boxShadow, isNotEmpty);
    expect(tileBox(tester, wrongs[2]).boxShadow, isNull);
    // Без штрафа: монет не отняли, задание то же.
    expect(find.text('Задание 1 из 10'), findsOneWidget);
    expect(joys, 0);
  });

  testWidgets('верно: плитка зелёная, «Верно!», мишка радуется, дальше — 2', (
    tester,
  ) async {
    await openQuiz(tester, const Size(375, 667));
    final coins = game.coins;
    final top = sheetTop(tester);

    await tester.tap(find.text(right));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Верно!'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(tileBox(tester, right).color, const Color(0xFFDCEBD4));
    expect(joys, 1);
    // Строка под плитками занята заранее — лист не прыгает.
    expect(sheetTop(tester), top);

    // Повторный тап по той же плитке — ни второй радости, ни монет.
    await tester.tap(find.text(right), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(joys, 1);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('Задание 2 из 10'), findsOneWidget);
    expect(find.text('Верно!'), findsNothing);
    // Монеты — как раньше, только за весь уровень (КП 9.5).
    expect(game.coins, coins);
  });
}
