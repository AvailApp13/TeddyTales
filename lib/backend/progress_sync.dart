import 'dart:async';

import 'package:flutter/foundation.dart';

import '../bear/bear_action.dart';
import '../bear/bear_controller.dart';
import '../game/food.dart' show FoodRules;
import '../game/game_state.dart';
import '../game/referral_info.dart';
import 'memory_store.dart';
import 'outbox.dart';
import 'pet_snapshot.dart';
import 'progress_store.dart';

/// Отправляет действия игрока на сервер и применяет то, что он ответил.
///
/// До этого класса мост был односторонним: прогресс грузился при старте, но
/// обратно не уезжал ничего — покормил мишку, закрыл приложение, и всё
/// заново. Здесь вторая половина.
///
/// ## Что уходит на сервер
///
/// Действия ухода и обучение. Переодевание и расстановка мебели тоже
/// записываются, но своим путём — они меняют не показатели, а имущество.
///
/// Действие `learn` через общий путь НЕ отправляется. Иначе монеты за
/// уровень начислялись бы дважды: один раз серверной функцией обучения,
/// второй — как обычное событие ухода.
///
/// Кормление `feed` — тоже: мишку кормят блюдом за монеты или рецептом, и
/// сытость с деньгами считают их собственные функции (feed_dish,
/// complete_recipe). Отправь его ещё и как уход — сытость прибавилась бы
/// дважды, а монеты за «покормил» пришли бы вдобавок к списанию за блюдо.
///
/// ## Когда сети нет
///
/// Действие кладётся в очередь и ждёт. Показатели при этом двигает локальный
/// контроллер, так что мишка ведёт себя живо, а монеты не начисляются: их
/// считает только сервер (КП 11.1), и нарисовать их авансом значит отобрать
/// при следующем входе.
///
/// Очередь отправляется по порядку. «Покормить, потом умыть» и «умыть,
/// потом покормить» дают разный итог, и переставлять их местами нельзя.
///
/// Уровни обучения и расстановка идут не через эту очередь, а через
/// отложенное на телефоне ([outbox], макет 12.12, п. 6): без связи они
/// переживают перезапуск и досылаются, а повтор сервер не засчитывает
/// дважды.
class ProgressSync {
  ProgressSync({
    required this.store,
    required this.bear,
    required this.game,
    this.onSnapshot,
    this.localOnly = false,
    Outbox? outbox,
  }) : outbox = outbox ?? Outbox.memory() {
    bear.onAction = _onAction;
    // Гость без аккаунта и без сети (так открывается и приложение в панели
    // заказчика — там нет выхода в интернет): покупки и еда проводятся на
    // телефоне, как до сервера. Сверять их не с кем, а отказ «нет сети»
    // откатывал бы каждую покупку у него на глазах. У кого есть аккаунт —
    // деньги только через сервер (КП 11.1).
    if (!localOnly) {
      game.onBuy = buy;
      game.onDish = dish;
      game.onRecipe = recipe;
    }
    game.onLevelDone = (categoryId, level, reward) =>
        unawaited(levelDone(categoryId, level, reward: reward));
    game.onClaimGift = claimGift;
    if (!localOnly) {
      game.onRestoreStreak = restoreStreak;
      game.onReferral = referral;
      game.onRedeemReferral = redeemReferral;
    }
    game.onPlace = (itemId, {required placed, slot}) =>
        unawaited(place(itemId, placed: placed, slot: slot));
    game.onBottle = () => unawaited(bottle());
  }

  /// Куда уходят действия. Запуск без сети начинается с хранилища в памяти;
  /// когда связь вернётся, [reconnect] меняет его на сервер.
  ProgressStore store;
  final BearController bear;
  final GameState game;

  /// Играть без сервера: гость без аккаунта и без сети.
  final bool localOnly;

  /// Уровни обучения и расстановка, которые ещё не дошли до сервера. С
  /// учёткой — на телефоне (`BootResult.outbox`), иначе в памяти.
  final Outbox outbox;

  bool _disposed = false;

  /// Вызывается после каждого успешного ответа сервера — например, чтобы
  /// положить свежий снимок в кеш на устройстве.
  final void Function(PetSnapshot snapshot)? onSnapshot;

