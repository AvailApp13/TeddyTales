import 'dart:math' as math;

import 'bear_rig_spec.dart';

/// Что Rive-мишка сам начинает в тишине.
enum BearIdlePick {
  /// Разбивка покоя (ТЗ `idle_bonus_1…6`).
  bonus,

  /// Эмоция «сам по себе» по состоянию (заказчик 27.09).
  spont,
}

/// Два отсчёта тишины Rive-мишка (`_TrialPainter` в `rive_bear_trial.dart`):
/// разбивки покоя и эмоции «сам по себе» (`docs/rive-bear.md`,
/// «Разнообразие покоя» и «Живой мишка»). Что именно показать, выбирает
/// сам мишка — здесь только когда.
///
/// - Разбивка ждёт паузу по характеру ([bonusRange]); всё, что мишка
///   показывает, — касание, ласка, эмоция, своя разбивка, — начинает её
///   отсчёт заново.
/// - Эмоция «сам по себе» ждёт 40–90 с тишины ([spontRange], спокойный —
///   ×[calmSlow]). Касание, ласка, эмоция по кнопке или событию, сон и
///   смена настроения начинают отсчёт заново. Свои разбивки идут своим
///   чередом, но не поверх: пока разбивка играет, отсчёт эмоции стоит, а
///   не сбрасывается. До 29.11 сбрасывался — а разбивка приходит раньше
///   40 с, и эмоции «сам по себе» не наступали никогда (аудит 29.11,
///   `docs/alive/raw/audit-dvizhenie-iz-prilozheniya.md`, раздел 3).
class BearIdleSchedule {
  BearIdleSchedule([math.Random? random]) : _random = random ?? math.Random();

  /// Пауза между разбивками покоя, секунды: от и до.
  static const Map<BearTrait, (double, double)> bonusRange = {
    BearTrait.active: (10, 20),
    BearTrait.curious: (12, 25),
    BearTrait.affectionate: (15, 30),
    BearTrait.calm: (25, 40),
    BearTrait.independent: (20, 35),
    BearTrait.reserved: (25, 45),
  };

  /// Пауза эмоции «сам по себе», секунды тишины: от и до.
  static const (double, double) spontRange = (40, 90);

  /// Спокойный показывает эмоции реже всех.
  static const double calmSlow = 1.6;

  final math.Random _random;
  double? _bonusWait;
  double? _spontWait;

  /// Прошло [dt] секунд. [busy] — мишка сейчас что-то показывает или его
  /// трогают; [own] — это его же разбивка или эмоция «сам по себе», начатая
  /// отсюда; [settling] — петля настроения ещё перетекает в новую.
  /// [babyRange] — малыш стадии 2 (`BabyIdle`): пауза разбивок своя, не по
  /// характеру, и эмоции «сам по себе» у спокойного не реже (характер в
  /// покое на стадиях 1–2 не виден).
  /// Возвращает, что пора начать, или null.
  BearIdlePick? step(
    double dt, {
    required BearTrait trait,
    required bool busy,
    bool own = false,
    bool settling = false,
    (double, double)? babyRange,
  }) {
    BearIdlePick? pick;
    if (busy) {
      _bonusWait = null;
    } else {
      final (lo, hi) = babyRange ?? bonusRange[trait] ?? (15.0, 30.0);
      final wait = (_bonusWait ??= lo + _random.nextDouble() * (hi - lo)) - dt;
      _bonusWait = wait;
      if (wait <= 0) {
        _bonusWait = null;
        pick = BearIdlePick.bonus;
      }
    }
    // трогают, играет чужое, перетекает настроение — отсчёт заново
    if ((busy && !own) || settling) {
      _spontWait = null;
      return pick;
    }
    // своя разбивка играет или только что началась — отсчёт стоит
    if (busy || pick != null) return pick;
    final (lo, hi) = spontRange;
    final slow = babyRange == null && trait == BearTrait.calm ? calmSlow : 1.0;
    final wait =
        (_spontWait ??= (lo + _random.nextDouble() * (hi - lo)) * slow) - dt;
    _spontWait = wait;
    if (wait > 0) return null;
    _spontWait = null;
    return BearIdlePick.spont;
  }
}
