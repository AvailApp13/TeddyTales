import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Сервер TeddyTales — тот же проект, что у игры
/// (`lib/backend/supabase_store.dart`, BackendConfig).
abstract final class ServerConfig {
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://biqjakknougolmnaqyae.supabase.co',
  );
  static const key = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_UVdA-oyQugyYYxj5a3jBQw_R--Ruj65',
  );
}

/// Всё, что админка берёт с сервера. Функции `admin_*` — миграция 0046:
/// отдают данные только сотрудникам (`staff`, роль admin).
abstract class AdminData {
  Future<Overview> overview({required String tz, required int days});
  Future<PlayersPage> players({String filter = 'all', String? search, int limit = 50, int offset = 0});
  Future<PlayerCard> player(String id);
  Future<ErrorsPage> errors({String status = 'all'});
  Future<List<ErrorEvent>> errorEvents(String fingerprint);
  Future<void> setErrorStatus(String fingerprint, String status, {String? fixedIn});
  Future<Map<String, int>> itemStats();
  Future<Json> config(String key);
  Future<void> writeConfig(String key, Object value);

  /// Кухня (0047): прочитать `game_config.kitchen` и сохранить целиком
  /// через `admin_kitchen_save` (проверка и цены — на сервере).
  Future<Json> kitchen();
  Future<Json> saveKitchen(Json kitchen);

  /// Картинка кухни в хранилище `kitchen` — публичный адрес.
  Future<String> uploadKitchenImage(String folder, String id, Uint8List bytes, {required String ext});
  Future<List<Json>> invites();
  Future<void> invite(String email, String role);
  Future<void> uninvite(String email);
  Future<List<Json>> nameQueue();
  Future<void> decideName(Object id, String status);
  Future<List<Json>> blocklist();
  Future<void> addBlocked(String pattern, String locale);
  Future<void> removeBlocked(Object id);
  Future<List<Json>> history();
  Future<List<Json>> pushLog();
  Future<Json> sendPush({required String kind, required Map<String, String> title,
      required Map<String, String> body, required bool dryRun});
}

class SupabaseAdminData implements AdminData {
  SupabaseAdminData(this.db);
  final SupabaseClient db;

  Future<Json> _rpc(String fn, [Map<String, dynamic>? params]) async {
    final r = await db.rpc(fn, params: params);
    return asMap(r);
  }

  @override
  Future<Overview> overview({required String tz, required int days}) async =>
      Overview(await _rpc('admin_overview', {'p_tz': tz, 'p_days': days}));

  @override
  Future<PlayersPage> players({String filter = 'all', String? search, int limit = 50, int offset = 0}) async =>
      PlayersPage(await _rpc('admin_players', {
        'p_filter': filter,
        'p_search': search,
        'p_limit': limit,
        'p_offset': offset,
      }));

  @override
  Future<PlayerCard> player(String id) async => PlayerCard(await _rpc('admin_player', {'p_id': id}));

  @override
  Future<ErrorsPage> errors({String status = 'all'}) async =>
      ErrorsPage(await _rpc('admin_errors', {'p_status': status}));

  @override
  Future<List<ErrorEvent>> errorEvents(String fingerprint) async {
    final r = await db.rpc('admin_error_events', params: {'p_fingerprint': fingerprint});
    return asList(r).map(ErrorEvent.new).toList();
  }

  @override
  Future<void> setErrorStatus(String fingerprint, String status, {String? fixedIn}) async {
    await db.rpc('admin_error_set', params: {
      'p_fingerprint': fingerprint,
      'p_status': status,
      'p_fixed_in': fixedIn,
    });
  }

  @override
  Future<Map<String, int>> itemStats() async => asCounts(await db.rpc('admin_item_stats'));

  @override
  Future<Json> config(String key) async {
    final row = await db.from('game_config').select('value').eq('key', key).maybeSingle();
    return asMap(row?['value']);
  }