  /// Действия, которые не доехали. Уход, блюда и рецепты — в одной
  /// очереди: все они двигают одну и ту же сытость.
  final List<_Job> _queue = [];

  /// Отправка идёт по одному: два одновременных вызова серверных функций
  /// пересчитывают показатели от одного и того же замера, и эффект второго
  /// теряется.
  bool _sending = false;

  /// Было ли последнее обращение удачным. По нему интерфейс может показать,
  /// что работает без сети.
  bool get isOnline => _online;
  bool _online = true;

  int get pendingCount => _queue.length;

  /// Действия, которые сервер учитывает как уход (КП 6.4).
  static const Set<BearAction> _careActions = {
    BearAction.wash,
    BearAction.sleep,
    BearAction.wake,
    BearAction.play,
    BearAction.pet,
    BearAction.dressUp,
    BearAction.decorate,
  };

  void _onAction(BearAction action) {
    if (!_careActions.contains(action)) return;
    _enqueue(_Job((store) => store.recordCare(action)));
  }

  Future<bool> _enqueue(_Job job) {
    _queue.add(job);
    unawaited(_drain());
    return job.done.future;
  }

  /// Блюдо за монеты (КП 8.2): [FoodAnswer.fed] — сервер списал и
  /// накормил, [FoodAnswer.full] — отказал, мишка сыт («Я сыт!»),
  /// [FoodAnswer.rejected] — другой отказ (не хватило монет, нет блюда).
  ///
  /// Без связи ответ ждёт, пока блюдо не уедет: монеты уже списаны на
  /// экране, и вернуть их можно только по отказу сервера.
  Future<FoodAnswer> dish(String dishId) =>
      _food(_Job((store) => store.feedDish(dishId)));

  /// Бутылочка новорождённого — уход «покормить» (КП 6.4): сервер
  /// прибавляет сытость и монеты за уход своей функцией `record_care`. Через
  /// общий путь `feed` не идёт (там он отсечён, чтобы блюда не считались
  /// дважды), поэтому — отдельно, в той же очереди.
  Future<bool> bottle() =>
      _enqueue(_Job((store) => store.recordCare(BearAction.feed)));

  /// Приготовленный рецепт (КП 8.4): награду начисляет сервер. Ответ — как
  /// у [dish].
  Future<FoodAnswer> recipe(String recipeId) =>
      _food(_Job((store) => store.completeRecipe(recipeId)));

  /// Еда в общей очереди и что ответил сервер. «Сыт» (`TT409`) — порог у
  /// сервера не тот, что телефон прочитал при входе (его поставили, пока
  /// приложение было открыто): настройки перечитываются, и следующий отказ —
  /// сразу на телефоне ([FoodRules]).
  Future<FoodAnswer> _food(_Job job) async {
    if (await _enqueue(job)) return FoodAnswer.fed;
    if (job.rejectedCode != ProgressStoreException.bearFull) {
      return FoodAnswer.rejected;
    }
    unawaited(_refreshFoodRules());
    return FoodAnswer.full;
  }

  Future<void> _refreshFoodRules() async {
    try {
      FoodRules.apply(await store.config());
    } on Object catch (error) {
      debugPrint('[TeddyTales] порог сытости не перечитан: $error');
    }
  }

  /// Сообщает о пройденном уровне обучения (КП 9.5).
  ///
  /// Отдельно от очереди ухода: награду считает своя функция, и порядок с
  /// действиями ухода тут не важен. Уровень сначала ложится в отложенное на
  /// телефоне ([outbox]) и уходит оттуда (макет 12.12, п. 6): без связи —
  /// ждёт её, в том числе после перезапуска; до тех пор ответы сервера не
  /// откатывают монеты [reward] и прогресс ([Outbox.overlay]). До 12.12 без
  /// связи уровень пропадал совсем. Повтор сервер не оплачивает
  /// (`complete_level`, миграция 0010).
  Future<void> levelDone(String categoryId, int level, {required int reward}) {
    outbox.addLevel(categoryId, level, reward);
    return flushOutbox();
  }

