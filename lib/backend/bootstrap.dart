import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'email_auth.dart';
import 'local_cache.dart';
import 'memory_store.dart';
import 'outbox.dart';
import 'pet_snapshot.dart';
import 'progress_store.dart';
import 'supabase_store.dart';

/// Чем закончился запуск: с чем работать и удалось ли достучаться до сервера.
class BootResult {
  const BootResult({
    required this.store,
    required this.snapshot,
    required this.isOnline,
    this.cache,
    this.error,
    this.auth,
    this.hasSession = false,
    this.fromCache = false,
    this.playerId,
    this.pendingLoad,
    this.outbox,
  });

  final ProgressStore store;
  final PetSnapshot snapshot;

  /// Кеш на устройстве. `null` — хранилище не поднялось.
  final LocalCache? cache;

  /// Работаем ли с сервером. `false` — запустились офлайн (КП 1.1).
  final bool isOnline;

  /// Снимок — последний сохранённый на телефоне (запуск без сети). Тогда
  /// показывается свой мишка, а не демонстрационный (проверка 17.11).
  final bool fromCache;

  /// Снимок настоящий: с сервера или из кеша, не пустая заготовка.
  bool get hasRealSnapshot => isOnline || fromCache;

  /// Учётная запись: вход и регистрация по почте, выход. `null` — сервер не
  /// настроен или не поднялся.
  final AccountAuth? auth;

  /// Входил ли человек на этом устройстве. Нет — сначала стартовая
  /// страница со способами входа.
  final bool hasSession;

  /// Id игрока на сервере, если на телефоне есть его вход (и без связи
  /// тоже). `null` — учётки нет: стартовая страница, гость без связи. По
  /// нему выбор языка на телефоне привязан к учётке (U-01).
  final String? playerId;

  /// Сервер не успел за [Bootstrap.cacheWait], и игра открылась на своём
  /// мишке из кеша: это тот самый запрос, начатый при запуске, — он ещё
  /// идёт, и игра дожидается его в фоне (`ProgressSync.reconnect`). Новый
  /// запрос вместо него не шлётся: второй `open_account` подряд не вернул бы
  /// «гостил у бабушки» (миграция 0016). `null` — ждать нечего.
  final Future<PetSnapshot>? pendingLoad;

  /// Уровни обучения и расстановка этого игрока, которые ещё не дошли до
  /// сервера (в том числе с прошлого запуска, макет 12.12, п. 6). Уже
  /// наложены на [snapshot]; мост досылает их (`ProgressSync`). `null` —
  /// учётки нет.
  final Outbox? outbox;

  /// Почему не вышло. Показывать пользователю не нужно, но в отладке это
  /// единственный способ отличить «нет сети» от «сломали схему».
  final String? error;
}

/// Поднимает хранилище прогресса при старте приложения.
///
/// Порядок один и тот же: подключиться, войти без регистрации (КП 1.2),
/// забрать состояние (КП 1.4). Любой сбой на любом шаге — не ошибка запуска,
/// а переход в офлайн: КП 1.1 требует, чтобы приложение работало без сети на
/// последних данных, а не показывало экран с крестиком.
///
/// Таймаут стоит намеренно и намеренно короткий. Без него приложение с
/// неотвечающей сетью висит на пустом экране до срабатывания системного
/// таймаута, а это десятки секунд — пользователь успевает решить, что оно
/// сломано, и закрыть его.
///
/// Быстрый запуск (заказчик 12.12, перед показом в Китае: сервер в
/// Сингапуре, запрос оттуда идёт 3–6 с). Вход и свой мишка в кеше есть —
/// сервер ждём не дольше [cacheWait], дальше игра открывается на своём
/// мишке из кеша, а начатый запрос догоняет в фоне ([BootResult.pendingLoad]).
/// Раньше игрок смотрел на «Загружаем мишку…» до 8 с. Кеша нет (первый
/// запуск) — показывать нечего, ждём сервер, как раньше, до [timeout] на шаг.
///
/// Свой мишка из кеша — не таким, каким его сняли, а таким, каким он стал
/// бы сейчас ([caughtUp], макет 12.12, п. 5): шкалы досчитываются по
/// скоростям сервера. И с тем, что сделано без связи и ещё не дошло до
/// сервера ([BootResult.outbox]): вещи на местах, уровни пройдены.
abstract final class Bootstrap {
  /// Предел каждого шага, когда показать нечего: подключение, вход,
  /// загрузка мишки.
  static const Duration timeout = Duration(seconds: 8);

