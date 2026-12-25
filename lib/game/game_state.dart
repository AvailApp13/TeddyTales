import 'package:flutter/foundation.dart';

import '../bear/bear_action.dart';
import '../bear/bear_controller.dart';
import '../bear/bear_rig_spec.dart' show BearStage;
import '../backend/email_auth.dart' show SignUpOutcome;
import '../backend/pet_snapshot.dart'
    show AccountInfo, DailyInfo, GrowthOutlook;
import 'coin_bonus.dart';
import 'learning_content.dart' show eduContent, eduLevelsPerCategory;
import '../bear/bear_state.dart';
import 'food.dart';
import 'pet_profile.dart';
import 'referral_info.dart';
import 'room_slots.dart';
import 'shop_items.dart';
import 'test_stubs.dart';

export 'test_stubs.dart' show kTestWallet;

/// Состояние игры вокруг персонажа: кошелёк, инвентарь, обстановка комнаты,
/// прогресс обучения, настройки уведомлений.
///
/// Персонаж живёт отдельно, в [BearController] — этот класс на него ссылается и
/// дёргает, но своим состоянием не подменяет. Граница простая: всё, что уезжает
/// в риг, принадлежит контроллеру; всё остальное — здесь.
///
/// Хранится пока только в памяти. По КП 1.4 прогресс лежит на сервере и
/// восстанавливается на новом устройстве; backend выбран (Supabase), но не
/// подключён.

/// Что сервер ответил на еду (блюдо или рецепт).
enum FoodAnswer {
  /// Накормил: списал за блюдо или начислил за рецепт.
  fed,

  /// Отказал по другой причине (не хватило монет, нет такого блюда).
  rejected,

  /// Отказал, потому что мишка сыт (`TT409`, `check_hungry` — «Я сыт!»):
  /// телефон ещё не знал порога сервера ([FoodRules]).
  full,
}

/// Что вышло, когда на кухне предложили готовое блюдо.
enum FoodOffer {
  /// Мишка ест: монеты списаны.
  fed,

  /// Мишка сыт и отказался — ничего не списано и не съедено («Я сыт!»).
  full,

  /// Не хватило монет.
  noCoins,
}

/// Сервер не накормил сытого: блюдо или рецепт [id] (`recipe`). Главный
/// экран забирает его из [GameState.fullRefused].
typedef FullRefusal = ({String id, bool recipe});

class GameState extends ChangeNotifier {
  GameState({
    required this.bear,
    required PetProfile profile,
    Set<String>? owned,
    Set<String>? placed,
    Map<String, String>? slots,
    int walletFloor = kTestWallet,
    AccountInfo? account,
  }) : _account = account,
       _playerAge = account?.playerAge?.clamp(1, 120),
       // Порог кошелька: с 05.12 ноль (`kTestWallet`, как к выпуску) —
       // баланс как есть, монеты только с сервера. Если порог вернуть на
       // время проверки, это «поднять до порога», а не «выдать»: больше —
       // заработанное или пришедшее с сервера — не отнимается.
       //
       // Порог берётся параметром, а не константой напрямую: тесты про
       // нехватку монет иначе проверяли бы не то — с полным кошельком не
       // бывает «денег не хватило».
       _walletFloor = walletFloor,
       _profile = _floored(profile, walletFloor),
       // Наборы копируются, а не берутся как есть: снаружи легко прилетает
       // неизменяемый (`const {}` из теста, `Set.unmodifiable` из ответа
       // сервера), и первая же покупка падала бы на попытке в него
       // дописать.
       _owned = {...owned ?? _startingItems},
       // Дефолт — ПУСТАЯ сцена: только стены и пол, без мебели. Решение
       // заказчика: предметы не ставить заранее, герой один в кадре, а
       // комнату каждый собирает сам через раздел «Комната».
       _placed = {
         ...placed ?? const {'wall_rose', 'floor_wood'},
       } {
    _takeSlots(slots);
  }