  /// Подарок дня (миграция 0017). `false` — уже забран или нет связи.
  Future<bool> claimGift() async {
    try {
      _apply(await store.claimDailyGift());
      return true;
    } on Object catch (error) {
      _offline(error);
      return false;
    }
  }

  /// Выкупить вчерашний пропуск подарка дня (миграция 0023).
  Future<RestoreResult> restoreStreak() async {
    try {
      _apply(await store.restoreGiftStreak());
      return RestoreResult.ok;
    } on Object catch (error) {
      if (error is ProgressStoreException && error.isRejected) {
        _online = true;
        return error.code == ProgressStoreException.notEnoughCoins
            ? RestoreResult.noCoins
            : RestoreResult.failed;
      }
      _offline(error);
      return RestoreResult.failed;
    }
  }

  /// Мой код приглашения (миграция 0021). `null` — нет связи.
  Future<ReferralInfo?> referral() async {
    try {
      final info = await store.referral();
      _online = true;
      return info;
    } on Object catch (error) {
      _offline(error);
      return null;
    }
  }

  /// Ввести код друга: монеты обоим начисляет сервер.
  Future<RedeemResult> redeemReferral(String code) async {
    try {
      _apply(await store.redeemReferral(code));
      return RedeemResult.ok;
    } on Object catch (error) {
      // Отказ по коду — связь есть, просто код не подошёл.
      if (error is ProgressStoreException && error.isRejected) {
        _online = true;
      } else {
        _offline(error);
      }
      return switch (error is ProgressStoreException ? error.code : null) {
        ProgressStoreException.notFound => RedeemResult.notFound,
        ProgressStoreException.notYourPet => RedeemResult.ownCode,
        ProgressStoreException.alreadyOwned => RedeemResult.alreadyUsed,
        ProgressStoreException.tooLate => RedeemResult.tooLate,
        ProgressStoreException.limitReached => RedeemResult.inviterFull,
        _ => RedeemResult.offline,
      };
    }
  }

  /// Покупки, которые сервер ещё не подтвердил: id вещи → итог покупки.
  ///
  /// Проверка 06.12 (U-05): купленная вещь сразу встаёт в комнату, и её
  /// место уходило на сервер раньше, чем легла сама покупка. Сервер пускает
  /// в `room_layout` только вещь из инвентаря — место отвергалось, и после
  /// перезапуска вещь снова лежала в ленте «Обставить» (8 из 10 покупок у
  /// одного гостя). Теперь место вещи ждёт свою покупку ([place]).
  final Map<String, Future<bool>> _buying = {};

  /// Покупка предмета (КП 11.1). Возвращает `false`, если сервер отказал —
  /// не хватило монет или предмет уже куплен.
  Future<bool> buy(String itemId) {
    final pending = _buying[itemId];
    if (pending != null) return pending;
    final result = _buy(itemId);
    _buying[itemId] = result;
    result.whenComplete(() {
      if (identical(_buying[itemId], result)) _buying.remove(itemId);
    });
    return result;
  }

  Future<bool> _buy(String itemId) async {
    // Запуск из кеша, сервер ещё догоняется (заказчик 12.12: «ждёт
    // сервер»): вещь уже в комнате, покупка ждёт подключения, а не
    // откатывается у игрока на глазах. Не подключились — отказ, как без
    // сети: списать монеты может только сервер (КП 11.1).
    final catchUp = _catchUp;
    if (catchUp != null) await catchUp;
    try {
      _apply(await store.buyItem(itemId));
      return true;
    } on Object catch (error) {
      _offline(error);
      return false;
    }
  }

  /// Переименовывает питомца (КП 2.3).
  ///
  /// Возвращает `null`, если сервер имя принял, иначе — что с ним не так.
  /// Локально имя не меняем до ответа: в отличие от покупки, здесь нечего
  /// откатывать красиво — человек увидел бы новое имя, а через секунду
  /// старое, и не понял бы, приняли его или нет.
  ///
  /// [locale] — язык игры (`ru`, `en`, `zh`): с ним имя уходит в очередь
  /// проверки имён (КП 15.6). До 06.12 не передавался, и китайское «泰迪»
  /// приходило проверяющему с пометкой «русский» (тест 06.12, U-61).
  Future<String?> rename(String name, {String locale = 'ru'}) async {
    try {
      _apply(await store.renamePet(name, locale: locale));
      return null;
    } on Object catch (error) {
      _offline(error);
      return error.toString();
    }
  }

