import 'dart:math' as math;
import 'dart:ui';

import 'bath_layers.dart';

/// «В туалет» — мальчик стадий 3–5 в ванной (заказчик 16.12, п. 29
/// `docs/plan-2026-12-12.md`; вариант «облачко», макет `29-4-toilet-cloud.jpg`:
/// «Да, делай»). Сверх ТЗ (туалета в ТЗ нет, U-26) — решение заказчика, как
/// горшок малышу (п. 26). Девочке — после утверждения мальчика.
///
/// Унитаз — прежний нарисованный ([bathFrontToilet]), крышка закрыта и не
/// перерисовывается: мишка (картинка из листа 01.12, сидит боком, ухо как у
/// рига) садится на крышку, а облачко пара, как при смене подгузника,
/// закрывает его **от пояса вниз** вместе с крышкой и местом посадки — зазора
/// и «двух слоёв» не видно (заказчик: «хитрость»).
///
/// Слои — `tool/bath3d/toilet_sit.py`: тело (от шеи вниз) и голова (выше шеи,
/// в полосе шеи тает), одно место в кадре 941 × 1672; голова наклоняется
/// вокруг [neck]. Сценка — около 3,4 с ([length]).
abstract final class BathToilet {
  static const String bodyAsset =
      'assets/rooms/bath3d/toilet_sit_boy_body.webp';
  static const String headAsset =
      'assets/rooms/bath3d/toilet_sit_boy_head.webp';

  /// Место картинки мишка на унитазе, доли кадра.
  static const Rect rect = Rect.fromLTWH(
    0.674469,
    0.329451,
    0.324270,
    0.358970,
  );

  /// Опора наклона головы, доли картинки.
  static const Offset neck = Offset(0.4606, 0.5373);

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

  /// Слой мишка на унитазе (для проверок и пред-загрузки).
  static const BathLayer body = BathLayer(bodyAsset, rect);
  static const BathLayer head = BathLayer(headAsset, rect);
}
