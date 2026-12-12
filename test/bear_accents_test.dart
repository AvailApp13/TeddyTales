import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rive/rive.dart' show Artboard, File;
import 'package:teddy_tales/bear/bear_accents.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_file_cache.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/widgets/growth_scene.dart';
import 'package:teddy_tales/widgets/lesson_joy.dart';

class _FakeFile extends Fake implements File {
  @override
  Artboard? artboard(String name, {bool frameOrigin = true}) => null;

  @override
  Artboard? defaultArtboard({bool frameOrigin = true}) => null;

  @override
  void dispose() {}
}

/// Сигналы «обрадуйся» и «удивись» (КП 4.8) — видимому мишке (заказчик
/// 12.12: «Начинай делать»). До 12.12 они уходили в риг старого файла
/// `bear_main.riv`, которого не было на экране; файл убран из сборки.
void main() {
  group('Какой сигнал что играет', () {
    test('«обрадуйся» — №2 «Смех», «удивись» — №3 «Удивление», оба по КП', () {
      expect(BearAccent.happy.face, BearFace.laugh);
      expect(BearAccent.surprise.face, BearFace.surprised);
      // номер плитки ленты — index + 1, подписи — как в ленте
      expect(BearAccent.happy.face.index + 1, 2);
      expect(BearAccent.happy.face.label, 'Смех');
      expect(BearAccent.surprise.face.index + 1, 3);
      expect(BearAccent.surprise.face.label, 'Удивление');
      for (final accent in BearAccent.values) {
        expect(accent.face.isOverKp, isFalse, reason: accent.name);
        expect(accent.face.kpStandIn(), accent.face, reason: accent.name);
        // свой клип в риге — лицо и тело играет сам клип
        expect(accent.face.clip, isNotNull, reason: accent.name);
      }
    });

    test('длина «Смеха» — та же, что у радости урока и роста', () {
      expect(GrowthDirector.laughLength, 4.2);
    });

    test('акцент несут только «обрадуйся» и «удивись»', () {
      expect(BearAccent.ofTrigger(BearRigSpec.trgEmoHappy), BearAccent.happy);
      expect(
        BearAccent.ofTrigger(BearRigSpec.trgEmoSurprise),
        BearAccent.surprise,
      );
      // уход и рост мишка показывает своими сценами; огорчение и любовь
      // игра не подаёт
      for (final trigger in [
        BearRigSpec.trgEat,
        BearRigSpec.trgWash,
        BearRigSpec.trgSleep,
        BearRigSpec.trgWake,
        BearRigSpec.trgPlay,
        BearRigSpec.trgPet,
        BearRigSpec.trgStageUp,
        BearRigSpec.trgEmoSad,
        BearRigSpec.trgEmoLove,
      ]) {
        expect(BearAccent.ofTrigger(trigger), isNull, reason: trigger);
      }
    });
  });

  group('Сигналы контроллера доходят до главного экрана', () {
    late List<BearAccent> got;
    late BearController bear;

    setUp(() {
      got = [];
      bear = BearController(
        initialState: const BearState(
          stage: BearStage.growing,
          stats: BearCareStats(),
        ),
      )..attachRig(BearAccentSink(got.add));
    });

    tearDown(() => bear.dispose());

    test('showHappy и showSurprise — акценты, остальное — нет', () {
      bear
        ..showHappy()
        ..showSurprise()
        ..showSad()
        ..showLove()
        ..feedBear()
        ..washBear()
        ..putToSleep()
        ..wakeBear()
        ..playWithBear()
        ..petBear()
        ..growUp();
      expect(got, [BearAccent.happy, BearAccent.surprise]);
    });

    test('пройден уровень обучения (completeLevel) — «обрадуйся»', () {
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 12, 1)),
      );
      addTearDown(game.dispose);
      game.completeLevel('count', 0);
      expect(got, [BearAccent.happy]);
      // повтор пройденного уровня — монет нет, радость есть
      game.completeLevel('count', 0);
      expect(got, [BearAccent.happy, BearAccent.happy]);
    });

    test('мишка ушёл с экрана — сигналы никуда не идут', () {
      bear
        ..detachRig()
        ..showHappy();
      expect(got, isEmpty);
    });
  });

  group('Очередь акцента', () {
    late List<BearAccent> started;
    late List<VoidCallback> afterFrame;
    late bool ready;
    late BearAccentQueue queue;

    setUp(() {
      started = [];
      afterFrame = [];
      ready = true;
      queue = BearAccentQueue(
        ready: () => ready,
        start: started.add,
        nextFrame: afterFrame.add,
      );
    });

    void frame() {
      final due = [...afterFrame];
      afterFrame.clear();
      for (final run in due) {
        run();
      }
    }

    test('мишка свободен — акцент после ближайшего кадра, не в сигнале', () {
      fakeAsync((async) {
        queue.signal(BearAccent.happy);
        expect(started, isEmpty);
        frame();
        expect(started, [BearAccent.happy]);
        expect(queue.pending, isNull);
        // второй кадр ничего не добавляет
        frame();
        expect(started, hasLength(1));
      });
    });

    test('мишка занят — акцент ждёт и начинается, когда тот доиграл', () {
      fakeAsync((async) {
        ready = false;
        queue.signal(BearAccent.surprise);
        frame();
        async.elapse(const Duration(seconds: 3));
        queue.poke();
        frame();
        expect(started, isEmpty, reason: 'поверх идущей эмоции не начинается');
        expect(queue.pending, BearAccent.surprise);
        ready = true; // доиграл (RiveBearTrial.onDone)
        queue.poke();
        expect(started, isEmpty);
        frame();
        expect(started, [BearAccent.surprise]);
      });
    });

    test('за кадр мишка занялся своим — акцент ждёт дальше, а не '
        'перебивает', () {
      fakeAsync((async) {
        queue.signal(BearAccent.happy);
        ready = false; // в этом кадре началась разбивка покоя
        frame();
        expect(started, isEmpty);
        expect(queue.pending, BearAccent.happy);
        ready = true;
        queue.poke();
        frame();
        expect(started, [BearAccent.happy]);
      });
    });

    test('несколько проверок за кадр — акцент один', () {
      fakeAsync((async) {
        queue
          ..signal(BearAccent.happy)
          ..poke()
          ..poke();
        frame();
        expect(started, [BearAccent.happy]);
      });
    });

    test('в очереди один — новый сигнал заменяет прежний', () {
      fakeAsync((async) {
        ready = false;
        queue
          ..signal(BearAccent.happy)
          ..signal(BearAccent.surprise);
        ready = true;
        queue.poke();
        frame();
        expect(started, [BearAccent.surprise]);
      });
    });

    test('не дождался 10 с — снимается: радость не к месту', () {
      fakeAsync((async) {
        ready = false;
        queue.signal(BearAccent.happy);
        async.elapse(const Duration(seconds: 9));
        expect(queue.pending, BearAccent.happy);
        async.elapse(const Duration(seconds: 1, milliseconds: 1));
        expect(queue.pending, isNull);
        ready = true;
        queue.poke();
        frame();
        expect(started, isEmpty);
      });
    });

    test('сцена началась — ждущий акцент снимается, и тот, что ждал кадра, '
        'тоже', () {
      fakeAsync((async) {
        queue.signal(BearAccent.happy);
        queue.drop(); // сцена роста
        frame();
        expect(started, isEmpty);
        expect(queue.pending, isNull);
        // после снятия новый сигнал работает как обычно
        queue.signal(BearAccent.surprise);
        frame();
        expect(started, [BearAccent.surprise]);
      });
    });
  });

  group('Радость урока и «обрадуйся» уровня', () {
    const length = Duration(milliseconds: 4200);
    late List<int> starts;
    late List<VoidCallback> afterFrame;
    late LessonJoy joy;
    late DateTime t0;

    void setUpJoy() {
      starts = [];
      afterFrame = [];
      t0 = clock.now();
      joy = LessonJoy(
        length: length,
        start: () => starts.add(clock.now().difference(t0).inMilliseconds),
        nextFrame: afterFrame.add,
      );
    }

    void frame() {
      final due = [...afterFrame];
      afterFrame.clear();
      for (final run in due) {
        run();
      }
    }

    test('последний верный ответ уровня: «Смех» один, а не два подряд', () {
      fakeAsync((async) {
        setUpJoy();
        // верный ответ — радость ждёт кадра; следом completeLevel → «обрадуйся»
        joy.correct();
        expect(joy.active, isTrue);
        joy.cheer();
        frame();
        async.elapse(const Duration(seconds: 10));
        frame();
        expect(starts, [0], reason: 'радость ответа и есть радость уровня');
      });
    });

    test('радость ещё идёт — «обрадуйся» ею и исполнен', () {
      fakeAsync((async) {
        setUpJoy();
        joy.correct();
        frame();
        async.elapse(const Duration(seconds: 2));
        expect(joy.active, isTrue);
        joy.cheer();
        async.elapse(const Duration(seconds: 10));
        frame();
        expect(starts, [0]);
      });
    });

    test('радости нет (взрослая мини-игра) — «обрадуйся» её начинает', () {
      fakeAsync((async) {
        setUpJoy();
        expect(joy.active, isFalse);
        joy.cheer();
        expect(starts, isEmpty, reason: 'после ближайшего кадра');
        frame();
        expect(starts, [0]);
        // радость доиграла — снова свободно; новая — после запаса на
        // последний кадр прежней (0,1 с), как у верных ответов
        async.elapse(length);
        expect(joy.active, isFalse);
        joy.cheer();
        frame();
        expect(starts, [0]);
        async.elapse(const Duration(milliseconds: 100));
        frame();
        expect(starts, [0, 4300]);
      });
    });
  });

  group('Мишка сообщает, что занят', () {
    test('cue: занят, пока занят хоть один мишка; слушателей не будит', () {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      var heard = 0;
      cue.addListener(() => heard++);
      final a = Object();
      final b = Object();
      expect(cue.bearBusy, isFalse);
      cue.reportBusy(a, true);
      cue.reportBusy(b, true);
      cue.reportBusy(a, false);
      expect(cue.bearBusy, isTrue);
      cue.reportBusy(b, false);
      expect(cue.bearBusy, isFalse);
      expect(heard, 0, reason: 'иначе мишки сыграли бы прежнюю эмоцию заново');
    });

    test('мишка начал эмоцию — занят сразу, а не с ближайшего кадра', () {
      final probe = bearPainterProbe();
      addTearDown(probe.dispose);
      final reports = <bool>[];
      probe.onBusy = reports.add;
      probe.play(BearFace.laugh);
      expect(reports, [true]);
      expect(probe.busyReported, isTrue);
      // повтор не сообщается
      probe.play(BearFace.surprised);
      expect(reports, [true]);
    });

    group('RiveBearTrial', () {
      late RiveFileCache<File> saved;

      setUp(() {
        saved = bearFiles;
        bearFiles = RiveFileCache<File>(
          load: (asset) async => _FakeFile(),
          free: (f) => f.dispose(),
        );
      });

      tearDown(() => bearFiles = saved);

      testWidgets('эмоция по cue — мишка занят; ушёл с экрана — свободен', (
        tester,
      ) async {
        final cue = BearFaceCue();
        addTearDown(cue.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: SizedBox(
              width: 400,
              height: 400,
              child: RiveBearTrial(cue: cue),
            ),
          ),
        );
        await tester.pump();
        expect(cue.bearBusy, isFalse);
        cue.show(BearFace.laugh);
        expect(cue.bearBusy, isTrue);
        await tester.pumpWidget(const SizedBox());
        expect(cue.bearBusy, isFalse);
      });

      testWidgets('спящий мишка эмоцию не играет и не занят', (tester) async {
        final cue = BearFaceCue();
        addTearDown(cue.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: SizedBox(
              width: 400,
              height: 400,
              child: RiveBearTrial(cue: cue, asleep: true),
            ),
          ),
        );
        await tester.pump();
        cue.show(BearFace.surprised);
        expect(cue.bearBusy, isFalse);
        await tester.pumpWidget(const SizedBox());
      });
    });
  });
}
