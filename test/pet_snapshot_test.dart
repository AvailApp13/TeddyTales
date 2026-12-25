import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_zodiac.dart';
import 'package:teddy_tales/game/pet_profile.dart';

/// Ответ сервера — ровно в том виде, в каком его отдаёт `pet_snapshot()`.
/// Списан с живого вызова, а не придуман: придуманный образец проверяет
/// только то, что разбор согласуется сам с собой.
Map<String, dynamic> _serverJson() => {
  'server_time': '2026-09-16T16:30:00.123456+00:00',
  'pet': {
    'id': 'b1e0c8aa-2f3e-4d51-9a77-1c2f4e8a0d31',
    'name': 'Тишка',
    'name_status': 'approved',
    'birth_at': '2026-09-10T08:15:00+00:00',
    'skin': 'girl',
    'zodiac': 'leo',
    'stage': 'growing',
    'stage_changed_at': '2026-09-14T08:15:00+00:00',
    'trait': 'curious',
    'coins': 1250,
    'birth_height_cm': 15.3,
    'birth_weight_g': 184,
    'created_at': '2026-09-10T08:15:00+00:00',
  },
  'stats': {
    'food': 62.5,
    'hygiene': 80,
    'sleep': 70.25,
    'play': 90,
    'love': 100,
  },
  'outfit': {
    'outfit_id': 0,
    'top_id': 3,
    'bottom_id': 2,
    'headwear_id': 1,
    'shoes_id': 0,
    'accessory_id': 0,
  },
  'inventory': ['bed', 'rug', 'lamp'],
  'placed': ['wall_rose', 'floor_wood'],
  'edu': {'colors': 3, 'count': 1},
  'zodiac_inclinations': {'curious': 0.2, 'active': 0, 'unknown': 5},
  'asleep': true,
  'rates': {
    'food': 2.125,
    'hygiene': 1.275,
    'sleep': -12,
    'play': 1.4875,
    'love': 0.85,
    'floor': 20,
  },
  'welcome_back': true,
};

