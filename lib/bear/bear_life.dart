import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'bear_controller.dart';
import 'bear_rig_spec.dart';
import 'bear_stats.dart';
import 'rive_bear_trial.dart';

/// Живой мишка в игровой (заказчик 27.09: «нужно простроить логической
/// цепочкой… как это работает в других приложениях»).
///
/// Одна цепочка: показатели → состояние → что показывает мишка. Состояние
/// одно в каждый момент, по приоритету: голод, сон, грязнуля (показатель
/// ниже 30, побеждает самый низкий), грусть (среднее ниже 40), радость
/// (среднее от 80), иначе обычное — и тогда играет покой характера.
///
/// Чтобы мишка не мельтешил на границе (показатель падает непрерывно):
/// - гистерезис — голод включается ниже 30, выключается только выше 38;
///   грусть 40 / 48; радость 80 / 72;
/// - в одном состоянии не меньше [minHold].
///
/// Однократные реакции — на события, а не на состояние
/// ([BearLife]): показатель упал ниже 30 при вас, покормили, проснулся,
/// вошли в игровую, показатель поднялся выше порога.
///
/// Уровни пузыря по процентам: ниже 40 — просьба (её даёт
/// `BearInitiativePolicy`), ниже 30 — та же просьба и покой нужды, ниже 15
/// — «Вы про меня забыли?» ([BearLife.forgotten]).
class BearLifePolicy {
  const BearLifePolicy({
    this.low = 30,
    this.lowRelease = 38,
    this.sad = 40,
    this.sadRelease = 48,
    this.happy = 80,
    this.happyRelease = 72,
    this.forgotten = 15,
    this.minHold = const Duration(seconds: 20),
  });

  final double low;
  final double lowRelease;
  final double sad;
  final double sadRelease;
  final double happy;
  final double happyRelease;
  final double forgotten;
  final Duration minHold;

  /// Показатель, который отвечает за нужду.
  static double needOf(BearCareStats stats, BearMood mood) => switch (mood) {
    BearMood.hungry => stats.food,
    BearMood.sleepy => stats.sleep,
    BearMood.dirty => stats.hygiene,
    _ => 100,
  };

  /// Следующее состояние по показателям с учётом текущего ([current]) и
  /// того, сколько оно уже держится ([held]).
  ///
  /// [stage] — нужды, которых нет на этой стадии, не выбираются: «грязнуля»
  /// по ТЗ аниматора только со стадии 3 (как в `BearMoodPolicy`; проверка
  /// 17.11 — живой мишка показывал его и малышу).
  BearMood resolve(
    BearCareStats stats,
    BearMood current,
    Duration held, {
    BearStage? stage,
  }) {
    if (stage != null && current.isNeed && !current.isAvailableOn(stage)) {
      current = BearMood.normal;
      held = minHold;
    }
    if (held < minHold) return current;
    // Нужда: держится, пока её показатель не поднялся выше порога отпускания.
    if (current.isNeed && needOf(stats, current) < lowRelease) {
      // …но более острая нужда перебивает.
      final worse = _worstNeed(stats, low, stage);
      if (worse != null && needOf(stats, worse) < needOf(stats, current)) {
        return worse;
      }
      return current;
    }
    final need = _worstNeed(stats, low, stage);
    if (need != null) return need;
    final average = stats.average;
    switch (current) {
      case BearMood.sad:
        if (average < sadRelease) return BearMood.sad;
      case BearMood.happy:
        if (average >= happyRelease) return BearMood.happy;
      default:
        break;
    }
    if (average < sad) return BearMood.sad;
    if (average >= happy) return BearMood.happy;
    return BearMood.normal;
  }

  static BearMood? _worstNeed(BearCareStats stats, double below, BearStage? stage) {
    BearMood? worst;
    var value = below;
    for (final (v, mood) in [
      (stats.food, BearMood.hungry),
      (stats.sleep, BearMood.sleepy),
      (stats.hygiene, BearMood.dirty),
    ]) {
      if (v < value && (stage == null || mood.isAvailableOn(stage))) {
        value = v;
        worst = mood;
      }
    }
    return worst;
  }
}

