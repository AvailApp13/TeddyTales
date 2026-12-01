import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Тело малыша под головой Rive-мишка (заказчик 01.12: «бутылка с малышом
/// тоже нужна… создавать… анимировать»). Приём тот же, что на кухне и во
/// «Сне» (`docs/rive-bear.md`, «Мишка на кухне», «Сон»): голова — наш риг
/// без тела ([RiveBearTrial.headOnly]: всё лицо, мимика, моргание, дыхание),
/// под головой — вырезка тела малыша из утверждённого листа D (выбран №4,
/// `assets_src/rive/boy/refs/D/`): своя голова вырезки убрана, под
/// капюшоном — ровный край ткани, цвет кофты и меха подогнан под риг
/// (`tool/cut_baby_body.py`). Подробно — `docs/baby-stage.md`.
///
/// Все меры — в единицах артборда головы (1024 × 1024): сидя — прямо в
/// артборде; лёжа — артборд до поворота головы на [lieAngle] вокруг
/// [liePivot] (голова лежит макушкой влево, тело — вправо, как на листе).
/// Картинки скрипт кладёт ровно в эти рамки, поэтому числа здесь от
/// замеров рига не зависят: замеры меняют только сами картинки.
abstract final class BabyBody {
  static const String _dir = 'assets/rooms/nursery';
  static const String sitAsset = '$_dir/baby_sit.png';
  static const String sitShadowAsset = '$_dir/baby_sit_shadow.png';
  static const String lieAsset = '$_dir/baby_lie.png';
  static const String lieShadowAsset = '$_dir/baby_lie_shadow.png';

  static const List<String> assets = [
    sitAsset,
    sitShadowAsset,
    lieAsset,
    lieShadowAsset,
  ];

  /// Голова малыша — доля головы «ребёнка» в той же комнате (по ТЗ у
  /// малыша голова крупная относительно тела, сам он меньше). Доля одна во
  /// всех комнатах: при переходе он меняется ровно так же, как «ребёнок»
  /// (правило заказчика — размер от комнаты к комнате не прыгает).
  static const double headScale = 0.8;

  /// Линия стоп «ребёнка» в его артборде 1024: подошвы рига стоят на y 978
  /// (замер по кадрам 01.12), ниже до края артборда — пустая полоса. Малыш
  /// в игровой стоит на этой же линии, а не на краю артборда: иначе ступни
  /// сидящего оказывались на 19 pt ниже стоп «ребёнка» — под подписью
  /// ленты эмоций «листайте влево-вправо» (проверка 01.12).
  static const double childFeet = 978;

  // --- Сидит (стадия 2; и за кухонным столом) ------------------------------

  /// Рамка картинок сидящего (тело и тень) — артборд головы.
  static const Rect sitBox = Rect.fromLTRB(180, 430, 980, 1020);

  /// Линия пола сидящего (попа и пятки) — артборд y: от неё тело тянется
  /// на вдохе.
  static const double sitFloor = 938;

  /// Самый низ ступней сидящего — артборд y: в игровой он встаёт на линию
  /// стоп «ребёнка» ([childFeet]).
  static const double sitFeet = 941;

  /// Середина тела по x — артборд (ставится на вертикаль мишки комнаты).
  static const double sitCenterX = 526;

  /// Верх кофты под капюшоном — артборд y: от него до пола тело тянется
  /// на вдохе.
  static const double sitNeck = 565;

  // --- Лежит (стадия 1) ------------------------------------------------------

  /// Рамка картинок лежащего — артборд головы до поворота (ед. те же).
  static const Rect lieBox = Rect.fromLTRB(80, 150, 1300, 730);

  /// Поворот головы лёжа и точка, вокруг которой поворачивается: по линии
  /// глаз на листе (−86°, макушка влево).
  static const double lieAngle = -86.1 * math.pi / 180;
  static const Offset liePivot = Offset(512, 415);

  /// Бок на полу — y; края малыша по x (слева — макушка капюшона, справа
  /// — ножки; без тени) — для места в комнате.
  static const double lieFloor = 672;
  static const double lieLeft = 100;
  static const double lieRight = 1109;

  /// Лёжа малыш чуть дальше от нас, чем стоит «ребёнок» и сидит малыш
  /// (на листе D лежащий тоже дальше остальных): бок на полу выше линии
  /// стоп на столько (ед.). Место то же, что проверено по кадрам 01.12, —
  /// бок не уходит под подпись ленты эмоций.
  static const double lieBack = 31.5;

  /// Шея лёжа (x): от неё до ножек тело тянется на вдохе.
  static const double lieNeck = 600;

  // --- Дыхание ---------------------------------------------------------------

  /// На сколько поднимается шея рига на единицу вдоха — ед. артборда
  /// (вдох за столом и лёжа ±0,6, `idle_calm`): тело тянется ровно на
  /// столько, шов под капюшоном не открывается.
  static const double neckRise = 2.5;

  /// Растяжение тела сидя на вдохе [b] (от пола) и вширь.
  static double sitSwell(double b) => neckRise * b / (sitFloor - sitNeck);

  /// Тело сидящего: на вдохе тянется от пола вверх вслед за головой.
  static Widget sitBody({required double breath, required Widget child}) {
    final k = sitSwell(breath.clamp(-1.6, 1.6));
    return Transform(
      alignment: Alignment(0, (sitFloor - sitBox.top) / sitBox.height * 2 - 1),
      transform: Matrix4.diagonal3Values(1 + 0.25 * k, 1 + k, 1),
      child: child,
    );
  }

  /// Тело лежащего: голова на вдохе уходит к макушке (влево) — тело
  /// тянется за ней от ножек, грудь чуть поднимается от пола.
  static Widget lieBody({required double breath, required Widget child}) {
    final b = breath.clamp(-1.6, 1.6);
    final kx = neckRise * b / (lieRight - lieNeck);
    final ky = 0.006 * b;
    return Transform(
      alignment: Alignment(
        (lieRight - lieBox.left) / lieBox.width * 2 - 1,
        (lieFloor - lieBox.top) / lieBox.height * 2 - 1,
      ),
      transform: Matrix4.diagonal3Values(1 + kx, 1 + ky, 1),
      child: child,
    );
  }

  /// Рамка [box] (ед. артборда) на экране: начало артборда — [origin], [u]
  /// — пикселей на единицу.
  static Rect place(Offset origin, double u, Rect box) => Rect.fromLTWH(
    origin.dx + box.left * u,
    origin.dy + box.top * u,
    box.width * u,
    box.height * u,
  );
}
