import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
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
///
/// Замер 60 к/с (12.12): под профилем было два размытия на весь экран, и
/// оба пересчитывались каждый кадр — главный экран под ними продолжал
/// двигаться. Теперь сам себя главный экран размывает только в браузере
/// ([selfBlur]); на телефоне мишка — текстура Flutter, и комнату вместе с
/// ним размывает один фон экрана сверху — с силой обоих прежних слоёв
/// ([routeSigma]), на вид как было. А пока экран сверху открыт до конца
/// ([covered]), анимации главного экрана стоят ([GlassCoverBlur]) — под
/// неподвижным профилем кадры не пересчитываются вовсе.
class GlassCover {
  /// [capture] — найти холсты на странице; подменяется в проверках.
  /// [selfBlur] — размывать главный экран им самим (браузер); в проверках
  /// можно задать любое.
  GlassCover({
    required TickerProvider vsync,
    PlatformViewBlur Function() capture = PlatformViewBlur.capture,
    this.selfBlur = kIsWeb,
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

  /// Главный экран размывает себя сам ([GlassCoverBlur]) — только в
  /// браузере: там Rive рисует мишка своим холстом поверх страницы, и фон
  /// экрана сверху его не видит (U-17). На телефоне хватает фона экрана.
  final bool selfBlur;

  /// Размытие фона экрана сверху ([glassRoute]), когда он открыт до конца.
  /// Без своего размытия главного экрана — за оба прежних слоя: два
  /// размытия по 16 точек складываются в одно √(16² + 16²) ≈ 22,6, и
  /// комната под профилем размыта так же, как раньше.
  double get routeSigma => selfBlur ? sigma : sigma * math.sqrt2;

  /// Экран сверху открыт до конца и закрывает главный целиком: анимации
  /// главного экрана стоят ([GlassCoverBlur]). Начал уходить — идут снова.
  ValueListenable<bool> get covered => _covered;
  final ValueNotifier<bool> _covered = ValueNotifier(false);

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
    _covered.value = status == AnimationStatus.completed;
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
    _covered.dispose();
  }
}

/// Размывает [child], пока его закрывает экран из [cover] (в браузере —
/// [GlassCover.selfBlur]), и останавливает его анимации, пока экран сверху
/// открыт до конца ([GlassCover.covered]).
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
          enabled: cover.selfBlur && blur > 0,
          imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: child,
        );
      },
      // Под открытым экраном главный стоит: мишка, окно, кнопка
      // «Поделиться» не двигаются, размытие не пересчитывается каждый кадр
      // (замер 60 к/с, 12.12). Въезд и уход экрана — с живой комнатой, как
      // прежде.
      child: ValueListenableBuilder<bool>(
        valueListenable: cover.covered,
        builder: (context, covered, child) =>
            TickerMode(enabled: !covered, child: child!),
        child: child,
      ),
    );
  }
}
