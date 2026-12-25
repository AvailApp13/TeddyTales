import 'dart:math' as math;
import 'dart:ui';

import '../bear/bear_rig_spec.dart';
import 'bath_layers.dart';

/// Горшок малышу стадии 2 в ванной (заказчик 16.12, п. 26
/// `docs/plan-2026-12-12.md`; раскадровка `26-1-potty-mock.jpg`, «стоит, а
/// не парит» — `26-3-potty-floor.jpg`). Сверх ТЗ — решение заказчика
/// (пожелания Ирины, №4).
///
/// Горшок — модель Blender в комнате ванной той же камерой и светом
/// (`tool/bath3d/potty.py`, паспорт — `docs/bath3d.md`, «Горшок»): голубой
/// мальчику, розовый девочке (не белый и не зелёный — Китай), спереди
/// кремовая мордочка мишки. Слой — горшок с тенью по следу дна, кадр
/// 941 × 1672; малыш на коврике стоит в одних и тех же px кадра на всех
/// экранах (0,653 px кадра на единицу рига), поэтому места — в долях кадра.
abstract final class BathPotty {
  static const BathLayer boy = BathLayer(
    'assets/rooms/bath3d/potty_boy.webp',
    Rect.fromLTWH(0.309245, 0.684809, 0.375133, 0.196770),
  );
  static const BathLayer girl = BathLayer(
    'assets/rooms/bath3d/potty_girl.webp',
    Rect.fromLTWH(0.309245, 0.684809, 0.375133, 0.196770),
  );

  static BathLayer of(BearSkin skin) => skin == BearSkin.girl ? girl : boy;

  /// Середина низа дна, px кадра: горшок растёт и уходит в пол вокруг неё —
  /// дно всё время на коврике.
  static const Offset base = Offset(466, 1455);

  /// Сиденье над низом дна при полном росте, px кадра: здесь лежат
  /// шортики малыша (чуть позади переднего края сиденья).
  static const double seatOverBase = 165;

  /// Низ шортиков малыша на коврике, px кадра (замер стенда ванной).
  static double crotch(BearSkin skin) => skin == BearSkin.girl ? 1393 : 1374;

  /// Насколько поднят малыш (px кадра), когда горшок вырос на [scale]:
  /// шортики ровно на сиденье, не выше; пока сиденье ниже них — малыш на
  /// коврике. Полный рост — мальчик 84, девочка 103.
  static double lift(double scale, BearSkin skin) =>
      math.max(0, crotch(skin) - (base.dy - seatOverBase * scale));

  /// Сценка, мс: горшок вырастает с отскоком (0–300 до 1,06, 300–500 — на
  /// место), «Прислушался» с [listenAt], искорки и «Смех» с [laughAt]
  /// (гигиена), уходит в пол [awayAt]–[length].
  static const int growMs = 300;
  static const int settleMs = 500;
  static const int listenAt = 500;
  static const int laughAt = 2500;
  static const int awayAt = 4000;
  static const int length = 4400;
  static const double overshoot = 1.06;

  /// Рост горшка в момент [ms] сценки.
  static double scaleAt(double ms) {
    if (ms <= 0 || ms >= length) return 0;
    if (ms < growMs) {
      final t = ms / growMs;
      return overshoot * (1 - math.pow(1 - t, 3).toDouble());
    }
    if (ms < settleMs) {
      final t = (ms - growMs) / (settleMs - growMs);
      final e = t < 0.5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
      return overshoot + (1 - overshoot) * e;
    }
    if (ms < awayAt) return 1;
    final t = (ms - awayAt) / (length - awayAt);
    return 1 - t * t * t;
  }
}