void main() {
  group('Разбор состояния с сервера (КП 1.4)', () {
    test('полный ответ разбирается во все поля', () {
      final snapshot = PetSnapshot.fromJson(_serverJson());

      expect(snapshot.petId, 'b1e0c8aa-2f3e-4d51-9a77-1c2f4e8a0d31');
      expect(snapshot.profile.name, 'Тишка');
      expect(snapshot.profile.coins, 1250);
      expect(snapshot.profile.skin, BearSkin.girl);
      expect(snapshot.profile.zodiac, BearZodiac.leo);
      expect(snapshot.profile.birthHeightCm, 15.3);
      expect(snapshot.profile.birthWeightG, 184);

      expect(snapshot.state.stage, BearStage.growing);
      expect(snapshot.state.trait, BearTrait.curious);
      expect(snapshot.state.stats.food, 62.5);
      expect(snapshot.state.stats.love, 100);

      expect(snapshot.state.outfit.topId, 3);
      expect(snapshot.state.outfit.bottomId, 2);
      expect(snapshot.state.outfit.headwearId, 1);

      expect(snapshot.inventory, {'bed', 'rug', 'lamp'});
      expect(snapshot.placed, {'wall_rose', 'floor_wood'});
      expect(snapshot.eduProgress, {'colors': 3, 'count': 1});
    });

    test('склонности знака (КП 7.2) доходят до счётчика характера', () {
      final snapshot = PetSnapshot.fromJson(_serverJson());
      // Неизвестная черта отброшена, нули остаются нулями.
      expect(snapshot.inclinations, {
        BearTrait.curious: 0.2,
        BearTrait.active: 0.0,
      });
      final influence = snapshot.zodiacInfluence;
      expect(influence.bonus(BearZodiac.leo, BearTrait.curious), 0.2);
      expect(influence.bonus(BearZodiac.leo, BearTrait.calm), 0);
      // Таблица из одних нулей — знак не влияет вовсе.
      final json = _serverJson()..['zodiac_inclinations'] = {'active': 0};
      expect(PetSnapshot.fromJson(json).zodiacInfluence.isEmpty, isTrue);
    });

    test('сон, скорости и встреча после отъезда (миграция 0016)', () {
      final snapshot = PetSnapshot.fromJson(_serverJson());
      expect(snapshot.asleep, isTrue);
      expect(snapshot.welcomeBack, isTrue);
      expect(snapshot.decay!.sleepPerSecond, closeTo(-12 / 3600, 1e-12));
      expect(snapshot.decay!.floor, 20);
      // Старый сервер без скоростей — местные по умолчанию.
      expect(PetSnapshot.fromJson(const {}).decay, isNull);
      expect(PetSnapshot.fromJson(const {}).asleep, isFalse);
    });

    test('время сервера приводится к UTC', () {
      final snapshot = PetSnapshot.fromJson(_serverJson());
      expect(snapshot.serverTime.isUtc, isTrue);
      expect(snapshot.serverTime.hour, 16);
    });

    test('пустой ответ не роняет разбор', () {
      // Так выглядит ответ, если схема откатилась или функция вернула
      // пустой объект. Приложение обязано показать хоть что-то.
      final snapshot = PetSnapshot.fromJson(const {});

      expect(snapshot.petId, '');
      expect(snapshot.profile.name, PetProfile.defaultName);
      expect(snapshot.profile.coins, 0);
      // Рост и вес без сервера неизвестны — карточка покажет заглушку.
      expect(snapshot.profile.birthHeightCm, isNull);
      expect(snapshot.profile.birthWeightG, isNull);
      expect(snapshot.state.stage, BearStage.newborn);
      expect(snapshot.state.stats.food, 100);
      expect(snapshot.inventory, isEmpty);
      expect(snapshot.eduProgress, isEmpty);
    });

    test('неизвестные значения перечислений заменяются на безопасные', () {
      // Такое приходит, когда в базу добавили вариант, а приложение ещё
      // старое. Показать новорождённого лучше, чем не показать ничего.
      final json = _serverJson();
      json['pet'] = {
        ...json['pet'] as Map<String, dynamic>,
        'stage': 'teenager',
        'trait': 'grumpy',
        'skin': 'robot',
        'zodiac': 'ophiuchus',
      };

      final snapshot = PetSnapshot.fromJson(json);
      expect(snapshot.state.stage, BearStage.newborn);
      expect(snapshot.state.trait, BearTrait.active);
      expect(snapshot.state.skin, BearSkin.boy);
      expect(snapshot.profile.zodiac, isNull);
    });

    test('числа, присланные строками, читаются', () {
      // PostgREST отдаёт `numeric` строкой, и это регулярно ломает клиентов.
      final json = _serverJson();
      json['stats'] = {'food': '45.5', 'hygiene': '80', 'sleep': 70};
      json['pet'] = {...json['pet'] as Map<String, dynamic>, 'coins': '640'};

      final snapshot = PetSnapshot.fromJson(json);
      expect(snapshot.state.stats.food, 45.5);
      expect(snapshot.state.stats.hygiene, 80);
      expect(snapshot.profile.coins, 640);
    });

    test('пустое имя заменяется на имя по умолчанию', () {
      final json = _serverJson();
      json['pet'] = {...json['pet'] as Map<String, dynamic>, 'name': '   '};
      expect(PetSnapshot.fromJson(json).profile.name, PetProfile.defaultName);
    });

    test('комплект одежды отменяет раздельные вещи', () {
      // То же правило, что в BearOutfit: сервер такого сочетания не
      // пришлёт, но проверка ограничения стоит и здесь.
      final json = _serverJson();
      json['outfit'] = {'outfit_id': 4, 'top_id': 3, 'bottom_id': 2};

      final outfit = PetSnapshot.fromJson(json).state.outfit;
      expect(outfit.outfitId, 4);
      expect(outfit.topId, 0);
      expect(outfit.bottomId, 0);
    });
  });

  group('Личный кабинет (миграция 0010)', () {
    Map<String, dynamic> accountJson() => {
      ..._serverJson(),
      'pet': {
        ...(_serverJson()['pet'] as Map<String, dynamic>)..remove('coins'),
        'named_at': '2026-09-24T09:00:00+00:00',
      },
      'account': {
        'coins': 5000,
        'locale': 'ru',
        'player_age': 6,
        'quiet_hours': true,
        'created_at': '2026-09-24T08:00:00+00:00',
        'is_anonymous': false,
        'email': null,
        'providers': ['anonymous', 'apple'],
        'registered_at': '2026-09-24T08:00:00+00:00',
        'email_confirmed': true,
      },
    };

    test('кошелёк берётся с кабинета, а не с мишки', () {
      final snapshot = PetSnapshot.fromJson(accountJson());
      expect(snapshot.profile.coins, 5000);
    });

    test('способ входа и возраст читаются', () {
      final account = PetSnapshot.fromJson(accountJson()).account;
      expect(account.isAnonymous, isFalse);
      expect(account.hasApple, isTrue);
      expect(account.playerAge, 6);
      expect(account.email, isNull);
      expect(account.registeredAt, DateTime.utc(2026, 9, 24, 8));
      expect(account.emailConfirmed, isTrue);
    });

    test('без кабинета в ответе — анонимный, кошелёк с мишки', () {
      final snapshot = PetSnapshot.fromJson(_serverJson());
      expect(snapshot.account.isAnonymous, isTrue);
      expect(snapshot.profile.coins, 1250);
    });

    test('имя не давали — приложение спросит', () {
      final json = accountJson();
      json['pet'] = {
        ...json['pet'] as Map<String, dynamic>,
        'name': PetProfile.defaultName,
        'named_at': null,
      };
      expect(PetSnapshot.fromJson(json).named, isFalse);
    });

    test('имя, данное до отметки named_at, считается', () {
      final json = _serverJson();
      expect(PetSnapshot.fromJson(json).named, isTrue);
    });

    test('модератор отклонил имя — приложение попросит другое (КП 15.6)', () {
      final json = _serverJson();
      expect(PetSnapshot.fromJson(json).nameRejected, isFalse);
      json['pet'] = {
        ...json['pet'] as Map<String, dynamic>,
        'name': PetProfile.defaultName,
        'name_status': 'rejected',
        'named_at': '2026-09-24T09:00:00+00:00',
      };
      final snapshot = PetSnapshot.fromJson(json);
      expect(snapshot.named, isTrue, reason: 'видео рождения не повторяем');
      expect(snapshot.nameRejected, isTrue);
    });
  });

  group('«Гостил у бабушки» (отметка сервера welcome_back)', () {
    test('переживает copyWith — дочитку мест вещей и досчёт кеша', () {
      final json = _serverJson()..['welcome_back'] = true;
      final snap = PetSnapshot.fromJson(json);
      expect(snap.welcomeBack, isTrue);
      final placed = snap.copyWith(placed: {'rug_a'}, slots: {'rug': 'rug_a'});
      expect(placed.welcomeBack, isTrue,
          reason: 'до 12.12 отметка терялась — окно не показывалось никогда');
      expect(snap.copyWith().welcomeBack, isTrue);
    });

    test('без отметки — окна нет', () {
      final snap =
          PetSnapshot.fromJson(_serverJson()..['welcome_back'] = false);
      expect(snap.welcomeBack, isFalse);
      expect(snap.copyWith(placed: {'rug_a'}).welcomeBack, isFalse);
    });
  });
}
