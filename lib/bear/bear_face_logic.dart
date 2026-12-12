import 'dart:math' as math;

/// Глаза и наклон к пальцу — законы без рантайма Rive, чтобы их проверяли
/// тесты (разбор эмоций 11.12, общие правки О3 и О7; листы для Ирины
/// 12.12 — А1, А2, Г).
///
/// О3 «Моргание не поверх закрытого глаза». Моргание покоя (`idle_life`)
/// рисуется внутри обёртки бусины: если выражение уже закрыло глаз (дужки
/// смеха, черта сна, щёлочка тяжёлого века), черта моргания мигала поверх
/// него «волоском» и «царапиной». Насколько выражение закрыло глаз,
/// показывает датчик `es_<сторона>` (кость, её y: 0 — открыт, 1 — закрыт,
/// сборка `tool/rive/face_v2.py`, `eye_state`). Решение принимается в
/// начале моргания и держится до его конца: моргание не обрывается на
/// середине и не начинается с середины.
///
/// Листы для Ирины 12.12:
/// - А1 «серая бусина на краях движений»: под клипом с лицом (эмоция,
///   разбивка покоя, реакция, «Гладим») моргание покоя гасится целиком —
///   клип моргает сам. Раньше клип сам ключовал узлы моргания покоя, и
///   приложение смешивало их с морганием силой края клипа — прозрачности
///   смешивались линейно, глаз на 1–3 кадра становился серой бусиной.
/// - А2 «волосок вместо глаза»: решение — по петле до клипа и по итогу
///   смеси (что больше), а не только по итогу (на краях клипа датчик
///   умножен на силу края и не доходил до порога), и по высоте обёртки
///   бусины (прищур «Встряхнулась», сонная щёлочка: черта моргания внутри
///   сплющенной обёртки становилась волоском).
/// - двойное моргание `idle_life` решается дважды: конец моргания — когда
///   бусина снова видна (датчик моргания `eb_<сторона>` ≥ 0,5), а не когда
///   она вернулась на место; второе моргание начинается, когда опускание
///   бусины снова растёт.
class EyeBlinkGate {
  /// Глаз открыт меньше чем на 60 % — моргание покоя над ним не рисуется.
  static const double closedAt = 0.4;

  /// Обёртка бусины ниже 60 % своей высоты — прищур: черта моргания в ней
  /// сплющилась бы в волосок.
  static const double squintAt = 0.6;

  /// Моргание идёт, пока опускание бусины к черте (`e_bead_<s>_idle`, y)
  /// больше этого, px артборда.
  static const double blinkAt = 0.05;

  /// Бусина моргания погасла под чертой (датчик `eb_<s>` — её прозрачность).
  static const double shutAt = 0.5;

  /// Опускание бусины снова выросло на столько от низшей точки — второе
  /// моргание двойного, px.
  static const double againAt = 0.25;

  /// Гасить ли моргание покоя, которое начинается сейчас: [faceClip] —
  /// играет клип с лицом; [closedLoop] — датчик глаза по петле настроения
  /// до клипа, [closedNow] — после всех смешиваний; [height] — высота
  /// обёртки бусины, доля покоя.
  static bool muteFor({
    required bool faceClip,
    required double closedLoop,
    required double closedNow,
    required double height,
  }) =>
      faceClip ||
      math.max(closedLoop, closedNow) > closedAt ||
      height < squintAt;

  _BlinkPhase _phase = _BlinkPhase.none;
  bool _mute = false;
  double _low = 0;

  /// Кадр: [mute] — гасить ли моргание, если оно начинается сейчас
  /// ([muteFor]); [drop] — опускание бусины морганием покоя; [bead] —
  /// прозрачность бусины моргания (датчик `eb_<s>`). Возвращает, гасить ли
  /// моргание в этом кадре (клип `eye_still_<s>` поверх всего).
  bool step({required bool mute, required double drop, required double bead}) {
    if (drop <= blinkAt) {
      _phase = _BlinkPhase.none;
      _mute = false;
      return false;
    }
    switch (_phase) {
      case _BlinkPhase.none:
        _phase = _BlinkPhase.closing;
        _mute = mute;
      case _BlinkPhase.closing:
        break;
      case _BlinkPhase.shut:
        if (bead >= shutAt) {
          _phase = _BlinkPhase.open;
          _low = drop;
        }
      case _BlinkPhase.open:
        if (drop < _low) {
          _low = drop;
        } else if (drop > _low + againAt) {
          _phase = _BlinkPhase.closing;
          _mute = mute;
        }
    }
    if (_phase == _BlinkPhase.closing && bead < shutAt) {
      _phase = _BlinkPhase.shut;
    }
    return _mute;
  }

