import 'dart:math' as math;

import 'package:flutter/animation.dart' show Curves;

/// Поднятые лапки мальчика (`docs/paws/plan.md`, п. 1.1, 2.4, 2.6, 2.8, Р6;
/// этап А2): что приложение ставит руке в каждом кадре по её углу θ.
///
/// θ — подъём руки от покоя в градусах (п. 1.1): (поворот `b_arm_*1` −
/// покой) + (поворот `e_arm_*1` − покой), у правой по экрану руки — со
/// знаком минус. Клипы лапок (`paw_up_*`, `arm_sweep_test`, «Ура»
/// `paw_cheer_both`) ключуют только кости; форму рукава, бок, отворот
/// капюшона и угол кофты по факту угла ставит [ArmResolver], предел сгиба
/// локтя — [armElbowLimit]: прерванный клип или смесь не покажут их «не на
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

/// Локоть (замечание заказчика 02.12, `tool/paws/elbow.py`): сгибают кость
/// эмоции `e_arm_<s>3` и кости веера `e_fan_<s>1…5` (k/6 сгиба — вязка
/// поворачивается плавно, наружный локоть круглый). Сгиб — только когда рука
/// поднята выше [kArmElbowGateDeg]: у самого покоя рука прямая. Клипы сами
/// гнут локоть только выше; приложение ограничивает сгиб по θ на случай
/// смеси и гаснущего клипа ([armElbowLimit]) и ставит кости веера по
/// итоговому сгибу ([kArmFanLevels]).
const List<double> kArmElbowGateDeg = [9, 14];

/// Предел сгиба выше [kArmElbowGateDeg], градусы: вниз и к голове.
const List<double> kArmElbowLimitDeg = [-4, 80];

/// Уровней веера локтя: кость `e_fan_<s>k` (k = 1…5) поворачивается на k/6
/// сгиба `e_arm_<s>3`.
const int kArmFanLevels = 6;

/// Доля разрешённого сгиба локтя по θ: 0 до 9°, 1 с 14°, между — smoothstep.
double armElbowGate(double thetaDeg) => _smooth(
  (thetaDeg - kArmElbowGateDeg[0]) /
      (kArmElbowGateDeg[1] - kArmElbowGateDeg[0]),
);

/// Сгиб локтя [elbowDeg] (от покоя, «+» — к голове), ограниченный по θ
/// (`elbow.elbow_limit` сборки).
double armElbowLimit(double elbowDeg, double thetaDeg) {
  final g = armElbowGate(thetaDeg);
  return elbowDeg.clamp(kArmElbowLimitDeg[0] * g, kArmElbowLimitDeg[1] * g);
}

/// Деталь локтя видна, только пока локоть согнут: с |сгиба| 0,2° (целиком —
/// с 1°). Лестница держит её видимой, клип `aop_<s>_eoff` с силой
/// 1 − [armElbowShow] гасит (`elbow.show` сборки). Без сгиба рука — ровно
/// рукав сборки 230 (проверка 03.12).
const List<double> kArmElbowShowDeg = [0.2, 1.0];

/// Край среза рукава `elbow_cut_<s>` идёт к локтю с |сгиба| 1° до 2,5°
/// (клип `aop_<s>_cut`, `elbow.cut` сборки) — когда деталь уже видна целиком.
const List<double> kArmElbowCutDeg = [1.0, 2.5];

/// Деталь локтя видна по |сгибу| [bendDeg]: 0 до 0,2°, 1 с 1°, между —
/// smoothstep.
double armElbowShow(double bendDeg) => _smooth(
  (bendDeg.abs() - kArmElbowShowDeg[0]) /
      (kArmElbowShowDeg[1] - kArmElbowShowDeg[0]),
);

/// Сила клипа `aop_<s>_cut` по |сгибу| [bendDeg]: 0 до 1°, 1 с 2,5°, между
/// — smoothstep.
double armElbowCut(double bendDeg) => _smooth(
  (bendDeg.abs() - kArmElbowCutDeg[0]) /
      (kArmElbowCutDeg[1] - kArmElbowCutDeg[0]),
);

/// Прерванный клип лапок (касание, другая плитка, разбивка покоя, ласка,
/// сон) не сбрасывается в покой за кадр, а ещё [kPawFadeSeconds] играет
/// поверх нового клипа в момент перехвата, сила 1 → 0 (ease-out, решение
/// 30.11): лапка опускается плавно, пока начинается новое.
const double kPawFadeSeconds = 0.3;

/// Сила прерванного клипа лапок через [age] с после перехвата; 0 — всё.
double pawFadeMix(double age) {
  if (age <= 0) return 1;
  if (age >= kPawFadeSeconds) return 0;
  return 1 - Curves.easeOut.transform(age / kPawFadeSeconds);
}

