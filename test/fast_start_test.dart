import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/backend/bootstrap.dart';
import 'package:teddy_tales/backend/local_cache.dart';
import 'package:teddy_tales/backend/memory_store.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/backend/progress_store.dart';
import 'package:teddy_tales/backend/progress_sync.dart';
import 'package:teddy_tales/backend/supabase_store.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/first_run.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/shop_items.dart';
import 'package:teddy_tales/main.dart' show AppRoot;

import 'bear_controller_test.dart' show FakeRig;

/// Быстрый запуск при медленной сети (план 12.12, макет «было → станет»,
/// решение заказчика: «Минимум к показу», окно 2 с, сцена роста, покупка
/// ждёт сервер). Сеть подменена: сервер отвечает через заданное время или
/// молчит, время идёт в `fakeAsync` — настоящей сети в тестах нет.
///
/// Скорости из Китая до Сингапура (оценка макета): (а) обычная — меньше
/// секунды на запрос, (б) медленная — 3–6 с на запрос, (в) сервер молчит.

/// Подмена сервера для запуска: вход и загрузка мишки идут столько, сколько
/// велено; `null` — сервер молчит, запрос не завершается никогда.
class _Server implements BootBackend {
  _Server({
    this.session = false,
    this.signInTakes = Duration.zero,
    this.loadTakes = Duration.zero,
    this.loadFails = false,
    PetSnapshot? answer,
  }) : answer = answer ?? _snapshot(name: 'С сервера', coins: 200);

  bool session;
  final Duration? signInTakes;
  final Duration? loadTakes;
  final bool loadFails;
  PetSnapshot answer;

  /// Сколько раз заводили вход гостем — каждый раз новый аккаунт на сервере.
  int signIns = 0;

  /// Сколько раз звали `open_account`.
  int loads = 0;
  final List<String> bought = [];

  @override
  bool get isSignedIn => session;

  @override
  String? get playerId => session ? 'player-1' : null;

  @override
  Future<void> signIn() async {
    if (session) return;
    signIns++;
    await _wait(signInTakes);
    session = true;
  }

  @override
  Future<PetSnapshot> load() async {
    loads++;
    await _wait(loadTakes);
    if (loadFails) throw const ProgressStoreException('нет сети');
    return answer;
  }

  @override
  Future<PetSnapshot> buyItem(String itemId) async {
    bought.add(itemId);
    return answer;
  }

  @override
  Future<PetSnapshot> recordCare(BearAction action) async => answer;

  static Future<void> _wait(Duration? takes) =>
      takes == null ? Completer<void>().future : Future<void>.delayed(takes);

