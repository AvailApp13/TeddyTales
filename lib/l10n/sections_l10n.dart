/// Мапперы enum → локализованные подписи.
///
/// Enum'ы (`AppSection`, `BearStage`, `BearMood`, `BearTrait`, `BearSkin`)
/// хранят русские `title` только для дев-целей: `bear_rig_spec.dart` — контракт
/// рига и не редактируется, а `app_section.dart` использует `title` в
/// отладочной панели. UI обязан брать подписи через функции этого файла.
library;

import '../bear/bear_rig_spec.dart';
import '../game/app_section.dart';
import '../game/game_calendar.dart';
import '../game/pet_profile.dart';
import 'l10n.dart';

/// Имя питомца для показа: дефолтный сентинел [PetProfile.defaultName]
/// переводится на язык интерфейса, имя от пользователя показывается как есть.
String petDisplayName(AppLocalizations l10n, String name) =>
    name == PetProfile.defaultName ? l10n.petDefaultName : name;

/// Название раздела нижней навигации.
String sectionTitle(AppLocalizations l10n, AppSection s) => switch (s) {
  AppSection.home => l10n.navSectionHome,
  AppSection.room => l10n.navSectionRoom,
  AppSection.shop => l10n.navSectionShop,
  AppSection.learning => l10n.navSectionLearning,
  AppSection.catalog => l10n.navSectionCatalog,
  AppSection.profile => l10n.navSectionProfile,
};

/// Пояснение к замку раздела: «Откроется на стадии …». [girl] — стадия
/// девочки в женском роде (U-14).
String sectionLockReason(
  AppLocalizations l10n,
  AppSection s, {
  bool girl = false,
}) => l10n.navLockReason(stageTitle(l10n, s.minStage, girl: girl));

/// Название стадии роста.
///
/// [girl] — героиня JOY: по-русски в женском роде, «Новорождённая»,
/// «Подрастающая» (тест 06.12, U-14, решение заказчика: «женский род
/// девочке»). «Первые шаги» рода не имеют. В английском и китайском рода
/// нет — там те же слова.
String stageTitle(
  AppLocalizations l10n,
  BearStage stage, {
  bool girl = false,
}) => switch (stage) {
  BearStage.newborn => girl ? l10n.stageNewbornGirl : l10n.stageNewborn,
  BearStage.crawling => girl ? l10n.stageCrawlingGirl : l10n.stageCrawling,
  BearStage.firstSteps => l10n.stageFirstSteps,
  BearStage.growing => girl ? l10n.stageGrowingGirl : l10n.stageGrowing,
  BearStage.adult => girl ? l10n.stageAdultGirl : l10n.stageAdult,
};

/// Глагол о мишке рядом с его именем — в женском роде у девочки («Тедди
/// подросла!», U-14). Имя по умолчанию «Мой малыш» мужского рода, и глагол
/// согласуется с ним и у девочки: «Мой малыш подрос!», а не «подросла» —
/// так же, как в карточке роста.
bool girlVerb(BearSkin hero, String name) =>
    hero == BearSkin.girl && name != PetProfile.defaultName;

/// Название состояния (idle-настроения).
String moodTitle(AppLocalizations l10n, BearMood mood) => switch (mood) {
  BearMood.normal => l10n.moodNormal,
  BearMood.happy => l10n.moodHappy,
  BearMood.sad => l10n.moodSad,
  BearMood.hungry => l10n.moodHungry,
  BearMood.sleepy => l10n.moodSleepy,
  BearMood.dirty => l10n.moodDirty,
};

/// Название типа характера. [girl] — о девочке в женском роде: «Ласковая»
/// (U-14).
String traitTitle(
  AppLocalizations l10n,
  BearTrait trait, {
  bool girl = false,
}) => switch (trait) {
  BearTrait.active => girl ? l10n.traitActiveGirl : l10n.traitActive,
  BearTrait.curious => girl ? l10n.traitCuriousGirl : l10n.traitCurious,
  BearTrait.affectionate =>
    girl ? l10n.traitAffectionateGirl : l10n.traitAffectionate,
  BearTrait.calm => girl ? l10n.traitCalmGirl : l10n.traitCalm,
  BearTrait.independent =>
    girl ? l10n.traitIndependentGirl : l10n.traitIndependent,
  BearTrait.reserved => girl ? l10n.traitReservedGirl : l10n.traitReserved,
};

/// Имя героя каталога (SLOW / JOY). Бренд-имена не переводятся, но живут в
/// ARB, чтобы вся подпись собиралась одним механизмом.
String skinHeroName(AppLocalizations l10n, BearSkin skin) => switch (skin) {
  BearSkin.boy => l10n.skinSlow,
  BearSkin.girl => l10n.skinJoy,
};

/// Возраст питомца: «3 месяца 12 дней» — на ICU-плюралах вместо русской
/// логики склонений из [GameAge.format].
String formatAge(AppLocalizations l10n, GameAge age) {
  if (age.months == 0) return l10n.ageDays(age.days);
  if (age.days == 0) return l10n.ageMonths(age.months);
  return l10n.ageMonthsDays(age.months, age.days);
}

/// Тот же возраст сокращённо — «3 мес. 12 дн.»: в шапке, когда полный
/// возраст не даёт уместить стадию (заказчик 07.12, U-10).
String formatAgeShort(AppLocalizations l10n, GameAge age) {
  if (age.months == 0) return l10n.ageDaysShort(age.days);
  if (age.days == 0) return l10n.ageMonthsShort(age.months);
  return l10n.ageMonthsDaysShort(age.months, age.days);
}
