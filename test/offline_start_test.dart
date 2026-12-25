import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/backend/local_cache.dart';
import 'package:teddy_tales/backend/memory_store.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/bear/bear.dart';

/// Запуск без сети на сохранённых данных (КП 1.1; план показа 12.12,
/// п. 10в — в Китае сервер в Сингапуре может не ответить). Последний ответ
/// сервера лежит на телефоне (`LocalCache`); без связи запуск
/// (`Bootstrap._offline`) берёт его в хранилище в памяти — открывается свой
/// подросший мишка, а не чужой новорождённый.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  PetSnapshot grown() => PetSnapshot.fromJson({
    'server_time': '2026-12-12T08:00:00Z',
    'pet': {
      'id': 'pet-1',
      'name': 'Тедди',
      'birth_at': '2026-12-01T09:00:00Z',
      'skin': 'girl',
      'stage': 'growing',
      'trait': 'curious',
      'named_at': '2026-12-01T09:05:00Z',
    },
    'account': {'coins': 345, 'is_anonymous': false, 'locale': 'zh'},
    'stats': {'food': 42, 'hygiene': 61, 'sleep': 73, 'play': 55, 'love': 90},
    'inventory': ['rug_a', 'lamp'],
    'placed': ['rug_a'],
    'slots': {'rug': 'rug_a'},
    'edu': {'colors': 3},
  });

  test('последний ответ сервера переживает перезапуск телефона', () async {
    final cache = LocalCache(await SharedPreferences.getInstance());
    await cache.save(grown());

    // «Перезапуск»: новое хранилище поверх тех же данных телефона.
    final again = (await LocalCache.open())!;
    final saved = again.load()!;
    expect(saved.petId, 'pet-1');
    expect(saved.profile.name, 'Тедди');
    expect(saved.profile.skin, BearSkin.girl);
    expect(saved.profile.coins, 345);
    expect(saved.state.stage, BearStage.growing);
    expect(saved.state.trait, BearTrait.curious);
    expect(saved.state.stats.food, 42);
    expect(saved.inventory, {'rug_a', 'lamp'});
    expect(saved.slots, {'rug': 'rug_a'});
    expect(saved.eduProgress, {'colors': 3});
    expect(saved.account.locale, 'zh');
  });

  test('без сети игра идёт на сохранённом мишке, уход ждёт связи', () async {
    final cache = LocalCache(await SharedPreferences.getInstance());
    await cache.save(grown());

    // Так запуск без сети собирает хранилище (Bootstrap._offline).
    final store = MemoryStore(initial: cache.load());
    await store.signIn();
    final snapshot = await store.load();
    expect(snapshot.profile.name, 'Тедди');
    expect(snapshot.state.stage, BearStage.growing);

    await store.recordCare(BearAction.wash);
    expect(store.pending, [BearAction.wash]);
    // Монеты без сервера не начисляются — придут, когда он ответит.
    expect((await store.load()).profile.coins, 345);
  });

  test('кеша нет — новичок без сети играет с заготовкой', () async {
    final cache = LocalCache(await SharedPreferences.getInstance());
    expect(cache.load(), isNull);
    final store = MemoryStore(initial: cache.load());
    expect((await store.load()).state.stage, BearStage.newborn);
  });

  test('битый кеш не роняет запуск — выбрасывается', () async {
    SharedPreferences.setMockInitialValues({
      'teddytales.snapshot.v1': '{не json',
    });
    final cache = LocalCache(await SharedPreferences.getInstance());
    expect(cache.load(), isNull);
  });
}
