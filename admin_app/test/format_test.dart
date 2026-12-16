import 'package:flutter_test/flutter_test.dart';
import 'package:teddytales_admin/format.dart';
import 'package:teddytales_admin/screens/dashboard.dart' show niceMax;

void main() {
  test('флаг из кода страны', () {
    expect(flagOf('CN'), '🇨🇳');
    expect(flagOf('ru'), '🇷🇺');
    expect(flagOf('HK'), '🇭🇰');
    expect(flagOf(null), '🌐');
    expect(flagOf('??'), '🌐');
    expect(flagOf('USA'), '🌐');
  });

  test('страна по-русски, иначе английское имя, без кода — «не определена»', () {
    expect(countryName('CN'), 'Китай');
    expect(countryName('TW'), 'Тайвань');
    expect(countryName('PE', 'Peru'), 'Peru');
    expect(countryName('??'), 'не определена');
    expect(countryName(null), 'не определена');
  });

  test('сколько прошло', () {
    final now = DateTime(2026, 12, 16, 21, 40);
    expect(ago(now.subtract(const Duration(seconds: 20)), now: now), 'сейчас');
    expect(ago(now.subtract(const Duration(minutes: 5)), now: now), '5 мин');
    expect(ago(now.subtract(const Duration(hours: 7)), now: now), '7 ч');
    expect(ago(DateTime(2026, 12, 15, 9), now: now), 'вчера');
    expect(ago(DateTime(2026, 12, 13, 22), now: now), '3 дн');
    expect(ago(null, now: now), '—');
  });

  test('дата и время по-русски', () {
    final now = DateTime(2026, 12, 16, 21, 40);
    expect(dateTime(DateTime(2026, 12, 16, 9, 5), now: now), 'сегодня, 09:05');
    expect(dateTime(DateTime(2026, 12, 15, 23, 59), now: now), 'вчера, 23:59');
    expect(dateTime(DateTime(2026, 12, 12, 14, 5), now: now), '12.12, 14:05');
    expect(dayMonth(DateTime(2026, 1, 3)), '03.01');
  });

  test('время в приложении', () {
    expect(duration(0), '0 м');
    expect(duration(14 * 60), '14 м');
    expect(duration(6 * 3600 + 20 * 60), '6 ч 20 м');
    expect(duration(2 * 3600), '2 ч');
    expect(duration(3600 + 5 * 60), '1 ч 05 м');
  });

  test('склонение', () {
    expect(plural(1, 'покупка', 'покупки', 'покупок'), 'покупка');
    expect(plural(3, 'покупка', 'покупки', 'покупок'), 'покупки');
    expect(plural(5, 'покупка', 'покупки', 'покупок'), 'покупок');
    expect(plural(11, 'покупка', 'покупки', 'покупок'), 'покупок');
    expect(plural(22, 'покупка', 'покупки', 'покупок'), 'покупки');
  });

  test('цифра 4 в цене не проходит (ТЗ 10.9)', () {
    expect(priceHasFour(40), isTrue);
    expect(priceHasFour(140), isTrue);
    expect(priceHasFour(104), isTrue);
    expect(priceHasFour(110), isFalse);
    expect(priceHasFour(38), isFalse);
    expect(priceHasFour(0), isFalse);
  });

  test('смещение пояса', () {
    expect(utcOffset(180), 'UTC+3');
    expect(utcOffset(480), 'UTC+8');
    expect(utcOffset(330), 'UTC+5:30');
    expect(utcOffset(-300), 'UTC−5');
    expect(utcOffset(null), '—');
  });

  test('шкала графика — круглое число не меньше максимума', () {
    expect(niceMax(0), 2);
    expect(niceMax(7), 10);
    expect(niceMax(36), 40);
    expect(niceMax(64), 100);
    expect(niceMax(120), 200);
    for (final v in [3, 17, 33, 99, 250, 740]) {
      expect(niceMax(v), greaterThanOrEqualTo(v));
    }
  });

  test('стадии: значок, название, номер', () {
    expect(stageIcon('newborn'), '🍼');
    expect(stageIcon('adult'), '⭐');
    expect(stageName('newborn', skin: 'girl'), 'Новорождённая');
    expect(stageName('newborn', skin: 'boy'), 'Новорождённый');
    expect(stageNumber('firstSteps'), 3);
    expect(stageNumber(null), 0);
  });
}
