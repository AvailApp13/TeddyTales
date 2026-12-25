import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pet_snapshot.dart';

/// Последнее состояние, сохранённое на устройстве (КП 1.1).
///
/// Без него «работает без сети» означало бы «открывается с нуля»: приложение
/// показывало бы чужого новорождённого мишку вместо своего подросшего. Здесь
/// лежит снимок последнего удачного ответа сервера — тот самый, который
/// игрок видел в прошлый раз.
///
/// Это именно кеш, а не хранилище прогресса. Он никогда не отправляется
/// обратно и не считается истиной: как только сервер отвечает, его ответ
/// главнее. Разойтись они могут только в одну сторону — кеш отстаёт.
///
/// Показатели в кеше устаревают, и это нормально. Они хранятся вместе с
/// моментом, на который верны (КП 1.5): вернувшись в сеть, приложение
/// получит пересчитанные, а до тех пор локальный таймер сползает от
/// сохранённых — ровно так же, как считал бы сервер.
class LocalCache {
  LocalCache(this._prefs);

  static const String _key = 'teddytales.snapshot.v1';
  static const String _settingsKey = 'teddytales.settings.v1';

  /// Настройки этого телефона: язык, какие уведомления включены, тихие
  /// часы (КП 13.2, 14.2, 16.1). Раньше жили только в памяти и
  /// сбрасывались при каждом запуске (проверка 17.11). Пусто — не меняли.
  Map<String, dynamic> loadSettings() {
    final text = _prefs.getString(_settingsKey);
    if (text == null) return const {};
    try {
      final json = jsonDecode(text);
      return json is Map ? Map<String, dynamic>.from(json) : const {};
    } on Object catch (_) {
      return const {};
    }
  }

  Future<void> saveSettings(Map<String, dynamic> settings) async {
    try {
      await _prefs.setString(_settingsKey, jsonEncode(settings));
    } on Object catch (error) {
      debugPrint('[TeddyTales] настройки не сохранились: $error');
    }
  }

  static const String _outboxKey = 'teddytales.outbox.v1';

  /// Что сделано без связи и ещё не дошло до сервера (`Outbox`): уровни
  /// обучения и расстановка — переживают перезапуск (макет 12.12, п. 6).
  /// `null` — ничего не ждёт.
  Map<String, dynamic>? loadOutbox() {
    final text = _prefs.getString(_outboxKey);
    if (text == null) return null;
    try {
      final json = jsonDecode(text);
      return json is Map ? Map<String, dynamic>.from(json) : null;
    } on Object catch (_) {
      return null;
    }
  }

  /// [outbox] = `null` — всё дошло, запись стирается.
  Future<void> saveOutbox(Map<String, dynamic>? outbox) async {
    try {
      if (outbox == null) {
        await _prefs.remove(_outboxKey);
      } else {
        await _prefs.setString(_outboxKey, jsonEncode(outbox));
      }
    } on Object catch (error) {
      debugPrint('[TeddyTales] отложенное не сохранилось: $error');
    }
  }

  static const String _birthSeenKey = 'teddytales.birth_seen.v1';
  static const String _birthMovieSeenKey = 'teddytales.birth_movie_seen.v1';
  static const String _lastSeenKey = 'teddytales.last_seen.v1';

  /// Карточку «Родился малыш!» этому мишке уже показывали (U-08, заказчик
  /// 06.12: показывать один раз, дальше только напоминать про имя).
  /// [pet] — id мишки на сервере.
  bool birthSeen(String pet) =>
      (_prefs.getStringList(_birthSeenKey) ?? const []).contains(pet);

  Future<void> markBirthSeen(String pet) => _markPet(_birthSeenKey, pet);

  /// Ролик рождения этому мишке уже показывали (раскадровка 12.12): ролик —
  /// один раз, даже если карточку после него не закрыли.
  bool birthMovieSeen(String pet) =>
      (_prefs.getStringList(_birthMovieSeenKey) ?? const []).contains(pet);

  Future<void> markBirthMovieSeen(String pet) =>
      _markPet(_birthMovieSeenKey, pet);

  Future<void> _markPet(String key, String pet) async {
    final seen = _prefs.getStringList(key) ?? const <String>[];
    if (seen.contains(pet)) return;
    try {
      // Последние несколько мишек: на одном телефоне могут входить разные
      // люди, список не растёт без конца.
      final next = [...seen, pet];
      await _prefs.setStringList(
        key,
        next.sublist(next.length > 8 ? next.length - 8 : 0),
      );
    } on Object catch (error) {
      debugPrint('[TeddyTales] отметка рождения не сохранилась: $error');
    }
  }