  // Остальное запуску не нужно: позвали — тест падает и видно, что.
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

PetSnapshot _snapshot({
  required String name,
  int coins = 100,
  BearStage stage = BearStage.firstSteps,
}) => PetSnapshot(
  petId: 'pet-1',
  profile: PetProfile(
    name: name,
    birthAt: DateTime.utc(2026, 12, 1),
    coins: coins,
  ),
  state: BearState(stage: stage),
  inventory: const {'rug_a'},
  placed: const {},
  eduProgress: const {},
  serverTime: DateTime.utc(2026, 12, 12, 8),
);

/// Кеш телефона; [saved] — свой мишка с прошлого раза.
Future<LocalCache> _cache({PetSnapshot? saved}) async {
  final cache = LocalCache(await SharedPreferences.getInstance());
  if (saved != null) await cache.save(saved);
  return cache;
}

/// Запуск в подменённом времени: чем закончился и через сколько.
({BootResult boot, Duration at}) _boot(
  FakeAsync async,
  _Server server,
  LocalCache? cache, {
  bool guest = false,
}) {
  BootResult? result;
  Duration? at;
  final started = async.elapsed;
  unawaited(
    Bootstrap.start(
      guest: guest,
      connect: () async => server,
      openCache: () async => cache,
    ).then((boot) {
      result = boot;
      at = async.elapsed - started;
    }),
  );
  while (result == null &&
      async.elapsed - started < const Duration(minutes: 1)) {
    async.elapse(const Duration(milliseconds: 100));
  }
  return (boot: result!, at: at!);
}

/// Экран «нужен интернет» вместо игры — как решает `main.dart`.
bool _needsInternet(BootResult boot) => needsInternetForBirth(
  hasRealSnapshot: boot.hasRealSnapshot,
  artifact: false,
  demo: false,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Повторный запуск: вход и свой мишка в кеше', () {
    test('(а) обычная сеть — сразу с сервера, как раньше', () async {
      final cache = await _cache(saved: _snapshot(name: 'Из кеша'));
      fakeAsync((async) {
        final server = _Server(
          session: true,
          loadTakes: const Duration(milliseconds: 800),
        );
        final it = _boot(async, server, cache);
        expect(it.at, const Duration(milliseconds: 800));
        expect(it.boot.isOnline, isTrue);
        expect(it.boot.snapshot.profile.name, 'С сервера');
        expect(it.boot.pendingLoad, isNull);
        expect(cache.load()!.profile.name, 'С сервера', reason: 'в кеш');
      });
    });

    test(
      '(б) 3–6 с на запрос — свой мишка через 2 с, а не через 8 с',
      () async {
        final cache = await _cache(saved: _snapshot(name: 'Из кеша'));
        fakeAsync((async) {
          // Вход старше часа: обновить вход + мишка — 9 с.
          final server = _Server(
            session: true,
            loadTakes: const Duration(seconds: 9),
          );
          final it = _boot(async, server, cache);
          expect(it.at, Bootstrap.cacheWait);
          expect(it.at, lessThan(Bootstrap.timeout), reason: 'было 8 с');
          expect(it.boot.fromCache, isTrue);
          expect(it.boot.isOnline, isFalse);
          expect(it.boot.hasSession, isTrue);
          expect(it.boot.snapshot.profile.name, 'Из кеша');
          expect(_needsInternet(it.boot), isFalse, reason: 'свой мишка');

          // Тот же запрос догоняет в фоне — второго open_account нет.
          PetSnapshot? late;
          it.boot.pendingLoad!.then((s) => late = s);
          async.elapse(const Duration(seconds: 7));
          expect(late?.profile.name, 'С сервера');
          expect(server.loads, 1);
        });
      },
    );

    test('(в) сервер молчит — свой мишка через 2 с', () async {
      final cache = await _cache(saved: _snapshot(name: 'Из кеша'));
      fakeAsync((async) {
        final server = _Server(session: true, loadTakes: null);
        final it = _boot(async, server, cache);
        expect(it.at, Bootstrap.cacheWait);
        expect(it.boot.fromCache, isTrue);
        expect(it.boot.snapshot.profile.name, 'Из кеша');
        expect(it.boot.pendingLoad, isNotNull);
      });
    });

    test(
      'авиарежим — сразу из кеша; ошибка после 2 с запуск не роняет',
      () async {
        final cache = await _cache(saved: _snapshot(name: 'Из кеша'));
        fakeAsync((async) {
          // Вход свежий: запрос падает сразу.
          final quick = _boot(
            async,
            _Server(
              session: true,
              loadTakes: const Duration(milliseconds: 100),
              loadFails: true,
            ),
            cache,
          );
          expect(quick.at, const Duration(milliseconds: 100));
          expect(quick.boot.fromCache, isTrue);
          expect(quick.boot.pendingLoad, isNull);

          // Вход старше часа: библиотека входа повторяет запрос ~6 с.
          final slow = _boot(
            async,
            _Server(
              session: true,
              loadTakes: const Duration(milliseconds: 6200),
              loadFails: true,
            ),
            cache,
          );
          expect(slow.at, Bootstrap.cacheWait, reason: 'было ~7 с');
          expect(slow.boot.fromCache, isTrue);
          // Ошибка запроса после открытия — не необработанная ошибка.
          async.elapse(const Duration(seconds: 10));
        });
      },
    );
  });

  group('Первый запуск: входа и кеша нет', () {
    test('стартовая страница сети не ждёт', () async {
      final cache = await _cache();
      fakeAsync((async) {
        final server = _Server(loadTakes: null, signInTakes: null);
        final it = _boot(async, server, cache);
        expect(it.at, Duration.zero);
        expect(it.boot.hasSession, isFalse);
        expect(it.boot.auth, same(server));
        expect(server.signIns, 0);
        expect(server.loads, 0);
      });
    });

    test('(а) «Пропустить» — рождение через 1–2 с', () async {
      final cache = await _cache();
      fakeAsync((async) {
        final it = _boot(
          async,
          _Server(
            signInTakes: const Duration(milliseconds: 500),
            loadTakes: const Duration(milliseconds: 800),
          ),
          cache,
          guest: true,
        );
        expect(it.at, const Duration(milliseconds: 1300));
        expect(it.boot.isOnline, isTrue);
        expect(_needsInternet(it.boot), isFalse);
      });
    });

    test(
      '(б) «Пропустить» — рождение всегда: мишка грузится одним запросом',
      () async {
        final cache = await _cache();
        fakeAsync((async) {
          // Вход 4 с, мишка 5 с: места вещей идут одновременно с мишкой
          // (`SupabaseStore.loadTogether`), загрузка укладывается в 8 с.
          final it = _boot(
            async,
            _Server(
              signInTakes: const Duration(seconds: 4),
              loadTakes: const Duration(seconds: 5),
            ),
            cache,
            guest: true,
          );
          expect(it.at, const Duration(seconds: 9));
          expect(it.boot.isOnline, isTrue);
          expect(it.boot.snapshot.profile.name, 'С сервера');
        });
      },
    );

    test(
      '(в) «Пропустить», сервер молчит — «нужен интернет» через 8 с',
      () async {
        final cache = await _cache();
        fakeAsync((async) {
          final it = _boot(
            async,
            _Server(signInTakes: null),
            cache,
            guest: true,
          );
          expect(it.at, Bootstrap.timeout);
          expect(it.boot.hasSession, isFalse);
          expect(_needsInternet(it.boot), isTrue);
        });
      },
    );

    test('вход гостем прошёл, мишка не загрузился — «нужен интернет», '
        'а не показной мишка с 1250 монетами', () async {
      final cache = await _cache();
      fakeAsync((async) {
        final server = _Server(
          signInTakes: const Duration(seconds: 4),
          loadTakes: null,
        );
        final it = _boot(async, server, cache, guest: true);
        expect(it.at, const Duration(seconds: 12));
        // Ровно то, что до 12.12 открывало показного «подросшего» мишку:
        // вход есть, мишки нет ни с сервера, ни в кеше.
        expect(it.boot.hasSession, isTrue);
        expect(it.boot.hasRealSnapshot, isFalse);
        expect(_needsInternet(it.boot), isTrue);
      });
    });

    test('вход есть, кеша нет — ждём сервер, не открываем пустышку', () async {
      final cache = await _cache();
      fakeAsync((async) {
        final it = _boot(async, _Server(session: true, loadTakes: null), cache);
        expect(it.at, Bootstrap.timeout);
        expect(it.boot.pendingLoad, isNull);
        expect(_needsInternet(it.boot), isTrue);
      });
    });
  });

  group('Мишка и места вещей — одновременно (SupabaseStore.loadTogether)', () {
    test('5 с + 5 с — это 5 с, а не 10', () {
      fakeAsync((async) {
        PetSnapshot? done;
        Duration? at;
        unawaited(
          SupabaseStore.loadTogether(
            account: () => Future.delayed(
              const Duration(seconds: 5),
              () => _snapshot(name: 'С сервера'),
            ),
            slots: () => Future.delayed(
              const Duration(seconds: 5),
              () => {'rug': 'rug_a'},
            ),
          ).then((s) {
            done = s;
            at = async.elapsed;
          }),
        );
        async.elapse(const Duration(seconds: 11));
        expect(at, const Duration(seconds: 5));
        expect(done!.slots, {'rug': 'rug_a'});
      });
    });

    test('мишка не пришёл — ошибка мишки, места никого не роняют', () {
      fakeAsync((async) {
        Object? error;
        unawaited(
          SupabaseStore.loadTogether(
            account: () => Future<PetSnapshot>.delayed(
              const Duration(seconds: 1),
              () => throw const ProgressStoreException('нет сети'),
            ),
            slots: () =>
                Future.delayed(const Duration(seconds: 3), () => const {}),
          ).then<void>((_) {}, onError: (Object e) => error = e),
        );
        async.elapse(const Duration(seconds: 5));
        expect(error, isA<ProgressStoreException>());
      });
    });
  });

  group('Сервер догоняет в фоне (ProgressSync.reconnect)', () {
    ({
      BearController bear,
      GameState game,
      MemoryStore memory,
      ProgressSync sync,
    })
    fromCache(PetSnapshot saved) {
      final bear = BearController(initialState: saved.state);
      final game = GameState(
        bear: bear,
        profile: saved.profile,
        walletFloor: 0,
      );
      final memory = MemoryStore(initial: saved);
      final sync = ProgressSync(store: memory, bear: bear, game: game);
      return (bear: bear, game: game, memory: memory, sync: sync);
    }

    test('ответ запроса запуска встаёт без второго open_account', () {
      fakeAsync((async) {
        final it = fromCache(_snapshot(name: 'Из кеша', coins: 100));
        final server = _Server(session: true);
        bool? ok;
        it.sync
            .reconnect(
              server,
              loading: Future.delayed(
                const Duration(seconds: 7),
                () => server.answer,
              ),
            )
            .then((v) => ok = v);
        expect(it.sync.catchingUp, isTrue);
        async.elapse(const Duration(seconds: 8));
        expect(ok, isTrue);
        expect(server.loads, 0, reason: '«гостил у бабушки» не теряется');
        expect(it.sync.store, same(server));
        // По нему игра включает имя, цены, покупки, «гостил у бабушки».
        expect(it.sync.connectedWith?.profile.name, 'С сервера');
        expect(it.game.profile.coins, 200, reason: 'монеты — с сервера');
        expect(it.sync.catchingUp, isFalse);
      });
    });

    test('фон ждёт до 30 с: 20 с — подключились (было 8 с — нет)', () {
      fakeAsync((async) {
        final it = fromCache(_snapshot(name: 'Из кеша'));
        final server = _Server(session: true);
        bool? ok;
        it.sync
            .reconnect(
              server,
              loading: Future.delayed(
                const Duration(seconds: 20),
                () => server.answer,
              ),
            )
            .then((v) => ok = v);
        async.elapse(const Duration(seconds: 21));
        expect(ok, isTrue);

        // Сервер молчит — через 30 с сдаёмся, игра остаётся на кеше.
        final silent = fromCache(_snapshot(name: 'Из кеша'));
        bool? gaveUp;
        silent.sync
            .reconnect(server, loading: Completer<PetSnapshot>().future)
            .then((v) => gaveUp = v);
        async.elapse(const Duration(seconds: 29));
        expect(gaveUp, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(gaveUp, isFalse);
        expect(silent.sync.store, same(silent.memory));
      });
    });

    test('вторая попытка, пока идёт первая, — тот же итог', () {
      fakeAsync((async) {
        final it = fromCache(_snapshot(name: 'Из кеша'));
        final server = _Server(
          session: true,
          loadTakes: const Duration(seconds: 5),
        );
        final first = it.sync.reconnect(server);
        final second = it.sync.reconnect(server);
        expect(identical(first, second), isTrue);
        async.elapse(const Duration(seconds: 6));
        expect(server.loads, 1);
      });
    });

    test('мишка подрос, пока сервер догонял, — играет сцена роста', () {
      fakeAsync((async) {
        final it = fromCache(
          _snapshot(name: 'Из кеша', stage: BearStage.firstSteps),
        );
        final rig = FakeRig();
        it.bear.attachRig(rig);
        final server = _Server(
          session: true,
          answer: _snapshot(name: 'С сервера', stage: BearStage.growing),
        );
        it.sync.reconnect(
          server,
          loading: Future.delayed(
            const Duration(seconds: 6),
            () => server.answer,
          ),
        );
        async.elapse(const Duration(seconds: 7));
        expect(it.bear.state.stage, BearStage.growing);
        expect(
          rig.firedNames.where((n) => n == BearRigSpec.trgStageUp),
          hasLength(1),
        );
        // Главный экран играет сцену роста (ТЗ 5.6) — как при росте в игре.
        expect(it.game.stageUp, BearStage.growing);
        expect(it.game.stageUpFrom, BearStage.firstSteps);
      });
    });

    test('покупка, пока сервер догоняет, ждёт его, а не откатывается', () {
      fakeAsync((async) {
        final it = fromCache(_snapshot(name: 'Из кеша', coins: 500));
        final price = ItemCatalog.byId('table').price;
        final server = _Server(
          session: true,
          answer: _snapshot(name: 'С сервера', coins: 500 - price),
        );
        it.sync.reconnect(
          server,
          loading: Future.delayed(
            const Duration(seconds: 6),
            () => server.answer,
          ),
        );

        expect(it.game.buy('table'), isTrue);
        expect(it.game.isOwned('table'), isTrue, reason: 'сразу в комнате');
        async.elapse(const Duration(seconds: 1));
        // До 12.12 здесь вещь уже исчезала: память отказывала сразу.
        expect(it.game.isOwned('table'), isTrue);
        expect(it.game.coins, 500 - price);

        async.elapse(const Duration(seconds: 6));
        expect(server.bought, ['table']);
        expect(it.game.isOwned('table'), isTrue);
        expect(it.game.coins, 500 - price);
      });
    });

    test('сервер так и не ответил — покупка откатывается после, не до', () {
      fakeAsync((async) {
        final it = fromCache(_snapshot(name: 'Из кеша', coins: 500));
        final server = _Server(session: true);
        it.sync.reconnect(
          server,
          loading: Future<PetSnapshot>.delayed(
            const Duration(seconds: 6),
            () => throw const ProgressStoreException('нет сети'),
          ),
        );
        it.game.buy('table');
        async.elapse(const Duration(seconds: 5));
        expect(it.game.isOwned('table'), isTrue);
        async.elapse(const Duration(seconds: 2));
        expect(it.game.isOwned('table'), isFalse);
        expect(it.game.coins, 500, reason: 'монеты вернулись');
        expect(server.bought, isEmpty);
      });
    });
  });

  group('Экран после «Пропустить» (AppRoot)', () {
    void phone(WidgetTester tester) {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.localeTestValue = const Locale('ru');
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    }

    BootResult startPage(_Server server) => BootResult(
      store: MemoryStore(),
      snapshot: MemoryStore.emptySnapshot(),
      isOnline: false,
      auth: server,
    );

    /// Вход гостем прошёл, мишка не загрузился — то, что до 12.12
    /// открывало показного мишку.
    BootResult signedInNoBear(_Server server) => BootResult(
      store: MemoryStore(),
      snapshot: MemoryStore.emptySnapshot(),
      isOnline: false,
      auth: server,
      hasSession: true,
      playerId: 'player-1',
    );

    testWidgets(
      'двойное нажатие — один вход гостем, сразу «Загружаем мишку…»',
      (tester) async {
        phone(tester);
        var starts = 0;
        final answer = Completer<BootResult>();
        await tester.pumpWidget(
          AppRoot(
            boot: startPage(_Server()),
            start: ({bool guest = false}) {
              starts++;
              return answer.future;
            },
          ),
        );
        await tester.pump();
        final skip = find.text('Пропустить и посмотреть приложение');
        expect(skip, findsOneWidget);

        // Второе нажатие — в тот же кадр, пока страница ещё та же.
        await tester.tap(skip);
        await tester.tap(skip);
        await tester.pump();
        expect(starts, 1, reason: 'до 12.12 — два гостя на сервере');
        expect(find.byKey(const ValueKey('loading')), findsOneWidget);
        expect(find.text('Загружаем мишку…'), findsOneWidget);

        // Пока грузится, кнопки под колесом не нажимаются.
        await tester.tap(skip, warnIfMissed: false);
        expect(starts, 1);

        answer.complete(signedInNoBear(_Server(session: true)));
        await tester.pump();
        await tester.pump();
        expect(find.text('Для рождения малыша нужен интернет'), findsOneWidget);
        expect(find.byKey(const ValueKey('loading')), findsNothing);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'вход есть, мишки нет — «нужен интернет»; «Повторить» только догружает',
      (tester) async {
        phone(tester);
        final server = _Server(
          session: true,
          loadTakes: const Duration(seconds: 1),
          loadFails: true,
        );
        await tester.pumpWidget(
          AppRoot(
            boot: signedInNoBear(server),
            start: ({bool guest = false}) => Bootstrap.start(
              guest: guest,
              connect: () async => server,
              openCache: () async => null,
            ),
          ),
        );
        await tester.pump();
        // До 12.12 здесь открывалась игровая с показным «подросшим»
        // мишкой и 1250 монетами.
        expect(find.text('Для рождения малыша нужен интернет'), findsOneWidget);
        expect(find.text('Повторить'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('birth-retry')));
        await tester.pump();
        // Колесо поверх и колесо самого экрана «повторяю» под ним — один и
        // тот же кадр; кнопки нет.
        expect(find.byKey(const ValueKey('loading')), findsWidgets);
        expect(find.byKey(const ValueKey('birth-retry')), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();

        expect(server.signIns, 0, reason: 'второго аккаунта нет');
        expect(server.loads, 1);
        expect(find.text('Для рождения малыша нужен интернет'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
