import 'dart:async';

import '../game/learning_content.dart' show eduLevelsPerCategory;
import 'local_cache.dart';
import 'pet_snapshot.dart';
import 'progress_store.dart';

/// Что сделано без связи и ещё не дошло до сервера: пройденные уровни
/// обучения и расстановка вещей (КП 1.1; макет быстрого запуска 12.12,
/// п. 6).
///
/// До этого они уходили одним запросом: не дошёл — пропал. Уровень без
/// связи на сервер не попадал вовсе, и следующий ответ сервера откатывал
/// монеты за него у игрока на глазах; расстановка без связи после
/// перезапуска возвращалась к прежней. Теперь действие сначала ложится сюда
/// и на телефон ([LocalCache]), а уходит на сервер, когда он отвечает
/// (`ProgressSync.flushOutbox`): сразу, после позднего подключения, при
/// возвращении в приложение. Закрыли приложение до связи — дошлётся при
/// следующем запуске.
///
/// Дважды не начисляется — это держит сервер, а не телефон:
/// - уровень сервер оплачивает, только если он новый (`complete_level`,
///   миграция 0010: `p_level >= levels_done`); тот же уровень второй раз —
///   без монет;
/// - место вещи — запись строки `room_layout` (upsert или delete): повтор
///   даёт тот же итог.
///
/// Уход, блюда и рецепты сюда не попадают — их очередь в памяти
/// (`ProgressSync._queue`): блюдо и рецепт сервер от повтора не защищает
/// (макет, «Риски»).
class Outbox {
  /// Только в памяти: гость без учётки, тесты. Перезапуск не переживает.
  Outbox.memory() : player = null, _cache = null;

  Outbox._(this.player, this._cache, Iterable<OutboxEntry> entries) {
    _entries.addAll(entries);
  }

  /// Отложенное игрока [player] с телефона. Отложенное другой учётки (на
  /// телефоне входил другой человек) стирается: под этим входом его слать
  /// нельзя.
  factory Outbox.open(LocalCache? cache, String player) {
    final saved = cache?.loadOutbox();
    if (saved == null) return Outbox._(player, cache, const []);
    if (saved['player'] != player) {
      unawaited(cache!.saveOutbox(null));
      return Outbox._(player, cache, const []);
    }
    final list = saved['entries'];
    return Outbox._(player, cache, [
      for (final json in list is List ? list : const [])
        if (OutboxEntry.fromJson(json) case final entry?) entry,
    ]);
  }

  /// Чьё это отложенное. `null` — только в памяти.
  final String? player;
  final LocalCache? _cache;
  final List<OutboxEntry> _entries = [];

  List<OutboxEntry> get entries => List.unmodifiable(_entries);
  bool get isEmpty => _entries.isEmpty;
  bool get isNotEmpty => _entries.isNotEmpty;

  /// Что уходит следующим: порядок — как делал игрок.
  OutboxEntry? get first => _entries.isEmpty ? null : _entries.first;

  /// Пройден уровень. [reward] — сколько монет за новый уровень показал
  /// экран (`GameState.completeLevel`). Тот же уровень, ещё не ушедший, —
  /// не дублируется.
  void addLevel(String category, int level, int reward) {
    final known = _entries.any(
      (e) => e is LevelEntry && e.category == category && e.level == level,
    );
    if (known) return;
    _entries.add(LevelEntry(category: category, level: level, reward: reward));
    _save();
  }

  /// Вещь поставлена в место [slot] или убрана. Для сервера важен только
  /// последний шаг с вещью (строка `room_layout` на вещь одна, другие вещи
  /// на неё не влияют) — прежние шаги с той же вещью, ещё не ушедшие,
  /// снимаются: отложенное не растёт от перестановок.
  void addPlace(String item, {required bool placed, String? slot}) {
    _entries.removeWhere((e) => e is PlaceEntry && e.item == item);
    _entries.add(PlaceEntry(item: item, placed: placed, slot: slot));
    _save();
  }

  /// Дошло до сервера (или сервер отказал по существу — [refused]).
  void remove(OutboxEntry entry) {
    if (_entries.remove(entry)) _save();
  }

