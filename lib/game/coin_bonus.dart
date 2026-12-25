import '../backend/pet_snapshot.dart' show DailyInfo;

/// Монеты, которые сервер начислил «сверх» действия: задание дня, задание
/// недели, еда и сон вовремя. Раньше они приходили молча — над тарелкой
/// «−15», а счёт рос, и игрок не понимал откуда (тест 06.12, U-57). Решение
/// заказчика: короткая плашка сверху — «Задание дня выполнено +10»,
/// «Завтрак вовремя +5».
enum CoinBonusKind {
  /// Задание дня выполнено.
  task,

  /// Задание недели выполнено (все задания дня в нужном числе дней).
  week,

  /// Покормили вовремя: завтрак, обед или ужин.
  breakfast,
  lunch,
  dinner,

  /// Уложили спать вовремя.
  bedtime,
}

/// Один бонус: какой и сколько монет.
class CoinBonus {
  const CoinBonus(this.kind, this.coins);

  final CoinBonusKind kind;
  final int coins;

  @override
  bool operator ==(Object other) =>
      other is CoinBonus && other.kind == kind && other.coins == coins;

  @override
  int get hashCode => Object.hash(kind, coins);

  @override
  String toString() => 'CoinBonus($kind, +$coins)';
}

/// Что из бонусов пришло между двумя ответами сервера [before] и [after].
///
/// Сравниваются только ответы одного дня игрока ([DailyInfo.day]): в новый
/// день задания и бонусы свои, и сравнивать нечего. Первый ответ после
/// запуска ([before] пустой) — тоже ничего: бонус пришёл не от действия на
/// глазах у игрока. Бонусы без монет не называются.
List<CoinBonus> coinBonuses(DailyInfo before, DailyInfo after) {
  if (before.isEmpty || after.isEmpty) return const [];
  final day = after.day;
  if (day == null || before.day != day) return const [];
  final bonuses = <CoinBonus>[];
  // Задания дня: было не выполнено — стало выполнено.
  final was = {for (final t in before.tasks) t.id: t.done};
  for (final t in after.tasks) {
    if (t.done && was[t.id] == false && t.reward > 0) {
      bonuses.add(CoinBonus(CoinBonusKind.task, t.reward));
    }
  }
  if (after.weeklyClaimed && !before.weeklyClaimed && after.weeklyReward > 0) {
    bonuses.add(CoinBonus(CoinBonusKind.week, after.weeklyReward));
  }
  // «Вовремя»: окна, которых в прошлом ответе не было.
  final had = {for (final r in before.rhythm) r.window};
  for (final r in after.rhythm) {
    if (had.contains(r.window) || r.coins <= 0) continue;
    final kind = switch (r.window) {
      'breakfast' => CoinBonusKind.breakfast,
      'lunch' => CoinBonusKind.lunch,
      'dinner' => CoinBonusKind.dinner,
      'bedtime' => CoinBonusKind.bedtime,
      _ => null,
    };
    if (kind != null) bonuses.add(CoinBonus(kind, r.coins));
  }
  return bonuses;
}