extension on BearMood {
  bool get isNeed =>
      this == BearMood.hungry ||
      this == BearMood.sleepy ||
      this == BearMood.dirty;
}

/// Событие, на которое мишка отвечает один раз.
enum BearLifeEvent {
  /// Показатель упал ниже порога нужды при вас.
  hungry,
  sleepy,
  dirty,

  /// Показатель поднялся выше порога — облегчение.
  relieved,

  /// Покормили (еда выросла).
  fed,

  /// Проснулся — пробуждение ([BearLife.wakeSequence]).
  woke,

  /// Вошли в игровую.
  entered,
}

/// Связывает показатели, сон и комнату с тем, что играет Rive-мишка:
/// состояние покоя ([mood]) с гистерезисом и однократные реакции через
/// [BearFaceCue].
class BearLife extends ChangeNotifier {
  BearLife({
    required this.controller,
    required this.cue,
    this.policy = const BearLifePolicy(),
  }) {
    _stats = controller.state.stats;
    _mood = _initialMood(_stats);
    _since = clock.now();
    controller.addListener(_onController);
  }

  final BearController controller;
  final BearFaceCue cue;
  final BearLifePolicy policy;

  /// Пробуждение (КП 4.3 «пробуждение», ТЗ аниматора `act_wake`; заказчик
  /// 12.12: «Начинай делать») — из готовых клипов рига, без новых рисунков
  /// и без пересборки: глаза открываются (сон снят,
  /// [RiveBearTrial.asleep]; клип ждёт, пока мишка проснётся) → №19
  /// «Потянулся» (`idle_bonus_1`, 3 с, в нём свой зевок) → №2 «Смех»
  /// (`emo_laugh`, 4,2 с), ≈ 8 с. Шаги — по настоящему концу клипа
  /// ([bearDone]), не по часам. Играет там, где мишка просыпается на
  /// глазах: в кровати («Сон», [inBed]; у новорождённого — колыбель) и в
  /// комнате, куда его позвали («Разбудить и позвать…», [present]).
  ///
  /// Решения заказчика 12.12: «Один зевок» — отдельного №7 «Зевок» нет
  /// (в первом варианте шёл после «Потянулся» и читался вторым зевком
  /// подряд; в колыбели ещё и уводил рот под одеяльце); «Без смеха» — не
  /// выспался ([sleepyWakeSequence]).
  static const List<BearFace> wakeSequence = [
    BearFace.bonusStretch,
    BearFace.laugh,
  ];

  /// Пробуждение невыспавшегося (сон ниже порога нужды
  /// [BearLifePolicy.low], 30 %; заказчик 12.12, «Без смеха»): только
  /// «Потянулся» — и сразу сонный покой (состояние по показателям, петля
  /// `mood_sleepy`), без «Смеха».
  static const List<BearFace> sleepyWakeSequence = [BearFace.bonusStretch];

  /// Второй вариант пробуждения выспавшегося (КП 4.7, заказчик 12.12: «да»):
  /// «Потянулся» → №10 «Любовь» (`emo_love`, 3,6 с) — рад вас видеть,
  /// ≈ 7,4 с. Наугад поровну с [wakeSequence], не больше двух одинаковых
  /// подряд, первое пробуждение после запуска — [wakeSequence]
  /// (`cue.variety.wake`). Не выспался — без вариантов.
  static const List<BearFace> wakeSequence2 = [
    BearFace.bonusStretch,
    BearFace.tenderness,
  ];

  /// Пробуждение при этих показателях: выспался — [wakeSequence] (или
  /// вторым вариантом [wakeSequence2], выбор — при самом пробуждении), нет —
  /// [sleepyWakeSequence].
  List<BearFace> get wakeFaces =>
      _stats.sleep < policy.low ? sleepyWakeSequence : wakeSequence;

  /// Пробуждение, которое играет сейчас: не выспался — [sleepyWakeSequence],
  /// выспался — основной или второй вариант (`cue.variety.wake`).
  List<BearFace> _wakeNow() {
    if (_stats.sleep < policy.low) return sleepyWakeSequence;
    return cue.variety.wake.pickSecond() ? wakeSequence2 : wakeSequence;
  }