  /// Изменения обстановки уходят по одному и по порядку: место вещи может
  /// ждать её покупку, и «поставить» не должно обогнать следующее за ним
  /// «убрать» той же вещи.
  Future<void> _room = Future<void>.value();

  /// Ставит предмет в комнату или убирает (КП 10.7).
  ///
  /// Вещь, покупка которой ещё едет на сервер, ставится только после
  /// покупки (U-05): сервер не принимает место вещи, которой нет в
  /// инвентаре. Сервер покупку отклонил — место не записывается: вещи у
  /// игрока нет.
  ///
  /// Место уходит через отложенное на телефоне ([outbox], макет 12.12,
  /// п. 6): без связи — ждёт её и переживает перезапуск. До 12.12 без связи
  /// расстановка на сервер не уходила, и после перезапуска комната
  /// возвращалась к прежней. Запись места повторять безопасно.
  Future<void> place(String itemId, {required bool placed, String? slot}) {
    final pendingBuy = _buying[itemId];
    final next = _room.then((_) async {
      if (pendingBuy != null && !await pendingBuy && placed) return;
      outbox.addPlace(itemId, placed: placed, slot: slot);
      final current = store;
      if (current is MemoryStore) {
        // Без сервера — обстановка в памяти, как раньше; на сервер — из
        // отложенного, когда он ответит ([reconnect]).
        await current.setPlaced(itemId, placed: placed, slot: slot);
        return;
      }
      await flushOutbox();
    });
    _room = next;
    return next;
  }

  /// Проходы по отложенному — по одному и по порядку: уровень 3 после
  /// уровня 2 (иначе сервер не оплатил бы второй), «поставить» до «убрать».
  Future<void> _outboxRun = Future<void>.value();

  /// Проход, который ещё не начался: второй такой же не нужен — он и так
  /// заберёт всё, что успело лечь.
  Future<void>? _outboxQueued;

  /// Дослать отложенное ([outbox]): после каждого уровня и места, после
  /// подключения к серверу ([reconnect]), при возвращении в приложение и
  /// при запуске ([retry]), после удачного ухода. Нет связи — одна
  /// попытка, остальное ждёт следующего раза, без лавины повторов.
  Future<void> flushOutbox() {
    final queued = _outboxQueued;
    if (queued != null) return queued;
    late final Future<void> next;
    next = _outboxRun.then((_) {
      if (identical(_outboxQueued, next)) _outboxQueued = null;
      return _sendOutbox();
    });
    _outboxQueued = next;
    _outboxRun = next;
    return next;
  }

  Future<void> _sendOutbox() async {
    while (!_disposed) {
      final current = store;
      if (current is MemoryStore) return;
      final entry = outbox.first;
      if (entry == null) return;
      try {
        switch (entry) {
          case LevelEntry(:final category, :final level):
            final snapshot = await current.completeLevel(category, level);
            if (_disposed) return;
            // Сначала снять: ответ на сам уровень уже засчитал его —
            // монеты за него не прибавляются второй раз ([Outbox.overlay]).
            outbox.remove(entry);
            _apply(snapshot);
          case PlaceEntry(:final item, :final placed, :final slot):
            await current.setPlaced(item, placed: placed, slot: slot);
            if (_disposed) return;
            outbox.remove(entry);
            _online = true;
        }
      } on Object catch (error) {
        if (_disposed) return;
        if (Outbox.refused(error)) {
          // Сервер ответил и отказал — повтор не поможет: снимаем, чтобы
          // не держать остальное. Монеты поправит его следующий ответ.
          debugPrint('[TeddyTales] сервер отказал: $error');
          _online = true;
          outbox.remove(entry);
          continue;
        }
        _offline(error);
        return;
      }
    }
  }