  /// Вход и кеш есть: столько ждём сервер, прежде чем открыть своего мишку
  /// из кеша (заказчик 12.12: «2 с»). При обычной сети сервер успевает —
  /// игра открывается сразу с ним, как раньше.
  static const Duration cacheWait = Duration(seconds: 2);

  /// [guest] — человек нажал «Пропустить» (или способ входа, который ещё
  /// не подключён): пускаем без регистрации, анонимно (КП 1.2). Иначе без
  /// сохранённой сессии ничего не заводим — сначала стартовая страница.
  ///
  /// [connect] и [openCache] — подмена сервера и кеша в тестах запуска.
  static Future<BootResult> start({
    bool guest = false,
    @visibleForTesting Future<BootBackend> Function()? connect,
    @visibleForTesting Future<LocalCache?> Function()? openCache,
  }) async {
    final cache = await (openCache ?? LocalCache.open)();

    if (connect == null && !BackendConfig.isConfigured) {
      return _offline('бэкенд не настроен', cache);
    }

    final BootBackend store;
    try {
      store = await (connect ?? SupabaseStore.connect)().timeout(timeout);
    } on Object catch (error) {
      debugPrint('[TeddyTales] офлайн: $error');
      return _offline(error.toString(), cache);
    }

    if (!store.isSignedIn && !guest) {
      // Никто не входил: стартовая страница. Прогресса ещё нет, а кеш мог
      // остаться от прежнего человека — его не показываем.
      return BootResult(
        store: MemoryStore(),
        snapshot: MemoryStore.emptySnapshot(),
        isOnline: false,
        cache: cache,
        auth: store,
      );
    }

    // Открыть из кеша, не дожидаясь сервера, можно только тому, кто уже
    // входил на этом телефоне: кеш — его мишка (после «Выйти» кеш
    // стирается, `AppRoot._signOut`). Гость, который только что нажал
    // «Пропустить», ждёт своего мишку с сервера.
    final saved = store.isSignedIn ? cache?.load() : null;
    Outbox? outbox;

    try {
      await store.signIn().timeout(timeout);
      outbox = _outboxOf(cache, store.playerId);
      final loading = store.load();
      final PetSnapshot snapshot;
      if (saved == null) {
        snapshot = await loading.timeout(timeout);
      } else {
        final quick = await _within(loading, cacheWait);
        if (quick == null) {
          // Сервер не успел — свой мишка из кеша (КП 1.1), запрос
          // дожидается в фоне. Ошибка запроса после этой точки — не
          // ошибка запуска: её примет фон (`ProgressSync.reconnect`).
          loading.ignore();
          debugPrint('[TeddyTales] сервер не ответил за $cacheWait — из кеша');
          final shown = _restored(saved, outbox);
          return BootResult(
            store: MemoryStore(initial: shown),
            snapshot: shown,
            isOnline: false,
            cache: cache,
            error: 'сервер не ответил за $cacheWait',
            auth: store,
            hasSession: true,
            fromCache: true,
            playerId: store.playerId,
            pendingLoad: loading,
            outbox: outbox,
          );
        }
        snapshot = quick;
      }
      // Свежий ответ сразу уходит в кеш: следующий запуск без сети покажет
      // его, а не пустого новорождённого. В кеш — как прислал сервер:
      // недошедшее хранится отдельно и накладывается при каждом запуске.
      await cache?.save(snapshot);
      return BootResult(
        store: store,
        snapshot: outbox?.overlay(snapshot) ?? snapshot,
        isOnline: true,
        cache: cache,
        auth: store,
        hasSession: true,
        playerId: store.playerId,
        outbox: outbox,
      );
    } on Object catch (error) {
      // Сюда попадает и отсутствие сети, и отказ сервера, и расхождение
      // схемы. Для пользователя разницы нет — игра в любом случае должна
      // открыться.
      debugPrint('[TeddyTales] офлайн: $error');
      outbox ??= _outboxOf(cache, store.playerId);
      final offline = _offline(error.toString(), cache, outbox: outbox);
      return BootResult(
        store: offline.store,
        snapshot: offline.snapshot,
        isOnline: false,
        cache: cache,
        error: offline.error,
        auth: store,
        hasSession: store.isSignedIn,
        fromCache: offline.fromCache,
        playerId: store.playerId,
        outbox: outbox,
      );
    }
  }

