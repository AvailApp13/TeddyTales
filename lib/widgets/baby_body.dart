import 'package:flutter/material.dart';

import '../bear/bear_rig_spec.dart';

/// Тело малыша под головой Rive-мишка (заказчик 01.12: «бутылка с малышом
/// тоже нужна… создавать… анимировать»). Приём тот же, что на кухне и во
/// «Сне» (`docs/rive-bear.md`, «Мишка на кухне», «Сон»): голова — наш риг
/// без тела ([RiveBearTrial.headOnly]: всё лицо, мимика, моргание, дыхание),
/// под головой — вырезка тела малыша из утверждённого листа D (выбран №4,
/// `assets_src/rive/boy/refs/D/`): своя голова вырезки убрана, под
/// капюшоном — ровный край ткани, цвет кофты и меха подогнан под риг
/// (`tool/cut_baby_body.py`). Подробно — `docs/baby-stage.md`.
///
/// Малыш всегда сидит анфас (лист D, 01): и новорождённый, и малыш стадии
/// 2 (заказчик 06.12 — мишка не лежит на полу нигде; лежачей позы листа D,
/// 04, в приложении больше нет).
///
/// Малышка девочки (заказчик 12.12: «Вариант №1») — тот же приём и те же
/// рамки: голова — риг девочки без тела, тело — вырезка из листа
/// ElevenLabs (вариант №1, «сидит анфас»; `tool/cut_girl_baby.py`): своя
/// голова листа убрана, под подбородком — ворот кофточки, цвет меха — под
/// риг. Ступни — на той же линии, что у мальчика ([sitFeet]): все места
/// малыша (пар, подгузник, облачко) у обоих общие.
///
/// Все меры — в единицах артборда головы (1024 × 1024). Картинки скрипт
/// кладёт ровно в эти рамки, поэтому числа здесь от замеров рига не
/// зависят: замеры меняют только сами картинки.
abstract final class BabyBody {
  static const String _dir = 'assets/rooms/nursery';
  static const String sitAsset = '$_dir/baby_sit.webp';
  static const String sitShadowAsset = '$_dir/baby_sit_shadow.webp';
  static const String sitGirlAsset = '$_dir/baby_sit_girl.webp';
  static const String sitGirlShadowAsset = '$_dir/baby_sit_girl_shadow.webp';

  static const List<String> assets = [
    sitAsset,
    sitShadowAsset,
    sitGirlAsset,
    sitGirlShadowAsset,
  ];

  /// Тело сидящего малыша героя [skin].
  static String sitAssetOf(BearSkin skin) =>
      skin == BearSkin.girl ? sitGirlAsset : sitAsset;

  /// Тень сидящего малыша героя [skin].
  static String sitShadowAssetOf(BearSkin skin) =>
      skin == BearSkin.girl ? sitGirlShadowAsset : sitShadowAsset;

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

  // --- Сидит (стадии 1–2; и за кухонным столом) ----------------------------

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

  // --- Дыхание ---------------------------------------------------------------

  /// На сколько поднимается шея рига на единицу вдоха — ед. артборда
  /// (вдох сидя ±0,6, `idle_calm`): тело тянется ровно на столько, шов под
  /// капюшоном не открывается.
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

  /// Рамка [box] (ед. артборда) на экране: начало артборда — [origin], [u]
  /// — пикселей на единицу.
  static Rect place(Offset origin, double u, Rect box) => Rect.fromLTWH(
    origin.dx + box.left * u,
    origin.dy + box.top * u,
    box.width * u,
    box.height * u,
  );
}
