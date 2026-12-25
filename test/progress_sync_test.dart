import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/memory_store.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/backend/progress_store.dart';
import 'package:teddy_tales/backend/progress_sync.dart';
import 'package:teddy_tales/bear/bear_action.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/game/food.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/referral_info.dart';
import 'package:teddy_tales/game/shop_items.dart';
import 'package:teddy_tales/game/pet_profile.dart';

import 'bear_controller_test.dart' show FakeRig;

/// Хранилище-протокол: запоминает, что у него просили, и отвечает так, как
/// велено в тесте. Настоящий сервер для этих проверок не нужен — важно не
/// что он посчитает, а что мост отправит и как поступит с ответом.
class _FakeStore implements ProgressStore {
  _FakeStore({this.failing = false});

  bool failing;

  /// Отказ сервера кодом (например, TT402), а не обрыв связи.
  String? rejectWith;
  final List<String> dishes = [];
  final List<String> recipes = [];
  final List<BearAction> care = [];
  final List<String> bought = [];
  final List<(String, int)> levels = [];
  final List<(String, bool)> placed = [];
  final Map<String, String> slots = {};

  PetSnapshot answer = _snapshotWith(coins: 100);

  /// Пока не завершён — покупка «едет» на сервер (U-05).
  Completer<void>? buyGate;

  /// Как `room_layout` на сервере: место принимается только у вещи из
  /// инвентаря (политика `room_layout_all`).
  bool layoutNeedsInventory = false;

  @override
  bool get isSignedIn => true;

  @override
  Future<void> signIn() async {}

  @override
  Future<PetSnapshot> load() async {
    if (failing) throw const ProgressStoreException('нет сети');
    return answer;
  }

  @override
  Future<PetSnapshot> recordCare(BearAction action) async {
    if (failing) throw const ProgressStoreException('нет сети');
    care.add(action);
    return answer;
  }

  @override
  Future<PetSnapshot> buyItem(String itemId) async {
    if (failing) throw const ProgressStoreException('нет сети');
    if (buyGate case final gate?) await gate.future;
    final code = rejectWith;
    if (code != null) throw ProgressStoreException('отказ', code: code);
    bought.add(itemId);
    return answer;
  }

  @override
  Future<PetSnapshot> feedDish(String dishId) async {
    if (failing) throw const ProgressStoreException('нет сети');
    final code = rejectWith;
    if (code != null) throw ProgressStoreException('отказ', code: code);
    dishes.add(dishId);
    return answer;
  }

  @override
  Future<PetSnapshot> completeRecipe(String recipeId) async {
    if (failing) throw const ProgressStoreException('нет сети');
    final code = rejectWith;
    if (code != null) throw ProgressStoreException('отказ', code: code);
    recipes.add(recipeId);
    return answer;
  }

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> setLocale(String locale) async {}

  @override
  Future<void> registerPushToken({
    required String token,
    required String platform,
    required String locale,
    required List<String> kinds,
    int? utcOffsetMinutes,
    bool quietHours = true,
  }) async {}

  @override
  Future<PetSnapshot> completeLevel(String categoryId, int level) async {
    if (failing) throw const ProgressStoreException('нет сети');
    levels.add((categoryId, level));
    return answer;
  }

  /// Имя и язык, с которыми просили переименовать (тест 06.12, U-61).
  final List<(String, String)> renamed = [];

  @override
  Future<PetSnapshot> renamePet(String name, {String locale = 'ru'}) async {
    renamed.add((name, locale));
    return answer;
  }

  @override
  Future<void> setPlaced(
    String itemId, {
    required bool placed,
    String? slot,
  }) async {
    if (failing) throw const ProgressStoreException('нет сети');
    if (layoutNeedsInventory && placed && !bought.contains(itemId)) {
      throw const ProgressStoreException('row-level security: нет в инвентаре');
    }
    this.placed.add((itemId, placed));
    if (placed && slot != null) slots[slot] = itemId;
  }

  /// Настройки сервера (`game_config`) и сколько раз их читали.
  Map<String, dynamic> configAnswer = const {};
  int configReads = 0;

  @override
  Future<Map<String, dynamic>> config() async {
    configReads++;
    return configAnswer;
  }

  int gifts = 0;

  @override
  Future<PetSnapshot> restoreGiftStreak() async => answer;

