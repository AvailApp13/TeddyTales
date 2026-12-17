import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'emotion_test_strip.dart';
import 'tablet_scale.dart';

/// Нижняя зона главного экрана, которую окна не закрывают: лапа и
/// проверочная лента эмоций (заказчик 10.10: «лапу и ленту эмоций не
/// перекрывает ничего, кроме открытого магазина»; тест 06.12, U-11).
///
/// Числа — те же, что у самой ленты (`_RoomScene` в `home_screen.dart`) и
/// лапы (`PawMenu`): здесь они собраны, чтобы окно знало, докуда ему можно
/// опускаться.
abstract final class HomeZones {
  /// Низ ленты на телефоне — над лапой.
  static const double stripBottomPhone = 102;

  /// Низ ленты на планшете — в нижнем ряду, слева от лапы (01.12).
  static const double stripBottomTablet = 16;

  /// Лапа: отступ от низа и размер кнопки (`PawMenu`).
  static const double pawBottom = 24;
  static const double pawSize = 70;

  /// Зазор между окном и зоной.
  static const double gap = 8;

  /// Сколько от низа экрана занимают лапа и лента вместе с зазором: окно
  /// стоит выше этой линии.
  static double bottomReserve(BuildContext context) {
    final lift = TabletScale.bottomLift(context);
    final paw = pawBottom + lift + pawSize;
    if (TabletScale.isTablet(context)) {
      final strip =
          math.max(
            stripBottomTablet,
            MediaQuery.viewPaddingOf(context).bottom + 4,
          ) +
          EmotionTestStrip.height;
      return math.max(paw, strip) + gap;
    }
    // На телефоне лента над лапой: её верх — верх всей зоны.
    return math.max(paw, stripBottomPhone + lift + EmotionTestStrip.height) +
        gap;
  }
}
