import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'platform_view_blur.dart';

/// Обёртки платформенных видов (`<flt-platform-view>`) на странице сейчас:
/// в них лежат холсты Rive с мишкой.
PlatformViewBlur capturePlatformViews() {
  final views = <JSObject>[];
  try {
    final document = globalContext.getProperty<JSObject>('document'.toJS);
    final list = document.callMethod<JSObject>(
      'querySelectorAll'.toJS,
      'flt-platform-view'.toJS,
    );
    final count = list.getProperty<JSNumber>('length'.toJS).toDartInt;
    for (var i = 0; i < count; i++) {
      views.add(list.callMethod<JSObject>('item'.toJS, i.toJS));
    }
  } on Object {
    // Страница устроена иначе — мишка останется резким, остальное
    // размоется как обычно.
  }
  return _WebViews(views);
}

class _WebViews extends PlatformViewBlur {
  _WebViews(this._views);

  final List<JSObject> _views;
  String _value = '';

  @override
  void set(double sigma) {
    final value = sigma < 0.05 ? '' : 'blur(${sigma.toStringAsFixed(1)}px)';
    if (value == _value) return;
    _value = value;
    for (final view in _views) {
      try {
        view
            .getProperty<JSObject>('style'.toJS)
            .setProperty('filter'.toJS, value.toJS);
      } on Object {
        // Вид уже убран со страницы — пропускаем.
      }
    }
  }
}