  @override
  Future<ReferralInfo> referral() async => const ReferralInfo(
    code: 'ABC234',
    invited: 0,
    coins: 100,
    link: '',
    canRedeem: true,
  );

  @override
  Future<PetSnapshot> redeemReferral(String code) async => answer;

  @override
  Future<PetSnapshot> claimDailyGift() async {
    if (failing) throw const ProgressStoreException('нет сети');
    gifts++;
    return answer;
  }
}

PetSnapshot _snapshotWith({required int coins}) => PetSnapshot(
  petId: 'pet',
  profile: PetProfile(
    name: 'Тишка',
    birthAt: DateTime.utc(2026, 9, 1),
    coins: coins,
  ),
  state: const BearState(stats: BearCareStats(food: 77)),
  inventory: const {},
  placed: const {},
  eduProgress: const {},
  serverTime: DateTime.utc(2026, 9, 16),
);

({BearController bear, GameState game, _FakeStore store, ProgressSync sync})
_setUp({bool failing = false}) {
  final bear = BearController();
  final game = GameState(
    bear: bear,
    profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
    // Без добавки на испытания: здесь проверяется, что баланс приходит с
    // сервера как есть.
    walletFloor: 0,
  );
  final store = _FakeStore(failing: failing);
  final sync = ProgressSync(store: store, bear: bear, game: game);
  return (bear: bear, game: game, store: store, sync: sync);
}