  void reset() {
    _phase = _BlinkPhase.none;
    _mute = false;
  }
}

enum _BlinkPhase { none, closing, shut, open }

/// Вид глаза для сравнения (Г, листы для Ирины 12.12): датчик закрытости
/// `es_<s>`, высота и сдвиг вниз обёртки бусины `e_bead_<s>`.
class EyeLook {
  const EyeLook({
    required this.closed,
    required this.height,
    required this.drop,
  });

  final double closed;
  final double height;
  final double drop;

  /// Высота бусины в покое, px артборда (`rebuild_rig.BEAD_H`): сдвиг на
  /// неё — как бусина целиком.
  static const double beadHeight = 17;

  /// Насколько глаз отличается от [other]: наибольшее из закрытости,
  /// высоты (доли) и сдвига (в высотах бусины).
  double differenceTo(EyeLook other) => math.max(
    (closed - other.closed).abs(),
    math.max(
      (height - other.height).abs(),
      (drop - other.drop).abs() / beadHeight,
    ),
  );
}

/// Отклонение двух глаз от покоя — наибольшее из двух.
double eyesDifference(List<EyeLook> a, List<EyeLook> b) {
  var d = 0.0;
  for (var i = 0; i < math.min(a.length, b.length); i++) {
    d = math.max(d, a[i].differenceTo(b[i]));
  }
  return d;
}

/// Г «проснулся на миг» (листы для Ирины 12.12): клип с лицом возвращает
/// глаза в покой ОБЫЧНОГО настроения (круглая бусина) заметно раньше
/// своего конца. Где глаза петли не как в покое (сонное, грустное…),
/// глаза на 0,3–0,4 с распахивались круглыми и снова сужались.
///
/// [fromEnd] — отклонение глаз клипа от его последнего кадра (покоя) в
/// моменты duration, duration − step, duration − 2·step, … Возвращает
/// (начало, конец) возвращения глаз в покой: конец — последний момент, где
/// глаза ещё не в покое; начало — откуда отклонение к концу только
/// убывает. null — глаза клипа всё время как в покое.
(double, double)? eyesReturn(
  List<double> fromEnd,
  double duration,
  double step, {
  double eps = 0.02,
  double rise = 1e-3,
}) {
  var i = 0;
  while (i < fromEnd.length && fromEnd[i] < eps) {
    i++;
  }
  if (i >= fromEnd.length) return null;
  final end = math.max(0.0, duration - i * step);
  var top = fromEnd[i];
  var at = i;
  while (at + 1 < fromEnd.length && fromEnd[at + 1] > top + rise) {
    at++;
    top = fromEnd[at];
  }
  return (math.max(0.0, duration - at * step), end);
}

/// Окно раннего выхода клипа (Г): клип гаснет с [lead] с до того, как его
/// глаза начинают возвращаться к покою ([eyesBack]), и погас через [after]
/// с после — глаза идут из выражения клипа прямо в глаза петли, а не через
/// круглые глаза покоя. null — обычный выход клипа ([normalOut] с до
/// конца) начинается не позже, раннего не нужно; или глаза возвращаются
/// раньше последней [maxTail] с клипа — дальше клип долго идёт с глазами
/// покоя по замыслу («Прислушался» смотрит распахнутыми, «Смакует»,
/// «Любовь»), обрезать его на середине нельзя.
(double, double)? earlyExitWindow({
  required double eyesBack,
  required double duration,
  required double normalOut,
  double lead = 0.3,
  double after = 0.1,
  double maxTail = 1.0,
}) {
  if (duration - eyesBack > maxTail) return null;
  final end = math.min(duration, eyesBack + after);
  final start = math.max(0.0, end - lead - after);
  if (start >= duration - normalOut) return null;
  return (start, end);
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
