import '../bear/bear_rig_spec.dart';
import 'l10n.dart';

/// Что открывается на стадии — строки карточки роста (ТЗ, раздел 5,
/// таблица «Взросление», `docs/tz-app.md`).
///
/// ⚠ ждёт согласования: строки — дословно по таблице ТЗ, а части этого
/// (одежда малыша, ходьба) в приложении ещё нет; показать заказчику вместе
/// с макетом роста. Китайский — вычитка носителем перед выпуском.
List<String> stageUnlocks(AppLocalizations l10n, BearStage stage) =>
    switch (stage) {
      BearStage.newborn => [
        l10n.growthUnlockSleep,
        l10n.growthUnlockBottle,
        l10n.growthUnlockDiaper,
      ],
      BearStage.crawling => [
        l10n.growthUnlockToys,
        l10n.growthUnlockSimple,
        l10n.growthUnlockBabyClothes,
      ],
      BearStage.firstSteps => [
        l10n.growthUnlockWalking,
        l10n.growthUnlockRoom,
        l10n.growthUnlockTrait,
      ],
      BearStage.growing => [l10n.growthUnlockAll],
      BearStage.adult => [l10n.growthUnlockForever],
    };
