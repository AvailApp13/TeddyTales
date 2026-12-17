import 'format.dart';

typedef Json = Map<String, dynamic>;

Json asMap(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Json> asList(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Json>[];

Map<String, int> asCounts(Object? v) {
  final m = asMap(v);
  return {for (final e in m.entries) e.key: toInt(e.value)};
}

/// Сводка дашборда — ответ `admin_overview`.
class Overview {
  Overview(Json j)
    : players = toInt(j['players']),
      new24 = toInt(j['new24']),
      online = toInt(j['online']),
      registered = toInt(j['registered']),
      d1 = j['d1'] == null ? null : toInt(j['d1']),
      series = asList(j['series'])
          .map((e) => DayPoint(
                DateTime.tryParse('${e['day']}') ?? DateTime(2000),
                toInt(e['new']),
                toInt(e['active']),
              ))
          .toList(),
      skins = asCounts(j['skins']),
      stages = asCounts(j['stages']),
      countries = asList(j['countries'])
          .map((e) => CountryCount(str(e['code']) ?? '??', str(e['name']), toInt(e['n'])))
          .toList(),
      providers = asCounts(j['providers']),
      os = asCounts(j['os']),
      bought7 = toInt(j['bought7']),
      paid7 = toInt(j['paid7']),
      topItems = asList(j['top_items'])
          .map((e) => MapEntry(str(e['item_id']) ?? '?', toInt(e['n'])))
          .toList();

  final int players, new24, online, registered;
  final int? d1;
  final List<DayPoint> series;
  final Map<String, int> skins, stages, providers, os;
  final List<CountryCount> countries;
  final int bought7, paid7;
  final List<MapEntry<String, int>> topItems;
}

class DayPoint {
  const DayPoint(this.day, this.newPlayers, this.active);
  final DateTime day;
  final int newPlayers, active;
}

class CountryCount {
  const CountryCount(this.code, this.english, this.n);
  final String code;
  final String? english;
  final int n;
}

/// Строка списка игроков — элемент `admin_players.items`.
class PlayerRow {
  PlayerRow(Json j)
    : id = '${j['id']}',
      createdAt = parseTime(j['created_at']),
      lastSeenAt = parseTime(j['last_seen_at']),
      onlineAt = parseTime(j['online_at']),
      online = j['online'] == true,
      appSeconds = toInt(j['app_seconds']),
      coins = toInt(j['coins']),
      countryCode = str(j['country_code']),
      countryEnglish = str(j['country_name']),
      city = str(j['city']),
      os = str(j['os_name']),
      email = str(j['email']),
      provider = str(j['provider']) ?? 'guest',
      petName = str(j['pet_name']),
      skin = str(j['skin']),
      stage = str(j['stage']),
      bought = toInt(j['bought']) + toInt(j['paid']);

  final String id;
  final DateTime? createdAt, lastSeenAt, onlineAt;
  final bool online;
  final int appSeconds, coins, bought;
  final String? countryCode, countryEnglish, city, os, email, petName, skin, stage;
  final String provider;

  bool isNew(DateTime now) =>
      createdAt != null && now.difference(createdAt!) < const Duration(hours: 24);

  DateTime? get seenAt => onlineAt ?? lastSeenAt;
}

class PlayersPage {
  PlayersPage(Json j)
    : total = toInt(j['total']),
      items = asList(j['items']).map(PlayerRow.new).toList(),
      all = toInt(j['all']),
      new24 = toInt(j['new24']),
      online = toInt(j['online']),
      buyers = toInt(j['buyers']),
      boys = toInt(j['boys']),
      girls = toInt(j['girls']);

  final int total, all, new24, online, buyers, boys, girls;
  final List<PlayerRow> items;
}

/// Карточка игрока — ответ `admin_player`.
class PlayerCard {
  PlayerCard(Json j)
    : player = asMap(j['player']),
      pet = asMap(j['pet']),
      stats = asMap(j['stats']),
      online = j['online'] == true,
      email = str(j['email']),
      emailConfirmed = j['email_confirmed'] == true,
      provider = str(j['provider']) ?? 'guest',
      lastSignInAt = parseTime(j['last_sign_in_at']),
      items = asList(j['items']),
      payments = asList(j['payments']),
      push = asList(j['push']),
      invitedBy = str(j['invited_by']),
      invited = toInt(j['invited']),
      tasksDone = toInt(asMap(j['tasks_today'])['done']),
      tasksTotal = toInt(asMap(j['tasks_today'])['total']),
      eduLevels = toInt(j['edu_levels']),
      days = toInt(j['days']),
      errors7 = toInt(j['errors7']);

  final Json player, pet, stats;
  final bool online, emailConfirmed;
  final String? email, invitedBy;
  final String provider;
  final DateTime? lastSignInAt;
  final List<Json> items, payments, push;
  final int invited, tasksDone, tasksTotal, eduLevels, days, errors7;

  String get id => '${player['id'] ?? ''}';
  String? get petName => str(pet['name']);
  String? get skin => str(pet['skin']);
  String? get stage => str(pet['stage']);
  DateTime? get birthAt => parseTime(pet['birth_at']);
  DateTime? get stageSince => parseTime(pet['stage_changed_at']);
  DateTime? get createdAt => parseTime(player['created_at']);
  DateTime? get lastSeenAt => parseTime(player['last_seen_at']);
  DateTime? get onlineAt => parseTime(player['online_at']);
  int get coins => toInt(player['coins']);
  int get appSeconds => toInt(player['app_seconds']);
  int get sessions => toInt(player['sessions']);
  String? get countryCode => str(player['country_code']);
  String? get countryEnglish => str(player['country_name']);
  String? get city => str(player['city']);
  String? get locale => str(player['locale']);
  Object? get tzOffset => player['tz_offset_min'];

  /// Купленное: вещи не из бесплатного набора и платежи.
  List<Json> get bought => items.where((i) => i['source'] != 'free').toList();
  int get boughtCount => bought.length + payments.where((p) => p['status'] == 'verified').length;

  double? stat(String key) => toDouble(stats[key]);
}

/// Группа одинаковых ошибок — элемент `admin_errors.groups`.
class ErrorGroup {
  ErrorGroup(Json j)
    : fingerprint = '${j['fingerprint']}',
      kind = str(j['kind']) ?? 'app',
      message = str(j['message']) ?? '?',
      detail = str(j['detail']),
      screen = str(j['screen']),
      source = str(j['source']) ?? 'app',
      count = toInt(j['count']),
      count24 = toInt(j['count24']),
      players = toInt(j['players']),
      firstAt = parseTime(j['first_at']),
      lastAt = parseTime(j['last_at']),
      model = str(j['model']),
      os = str(j['os']),
      osVersion = str(j['os_version']),
      version = str(j['version']),
      build = str(j['build']),
      status = str(j['status']) ?? 'new',
      fixedIn = str(j['fixed_in']);

  final String fingerprint, kind, message, source, status;
  final String? detail, screen, model, os, osVersion, version, build, fixedIn;
  final int count, count24, players;
  final DateTime? firstAt, lastAt;

  /// Первая строка места ошибки — подзаголовок карточки.
  String get where {
    final parts = <String>[
      if (detail != null) detail!.split('\n').first.trim(),
      if (os != null) '${osName(os)}${osVersion != null ? ' $osVersion' : ''}',
      if (version != null) '$version${build != null ? ' ($build)' : ''}',
    ].where((s) => s.isNotEmpty).toList();
    return parts.join(' · ');
  }
}

class ErrorsPage {
  ErrorsPage(Json j)
    : groups = asList(j['groups']).map(ErrorGroup.new).toList(),
      last24 = toInt(j['last24']),
      players24 = toInt(j['players24']),
      active24 = toInt(j['active24']),
      cleanPct = j['clean_pct'] == null ? null : toInt(j['clean_pct']);

  final List<ErrorGroup> groups;
  final int last24, players24, active24;
  final int? cleanPct;

  int get newCount => groups.where((g) => g.status == 'new').length;
}

class ErrorEvent {
  ErrorEvent(Json j)
    : message = str(j['message']) ?? '?',
      detail = str(j['detail']),
      screen = str(j['screen']),
      playerId = str(j['player_id']),
      model = str(j['device_model']),
      os = str(j['os_name']),
      osVersion = str(j['os_version']),
      version = str(j['app_version']),
      build = str(j['app_build']),
      at = parseTime(j['happened_at']);

  final String message;
  final String? detail, screen, playerId, model, os, osVersion, version, build;
  final DateTime? at;
}

/// Вещь каталога игры — `assets/catalog.json` (`tool/admin_catalog.py`).
class CatalogItem {
  CatalogItem(Json j)
    : id = '${j['id']}',
      group = str(j['group']),
      kind = str(j['kind']),
      section = str(j['section']),
      title = str(j['title']) ?? '${j['id']}',
      price = toInt(j['price']),
      image = str(j['image']),
      withdrawn = j['withdrawn'] == true,
      wearable = j['wearable'] == true;

  final String id, title;
  final String? group, kind, section, image;
  final int price;
  final bool withdrawn, wearable;

  /// Видна во вкладке «Товары»: есть раздел и картинка, не снята.
  bool get listed => section != null && image != null && !withdrawn;
}

/// Вещь одежды — картинок ещё нет, вместо них значок (`icon`).
class ClothesItem {
  ClothesItem(Json j)
    : id = '${j['id']}',
      group = str(j['group']) ?? '',
      kind = str(j['kind']) ?? '',
      title = str(j['title']) ?? '${j['id']}',
      price = toInt(j['price']),
      suitsFrom = str(j['suitsFrom']) ?? 'newborn',
      icon = str(j['icon']) ?? '👕';

  final String id, group, kind, title, suitsFrom, icon;
  final int price;

  /// Головной убор — проверить, что не зелёный (Китай, 绿帽子).
  bool get headwear => kind == 'headwear';
}

/// Вариант ванной: стена, пол или коврик (`lib/game/bath_layers.dart`).
/// Ключ цены и показа — `bath_<слой>`.
class BathItem {
  BathItem(Json j)
    : id = '${j['id']}',
      layer = str(j['layer']) ?? '',
      kind = str(j['kind']) ?? '',
      title = str(j['title']) ?? '${j['id']}',
      price = toInt(j['price']),
      image = str(j['image']),
      isDefault = j['default'] == true;

  final String id, layer, kind, title;
  final String? image;
  final int price;
  final bool isDefault;
}

class Catalog {
  Catalog(Json j)
    : sections = asList(j['sections'])
          .map((e) => MapEntry('${e['key']}', '${e['title']}'))
          .toList(),
      items = asList(j['items']).map(CatalogItem.new).toList(),
      clothesGroups = asList(j['clothesGroups'])
          .map((e) => MapEntry('${e['key']}', '${e['title']}'))
          .toList(),
      clothes = asList(j['clothes']).map(ClothesItem.new).toList(),
      bath = asList(j['bath']).map(BathItem.new).toList() {
    for (final i in items) {
      byId[i.id] = i;
    }
  }

  final List<MapEntry<String, String>> sections;
  final List<CatalogItem> items;
  final List<MapEntry<String, String>> clothesGroups;
  final List<ClothesItem> clothes;
  final List<BathItem> bath;

  /// Все вещи игровой с картинкой в разделах «Товаров».
  int get roomCount => items.where((i) => i.listed && i.section != null).length;
  final Map<String, CatalogItem> byId = {};

  String titleOf(String id) => byId[id]?.title ?? id;

  List<CatalogItem> inSection(String key) =>
      items.where((i) => i.listed && i.section == key).toList();
}