  late BearCareStats _stats;
  late BearMood _mood;
  late DateTime _since;
  bool _asleep = false;
  bool _present = false;
  bool _inBed = false;
  bool _disposed = false;

  /// Следующие движения цепочки — каждое ждёт, пока мишка доиграет
  /// предыдущее ([bearDone]): покормили — «Угощение» → «Облизнулся»;
  /// проснулся — [wakeFaces].
  final List<BearFace> _chain = [];

  /// Номер выражения ([BearFaceCue.serial]), которое цепочка показала
  /// последним. Кто-то показал своё (кухня — еду, сцена роста, плитка
  /// ленты) — цепочка снимается, а не перебивает чужое.
  int? _chainSerial;

  /// Мишка так и не доиграл (файл не загрузился, мишки нет на экране) —
  /// следующее движение снимается, а не показывается с опозданием. Срок —
  /// на каждый шаг цепочки.
  Timer? _chainGuard;
  static const Duration _stepLimit = Duration(seconds: 20);

  /// Состояние покоя с гистерезисом.
  BearMood get mood => _mood;

  /// Ниже 15 по нужде — «Вы про меня забыли?».
  bool get forgotten =>
      _mood.isNeed && BearLifePolicy.needOf(_stats, _mood) < policy.forgotten;

  /// Последнее событие — для проверок.
  BearLifeEvent? lastEvent;

  bool get asleep => _asleep;
  set asleep(bool value) {
    if (value == _asleep) return;
    _asleep = value;
    // уложили посреди цепочки — недоигранное снимается
    if (value) _dropChain();
    if (!value) _reactAfterFrame(BearLifeEvent.woke);
    _tick();
  }

  /// Мишка на экране — игровая или кухня (заказчик 27.09: мишка перенесён
  /// на кухню). Реакции на события — только когда он на экране.
  bool get present => _present;

  /// Мишка лежит в кровати на экране — спальня («Сон», с 10.10 тот же
  /// Rive-мишка; у новорождённого — колыбель). Из событий здесь только
  /// «проснулся»: пробуждение ([wakeSequence]) он играет прямо в кровати.
  /// Остальное — как было: при входе в спальню и по показателям мишка в
  /// кровати ничего не показывает.
  bool get inBed => _inBed;
  set inBed(bool value) {
    if (value == _inBed) return;
    _inBed = value;
    // ушли из спальни — недоигранная цепочка осталась там
    _dropChain();
  }

  /// Мишка занят своей сценой (купание, 01.12): реакции на события не
  /// показываются — они пришли бы через тот же [cue] и оборвали бы сцену.
  /// Настроение считается как всегда; пропущенная реакция не копится.
  bool muted = false;

  /// На кухне поел — там кухня сама играет «Жуёт» и реакцию; здесь
  /// «покормили» не дублируется.
  bool inKitchen = false;
  set present(bool value) {
    if (value == _present) return;
    _present = value;
    // сменилась комната — цепочка прежнего мишки снимается (в обычном
    // состоянии «вошли» ничего не показывает и сам её не снял бы)
    _dropChain();
    if (value) _reactAfterFrame(BearLifeEvent.entered);
  }

  /// Реакция на [event] видна: мишка на экране, а «проснулся» — и в
  /// кровати ([inBed]).
  bool _shownFor(BearLifeEvent event) =>
      _present || (_inBed && event == BearLifeEvent.woke);

