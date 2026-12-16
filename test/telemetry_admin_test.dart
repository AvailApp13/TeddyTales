import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/telemetry.dart';
import 'package:teddy_tales/game/shop_items.dart';

/// Невидимая отправка для админки и скрытие вещей (заказчик 16.12, 0046).
void main() {
  group('Telemetry', () {
    setUp(Telemetry.instance.resetForTest);

    test('вид ошибки по тексту', () {
      expect(Telemetry.classify('SocketException: Failed host lookup', null), 'net');
      expect(Telemetry.classify('PostgrestException(message: x)', null), 'server');
      expect(Telemetry.classify('RiveNative.init timeout', null), 'rive');
      expect(Telemetry.classify('Null check operator used', null), 'app');
    });

    test('одна и та же ошибка — не чаще раза в минуту', () {
      final t0 = DateTime(2026, 12, 16, 20);
      Telemetry.instance.record('app', 'boom', at: t0);
      Telemetry.instance.record('app', 'boom', at: t0.add(const Duration(seconds: 30)));
      Telemetry.instance.record('app', 'boom', at: t0.add(const Duration(minutes: 2)));
      Telemetry.instance.record('app', 'other', at: t0);
      expect(Telemetry.instance.queued.length, 3);
      expect(Telemetry.instance.queued.first['kind'], 'app');
      expect(Telemetry.instance.queued.first['at'], isA<String>());
    });

    test('стек — первые строки', () {
      final stack = StackTrace.fromString(List.generate(30, (i) => '#$i frame$i').join('\n'));
      final text = Telemetry.trimStack(stack)!;
      expect(text.split('\n').length, 12);
      expect(text.startsWith('#0 frame0'), isTrue);
    });

    test('очередь не больше 50', () {
      for (var i = 0; i < 80; i++) {
        Telemetry.instance.record('app', 'e$i');
      }
      expect(Telemetry.instance.queued.length, Telemetry.maxQueue);
      expect(Telemetry.instance.queued.last['message'], 'e79');
    });

    test('модель Android без повтора производителя', () {
      expect(Telemetry.modelLabel('Xiaomi', '2211133G'), 'Xiaomi 2211133G');
      expect(Telemetry.modelLabel('samsung', 'SM-S918B'), 'Samsung SM-S918B');
      expect(Telemetry.modelLabel('Google', 'Google Pixel 8'), 'Google Pixel 8');
      expect(Telemetry.modelLabel('HUAWEI', 'HUAWEI P60'), 'HUAWEI P60');
    });
  });

  group('ItemOverrides', () {
    tearDown(ItemOverrides.reset);

    test('скрытая вещь не продаётся', () {
      final item = ItemCatalog.byId('wall_clouds');
      expect(ItemOverrides.hiddenNow('wall_clouds'), isFalse);
      ItemOverrides.apply({
        'item_overrides': {
          'wall_clouds': {'hidden': true},
        },
      });
      expect(ItemOverrides.hiddenNow('wall_clouds'), isTrue);
      expect(item.onSale, isFalse);
    });

    test('показ по датам, «по» — включительно', () {
      ItemOverrides.apply({
        'item_overrides': {
          'wall_sky': {'from': '2026-12-20', 'to': '2027-01-10'},
        },
      });
      expect(ItemOverrides.hiddenNow('wall_sky', now: DateTime(2026, 12, 19)), isTrue);
      expect(ItemOverrides.hiddenNow('wall_sky', now: DateTime(2026, 12, 20, 9)), isFalse);
      expect(ItemOverrides.hiddenNow('wall_sky', now: DateTime(2027, 1, 10, 23)), isFalse);
      expect(ItemOverrides.hiddenNow('wall_sky', now: DateTime(2027, 1, 11)), isTrue);
    });

    test('без настройки всё как раньше', () {
      ItemOverrides.apply({'item_overrides': 'мусор'});
      expect(ItemOverrides.hiddenNow('bunny'), isFalse);
    });
  });
}
