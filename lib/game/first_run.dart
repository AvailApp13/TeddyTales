/// Окна первого запуска — что показать при входе, пока малышу не дали имя
/// (КП 2.1–2.3; тест 06.12, решения заказчика).
library;

/// Шаги первого запуска по порядку.
enum FirstRunStep {
  /// «Родился малыш!» — карточка рождения (КП 2.1, 2.2).
  birth,

  /// «Как зовут малыша?» (КП 2.3).
  name,
}

/// Что показать при входе.
///
/// * Без связи и с именем — ничего: имя проверяет сервер.
/// * Карточка рождения — один раз (тест 06.12, U-08): после «Позже» в окне
///   имени малыш «рождался» при каждом запуске. Дальше — только окно
///   имени, пока имя не дано.
/// * «Тебя пригласил друг?» в первом запуске больше нет (решение 3): код
///   друга вводят в «Поделиться» → «Есть код друга?».
List<FirstRunStep> firstRunSteps({
  required bool online,
  required bool named,
  required bool birthSeen,
}) {
  if (!online || named) return const [];
  return [if (!birthSeen) FirstRunStep.birth, FirstRunStep.name];
}

/// Нужен ли экран «Для рождения малыша нужен интернет» (тест 06.12, U-16)
/// вместо игры: мишки нет ни с сервера, ни в кеше, человек ещё не входил,
/// и это не показ для работы без сервера — не живое приложение заказчика
/// (артефакт, [artifact]) и не демо-съёмка ([demo]).
bool needsInternetForBirth({
  required bool hasRealSnapshot,
  required bool hasSession,
  required bool artifact,
  required bool demo,
}) => !hasRealSnapshot && !hasSession && !artifact && !demo;
