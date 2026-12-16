import 'dart:math' as math;
import 'dart:ui';

import '../bear/bear_rig_spec.dart' show BearSkin;

/// Картинка мишка на унитазе одного героя: слои тела и головы
/// (`tool/bath3d/toilet_sit.py`) и замеры по ней, px слоя.
class ToiletSit {
  const ToiletSit({
    required this.bodyAsset,
    required this.headAsset,
    required this.size,
    required this.seat,
    required this.eyeY,
    required this.hemY,
    required this.neck,
  });

  final String bodyAsset;
  final String headAsset;

  /// Размер слоя.
  final Size size;

  /// Сиденье: низ шорт (юбки) у крышки.
  final Offset seat;

  /// Глаз — по нему размер (вместе с [ToiletSit.seat]).
  final double eyeY;

  /// Низ кофты — пояс: по нему облачко.
  final double hemY;

  /// Опора наклона головы, доли слоя.
  final Offset neck;
}

/// Где мишка на унитазе: место слоя на сцене и на сколько px кадра облачко
/// ниже, чем сложены [BathToilet.lobes].
typedef ToiletPlace = ({Rect rect, double cloudDy});

/// «В туалет» — «ребёнок» стадий 3–5 в ванной: мальчик (заказчик 16.12, п. 29
/// `docs/plan-2026-12-12.md`; вариант «облачко», макет `29-4-toilet-cloud.jpg`:
/// «Да, делай») и девочка (п. 34, «Делай», вариант 1). Сверх ТЗ (туалета в ТЗ
/// нет, U-26) — решение заказчика, как горшок малышу (п. 26).
///
/// Унитаз — прежний нарисованный (`bathFrontToilet`), крышка закрыта и не
/// перерисовывается: мишка (картинка сидя боком) садится на крышку, а облачко
/// пара, как при смене подгузника, закрывает его **от пояса вниз** вместе с
/// крышкой и местом посадки — зазора и «двух слоёв» не видно (заказчик:
/// «хитрость»).
///
/// Мишка на унитазе — тот же, что стоял на коврике (п. 32, заказчик 16.12,
/// лист `32-1-toilet-match-mock.jpg`): цвет меха, капюшона, шорт — как у
/// рига; ухо мальчика — ухо рига в объёме, повёрнутое на 90° (лист
/// `32-5-ear-3d.jpg`); размер — от стоящего ×[depth] (унитаз дальше
/// коврика), растёт со стадией; сидит глубже на лишнее «глаза → сиденье»
/// против рига, облачко — ниже на столько же, на сколько ниже пояс
/// ([place]). Сценка — около 3,4 с ([length]).
abstract final class BathToilet {
  /// Мальчик: лист ElevenLabs 01.12, цвет и ухо — по ригу
  /// (`tool/bath3d/toilet_sit_fix.py`).
  static const ToiletSit boy = ToiletSit(
    bodyAsset: 'assets/rooms/bath3d/toilet_sit_boy_body.webp',
    headAsset: 'assets/rooms/bath3d/toilet_sit_boy_head.webp',
    size: Size(545, 1072),
    seat: Offset(306, 1063),
    eyeY: 442,
    hemY: 911,
    neck: Offset(0.4606, 0.5373),
  );

  /// Девочка: генерация 16.12, вариант 1, цвет по её ригу
  /// (`tool/bath3d/toilet_sit_girl.py`); уши — её, как на фото.
  static const ToiletSit girl = ToiletSit(
    bodyAsset: 'assets/rooms/bath3d/toilet_sit_girl_body.webp',
    headAsset: 'assets/rooms/bath3d/toilet_sit_girl_head.webp',
    size: Size(690, 880),
    seat: Offset(449, 870),
    eyeY: 262,
    hemY: 675,
    neck: Offset(0.5507, 0.4477),
  );

  static ToiletSit of(BearSkin hero) => hero == BearSkin.girl ? girl : boy;

  /// px картинки на px рига — у обеих картинок один (у мальчика «верх
  /// капюшона — глаза»: 375 px рига = 438 px картинки).
  static const double perRig = 438 / 375;

  /// Унитаз дальше коврика: по камере ванной сидящий — ×0,92 стоящего.
  static const double depth = 0.92;

  /// «Глаза → сиденье» у рига: глаза 417, промежность 830 (px артборда).
  static const double rigEyeToSeat = 413;

  /// Место посадки — верх крышки, px кадра 941 × 1672.
  static const Offset lid = Offset(806, 1146);

  /// Пояс, под который сложены [lobes], px кадра (мальчик до п. 32).
  static const double waistAt = 1060.9;

  /// Где сидит мишок [sit]: размер — от коробки стоящего [stand] (артборд
  /// 1024 вписан по высоте) ×[depth]; сиденье — на крышке, глубже на
  /// лишнее «глаза → сиденье»; справа — не за край сцены шириной
  /// [sceneWidth]. [frame] — кадр ванной на сцене.
  static ToiletPlace place(
    ToiletSit sit, {
    required Rect stand,
    required Rect frame,
    required double sceneWidth,
  }) {
    final rig = stand.height / 1024;
    final s = rig * depth / perRig;
    final f = frame.width / 941;
    final deeper = math.max(
      0.0,
      (sit.seat.dy - sit.eyeY) * s - rigEyeToSeat * rig * depth,
    );
    final right = (sit.size.width - sit.seat.dx) * s;
    final seatX = math.min(frame.left + lid.dx * f, sceneWidth - right);
    final seatY = frame.top + lid.dy * f + deeper;
    final rect = Rect.fromLTWH(
      seatX - sit.seat.dx * s,
      seatY - sit.seat.dy * s,
      sit.size.width * s,
      sit.size.height * s,
    );
    // облачко — у пояса, но низ сидящего всегда в нём (плотная середина
    // нижнего ряда — на 1211 px кадра)
    final waist = (seatY - (sit.seat.dy - sit.hemY) * s - frame.top) / f;
    final bottom = (seatY - frame.top) / f;
    final dy = math.max(waist - waistAt, bottom + 20 - 1211);
    return (rect: rect, cloudDy: dy);
  }