  /// Отложенное игрока с телефона. Учётки нет — и слать некому.
  static Outbox? _outboxOf(LocalCache? cache, String? player) =>
      player == null ? null : Outbox.open(cache, player);

  /// Свой мишка из кеша: шкалы — на «сейчас», недошедшее — на местах.
  static PetSnapshot _restored(PetSnapshot saved, Outbox? outbox) {
    final now = caughtUp(saved, clock.now());
    return outbox?.overlay(now) ?? now;
  }

  /// Шкалы из кеша на момент [now] (макет 12.12, п. 5): кеш снят в
  /// `serverTime`, и с тех пор мишка проголодался и устал так же, как
  /// посчитает сервер, — по его же скоростям «прямо сейчас» (`rates`,
  /// `needs_now`, миграция 0016) и не ниже безопасного предела (КП 6.3).
  /// Раньше шкалы стояли такими, какими их сняли, а через 6–12 с ответ
  /// сервера ронял их скачком.
  ///
  /// Это прикидка до ответа сервера, а не истина (КП 1.5): спит мишка
  /// дольше 10 ч или сменилась стадия — сервер посчитает иначе, и кольца
  /// плавно встанут на его значения (`CareStatsPanel`). Скоростей в кеше
  /// нет (старая сборка) или часы телефона отстают — шкалы как в кеше.
  @visibleForTesting
  static PetSnapshot caughtUp(PetSnapshot saved, DateTime now) {
    final decay = saved.decay;
    final at = now.toUtc();
    final elapsed = at.difference(saved.serverTime);
    if (decay == null || elapsed <= Duration.zero) return saved;
    return saved.copyWith(
      state: saved.state.copyWith(
        stats: decay.apply(saved.state.stats, elapsed),
      ),
      serverTime: at,
    );
  }

  /// Ответ сервера — не дольше [wait]; не успел — `null`, ошибка — как есть.
  static Future<PetSnapshot?> _within(
    Future<PetSnapshot> loading,
    Duration wait,
  ) =>
      // Через then<…?>: у Future<PetSnapshot> timeout с ответом `null`
      // падал бы на проверке типа (так же в `launch_wait.dart`).
      loading
          .then<PetSnapshot?>((snapshot) => snapshot)
          .timeout(wait, onTimeout: () => null);

  static BootResult _offline(
    String reason,
    LocalCache? cache, {
    Outbox? outbox,
  }) {
    // Последнее, что видел игрок, лучше пустого места: он вернётся к своему
    // подросшему мишке, а не к чужому новорождённому (КП 1.1).
    final cached = cache?.load();
    final saved = cached == null ? null : _restored(cached, outbox);
    final store = MemoryStore(initial: saved);
    return BootResult(
      store: store,
      snapshot: saved ?? MemoryStore.emptySnapshot(),
      isOnline: false,
      cache: cache,
      error: reason,
      fromCache: saved != null,
    );
  }
}
