import 'package:flutter/widgets.dart';

/// Смена того, что на экране, мягким переходом: старое гаснет, в тёмной
/// точке меняется на новое, новое проявляется (тест 06.12, U-46, решение
/// заказчика: «мягкий переход 0,25 с — комната гаснет и проявляется, двух
/// мишек сразу нет»).
///
/// Это не наплыв одного на другое: в каждый миг на экране что-то одно, и
/// [onSwap] меняет его ровно тогда, когда [opacity] на нуле. Новая просьба
/// посреди угасания меняет цель, а не запускает второй переход; посреди
/// проявления — гасит заново с того места, где оно было.
class FadeSwap<T> {
  FadeSwap({
    required TickerProvider vsync,
    required this.current,
    required this.onSwap,
    this.half = defaultHalf,
  }) : opacity = AnimationController(vsync: vsync, duration: half, value: 1);

  /// Половина перехода: столько гаснет и столько же проявляется — вместе
  /// 0,25 с.
  static const Duration defaultHalf = Duration(milliseconds: 125);

  final Duration half;

  /// Что на экране сейчас.
  final T Function() current;

  /// Поменять на новое — зовётся в тёмной точке, один раз за переход.
  final ValueChanged<T> onSwap;

  /// Видимость: 1 — видно, 0 — погасло посреди смены.
  final AnimationController opacity;

  T? _target;
  bool _fading = false;

  /// Куда идём (или где стоим, если перехода нет).
  T get target => _target ?? current();

  /// Идёт ли переход.
  bool get busy => _fading || opacity.value < 1;

  /// Показать [value]. [instant] — сразу, без перехода («уменьшить
  /// движение» в настройках телефона).
  void go(T value, {bool instant = false}) {
    if (value == target) return;
    if (instant) {
      _target = null;
      _fading = false;
      opacity.value = 1;
      onSwap(value);
      return;
    }
    _target = value;
    if (_fading) return;
    _fading = true;
    opacity.reverse().orCancel.then(
      (_) {
        _fading = false;
        final next = _target;
        _target = null;
        if (next == null) return;
        if (next != current()) onSwap(next);
        opacity.forward();
      },
      onError: (Object _) {
        // Экран закрыли посреди перехода — менять уже нечего.
        _fading = false;
      },
    );
  }

  void dispose() => opacity.dispose();
}