  /// Где что стояло в игровой (сервер или кеш телефона, КП 10.7). Берётся
  /// только то, что можно поставить сейчас: место есть в игровой, вещь
  /// куплена, выставлена и сюда помещается. Остальное ждёт в ленте.
  void _takeSlots(Map<String, String>? slots) {
    for (final MapEntry(key: slotId, value: itemId)
        in (slots ?? const {}).entries) {
      final slot = roomSlots.where((s) => s.id == slotId).firstOrNull;
      if (slot == null || _slots.containsKey(slotId)) continue;
      if (_slots.containsValue(itemId)) continue;
      if (!_owned.contains(itemId) || !_placed.contains(itemId)) continue;
      if (!slot.takes(ItemCatalog.byId(itemId))) continue;
      _slots[slotId] = itemId;
    }
  }

  /// Комната с сервера (п. 19 списка, заказчик 14.12: «при повторном входе
  /// комната голая»): игра открылась из кеша телефона, а полный ответ
  /// сервера пришёл позже — вещи встают на свои места. [placed] и [slots] —
  /// как в ответе с отложенным игрока сверху (`Outbox.overlay`), купленное
  /// ([owned]) только добавляется. Серверу ничего не шлётся ([onPlace] не
  /// зовётся), «украсил» мишке не засчитывается. Пустой [placed] — ответ
  /// без комнаты, не трогаем.
  void setRoom({
    required Set<String> owned,
    required Set<String> placed,
    required Map<String, String> slots,
  }) {
    if (placed.isEmpty) return;
    final before = (
      owned: {..._owned},
      placed: {..._placed},
      slots: {..._slots},
    );
    _owned.addAll(owned);
    _placed
      ..clear()
      ..addAll(placed);
    _slots.clear();
    _takeSlots(slots);
    final same =
        setEquals(before.owned, _owned) &&
        setEquals(before.placed, _placed) &&
        mapEquals(before.slots, _slots);
    if (!same) notifyListeners();
  }

  /// Что даётся бесплатно на старте. КП 10.8: 12 предметов бесплатно.
  static const Set<String> _startingItems = {
    'bed',
    'rug',
    'lamp',
    'basket',
    'wall_rose',
    'floor_wood',
    'pillow_heart',
    'plant',
    'ball',
    'duck',
    'cubes',
    'out_yellow',
  };

  final BearController bear;

  // --- Точки подключения к серверу (КП 1.4) --------------------------------
  //
  // Не ссылка на хранилище, а колбэки, потому что порядок создания обратный:
  // сначала состояние игры, потом мост к серверу, который на него
  // подписывается. Со ссылкой получилось бы кольцо.
  //
  // Пока они не заданы — игра работает сама по себе, как работала до
  // появления сервера. Это и есть поведение в офлайне.

  /// Покупка предмета. Возвращает `false`, если сервер отказал.
  Future<bool> Function(String itemId)? onBuy;

  /// Блюдо за монеты: что ответил сервер ([FoodAnswer]).
  Future<FoodAnswer> Function(String dishId)? onDish;

  /// Приготовленный рецепт: награду начисляет сервер; что он ответил —
  /// [FoodAnswer].
  Future<FoodAnswer> Function(String recipeId)? onRecipe;

  /// Бутылочка новорождённого: на сервер уходит уход «покормить».
  void Function()? onBottle;

  /// Пройденный уровень обучения и монеты за новый уровень, как их показал
  /// экран: пока уровень не дошёл до сервера, они не откатываются
  /// (`Outbox.overlay`).
  void Function(String categoryId, int level, int reward)? onLevelDone;

  /// Предмет поставлен в комнату или убран.
  void Function(String itemId, {required bool placed, String? slot})? onPlace;

  final int _walletFloor;
  PetProfile _profile;
  final Set<String> _owned;

  static PetProfile _floored(PetProfile profile, int floor) =>
      profile.coins < floor ? profile.copyWith(coins: floor) : profile;
  final Set<String> _placed;

  /// Что в каком месте стоит: ключ — id слота, значение — id вещи.
  ///
  /// [_placed] остаётся как «что вообще выставлено» — на него смотрят
  /// магазин и комната, и он же уходит на сервер. Слоты — это где именно.
  final Map<String, String> _slots = {};

