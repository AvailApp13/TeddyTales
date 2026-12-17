import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'bear_rig_spec.dart';
import 'rive_bear_trial.dart' show BearFace;

/// Разные реакции на повторные действия (КП 4.7: «вторые варианты частых
/// действий и редкие „пасхалки“: повторные действия не выглядят
/// одинаково»). Заказчик 12.12 по макету `variety`: «Да, все действия»;
/// второй ответ на тап — по характеру и с подсказкой нужды; частые тапы —
/// №12 «Щекотка»; пробуждение — вторым вариантом «Потянулся → Любовь».
///
/// Только готовые клипы 32 плиток ленты по КП — без новых рисунков и без
/// сверх КП ([BearFace.overKp] не берётся нигде). Счёт «подряд» — на
/// телефоне, до перезапуска; сервер не меняется. Как устроено —
/// `docs/rive-bear.md`, «Разные реакции».
///
/// Один экземпляр на приложение — у общего [BearFaceCue] (`cue.variety`):
/// один счёт для всех комнат.
class BearVariety {
  BearVariety({math.Random? random}) : _random = random ?? math.Random() {
    tap = VariantPicker(_random, secondChance: 0.4, secondOnce: true);
    bottle = VariantPicker(_random, secondChance: 0.4, secondOnce: true);
    eat = VariantPicker(_random, secondChance: 0.5);
    play = VariantPicker(_random, secondChance: 0.5);
    bath = VariantPicker(_random, secondChance: 0.5);
    wake = VariantPicker(_random, secondChance: 0.5);
  }

  final math.Random _random;

  /// Тап по мишке: №31 «Касание» своего характера или второй ответ — 60/40,
  /// второй дважды подряд не выпадает.
  late final VariantPicker tap;

  /// После бутылочки (новорождённый): «Угощение» или тихая «Улыбка» — 60/40.
  late final VariantPicker bottle;

  /// Способ поесть: сразу «Жуёт» или «Смакует» → «Жуёт» — поровну, как с
  /// 05.12 (`act_eat_s45_b`); теперь не больше двух одинаковых подряд.
  late final VariantPicker eat;

  /// Сцены — поровну, не больше двух одинаковых подряд: «Поиграть»
  /// (первый шаг), купание (порядок эмоций), пробуждение (после
  /// «Потянулся»).
  late final VariantPicker play;
  late final VariantPicker bath;
  late final VariantPicker wake;

  /// «Пасхалка» (КП 4.7): столько тапов за [eggWindow] — один особый ответ.
  static const int eggTaps = 5;
  static const Duration eggWindow = Duration(seconds: 3);

  final List<DateTime> _taps = [];

  /// Ответ на тап, уже выбранный для сигнала [key] (`cue.serial`): один
  /// сигнал слушают все мишки на экране — выбор и счёт делаются один раз.
  int? _tapKey;
  BearFace? _tapFace;

  /// Что сыграть на тап. [trait] — характер (настоящий или с плитки),
  /// [mood] — петля настроения `mood_*` «живого мишки» (пороги
  /// `BearLifePolicy`: нужда ниже 30 %, грусть — среднее ниже 40),
  /// [newborn] — новорождённый: только тихие ответы (№31 или №1 «Улыбка»),
  /// без подсказки нужды и «пасхалки». [seated] — сидит (кухня, кровать,
  /// ванна), [girl] — девочка: «Щекотку» сидя у девочки заменяет «Улыбка»
  /// ([tickleSeated]).
  BearFace tapFace({
    required BearTrait trait,
    required String mood,
    bool newborn = false,
    bool seated = false,
    bool girl = false,
    int? key,
  }) {
    if (key != null && key == _tapKey && _tapFace != null) return _tapFace!;
    final face = _pickTap(trait, mood, newborn, seated && !tickleSeated(girl: girl));
    _tapKey = key;
    _tapFace = face;
    return face;
  }

