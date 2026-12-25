import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:rive/rive.dart';

/// Один разобранный файл рига на героя для всех комнат (ТЗ аниматора 4.11).
///
/// Раньше каждая сцена с мишкой (игровая, кухня, спальня, колыбель, ванная,
/// малыш) сама грузила и разбирала свой `.riv`, а при смене комнаты
/// `AnimatedSwitcher` 300 мс держит обе сцены — в памяти было две копии
/// мишки с картинками. Теперь сцены берут файл здесь: первый запрос
/// грузит, остальные получают тот же файл и, как прежде, делают из него
/// каждая свой артборд (`RiveFileWidget`). Поведение мишки не меняется —
/// меняется только то, сколько раз файл разбирается и сколько копий живёт.
///
/// Файл живёт, пока его держит хоть одна сцена ([RiveFileLease]). Герой,
/// которого просили последним, остаётся загруженным и без сцен (между
/// комнатами), файл другого героя освобождается, как только его отпустили.
class RiveFileCache<T extends Object> {
  RiveFileCache({required this.load, required this.free});

  /// Загрузка файла; `null` — не загрузился (следующий запрос попробует снова).
  final Future<T?> Function(String asset) load;

  /// Освобождение файла, когда он больше никому не нужен.
  final void Function(T file) free;

  final Map<String, _Entry<T>> _entries = {};
  String? _warm;
  int _loads = 0;

  /// Сколько раз файлы грузились (для проверок).
  @visibleForTesting
  int get loads => _loads;

  /// Загружен ли и держится ли сейчас файл [asset] (для проверок).
  @visibleForTesting
  bool holds(String asset) => _entries[asset]?.value != null;

  /// Взять файл [asset]: тот же объект для всех сцен, пока его держат.
  /// Каждому [acquire] — ровно один [RiveFileLease.release].
  RiveFileLease<T> acquire(String asset) {
    _warm = asset;
    var entry = _entries[asset];
    if (entry == null) {
      final fresh = entry = _Entry<T>(asset);
      _entries[asset] = fresh;
      _loads++;
      fresh.future = load(asset).then(
        (value) {
          if (value == null) {
            _forget(fresh);
            return null;
          }
          if (fresh.dead) {
            // все отпустили, пока грузился, и герой уже другой
            free(value);
            return null;
          }
          fresh.value = value;
          return value;
        },
        onError: (Object error, StackTrace stack) {
          _forget(fresh);
          return Future<T?>.error(error, stack);
        },
      );
    }
    entry.refs++;
    // файлы другого героя, которые никто не держит, — освободить
    for (final other in _entries.values.toList()) {
      if (other != entry && other.refs == 0) _kill(other);
    }
    return RiveFileLease<T>._(this, entry);
  }

  void _release(_Entry<T> entry) {
    entry.refs--;
    if (entry.refs <= 0 && entry.asset != _warm) _kill(entry);
  }

  void _forget(_Entry<T> entry) {
    entry.dead = true;
    if (_entries[entry.asset] == entry) _entries.remove(entry.asset);
  }

  void _kill(_Entry<T> entry) {
    _forget(entry);
    final value = entry.value;
    entry.value = null;
    if (value != null) free(value);
  }
}

/// Файл, взятый сценой у [RiveFileCache]. Отпускается один раз; повторный
/// [release] ничего не делает.
final class RiveFileLease<T extends Object> {
  RiveFileLease._(this._cache, this._entry);

  final RiveFileCache<T> _cache;
  final _Entry<T> _entry;
  bool _released = false;

  /// Файл (тот же объект у всех сцен); `null` — не загрузился.
  Future<T?> get file => _entry.future;

  void release() {
    if (_released) return;
    _released = true;
    _cache._release(_entry);
  }
}

class _Entry<T extends Object> {
  _Entry(this.asset);

  final String asset;
  late final Future<T?> future;
  T? value;
  int refs = 0;
  bool dead = false;
}

/// Файлы мишек приложения: по одному разобранному `.riv` на героя.
/// В проверках подменяется своим кэшем (нативный рантайм Rive в тестах
/// не поднимается).
RiveFileCache<File> bearFiles = RiveFileCache<File>(
  load: (asset) => File.asset(asset, riveFactory: Factory.rive),
  free: (file) => file.dispose(),
);
