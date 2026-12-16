import 'package:flutter_test/flutter_test.dart';
import 'package:teddytales_admin/models.dart';

import 'sample_data.dart';

void main() {
  test('список игроков: плитки и строки', () {
    final p = PlayersPage(playersJson());
    expect(p.all, 740);
    expect(p.new24, 3);
    expect(p.items, hasLength(4));
    final girl = p.items.first;
    expect(girl.petName, '糖糖');
    expect(girl.skin, 'girl');
    expect(girl.online, isTrue);
    expect(girl.isNew(now), isTrue);
    expect(girl.countryCode, 'CN');
    final guest = p.items.last;
    expect(guest.provider, 'guest');
    expect(guest.onlineAt, isNull);
    expect(guest.seenAt, isNotNull);
    expect(guest.bought, 5);
  });

  test('карточка игрока: мишка, покупки без бесплатных, показатели', () {
    final c = PlayerCard(playerJson());
    expect(c.petName, 'Тедди');
    expect(c.stage, 'firstSteps');
    expect(c.bought.map((i) => i['item_id']), ['bunny', 'wall_clouds']);
    expect(c.boughtCount, 2);
    expect(c.stat('hygiene'), closeTo(64.2, 0.01));
    expect(c.tasksDone, 3);
    expect(c.tasksTotal, 4);
    expect(c.appSeconds, 22800);
    expect(c.push, isNotEmpty);
  });

  test('карточка без мишки и данных не падает', () {
    final c = PlayerCard({'player': {'id': 'x'}, 'pet': null, 'stats': null});
    expect(c.petName, isNull);
    expect(c.stat('food'), isNull);
    expect(c.bought, isEmpty);
    expect(c.tasksTotal, 0);
  });

  test('сводка: дни, страны, доли', () {
    final o = Overview(overviewJson());
    expect(o.series, hasLength(30));
    expect(o.series.first.day, DateTime(2026, 11, 17));
    expect(o.d1, 46);
    expect(o.countries.first.code, 'CN');
    expect(o.providers['guest'], 721);
    expect(o.topItems.first.key, 'armchair_sage');
  });

  test('сводка без удержания (никто ещё не прожил день)', () {
    final o = Overview({...overviewJson(), 'd1': null});
    expect(o.d1, isNull);
  });

  test('ошибки: группы, статусы, новые', () {
    final e = ErrorsPage(errorsJson());
    expect(e.groups, hasLength(3));
    expect(e.newCount, 1);
    expect(e.cleanPct, 96);
    expect(e.groups.first.where, contains('bear_girl_v2.riv'));
    expect(e.groups.first.where, contains('iOS 17.5'));
    expect(e.groups.last.fixedIn, '1.0.1');
  });

  test('каталог вещей: разделы, названия, без одежды', () {
    final c = sampleCatalog();
    expect(c.sections.map((s) => s.key), containsAll(['walls', 'floors', 'rugs', 'toys']));
    expect(c.titleOf('bunny'), 'Зайчик');
    expect(c.titleOf('unknown_id'), 'unknown_id');
    expect(c.inSection('walls'), hasLength(10));
    expect(c.items.where((i) => i.listed && i.wearable), isEmpty);
    expect(c.inSection('furniture').any((i) => i.id == 'bed'), isFalse, reason: 'кроватка снята (U-21)');
  });
}
