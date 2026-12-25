import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../bear/bear_rig_spec.dart';

/// Анимация роста (ТЗ 5.6, план 05.12, раздел 4) — без экрана: из какой
/// стадии в какую, что за переход, какие монеты за него дал сервер и какую
/// стадию телефон уже показал. Сама сцена — `lib/widgets/growth_scene.dart`.
///
/// ⚠ МАКЕТ (заказчик 05.12: «сначала мне макет пришли»): у настоящих
/// игроков сцена выключена (`kGrowthSceneShown`), видна только плиткой
/// «Подрос» в проверочной ленте эмоций.

/// Один переход: со стадии [from] на следующую [to].
@immutable
class GrowthStep {
  const GrowthStep(this.from, this.to);

  final BearStage from;
  final BearStage to;

  /// Какой это переход — от него зависят свет, движения и размах праздника.
  GrowthKind get kind => switch (to) {
    BearStage.crawling => GrowthKind.wake,
    BearStage.firstSteps => GrowthKind.stand,
    BearStage.adult => GrowthKind.big,
    _ => GrowthKind.plain,
  };

  @override
  bool operator ==(Object other) =>
      other is GrowthStep && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => '${from.riveValue}→${to.riveValue}';
}

/// Виды переходов (план 05.12, «По переходам»).
enum GrowthKind {
  /// 1 → 2: свет и вспышка мягче; новорождённый и малыш сидят одинаково
  /// (заказчик 06.12: мишка не лежит на полу нигде) — вид тот же, сонные
  /// глаза открываются.
  wake,

  /// 2 → 3: «сидит → стоит», потом короткое покачивание.
  stand,

  /// 3 → 4: вид пока не меняется — рост видно по свету, «пружинке» и строке
  /// роста в карточке.
  plain,

  /// 4 → 5: самый большой праздник. ⚠ ждёт согласования: по ТЗ 4.2 мишка
  /// здесь становится чуть крупнее — размер не меняем до «да» заказчика
  /// (вопрос 11 плана: изменится во всех комнатах).
  big,
}

/// Переходы по очереди от [from] до [to]: пропущено 2–3 стадии — каждая
/// своим переходом (план 05.12, «Правила»). Пусто, если [to] не старше.
List<GrowthStep> growthSteps(BearStage from, BearStage to) {
  final steps = <GrowthStep>[];
  var at = from;
  while (at.riveValue < to.riveValue) {
    final next = at.next;
    if (next == null) break;
    steps.add(GrowthStep(at, next));
    at = next;
  }
  return steps;
}

/// Переходы проверочной плитки «Подрос» по кругу: 1→2, 2→3, 3→4, 4→5.
const List<GrowthStep> kGrowthTestCycle = [
  GrowthStep(BearStage.newborn, BearStage.crawling),
  GrowthStep(BearStage.crawling, BearStage.firstSteps),
  GrowthStep(BearStage.firstSteps, BearStage.growing),
  GrowthStep(BearStage.growing, BearStage.adult),
];

/// Монеты за новую стадию — из настроек сервера (`game_config.
/// stage_rewards`, миграция 0017; их начисляет сам сервер при переходе).
/// Не пришли (офлайн, песочница) — в карточке строки монет нет: чисел
/// приложение не придумывает.
abstract final class StageRewards {
  static Map<String, dynamic> _table = const {};

  /// Взять из настроек сервера: `{stage_rewards: {crawling: 20, …}}`.
  static void apply(Map<String, dynamic> config) {
    final table = config['stage_rewards'];
    if (table is Map) _table = Map<String, dynamic>.from(table);
  }

  /// Забыть настройки сервера — для тестов.
  static void reset() => _table = const {};

  /// Монеты за стадию [stage] или `null`, если сервер их не прислал.
  static int? of(BearStage stage) {
    final value = _table[stage.name];
    return value is num ? value.round() : null;
  }

  /// Сколько всего за переходы [steps]; `null`, если хоть одного числа нет.
  static int? total(List<GrowthStep> steps) {
    var sum = 0;
    for (final step in steps) {
      final coins = of(step.to);
      if (coins == null) return null;
      sum += coins;
    }
    return sum;
  }
}

/// Какую стадию телефон уже показал сценой роста — чтобы сыграть её при
/// следующем входе, если мишка подрос, пока приложение было закрыто
/// (план 05.12, «Правила»). Только при включённой сцене
/// (`kGrowthSceneShown`); у каждого мишки свой ключ — по моменту рождения.
abstract final class GrowthSeen {
  static String _key(DateTime birthAt) =>
      'teddytales.growth_seen.${birthAt.toUtc().millisecondsSinceEpoch}';

  /// Последняя показанная стадия или `null`, если ещё не записана.
  static Future<BearStage?> read(DateTime birthAt) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getInt(_key(birthAt));
      return value == null ? null : BearStage.fromRiveValue(value);
    } on Object catch (error) {
      debugPrint('[TeddyTales] показанная стадия не прочиталась: $error');
      return null;
    }
  }

  static Future<void> write(DateTime birthAt, BearStage stage) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_key(birthAt), stage.riveValue);
    } on Object catch (error) {
      debugPrint('[TeddyTales] показанная стадия не записалась: $error');
    }
  }
}
