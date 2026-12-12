/// Реплики сцены рождения: маппер из шага сценария в строку локализации.
///
/// Сценарий (`BirthSceneScript`) — чистые данные: тайминги и id шага. Тексты
/// живут в ARB под ключами `birthCue*`, и этот маппер — единственное место,
/// где id встречается со строкой. Добавился шаг в [BirthSceneCueId] — switch
/// перестанет компилироваться и напомнит завести ключ.
library;

import '../bear/birth_scene_script.dart';
import 'l10n.dart';

/// Текст субтитра для шага [id] на языке интерфейса.
///
/// [girl] — героиня JOY: «она зовёт вас», «Она успокоилась. Здравствуй,
/// малышка.», «Месяц несёт малышку домой…»; в китайском — 她 вместо 他.
/// Английский одинаков для обоих («the little one»).
String birthCueText(
  AppLocalizations l10n,
  BirthSceneCueId id, {
  bool girl = false,
}) => switch (id) {
  BirthSceneCueId.moon => l10n.birthCueMoon,
  BirthSceneCueId.starFall => l10n.birthCueStarFall,
  BirthSceneCueId.firstBreath => l10n.birthCueFirstBreath,
  BirthSceneCueId.awakening => l10n.birthCueAwakening,
  BirthSceneCueId.firstCry =>
    girl ? l10n.birthCueFirstCryGirl : l10n.birthCueFirstCry,
  BirthSceneCueId.finale =>
    girl ? l10n.birthCueFinaleGirl : l10n.birthCueFinale,
  BirthSceneCueId.home => girl ? l10n.birthCueHomeGirl : l10n.birthCueHome,
  BirthSceneCueId.welcome => l10n.birthCueWelcome,
};
