// Грузит настоящий риг мишки (rive_native) — метка «rive», см. dart_test.yaml.
@Tags(['rive'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/edu_tasks.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/learning_screen.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/lesson_lift.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/pet_header.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';
import 'package:teddy_tales/widgets/section_sheet.dart';

/// Обучение, U-33, проверка 06.12: мишка виден весь урок и у
/// новорождённого и малыша — пока лист открыт, игровая приподнимается так,
/// чтобы голова (до подбородка) была над листом; у «ребёнка» на макете
/// лист и так под подбородком — комната стоит на месте.
void main() {
  const small = Size(375, 667);
  const large = Size(430, 932);
  const tablet = Size(820, 1180);

  /// Низ колец ухода под шапкой — выше голова не уходит (как на главном
  /// экране; в тесте нет выреза сверху).
  const topReserve = 8 + PetHeader.height + 14 + CareStatsPanel.height;

  late BearController bear;
  late GameState game;
  late BearFaceCue cue;
  late ValueNotifier<double> sheet;

  /// Проверочная лента эмоций над лапой — там же, где на главном экране
  /// телефона (низ 102, высота ленты), в поднимаемой сцене, но в
  /// [LessonLiftSteady]; рядом — такая же полоса комнаты без него.
  const stripKey = ValueKey('strip');
  const floorKey = ValueKey('floor');
  const stripBottom = 102.0;
  const stripHeight = EmotionTestStrip.height;

  /// Игровая с мишкой [look] (`null` — «ребёнок») на экране [screen], как
  /// на главном экране: «ребёнок» — в рамке 1,2 × рост, малыш —
  /// [NurseryBaby]; поверх — кнопка, открывающая лист обучения так же, как
  /// главный экран (высота листа — в [sheet]).
  Future<void> pumpRoom(
    WidgetTester tester,
    Size screen,
    BabyLook? look,
  ) async {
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
    cue = BearFaceCue();
    sheet = ValueNotifier(0);
    addTearDown(() {
      sheet.dispose();
      cue.dispose();
      game.dispose();
      bear.dispose();
    });

    final frame = RoomFrame.of(
      screen,
      RoomKind.nursery,
      tablet: screen.shortestSide >= 600,
      topReserve: screen.shortestSide >= 600 ? 8 + PetHeader.height + 6 : 0,
    );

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
            builder: (context) => Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: ClipRect(
                    child: LessonLift(
                      sheet: sheet,
                      topReserve: topReserve,
                      child: Stack(
                        children: [
                          if (look == null)
                            Positioned(
                              left: frame.bearCenterX - frame.bearHeight * 0.6,
                              top: frame.bearTop,
                              width: frame.bearHeight * 1.2,
                              height: frame.bearHeight,
                              child: RiveBearTrial(cue: cue),
                            )
                          else
                            Positioned.fill(
                              child: NurseryBaby(
                                look: look,
                                frame: frame,
                                cue: cue,
                                mood: BearMood.normal,
                                trait: BearTrait.active,
                              ),
                            ),
                          const Positioned(
                            left: 0,
                            width: 40,
                            bottom: stripBottom,
                            height: stripHeight,
                            child: SizedBox(key: floorKey),
                          ),
                          const Positioned(
                            left: 40,
                            right: 0,
                            bottom: stripBottom,
                            height: stripHeight,
                            child: LessonLiftSteady(
                              child: _Strip(key: stripKey),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: TextButton(
                    onPressed: () async {
                      await showSectionSheet<void>(
                        context: context,
                        fitContent: true,
                        onHeight: (h) => sheet.value = h,
                        builder: (_) => LearningScreen(game: game),
                      );
                      sheet.value = 0;
                    },
                    child: const Text('Открыть'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openQuiz(WidgetTester tester) async {
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Цвета и формы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.text('Задание 1 из 10'), findsOneWidget);
  }

  /// На сколько сейчас приподнята комната.
  double lift(WidgetTester tester) => -tester
      .widget<Transform>(
        find
            .descendant(
              of: find.byType(LessonLift),
              matching: find.byType(Transform),
            )
            .first,
      )
      .transform
      .getTranslation()
      .y;

  /// Голова мишки на экране — с подъёмом комнаты.
  Rect headOnScreen(WidgetTester tester) => LessonLift.headIn(
    tester.renderObject<RenderBox>(find.byType(RiveBearTrial)),
    tester.renderObject<RenderBox>(find.byType(Scaffold)),
  );

  /// Верх листа: над содержимым раздела — полоска-ручка (17 точек).
  double sheetTop(WidgetTester tester) =>
      tester.getTopLeft(find.byType(LearningScreen)).dy - 17;

  for (final screen in const [small, large, tablet]) {
    final name = '${screen.width.round()}×${screen.height.round()}';

    testWidgets('$name: «ребёнок» — лист под подбородком, комната на месте', (
      tester,
    ) async {
      await pumpRoom(tester, screen, null);
      await openQuiz(tester);
      expect(lift(tester), lessThan(2));
      expect(
        headOnScreen(tester).bottom,
        lessThanOrEqualTo(sheetTop(tester) + 2),
      );
    });

    for (final look in BabyLook.values.where((l) => l.isBaby)) {
      testWidgets('$name: ${look.name} — голова над листом весь урок', (
        tester,
      ) async {
        await pumpRoom(tester, screen, look);
        final before = headOnScreen(tester);
        await openQuiz(tester);

        final head = headOnScreen(tester);
        expect(head.bottom, lessThanOrEqualTo(sheetTop(tester) + 0.5));
        expect(head.top, greaterThanOrEqualTo(topReserve - 0.5));
        // поднята сама комната, мишка в ней не сдвинулся
        expect(head.top, closeTo(before.top - lift(tester), 0.5));

        // Верный ответ — лист той же высоты, комната не прыгает.
        final up = lift(tester);
        final task = EduTasks.levels('colors').first.first;
        await tester.tap(find.text(task.options[task.correct]));
        await tester.pump(const Duration(milliseconds: 300));
        expect(lift(tester), closeTo(up, 0.5));

        // Лист закрыли — комната плавно опускается на место (300 мс).
        Navigator.of(tester.element(find.byType(LearningScreen))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 150));
        if (up > 0) {
          final mid = lift(tester);
          expect(mid, greaterThan(0));
          expect(mid, lessThan(up));
        }
        await tester.pumpAndSettle();
        expect(lift(tester), 0);
      });

      // Проверка 06.12, второй круг: лента лежала в поднимаемой сцене и
      // первые 0,15–0,25 с урока ехала вверх с комнатой — над краем
      // выезжающего листа были видны «Эмоции 1–13» и плитки.
      testWidgets('$name: ${look.name} — лента эмоций не едет с комнатой', (
        tester,
      ) async {
        await pumpRoom(tester, screen, look);
        final strip = tester.getRect(find.byKey(stripKey));
        final floor = tester.getRect(find.byKey(floorKey));
        final state = tester.state(find.byKey(stripKey));
        var lifted = 0.0;

        /// Кадр за кадром (по 20 мс, 0,6 с): комната может подниматься,
        /// лента — ни на точку.
        Future<void> frames() async {
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 20));
            expect(
              tester.getRect(find.byKey(stripKey)),
              rectMoreOrLessEquals(strip, epsilon: 0.01),
            );
            final up = floor.top - tester.getRect(find.byKey(floorKey)).top;
            if (up > lifted) lifted = up;
          }
        }

        await tester.tap(find.text('Открыть'));
        await frames();
        await tester.tap(find.text('Цвета и формы'));
        await frames();
        await tester.tap(find.text('1'));
        await frames();
        expect(find.text('Задание 1 из 10'), findsOneWidget);

        // На 375×667 комната поднята у обоих малышей (на больших экранах
        // сидящему подъём не нужен), а лента на месте и под листом.
        if (screen == small) {
          expect(lifted, greaterThan(20));
          expect(lift(tester), greaterThan(0));
        }
        expect(strip.top, greaterThanOrEqualTo(sheetTop(tester)));

        // Закрыли — комната опускается, лента и тут стоит на месте.
        Navigator.of(tester.element(find.byType(LearningScreen))).pop();
        await frames();
        await tester.pumpAndSettle();
        expect(lift(tester), 0);
        expect(tester.getRect(find.byKey(floorKey)), floor);
        // та же лента: прокрутка и нажатая плитка не сбросились
        expect(tester.state(find.byKey(stripKey)), same(state));
      });
    }
  }

  test('подъём только вверх и не выше шапки', () {
    const head = Rect.fromLTRB(100, 300, 250, 450);
    expect(LessonLift.liftFor(head, sheetTop: 500, topReserve: 120), 0);
    expect(LessonLift.liftFor(head, sheetTop: 400, topReserve: 120), 50);
    // высоты не хватает — макушка остаётся под шапкой
    expect(LessonLift.liftFor(head, sheetTop: 200, topReserve: 120), 180);
  });
}

/// Заглушка ленты эмоций — со своим состоянием, чтобы видеть, что обёртка
/// [LessonLiftSteady] его не пересоздаёт.
class _Strip extends StatefulWidget {
  const _Strip({super.key});

  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
