import 'dart:async';
import 'dart:convert';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Невидимая отправка для админки (заказчик 16.12, `docs/admin/README.md`).
///
/// Что уходит на сервер (миграция 0046):
/// - модель телефона, система и версия приложения — `report_client` при
///   входе; там же сервер по адресу сети узнаёт страну и город (примерно)
///   и адрес не хранит;
/// - отметка «в игре» раз в минуту, пока приложение открыто, и время в
///   приложении — `ping_session`;
/// - ошибки — `log_errors`: сбои Dart и Flutter, неудачные запросы к
///   серверу, риг, который не загрузился.
///
/// Игроку ничего не показывается и игра от этого не зависит: нет сервера —
/// ошибки копятся на телефоне (до 50) и уходят в следующий раз. Имён, почты,
/// фото здесь нет.
class Telemetry with WidgetsBindingObserver {
  Telemetry._();

  static final Telemetry instance = Telemetry._();

  /// Экран, на котором случилась ошибка (комната игры).
  static String? screen;

  static const _prefsKey = 'telemetry_errors_v1';
  static const _pingEvery = Duration(minutes: 1);
  static const _flushEvery = Duration(seconds: 20);
  static const maxQueue = 50;
  static const maxPerRun = 100;

  SupabaseClient? _client;
  StreamSubscription<AuthState>? _authSub;
  Timer? _pingTimer;
  Timer? _flushTimer;
  Timer? _saveTimer;
  DateTime? _since;
  bool _resumed = true;
  bool _observing = false;
  bool _flushing = false;
  String? _reportedFor;
  int _recorded = 0;
  Map<String, String> _device = const {};
  final List<Map<String, Object?>> _queue = [];
  final Map<String, DateTime> _recent = {};