  /// Наибольший наклон головы, рад (−5°: к груди, вперёд по взгляду).
  static const double tilt = -5 * math.pi / 180;

  /// Облачко у унитаза: клубы (x, y, радиус), px кадра — три ряда от пояса
  /// мишка (≈1040) до низа сиденья (≈1195) и поперёк крышки; ниже унитаз
  /// виден. Середина и полуоси облака — для подъёма при «пыхе».
  static const List<(double, double, double)> lobes = [
    (644, 1082, 54),
    (690, 1087, 65),
    (757, 1091, 57),
    (794, 1084, 63),
    (858, 1090, 67),
    (908, 1094, 66),
    (634, 1143, 71),
    (691, 1139, 60),
    (729, 1143, 59),
    (778, 1145, 66),
    (825, 1148, 63),
    (863, 1149, 74),
    (915, 1147, 73),
    (678, 1187, 54),
    (740, 1189, 53),
    (792, 1184, 50),
    (863, 1184, 56),
    (913, 1184, 49),
  ];
  static const Offset cloudCentre = Offset(780, 1135);
  static const double cloudW = 150;
  static const double cloudH = 80;

  /// Сценка, мс:
  /// 1. 0–[vanishMs]: стоящий мишка тает в паре на своём месте;
  /// 2. [cloudInMs]–[cloudFullMs]: у унитаза нарастает облачко;
  /// 3. [sitInMs]–[sitFullMs]: в нём проявляется сидящий мишка;
  /// 4. сидит и дышит; голова наклоняется [tiltDownMs]–[tiltHoldMs] и
  ///    возвращается до [tiltBackMs]; гигиена — в [creditAt];
  /// 5. [puffAt]: облачко пыхает (растёт, всплывает), мишка на унитазе тает
  ///    за 0,3 с, облачко расходится к [length];
  /// 6. [standAt]: стоящий мишка проявляется на своём месте в паре (0,3 с).
  static const int vanishMs = 350;
  static const int cloudInMs = 150;
  static const int cloudFullMs = 450;
  static const int sitInMs = 350;
  static const int sitFullMs = 650;
  static const int tiltDownMs = 900;
  static const int tiltHoldMs = 1400;
  static const int tiltBackFromMs = 2000;
  static const int tiltBackMs = 2500;
  static const int creditAt = 1800;
  static const int puffAt = 2700;
  static const int standAt = 3000;
  static const int length = 3400;

  /// Дыхание сидящего: вытягивается от сиденья, раз в столько мс.
  static const int breathMs = 1600;
  static const double breath = 0.012;

  static double _ease(double t) {
    final u = t.clamp(0.0, 1.0);
    return u < 0.5 ? 2 * u * u : 1 - math.pow(-2 * u + 2, 2) / 2;
  }

  static double _ramp(double ms, int from, int to) =>
      _ease((ms - from) / (to - from));

  /// Видимость стоящего мишка в момент [ms]: тает, нет его, проявляется.
  static double standOpacity(double ms) {
    if (ms < vanishMs) return 1 - _ramp(ms, 0, vanishMs);
    if (ms < standAt) return 0;
    return _ramp(ms, standAt, standAt + 300);
  }

  /// Видимость мишка на унитазе.
  static double sitOpacity(double ms) {
    if (ms < sitInMs || ms >= puffAt + 300) return 0;
    if (ms < sitFullMs) return _ramp(ms, sitInMs, sitFullMs);
    if (ms < puffAt) return 1;
    return 1 - _ramp(ms, puffAt, puffAt + 300);
  }

  /// Наклон головы, рад.
  static double headTilt(double ms) {
    if (ms < tiltDownMs || ms >= tiltBackMs) return 0;
    if (ms < tiltHoldMs) return tilt * _ramp(ms, tiltDownMs, tiltHoldMs);
    if (ms < tiltBackFromMs) return tilt;
    return tilt * (1 - _ramp(ms, tiltBackFromMs, tiltBackMs));
  }

  /// Вытягивание от сиденья (доля роста): дышит, пока сидит.
  static double breathAt(double ms) =>
      breath * 0.5 * (1 - math.cos(2 * math.pi * ms / breathMs));

  /// Плотность облачка 0…1 и расход («пых») 0…1.
  static (double, double) cloudAt(double ms) {
    if (ms < cloudInMs || ms >= length) return (0, 0);
    final level = ms < puffAt + 250
        ? _ramp(ms, cloudInMs, cloudFullMs)
        : 1 - _ramp(ms, puffAt + 250, length);
    final spread = ms < puffAt ? 0.0 : _ramp(ms, puffAt, puffAt + 400);
    return (level, spread);
  }
}