  @override
  Future<void> writeConfig(String key, Object value) async {
    // Строка ключа есть всегда (миграции кладут её заранее): правим, как
    // веб-панель, — update по ключу, история пишется триггером.
    await db.from('game_config').update({'value': value}).eq('key', key);
  }

  @override
  Future<Json> kitchen() async => config('kitchen');

  @override
  Future<Json> saveKitchen(Json kitchen) async =>
      asMap(await db.rpc('admin_kitchen_save', params: {'p_kitchen': kitchen}));

  @override
  Future<String> uploadKitchenImage(String folder, String id, Uint8List bytes, {required String ext}) async {
    final path = '$folder/$id-${DateTime.now().millisecondsSinceEpoch}.$ext';
    final type = switch (ext) { 'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg' };
    final bucket = db.storage.from('kitchen');
    await bucket.uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type, upsert: false));
    return bucket.getPublicUrl(path);
  }

  @override
  Future<List<Json>> invites() async =>
      asList(await db.from('staff_invites').select('email, role, invited_at').order('email'));

  @override
  Future<void> invite(String email, String role) async {
    await db.from('staff_invites').upsert({'email': email, 'role': role});
  }

  @override
  Future<void> uninvite(String email) async {
    await db.from('staff_invites').delete().eq('email', email);
  }

  @override
  Future<List<Json>> nameQueue() async => asList(await db
      .from('name_moderation')
      .select('id, name, locale, status, created_at')
      .order('created_at', ascending: false)
      .limit(50));

  @override
  Future<void> decideName(Object id, String status) async {
    await db
        .from('name_moderation')
        .update({'status': status, 'reviewed_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id);
  }

  @override
  Future<List<Json>> blocklist() async =>
      asList(await db.from('name_blocklist').select('id, pattern, locale').order('pattern'));

  @override
  Future<void> addBlocked(String pattern, String locale) async {
    await db.from('name_blocklist').insert({'pattern': pattern, 'locale': locale});
  }

  @override
  Future<void> removeBlocked(Object id) async {
    await db.from('name_blocklist').delete().eq('id', id);
  }

  @override
  Future<List<Json>> history() async => asList(await db
      .from('config_history')
      .select('key, new_value, changed_at')
      .order('changed_at', ascending: false)
      .limit(60));

  @override
  Future<List<Json>> pushLog() async => asList(await db
      .from('push_log')
      .select('kind, title_ru, sent, failed, created_at')
      .order('created_at', ascending: false)
      .limit(20));

  @override
  Future<Json> sendPush({required String kind, required Map<String, String> title,
      required Map<String, String> body, required bool dryRun}) async {
    final r = await db.functions.invoke('send-push', body: {
      'kind': kind,
      'title': title,
      'body': body,
      'dryRun': dryRun,
    });
    return asMap(r.data is String ? jsonDecode(r.data as String) : r.data);
  }
}

Future<Catalog> loadCatalog([AssetBundle? bundle]) async {
  final text = await (bundle ?? rootBundle).loadString('assets/catalog.json');
  return Catalog(asMap(jsonDecode(text)));
}

/// Понятный текст ошибки сервера или сети.
String explain(Object error) {
  final s = '$error';
  if (s.contains('not_staff') || s.contains('42501')) {
    return 'Нет доступа: эта почта не в списке сотрудников.';
  }
  if (RegExp(r'SocketException|Failed host lookup|Connection|timed out|ClientException', caseSensitive: false)
      .hasMatch(s)) {
    return 'Нет связи с сервером. Проверьте интернет и потяните экран вниз.';
  }
  // Отказ проверки кухни (admin_kitchen_save) — текст уже понятный.
  if (error is PostgrestException && error.code == 'TT422') return error.message;
  if (error is PostgrestException) return 'Сервер ответил ошибкой: ${error.message}';
  if (error is StorageException) return 'Картинка не загрузилась: ${error.message}';
  if (error is AuthException) return error.message;
  return s.length > 200 ? '${s.substring(0, 200)}…' : s;
}
