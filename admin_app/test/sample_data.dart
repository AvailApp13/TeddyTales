import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:teddytales_admin/api.dart';
import 'package:teddytales_admin/models.dart';

/// Ответы сервера в том виде, что отдают функции 0046 (сверено с
/// настоящим ответом 16.12), — для тестов экранов без сети.
final now = DateTime.utc(2026, 12, 16, 18, 40);

String _t(Duration ago) => now.subtract(ago).toIso8601String();

Json playersJson() => {
  'total': 740,
  'all': 740,
  'new24': 3,
  'online': 2,
  'buyers': 30,
  'boys': 363,
  'girls': 377,
  'items': [
    {
      'id': '7dc079b4-9a0a-45bc-899a-072adaa9ec46',
      'created_at': _t(const Duration(hours: 5)),
      'last_seen_at': _t(const Duration(minutes: 1)),
      'online_at': _t(const Duration(minutes: 1)),
      'online': true,
      'app_seconds': 1500,
      'sessions': 3,
      'coins': 290,
      'country_code': 'CN',
      'country_name': 'China',
      'city': 'Shanghai',
      'os_name': 'ios',
      'email': null,
      'provider': 'apple',
      'pet_name': '糖糖',
      'skin': 'girl',
      'stage': 'newborn',
      'bought': 0,
      'paid': 0,
    },
    {
      'id': 'fb928ad8-866f-4dc3-8eff-10f352c66844',
      'created_at': _t(const Duration(days: 4)),
      'last_seen_at': _t(const Duration(seconds: 40)),
      'online_at': _t(const Duration(seconds: 40)),
      'online': true,
      'app_seconds': 22800,
      'sessions': 27,
      'coins': 340,
      'country_code': 'RU',
      'country_name': 'Russia',
      'city': 'Moscow',
      'os_name': 'ios',
      'email': 'anna.k@example.com',
      'provider': 'google',
      'pet_name': 'Тедди',
      'skin': 'boy',
      'stage': 'firstSteps',
      'bought': 2,
      'paid': 0,
    },
    {
      'id': '2b1c0e7a-1111-4c2d-9d0e-aa11bb22cc33',
      'created_at': _t(const Duration(days: 2)),
      'last_seen_at': _t(const Duration(hours: 3)),
      'online_at': _t(const Duration(hours: 3)),
      'online': false,
      'app_seconds': 3900,
      'sessions': 5,
      'coins': 120,
      'country_code': 'HK',
      'country_name': 'Hong Kong',
      'city': 'Hong Kong',
      'os_name': 'android',
      'email': 'mimi@example.com',
      'provider': 'email',
      'pet_name': 'Mimi',
      'skin': 'girl',
      'stage': 'crawling',
      'bought': 0,
      'paid': 0,
    },
    {
      'id': '9a8b7c6d-2222-4e3f-8a9b-dd44ee55ff66',
      'created_at': _t(const Duration(days: 9)),
      'last_seen_at': _t(const Duration(days: 2)),
      'online_at': null,
      'online': false,
      'app_seconds': 0,
      'sessions': 0,
      'coins': 250,
      'country_code': null,
      'country_name': null,
      'city': null,
      'os_name': null,
      'email': null,
      'provider': 'guest',
      'pet_name': 'Kind',
      'skin': 'boy',
      'stage': 'newborn',
      'bought': 5,
      'paid': 0,
    },
  ],
};

