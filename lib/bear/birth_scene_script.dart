/// Такты ролика рождения «Луна-колыбель» (раскадровка утверждена заказчиком
/// 12.12): месяц-колыбелька → звёздочка падает в месяц → первый вдох →
/// глазки → зовёт → успокоился → месяц несёт домой → «Добро пожаловать
/// домой!».
///
/// Сценарий хранит только тайминги и id шага; сам текст субтитра лежит в ARB
/// (ключи `birthCue*`) и достаётся маппером `birthCueText` из
/// `lib/l10n/birth_l10n.dart` — так реплики переводятся вместе с остальным
/// интерфейсом, а данные сцены остаются чистыми данными.
enum BirthSceneCueId {
  /// 0–4 с: ночь, месяц качается, как колыбелька.
  moon,

  /// 4–11 с: звёздочки слетаются, одна падает в месяц (вспышка).
  starFall,

  /// 11–14 с: под одеяльцем в месяце — первый вдох.
  firstBreath,

  /// 14–17 с: малыш открывает глаза.
  awakening,

  /// 17–21 с: тихонько зовёт, тянет лапки.
  firstCry,

  /// 21–23,5 с: успокоился, улыбается.
  finale,

  /// 23,5–27,5 с: месяц несёт малыша домой, к окну спальни.
  home,

  /// 27,5–29 с: свет месяца перетекает в колыбель.
  welcome,
}

/// Субтитр сцены рождения: шаг сценария и отрезок времени, на котором он
/// показан.
class BirthSceneCue {
  const BirthSceneCue({
    required this.start,
    required this.end,
    required this.id,
  });

  final Duration start;
  final Duration end;

  /// Какой шаг сценария идёт на этом отрезке — по нему выбирается текст.
  final BirthSceneCueId id;

  bool isVisibleAt(Duration position) => position >= start && position < end;
}

/// Сценарий субтитров к ролику рождения (КП 2.1: «ролик 20–30 секунд,
/// субтитры на языке пользователя, кнопка „Пропустить“ после 5 секунд»;
/// КП 4.10).
///
/// Тайминги — по раскадровке «Луна-колыбель» (12.12, 29 с, 9:16, без
/// звука). В самом ролике текста нет: субтитры накладывает приложение на
/// языке игрока (`lib/widgets/birth_movie.dart`). Пришёл склеенный ролик и
/// такты разошлись — границы правятся здесь, больше нигде.
///
/// Ролик кончается на золоте: последние полсекунды ([goldAt] … [duration])
/// тёплый свет заливает экран, поверх золота проявляется карточка «Родился
/// малыш!».
class BirthSceneScript {
  const BirthSceneScript({
    this.duration = const Duration(seconds: 29),
    this.skipAvailableAfter = const Duration(seconds: 5),
    this.goldAt = const Duration(milliseconds: 28500),
    this.cues = defaultCues,
  });

  /// Полная длительность ролика.
  final Duration duration;

  /// Через сколько показывать кнопку «Пропустить» (КП 2.1 — после 5 секунд).
  final Duration skipAvailableAfter;

  /// С какого мига экран заливает золото (кадр 11 раскадровки). В ролике
  /// это сделано склейкой; заглушка без ролика рисует то же сама.
  final Duration goldAt;

  final List<BirthSceneCue> cues;

  static const List<BirthSceneCue> defaultCues = <BirthSceneCue>[
    BirthSceneCue(
      start: Duration.zero,
      end: Duration(seconds: 4),
      id: BirthSceneCueId.moon,
    ),
    BirthSceneCue(
      start: Duration(seconds: 4),
      end: Duration(seconds: 11),
      id: BirthSceneCueId.starFall,
    ),
    BirthSceneCue(
      start: Duration(seconds: 11),
      end: Duration(seconds: 14),
      id: BirthSceneCueId.firstBreath,
    ),
    BirthSceneCue(
      start: Duration(seconds: 14),
      end: Duration(seconds: 17),
      id: BirthSceneCueId.awakening,
    ),
    BirthSceneCue(
      start: Duration(seconds: 17),
      end: Duration(seconds: 21),
      id: BirthSceneCueId.firstCry,
    ),
    BirthSceneCue(
      start: Duration(seconds: 21),
      end: Duration(milliseconds: 23500),
      id: BirthSceneCueId.finale,
    ),
    BirthSceneCue(
      start: Duration(milliseconds: 23500),
      end: Duration(milliseconds: 27500),
      id: BirthSceneCueId.home,
    ),
    BirthSceneCue(
      start: Duration(milliseconds: 27500),
      end: Duration(seconds: 29),
      id: BirthSceneCueId.welcome,
    ),
  ];

  /// Субтитр на позиции [position] или `null`, если в этот момент текста нет.
  BirthSceneCue? cueAt(Duration position) {
    for (final cue in cues) {
      if (cue.isVisibleAt(position)) return cue;
    }
    return null;
  }

  bool canSkipAt(Duration position) => position >= skipAvailableAfter;

  bool isFinishedAt(Duration position) => position >= duration;

  /// Насколько экран залит золотом в конце ролика: 0 до [goldAt], 1 к
  /// [duration]. [ramp] — за сколько золото набирается; заглушка без ролика
  /// при «Уменьшить движение» набирает его вдвое дольше, без вспышки.
  double goldAtPosition(Duration position, {Duration? ramp}) {
    final span = ramp ?? duration - goldAt;
    if (span <= Duration.zero) return position >= duration ? 1 : 0;
    final from = duration - span;
    final t = (position - from).inMicroseconds / span.inMicroseconds;
    return t.clamp(0.0, 1.0);
  }
}
