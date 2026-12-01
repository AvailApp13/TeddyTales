import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_life.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';

/// Мишка комнаты, как `RiveBearTrial`: слушает подсказки с момента
/// появления, прошлую подсказку не доигрывает.
class _RoomBear extends StatefulWidget {
  const _RoomBear({super.key, required this.cue, required this.heard});

  final BearFaceCue cue;
  final List<BearFace> heard;

  @override
  State<_RoomBear> createState() => _RoomBearState();
}

class _RoomBearState extends State<_RoomBear> {
  @override
  void initState() {
    super.initState();
    widget.cue.addListener(_onCue);
  }

  void _onCue() {
    final face = widget.cue.face;
    if (face != null) widget.heard.add(face);
  }

  @override
  void dispose() {
    widget.cue.removeListener(_onCue);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  const policy = BearLifePolicy();
  const hold = Duration(seconds: 30);
  BearCareStats stats({
    double food = 90,
    double sleep = 90,
    double hygiene = 90,
    double play = 90,
    double love = 90,
  }) => BearCareStats(
    food: food,
    hygiene: hygiene,
    sleep: sleep,
    play: play,
    love: love,
  );

  group('BearLifePolicy', () {
    test('нужда ниже 30, отпускает только выше 38', () {
      expect(
        policy.resolve(stats(food: 29), BearMood.normal, hold),
        BearMood.hungry,
      );
      expect(
        policy.resolve(stats(food: 34), BearMood.hungry, hold),
        BearMood.hungry,
      );
      // отпустило: среднее 79,8 — обычное, не радость
      expect(
        policy.resolve(stats(food: 39), BearMood.hungry, hold),
        BearMood.normal,
      );
      expect(
        policy.resolve(stats(food: 34), BearMood.normal, hold),
        BearMood.normal,
      );
    });

    test('самая острая нужда побеждает', () {
      expect(
        policy.resolve(stats(food: 25, sleep: 10), BearMood.hungry, hold),
        BearMood.sleepy,
      );
    });

    test('грусть и радость с гистерезисом', () {
      expect(
        policy.resolve(
          stats(food: 30, sleep: 30, hygiene: 30, play: 30, love: 30),
          BearMood.normal,
          hold,
        ),
        BearMood.sad,
      );
      expect(
        policy.resolve(
          stats(food: 45, sleep: 45, hygiene: 45, play: 45, love: 45),
          BearMood.sad,
          hold,
        ),
        BearMood.sad,
      );
      expect(
        policy.resolve(
          stats(food: 45, sleep: 45, hygiene: 45, play: 45, love: 45),
          BearMood.normal,
          hold,
        ),
        BearMood.normal,
      );
      expect(policy.resolve(stats(), BearMood.normal, hold), BearMood.happy);
      expect(
        policy.resolve(
          stats(food: 75, sleep: 75, hygiene: 75, play: 75, love: 75),
          BearMood.happy,
          hold,
        ),
        BearMood.happy,
      );
      expect(
        policy.resolve(
          stats(food: 70, sleep: 70, hygiene: 70, play: 70, love: 70),
          BearMood.happy,
          hold,
        ),
        BearMood.normal,
      );
    });

    test('состояние держится не меньше 20 с', () {
      expect(
        policy.resolve(
          stats(food: 10),
          BearMood.normal,
          const Duration(seconds: 5),
        ),
        BearMood.normal,
      );
    });
  });

  test('малышу «грязнулю» не показываем — только со стадии 3', () {
    const stats = BearCareStats(
      food: 90,
      hygiene: 10,
      sleep: 90,
      play: 90,
      love: 90,
    );
    expect(
      policy.resolve(
        stats,
        BearMood.normal,
        policy.minHold,
        stage: BearStage.newborn,
      ),
      isNot(BearMood.dirty),
    );
    expect(
      policy.resolve(
        stats,
        BearMood.normal,
        policy.minHold,
        stage: BearStage.growing,
      ),
      BearMood.dirty,
    );
  });

  // Аудит 29.11: «вошли» и «проснулся» терялись — экран сообщал о них до
  // перестройки, когда мишки новой комнаты ещё нет.
  group('BearLife — «вошли» и «проснулся» доходят до мишка комнаты', () {
    late BearController controller;
    late BearFaceCue cue;
    late BearLife life;

    setUp(() {
      // всё по 100 — радость: при входе улыбка, после сна без зевка
      controller = BearController(initialState: const BearState());
      cue = BearFaceCue();
      life = BearLife(controller: controller, cue: cue);
    });
    tearDown(() {
      life.dispose();
      cue.dispose();
      controller.dispose();
    });

    testWidgets('вошли в игровую — улыбается мишка игровой, не уходящий', (
      tester,
    ) async {
      final outgoing = <BearFace>[];
      final incoming = <BearFace>[];
      var nursery = false;
      late StateSetter setRoom;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            setRoom = setState;
            return nursery
                ? _RoomBear(
                    key: const ValueKey('nursery'),
                    cue: cue,
                    heard: incoming,
                  )
                : _RoomBear(
                    key: const ValueKey('bedroom'),
                    cue: cue,
                    heard: outgoing,
                  );
          },
        ),
      );
      expect(life.mood, BearMood.happy);

      // как `_showRoom` на главном экране: сначала жизнь узнаёт о
      // комнате, потом экран перестраивается
      life.present = true;
      setRoom(() => nursery = true);
      await tester.pump();

      expect(incoming, [BearFace.love]);
      expect(outgoing, isEmpty);
      expect(life.lastEvent, BearLifeEvent.entered);
    });