  /// [noTickle] — «Щекотка» здесь не играет (сидит девочка): вместо неё
  /// №1 «Улыбка».
  BearFace _pickTap(BearTrait trait, String mood, bool newborn, bool noTickle) {
    final now = clock.now();
    _taps
      ..add(now)
      ..removeWhere((t) => now.difference(t) > eggWindow);
    if (!newborn && _taps.length >= eggTaps) {
      _taps.clear();
      return noTickle ? BearFace.love : BearFace.tickle;
    }
    if (!tap.pickSecond()) return BearFace.touch;
    if (newborn) return BearFace.love;
    final face = needHint(mood) ?? traitSecond(trait);
    return noTickle && face == BearFace.tickle ? BearFace.love : face;
  }

  /// Второй ответ на тап у характера (№25–30).
  static BearFace traitSecond(BearTrait trait) => switch (trait) {
    BearTrait.active => BearFace.tickle,
    BearTrait.curious => BearFace.surprised,
    BearTrait.affectionate => BearFace.tenderness,
    BearTrait.calm => BearFace.bonusSigh,
    BearTrait.independent => BearFace.bonusShake,
    BearTrait.reserved => BearFace.love,
  };

  /// Подсказка нужды вместо второго ответа — как при входе в комнату
  /// (`BearLife`): голоден — «Смакует», хочет спать — «Зевок», грязнуля —
  /// «Встряхнулся», грустит — «Вздохнул». `null` — нужды нет.
  static BearFace? needHint(String mood) => switch (mood) {
    'mood_hungry' => BearFace.lick,
    'mood_sleepy' => BearFace.yawn,
    'mood_dirty' => BearFace.bonusShake,
    'mood_sad' => BearFace.bonusSigh,
    _ => null,
  };

  /// Играет ли «Щекотка» сидя (кухня, кровать, ванна; там тело рига
  /// спрятано, под головой — нарисованная кофта). Проверка по кадрам 12.12
  /// (`docs/rive-bear.md`, «Разные реакции»): у мальчика голова и подбородок
  /// в «Щекотке» уходят в сторону на ±7–8 px артборда — меньше, чем в петле
  /// «Ласкового» (до +17…+25), которая и так играет сидя, — играет. У
  /// девочки «Щекотка» держит голову набок (0,1 рад) и уводит подбородок на
  /// +17 px — больше её петли «Ласковой» (+8): сидя вместо неё №1 «Улыбка».
  static bool tickleSeated({required bool girl}) => !girl;

  /// Все ответы, которые может дать выбор, — для проверок (только КП).
  static Set<BearFace> get allFaces => {
    BearFace.touch,
    BearFace.love,
    BearFace.tickle,
    for (final t in BearTrait.values) traitSecond(t),
    for (final m in const ['mood_hungry', 'mood_sleepy', 'mood_dirty', 'mood_sad'])
      needHint(m)!,
    BearFace.treat,
    BearFace.lick,
    BearFace.chew,
    BearFace.surprised,
    BearFace.bonusListen,
    BearFace.laugh,
    BearFace.tenderness,
    BearFace.bonusStretch,
  };
}

/// Выбор из двух вариантов: основной или второй.
///
/// - Второй выпадает с вероятностью [secondChance] (тап и бутылочка — 0,4,
///   сцены и способ поесть — 0,5).
/// - Одно и то же — не больше двух раз подряд.
/// - [secondOnce] — второй дважды подряд не выпадает (тап, бутылочка).
/// - Первый раз после запуска — основной: тот, что заказчик утверждал.
class VariantPicker {
  VariantPicker(this._random, {required this.secondChance, this.secondOnce = false});

  final math.Random _random;
  final double secondChance;
  final bool secondOnce;

  /// Прошлые выборы, последний — в конце (хранятся два).
  final List<bool> _last = [];

  /// Сколько раз выбирали.
  int get count => _count;
  int _count = 0;

  /// Проверки: каким будет следующий выбор (один раз), без правил.
  @visibleForTesting
  bool? debugNext;

  bool pickSecond() {
    final bool second;
    final forced = debugNext;
    if (forced != null) {
      debugNext = null;
      second = forced;
    } else if (_count == 0) {
      second = false;
    } else if (_last.length >= 2 && _last[0] == _last[1]) {
      second = !_last[1];
    } else if (secondOnce && _last.isNotEmpty && _last.last) {
      second = false;
    } else {
      second = _random.nextDouble() < secondChance;
    }
    _count++;
    _last.add(second);
    if (_last.length > 2) _last.removeAt(0);
    return second;
  }
}
