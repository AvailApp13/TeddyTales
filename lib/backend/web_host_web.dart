import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'web_host.dart' show isArtifactBaseHref;

/// Веб: смотрим `<base href>` самой страницы.
bool artifactPreview() {
  try {
    final document = globalContext['document'] as JSObject?;
    final base = document?.callMethod<JSObject?>(
      'querySelector'.toJS,
      'base'.toJS,
    );
    final href = base
        ?.callMethod<JSString?>('getAttribute'.toJS, 'href'.toJS)
        ?.toDart;
    return isArtifactBaseHref(href);
  } on Object {
    return false;
  }
}