Json playerJson() => {
  'player': {
    'id': 'fb928ad8-866f-4dc3-8eff-10f352c66844',
    'locale': 'ru',
    'created_at': _t(const Duration(days: 4, hours: 4)),
    'last_seen_at': _t(const Duration(seconds: 40)),
    'online_at': _t(const Duration(seconds: 40)),
    'coins': 340,
    'tz_offset_min': 180,
    'device_model': 'iPhone 15 Pro',
    'os_name': 'ios',
    'os_version': '18.2',
    'app_version': '1.0.0',
    'app_build': '42',
    'country_code': 'RU',
    'country_name': 'Russia',
    'city': 'Moscow',
    'app_seconds': 22800,
    'sessions': 27,
  },
  'online': true,
  'email': 'anna.k@example.com',
  'email_confirmed': true,
  'provider': 'google',
  'last_sign_in_at': _t(const Duration(hours: 2)),
  'pet': {
    'name': 'Тедди',
    'skin': 'boy',
    'stage': 'firstSteps',
    'trait': 'active',
    'zodiac': 'sagittarius',
    'birth_at': _t(const Duration(days: 4, hours: 4)),
    'stage_changed_at': _t(const Duration(days: 1)),
  },
  'stats': {'food': 82.0, 'hygiene': 64.2, 'sleep': 40.0, 'play': 90.0, 'love': 100.0},
  'items': [
    {'item_id': 'bunny', 'source': 'coins', 'price': 110, 'at': _t(const Duration(days: 2))},
    {'item_id': 'wall_clouds', 'source': 'coins', 'price': 60, 'at': _t(const Duration(days: 3))},
    {'item_id': 'rug', 'source': 'free', 'price': 0, 'at': _t(const Duration(days: 4))},
  ],
  'payments': <Json>[],
  'push': [
    {'platform': 'ios', 'at': _t(const Duration(days: 1))},
  ],
  'invited_by': null,
  'invited': 1,
  'tasks_today': {'done': 3, 'total': 4},
  'edu_levels': 4,
  'days': 5,
  'errors7': 0,
};

Json overviewJson() => {
  'players': 740,
  'new24': 33,
  'online': 2,
  'registered': 19,
  'd1': 46,
  'series': [
    for (var i = 0; i < 30; i++)
      {
        'day': DateTime.utc(2026, 11, 17).add(Duration(days: i)).toIso8601String().substring(0, 10),
        'new': [2, 1, 3, 2, 2, 4, 1, 3, 2, 3, 5, 2, 3, 4, 2, 3, 6, 3, 4, 5, 3, 4, 6, 5, 4, 7, 5, 6, 8, 3][i],
        'active': 5 + i,
      },
  ],
  'skins': {'boy': 363, 'girl': 377},
  'stages': {'newborn': 600, 'crawling': 80, 'firstSteps': 40, 'growing': 15, 'adult': 5},
  'countries': [
    {'code': 'CN', 'name': 'China', 'n': 41},
    {'code': 'RU', 'name': 'Russia', 'n': 28},
    {'code': 'HK', 'name': 'Hong Kong', 'n': 12},
    {'code': '??', 'name': null, 'n': 659},
  ],
  'providers': {'apple': 2, 'email': 17, 'guest': 721},
  'os': {'ios': 70, 'android': 11, '?': 659},
  'bought7': 9,
  'paid7': 0,
  'top_items': [
    {'item_id': 'armchair_sage', 'n': 14},
    {'item_id': 'bunny', 'n': 12},
  ],
  'tz': 'Asia/Shanghai',
};

Json errorsJson() => {
  'groups': [
    {
      'fingerprint': 'a1',
      'kind': 'rive',
      'message': 'Мишка не загрузился',
      'detail': 'bear_girl_v2.riv\n#0 RiveFile.import',
      'screen': 'игровая',
      'source': 'app',
      'count': 4,
      'count24': 4,
      'players': 2,
      'first_at': _t(const Duration(hours: 3)),
      'last_at': _t(const Duration(minutes: 5)),
      'model': 'iPhone 12',
      'os': 'ios',
      'os_version': '17.5',
      'version': '1.0.0',
      'build': '42',
      'status': 'new',
      'fixed_in': null,
    },
    {
      'fingerprint': 'b2',
      'kind': 'server',
      'message': 'Сервер не ответил при входе',
      'detail': 'sync_state · ждали 30 с',
      'screen': null,
      'source': 'app',
      'count': 6,
      'count24': 6,
      'players': 3,
      'first_at': _t(const Duration(hours: 6)),
      'last_at': _t(const Duration(hours: 1)),
      'model': 'Xiaomi 13',
      'os': 'android',
      'os_version': '14',
      'version': '1.0.0',
      'build': '42',
      'status': 'work',
      'fixed_in': null,
    },
    {
      'fingerprint': 'c3',
      'kind': 'push',
      'message': 'Уведомление не доставлено',
      'detail': 'send-push · адрес телефона устарел',
      'source': 'server',
      'count': 1,
      'count24': 0,
      'players': 1,
      'first_at': _t(const Duration(days: 3)),
      'last_at': _t(const Duration(days: 3)),
      'status': 'fixed',
      'fixed_in': '1.0.1',
    },
  ],
  'last24': 10,
  'players24': 5,
  'active24': 120,
  'clean_pct': 96,
};

