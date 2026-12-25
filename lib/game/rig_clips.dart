import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Есть ли в файле рига клип с таким именем — для сцен, которые берут
/// новый клип, когда он уже в риге, а до тех пор — прежний (ванна:
/// «Ура» с локтями `paw_cheer_both`, заказчик 02.12, иначе — подъём
/// лапок `paw_up_both`). Пока сверх КП скрыто (`kOverKpShown`, заказчик
/// 11.12, `docs/over-kp.md`), ванна лапки не поднимает и об «Ура» не
/// спрашивает.
///
/// Имя анимации лежит в `.riv` строкой с длиной впереди; файл читается
/// один раз за работу приложения, с конца (анимации — в хвосте, после
/// картинок и костей) кусками, между которыми кадры идут как шли.
abstract final class RigClips {
  static final Map<(String, String), Future<bool>> _known = {};

  /// Подмена для проверок: ответ вместо чтения файла.
  @visibleForTesting
  static Future<bool> Function(String asset, String clip)? debugProbe;

  /// Есть ли в [asset] клип [clip]. Файл не прочитался — `false`.
  static Future<bool> has(String asset, String clip) {
    final probe = debugProbe;
    if (probe != null) return probe(asset, clip);
    return _known[(asset, clip)] ??= _scan(
      asset,
      clip,
    ).catchError((_) => false);
  }

  static Future<bool> _scan(String asset, String clip) async {
    final data = await rootBundle.load(asset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    return find(bytes, clip, pause: () => Future<void>.delayed(Duration.zero));
  }

  /// Ищет имя [clip] с байтом длины впереди в [bytes] — с конца, кусками по
  /// 256 КБ; между кусками ждёт [pause].
  @visibleForTesting
  static Future<bool> find(
    Uint8List bytes,
    String clip, {
    Future<void> Function()? pause,
  }) async {
    final name = utf8.encode(clip);
    if (name.isEmpty || name.length > 127) return false;
    final pat = Uint8List(name.length + 1)
      ..[0] = name.length
      ..setRange(1, name.length + 1, name);
    const chunk = 1 << 18;
    var end = bytes.length;
    while (end >= pat.length) {
      final start = math.max(0, end - chunk);
      if (_findIn(bytes, pat, start, end)) return true;
      if (start == 0) break;
      // следующий кусок заходит на этот: имя на стыке не теряется
      end = start + pat.length - 1;
      await pause?.call();
    }
    return false;
  }

  /// Есть ли [pat] целиком внутри `bytes[from, to)`.
  static bool _findIn(Uint8List bytes, Uint8List pat, int from, int to) {
    final first = pat[0];
    final last = to - pat.length;
    for (var i = from; i <= last; i++) {
      if (bytes[i] != first) continue;
      var j = 1;
      while (j < pat.length && bytes[i + j] == pat[j]) {
        j++;
      }
      if (j == pat.length) return true;
    }
    return false;
  }
}
