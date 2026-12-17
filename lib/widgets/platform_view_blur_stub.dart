import 'platform_view_blur.dart';

/// Не в браузере: холстов поверх страницы нет, размывать нечего.
PlatformViewBlur capturePlatformViews() => _NoViews();

class _NoViews extends PlatformViewBlur {
  @override
  void set(double sigma) {}
}
