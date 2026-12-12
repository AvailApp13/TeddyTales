import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/backend/bootstrap.dart';
import 'package:teddy_tales/backend/local_cache.dart';
import 'package:teddy_tales/backend/outbox.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/backend/progress_store.dart';
import 'package:teddy_tales/backend/progress_sync.dart';
import 'package:teddy_tales/backend/supabase_store.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/scene_label.dart';

/// Работа без сети после быстрого запуска (КП 1.1; макет 12.12, пункты 5–6,
/// тесты — пункт 8). Сеть подменена: сервер отвечает через заданное время,
/// падает «нет сети» или молчит; время идёт в `fakeAsync` — настоящей сети
/// в тестах нет.
///
/// - п. 5: шкалы из кеша досчитываются до «сейчас» по скоростям сервера,
///   кольца встают на ответ сервера плавно (300 мс);
/// - п. 6: уровень обучения и расстановка без связи ждут на телефоне
///   (`Outbox`), переживают перезапуск и досылаются; монеты и прогресс не
///   откатываются на глазах; дважды сервер не начисляет.

/// Сервер в миниатюре: кошелёк, пройденные уровни, `room_layout`. Уровень
/// оплачивает по правилу `complete_level` (миграция 0010): только новый.
class _Server implements BootBackend {
  _Server({this.loadTakes = Duration.zero});

  /// Сколько идёт `open_account`; `null` — сервер молчит.
  Duration? loadTakes;

  /// Нет сети: запросы падают без кода.
  bool down = false;

  /// Ответ на уровень теряется по дороге: сервер засчитал, телефон не узнал.
  bool loseLevelAnswer = false;

  int coins = 100;
  final Map<String, int> edu = {'colors': 2};
  final Set<String> inventory = {
    'rug',
    'rug_cloud',
    'lamp',
    'wall_rose',
    'floor_wood',
  };

  /// `room_layout`: вещь → место (у стен и пола места нет).
  final Map<String, String?> layout = {
    'rug': 'nursery.rug',
    'wall_rose': null,
    'floor_wood': null,
  };

  /// Что у сервера просили — по порядку.
  final List<String> calls = [];

  PetSnapshot get snapshot => PetSnapshot(
    petId: 'pet-1',
    profile: PetProfile(
      name: 'Тедди',
      birthAt: DateTime.utc(2026, 12, 1),
      coins: coins,
    ),
    state: const BearState(
      stage: BearStage.growing,
      stats: BearCareStats(food: 50, hygiene: 50, sleep: 50, play: 50),
    ),
    inventory: {...inventory},
    placed: {...layout.keys},
    slots: {
      for (final MapEntry(key: item, value: slot) in layout.entries)
        if (slot != null) slot: item,
    },
    eduProgress: {...edu},
    serverTime: clock.now().toUtc(),
    rates: _rates,
  );

  @override
  bool get isSignedIn => true;

  @override
  String? get playerId => 'player-1';

  @override
  Future<void> signIn() async {}

  @override
  Future<PetSnapshot> load() async {
    calls.add('load');
    final takes = loadTakes;
    if (takes == null) await Completer<void>().future;
    await Future<void>.delayed(takes!);
    _net();
    return snapshot;
  }

  @override
  Future<PetSnapshot> completeLevel(String categoryId, int level) async {
    _net();
    calls.add('level $categoryId $level');
    final done = edu[categoryId] ?? 0;
    if (level >= done) {
      edu[categoryId] = math.min(10, done + 1);
      coins += 10;
    }
    if (loseLevelAnswer) {
      loseLevelAnswer = false;
      throw const ProgressStoreException('ответ потерялся');
    }
    return snapshot;
  }

  @override
  Future<void> setPlaced(
    String itemId, {
    required bool placed,
    String? slot,
  }) async {
    _net();
    calls.add('place $itemId ${placed ? slot ?? 'on' : 'off'}');
    if (!placed) {
      layout.remove(itemId);
      return;
    }
    // Политика `room_layout_all`: место — только у вещи из инвентаря.
    if (!inventory.contains(itemId)) {
      throw const ProgressStoreException('row-level security', code: '42501');
    }
    layout[itemId] = slot;
  }

  @override
  Future<PetSnapshot> recordCare(BearAction action) async {
    _net();
    calls.add('care ${action.name}');
    return snapshot;
  }

  void _net() {
    if (down) throw const ProgressStoreException('нет сети');
  }

