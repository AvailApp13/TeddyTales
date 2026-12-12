import 'dart:math' as math;

/// Глаза и наклон к пальцу — законы без рантайма Rive, чтобы их проверяли
/// тесты (разбор эмоций 11.12, общие правки О3 и О7).
///
/// О3 «Моргание не поверх закрытого глаза». Моргание покоя (`idle_life`)
/// рисуется внутри обёртки бусины: если выражение уже закрыло глаз (дужки
/// смеха, черта сна, щёлочка тяжёлого века), черта моргания мигала поверх
/// него «волоском» и «царапиной». Насколько выражение закрыло глаз,
/// показывает датчик `es_<сторона>` (кость, её y: 0 — открыт, 1 — закрыт,
/// сборка `tool/rive/face_v2.py`, `eye_state`). Решение принимается в
/// начале моргания и держится до его конца: моргание не обрывается на
/// середине и не начинается с середины.
class EyeBlinkGate {
  /// Глаз открыт меньше чем на 60 % — моргание покоя над ним не рисуется.
  static const double closedAt = 0.4;

  /// Моргание идёт, пока опускание бусины к черте (`e_bead_<s>_idle`, y)
  /// больше этого, px артборда.
  static const double blinkAt = 0.05;

  bool _blinking = false;
  bool _mute = false;

  /// Кадр: [closed] — датчик глаза после всех смешиваний, [drop] —
  /// опускание бусины морганием покоя. Возвращает, гасить ли моргание
  /// в этом кадре (клип `eye_still_<s>` поверх всего).
  bool step({required double closed, required double drop}) {
    final blinking = drop > blinkAt;
    if (blinking && !_blinking) _mute = closed > closedAt;
    if (!blinking) _mute = false;
    _blinking = blinking;
    return _mute;
  }

  void reset() {
    _blinking = false;
    _mute = false;
  }
}

/// О7 «Наклон к пальцу без кувырка». Голова тянется к пальцу пружиной
/// (частота [omega] рад/с, без перелёта). Считалась одним шагом Эйлера на
/// кадр — при кадре длиннее ~0,12 с пружина раскачивалась: три кадра по
/// 0,15 с после «Гладим» (подвис телефон) — голова кувыркалась, капюшон
/// рвался. Теперь как у остальных пружин (`_Spring.step`): всего не больше
/// 0,1 с за кадр, внутри шагами по 1/120 с; наклон не дальше
/// ±1,5 · [maxLean].
(double lean, double velocity) petLeanStep({
  required double lean,
  required double velocity,
  required double aim,
  required double dt,
  required double maxLean,
  double omega = 7,
}) {
  var x = lean;
  var v = velocity;
  var left = math.min(dt, 0.1);
  final limit = 1.5 * maxLean;
  while (left > 0) {
    final h = math.min(left, 1 / 120);
    final acc = omega * omega * (aim * maxLean - x) - 2 * omega * v;
    v += acc * h;
    x = (x + v * h).clamp(-limit, limit);
    left -= h;
  }
  return (x, v);
}
