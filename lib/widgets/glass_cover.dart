import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'glass_panel.dart' show kGlassInCurve, kGlassOutCurve;
import 'platform_view_blur.dart';

/// Главный экран под профилем размыт целиком (заказчик 06.12, тест U-17:
/// «размыть под профилем всё: мишку, ленту, лапу, кольцо»).
///
/// Профиль (и всё, что из него открывается) — экран поверх комнаты
/// ([glassRoute]): его фон размывает то, что под ним. В браузере этого не
/// хватало — Rive рисует мишку своим холстом поверх страницы, и фон экрана
/// не видит ни его, ни того, что Flutter рисует после него: стены были
/// размыты, а мишка, лента эмоций, лапа и кольцо «97 %» — резкие, мишка
/// просвечивал за строками «Знак зодиака», «Рост», «Вес». Поэтому главный
/// экран размывает себя сам ([GlassCoverBlur]), а холсты Rive — браузер
/// ([PlatformViewBlur]). Размытие нарастает и спадает вместе с въездом и
/// уходом экрана (340 / 240 мс и те же кривые, что у [glassRoute]: при
/// уходе — [kGlassOutCurve], без скачка в конце, тест 06.12, U-64).
class GlassCover {
  /// [capture] — найти холсты на странице; подменяется в проверках.
  GlassCover({
    required TickerProvider vsync,
    PlatformViewBlur Function() capture = PlatformViewBlur.capture,
  }) : _capture = capture,
       _anim = AnimationController(
         vsync: vsync,
         duration: const Duration(milliseconds: 340),
         reverseDuration: const Duration(milliseconds: 240),
       ) {
    // Кривая заводится сразу: она помнит, что идёт уход, даже если экран
    // открыли снова, не дождавшись конца, — размытие не прыгает (U-64).
    _curve = CurvedAnimation(
      parent: _anim,
      curve: kGlassInCurve,
      reverseCurve: kGlassOutCurve,
    );
    _anim
      ..addListener(_tick)
      ..addStatusListener(_status);
  }

  /// Насколько сильно размывать — как фон [glassRoute].
  static const double sigma = 16;

  final AnimationController _anim;
  late final CurvedAnimation _curve;
  final PlatformViewBlur Function() _capture;
  int _depth = 0;
  PlatformViewBlur? _views;
  bool _disposed = false;

  /// 0 — экран не закрыт, 1 — закрыт полностью.
  Animation<double> get animation => _anim;

  /// Размытие сейчас, в логических точках.
  double get blur => sigma * _curve.value;

  /// Открыть экран поверх главного: пока он (и всё, что открыто из него)
  /// на экране, главный размыт.
  Future<T> over<T>(Future<T> Function() open) async {
    if (_depth++ == 0 && !_disposed) {
      // Холсты запоминаются до того, как экран появится: портрет мишка в
      // самом профиле — тоже холст Rive, его не размываем.
      _views ??= _capture();
      _anim.forward();
    }
    try {
      return await open();
    } finally {
      if (--_depth == 0 && !_disposed) _anim.reverse();
    }
  }

  void _tick() => _views?.set(blur);

  /// Экран ушёл совсем — размытие холстов снимается и они забываются. Не
  /// по значению 0 в [_tick]: первый шаг въезда тоже приходит с нулём.
  void _status(AnimationStatus status) {
    if (status != AnimationStatus.dismissed) return;
    _views?.clear();
    _views = null;
  }

  void dispose() {
    _disposed = true;
    _views?.clear();
    _views = null;
    _curve.dispose();
    _anim.dispose();
  }
}

/// Размывает [child], пока его закрывает экран из [cover].
class GlassCoverBlur extends StatelessWidget {
  const GlassCoverBlur({super.key, required this.cover, required this.child});

  final GlassCover cover;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: cover.animation,
      builder: (context, child) {
        final blur = cover.blur;
        // Фильтр выключается, а не убирается из дерева: иначе мишка и
        // комната пересоздавались бы при каждом открытии профиля.
        return ImageFiltered(
          key: const ValueKey('glass-cover-blur'),
          enabled: blur > 0,
          imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: child,
        );
      },
      child: child,
    );
  }
}