  /// Перехват ошибок — с самого старта, ещё до сервера. Прежние
  /// обработчики сохраняются: в журнал разработчика всё пишется, как раньше.
  static void installErrorHooks() {
    final flutterPrev = FlutterError.onError;
    FlutterError.onError = (details) {
      flutterPrev?.call(details);
      instance.record(
        classify(details.exceptionAsString(), details.stack),
        details.exceptionAsString(),
        stack: details.stack,
        context: details.context?.toDescription(),
      );
    };
    final platformPrev = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      instance.record(classify(error.toString(), stack), error.toString(),
          stack: stack);
      return platformPrev?.call(error, stack) ?? false;
    };
    unawaited(instance._restore());
  }

  /// Ошибка, пойманная в своём `catch`: сервер не ответил, риг не
  /// загрузился. [kind] — `server`, `rive`, `net`, `app`.
  static void report(String kind, String message, [StackTrace? stack]) =>
      instance.record(kind, message, stack: stack);

  /// Вид ошибки по тексту и стеку.
  static String classify(String message, StackTrace? stack) {
    final text = '$message\n${stack ?? ''}'.toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('clientexception') ||
        text.contains('handshakeexception') ||
        text.contains('timeoutexception') ||
        text.contains('failed host lookup')) {
      return 'net';
    }
    if (text.contains('postgrest') || text.contains('authexception') ||
        text.contains('functionexception')) {
      return 'server';
    }
    if (text.contains('rive')) return 'rive';
    return 'app';
  }

  /// Первые строки стека — чтобы по ним группировать и искать.
  @visibleForTesting
  static String? trimStack(StackTrace? stack, {int lines = 12}) {
    if (stack == null) return null;
    final all = stack.toString().split('\n').where((l) => l.trim().isNotEmpty);
    final text = all.take(lines).join('\n');
    return text.isEmpty ? null : text;
  }

  /// Записать ошибку в очередь. Одна и та же — не чаще раза в минуту,
  /// не больше [maxPerRun] за запуск.
  void record(String kind, String message,
      {StackTrace? stack, String? context, DateTime? at}) {
    try {
      final now = at ?? DateTime.now();
      final key = '$kind|$message';
      final last = _recent[key];
      if (last != null && now.difference(last) < const Duration(minutes: 1)) {
        return;
      }
      if (_recorded >= maxPerRun) return;
      _recent[key] = now;
      _recorded++;
      final trace = trimStack(stack);
      final detail = [
        if (context != null && context.isNotEmpty) context,
        if (trace != null) trace,
      ].join('\n');
      _queue.add({
        'kind': kind,
        'message': message.length > 1000 ? message.substring(0, 1000) : message,
        if (detail.isNotEmpty) 'detail': detail,
        if (screen != null) 'screen': screen,
        'at': now.toUtc().toIso8601String(),
        ..._device,
      });
      if (_queue.length > maxQueue) {
        _queue.removeRange(0, _queue.length - maxQueue);
      }
      _saveSoon();
    } on Object {
      // Отправка ошибок сама ошибок не плодит.
    }
  }

  @visibleForTesting
  List<Map<String, Object?>> get queued => List.unmodifiable(_queue);

  @visibleForTesting
  void resetForTest() {
    _queue.clear();
    _recent.clear();
    _recorded = 0;
  }

  /// Подключить к серверу. Повторный вызов ничего не ломает.
  Future<void> attach() async {
    if (kIsWeb) return;
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } on Object {
      return; // сервер не поднят — работаем без отправки
    }
    if (_device.isEmpty) _device = await _readDevice();
    for (final item in _queue) {
      _device.forEach((k, v) => item.putIfAbsent(k, () => v));
    }
    if (!identical(_client, client)) {
      _client = client;
      await _authSub?.cancel();
      _authSub = client.auth.onAuthStateChange.listen((state) {
        if (state.session != null) unawaited(_hello());
      });
    }
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _flushTimer ??= Timer.periodic(_flushEvery, (_) => unawaited(flush()));
    await _hello();
    unawaited(flush());
  }

  /// Вход есть: рассказать о телефоне и начать отметки «в игре».
  Future<void> _hello() async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    if (_reportedFor != user.id) {
      _reportedFor = user.id;
      try {
        await client.rpc('report_client', params: {'p_info': _device});
      } on Object catch (error) {
        debugPrint('[telemetry] report_client: $error');
      }
      _startPings(newSession: true);
    }
  }

  void _startPings({required bool newSession}) {
    _pingTimer?.cancel();
    _since = DateTime.now();
    unawaited(_ping(0, newSession: newSession));
    _pingTimer = Timer.periodic(_pingEvery, (_) => unawaited(_pingElapsed()));
  }

  Future<void> _pingElapsed() async {
    final since = _since;
    final now = DateTime.now();
    _since = now;
    final seconds = since == null ? 0 : now.difference(since).inSeconds;
    await _ping(seconds);
  }

  Future<void> _ping(int seconds, {bool newSession = false}) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;
    try {
      await client.rpc('ping_session', params: {
        'p_seconds': seconds.clamp(0, 120),
        'p_new': newSession,
      });
    } on Object {
      // Нет сети — отметка пропадёт, время досчитается следующей.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (!_resumed) {
          _resumed = true;
          if (_reportedFor != null) _startPings(newSession: true);
          _flushTimer ??= Timer.periodic(_flushEvery, (_) => unawaited(flush()));
        }
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        if (_resumed) {
          _resumed = false;
          _pingTimer?.cancel();
          _pingTimer = null;
          _flushTimer?.cancel();
          _flushTimer = null;
          unawaited(_pingElapsed());
          unawaited(flush());
          unawaited(_save());
        }
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// Отправить накопленные ошибки (до 20 за раз).
  Future<void> flush() async {
    final client = _client;
    if (client == null || _queue.isEmpty || _flushing) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final batch = _queue.take(20).toList();
        await client.rpc('log_errors', params: {'p_items': batch});
        _queue.removeRange(0, batch.length);
      }
      await _save();
    } on Object catch (error) {
      debugPrint('[telemetry] log_errors: $error');
    } finally {
      _flushing = false;
    }
  }

  void _saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), () => unawaited(_save()));
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_queue.isEmpty) {
        await prefs.remove(_prefsKey);
      } else {
        await prefs.setString(_prefsKey, jsonEncode(_queue));
      }
    } on Object {
      // Не сохранилось — уйдёт из памяти, если успеет.
    }
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      for (final item in list.reversed) {
        if (item is Map) {
          _queue.insert(0, Map<String, Object?>.from(item));
        }
      }
      if (_queue.length > maxQueue) {
        _queue.removeRange(0, _queue.length - maxQueue);
      }
    } on Object {
      // Испорченная запись — просто забываем.
    }
  }

  static Future<Map<String, String>> _readDevice() async {
    final info = <String, String>{};
    try {
      final app = await PackageInfo.fromPlatform();
      info['version'] = app.version;
      info['build'] = app.buildNumber;
    } on Object {
      // Без версии — тоже можно.
    }
    try {
      final plugin = DeviceInfoPlugin();
      switch (defaultTargetPlatform) {
        case TargetPlatform.iOS:
          final ios = await plugin.iosInfo;
          info['os'] = 'ios';
          info['os_version'] = ios.systemVersion;
          info['model'] = ios.modelName.isNotEmpty ? ios.modelName : ios.utsname.machine;
        case TargetPlatform.android:
          final android = await plugin.androidInfo;
          info['os'] = 'android';
          info['os_version'] = android.version.release;
          info['model'] = modelLabel(android.manufacturer, android.model);
        default:
          info['os'] = defaultTargetPlatform.name;
      }
    } on Object {
      // Нет сведений — отправим без модели.
    }
    return info;
  }

  /// «Xiaomi 2211133G», без повтора производителя («samsung SM-…» →
  /// «Samsung SM-…», «Google Pixel 8» → «Google Pixel 8»).
  @visibleForTesting
  static String modelLabel(String manufacturer, String model) {
    final maker = manufacturer.trim();
    final name = model.trim();
    if (maker.isEmpty) return name;
    final cap = maker[0].toUpperCase() + maker.substring(1);
    if (name.toLowerCase().startsWith(maker.toLowerCase())) {
      return cap + name.substring(maker.length);
    }
    return '$cap $name';
  }
}
