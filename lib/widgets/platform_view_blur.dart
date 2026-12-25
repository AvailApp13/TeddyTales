/// Размытие холстов, которые Flutter не рисует сам (тест 06.12, U-17).
///
/// В браузере Rive рисует мишку в своём холсте поверх страницы
/// (`HtmlElementView` в `rive_native`), и фильтры Flutter до него не
/// доходят: под профилем стены были размыты, а мишка — резкий. Здесь
/// холстам ставится размытие самого браузера (CSS `filter: blur`). На
/// телефоне мишка — текстура Flutter, его размывает обычный фильтр, и
/// этот класс ничего не делает.
library;

import 'platform_view_blur_stub.dart'
    if (dart.library.js_interop) 'platform_view_blur_web.dart'
    as impl;

/// Холсты, которые были на странице в момент [capture], — их и размываем.
///
/// Запоминаются заранее, а не ищутся при каждом шаге: портрет мишка в
/// самом профиле — тоже холст Rive, и размывать его нельзя.
abstract class PlatformViewBlur {
  /// Холсты на странице сейчас. Не в браузере — пустой набор.
  static PlatformViewBlur capture() => impl.capturePlatformViews();

  /// Размыть на [sigma] логических точек; 0 — снять размытие.
  void set(double sigma);

  /// Снять размытие.
  void clear() => set(0);
}