  /// Снимок сервера (или кеша) с тем, что ещё не дошло: вещи — на своих
  /// местах, уровни пройдены, монеты за новые уровни — на балансе. Так
  /// ответ сервера, пришедший раньше уровня, не откатывает монеты и
  /// прогресс на глазах, а запуск без связи показывает то, что игрок видел
  /// перед закрытием.
  ///
  /// Монеты — по правилу сервера (`complete_level`): за уровень, который
  /// снимок ещё не засчитал (`уровень >= пройдено`). Ответ на сам уровень
  /// уже засчитал его — второй раз он не прибавляется.
  PetSnapshot overlay(PetSnapshot snapshot) {
    if (_entries.isEmpty) return snapshot;
    final placed = {...snapshot.placed};
    final slots = {...snapshot.slots};
    final edu = {...snapshot.eduProgress};
    var coins = snapshot.profile.coins;
    for (final entry in _entries) {
      switch (entry) {
        case LevelEntry(:final category, :final level, :final reward):
          final done = edu[category] ?? 0;
          if (level >= done) {
            edu[category] = done + 1 > eduLevelsPerCategory
                ? eduLevelsPerCategory
                : done + 1;
            coins += reward;
          }
        case PlaceEntry(:final item, placed: final on, :final slot):
          // Как `MemoryStore.setPlaced` и сама комната: вещь в одном месте.
          slots.removeWhere((_, value) => value == item);
          if (on) {
            placed.add(item);
            if (slot != null) slots[slot] = item;
          } else {
            placed.remove(item);
          }
      }
    }
    return snapshot.copyWith(
      placed: placed,
      slots: slots,
      eduProgress: edu,
      profile: snapshot.profile.copyWith(coins: coins),
    );
  }

  /// Сервер ответил и отказал по существу — повтор не поможет: отказ
  /// функции (TT403 «не ваш мишка» и др.), запрет базы (42501 — вещи нет в
  /// инвентаре, политика `room_layout_all`). Такое действие снимается, чтобы
  /// не держать остальные.
  ///
  /// Не отказ: нет связи (кода нет), сбой шлюза (код — три цифры HTTP: 502,
  /// 503, 504…) и просроченный вход (PGRST301…) — действие ждёт и уходит
  /// позже.
  static bool refused(Object error) {
    if (error is! ProgressStoreException) return false;
    final code = error.code;
    if (code == null) return false;
    if (RegExp(r'^\d{3}$').hasMatch(code)) return false;
    return !code.startsWith('PGRST3');
  }

  void _save() {
    final cache = _cache;
    final player = this.player;
    if (cache == null || player == null) return;
    unawaited(
      cache.saveOutbox(
        _entries.isEmpty
            ? null
            : {
                'player': player,
                'entries': [for (final entry in _entries) entry.toJson()],
              },
      ),
    );
  }
}

/// Одно отложенное действие.
sealed class OutboxEntry {
  const OutboxEntry();

  Map<String, dynamic> toJson();

  /// `null` — запись битая или из будущей версии: такую пропускаем, а не
  /// роняем запуск.
  static OutboxEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    switch (json['kind']) {
      case 'level':
        final category = json['category'];
        final level = json['level'];
        final reward = json['reward'];
        if (category is! String || level is! int) return null;
        return LevelEntry(
          category: category,
          level: level,
          reward: reward is int ? reward : 0,
        );
      case 'place':
        final item = json['item'];
        final placed = json['placed'];
        final slot = json['slot'];
        if (item is! String || placed is! bool) return null;
        return PlaceEntry(
          item: item,
          placed: placed,
          slot: slot is String ? slot : null,
        );
    }
    return null;
  }
}

/// Пройденный уровень обучения (КП 9.5) — `complete_level`.
final class LevelEntry extends OutboxEntry {
  const LevelEntry({
    required this.category,
    required this.level,
    required this.reward,
  });

  final String category;
  final int level;

  /// Монеты за новый уровень, как их показал экран.
  final int reward;

  @override
  Map<String, dynamic> toJson() => {
    'kind': 'level',
    'category': category,
    'level': level,
    'reward': reward,
  };
}

/// Вещь поставлена или убрана (КП 10.7) — строка `room_layout`.
final class PlaceEntry extends OutboxEntry {
  const PlaceEntry({required this.item, required this.placed, this.slot});

  final String item;
  final bool placed;

  /// Место в игровой; у стен и пола места нет.
  final String? slot;

  @override
  Map<String, dynamic> toJson() => {
    'kind': 'place',
    'item': item,
    'placed': placed,
    if (slot != null) 'slot': slot,
  };
}
