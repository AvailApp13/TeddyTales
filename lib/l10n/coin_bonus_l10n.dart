import '../game/coin_bonus.dart';
import 'gen/app_localizations.dart';

/// Плашка бонуса на языке игрока: «Задание дня выполнено +10», «Завтрак
/// вовремя +5» (тест 06.12, U-57).
String coinBonusText(AppLocalizations l10n, CoinBonus bonus) =>
    switch (bonus.kind) {
      CoinBonusKind.task => l10n.bonusTaskDone(bonus.coins),
      CoinBonusKind.week => l10n.bonusWeekDone(bonus.coins),
      CoinBonusKind.breakfast => l10n.bonusBreakfast(bonus.coins),
      CoinBonusKind.lunch => l10n.bonusLunch(bonus.coins),
      CoinBonusKind.dinner => l10n.bonusDinner(bonus.coins),
      CoinBonusKind.bedtime => l10n.bonusBedtime(bonus.coins),
    };