  /// «Вошли» и «проснулся» — после ближайшего кадра. Экран сначала говорит
  /// о новой комнате (или что мишку разбудили) и только потом
  /// перестраивается: Rive-мишка новой комнаты появляется в этом кадре и
  /// слушает [cue] с момента появления. Отправленная сразу реакция
  /// доставалась уходящему мишке или никому (аудит 29.11,
  /// `docs/alive/raw/audit-dvizhenie-iz-prilozheniya.md`, раздел 3).
  void _reactAfterFrame(BearLifeEvent event) {
    final binding = SchedulerBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!_disposed) _react(event);
    });
    binding.ensureVisualUpdate();
  }

  BearMood _initialMood(BearCareStats stats) =>
      policy.resolve(stats, BearMood.normal, policy.minHold, stage: controller.state.stage);

  void _onController() {
    final prev = _stats;
    final next = controller.state.stats;
    _stats = next;
    // события по показателям — только при вас, чтобы не копились
    if (_present && !_asleep) {
      for (final (was, now, event) in [
        (prev.food, next.food, BearLifeEvent.hungry),
        (prev.sleep, next.sleep, BearLifeEvent.sleepy),
        (prev.hygiene, next.hygiene, BearLifeEvent.dirty),
      ]) {
        if (was >= policy.low && now < policy.low) _react(event);
        if (was < policy.lowRelease && now >= policy.lowRelease) {
          _react(BearLifeEvent.relieved);
        }
      }
      if (next.food - prev.food >= 10 && !inKitchen) {
        _react(BearLifeEvent.fed);
      }
    }
    _tick();
  }

  /// Пересчитать состояние — по таймеру приложения и после событий.
  void tick() => _tick();

  void _tick() {
    final now = clock.now();
    final next = policy.resolve(
      _stats,
      _mood,
      now.difference(_since),
      stage: controller.state.stage,
    );
    if (next != _mood) {
      _mood = next;
      _since = now;
      notifyListeners();
    }
  }

  /// Однократная реакция на событие — по состоянию и событию.
  void _react(BearLifeEvent event) {
    if (!_shownFor(event) || _asleep || muted) return;
    lastEvent = event;
    final wake = event == BearLifeEvent.woke ? _wakeNow() : wakeFaces;
    final face = switch (event) {
      BearLifeEvent.hungry => BearFace.upset,
      BearLifeEvent.sleepy => BearFace.yawn,
      BearLifeEvent.dirty => BearFace.bonusShake,
      BearLifeEvent.relieved => BearFace.love,
      BearLifeEvent.fed => BearFace.treat,
      BearLifeEvent.woke => wake.first,
      // при входе — только если есть что показать; в обычном состоянии
      // мишка просто стоит и дышит (заказчик 26.09)
      BearLifeEvent.entered => switch (_mood) {
        BearMood.happy => BearFace.love,
        BearMood.hungry => BearFace.lick,
        BearMood.sleepy => BearFace.yawn,
        BearMood.sad => BearFace.sad,
        BearMood.dirty => BearFace.bonusShake,
        BearMood.normal => null,
      },
    };
    if (face == null) return;
    // покормили: угощение → облизнулся; проснулся: потянулся → засмеялся,
    // не выспался — только потянулся ([wakeFaces]; до 12.12 — «Потянулся»
    // и, если не выспался, «Зевок»). Новая реакция снимает недоигранную
    // цепочку.
    _dropChain();
    _chain.addAll(switch (event) {
      BearLifeEvent.fed => const [BearFace.lick],
      BearLifeEvent.woke => wake.skip(1),
      _ => const <BearFace>[],
    });
    _show(face);
  }

  /// Показать движение цепочки и ждать, пока мишка его доиграет.
  void _show(BearFace face) {
    cue.show(face);
    _chainSerial = cue.serial;
    _chainGuard?.cancel();
    _chainGuard = _chain.isEmpty ? null : Timer(_stepLimit, _dropChain);
  }

  /// Мишка доиграл ([RiveBearTrial.onDone]): если цепочка ждёт следующее
  /// движение — оно идёт сейчас. Раньше второе шло через 3,8 с по
  /// настенным часам и при медленной загрузке файла срезало «Потянулся»
  /// (аудит 29.11, как кухня). Пока цепочка шла, кто-то показал своё
  /// ([_chainSerial]) или мишку уложили, заняли сценой, — она снимается.
  void bearDone() {
    if (_chain.isEmpty) return;
    if (cue.serial != _chainSerial ||
        !(_present || _inBed) ||
        _asleep ||
        muted) {
      _dropChain();
      return;
    }
    _show(_chain.removeAt(0));
  }

  void _dropChain() {
    _chain.clear();
    _chainSerial = null;
    _chainGuard?.cancel();
    _chainGuard = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _dropChain();
    controller.removeListener(_onController);
    super.dispose();
  }
}
