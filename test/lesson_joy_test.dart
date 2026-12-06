import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/widgets/growth_scene.dart';
import 'package:teddy_tales/widgets/lesson_joy.dart';

/// «Восторг» на каждый верный ответ урока (U-33, проверка 06.12, третий
/// круг): ответ, пришедший, пока прежняя радость идёт, не теряется, а
/// ждёт её конца; клип не перезапускается посреди радости; за одну
/// радость в очереди — одна; очередь снимается, когда урок закрыт или
/// мишка занят другим.
void main() {
  const length = Duration(seconds: 3);
  const spare = Duration(milliseconds: 100);

  /// Когда (мс от начала) начиналась каждая радость.
  late List<int> starts;
  late bool ours;
  late LessonJoy joy;
  late DateTime t0;

  void setUpJoy() {
    starts = [];
    ours = true;
    t0 = clock.now();
    joy = LessonJoy(
      length: length,
      spare: spare,
      start: () => starts.add(clock.now().difference(t0).inMilliseconds),
      stillOurs: () => ours,
    );
  }

  test('длина радости урока — длина клипа «Восторг»', () {
    expect(GrowthDirector.joyLength, 3.0);
  });

  test('первый верный ответ — радость сразу', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      expect(starts, [0]);
      expect(joy.queued, isFalse);
    });
  });

  for (final gapMs in [1300, 2000, 2800]) {
    test('второй верный через ${gapMs / 1000} с — радость после конца '
        'первой, без перезапуска посреди клипа', () {
      fakeAsync((async) {
        setUpJoy();
        joy.correct();
        async.elapse(Duration(milliseconds: gapMs));
        joy.correct();
        // посреди первой радости вторая не начинается
        expect(starts, [0]);
        expect(joy.queued, isTrue);
        async.elapse(length + spare - Duration(milliseconds: gapMs + 1));
        expect(starts, [0], reason: 'за 1 мс до конца первой — ещё ждёт');
        async.elapse(const Duration(milliseconds: 1));
        expect(starts, [0, 3100]);
        expect(joy.queued, isFalse);
        // больше ничего не играет
        async.elapse(const Duration(seconds: 10));
        expect(starts, [0, 3100]);
      });
    });
  }

  test('ответ после конца радости — новая сразу', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 3200));
      joy.correct();
      expect(starts, [0, 3200]);
      expect(joy.queued, isFalse);
    });
  });

  test('несколько ответов за одну радость — в очереди одна', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 1300));
      joy.correct();
      async.elapse(const Duration(milliseconds: 1300));
      joy.correct();
      async.elapse(const Duration(seconds: 20));
      expect(starts, [0, 3100]);
    });
  });

  test('ответ во время отложенной радости — ждёт уже её конца', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 2000));
      joy.correct(); // в очередь, начнётся в 3,1 с
      async.elapse(const Duration(milliseconds: 1500)); // 3,5 с
      joy.correct(); // вторая идёт с 3,1 — в очередь до 6,2 с
      async.elapse(const Duration(seconds: 20));
      expect(starts, [0, 3100, 6200]);
    });
  });

  test('урок закрыт (drop) — отложенная радость не играет', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 2000));
      joy.correct();
      joy.drop();
      expect(joy.queued, isFalse);
      async.elapse(const Duration(seconds: 10));
      expect(starts, [0]);
    });
  });

  test('после drop идущая радость по-прежнему не перезапускается', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 1000));
      joy.drop();
      async.elapse(const Duration(milliseconds: 500));
      joy.correct(); // первая ещё идёт — ждёт её конца
      expect(starts, [0]);
      async.elapse(const Duration(seconds: 10));
      expect(starts, [0, 3100]);
    });
  });

  test('лицо мишка взял кто-то другой — отложенная не начинается', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 2000));
      joy.correct();
      ours = false; // другая эмоция или сцена роста
      async.elapse(const Duration(seconds: 10));
      expect(starts, [0]);
      expect(joy.queued, isFalse);
    });
  });

  test('dispose снимает очередь', () {
    fakeAsync((async) {
      setUpJoy();
      joy.correct();
      async.elapse(const Duration(milliseconds: 2800));
      joy.correct();
      joy.dispose();
      async.elapse(const Duration(seconds: 10));
      expect(starts, [0]);
    });
  });
}
