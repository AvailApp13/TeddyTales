import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_idle_schedule.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';

/// Расписание тишины Rive-мишка: разбивки покоя и эмоции «сам по себе»
/// (`docs/rive-bear.md`, «Живой мишка»). Аудит 29.11: эмоции «сам по себе»
/// не приходили никогда — каждая разбивка сбрасывала их отсчёт, а пауза
/// разбивок короче 40 с.
void main() {
  const dt = 1 / 60;

  /// Мишку не трогают [minutes] минут; разбивка играет 2,4 с, эмоция 3 с.
  /// [pokeEvery] — раз в столько секунд его трогают (реакция 1 с).
  ({List<double> spont, int bonus}) simulate(
    BearTrait trait, {
    double minutes = 30,
    double? pokeEvery,
    int seed = 7,
  }) {
    final schedule = BearIdleSchedule(math.Random(seed));
    final spont = <double>[];
    var bonus = 0;
    var playing = 0.0;
    var own = false;
    var nextPoke = pokeEvery;
    for (var t = 0.0; t < minutes * 60; t += dt) {
      if (nextPoke != null && t >= nextPoke) {
        nextPoke += pokeEvery!;
        playing = 1;
        own = false;
      }
      final pick = schedule.step(
        dt,
        trait: trait,
        busy: playing > 0,
        own: playing > 0 && own,
      );
      switch (pick) {
        case BearIdlePick.bonus:
          bonus++;
          playing = 2.4;
          own = true;
        case BearIdlePick.spont:
          spont.add(t);
          playing = 3;
          own = true;
        case null:
          break;
      }
      if (playing > 0) playing -= dt;
    }
    return (spont: spont, bonus: bonus);
  }

  test('эмоции «сам по себе» приходят, хотя разбивки идут чаще 40 с', () {
    for (final trait in BearTrait.values) {
      final run = simulate(trait);
      // разбивки — своим чередом
      expect(run.bonus, greaterThan(30), reason: '$trait: разбивки');
      // эмоции — раз в 40–90 с тишины (спокойный — ×1,6): за 30 минут
      // заведомо больше восьми
      expect(run.spont.length, greaterThan(8), reason: '$trait: эмоции');
      // и не чаще, чем раз в 40 с
      for (var i = 1; i < run.spont.length; i++) {
        expect(
          run.spont[i] - run.spont[i - 1],
          greaterThanOrEqualTo(40),
          reason: '$trait: пауза между эмоциями',
        );
      }
    }
  });

  test('касание начинает отсчёт эмоции заново', () {
    // трогают каждые 30 с — 40 с тишины не набирается никогда
    for (final trait in BearTrait.values) {
      final run = simulate(trait, minutes: 10, pokeEvery: 30);
      expect(run.spont, isEmpty, reason: '$trait');
    }
  });

  test('разбивка ждёт паузу своего характера', () {
    for (final trait in BearTrait.values) {
      final (lo, hi) = BearIdleSchedule.bonusRange[trait]!;
      final schedule = BearIdleSchedule(math.Random(3));
      var quiet = 0.0;
      var playing = 0.0;
      for (var t = 0.0; t < 600; t += dt) {
        final busy = playing > 0;
        final pick = schedule.step(dt, trait: trait, busy: busy, own: busy);
        if (!busy) quiet += dt;
        if (pick == BearIdlePick.bonus) {
          expect(quiet, inInclusiveRange(lo - dt, hi + dt), reason: '$trait');
          quiet = 0;
          playing = 2.4;
        } else if (pick == BearIdlePick.spont) {
          quiet = 0;
          playing = 3;
        }
        if (playing > 0) playing -= dt;
      }
    }
  });
}
