import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// `version.json` веб-сборки (Flutter кладёт его рядом с `index.html`):
/// `{"version": "0.1.0", "build_number": "…"}`. Адрес относительный — от
/// `<base href>` страницы, поэтому работает и на GitHub Pages
/// (`/TeddyTales/`), и в артефакте (`./`). Не прочитался — `null`.
Future<Map<String, dynamic>?> readVersionJson() async {
  try {
    final url =
        'version.json?cachebuster=${DateTime.now().millisecondsSinceEpoch}';
    final response = await globalContext
        .callMethod<JSPromise<JSObject>>('fetch'.toJS, url.toJS)
        .toDart;
    if (!response.getProperty<JSBoolean>('ok'.toJS).toDart) return null;
    final text = await response
        .callMethod<JSPromise<JSString>>('text'.toJS)
        .toDart;
    final data = jsonDecode(text.toDart);
    return data is Map<String, dynamic> ? data : null;
  } on Object {
    return null;
  }
}