  // Остальное здесь не нужно: позвали — тест падает и видно, что.
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// Скорости сервера, % шкалы в час (`needs_now`).
const Map<String, double> _rates = {
  'food': 6,
  'hygiene': 3,
  'sleep': 4,
  'play': 5,
  'love': 2,
  'floor': 20,
};

/// Последний ответ сервера на телефоне: снят в 08:00.
PetSnapshot _saved({int coins = 100}) => PetSnapshot(
  petId: 'pet-1',
  profile: PetProfile(
    name: 'Тедди',
    birthAt: DateTime.utc(2026, 12, 1),
    coins: coins,
  ),
  state: const BearState(
    stage: BearStage.growing,
    stats: BearCareStats(food: 80, hygiene: 70, sleep: 60, play: 50, love: 90),
  ),
  inventory: const {'rug', 'rug_cloud', 'lamp', 'wall_rose', 'floor_wood'},
  placed: const {'rug', 'wall_rose', 'floor_wood'},
  slots: const {'nursery.rug': 'rug'},
  eduProgress: const {'colors': 2},
  serverTime: DateTime.utc(2026, 12, 12, 8),
  rates: _rates,
);

Future<LocalCache> _cache({PetSnapshot? saved}) async {
  final cache = LocalCache(await SharedPreferences.getInstance());
  if (saved != null) await cache.save(saved);
  return cache;
}

/// Запуск в подменённом времени.
BootResult _boot(FakeAsync async, _Server server, LocalCache cache) {
  BootResult? result;
  unawaited(
    Bootstrap.start(
      connect: () async => server,
      openCache: () async => cache,
    ).then((boot) => result = boot),
  );
  final started = async.elapsed;
  while (result == null &&
      async.elapsed - started < const Duration(minutes: 1)) {
    async.elapse(const Duration(milliseconds: 100));
  }
  return result!;
}

/// Игра поверх запуска — как её собирает `main.dart`: мишка, игра и мост с
/// отложенным запуска; при старте мост досылает накопленное (`retry`), а
/// запуск из кеша дожидается начатого запроса (`reconnect`).
({BearController bear, GameState game, ProgressSync sync}) _app(
  BootResult boot,
  _Server server,
) {
  final snapshot = boot.snapshot;
  final bear = BearController(
    initialState: snapshot.state,
    decay: snapshot.decay ?? const BearDecayConfig(),
  );
  final game = GameState(
    bear: bear,
    profile: snapshot.profile,
    walletFloor: 0,
    owned: snapshot.inventory,
    placed: snapshot.placed,
    slots: snapshot.slots,
  )..setEduProgress(snapshot.eduProgress);
  final sync = ProgressSync(
    store: boot.store,
    bear: bear,
    game: game,
    onSnapshot: (s) => boot.cache?.save(s),
    outbox: boot.outbox,
  );
  unawaited(sync.retry());
  if (boot.pendingLoad case final loading?) {
    unawaited(sync.reconnect(server, loading: loading));
  }
  return (bear: bear, game: game, sync: sync);
}

/// Отложенное на телефоне — как его увидит следующий запуск.
List<Object?> _stored(LocalCache cache) =>
    (cache.loadOutbox()?['entries'] as List?) ?? const [];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Шкалы из кеша — до «сейчас» (п. 5)', () {
    test('сервер не успел — шкалы досчитаны по скоростям сервера', () async {
      final cache = await _cache(saved: _saved());
      fakeAsync((async) {
        final boot = _boot(async, _Server(loadTakes: null), cache);
        expect(boot.fromCache, isTrue);
        // С 08:00 прошло 4 ч и 2 с ожидания сервера.
        const hours = 4 + 2 / 3600;
        final stats = boot.snapshot.state.stats;
        expect(stats.food, closeTo(80 - 6 * hours, 1e-6));
        expect(stats.hygiene, closeTo(70 - 3 * hours, 1e-6));
        expect(stats.sleep, closeTo(60 - 4 * hours, 1e-6));
        expect(stats.play, closeTo(50 - 5 * hours, 1e-6));
        expect(stats.love, closeTo(90 - 2 * hours, 1e-6));
        // До 12.12 — 80/70/60/50/90, как в 08:00: при ответе сервера шкалы
        // прыгали на 24 пункта вниз.
      }, initialTime: DateTime.utc(2026, 12, 12, 12));
    });