    testWidgets('проснулся — потягивается мишка, который появился', (
      tester,
    ) async {
      final heard = <BearFace>[];
      var awake = false;
      late StateSetter setAwake;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            setAwake = setState;
            // спит — в игровой мишки нет
            return awake ? _RoomBear(cue: cue, heard: heard) : const SizedBox();
          },
        ),
      );
      life
        ..asleep = true
        ..present = true;
      await tester.pump();
      // спящий при входе ничего не показывает
      expect(heard, isEmpty);

      // как `_onGame`: сон снят — жизнь узнаёт, потом экран перестраивается
      life.asleep = false;
      setAwake(() => awake = true);
      await tester.pump();

      expect(heard, [BearFace.bonusStretch]);
      expect(life.lastEvent, BearLifeEvent.woke);
    });

    testWidgets('ушли из комнаты в том же кадре — реакции нет', (tester) async {
      final heard = <BearFace>[];
      await tester.pumpWidget(_RoomBear(cue: cue, heard: heard));
      life
        ..present = true
        ..present = false;
      await tester.pump();
      expect(heard, isEmpty);
    });
  });

  // Аудит 29.11: второе движение цепочки шло через 3,8 с по настенным часам
  // и при медленной загрузке файла срезало первое. Теперь — по сигналу
  // мишка «доиграл» (`RiveBearTrial.onDone` → `BearLife.bearDone`).
  group('BearLife — второе движение по «доиграл»', () {
    late BearController controller;
    late BearFaceCue cue;
    late BearLife life;
    final heard = <BearFace>[];

    // среднее 58 — обычное состояние: при входе мишка ничего не показывает
    const calm = BearCareStats(
      food: 50,
      hygiene: 60,
      sleep: 60,
      play: 60,
      love: 60,
    );

    Future<void> enter(
      WidgetTester tester, {
      BearCareStats stats = calm,
      bool asleep = false,
      bool quiet = true,
    }) async {
      heard.clear();
      controller = BearController(initialState: BearState(stats: stats));
      cue = BearFaceCue();
      life = BearLife(controller: controller, cue: cue);
      addTearDown(() {
        life.dispose();
        cue.dispose();
        controller.dispose();
      });
      await tester.pumpWidget(_RoomBear(cue: cue, heard: heard));
      life
        ..asleep = asleep
        ..present = true;
      await tester.pump();
      // голодный при входе облизывается — такие тесты чистят список сами
      if (quiet) expect(heard, isEmpty);
    }

    void feed() =>
        controller.setStats(controller.state.stats.copyWith(food: 70));

    testWidgets('покормили — «Облизнулся» только когда доиграл «Угощение»', (
      tester,
    ) async {
      await enter(tester);
      feed();
      expect(heard, [BearFace.treat]);
      // прежние 3,8 с прошли — мишка ещё жуёт угощение, второго нет
      await tester.pump(const Duration(seconds: 5));
      expect(heard, [BearFace.treat]);

      life.bearDone();
      expect(heard, [BearFace.treat, BearFace.lick]);
      // «Облизнулся» доиграл — цепочка кончилась
      life.bearDone();
      expect(heard, [BearFace.treat, BearFace.lick]);
    });

    testWidgets('проснулся невыспавшимся — «Зевает» после «Потянулся»', (
      tester,
    ) async {
      // не выспался — сонный: при входе зевнул бы, поэтому входим спящим
      await enter(
        tester,
        stats: const BearCareStats(
          food: 60,
          hygiene: 60,
          sleep: 10,
          play: 60,
          love: 60,
        ),
        asleep: true,
      );
      life.asleep = false;
      await tester.pump();
      expect(heard, [BearFace.bonusStretch]);

      life.bearDone();
      expect(heard, [BearFace.bonusStretch, BearFace.yawn]);
    });

    testWidgets('выспался — после «Потянулся» ничего', (tester) async {
      await enter(tester);
      life.asleep = true;
      await tester.pump();
      life.asleep = false;
      await tester.pump();
      life.bearDone();
      expect(heard, [BearFace.bonusStretch]);
    });

    testWidgets('мишка так и не доиграл — второе снимается, не опаздывает', (
      tester,
    ) async {
      await enter(tester);
      feed();
      await tester.pump(const Duration(seconds: 21));
      life.bearDone();
      expect(heard, [BearFace.treat]);
    });

    testWidgets('ушли из комнаты — второго нет', (tester) async {
      await enter(tester);
      feed();
      life.present = false;
      life.bearDone();
      expect(heard, [BearFace.treat]);
    });

    testWidgets('новая реакция снимает недоигранную цепочку', (tester) async {
      await enter(tester);
      feed();
      // еда упала ниже 30 при вас — «Обиделся», облизываться уже не к месту
      controller.setStats(controller.state.stats.copyWith(food: 20));
      life.bearDone();
      expect(heard, [BearFace.treat, BearFace.upset]);
    });

    testWidgets('«доиграл» без цепочки — ничего', (tester) async {
      await enter(tester);
      life.bearDone();
      expect(heard, isEmpty);
    });

    // Малыш пьёт из бутылочки (`KitchenBaby`, 01.12): соска у рта, голову
    // ведёт кухня. «Полегчало» от выросшей «Еды» или зевок от ответа
    // сервера посреди кормления увели бы рот от соски.
    testWidgets('бутылочка: реакции на события ждут конца кормления', (
      tester,
    ) async {
      // голоден (еда 20), на кухне
      await enter(
        tester,
        stats: const BearCareStats(
          food: 20,
          hygiene: 60,
          sleep: 60,
          play: 60,
          love: 60,
        ),
        quiet: false,
      );
      heard.clear();
      life
        ..inKitchen = true
        ..feeding = true;
      // допил — «Еда» выросла выше порога отпускания (38): «полегчало»
      controller.feedBear(amount: 35);
      expect(heard, isEmpty, reason: 'голова занята бутылочкой');
      // ответ сервера посреди кормления перевёл «Сон» через порог
      controller.setStats(controller.state.stats.copyWith(sleep: 20));
      expect(heard, isEmpty, reason: 'зевок посреди кормления не нужен');
      // покой при этом считается как всегда
      await tester.pump(const Duration(seconds: 21));
      life.tick();
      expect(life.mood, isNot(BearMood.hungry));

      // кормление кончилось — события снова играются
      life.feeding = false;
      controller.setStats(controller.state.stats.copyWith(hygiene: 20));
      expect(heard, [BearFace.bonusShake]);
    });

    testWidgets('без бутылочки «полегчало» играется, как раньше', (
      tester,
    ) async {
      await enter(
        tester,
        stats: const BearCareStats(
          food: 20,
          hygiene: 60,
          sleep: 60,
          play: 60,
          love: 60,
        ),
        quiet: false,
      );
      heard.clear();
      life.inKitchen = true;
      controller.feedBear(amount: 35);
      expect(heard, [BearFace.love]);
    });
  });
}
