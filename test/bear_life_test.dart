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
    const stats = BearCareStats(food: 90, hygiene: 10, sleep: 90, play: 90, love: 90);
    expect(
      policy.resolve(stats, BearMood.normal, policy.minHold, stage: BearStage.newborn),
      isNot(BearMood.dirty),
    );
    expect(
      policy.resolve(stats, BearMood.normal, policy.minHold, stage: BearStage.growing),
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
}