/// Рука под прерванным клипом лапок в этом кадре (`_TrialPainter`): поворот
/// кости бока `e_side_<s>`, который поставили покой, петля и новый клип (в
/// начале кадра клип лапок вернул его в покой), и общая сила гаснущих
/// копий, двигающих эту руку. Начало кости бока клипы не ключуют — его
/// основа покой.
class ArmBase {
  const ArmBase({required this.sideRotation, required this.mix});

  final double sideRotation;
  final double mix;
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
  const ArmStep({
    this.ladder = const [],
    this.side,
    this.flapUp,
    this.fill,
    this.elbowOff = 0,
    this.elbowCut = 0,
  });

  /// Клипы лестницы `aop_<s>_<суффикс>` и сила, по порядку.
  final List<(String, double)> ladder;

  /// Сила клипа `aop_<s>_eoff` (деталь локтя погашена) — после лестницы;
  /// 0 — не применять (локоть согнут, деталь видна целиком).
  final double elbowOff;

  /// Сила клипа `aop_<s>_cut` (край среза рукава у локтя) — после
  /// лестницы; 0 — не применять (срез за манжетой, как ставит лестница).
  final double elbowCut;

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
///
/// Исключение — только пока гаснет прерванный клип лапок ([ArmBase]): бок
/// пишется при любом θ — закон бока по θ (ниже мёртвой зоны — θ, как у
/// клипов), смешанный с тем, что поставил новый клип, с силой гаснущего
/// клипа, — как смешал бы сам рантайм, будь закон ключами клипа. Бок не
/// прыгает ни на краю мёртвой зоны, ни на «горбе» закона (4,58–8°), который
/// гаснущая лапка проходит за кадр-два, ни когда клип погас. Утверждённые
/// клипы без поднятой лапки этого не видят.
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
  bool _faded = false;
  bool _flapUp = false;
  double _fill = 0;

  /// Рука выше мёртвой зоны (лестница и бок пишутся).
  bool get active => _on;

  /// [thetaDeg] — θ руки; [clavOffset] — поворот `e_clav_<s>` от покоя, рад
  /// (плечевой ритм клипа): бок держится в мире, подъём ключицы из него
  /// вычитается, начало кости бока поворачивается обратно. [fade] — рука
  /// до прерванного клипа лапок, пока он гаснет; иначе null. [bendDeg] —
  /// итоговый сгиб локтя (после [armElbowLimit]): деталь локтя и срез
  /// рукава пишутся вместе с лестницей, в том числе в кадр, когда рука ушла
  /// в покой (`aop_<s>_rest` держит деталь видимой — её гасит `aop_<s>_eoff`).
  ArmStep step(
    double thetaDeg,
    double clavOffset, {
    ArmBase? fade,
    double bendDeg = 0,
  }) {
    var ladder = armLadder(thetaDeg);
    ArmSideWrite? side;
    var usedFade = false;
    final c = math.cos(-clavOffset);
    final s = math.sin(-clavOffset);
    // бок по закону: `armSideBase` (до 0,08 рад — θ, дальше назад к покою
    // к 8°), подъём ключицы вычитается, начало кости повёрнуто обратно
    ArmSideWrite law(double base) => ArmSideWrite(
      rotation: sideRotation + sign * base - clavOffset,
      x: c * sideX - s * sideY,
      y: s * sideX + c * sideY,
    );
    final lawNow = law(armSideBase(thetaDeg * math.pi / 180));
    if (fade != null) {
      usedFade = true;
      final k = fade.mix;
      side = ArmSideWrite(
        rotation:
            fade.sideRotation + (lawNow.rotation! - fade.sideRotation) * k,
        x: sideX + (lawNow.x - sideX) * k,
        y: sideY + (lawNow.y - sideY) * k,
      );
    }
    if (ladder.isNotEmpty) {
      _on = true;
      side ??= lawNow;
    } else {
      if (side == null && _faded) {
        // клип погас: начало кости бока — в покой (поворот уже вернул клип)
        side = ArmSideWrite(rotation: null, x: sideX, y: sideY);
      }
      if (_on) {
        _on = false;
        ladder = const [('rest', 1.0)];
        side ??= ArmSideWrite(rotation: null, x: sideX, y: sideY);
      }
    }
    _faded = usedFade;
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
    return ArmStep(
      ladder: ladder,
      side: side,
      flapUp: flap,
      fill: fill,
      elbowOff: ladder.isNotEmpty ? 1 - armElbowShow(bendDeg) : 0,
      elbowCut: ladder.isNotEmpty ? armElbowCut(bendDeg) : 0,
    );
  }
}
