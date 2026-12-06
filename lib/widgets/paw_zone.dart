import 'package:flutter/widgets.dart';

/// Где на экране стоит закрытая лапа ([PawMenu]): кружок 70×70 в правом
/// нижнем углу. Для тех, кто должен её не задевать (заказчик 10.10: «лапу и
/// ленту эмоций не перекрывает ничего, кроме открытого магазина»): ряд
/// продуктов готовки (тест 06.12, U-27) и окно будильника (U-28).
///
/// Числа — те же, что у самой лапы в `paw_menu.dart` (`right: 16`,
/// `bottom: 24`, кружок 70); совпадение проверяет `test/paw_zone_test.dart`.
abstract final class PawZone {
  /// Сторона кружка лапы.
  static const double size = 70;

  /// Отступ от правого края экрана.
  static const double right = 16;

  /// Отступ от низа экрана (над ним ещё подъём над панелью навигации
  /// Android-планшета, `TabletScale.bottomLift`).
  static const double bottom = 24;

  /// Зазор, ближе которого к лапе ничего не ставим.
  static const double gap = 8;

  /// Кружок лапы на экране размера [screen]; [lift] — подъём над панелью
  /// навигации.
  static Rect rect(Size screen, {double lift = 0}) => Rect.fromLTWH(
    screen.width - right - size,
    screen.height - bottom - lift - size,
    size,
    size,
  );
}
