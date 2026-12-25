import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/eaten_dishes.dart';
import 'package:teddy_tales/game/food.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/test_stubs.dart';
import 'package:teddy_tales/game/pet_profile.dart';

/// Кошелёк как к выпуску (заказчик 05.12: «монеты — подготовить как к
/// выпуску»): порога на телефоне больше нет, монеты только с сервера
/// (КП 11.1, 6.4). До 05.12 счёт поднимался до 5000 при заходе и после
/// каждого ответа сервера (просьба заказчика 20.09).
GameState make({required int coins, int? floor}) => GameState(
  bear: BearController(),
  profile: PetProfile(
    name: PetProfile.defaultName,
    birthAt: DateTime.now(),
    skin: BearSkin.boy,
    coins: coins,
  ),
  walletFloor: floor ?? kTestWallet,
);

void main() {
  group('Кошелёк как к выпуску', () {
    test('порога нет: заглушка выключена', () {
      expect(kTestWallet, 0);
    });

    test('при заходе — баланс как есть, без добавки', () {
      expect(make(coins: 0).coins, 0);
      expect(make(coins: 250).coins, 250);
      expect(make(coins: 1250).coins, 1250);
      // и конструктор без параметра — тот же выпуск
      final game = GameState(
        bear: BearController(),
        profile: PetProfile(
          name: PetProfile.defaultName,
          birthAt: DateTime.now(),
        ),
      );
      expect(game.coins, 0);
    });

    test('ответ сервера ставит его баланс — и ноль тоже', () {
      final game = make(coins: 5000);
      game.setProfile(game.profile.copyWith(coins: 0));
      expect(game.coins, 0);
      game.setProfile(game.profile.copyWith(coins: 37));
      expect(game.coins, 37);
    });

    test('монет не хватило — блюдо не куплено, счёт не трогается', () {
      final game = make(coins: 0);
      expect(game.feedWithDish(FoodCatalog.dishes.first), isFalse);
      expect(game.coins, 0);
      // хватает ровно на одно блюдо — второе не купить
      final dish = FoodCatalog.dishes.first;
      final one = make(coins: dish.price);
      expect(one.feedWithDish(dish), isTrue);
      expect(one.coins, 0);
      expect(one.feedWithDish(dish), isFalse);
    });

    test('вернуть порог на время проверки — по-прежнему «поднять до»', () {
      // Механизм остаётся (параметр), выключен нулём в `kTestWallet`.
      expect(make(coins: 0, floor: 5000).coins, 5000);
      expect(make(coins: 5700, floor: 5000).coins, 5700);
      final game = make(coins: 0, floor: 5000);
      game.setProfile(game.profile.copyWith(coins: 0));
      expect(game.coins, 5000);
    });

    test('механизм закрепления «Еды» остаётся — для проверок', () {
      // Заказчик 23.09: «зафиксируй, к примеру, на 87 %, но есть он может
      // сколько угодно». Ни кормление, ни сервер закреплённую не двигают.
      // С 12.12 приложение его не включает ([kTestFood] = null).
      final bear = BearController(pinnedFood: 87);
      expect(bear.state.stats.food, 87);
      bear.feedBear(amount: 40);
      expect(bear.state.stats.food, 87);
      bear.restoreState(
        bear.state.copyWith(stats: bear.state.stats.copyWith(food: 0)),
      );
      expect(bear.state.stats.food, 87);
    });
  });

  // План показа Ирине 12.12, п. 7: настройки как в игре, не «для проверки».
  group('«Еда» как в игре (12.12)', () {
    test('заглушки сняты: «Еда» живая, блюда — с голодом', () {
      expect(kTestFood, isNull);
      expect(kTestDishReturn, isNull);
      expect(EatenDishes().returnAfter, isNull);
    });

    test('«Еда» убывает со временем, кормление и сервер её двигают', () {
      final bear = BearController(
        pinnedFood: kTestFood,
        initialState: const BearState(
          stage: BearStage.growing,
          stats: BearCareStats(food: 60),
        ),
      );
      addTearDown(bear.dispose);
      bear.tick(const Duration(hours: 2));
      final after = bear.state.stats.food;
      expect(after, lessThan(60));
      bear.feedBear(amount: 35);
      expect(bear.state.stats.food, closeTo(after + 35, 0.001));
      bear.restoreState(
        bear.state.copyWith(stats: bear.state.stats.copyWith(food: 12)),
      );
      expect(bear.state.stats.food, 12);
    });

    test('голодный мишка просит есть и грустит покоем голода', () {
      final bear = BearController(
        pinnedFood: kTestFood,
        initialState: const BearState(
          stage: BearStage.growing,
          stats: BearCareStats(food: 10),
        ),
      );
      addTearDown(bear.dispose);
      expect(bear.initiative?.action, BearAction.feed);
      expect(bear.initiative?.reason, BearInitiativeReason.need);
    });

    test('проголодался — съеденные блюда возвращаются на стол', () {
      final eaten = EatenDishes(returnAfter: kTestDishReturn)
        ..eat('pasta')
        ..eat('soup');
      eaten.refresh(food: 80);
      expect(eaten.eaten, {'pasta', 'soup'});
      eaten.refresh(food: EatenDishes.hungryAt);
      expect(eaten.eaten, isEmpty);
    });
  });
}