void main() {
  group('Отправка прогресса на сервер (КП 1.4)', () {
    test('действие ухода уходит, откуда бы его ни позвали', () async {
      final it = _setUp();
      it.bear.washBear();
      await Future<void>.delayed(Duration.zero);
      expect(it.store.care, [BearAction.wash]);
    });

    test('тап по мишке тоже доезжает', () async {
      final it = _setUp();
      it.bear.petBear();
      await Future<void>.delayed(Duration.zero);
      expect(it.store.care, [BearAction.pet]);
    });

    test('имя уходит на проверку с языком игры (тест 06.12, U-61)', () async {
      final it = _setUp();
      expect(await it.sync.rename('泰迪', locale: 'zh'), isNull);
      expect(await it.sync.rename('Teddy', locale: 'en'), isNull);
      // Без языка — прежнее «ru», как у сервера по умолчанию.
      expect(await it.sync.rename('Тедди'), isNull);
      expect(it.store.renamed, [
        ('泰迪', 'zh'),
        ('Teddy', 'en'),
        ('Тедди', 'ru'),
      ]);
    });

    test('порядок действий сохраняется', () async {
      final it = _setUp();
      it.bear.petBear();
      it.bear.washBear();
      it.bear.playWithBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(it.store.care, [BearAction.pet, BearAction.wash, BearAction.play]);
    });

    test('пройденные уровни с сервера применяются (проверка 17.11)', () async {
      final it = _setUp();
      it.store.answer = PetSnapshot(
        petId: 'pet',
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
        state: const BearState(),
        inventory: const {},
        placed: const {},
        eduProgress: const {'colors': 4, 'counting': 2},
        serverTime: DateTime.utc(2026, 9, 16),
        account: const AccountInfo(isAnonymous: true, playerAge: 31),
      );
      it.bear.petBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.game.eduProgress('colors'), 4);
      expect(it.game.eduProgress('counting'), 2);
      // Возраст игрока сервер помнит — второй раз не спрашиваем.
      expect(it.game.playerAge, 31);
    });

    test('за повтор пройденного уровня монет нет — как на сервере', () {
      final it = _setUp();
      it.game.setEduProgress(const {'colors': 3});
      final coins = it.game.profile.coins;

      expect(it.game.completeLevel('colors', 1), isFalse);
      expect(it.game.profile.coins, coins);

      expect(it.game.completeLevel('colors', 3), isTrue);
      expect(it.game.profile.coins, coins + 10);
      expect(it.game.eduProgress('colors'), 4);
    });

    test('обучение идёт своим путём, а не как уход', () async {
      final it = _setUp();
      it.game.completeLevel('colors', 2);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.store.levels, [('colors', 2)]);
      // Иначе монеты за уровень начислились бы дважды.
      expect(it.store.care, isNot(contains(BearAction.learn)));
    });

    test('ответ сервера главнее локального состояния', () async {
      final it = _setUp();
      it.store.answer = _snapshotWith(coins: 999);
      it.bear.washBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.game.coins, 999, reason: 'баланс берётся у сервера');
      expect(it.bear.stats.food, 77, reason: 'показатели тоже');
    });
  });

  group('Мишка взрослеет на сервере (КП 5.6, 5.7)', () {
    test('новая стадия с сервера идёт через переход взросления', () async {
      final it = _setUp();
      final rig = FakeRig();
      it.bear.attachRig(rig);
      // Сервер за время отсутствия дорастил новорождённого до «первых
      // шагов» — две ступени, два перехода.
      it.store.answer = PetSnapshot(
        petId: 'pet',
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
        state: const BearState(stage: BearStage.firstSteps),
        inventory: const {},
        placed: const {},
        eduProgress: const {},
        serverTime: DateTime.utc(2026, 9, 16),
        growth: GrowthOutlook(
          progress: 0.25,
          nextStageAt: DateTime.utc(2026, 9, 17, 12),
        ),
      );
      it.bear.washBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.bear.state.stage, BearStage.firstSteps);
      expect(
        rig.firedNames.where((n) => n == BearRigSpec.trgStageUp),
        hasLength(2),
      );
      expect(it.game.growth.nextStageAt, DateTime.utc(2026, 9, 17, 12));
      // Главный экран покажет праздник новой стадии.
      expect(it.game.stageUp, BearStage.firstSteps);
    });

    test('сон и скорости с сервера доходят до игры и шкал', () async {
      final it = _setUp();
      it.store.answer = PetSnapshot(
        petId: 'pet',
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
        state: const BearState(),
        inventory: const {},
        placed: const {},
        eduProgress: const {},
        serverTime: DateTime.utc(2026, 9, 16),
        asleep: true,
        rates: const {'food': 2.5, 'sleep': -12, 'floor': 20},
      );
      it.bear.putToSleep(amount: 10);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.store.care, [BearAction.sleep]);
      expect(it.game.asleep, isTrue);
      expect(it.bear.decay.sleepPerSecond, closeTo(-12 / 3600, 1e-12));
    });

    test('подарок дня уходит на сервер', () async {
      final it = _setUp();
      expect(await it.game.claimGift(), isTrue);
      expect(it.store.gifts, 1);
    });

    test('та же стадия — без перехода', () async {
      final it = _setUp();
      final rig = FakeRig();
      it.bear.attachRig(rig);
      it.bear.washBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(rig.firedNames, isNot(contains(BearRigSpec.trgStageUp)));
    });
  });

  group('Когда сети нет (КП 1.1)', () {
    test('действия не теряются, а ждут в очереди', () async {
      final it = _setUp(failing: true);
      it.bear.petBear();
      it.bear.washBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.store.care, isEmpty);
      expect(it.sync.pendingCount, 2);
      expect(it.sync.isOnline, isFalse);
    });

    test('накопленное уходит, когда связь вернулась', () async {
      final it = _setUp(failing: true);
      it.bear.washBear();
      it.bear.playWithBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      it.store.failing = false;
      await it.sync.retry();

      expect(it.store.care, [BearAction.wash, BearAction.play]);
      expect(it.sync.pendingCount, 0);
      expect(it.sync.isOnline, isTrue);
    });

    test('очередь не растёт бесконечно от одной неудачи', () async {
      final it = _setUp(failing: true);
      it.bear.washBear();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // Одна попытка — одно действие в очереди, без лавины повторов.
      expect(it.sync.pendingCount, 1);
    });
  });

  group('Покупка (КП 11.1)', () {
    test('успешная покупка подтверждается сервером', () async {
      final it = _setUp();
      it.game.earn(500);
      // Предмет намеренно не из стартового набора: то, что уже принадлежит
      // игроку, купить нельзя, и проверка прошла бы вхолостую.
      final ok = it.game.buy('table');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(ok, isTrue);
      expect(it.store.bought, ['table']);
      expect(it.game.isOwned('table'), isTrue);
    });

    test('отказ сервера откатывает покупку', () async {
      final it = _setUp(failing: true);
      it.game.earn(500);
      final before = it.game.coins;

      it.game.buy('table');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(
        it.game.isOwned('table'),
        isFalse,
        reason: 'предмет, которого сервер не дал, оставлять нельзя',
      );
      expect(it.game.coins, before, reason: 'монеты вернулись');
    });

    test('место купленной вещи ждёт покупку на сервере (U-05)', () async {
      final it = _setUp();
      it.store
        ..buyGate = Completer<void>()
        ..layoutNeedsInventory = true;
      it.game.earn(500);

      expect(it.game.buy('table'), isTrue);
      it.game.placeInSlot('nursery.floor_right', 'table');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        it.store.slots,
        isEmpty,
        reason: 'покупка ещё не легла — место не отправляется раньше неё',
      );

      it.store.buyGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(it.store.bought, ['table']);
      expect(it.store.slots, {'nursery.floor_right': 'table'});
      expect(it.store.placed, [('table', true)]);
    });

    test('порядок «поставить — убрать» не меняется из-за покупки', () async {
      final it = _setUp();
      it.store.buyGate = Completer<void>();
      it.game.earn(500);

      it.game.buy('table');
      it.game.placeInSlot('nursery.floor_right', 'table');
      it.game.clearSlot('nursery.floor_right');
      it.store.buyGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(it.store.placed, [('table', true), ('table', false)]);
    });

    test('сервер отказал в покупке — место не записывается', () async {
      final it = _setUp();
      it.store
        ..buyGate = Completer<void>()
        ..rejectWith = 'TT402';
      it.game.earn(500);

      it.game.buy('table');
      it.game.placeInSlot('nursery.floor_right', 'table');
      it.store.buyGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(it.store.placed, isEmpty);
      expect(it.game.isOwned('table'), isFalse);
    });
  });

  group('Еда из кошелька кабинета (КП 8.2, 8.4)', () {
    test('блюдо уходит на сервер, а не как «покормил»', () async {
      final it = _setUp();
      it.game.earn(100);
      expect(it.game.feedWithDish(FoodCatalog.dishes.first), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.store.dishes, [FoodCatalog.dishes.first.id]);
      // Иначе сытость прибавилась бы дважды, а за «покормил» пришли бы
      // монеты вдобавок к списанию.
      expect(it.store.care, isEmpty);
      expect(it.game.coins, 100, reason: 'баланс — с сервера');
    });

    test('рецепт уходит на сервер, награду считает он', () async {
      final it = _setUp();
      it.game.completeRecipe(FoodCatalog.recipes.first);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.store.recipes, [FoodCatalog.recipes.first.id]);
      expect(it.store.care, isEmpty);
    });

    test('отказ сервера возвращает монеты и не держит очередь', () async {
      final it = _setUp();
      it.game.earn(50);
      it.store.rejectWith = ProgressStoreException.notEnoughCoins;

      it.game.feedWithDish(FoodCatalog.dishes.first);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.game.coins, 50, reason: 'монеты вернулись');
      expect(it.sync.pendingCount, 0);
      expect(it.sync.isOnline, isTrue, reason: 'отказ — не обрыв связи');

      it.bear.washBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(it.store.care, [BearAction.wash], reason: 'очередь идёт дальше');
    });

    test('без сети блюдо ждёт в очереди, монеты не возвращаются', () async {
      final it = _setUp(failing: true);
      it.game.earn(50);
      final price = FoodCatalog.dishes.first.price;

      it.game.feedWithDish(FoodCatalog.dishes.first);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(it.sync.pendingCount, 1);
      expect(it.game.coins, 50 - price);

      it.store.failing = false;
      await it.sync.retry();
      expect(it.store.dishes, [FoodCatalog.dishes.first.id]);
    });
  });

  group('«Я сыт!»: сервер не кормит сытого (TT409)', () {
    tearDown(FoodRules.reset);

    test('блюдо: монеты и «Еда» — как до нажатия, порог перечитан', () async {
      final it = _setUp();
      it.game.earn(50);
      it.bear.takeBackFood(it.bear.stats.food - 90);
      expect(it.bear.stats.food, 90);
      it.store.rejectWith = ProgressStoreException.bearFull;
      it.store.configAnswer = {
        'food_rules': {'refuse_at': 95},
      };
      final dish = FoodCatalog.dishes.first;

      // Телефон порога ещё не знает (настройки прочитаны при 0) — ест.
      expect(it.game.offerDish(dish), FoodOffer.fed);
      expect(it.game.coins, 50 - dish.price);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.game.coins, 50, reason: 'списания нет');
      expect(it.bear.stats.food, closeTo(90, 1e-9), reason: 'не съедено');
      expect(it.game.fullRefused, (id: dish.id, recipe: false));
      expect(it.store.configReads, 1, reason: 'порог перечитан');
      expect(FoodRules.refuseAt, 95);
      expect(it.sync.pendingCount, 0);

      // Дальше отказ — сразу на телефоне, без сервера.
      it.bear.feedBear(amount: 96 - it.bear.stats.food);
      expect(it.game.offerDish(dish), FoodOffer.full);
      expect(it.game.coins, 50);
    });

    test('рецепт: награда снята, приготовленное не съедено', () async {
      final it = _setUp();
      it.game.earn(30);
      it.bear.takeBackFood(it.bear.stats.food - 80);
      it.store.rejectWith = ProgressStoreException.bearFull;
      final recipe = FoodCatalog.recipes.first;

      it.game.completeRecipe(recipe);
      expect(it.game.coins, 30 + recipe.reward, reason: 'на экране сразу');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.game.coins, 30, reason: 'награды не было');
      expect(it.bear.stats.food, closeTo(80, 1e-9));
      expect(it.game.fullRefused, (id: recipe.id, recipe: true));
      expect(it.store.recipes, isEmpty);
    });

    test('рецепт: другой отказ — награда тоже снята, но не «сыт»', () async {
      final it = _setUp();
      it.game.earn(30);
      it.store.rejectWith = ProgressStoreException.notFound;
      final recipe = FoodCatalog.recipes.first;

      it.game.completeRecipe(recipe);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.game.coins, 30);
      expect(it.game.fullRefused, isNull);
      expect(it.store.configReads, 0);
    });

    test('принят — награда остаётся, баланс с сервера', () async {
      final it = _setUp();
      final recipe = FoodCatalog.recipes.first;

      it.game.completeRecipe(recipe);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(it.store.recipes, [recipe.id]);
      expect(it.game.coins, 100, reason: 'баланс — с сервера');
      expect(it.game.fullRefused, isNull);
    });
  });

  test('гость без сети: покупка остаётся, на сервер не идёт', () async {
    final bear = BearController();
    // Порога кошелька с 05.12 нет (`kTestWallet` = 0): монеты на обе вещи
    // — в профиле, как пришли бы с сервера.
    final game = GameState(
      bear: bear,
      profile: PetProfile(
        name: 'Тишка',
        birthAt: DateTime.utc(2026, 9, 1),
        coins:
            ItemCatalog.byId('table').price + ItemCatalog.byId('dresser').price,
      ),
    );
    final store = _FakeStore(failing: true);
    ProgressSync(store: store, bear: bear, game: game, localOnly: true);

    expect(game.buy('table'), isTrue);
    expect(game.buy('dresser'), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(game.isOwned('table'), isTrue);
    expect(game.isOwned('dresser'), isTrue);
    expect(store.bought, isEmpty);
  });

  test('после dispose мост больше не слушает', () async {
    final it = _setUp();
    it.sync.dispose();
    it.bear.washBear();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(it.store.care, isEmpty);
  });

  test('снимок отдаётся наружу для кеша', () async {
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
    );
    final saved = <PetSnapshot>[];
    ProgressSync(
      store: _FakeStore(),
      bear: bear,
      game: game,
      onSnapshot: saved.add,
    );

    bear.washBear();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(saved, hasLength(1));
  });

  group('п. 19 (заказчик 14.12): при повторном входе комната не голая', () {
    const room = {'wall_rose', 'floor_wood', 'rug', 'plant'};
    const slots = {'nursery.rug': 'rug', 'nursery.floor_right': 'plant'};

    test('ответ действия без мест — в кеш с расстановкой игровой', () async {
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
        owned: room,
        placed: room,
        slots: slots,
      );
      expect(game.slots, slots);
      final saved = <PetSnapshot>[];
      ProgressSync(
        store: _FakeStore(),
        bear: bear,
        game: game,
        onSnapshot: saved.add,
      );

      bear.washBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      // ответ сервера на «искупать» мест не несёт — до 14.12 в кеш ложилось
      // пусто, и следующий запуск из кеша открывал голую комнату
      expect(saved.single.slots, slots);
    });

    test(
      'запуск из кеша без мест — ответ сервера ставит вещи на места',
      () async {
        final bear = BearController();
        final game = GameState(
          bear: bear,
          profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
          walletFloor: 0,
          owned: room,
          placed: room,
          slots: const {},
        );
        expect(game.slots, isEmpty, reason: 'кеш без мест — комната голая');
        final sync = ProgressSync(store: MemoryStore(), bear: bear, game: game);
        final server = _FakeStore()
          ..answer = PetSnapshot(
            petId: 'pet',
            profile: PetProfile(
              name: 'Тишка',
              birthAt: DateTime.utc(2026, 9, 1),
            ),
            state: const BearState(),
            inventory: room,
            placed: room,
            slots: slots,
            eduProgress: const {},
            serverTime: DateTime.utc(2026, 12, 14),
          );

        expect(await sync.reconnect(server), isTrue);
        expect(game.slots, slots, reason: 'вещи — на своих местах');
        expect(server.placed, isEmpty, reason: 'серверу ничего не шлётся');
      },
    );

    test('ответ без комнаты расстановку не трогает', () {
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
        owned: room,
        placed: room,
        slots: slots,
      );
      game.setRoom(owned: const {}, placed: const {}, slots: const {});
      expect(game.slots, slots);
    });
  });

  test(
    'п. 20 (14.12): смена обоев — серверу уходит и «прежние убраны»',
    () async {
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
        owned: const {'wall_rose', 'wall_sprigs', 'wall_mint', 'floor_wood'},
        // как на сервере у учёток до исправления: обоев выставлено двое
        placed: const {'wall_rose', 'wall_sprigs', 'floor_wood'},
      );
      final store = _FakeStore();
      ProgressSync(store: store, bear: bear, game: game);

      game.togglePlaced('wall_mint');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(store.placed, [
        ('wall_rose', false),
        ('wall_sprigs', false),
        ('wall_mint', true),
      ], reason: 'до 14.12 уходило только («wall_mint», true)');
      expect(game.placed.where((id) => id.startsWith('wall_')), ['wall_mint']);
      expect(game.isPlaced('floor_wood'), isTrue, reason: 'пол не трогали');
    },
  );

  test('запуск без сети: связь вернулась — уход уходит на сервер', () async {
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
      walletFloor: 0,
    );
    final memory = MemoryStore();
    final sync = ProgressSync(store: memory, bear: bear, game: game);
    bear.petBear();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(memory.pending, [BearAction.pet]);

    final server = _FakeStore(failing: false);
    expect(await sync.reconnect(server), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(sync.store, same(server));
    expect(server.care, [
      BearAction.pet,
    ], reason: 'сыгранное без сети не теряется');
    expect(memory.pending, isEmpty);
    expect(game.profile.coins, 100, reason: 'монеты — с сервера');
  });

  test('запуск без сети: бутылочка уходит на сервер при подключении', () async {
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 12, 1)),
      walletFloor: 0,
    );
    final memory = MemoryStore();
    final sync = ProgressSync(store: memory, bear: bear, game: game);
    game.feedWithBottle();
    // блюдо без сети — своим путём, в уход «покормить» не попадает
    bear.feedBear();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(memory.pending, [BearAction.feed]);

    final server = _FakeStore(failing: false);
    expect(await sync.reconnect(server), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(server.care, [BearAction.feed], reason: 'бутылочка не теряется');
    expect(memory.pending, isEmpty);
  });

  test('запуск без сети: сервер всё ещё молчит — остаёмся в памяти', () async {
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
    );
    final memory = MemoryStore();
    final sync = ProgressSync(store: memory, bear: bear, game: game);

    expect(await sync.reconnect(_FakeStore(failing: true)), isFalse);
    expect(sync.store, same(memory));
  });

  test('хранилище в памяти подходит мосту как есть', () async {
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 9, 1)),
    );
    final sync = ProgressSync(store: MemoryStore(), bear: bear, game: game);

    bear.feedBear();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(sync.pendingCount, 0, reason: 'память принимает всё');
  });

  test('без сервера снимок из памяти не откатывает мишку', () async {
    // Песочница и гость без сети: «ответ» хранилища в памяти — стартовый
    // снимок. Раньше он затирал шкалы и возраст после каждого действия, а
    // «Уложить спать» тут же отменялось.
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 6, 1)),
    );
    ProgressSync(store: MemoryStore(), bear: bear, game: game);

    game.setAsleep(true);
    bear.putToSleep(amount: 10);
    final sleep = bear.stats.sleep;
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(game.asleep, isTrue);
    expect(game.profile.birthAt, DateTime.utc(2026, 6, 1));
    expect(bear.stats.sleep, sleep);
  });
}