  Future<void> _drain() async {
    if (_sending || _queue.isEmpty) return;
    _sending = true;
    try {
      while (_queue.isNotEmpty) {
        final job = _queue.first;
        try {
          _apply(await job.send(store));
          job.done.complete(true);
          // Связь есть — заодно уходит отложенное, если ждало её.
          if (outbox.isNotEmpty) unawaited(flushOutbox());
        } on Object catch (error) {
          if (error is ProgressStoreException && error.isRejected) {
            // Сервер ответил отказом. Повтор не поможет — убираем и идём
            // дальше, а тот, кто ждёт ответа, откатит своё.
            debugPrint('[TeddyTales] сервер отказал: $error');
            _online = true;
            job.rejectedCode = error.code;
            job.done.complete(false);
            _queue.removeAt(0);
            continue;
          }
          // Не вышло — оставляем действие в очереди и прекращаем попытки.
          // Повторять сразу бессмысленно: если сети нет, она не появится
          // за миллисекунду, а очередь при этом разрослась бы до сотен
          // запросов, которые все разом уйдут при возвращении связи.
          _offline(error);
          return;
        }
        _queue.removeAt(0);
      }
    } finally {
      _sending = false;
    }
  }

  /// Пробует отправить накопленное. Зовётся при запуске (отложенное с
  /// прошлого раза — [outbox]) и когда приложение вернулось из фона: связь
  /// к этому моменту часто уже есть.
  Future<void> retry() async {
    await Future.wait([_drain(), flushOutbox()]);
  }

  /// Сколько фон ждёт сервер (план 12.12). Игрок в это время играет, а не
  /// смотрит на колесо, поэтому предел длиннее, чем при запуске: раньше те
  /// же 8 с на 2–3 запроса подряд из Китая почти не укладывались, и
  /// подключение растягивалось на минуты.
  static const Duration backgroundWait = Duration(seconds: 30);

  /// Подключение, которое идёт сейчас. Пока оно идёт, покупки ждут его
  /// ([_buy]), а повторный [reconnect] получает тот же итог.
  Future<bool>? _catchUp;

  /// Идёт ли подключение к серверу после запуска без него.
  bool get catchingUp => _catchUp != null;

  /// Снимок, с которым подключились ([reconnect] вернул `true`): по нему
  /// игра включает то, что без сервера выключено (имя, «гостил у
  /// бабушки»). `null` — ещё не подключались.
  PetSnapshot? get connectedWith => _connectedWith;
  PetSnapshot? _connectedWith;

  /// Запуск был без сети, а теперь сервер отвечает: дальше работаем с ним
  /// (проверка 17.11 — раньше приложение до перезапуска оставалось в
  /// памяти, а действия терялись). Уход, сыгранный без сети, уходит на
  /// сервер по порядку; снимок сервера становится истиной. `true` —
  /// подключились.
  ///
  /// [loading] — запрос, начатый ещё при запуске (`BootResult.pendingLoad`):
  /// его ответ и берётся, нового не шлём. Мишка подрос, пока сервер
  /// догонялся, — играет сцена роста, как при росте в игре ([_apply];
  /// заказчик 12.12).
  Future<bool> reconnect(
    ProgressStore online, {
    Future<PetSnapshot>? loading,
    Duration timeout = backgroundWait,
  }) {
    if (store is! MemoryStore) return Future.value(false);
    final running = _catchUp;
    if (running != null) return running;
    late final Future<bool> next;
    next = _connect(online, loading ?? online.load(), timeout).whenComplete(() {
      if (identical(_catchUp, next)) _catchUp = null;
    });
    return _catchUp = next;
  }

  Future<bool> _connect(
    ProgressStore online,
    Future<PetSnapshot> loading,
    Duration timeout,
  ) async {
    final offline = store;
    if (offline is! MemoryStore) return false;
    try {
      final snapshot = await loading.timeout(timeout);
      _connectedWith = snapshot;
      store = online;
      // Комната — с сервера (п. 19 списка, 14.12): игра открылась из кеша, и
      // если в кеше расстановки не было, комната стояла голой до конца
      // запуска. Отложенное игрока (переставил без связи) — сверху.
      final room = outbox.overlay(snapshot);
      game.setRoom(
        owned: room.inventory,
        placed: room.placed,
        slots: room.slots,
      );
      _apply(snapshot);
      for (final action in [...offline.pending]) {
        // `feed` в очереди без сети — только бутылочка ([bottle])
        if (_careActions.contains(action) || action == BearAction.feed) {
          unawaited(_enqueue(_Job((store) => store.recordCare(action))));
        }
      }
      offline.pending.clear();
      // Уровни и расстановка, сделанные без связи (и с прошлого запуска).
      unawaited(flushOutbox());
      return true;
    } on Object catch (error) {
      debugPrint('[TeddyTales] сервер пока не отвечает: $error');
      return false;
    }
  }