Catalog sampleCatalog() =>
    Catalog(asMap(jsonDecode(File('assets/catalog.json').readAsStringSync())));

/// Кухня сервера — первая версия (`supabase/seed/kitchen.json`, 0047).
Json seedKitchen() =>
    asMap(jsonDecode(File('../supabase/seed/kitchen.json').readAsStringSync()));

/// Подставной сервер: отдаёт пример и запоминает записи.
class FakeData implements AdminData {
  final writes = <String, Object>{};
  final statuses = <String, String>{};
  Json kitchenJson = seedKitchen();
  final savedKitchens = <Json>[];
  final uploads = <String>[];

  @override
  Future<Json> kitchen() async => kitchenJson;
  @override
  Future<Json> saveKitchen(Json kitchen) async {
    // Тот же JSON, что ушёл бы на сервер, — через кодирование, как по сети.
    final sent = asMap(jsonDecode(jsonEncode(kitchen)));
    savedKitchens.add(sent);
    kitchenJson = sent;
    return sent;
  }
  @override
  Future<String> uploadKitchenImage(String folder, String id, Uint8List bytes, {required String ext}) async {
    final url = 'https://example.supabase.co/storage/v1/object/public/kitchen/$folder/$id-1.$ext';
    uploads.add(url);
    return url;
  }

  @override
  Future<Overview> overview({required String tz, required int days}) async => Overview(overviewJson());
  @override
  Future<PlayersPage> players({String filter = 'all', String? search, int limit = 50, int offset = 0}) async =>
      PlayersPage(offset > 0 ? {...playersJson(), 'items': <Json>[]} : playersJson());
  @override
  Future<PlayerCard> player(String id) async => PlayerCard(playerJson());
  @override
  Future<ErrorsPage> errors({String status = 'all'}) async => ErrorsPage(errorsJson());
  @override
  Future<List<ErrorEvent>> errorEvents(String fingerprint) async => [
    ErrorEvent({
      'message': 'Мишка не загрузился',
      'player_id': 'fb928ad8-866f-4dc3-8eff-10f352c66844',
      'device_model': 'iPhone 12',
      'os_name': 'ios',
      'os_version': '17.5',
      'app_version': '1.0.0',
      'app_build': '42',
      'happened_at': _t(const Duration(minutes: 5)),
    }),
  ];
  @override
  Future<void> setErrorStatus(String fingerprint, String status, {String? fixedIn}) async =>
      statuses[fingerprint] = status;
  @override
  Future<Map<String, int>> itemStats() async => {'wall_clouds': 34, 'wall_forest': 21, 'bunny': 12};
  @override
  Future<Json> config(String key) async => switch (key) {
    'item_prices' => {'wall_clouds': 60, 'wall_forest': 60},
    'item_overrides' => {
      'wall_sprigs': {'hidden': true},
    },
    _ => {},
  };
  @override
  Future<void> writeConfig(String key, Object value) async => writes[key] = value;
  @override
  Future<List<Json>> invites() async => [
    {'email': 'boss@example.com', 'role': 'admin'},
  ];
  @override
  Future<void> invite(String email, String role) async {}
  @override
  Future<void> uninvite(String email) async {}
  @override
  Future<List<Json>> nameQueue() async => [];
  @override
  Future<void> decideName(Object id, String status) async {}
  @override
  Future<List<Json>> blocklist() async => [];
  @override
  Future<void> addBlocked(String pattern, String locale) async {}
  @override
  Future<void> removeBlocked(Object id) async {}
  @override
  Future<List<Json>> history() async => [];
  @override
  Future<List<Json>> pushLog() async => [];
  @override
  Future<Json> sendPush({required String kind, required Map<String, String> title,
      required Map<String, String> body, required bool dryRun}) async => {'configured': true, 'recipients': 5};
}
