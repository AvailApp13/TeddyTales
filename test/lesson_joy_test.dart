import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart' show kOverKpShown;
import 'package:teddy_tales/widgets/growth_scene.dart';
import 'package:teddy_tales/widgets/lesson_joy.dart';

/// «Восторг» на каждый верный ответ урока (U-33, проверка 06.12, третий
/// круг): ответ, пришедший, пока прежняя радость идёт, не теряется, а
/// ждёт её конца; клип не перезапускается посреди радости; за одну
/// радость в очереди — одна; очередь снимается, когда урок закрыт или
/// мишка занят другим.
///
/// Четвёртый круг проверки: радость начинается не в самом касании, а после
/// ближайшего кадра — долгий кадр с ответом не съедает вход клипа (голова
/// и рот прыгали).
void main() {
  const length = Duration(seconds: 3);
  const spare = Duration(milliseconds: 100);

  /// Кадр приложения в тестах — 20 мс (концы радостей и очереди кратны 20,
  /// поэтому времена начала точные).
  const frameTime = Duration(milliseconds: 20);

  /// Когда (мс от начала) начиналась каждая радость.
  late List<int> starts;
  late bool ours;
  late LessonJoy joy;
  late DateTime t0;

  /// Что ждёт ближайшего кадра.
  late List<VoidCallback> afterFrame;

  void setUpJoy() {
    starts = [];
    ours = true;
    afterFrame = [];
    t0 = clock.now();
    joy = LessonJoy(
      length: length,
      spare: spare,
      start: () => starts.add(clock.now().difference(t0).inMilliseconds),
      nextFrame: afterFrame.add,
      stillOurs: () => ours,
    );
  }

  /// Кадр нарисован — выполняется то, что его ждало.
  void frame() {
    final due = [...afterFrame];
    afterFrame.clear();
    for (final run in due) {
      run();
    }
  }

  /// Время идёт кадрами: таймеры, потом кадр, и так каждые 20 мс.
  void run(FakeAsync async, int ms) {
    for (var t = 0; t < ms; t += frameTime.inMilliseconds) {
      async.elapse(frameTime);
      frame();
    }
  }

  test('длина радости урока — длина клипа радости: «Восторг» со сверх КП, '
      'иначе №2 «Смех»', () {
    // заказчик 11.12 (`docs/over-kp.md`): «Восторг» — сверх КП
    expect(GrowthDirector.joyLength, kOverKpShown ? 3.0 : 4.2);
    expect(GrowthDirector.laughLength, 4.2);
  });

  test(
    'первый верный ответ — радость после ближайшего кадра, не в касании',
    () {
      fakeAsync((async) {
        setUpJoy();
        joy.correct();
        // в самом касании клип не начинается: кадр с ответом бывает долгим
        expect(starts, isEmpty);
        expect(joy.starting, isTrue);
        expect(joy.queued, isFalse);
        // долгий кадр (на стенде 0,1–0,37 с) — радость начинается после него
        async.elapse(const Duration(milliseconds: 370));
        expect(starts, isEmpty, reason: 'кадр ещё не нарисован');
        frame();
        expect(starts, [370]);
        expect(joy.starting, isFalse);
      });
    },
  );

  for (final gapMs in [1300, 2000, 2800]) {
    test('второй верный через ${gapMs / 1000} с — радость после конца '
        'первой, без перезапуска посреди клипа', () {
      fakeAsync((async) {
        setUpJoy();
        joy.correct();
        run(async, gapMs);
        expect(starts, [20]);
        joy.correct();
        // посреди первой радости вторая не начинается
        expect(starts, [20]);
        expect(joy.queued, isTrue);
        // первая началась в 20 мс — вторая в 20 + 3100
        run(async, 3120 - gapMs - 20);
        expect(starts, [20], reason: 'за кадр до конца первой — ещё ждёт');
        run(async, 20);
        expect(starts, [20, 3120]);
        expect(joy.queued, isFalse);
        // больше ничего не играет
        run(async, 10000);
        expect(starts, [20, 3120]);
      });
    });
  }

  test('ответ после конца радости — новая после ближайшего кадра', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 3200);
      joy.correct();
      expect(starts, [20]);
      run(async, 20);
      expect(starts, [20, 3220]);
      expect(joy.queued, isFalse);
    });
  });

  test('несколько ответов за одну радость — в очереди одна', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 1300);
      joy.correct();
      run(async, 1300);
      joy.correct();
      run(async, 20000);
      expect(starts, [20, 3120]);
    });
  });

  test('ответ во время отложенной радости — ждёт уже её конца', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 2000);
      joy.correct(); // в очередь, начнётся в 3,12 с
      run(async, 1500); // 3,5 с
      joy.correct(); // вторая идёт с 3,12 — в очередь до 6,22 с
      run(async, 20000);
      expect(starts, [20, 3120, 6220]);
    });
  });

  test('второй ответ, пока первая ждёт кадра, — в очередь точно за ней', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 5));
      joy.correct(); // первая ещё не началась
      expect(joy.queued, isTrue);
      run(async, 20); // кадр в 25 мс
      expect(starts, [25]);
      // очередь отсчитана от настоящего начала первой: 25 + 3100
      run(async, 3080);
      expect(starts, [25], reason: 'в 3105 мс первая ещё доигрывает');
      run(async, 20);
      expect(starts, [25, 3125]);
      run(async, 10000);
      expect(starts, [25, 3125]);
    });
  });

  test('урок закрыт (drop) — отложенная радость не играет', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 2000);
      joy.correct();
      joy.drop();
      expect(joy.queued, isFalse);
      run(async, 10000);
      expect(starts, [20]);
    });
  });

  test('урок закрыт, пока радость ждёт кадра, — она не начинается', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      joy.correct();
      joy.drop();
      expect(joy.starting, isFalse);
      expect(joy.queued, isFalse);
      run(async, 10000);
      expect(starts, isEmpty);
      // следующий урок — снова как обычно
      joy.correct();
      run(async, 20);
      expect(starts, [10020]);
    });
  });

  test('после drop идущая радость по-прежнему не перезапускается', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 1000);
      joy.drop();
      run(async, 500);
      joy.correct(); // первая ещё идёт — ждёт её конца
      expect(starts, [20]);
      run(async, 10000);
      expect(starts, [20, 3120]);
    });
  });

  test('лицо мишка взял кто-то другой — отложенная не начинается', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 2000);
      joy.correct();
      ours = false; // другая эмоция или сцена роста
      run(async, 10000);
      expect(starts, [20]);
      expect(joy.queued, isFalse);
    });
  });

  test('лицо взяли в последний кадр перед началом — не начинается', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 2000);
      joy.correct(); // в очередь до 3120 мс
      run(async, 1100); // 3100: ещё не начиналась
      async.elapse(frameTime); // 3120: очередь подошла, ждёт кадра
      expect(starts, [20]);
      expect(joy.starting, isTrue);
      ours = false; // в этот кадр мишку взял кто-то другой
      frame();
      run(async, 10000);
      expect(starts, [20]);
    });
  });

  test('dispose снимает очередь', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      run(async, 2800);
      joy.correct();
      joy.dispose();
      run(async, 10000);
      expect(starts, [20]);
    });
  });

  testWidgets('в приложении радость начинается после нарисованного кадра', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    var started = 0;
    final joy = LessonJoy(
      length: length,
      start: () => started++,
      nextFrame: (run) {
        WidgetsBinding.instance
          ..addPostFrameCallback((_) => run())
          ..ensureVisualUpdate();
      },
    );
    joy.correct();
    expect(started, 0, reason: 'в касании клип не начинается');
    await tester.pump(const Duration(milliseconds: 16));
    expect(started, 1);
    // ещё ответ посреди радости — в очередь, не сейчас
    joy.correct();
    await tester.pump(const Duration(milliseconds: 16));
    expect(started, 1);
    expect(joy.queued, isTrue);
    joy.dispose();
  });

  group('покой мишка на время урока (LessonStill)', () {
    test('при открытии листа не держим — мишка мог как раз начать своё', () {
      final still = LessonStill();
      still.bearDone(); // доиграл ещё до урока
      still.open();
      expect(still.hold, isFalse);
      still.dispose();
    });

    test('доиграл, пока урок открыт, — держим; закрыли урок — отпускаем', () {
      final still = LessonStill();
      var changes = 0;
      still.addListener(() => changes++);
      still.open();
      still.bearDone();
      expect(still.hold, isTrue);
      still.bearDone(); // ещё раз — без лишних перестроек
      expect(changes, 1);
      still.close();
      expect(still.hold, isFalse);
      expect(changes, 2);
      // без урока доигранное ничего не держит
      still.bearDone();
      expect(still.hold, isFalse);
      still.dispose();
    });

    test('началась радость урока — держим с этого мгновения', () {
      final still = LessonStill();
      still.joyStarted(); // урок закрыт — не держим
      expect(still.hold, isFalse);
      still.open();
      expect(still.hold, isFalse);
      still.joyStarted();
      expect(still.hold, isTrue);
      still.close();
      expect(still.hold, isFalse);
      still.dispose();
    });

    test('как в главном экране: первая радость урока включает покой', () {
      fakeAsync((async) {
        final still = LessonStill()..open();
        final frames = <VoidCallback>[];
        final holdAtStart = <bool>[];
        final joy = LessonJoy(
          length: length,
          start: () {
            // своё движение мишка обрывает только сама радость; задержка
            // включается после — когда идёт уже наш клип
            holdAtStart.add(still.hold);
            still.joyStarted();
          },
          nextFrame: frames.add,
        );
        joy.correct();
        expect(still.hold, isFalse, reason: 'до кадра радость не начата');
        for (final run in [...frames]) {
          run();
        }
        expect(holdAtStart, [false]);
        expect(still.hold, isTrue);
        joy.dispose();
        still.dispose();
      });
    });
  });
}
