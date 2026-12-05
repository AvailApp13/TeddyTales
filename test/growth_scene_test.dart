import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/growth_steps.dart';
import 'package:teddy_tales/game/test_stubs.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/growth_scene.dart';

/// Анимация роста — макет (ТЗ 5.6; план 05.12, раздел 4). У настоящих
/// игроков выключена (`kGrowthSceneShown`), смотреть — плиткой «Подрос».
void main() {
  const s12 = GrowthStep(BearStage.newborn, BearStage.crawling);
  const s23 = GrowthStep(BearStage.crawling, BearStage.firstSteps);
  const s34 = GrowthStep(BearStage.firstSteps, BearStage.growing);
  const s45 = GrowthStep(BearStage.growing, BearStage.adult);

  /// Прогнать время сцены кадрами по 1/60 с, собирая силу вспышки.
  Future<List<double>> run(
    WidgetTester tester,
    GrowthDirector d,
    double seconds,
  ) async {
    final flashes = <double>[];
    final frames = (seconds * 60).round();
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      flashes.add(d.flash);
    }
    return flashes;
  }

  /// Сколько раз вспышка загоралась (переход через 0,05 вверх).
  int flashCount(List<double> flashes) {
    var count = 0;
    var on = false;
    for (final f in flashes) {
      if (!on && f > 0.05) count++;
      on = f > 0.05;
    }
    return count;
  }

  group('Переходы', () {
    test('пропущено несколько стадий — переходы по очереди', () {
      expect(growthSteps(BearStage.newborn, BearStage.growing), [
        s12,
        s23,
        s34,
      ]);
      expect(growthSteps(BearStage.growing, BearStage.adult), [s45]);
      expect(growthSteps(BearStage.adult, BearStage.adult), isEmpty);
      expect(growthSteps(BearStage.growing, BearStage.crawling), isEmpty);
    });

    test('виды переходов по плану 05.12', () {
      expect(s12.kind, GrowthKind.wake);
      expect(s23.kind, GrowthKind.stand);
      expect(s34.kind, GrowthKind.plain);
      expect(s45.kind, GrowthKind.big);
    });

    test('монеты — только если их прислал сервер', () {
      addTearDown(StageRewards.reset);
      StageRewards.reset();
      expect(StageRewards.of(BearStage.crawling), isNull);
      expect(StageRewards.total([s12]), isNull);
      StageRewards.apply({
        'stage_rewards': {
          'crawling': 20,
          'firstSteps': 30,
          'growing': 40,
          'adult': 100,
        },
      });
      expect(StageRewards.of(BearStage.adult), 100);
      expect(StageRewards.total([s12, s23, s34]), 90);
    });
  });

  group('Настоящий рост с сервера', () {
    testWidgets('сцена выключена: у игроков только прежнее уведомление', (
      tester,
    ) async {
      expect(kGrowthSceneShown, isFalse);
      final d = GrowthDirector(vsync: tester);
      expect(d.sceneShown, isFalse);
      var toasts = 0;
      d.stageUp(BearStage.firstSteps, BearStage.growing, toast: () => toasts++);
      expect(toasts, 1);
      expect(d.hasPending, isFalse);
      expect(d.playPending(), isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(d.phase, GrowthPhase.idle);
      expect(d.lookStage, isNull);
      d.dispose();
    });

    testWidgets('сцена включена: пропущенные стадии — по очереди, одна '
        'карточка, одна вспышка на переход', (tester) async {
      final d = GrowthDirector(vsync: tester, sceneShown: true);
      final events = <(GrowthEvent, GrowthStep)>[];
      d.onEvent = (e, s) => events.add((e, s));
      var toasts = 0;
      d.stageUp(BearStage.newborn, BearStage.firstSteps, toast: () => toasts++);
      // тот же переход второй раз (сервер и запуск) — не дублируется
      d.stageUp(
        BearStage.crawling,
        BearStage.firstSteps,
        toast: () => toasts++,
      );
      expect(toasts, 0);
      expect(d.hasPending, isTrue);
      expect(d.playPending(), isTrue);
      expect(d.steps, [s12, s23]);
      expect(d.test, isFalse);
      expect(d.lookStage, BearStage.newborn);
      final flashes = await run(tester, d, 2 * GrowthDirector.stepLength + 0.2);
      expect(d.phase, GrowthPhase.card);
      expect(d.lookStage, BearStage.firstSteps);
      expect(flashCount(flashes), 2);
      // не больше трёх вспышек в секунду: между вспышками — целый переход
      final on = [
        for (var i = 1; i < flashes.length; i++)
          if (flashes[i] > 0.05 && flashes[i - 1] <= 0.05) i,
      ];
      expect((on[1] - on[0]) / 60, greaterThan(1.0));
      // одна карточка и одна реплика — в конце
      expect(events.where((e) => e.$1 == GrowthEvent.card).length, 1);
      expect(events.where((e) => e.$1 == GrowthEvent.phrase).length, 1);
      expect(events.firstWhere((e) => e.$1 == GrowthEvent.phrase).$2, s23);
      d.close();
      await run(tester, d, 0.4);
      expect(d.phase, GrowthPhase.idle);
      expect(events.last.$1, GrowthEvent.finished);
      // показанное второй раз не играет (проверка при входе)
      d.stageUp(BearStage.newborn, BearStage.firstSteps, toast: () {});
      expect(d.hasPending, isFalse);
      d.dispose();
    });
  });

  group('Клипы рига — без обрывов (мимика плавная)', () {
    /// Экран, как в `home_screen.dart`: на реакцию — «Удивление» (2,2 с)
    /// или «Зевок» лежащего новорождённого (3,6 с), на радость — 3 с; под
    /// вспышкой сменился вид — новый экземпляр рига. Записывает, какой клип
    /// когда начался и на каком мишке.
    ({List<(double, String, String, double)> clips, List<GrowthStep> joys})
    screen(GrowthDirector d, double Function() now, {bool girl = false}) {
      String lookOf(BearStage stage) => girl
          ? 'child'
          : switch (stage) {
              BearStage.newborn => 'lying',
              BearStage.crawling => 'sitting',
              _ => 'child',
            };
      final clips = <(double, String, String, double)>[];
      final joys = <GrowthStep>[];
      d.onEvent = (event, step) {
        final on = lookOf(d.lookStage ?? step.from);
        switch (event) {
          case GrowthEvent.react:
            final yawn =
                step.kind == GrowthKind.wake && lookOf(step.from) == 'lying';
            final length = yawn
                ? GrowthDirector.yawnLength
                : GrowthDirector.surpriseLength;
            clips.add((now(), on, yawn ? 'yawn' : 'surprised', length));
            d.faceStarted(length);
          case GrowthEvent.look:
            if (lookOf(step.from) != lookOf(step.to)) d.faceCleared();
          case GrowthEvent.joy:
            clips.add((now(), on, 'joy', GrowthDirector.joyLength));
            joys.add(step);
            d.faceStarted(GrowthDirector.joyLength);
          default:
            break;
        }
      };
      return (clips: clips, joys: joys);
    }

    /// Ни один клип не начался поверх недоигранного на том же мишке.
    void expectNoCuts(List<(double, String, String, double)> clips) {
      for (var i = 1; i < clips.length; i++) {
        final (start, on, name, _) = clips[i];
        for (var k = 0; k < i; k++) {
          final (was, prevOn, prevName, length) = clips[k];
          if (prevOn != on) continue;
          expect(
            start,
            greaterThanOrEqualTo(was + length - 1e-6),
            reason:
                '$name в ${start.toStringAsFixed(3)} с оборвал бы '
                '$prevName (${was.toStringAsFixed(3)} с + $length с) — $on',
          );
        }
      }
    }

    Future<void> frames(
      WidgetTester tester,
      double seconds,
      void Function() tick,
    ) async {
      for (var i = 0; i < (seconds * 60).round(); i++) {
        tick();
        await tester.pump(const Duration(microseconds: 16667));
      }
    }

    for (final (title, from, to, girl) in [
      (
        'мальчик 1 → 4: лежит → сидит → стоит',
        BearStage.newborn,
        BearStage.growing,
        false,
      ),
      (
        'мальчик 3 → 5: вид не меняется',
        BearStage.firstSteps,
        BearStage.adult,
        false,
      ),
      (
        'девочка 1 → 4: всё время «ребёнок»',
        BearStage.newborn,
        BearStage.growing,
        true,
      ),
    ]) {
      testWidgets('пропущено несколько стадий ($title): радость одна, в '
          'конце; «Удивление» следующего перехода не обрывает клип', (
        tester,
      ) async {
        final d = GrowthDirector(vsync: tester, sceneShown: true);
        var now = 0.0;
        final log = screen(d, () => now, girl: girl);
        d.stageUp(from, to, toast: () {});
        expect(d.playPending(), isTrue);
        final steps = d.steps;
        expect(steps.length, greaterThan(1));
        await frames(
          tester,
          steps.length * GrowthDirector.stepLength + 3.5,
          () => now += 1 / 60,
        );
        expect(d.phase, GrowthPhase.card);
        // радость — одна, на последнем переходе; реакция — на каждом
        expect(log.joys, [steps.last]);
        expect(log.clips.where((c) => c.$3 != 'joy').length, steps.length);
        expectNoCuts(log.clips);
        // радость — после конца «Удивления» последнего перехода
        final joy = log.clips.last;
        final react = log.clips[log.clips.length - 2];
        expect(joy.$3, 'joy');
        expect(joy.$1, greaterThanOrEqualTo(react.$1 + react.$4 - 1e-6));
        expect(joy.$1 - react.$1 - react.$4, lessThan(0.05));
        d.close();
        await frames(tester, 3.5, () => now += 1 / 60);
        expect(d.phase, GrowthPhase.idle);
        d.dispose();
      });
    }

    testWidgets('новая сцена, пока доигрывает радость прошлой, её не '
        'обрывает: реакции нет, радость ждёт', (tester) async {
      final d = GrowthDirector(vsync: tester, sceneShown: true);
      var now = 0.0;
      final log = screen(d, () => now);
      d.stageUp(BearStage.firstSteps, BearStage.growing, toast: () {});
      d.playPending();
      await frames(tester, 2.4, () => now += 1 / 60);
      expect(log.joys, [s34]);
      // пропустили и сразу закрыли карточку — радость ещё идёт
      d.skip();
      d.close();
      await frames(tester, 0.4, () => now += 1 / 60);
      expect(d.phase, GrowthPhase.idle);
      expect(d.faceLeft, greaterThan(2.0));
      // тот же мишка («ребёнок») — следующая сцена
      d.stageUp(BearStage.growing, BearStage.adult, toast: () {});
      d.playPending();
      await frames(
        tester,
        GrowthDirector.stepLength + 3.5,
        () => now += 1 / 60,
      );
      expect(log.joys, [s34, s45]);
      // «Удивления» во второй сцене нет — мишка ещё радовался
      expect(log.clips.map((c) => c.$3), ['surprised', 'joy', 'joy']);
      expectNoCuts(log.clips);
      d.close();
      await frames(tester, 3.5, () => now += 1 / 60);
      d.dispose();
    });

    testWidgets('плитка «Подрос» с другого вида: реакция — после смены '
        'вида, радость — после реакции', (tester) async {
      final d = GrowthDirector(vsync: tester);
      var now = 0.0;
      final log = screen(d, () => now);
      expect(d.playTest(swapsLook: true), isTrue);
      expect(d.steps.single, s12);
      await frames(
        tester,
        GrowthDirector.stepLength + 3.5,
        () => now += 1 / 60,
      );
      final react = log.clips.first;
      expect(react.$3, 'yawn');
      expect(react.$1, greaterThanOrEqualTo(GrowthDirector.reactAfterSwap));
      expect(log.joys, [s12]);
      expectNoCuts(log.clips);
      d.close();
      await frames(tester, 0.4, () => now += 1 / 60);

      // вид тот же — реакция сразу; «Удивление» сидящего малыша (2 → 3)
      // кончается, и только тогда радость
      now = 0;
      log.clips.clear();
      expect(d.playTest(), isTrue);
      expect(d.steps.single, s23);
      await frames(
        tester,
        GrowthDirector.stepLength + 0.2,
        () => now += 1 / 60,
      );
      expect(log.clips.first.$3, 'surprised');
      expect(log.clips.first.$1, lessThan(0.1));
      d.close();
      await frames(tester, 3.5, () => now += 1 / 60);
      d.dispose();
    });
  });

  group('Плитка «Подрос»', () {
    Future<(BearFaceCue, GrowthDirector)> pump(WidgetTester tester) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      final d = GrowthDirector(vsync: tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: EmotionTestStrip(
                cue: cue,
                growth: d,
                onGrow: () => d.playTest(),
              ),
            ),
          ),
        ),
      );
      return (cue, d);
    }

    testWidgets('третья, без номера: за плиткой стадии, номера прежние', (
      tester,
    ) async {
      final (_, d) = await pump(tester);
      final stage = tester.getRect(
        find.byKey(const ValueKey('emotion-test-stage')),
      );
      final grow = tester.getRect(
        find.byKey(const ValueKey('emotion-test-grow')),
      );
      final first = tester.getRect(
        find.byKey(const ValueKey('emotion-test-love')),
      );
      expect(grow.left - stage.right, closeTo(EmotionTestStrip.gap, 0.01));
      expect(first.left - grow.right, closeTo(EmotionTestStrip.gap, 0.01));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('emotion-test-love')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('Подрос'), findsOneWidget);
      expect(find.text('стадия\n1 → 2'), findsOneWidget);
      d.dispose();
    });

    testWidgets('тап — следующий переход по кругу, на сервер не уходит', (
      tester,
    ) async {
      final (cue, d) = await pump(tester);
      final tile = find.byKey(const ValueKey('emotion-test-grow'));
      final played = <GrowthStep>[];
      for (var i = 0; i < 5; i++) {
        await tester.tap(tile);
        await tester.pump();
        expect(d.test, isTrue);
        played.add(d.steps.single);
        // во время сцены плитка новой сцены не начинает
        expect(d.playTest(), isFalse);
        await run(tester, d, GrowthDirector.stepLength + 0.1);
        expect(d.phase, GrowthPhase.card);
        d.close();
        await run(tester, d, 0.4);
        expect(d.phase, GrowthPhase.idle);
      }
      expect(played, [s12, s23, s34, s45, s12]);
      expect(find.text('стадия\n2 → 3'), findsOneWidget);
      // стадия плитки, герой и эмоции здесь не трогаются: новый вид после
      // сцены ставит главный экран (а на сервер не уходит ничего)
      expect(cue.stage.value, isNull);
      expect(cue.hero.value, isNull);
      d.dispose();
    });
  });

  group('Сцена поверх комнаты', () {
    const box = Rect.fromLTWH(110, 260, 170, 300);

    Future<GrowthDirector> pumpOverlay(
      WidgetTester tester, {
      bool reduced = false,
      double? heightCm,
      int? coins,
      List<GrowthStep>? steps,
    }) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final d = GrowthDirector(vsync: tester, sceneShown: steps != null);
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
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(393, 852),
              disableAnimations: reduced,
            ),
            child: Scaffold(
              body: Builder(
                builder: (context) => Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        key: const ValueKey('room'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                      ),
                    ),
                    Positioned.fill(
                      child: GrowthBearMotion(
                        director: d,
                        pivot: box.bottomCenter,
                        height: box.height,
                        child: const SizedBox.expand(key: ValueKey('bear')),
                      ),
                    ),
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: d.revision,
                        builder: (context, _) => GrowthOverlay(
                          director: d,
                          box: box,
                          cardBottom: 200,
                          cardTop: 180,
                          card: d.steps.isEmpty
                              ? null
                              : GrowthCard(
                                  name: 'Тедди',
                                  girl: false,
                                  steps: d.steps,
                                  heightCm: heightCm,
                                  coins: coins,
                                  onShare: d.close,
                                  onHooray: d.close,
                                ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 60,
                      child: ElevatedButton(
                        key: const ValueKey('start'),
                        onPressed: () {
                          if (steps != null) {
                            // как настоящий рост: очередь переходов
                            d.stageUp(
                              steps.first.from,
                              steps.last.to,
                              toast: () {},
                            );
                            d.playPending();
                          } else {
                            d.playTest(
                              reduced: MediaQuery.disableAnimationsOf(context),
                            );
                          }
                        },
                        child: const Text('start'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return d;
    }

    testWidgets('одна вспышка, кольцо, «пружинка»; затем карточка', (
      tester,
    ) async {
      final d = await pumpOverlay(tester);
      await tester.tap(find.byKey(const ValueKey('start')));
      await tester.pump();
      expect(d.phase, GrowthPhase.playing);
      expect(find.byKey(const ValueKey('growth-overlay')), findsOneWidget);
      var maxScale = 1.0;
      var sawRing = false;
      final flashes = <double>[];
      for (var i = 0; i < 3 * 60 + 10; i++) {
        await tester.pump(const Duration(microseconds: 16667));
        flashes.add(d.flash);
        if (d.scale > maxScale) maxScale = d.scale;
        if (d.ring != null) sawRing = true;
      }
      expect(flashCount(flashes), 1);
      expect(sawRing, isTrue);
      expect(maxScale, closeTo(1.04, 0.011));
      expect(d.scale, closeTo(1, 0.01));
      expect(d.phase, GrowthPhase.card);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('growth-card')), findsOneWidget);
      expect(find.text('Ползающий малыш'), findsOneWidget);
      expect(find.text('Тедди подрос!'), findsOneWidget);
      expect(find.text('Первые игрушки'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('growth-hooray')));
      await tester.pump();
      expect(d.phase, GrowthPhase.closing);
      await run(tester, d, 0.4);
      expect(d.phase, GrowthPhase.idle);
      expect(find.byKey(const ValueKey('growth-overlay')), findsNothing);
      d.dispose();
    });

    testWidgets('касание пропускает сцену: сразу новый вид и карточка', (
      tester,
    ) async {
      final d = await pumpOverlay(tester);
      await tester.tap(find.byKey(const ValueKey('start')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(d.lookStage, BearStage.newborn);
      // поглаживание мишка ждёт: касание ловит сцена, не комната
      await tester.tapAt(const Offset(200, 120));
      await tester.pump();
      expect(d.phase, GrowthPhase.card);
      expect(d.lookStage, BearStage.crawling);
      // вспышки после пропуска нет, свет и движения гаснут до нуля
      final flashes = await run(tester, d, 2.0);
      expect(flashCount(flashes), 0);
      expect(d.glow, 0);
      expect(d.wash, 0);
      expect(d.scale, 1);
      expect(d.shift, Offset.zero);
      expect(find.byKey(const ValueKey('growth-card')), findsOneWidget);
      // касание мимо карточки закрывает её
      await tester.tapAt(const Offset(200, 120));
      await tester.pump();
      expect(d.phase, GrowthPhase.closing);
      await run(tester, d, 0.4);
      expect(d.phase, GrowthPhase.idle);
      d.dispose();
    });

    testWidgets('«уменьшить движение»: без вспышки, смена вида и карточка', (
      tester,
    ) async {
      final d = await pumpOverlay(tester, reduced: true);
      await tester.tap(find.byKey(const ValueKey('start')));
      await tester.pump();
      expect(d.reduced, isTrue);
      // вид — сразу новый (смена затуханием)
      expect(d.lookStage, BearStage.crawling);
      final flashes = <double>[];
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(microseconds: 16667));
        flashes.add(d.flash);
        expect(d.wash, 0);
        expect(d.glow, 0);
        expect(d.scale, 1);
        expect(d.shift, Offset.zero);
      }
      expect(flashes.every((f) => f == 0), isTrue);
      expect(d.phase, GrowthPhase.card);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('growth-card')), findsOneWidget);
      d.close();
      await run(tester, d, 0.4);
      d.dispose();
    });

    testWidgets('пропущено несколько стадий — одна общая карточка', (
      tester,
    ) async {
      final d = await pumpOverlay(tester, steps: [s12, s23, s34]);
      await tester.tap(find.byKey(const ValueKey('start')));
      await tester.pump();
      expect(d.steps, [s12, s23, s34]);
      final flashes = await run(tester, d, 3 * GrowthDirector.stepLength + 0.5);
      expect(flashCount(flashes), 3);
      expect(d.phase, GrowthPhase.card);
      expect(find.byKey(const ValueKey('growth-card')), findsOneWidget);
      expect(find.text('Подрастающий'), findsOneWidget);
      // всё, что открылось по пути
      for (final line in [
        'Первые игрушки',
        'Ходьба',
        'Открываются все механики',
      ]) {
        expect(find.text(line), findsOneWidget, reason: line);
      }
      d.close();
      await run(tester, d, 0.4);
      d.dispose();
    });

    testWidgets('карточка: рост и монеты — только когда известны', (
      tester,
    ) async {
      final d = await pumpOverlay(tester, heightCm: 18.4, coins: 40);
      await tester.tap(find.byKey(const ValueKey('start')));
      await tester.pump();
      d.skip();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Рост: 18,4 см'), findsOneWidget);
      expect(find.text('Подарок: 40 монет'), findsOneWidget);
      d.close();
      await run(tester, d, 0.4);
      d.dispose();

      final bare = await pumpOverlay(tester);
      await tester.tap(find.byKey(const ValueKey('start')));
      await tester.pump();
      bare.skip();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Рост:'), findsNothing);
      expect(find.textContaining('Подарок:'), findsNothing);
      bare.close();
      await run(tester, bare, 0.4);
      bare.dispose();
    });
  });
}
