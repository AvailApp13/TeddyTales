import 'dart:math' as math;

/// Поднятые лапки мальчика (`docs/paws/plan.md`, п. 1.1, 2.4, 2.6, 2.8, Р6;
/// этап А2): что приложение ставит руке в каждом кадре по её углу θ.
///
/// θ — подъём руки от покоя в градусах (п. 1.1): (поворот `b_arm_*1` −
/// покой) + (поворот `e_arm_*1` − покой), у правой по экрану руки — со
/// знаком минус. Клипы лапок (`paw_up_*`, `arm_sweep_test`) ключуют только
/// кости; форму рукава, бок, отворот капюшона и угол кофты по факту угла
/// ставит [ArmResolver] — прерванный клип или смесь не покажут их «не на
/// своём угле».
///
/// Законы — те же, что у сборки (`tool/paws/arm_clips.py`,
/// `tool/paws/arm_keys.py`, `tool/paws/checks.py`); таблица
/// `test/fixtures/arm_ladder.json` (`arm_clips.py --fixture`) сверяет их
/// тестами с обеих сторон: поменялся закон в сборке — тест напомнит.
///
/// Утверждённые клипы поворачивают руку не больше чем на 2,9° (с дыханием —
/// 3,1°), ниже 3,5° [ArmResolver] не пишет ничего: прежний вид не меняется.

/// Мёртвая зона, градусы: предел бока `SIDE_CAP` = 0,08 рад ≈ 4,58°. Ниже —
/// ни лестницы, ни бока (бок, как и раньше, ведут сами клипы).
const double kArmDeadDeg = 0.08 * 180 / math.pi;

/// Позы лестницы (п. 2.4): клипы `aop_<s>_<поза>`; 110 — форма P100,
/// повёрнутая с рукой.
const List<int> kArmPoses = [30, 55, 80, 100, 110];

/// С этого угла виден нижний слой капюшона, а не отворот (п. 2.6, θ_s).
const double kArmFlapDeg = 15;

/// Угол кофты `shirt_fill_<s>` проявляется от 3,5° до 4,5° (п. 2.8.4),
/// «хвост» рукава `sleeve_tail_<s>` — наоборот.
const double kArmFillOnDeg = 3.5;
const double kArmFillFullDeg = 4.5;

/// Бок (п. 2.4): до 0,08 рад идёт за рукой, к 8° плавно возвращается в покой.
const double kArmSideCap = 0.08;
const double kArmSideBackDeg = 8;