  final Map<String, int> _eduProgress = {};
  final Map<String, bool> _notifications = {
    for (final k in NotificationKind.values) k.id: k.onByDefault,
  };
  bool _quietHours = true;

  /// Возраст игрока. `null` — ещё не спрашивали; раздел игр спросит при
  /// первом входе. Хранится только в профиле и выбирает набор контента
  /// (см. `lib/game/audience.dart`). ЗАГЛУШКА по хранению: слоя сохранения
  /// у приложения пока нет вообще, с его появлением возраст уедет туда же,
  /// куда кошелёк и прогресс.
  int? _playerAge;

  /// Личный кабинет: как вошёл, почта, когда зарегистрирован. `null` —
  /// сервера не было (офлайн), показывать нечего.
  AccountInfo? get account => _account;
  AccountInfo? _account;

  void setAccount(AccountInfo account) {
    _account = account;
    // Возраст игрока сервер помнит (`players.player_age`): без этого вопрос
    // о возрасте задавался при каждом запуске (проверка 17.11).
    if (account.playerAge case final age? when _playerAge == null) {
      _playerAge = age.clamp(1, 120);
    }
    notifyListeners();
  }

  /// Пройденные уровни обучения с сервера (`edu_progress`): после
  /// перезапуска игрок продолжает с того уровня, где остановился, а не с
  /// первого (проверка 17.11). Берётся большее: уровень, пройденный только
  /// что и ещё не подтверждённый сервером, не откатывается.
  void setEduProgress(Map<String, int> progress) {
    var changed = false;
    for (final MapEntry(:key, :value) in progress.entries) {
      final done = value.clamp(0, eduLevelsPerCategory);
      if (done > (_eduProgress[key] ?? 0)) {
        _eduProgress[key] = done;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// Прогноз роста с сервера (КП 5.6, 5.7): для уведомления «Новая
  /// стадия» (КП 13.1). Без сервера — пустой.
  GrowthOutlook get growth => _growth;
  GrowthOutlook _growth = const GrowthOutlook();

  void setGrowth(GrowthOutlook growth) {
    _growth = growth;
    notifyListeners();
  }

  /// Подарок дня, задания дня и недели (миграция 0017).
  DailyInfo get daily => _daily;
  DailyInfo _daily = const DailyInfo();

  void setDaily(DailyInfo daily) {
    // Что сервер начислил сверх действия — задание, «вовремя» (U-57).
    _bonuses.addAll(coinBonuses(_daily, daily));
    _daily = daily;
    notifyListeners();
  }

  /// Бонусы монет, о которых игроку ещё не сказали ([coinBonuses]; тест
  /// 06.12, U-57: «завтрак +5» и «задание дня +10» приходили молча).
  /// Главный экран забирает их и показывает плашками сверху.
  List<CoinBonus> takeBonuses() {
    if (_bonuses.isEmpty) return const [];
    final taken = List<CoinBonus>.of(_bonuses);
    _bonuses.clear();
    return taken;
  }

  final List<CoinBonus> _bonuses = [];

  /// Забрать подарок дня на сервере. `null` — связи с сервером нет.
  Future<bool> Function()? onClaimGift;

  Future<bool> claimGift() async => await onClaimGift?.call() ?? false;

  /// Выкупить вчерашний пропуск подарка дня за монеты (миграция 0023).
  Future<RestoreResult> Function()? onRestoreStreak;

  Future<RestoreResult> restoreStreak() async =>
      await onRestoreStreak?.call() ?? RestoreResult.failed;

  /// Идёт первый запуск: «Родился малыш!» и имя (или напоминание про имя).
  /// Пока `true`, остальные окна (подарок дня, праздник монет) ждут —
  /// не открываются поверх.
  final ValueNotifier<bool> onboarding = ValueNotifier(false);

  /// В этот запуск малыш родился — показана карточка «Родился малыш!».
  /// Заказчик 06.12 (решение 3): в первый вход только рождение и имя, окно
  /// «Сегодня» — со следующего входа (подарок первого дня — в профиле →
  /// «Сегодня»).
  bool firstEntry = false;

  /// Прошлый раз игрок был в игре давно (`kLongBreak` в
  /// `lib/game/last_visit.dart`): мишка здоровается «Я скучал» — U-42.
  bool longBreak = false;

  @override
  void dispose() {
    onboarding.dispose();
    super.dispose();
  }

  /// «Пригласи друга» (миграция 0021). `null` — нет аккаунта или связи.
  Future<ReferralInfo?> Function()? onReferral;
  Future<RedeemResult> Function(String code)? onRedeemReferral;

  Future<ReferralInfo?> referral() async => await onReferral?.call();

  Future<RedeemResult> redeemReferral(String code) async =>
      await onRedeemReferral?.call(code) ?? RedeemResult.offline;

  /// Мишка подрос на сервере: на какую стадию. Главный экран показывает
  /// праздник и сбрасывает.
  BearStage? stageUp;

  /// С какой стадии подрос ([stageUp]): пропущено 2–3 стадии — анимация
  /// роста играет переходы по очереди (ТЗ 5.6, макет 05.12). `null` — на
  /// одну ступень.
  BearStage? stageUpFrom;

  void celebrateStage(BearStage stage, {BearStage? from}) {
    stageUp = stage;
    stageUpFrom = from;
    notifyListeners();
  }

  /// Долго не заходил — мишка гостил у бабушки (миграция 0016). Главный
  /// экран один раз показывает встречу и сбрасывает флаг.
  bool welcomeBack = false;

  /// «Гостил у бабушки» пришло позже запуска — с ответом сервера, который
  /// догонял запуск из кеша (план 12.12): главный экран узнаёт об этом по
  /// уведомлению и показывает встречу.
  void greetAfterBreak() {
    welcomeBack = true;
    notifyListeners();
  }

  /// Спит ли мишка (сервер, миграция 0016): уложили — спит, пока не
  /// разбудят, не займутся им или не выспится сам.
  bool get asleep => _asleep;
  bool _asleep = false;

  void setAsleep(bool asleep) {
    if (asleep == _asleep) return;
    _asleep = asleep;
    notifyListeners();
  }

  PetProfile get profile => _profile;
  int get coins => _profile.coins;

  Set<String> get owned => Set.unmodifiable(_owned);
  Set<String> get placed => Set.unmodifiable(_placed);
  bool get quietHours => _quietHours;

  bool isOwned(String id) => _owned.contains(id);
  bool isPlaced(String id) => _placed.contains(id);

  /// Что стоит в этом месте. `null` — место свободно.
  String? itemInSlot(String slotId) => _slots[slotId];

  /// В каком месте стоит эта вещь. `null` — нигде.
  String? slotOf(String itemId) {
    for (final entry in _slots.entries) {
      if (entry.value == itemId) return entry.key;
    }
    return null;
  }

  Map<String, String> get slots => Map.unmodifiable(_slots);

  /// Ставит вещь в место. Вещь, которая там стояла, возвращается в
  /// инвентарь: место одно, и две вещи в нём не помещаются.
  ///
  /// Вещь, стоящая в другом месте, переезжает сюда — не раздваивается.
  void placeInSlot(String slotId, String itemId) {
    if (!isOwned(itemId)) return;

    final previous = _slots[slotId];
    if (previous == itemId) return;

    if (previous != null) {
      _placed.remove(previous);
      onPlace?.call(previous, placed: false);
    }

    final from = slotOf(itemId);
    if (from != null) _slots.remove(from);

    _slots[slotId] = itemId;
    _placed.add(itemId);

    bear.recordAction(BearAction.decorate);
    onPlace?.call(itemId, placed: true, slot: slotId);
    notifyListeners();
  }

  /// Освобождает место.
  void clearSlot(String slotId) {
    final itemId = _slots.remove(slotId);
    if (itemId == null) return;

    _placed.remove(itemId);
    bear.recordAction(BearAction.decorate);
    onPlace?.call(itemId, placed: false);
    notifyListeners();
  }

  bool isNotificationOn(String id) => _notifications[id] ?? false;

  /// Сколько уровней категории пройдено (КП 9.2, по 10 на категорию).
  int eduProgress(String categoryId) => _eduProgress[categoryId] ?? 0;

  /// Остались ли непройденные уровни обучения — тогда есть о чём напомнить
  /// уведомлением «Задание» (КП 13.1).
  bool get hasLearningLeft =>
      eduContent.keys.any((id) => eduProgress(id) < eduLevelsPerCategory);

  int? get playerAge => _playerAge;

  void setPlayerAge(int age) {
    _playerAge = age.clamp(1, 120);
    notifyListeners();
  }

  // --- Кошелёк (КП 11.1) ---------------------------------------------------

  void earn(int amount) {
    if (amount <= 0) return;
    _profile = _profile.copyWith(coins: _profile.coins + amount);
    notifyListeners();
  }

  /// Возвращает `false`, если монет не хватило.
  bool spend(int amount) {
    if (amount <= 0 || _profile.coins < amount) return false;
    _profile = _profile.copyWith(coins: _profile.coins - amount);
    notifyListeners();
    return true;
  }

  /// Профиль с сервера: баланс — как прислал сервер (с 05.12 порога нет,
  /// `kTestWallet` = 0). Если порог вернуть на время проверки, он
  /// держится и здесь: сервер про добавку телефона не знает.
  void setProfile(PetProfile profile) {
    _profile = _floored(profile, _walletFloor);
    notifyListeners();
  }

  // --- Еда (КП 8) ----------------------------------------------------------

  /// Мишка сыт — кухня отказывает («Я сыт!», КП 6.4): «Еда» на телефоне не
  /// ниже порога сервера ([FoodRules]; 0 — отказа нет). Так отказывают и
  /// блюдо ([offerDish]), и рецепт — до начала готовки, — и бутылочка.
  bool get full => FoodRules.refuses(bear.stats.food);

  /// Сервер не накормил сытого (`TT409`): телефон ещё не знал порога —
  /// настройки прочитаны раньше, чем порог поставили на сервере. Главный
  /// экран забирает это значение (и обнуляет): блюдо возвращается на стол,
  /// приготовленное мишка не ест, и — тот же отказ «Я сыт!».
  FullRefusal? fullRefused;

  /// Предложили готовое блюдо на кухне. Сытый ([full]) отказывается сразу,
  /// на телефоне: ни монет, ни «Еды», ни запроса на сервер. Иначе — как
  /// [feedWithDish].
  FoodOffer offerDish(Dish dish) {
    if (full) return FoodOffer.full;
    return feedWithDish(dish) ? FoodOffer.fed : FoodOffer.noCoins;
  }

  /// Покормить готовым блюдом. Возвращает `false`, если не хватило монет.
  ///
  /// Как и покупка предмета: на экране списывается сразу, чтобы мишка ел
  /// без задержки, а сервер списывает с кошелька кабинета по своей цене и
  /// присылает настоящий баланс (КП 11.1).
  bool feedWithDish(Dish dish) {
    if (!spend(dish.price)) return false;
    final before = bear.stats.food;
    bear.feedBear(amount: dish.foodGain);
    final gained = bear.stats.food - before;

    onDish?.call(dish.id).then((answer) {
      if (answer == FoodAnswer.fed) return;
      // Сервер отказал — монеты возвращаем. Сытость при другом отказе
      // поправит следующий ответ сервера: съеденное на экране не отбираем.
      earn(dish.price);
      if (answer == FoodAnswer.full) _refusedFull(dish.id, gained);
    });
    return true;
  }

  /// Сытость от бутылочки — та же, что у ухода «покормить» на сервере
  /// (`game_config.care_gain.feed` = 35, миграция 0004).
  static const double bottleFood = 35;

  /// Бутылочка новорождённого (КП 5; ТЗ: «кормление из бутылочки»,
  /// `act_eat` стадий 1–2; заказчик 01.12). Бесплатно: на телефоне «Еда»
  /// растёт сразу, сервер считает тот же уход «покормить», что уже есть
  /// (`record_care('feed')`: +35 сытости, монеты за уход в пределах
  /// дневного потолка) — для сытости новой серверной функции не нужно.
  /// Стадию проверяет приложение: кнопка «Бутылочка» — только у
  /// новорождённого. Сытому ([full]) бутылочку не дают — отказ на кухне
  /// («Я сыт!», только в приложении: сервер бутылочку не проверяет, решение
  /// заказчика 12.12).
  ///
  /// ⚠ ждёт согласования: задание дня «покорми» сервер считает только по
  /// блюдам (`dish:%`, миграция 0019) — бутылочка его не двигает, а блюд у
  /// новорождённого нет (`docs/baby-stage.md`, «Ждёт согласования»).
  ///
  /// [toServer] = false — только на телефоне: новорождённый показан
  /// проверочной плиткой на аккаунте другой стадии (плитка на сервер не
  /// уходит — не уходит и её бутылочка: ни сытости, ни монет за уход
  /// настоящему мишке). Следующий ответ сервера вернёт «Еду» к настоящей.
  void feedWithBottle({bool toServer = true}) {
    bear.feedBear(amount: bottleFood);
    if (toServer) onBottle?.call();
  }

  /// Успешно приготовленное блюдо: награда монетами и кормление. Сытому
  /// готовить не дают ([full] — отказ при выборе рецепта).
  ///
  /// Сервер отказал (сыт — `TT409`, или нет связи с отказом) — награды не
  /// было: монеты снимаются с экрана. Главный экран держит числа до
  /// пузыря «+N», а ответ приходит раньше — награда не появляется и не
  /// пропадает.
  void completeRecipe(Recipe recipe) {
    earn(recipe.reward);
    final before = bear.stats.food;
    bear.feedBear(amount: recipe.foodGain);
    final gained = bear.stats.food - before;
    onRecipe?.call(recipe.id).then((answer) {
      if (answer == FoodAnswer.fed) return;
      _takeBack(recipe.reward);
      if (answer == FoodAnswer.full) {
        _refusedFull(recipe.id, gained, recipe: true);
      }
    });
  }

  /// Снять с экрана монеты, которых сервер не начислил.
  void _takeBack(int amount) {
    if (amount <= 0) return;
    final coins = _profile.coins - amount;
    _profile = _profile.copyWith(coins: coins < 0 ? 0 : coins);
    notifyListeners();
  }

  /// Сервер сказал «сыт»: «Еда» на телефоне — без съеденного (сколько
  /// прибавилось на самом деле, [gained]), и главный экран показывает отказ
  /// ([fullRefused]).
  void _refusedFull(String id, double gained, {bool recipe = false}) {
    bear.takeBackFood(gained);
    fullRefused = (id: id, recipe: recipe);
    notifyListeners();
  }

  // --- Магазин (КП 11.2) ---------------------------------------------------

  /// Покупка предмета. Корзины нет (заказчик 24.09): каждая вещь
  /// покупается отдельно, после окна подтверждения.
  ///
  /// Списание идёт локально сразу, чтобы кнопка отвечала без задержки, а
  /// сервер подтверждает следом и присылает настоящий баланс. Цену он берёт
  /// свою (КП 11.1): присланная клиентом — это предложение купить слона за
  /// рубль.
  bool buy(String id) {
    final item = ItemCatalog.byId(id);
    if (isOwned(id)) return false;
    // Бесплатное (стены и пол, 09.10) берётся без списания: spend(0) — отказ.
    if (item.price > 0 && !spend(item.price)) return false;
    _owned.add(id);
    notifyListeners();

    final ask = onBuy;
    if (ask != null) {
      ask(id).then((ok) {
        if (ok) return;
        // Сервер отказал: возвращаем как было, иначе игрок унесёт предмет,
        // которого у него нет, и увидит откат при следующем запуске.
        _owned.remove(id);
        earn(item.price);
      });
    }
    return true;
  }

  // --- Комната (КП 10.7) ---------------------------------------------------

  /// Ставит или убирает предмет. Обои и пол — единственные в своём роде,
  /// поэтому выбор одного снимает предыдущий — и на сервере тоже (п. 20
  /// списка, 14.12: до того серверу уходило только «новые поставлены», на
  /// нём копились все когда-либо выбранные обои, и после повторного входа
  /// комната показывала прежние).
  void togglePlaced(String id) {
    if (!isOwned(id)) return;

    final item = ItemCatalog.byId(id);
    var removed = const <String>[];
    if (item.kind == ItemKind.wallpaper || item.kind == ItemKind.floor) {
      removed = [
        for (final other in _placed)
          if (other != id && ItemCatalog.byIdOrNull(other)?.kind == item.kind)
            other,
      ];
      _placed
        ..removeAll(removed)
        ..add(id);
    } else if (!_placed.remove(id)) {
      _placed.add(id);
    }

    bear.recordAction(BearAction.decorate);
    for (final other in removed) {
      onPlace?.call(other, placed: false);
    }
    onPlace?.call(id, placed: _placed.contains(id));
    notifyListeners();
  }

  /// Меняет одну вещь на другую на том же месте.
  ///
  /// Не то же самое, что «убрать» и следом «поставить». Во-первых, комната
  /// не должна мигнуть пустым местом посередине: для игрока это одно
  /// действие. Во-вторых, если новая вещь ещё не куплена и денег не хватает,
  /// старая обязана остаться на месте — иначе человек теряет то, что у него
  /// было, за попытку посмотреть другое.
  ///
  /// Возвращает `false`, если замена не состоялась.
  bool replacePlaced(String oldId, String newId) {
    if (oldId == newId) return false;
    if (!isOwned(newId) && !buy(newId)) return false;

    _placed
      ..remove(oldId)
      ..add(newId);

    bear.recordAction(BearAction.decorate);
    onPlace?.call(oldId, placed: false);
    onPlace?.call(newId, placed: true);
    notifyListeners();
    return true;
  }

  // --- Гардероб (КП 10.6) --------------------------------------------------

  /// Надевает или снимает вещь. Правило взаимного исключения комплекта и
  /// раздельных вещей живёт в [BearOutfit].
  void toggleWorn(String id) {
    if (!isOwned(id)) return;

    final item = ItemCatalog.byId(id);
    if (!item.kind.isWearable) return;

    final current = bear.state.outfit;
    final next = item.isWornIn(current)
        ? _clearSlot(current, item.kind)
        : item.applyTo(current);

    bear.setOutfit(next);
    bear.recordAction(BearAction.dressUp);
    notifyListeners();
  }

  BearOutfit _clearSlot(BearOutfit outfit, ItemKind kind) => switch (kind) {
    ItemKind.outfit => outfit.copyWith(outfitId: 0),
    ItemKind.top => outfit.copyWith(topId: 0),
    ItemKind.bottom => outfit.copyWith(bottomId: 0),
    ItemKind.headwear => outfit.copyWith(headwearId: 0),
    ItemKind.shoes => outfit.copyWith(shoesId: 0),
    ItemKind.accessory => outfit.copyWith(accessoryId: 0),
    _ => outfit,
  };

  // --- Обучение (КП 9) -----------------------------------------------------

  /// Засчитывает пройденный уровень: монеты, радость мишки, вклад в характер.
  /// `true` — уровень новый и монеты начислены. За повтор пройденного
  /// уровня сервер не платит (`complete_level`, миграция 0010), значит, и
  /// здесь не начисляется: иначе «+10» показывалось, а потом откатывалось.
  bool completeLevel(String categoryId, int level, {int reward = 10}) {
    final done = eduProgress(categoryId);
    final fresh = level >= done;
    if (fresh) {
      _eduProgress[categoryId] = (done + 1).clamp(0, 10);
      earn(reward);
    }
    bear.showHappy();
    bear.recordAction(BearAction.learn);
    // Награду на сервере считает своя функция — по таблице наград, а не по
    // числу, присланному отсюда (КП 9.5, 15.4).
    onLevelDone?.call(categoryId, level, reward);
    notifyListeners();
    return fresh;
  }

  // --- Уведомления (КП 13.2) -----------------------------------------------

  /// Удалить аккаунт навсегда (правило App Store 5.1.1: аккаунт создаётся в
  /// приложении — значит, и удаляется в нём). `true` — удалён, приложение
  /// возвращается на стартовую страницу. `null` — без сервера пункта нет.
  Future<bool> Function()? onDeleteAccount;

  /// Привязать Apple к гостевому кабинету (КП 1.3, 14.2). `null` — пункта
  /// нет: Apple не настроена, нет сервера или Apple уже привязана.
  Future<bool> Function()? onLinkApple;

  /// Привязать почту к гостевому кабинету (КП 1.3): мишка, монеты и вещи
  /// остаются. `null` — пункта нет: нет сервера или это уже не гость.
  /// Бросает `EmailAuthException`.
  Future<SignUpOutcome> Function(String email, String password)? onLinkEmail;

  /// «Восстановить покупки» (КП 11.3). `null` — за деньги ничего не
  /// продаётся (список товаров на сервере пуст), пункта нет.
  Future<void> Function()? onRestorePurchases;

  /// Сервер выдал покупку из магазина: предмет — в вещи, баланс — с
  /// сервера.
  void applyStoreGrant({String? item, int? balance}) {
    if (item != null) _owned.add(item);
    if (balance != null) {
      _profile = _profile.copyWith(coins: balance);
    }
    notifyListeners();
  }

  /// Спросить у телефона разрешение на уведомления. Ставит хозяин
  /// приложения; `null` — уведомлений на этой платформе нет (веб, тесты).
  Future<bool> Function()? onAskNotifications;

  /// Можно ли вообще спрашивать про напоминания.
  bool get canAskNotifications => onAskNotifications != null;

  /// Переключатель в настройках. Включили — телефон спрашивает разрешение:
  /// без него iPhone молча не покажет ни одного напоминания (КП 13.1).
  /// Отказ — переключатель возвращается назад, результат `false`.
  Future<bool> toggleNotification(String id) async {
    final on = !(_notifications[id] ?? false);
    _notifications[id] = on;
    notifyListeners();
    final ask = onAskNotifications;
    if (!on || ask == null || await ask()) {
      onSettingsChanged?.call();
      return true;
    }
    _notifications[id] = false;
    notifyListeners();
    return false;
  }

  /// «Да, напоминать» в мягком вопросе: разрешение и напоминания об уходе
  /// (голод, игра, сон). `false` — телефон не разрешил.
  Future<bool> enableCareReminders() async {
    final ask = onAskNotifications;
    if (ask == null || !await ask()) return false;
    for (final kind in const [
      NotificationKind.hungry,
      NotificationKind.play,
      NotificationKind.sleep,
    ]) {
      _notifications[kind.id] = true;
    }
    notifyListeners();
    onSettingsChanged?.call();
    return true;
  }

  void setQuietHours(bool value) {
    _quietHours = value;
    notifyListeners();
    onSettingsChanged?.call();
  }

  /// Настройки поменялись — сохранить на телефоне (`LocalCache`).
  VoidCallback? onSettingsChanged;

  /// Включённые уведомления по типам — для сохранения.
  Map<String, bool> get notificationSettings =>
      Map.unmodifiable(_notifications);

  /// Сохранённые настройки при запуске. Неизвестные типы пропускаются.
  void restoreSettings({Map<String, bool>? notifications, bool? quietHours}) {
    for (final MapEntry(:key, :value) in (notifications ?? const {}).entries) {
      if (_notifications.containsKey(key)) _notifications[key] = value;
    }
    if (quietHours != null) _quietHours = quietHours;
    notifyListeners();
  }
}

/// Итог выкупа серии подарка дня.
enum RestoreResult { ok, noCoins, failed }

/// Восемь типов уведомлений (КП 13.1).
enum NotificationKind {
  hungry('hungry', 'Голоден', true),
  play('play', 'Хочет играть', true),
  sleep('sleep', 'Пора спать', true),
  task('task', 'Задание', true),
  gift('gift', 'Подарок', true),
  stage('stage', 'Новая стадия', true),
  event('event', 'Событие', false),
  shopNews('shop', 'Новинки магазина', false);

  const NotificationKind(this.id, this.title, this.onByDefault);

  final String id;
  final String title;
  final bool onByDefault;
}