    test(
      'без сети, 10 ч спустя — не ниже безопасного предела (КП 6.3)',
      () async {
        final cache = await _cache(saved: _saved());
        fakeAsync((async) {
          final server = _Server(loadTakes: const Duration(milliseconds: 100))
            ..down = true;
          final boot = _boot(async, server, cache);
          expect(boot.fromCache, isTrue);
          expect(boot.pendingLoad, isNull, reason: 'запрос упал сразу');
          final stats = boot.snapshot.state.stats;
          expect(stats.food, closeTo(20, 0.01));
          expect(stats.play, 20, reason: '50 − 50 — но не ниже 20');
          expect(stats.hygiene, closeTo(40, 0.01));
          expect(stats.love, closeTo(70, 0.01));
        }, initialTime: DateTime.utc(2026, 12, 12, 18));
      },
    );

    test('часы телефона отстали — шкалы как в кеше, не растут', () {
      final saved = _saved();
      final same = Bootstrap.caughtUp(saved, DateTime.utc(2026, 12, 12, 7));
      expect(same.state.stats, saved.state.stats);
    });

    test('в кеше нет скоростей (старая сборка) — как было', () {
      final saved = _saved().copyWith(rates: const {});
      final same = Bootstrap.caughtUp(saved, DateTime.utc(2026, 12, 12, 20));
      expect(same.state.stats, saved.state.stats);
    });
  });

  group('Кольца к ответу сервера — плавно (п. 5)', () {
    Widget panel(BearCareStats stats) => MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ru'),
      home: Scaffold(
        body: CareStatsPanel(stats: stats, stage: BearStage.growing),
      ),
    );

    int shown(WidgetTester tester, String label) {
      final tile = tester
          .widgetList<SceneLabel>(find.byType(SceneLabel))
          .firstWhere((l) => l.text == label);
      return int.parse(tile.trailing!.replaceAll('%', ''));
    }

    const before = BearCareStats(
      food: 80,
      hygiene: 70,
      sleep: 60,
      play: 50,
      love: 90,
    );

    testWidgets('скачок — за 300 мс, без рывка', (tester) async {
      await tester.pumpWidget(panel(before));
      expect(shown(tester, 'Еда'), 80);

      // Ответ сервера: «Еда» 40, «Игра» 70.
      await tester.pumpWidget(panel(before.copyWith(food: 40, play: 70)));
      expect(shown(tester, 'Еда'), 80, reason: 'первый кадр — где было');
      await tester.pump(const Duration(milliseconds: 150));
      expect(shown(tester, 'Еда'), inExclusiveRange(40, 80));
      expect(shown(tester, 'Игра'), inExclusiveRange(50, 70));
      await tester.pump(CareStatsPanel.blendDuration);
      expect(shown(tester, 'Еда'), 40);
      expect(shown(tester, 'Игра'), 70);
      expect(
        CareStatsPanel.blendDuration.inMilliseconds,
        inInclusiveRange(200, 350),
      );
    });

    testWidgets('убывание по секунде — сразу, без анимации', (tester) async {
      await tester.pumpWidget(panel(before));
      await tester.pumpWidget(panel(before.copyWith(food: 79.4)));
      expect(shown(tester, 'Еда'), 79);
    });

    testWidgets('новый ответ посреди перехода — от того, что на экране', (
      tester,
    ) async {
      await tester.pumpWidget(panel(before));
      await tester.pumpWidget(panel(before.copyWith(food: 40)));
      await tester.pump(const Duration(milliseconds: 150));
      final mid = shown(tester, 'Еда');

      await tester.pumpWidget(panel(before.copyWith(food: 60)));
      expect(
        shown(tester, 'Еда'),
        mid,
        reason: 'не прыгает ни к 80, ни сразу к 60',
      );
      await tester.pump(CareStatsPanel.blendDuration);
      expect(shown(tester, 'Еда'), 60);
    });
  });

  group('Уровень и расстановка без связи (п. 6)', () {
    test('запуск из кеша: уровень и вещь ждут на телефоне, сервер ответил — '
        'дослано, монеты не откатывались', () async {
      final cache = await _cache(saved: _saved());
      fakeAsync((async) {
        final server = _Server(loadTakes: const Duration(seconds: 8));
        final boot = _boot(async, server, cache);
        expect(boot.fromCache, isTrue);
        final it = _app(boot, server);
        final coins = <int>[];
        it.game.addListener(() => coins.add(it.game.coins));

        expect(it.game.completeLevel('colors', 2, reward: 10), isTrue);
        it.game.placeInSlot('nursery.rug', 'rug_cloud');
        async.flushMicrotasks();
        expect(it.game.coins, 110);
        expect(server.calls, ['load'], reason: 'сервер ещё не ответил');
        expect(_stored(cache), hasLength(3), reason: 'уровень и два места');

        async.elapse(const Duration(seconds: 7));
        expect(
          server.calls,
          containsAllInOrder([
            'level colors 2',
            'place rug off',
            'place rug_cloud nursery.rug',
          ]),
        );
        expect(server.coins, 110);
        expect(server.edu['colors'], 3);
        expect(server.layout['rug_cloud'], 'nursery.rug');
        expect(server.layout.containsKey('rug'), isFalse);
        expect(it.game.coins, 110);
        // До 12.12: ответ сервера ставил 100, уровень пропадал совсем.
        expect(coins, everyElement(110), reason: 'монеты не откатывались');
        expect(cache.loadOutbox(), isNull, reason: 'всё дошло');
      }, initialTime: DateTime.utc(2026, 12, 12, 12));
    });

    test(
      'приложение закрыли до досылки — дослало при следующем запуске',
      () async {
        final cache = await _cache(saved: _saved());
        final server = _Server(loadTakes: null);

        // Запуск 1: сервер молчит, игрок проходит уровень и меняет ковёр.
        fakeAsync((async) {
          final boot = _boot(async, server, cache);
          final it = _app(boot, server);
          it.game.completeLevel('colors', 2, reward: 10);
          it.game.placeInSlot('nursery.rug', 'rug_cloud');
          async.elapse(const Duration(seconds: 5));
          // Закрыли приложение.
          it.sync.dispose();
          it.game.dispose();
          it.bear.dispose();
        }, initialTime: DateTime.utc(2026, 12, 12, 12));
        expect(_stored(cache), hasLength(3));
        expect(server.edu['colors'], 2, reason: 'до сервера не дошло');

        // Запуск 2: обычная сеть.
        server.loadTakes = const Duration(milliseconds: 800);
        fakeAsync((async) {
          final boot = _boot(async, server, cache);
          expect(boot.isOnline, isTrue);
          // Ещё до досылки игрок видит то, что оставил: ковёр, уровень,
          // монеты за него.
          expect(boot.snapshot.slots['nursery.rug'], 'rug_cloud');
          expect(boot.snapshot.placed, isNot(contains('rug')));
          expect(boot.snapshot.eduProgress['colors'], 3);
          expect(boot.snapshot.profile.coins, 110);

          final it = _app(boot, server);
          expect(it.game.itemInSlot('nursery.rug'), 'rug_cloud');
          expect(it.game.eduProgress('colors'), 3);
          final coins = <int>[];
          it.game.addListener(() => coins.add(it.game.coins));
          async.elapse(const Duration(seconds: 1));

          expect(
            server.calls,
            containsAllInOrder([
              'level colors 2',
              'place rug off',
              'place rug_cloud nursery.rug',
            ]),
          );
          expect(server.coins, 110);
          expect(server.layout['rug_cloud'], 'nursery.rug');
          expect(it.game.coins, 110);
          expect(coins, everyElement(110));
          expect(cache.loadOutbox(), isNull);
        }, initialTime: DateTime.utc(2026, 12, 12, 13));
      },
    );

    test(
      'сервер засчитал, ответ потерялся — повтор без второго начисления',
      () async {
        final cache = await _cache(saved: _saved());
        fakeAsync((async) {
          final server = _Server(loadTakes: const Duration(milliseconds: 500))
            ..loseLevelAnswer = true;
          final boot = _boot(async, server, cache);
          expect(boot.isOnline, isTrue);
          final it = _app(boot, server);
          async.elapse(const Duration(seconds: 1));

          it.game.completeLevel('colors', 2, reward: 10);
          async.elapse(const Duration(seconds: 1));
          expect(server.coins, 110, reason: 'сервер засчитал');
          expect(_stored(cache), hasLength(1), reason: 'телефон не узнал');

          // Следующий ответ сервера уже с уровнем: на экране не 120.
          it.bear.petBear();
          async.elapse(const Duration(seconds: 1));
          expect(it.game.coins, 110);
          // После удачного ответа отложенное уходит — тот же уровень сервер
          // второй раз не оплачивает.
          expect(
            server.calls.where((c) => c == 'level colors 2'),
            hasLength(2),
          );
          expect(server.coins, 110);
          expect(it.game.coins, 110);
          expect(cache.loadOutbox(), isNull);
        }, initialTime: DateTime.utc(2026, 12, 12, 12));
      },
    );

    test('связь пропала: два уровня ждут, одна попытка на раз; вернулась — '
        'ушли по порядку', () async {
      final cache = await _cache(saved: _saved());
      fakeAsync((async) {
        final server = _Server(loadTakes: const Duration(milliseconds: 500));
        final boot = _boot(async, server, cache);
        final it = _app(boot, server);
        async.elapse(const Duration(seconds: 1));

        server.down = true;
        it.game.completeLevel('colors', 2, reward: 10);
        it.game.completeLevel('colors', 3, reward: 10);
        async.elapse(const Duration(seconds: 1));
        expect(it.game.coins, 120);
        expect(it.sync.isOnline, isFalse);
        expect(_stored(cache), hasLength(2));

        server.down = false;
        unawaited(it.sync.retry());
        async.elapse(const Duration(seconds: 1));
        expect(server.calls.where((c) => c.startsWith('level')), [
          'level colors 2',
          'level colors 3',
        ]);
        expect(server.coins, 120, reason: 'по порядку — оба новые');
        expect(server.edu['colors'], 4);
        expect(it.game.coins, 120);
        expect(cache.loadOutbox(), isNull);
      }, initialTime: DateTime.utc(2026, 12, 12, 12));
    });

    test(
      'вещь, которой нет в инвентаре сервера, — отказ, остальное идёт',
      () async {
        final cache = await _cache(saved: _saved());
        fakeAsync((async) {
          final server = _Server(loadTakes: const Duration(milliseconds: 500));
          final boot = _boot(async, server, cache);
          final it = _app(boot, server);
          async.elapse(const Duration(seconds: 1));

          server.down = true;
          unawaited(it.sync.place('ghost', placed: true, slot: 'nursery.rug'));
          // Место ложится в отложенное следом за своими предшественниками
          // (цепочка обстановки) — первым в очереди.
          async.flushMicrotasks();
          it.game.completeLevel('colors', 2, reward: 10);
          async.elapse(const Duration(seconds: 1));
          expect(_stored(cache), hasLength(2));

          server.down = false;
          unawaited(it.sync.retry());
          async.elapse(const Duration(seconds: 1));
          expect(
            server.calls,
            containsAllInOrder(['place ghost nursery.rug', 'level colors 2']),
          );
          expect(server.layout.containsKey('ghost'), isFalse);
          expect(server.coins, 110);
          expect(cache.loadOutbox(), isNull, reason: 'отказ не держит очередь');
        }, initialTime: DateTime.utc(2026, 12, 12, 12));
      },
    );
  });

  group('Отложенное на телефоне (Outbox)', () {
    test('перестановки одной вещи не копятся — уходит последняя', () {
      final outbox = Outbox.memory()
        ..addPlace('lamp', placed: true, slot: 'nursery.corner_right')
        ..addPlace('lamp', placed: false)
        ..addPlace('lamp', placed: true, slot: 'nursery.floor_left')
        ..addLevel('colors', 2, 10)
        ..addLevel('colors', 2, 10);
      expect(outbox.entries, hasLength(2));
      final place = outbox.entries.first as PlaceEntry;
      expect(place.slot, 'nursery.floor_left');
    });

    test('отложенное другой учётки не уходит и стирается', () async {
      final cache = await _cache();
      Outbox.open(cache, 'player-1').addLevel('colors', 2, 10);
      expect(_stored(cache), hasLength(1));

      final other = Outbox.open(cache, 'player-2');
      expect(other.isEmpty, isTrue);
      expect(cache.loadOutbox(), isNull);
    });

    test('битая запись не роняет запуск — пропускается', () async {
      SharedPreferences.setMockInitialValues({
        'teddytales.outbox.v1':
            '{"player":"player-1","entries":[{"kind":"level"},'
            '{"kind":"place","item":"lamp","placed":true}]}',
      });
      final cache = await _cache();
      final outbox = Outbox.open(cache, 'player-1');
      expect(outbox.entries, hasLength(1));
      expect((outbox.entries.single as PlaceEntry).item, 'lamp');
    });

    test('отказ сервера и нет связи — разные вещи', () {
      expect(Outbox.refused(const ProgressStoreException('x')), isFalse);
      expect(
        Outbox.refused(const ProgressStoreException('x', code: '503')),
        isFalse,
        reason: 'сбой шлюза — повторить',
      );
      expect(
        Outbox.refused(const ProgressStoreException('x', code: 'PGRST301')),
        isFalse,
        reason: 'вход просрочен — повторить после обновления',
      );
      expect(
        Outbox.refused(const ProgressStoreException('x', code: '42501')),
        isTrue,
      );
      expect(
        Outbox.refused(const ProgressStoreException('x', code: 'TT403')),
        isTrue,
      );
      expect(Outbox.refused(StateError('x')), isFalse);
    });
  });
}