  void _apply(PetSnapshot answer) {
    // Без сервера (гость без сети, песочница) «ответ» — снимок из памяти,
    // сделанный при запуске. Истиной он не является: применить его значило
    // бы после каждого «погладить» или «уложить спать» откатывать шкалы и
    // возраст к стартовым, а сон — отменять. Действие уже сыграно на
    // телефоне и ждёт сервера в очереди.
    if (store is MemoryStore) return;
    _online = true;
    // Уровень, который ещё не дошёл до сервера, не откатывается: монеты за
    // него и прогресс остаются на экране, пока он не дойдёт (макет 12.12,
    // п. 6). В кеш — ответ как есть ([onSnapshot]): отложенное хранится
    // отдельно и накладывается при запуске.
    final snapshot = outbox.overlay(answer);
    // Состояние с сервера главнее локального: показатели он пересчитал по
    // своим часам (КП 1.5), монеты начислил по своим правилам.
    // Сервер вырастил мишку (КП 5.6): стадия меняется не молча, а через
    // переход взросления — риг получает `trg_stage_up` на каждую ступень.
    final before = bear.state.stage;
    final after = snapshot.state.stage;
    if (after.riveValue > before.riveValue) {
      bear.restoreState(snapshot.state.copyWith(stage: before));
      while (bear.state.stage.riveValue < after.riveValue) {
        if (!bear.growUp()) break;
      }
      game.celebrateStage(after, from: before);
    } else {
      bear.restoreState(snapshot.state);
    }
    game.setProfile(snapshot.profile);
    game.setAccount(snapshot.account);
    game.setEduProgress(snapshot.eduProgress);
    game.setGrowth(snapshot.growth);
    game.setAsleep(snapshot.asleep);
    if (!snapshot.daily.isEmpty) game.setDaily(snapshot.daily);
    // Шкалы между ответами идут с теми скоростями, что прислал сервер:
    // во сне медленнее, у малыша быстрее (миграция 0016).
    if (snapshot.decay case final decay?) bear.setDecayConfig(decay);
    // Ответы на действия (покормить, купить, подарок дня…) мест вещей не
    // несут — их дочитывает только полная загрузка (`SupabaseStore.load`).
    // До 14.12 такой ответ ложился в кеш как есть, и следующий запуск из
    // кеша открывал голую комнату (п. 19 списка). Теперь в кеш — с той
    // расстановкой, что сейчас в игровой.
    onSnapshot?.call(
      answer.slots.isEmpty ? answer.copyWith(slots: game.slots) : answer,
    );
  }

  void _offline(Object error) {
    _online = false;
    debugPrint('[TeddyTales] действие не ушло: $error');
  }

  void dispose() {
    // Отложенное остаётся на телефоне: недошедшее уйдёт при следующем
    // запуске. После этой точки мост его не трогает.
    _disposed = true;
    bear.onAction = null;
    game.onBuy = null;
    game.onDish = null;
    game.onRecipe = null;
    game.onLevelDone = null;
    game.onPlace = null;
    game.onClaimGift = null;
    game.onRestoreStreak = null;
    game.onReferral = null;
    game.onRedeemReferral = null;
    game.onBottle = null;
    _queue.clear();
  }
}

/// Одно отправление на сервер и тот, кто ждёт его итога.
class _Job {
  _Job(this.send);

  final Future<PetSnapshot> Function(ProgressStore store) send;
  final Completer<bool> done = Completer<bool>();

  /// Код отказа сервера (`TT409` и др.), если отказал.
  String? rejectedCode;
}