double _smooth(double u) {
  final t = u.clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Лестница по углу: клипы `aop_<s>_<суффикс>` и сила, по порядку —
/// `apply(aop_k, 1)`, `apply(aop_k+1, t)`; ниже мёртвой зоны — пусто.
/// Покой → P30 — линейно от мёртвой зоны (как `arm_keys.ladder`), дальше
/// линейно между соседними позами, выше 110° — P110.
List<(String, double)> armLadder(double thetaDeg) {
  if (thetaDeg < kArmDeadDeg) return const [];
  final first = kArmPoses.first;
  if (thetaDeg < first) {
    return [
      ('rest', 1.0),
      ('$first', (thetaDeg - kArmDeadDeg) / (first - kArmDeadDeg)),
    ];
  }
  for (var i = 0; i + 1 < kArmPoses.length; i++) {
    final a = kArmPoses[i];
    final b = kArmPoses[i + 1];
    if (thetaDeg < b) return [('$a', 1.0), ('$b', (thetaDeg - a) / (b - a))];
  }
  return [('${kArmPoses.last}', 1.0)];
}

/// Прозрачность угла кофты (п. 2.8.4): 0 до 3,5°, 1 с 4,5°, между — smoothstep.
double armFill(double thetaDeg) =>
    _smooth((thetaDeg - kArmFillOnDeg) / (kArmFillFullDeg - kArmFillOnDeg));

/// Виден нижний слой капюшона (рука перед капюшоном), а не отворот.
bool armFlapUp(double thetaDeg) => thetaDeg >= kArmFlapDeg;

/// Поворот бока в мире (рад) при подъёме θ (рад), без плечевого ритма:
/// до 0,08 рад — θ, дальше плавно назад к 0 на 8° (`checks.side_law` + ритм).
double armSideBase(double thetaRad) {
  if (thetaRad <= kArmSideCap) return thetaRad;
  final back = kArmSideBackDeg * math.pi / 180;
  final t = ((thetaRad - kArmSideCap) / (back - kArmSideCap)).clamp(0.0, 1.0);
  return kArmSideCap * (1 - t * t * (3 - 2 * t));
}

/// Запись в кость бока `e_side_<s>`: поворот (null — не трогать, его
/// ведёт клип) и начало кости в системе ключицы.
class ArmSideWrite {
  const ArmSideWrite({
    required this.rotation,
    required this.x,
    required this.y,
  });

  final double? rotation;
  final double x;
  final double y;
}

/// Что сделать с рукой за кадр.
class ArmStep {
  const ArmStep({this.ladder = const [], this.side, this.flapUp, this.fill});

  /// Клипы лестницы `aop_<s>_<суффикс>` и сила, по порядку.
  final List<(String, double)> ladder;

  /// Бок; null — не трогать.
  final ArmSideWrite? side;

  /// Переключить отворот: true — нижний слой (`aop_<s>_low`), false —
  /// отворот (`aop_<s>_flap`); null — как есть.
  final bool? flapUp;

  /// Новая прозрачность угла кофты (`aop_<s>_tail` на 1, затем
  /// `aop_<s>_fill` с этой силой); null — как есть.
  final double? fill;

  /// Ничего не пишет.
  bool get isEmpty =>
      ladder.isEmpty && side == null && flapUp == null && fill == null;
}

/// Одна рука: по θ и подъёму ключицы — что записать в этом кадре.
///
/// Пишет только то, что изменилось: в файле по умолчанию отворот виден, угол
/// кофты погашен, рукав в покое, — и пока рука ниже 3,5° (все утверждённые
/// клипы), не пишет ничего. Ниже мёртвой зоны бок не трогает никогда: его
/// ведут клипы (петли характера бок не ключуют — запись бока в них сдвигала
/// кофту, fix_boy 30.11). Когда рука опускается ниже мёртвой зоны, один раз
/// возвращает рукав в покой (`aop_<s>_rest`) и начало кости бока — поворот
/// бока к этому времени уже ставит клип.
class ArmResolver {
  ArmResolver({
    required this.sign,
    required this.sideRotation,
    required this.sideX,
    required this.sideY,
  });

  /// 1 — левая по экрану рука (`_l`), −1 — правая.
  final double sign;

  /// Покой кости бока `e_side_<s>` из файла.
  final double sideRotation;
  final double sideX;
  final double sideY;

  bool _on = false;
  bool _flapUp = false;
  double _fill = 0;

  /// Рука выше мёртвой зоны (лестница и бок пишутся).
  bool get active => _on;

  /// [thetaDeg] — θ руки; [clavOffset] — поворот `e_clav_<s>` от покоя, рад
  /// (плечевой ритм клипа): бок держится в мире, подъём ключицы из него
  /// вычитается, начало кости бока поворачивается обратно.
  ArmStep step(double thetaDeg, double clavOffset) {
    var ladder = armLadder(thetaDeg);
    ArmSideWrite? side;
    if (ladder.isNotEmpty) {
      _on = true;
      final c = math.cos(-clavOffset);
      final s = math.sin(-clavOffset);
      side = ArmSideWrite(
        rotation:
            sideRotation +
            sign * armSideBase(thetaDeg * math.pi / 180) -
            clavOffset,
        x: c * sideX - s * sideY,
        y: s * sideX + c * sideY,
      );
    } else if (_on) {
      _on = false;
      ladder = const [('rest', 1.0)];
      side = ArmSideWrite(rotation: null, x: sideX, y: sideY);
    }
    bool? flap;
    final up = armFlapUp(thetaDeg);
    if (up != _flapUp) {
      _flapUp = up;
      flap = up;
    }
    double? fill;
    final f = armFill(thetaDeg);
    if (f != _fill) {
      _fill = f;
      fill = f;
    }
    return ArmStep(ladder: ladder, side: side, flapUp: flap, fill: fill);
  }
}