  /// Когда игрок был в игре в последний раз (U-42). `null` — не знаем.
  DateTime? lastSeen() =>
      DateTime.tryParse(_prefs.getString(_lastSeenKey) ?? '');

  Future<void> markSeen(DateTime at) async {
    try {
      await _prefs.setString(_lastSeenKey, at.toUtc().toIso8601String());
    } on Object catch (error) {
      debugPrint('[TeddyTales] время визита не сохранилось: $error');
    }
  }

  static Future<LocalCache?> open() async {
    try {
      return LocalCache(await SharedPreferences.getInstance());
    } on Object catch (error) {
      // Хранилище может не подняться: нет прав, переполнен диск, странная
      // сборка. Это не повод не запускать игру.
      debugPrint('[TeddyTales] кеш недоступен: $error');
      return null;
    }
  }

  final SharedPreferences _prefs;

  /// Кладёт снимок. Ошибки записи глотаются намеренно: не сохранился кеш —
  /// потеряется скорость запуска, но не данные, они на сервере.
  Future<void> save(PetSnapshot snapshot) async {
    try {
      await _prefs.setString(_key, jsonEncode(_toJson(snapshot)));
    } on Object catch (error) {
      debugPrint('[TeddyTales] снимок не сохранился: $error');
    }
  }

  /// Читает снимок. `null` — кеша нет или он битый.
  PetSnapshot? load() {
    final text = _prefs.getString(_key);
    if (text == null) return null;
    try {
      final json = jsonDecode(text);
      if (json is! Map) return null;
      return PetSnapshot.fromJson(Map<String, dynamic>.from(json));
    } on Object catch (error) {
      // Битый кеш выбрасываем: разбирать его по кускам — верный способ
      // показать игроку половину чужого состояния.
      debugPrint('[TeddyTales] кеш испорчен, выбрасываю: $error');
      unawaited(clear());
      return null;
    }
  }

  Future<void> clear() async {
    try {
      await _prefs.remove(_key);
    } on Object catch (_) {
      // Уже неважно.
    }
  }

  /// Снимок в тот же вид, в каком его присылает сервер.
  ///
  /// Форма общая намеренно: разбор один на оба источника, и структура кеша
  /// не может незаметно разойтись со структурой ответа.
  static Map<String, dynamic> _toJson(PetSnapshot s) => {
    'server_time': s.serverTime.toIso8601String(),
    'pet': {
      'id': s.petId,
      'name': s.profile.name,
      'birth_at': s.profile.birthAt.toIso8601String(),
      'skin': s.profile.skin.name,
      'zodiac': s.profile.zodiac?.name,
      'birth_height_cm': s.profile.birthHeightCm,
      'birth_weight_g': s.profile.birthWeightG,
      'stage': s.state.stage.name,
      'trait': s.state.trait.name,
      // Точного момента кеш не знает — важно лишь, что имя уже давали.
      'named_at': s.named ? s.serverTime.toIso8601String() : null,
    },
    'account': {
      'coins': s.profile.coins,
      'is_anonymous': s.account.isAnonymous,
      'email': s.account.email,
      'providers': s.account.providers.toList(),
      'player_age': s.account.playerAge,
      'locale': s.account.locale,
      'locale_chosen': s.account.localeChosen,
      'registered_at': s.account.registeredAt?.toIso8601String(),
      'email_confirmed': s.account.emailConfirmed,
    },
    'stats': {
      'food': s.state.stats.food,
      'hygiene': s.state.stats.hygiene,
      'sleep': s.state.stats.sleep,
      'play': s.state.stats.play,
      'love': s.state.stats.love,
    },
    'outfit': {
      'outfit_id': s.state.outfit.outfitId,
      'top_id': s.state.outfit.topId,
      'bottom_id': s.state.outfit.bottomId,
      'headwear_id': s.state.outfit.headwearId,
      'shoes_id': s.state.outfit.shoesId,
      'accessory_id': s.state.outfit.accessoryId,
    },
    'inventory': s.inventory.toList(),
    'placed': s.placed.toList(),
    'slots': s.slots,
    'edu': s.eduProgress,
    'asleep': s.asleep,
    'daily': s.daily.toJson(),
    'rates': s.rates,
    'growth': {
      'progress': s.growth.progress,
      'next_stage_at': s.growth.nextStageAt?.toIso8601String(),
    },
    'zodiac_inclinations': {
      for (final e in s.inclinations.entries) e.key.name: e.value,
    },
  };
}
