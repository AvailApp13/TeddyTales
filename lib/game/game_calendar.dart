import 'package:clock/clock.dart';

import '../bear/bear_phrases.dart' show BearLanguage;

/// Возраст питомца: месяцы и дни (с 06.12 — настоящие сутки, см.
/// [GameCalendar]).
class GameAge {
  const GameAge({required this.months, required this.days});

  final int months;
  final int days;

  /// «3 месяца 12 дней» — формат из шапки главного экрана на макете.
  ///
  /// УСТАРЕЛО: ручные склонения ниже вытеснены ICU-плюралами локализации —
  /// UI обязан использовать `lib/l10n/sections_l10n.dart::formatAge`. Логика
  /// сохранена намеренно (не удалять): на неё пока опираются старые вызовы,
  /// мигрируемые по частям.
  String format(BearLanguage language) => switch (language) {
    BearLanguage.ru => _formatRu(),
    BearLanguage.en => _formatEn(),
    BearLanguage.zh => '$months个月$days天',
  };

  String _formatRu() {
    if (months == 0) return _plural(days, 'день', 'дня', 'дней');
    if (days == 0) return _plural(months, 'месяц', 'месяца', 'месяцев');
    return '${_plural(months, 'месяц', 'месяца', 'месяцев')} '
        '${_plural(days, 'день', 'дня', 'дней')}';
  }

  String _formatEn() {
    final m = months == 1 ? '1 month' : '$months months';
    final d = days == 1 ? '1 day' : '$days days';
    if (months == 0) return d;
    if (days == 0) return m;
    return '$m $d';
  }

  /// Русские числительные: 1 день, 2 дня, 5 дней, 11 дней, 21 день.
  static String _plural(int n, String one, String few, String many) {
    final mod100 = n % 100;
    final mod10 = n % 10;
    final form = (mod100 >= 11 && mod100 <= 14)
        ? many
        : mod10 == 1
        ? one
        : (mod10 >= 2 && mod10 <= 4)
        ? few
        : many;
    return '$n $form';
  }

  @override
  bool operator ==(Object other) =>
      other is GameAge && other.months == months && other.days == days;

  @override
  int get hashCode => Object.hash(months, days);

  @override
  String toString() => 'GameAge($months мес, $days дн)';
}

/// Перевод реального времени в возраст питомца.
///
/// **Настоящие дни** (заказчик 06.12, тест U-34: «настоящие дни везде —
/// день в шапке = настоящие сутки, как сроки стадий КП 5»): один день
/// возраста — одни сутки, месяц — 30 суток. Шапка, профиль, карточка
/// «Поделиться» и «Рост и развитие» считают в одних единицах.
///
/// До 06.12 здесь был «игровой» календарь — допущение по макету («12+
/// месяцев» у взрослого): игровой месяц — одни сутки, игровой день — 48
/// минут. Через 50 минут после рождения в шапке было «1 день», через сутки
/// — «1 месяц», а «Рост и развитие» считал настоящими днями — цифры не
/// сходились.
///
/// Обе величины настраиваемые: по КП 5.6 и 15.4 тайминги стадий и скорости
/// настраиваются из панели управления, значит и календарь может приезжать с
/// сервера, а не жить в коде.
///
/// Время берётся из `package:clock`. По КП 1.5 игровое время серверное —
/// перевод часов на телефоне не должен ускорять игру, поэтому в бою `now`
/// обязан приходить с сервера, а не из системных часов.
class GameCalendar {
  const GameCalendar({
    this.realTimePerGameMonth = const Duration(days: 30),
    this.gameDaysPerMonth = 30,
  });

  /// Сколько реального времени длится один игровой месяц.
  final Duration realTimePerGameMonth;

  /// Сколько игровых дней в игровом месяце.
  final int gameDaysPerMonth;

  /// Сколько реального времени длится один игровой день.
  Duration get realTimePerGameDay => Duration(
    microseconds: realTimePerGameMonth.inMicroseconds ~/ gameDaysPerMonth,
  );

  /// Возраст питомца, рождённого в [birth], на момент [now].
  GameAge ageAt(DateTime birth, {DateTime? now}) {
    final elapsed = (now ?? clock.now()).difference(birth);
    if (elapsed.isNegative) return const GameAge(months: 0, days: 0);

    final totalGameDays =
        elapsed.inMicroseconds ~/ realTimePerGameDay.inMicroseconds;

    return GameAge(
      months: totalGameDays ~/ gameDaysPerMonth,
      days: totalGameDays % gameDaysPerMonth,
    );
  }
}
