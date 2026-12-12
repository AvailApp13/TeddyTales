import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart' show kOverKpShown;
import '../game/growth_steps.dart';
import '../game/test_stubs.dart';
import '../l10n/growth_l10n.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart';
import '../l10n/size_l10n.dart';
import '../theme/app_colors.dart';
import 'glass_panel.dart';

/// ⚠ МАКЕТ анимации роста (ТЗ 5.6; план 05.12, раздел 4; заказчик 05.12:
/// «сначала мне макет пришли… сюрпризов я не жду»). У настоящих игроков
/// выключена (`kGrowthSceneShown`) — смотреть плиткой «Подрос» в
/// проверочной ленте эмоций. Памятка — `docs/rive-bear.md`, «Анимация
/// роста (макет)».
///
/// Слой приложения поверх игровой и готовые клипы рига — без генераций,
/// без новых клипов и без сервера:
///
/// | Время | Что видно |
/// |---|---|
/// | 0,0–0,3 с | комната темнеет на треть (лапа, лента, шапка — нет), кольца сворачиваются |
/// | 0,05 с | «Удивление» |
/// | 0,3–1,4 с | за мишкой разгорается тёплый свет, по спирали поднимаются искорки, мишка мелко дрожит |
/// | 1,4–1,7 с | мишку заливает светом, он чуть растёт |
/// | 1,7 с | одна вспышка и расходящееся кольцо; под ней меняется вид (малыш → ребёнок) |
/// | 1,7–2,2 с | свет стекает, «пружинка», конфетти и звёздочки |
/// | 2,25 с | радость (только на последнем переходе): мальчик — «Восторг» и «Ура» лапками, девочка и малыш — «Радость» и два подскока; облачко «Смотри, я подрос!». Пока сверх КП скрыто (`kOverKpShown`, заказчик 11.12, `docs/over-kp.md`) — у всех №2 «Смех» (4,2 с), без «Ура» лапками; подскоки девочки и малыша — как были |
/// | 3,0 с | карточка: стадия, что открылось, рост, монеты (если сервер прислал), «Поделиться» и «Ура!» |
///
/// Клип рига поверх недоигранного не начинается ([GrowthDirector.faceLeft]):
/// обрыв вернул бы лицо в покой одним кадром. Пропущено 2–3 стадии —
/// переходы через 3 с, радость одна, в конце.
///
/// Вспышка одна (правило «не больше трёх вспышек в секунду» — WCAG 2.3.1),
/// «уменьшить движение» в телефоне — мягкая смена вида за 0,5 с и сразу
/// карточка, касание экрана пропускает сцену. Свет — тёпло-белый, не
/// чисто белый (белый в Китае — траурный цвет).
///
/// Ведёт сцену [GrowthDirector]; рисуют [GrowthGlowLayer] (свет за
/// мишкой), [GrowthBearMotion] (дрожь, рост, «пружинка», подскоки — самим
/// слоем мишки), [GrowthOverlay] (затемнение, искорки, заливка, вспышка,
/// кольцо, конфетти, карточка).
enum GrowthPhase {
  /// Сцены нет.
  idle,

  /// Идёт анимация — касание пропускает её.
  playing,

  /// Карточка — касание мимо неё или «Ура!» закрывает.
  card,

  /// Затемнение уходит (0,3 с), касания уже проходят в комнату.
  closing,
}

/// Что сцена просит у экрана: клип мишки, реплику, конец.
enum GrowthEvent {
  /// Начался переход [GrowthStep].
  begin,

  /// Реакция: «Удивление». Не приходит, пока мишка доигрывает клип сцены
  /// ([GrowthDirector.faceLeft]).
  react,

  /// Вспышка: под ней меняется вид ([GrowthDirector.lookStage]).
  look,

  /// Радость — по герою и виду ([GrowthDirector.hops]). Одна, на
  /// последнем переходе, когда мишка доиграл прежний клип.
  joy,

  /// Облачко «Смотри, я подрос!» — один раз, на последнем переходе.
  phrase,

  /// Карточка.
  card,

  /// Сцену пропустили касанием: всё, что шло, — в покой.
  skipped,

  /// Конец: карточку закрыли или сцену сняли (ушли из игровой).
  finished,
}

/// Ведёт сцену роста: очередь переходов, время, события для экрана и все
/// числа, по которым рисуют слои.
class GrowthDirector extends ChangeNotifier {
  GrowthDirector({required TickerProvider vsync, bool? sceneShown})
    : sceneShown = sceneShown ?? kGrowthSceneShown {
    _ticker = vsync.createTicker(_onTick);
  }

  /// Показывать ли сцену у настоящих игроков (`kGrowthSceneShown`). Тесты
  /// подставляют своё.
  final bool sceneShown;

  late final Ticker _ticker;
  Duration _last = Duration.zero;

  // --- Тайминги, с -------------------------------------------------------

  /// Длина одного перехода; на последнем здесь встаёт карточка.
  static const double stepLength = 3.0;

  /// «Уменьшить движение»: мягкая смена вида и карточка.
  static const double reducedLength = 0.5;

  /// Затемнение приходит за 0,3 с и столько же уходит.
  static const double dimTime = 0.3;

  /// Реакция в самом начале: «Удивление» (2,2 с) кончается ровно к радости
  /// — новая эмоция не обрывает прежнюю (обрыв возвращает её в покой
  /// скачком, `_TrialPainter._interrupt`).
  static const double reactAt = 0.05;

  /// Реакция, когда в начале сцены сменяется вид (затухание 0,3 с): после
  /// него. «Удивление» тогда кончится в 2,55 с — радость подождёт его
  /// ([faceLeft]).
  static const double reactAfterSwap = 0.35;

  /// Длина «Удивления» `emo_surprised` (132 кадра при 60 к/с).
  static const double surpriseLength = 2.2;

  /// Длина радости: «Радость» `emo_joy` и «Восторг» `emo_delight` — по 180
  /// кадров при 60 к/с; «Ура» лапками (`paw_cheer_both`) — 2,95 с. Пока
  /// сверх КП скрыто ([kOverKpShown], заказчик 11.12, `docs/over-kp.md`),
  /// радость — №2 «Смех» ([laughLength]). Она же — радость урока
  /// (`LessonJoy`).
  static const double joyLength = kOverKpShown ? 3.0 : laughLength;

  /// Длина «Смеха» `emo_laugh` — радость по КП (п. 4.8): 4,2 с у мальчика,
  /// 4,0 с у девочки — берём большую, чтобы новый клип сцены не оборвал её.
  static const double laughLength = 4.2;

  static const double glowFrom = 0.3;
  static const double glowFull = 1.0;
  static const double sparkFrom = 0.3;
  static const double sparkTo = 1.55;
  static const double sparkLife = 1.1;
  static const double trembleFrom = 0.45;
  static const double trembleTo = 1.4;
  static const double washFrom = 1.4;

  /// Вспышка — одна; под ней меняется вид.
  static const double flashAt = 1.7;
  static const double flashRise = 0.06;
  static const double flashFall = 0.35;
  static const double washTo = 2.2;
  static const double ringTime = 0.7;
  static const double confettiFrom = 1.75;
  static const double starsFrom = 1.85;

  /// Радость и облачко — сразу после «Удивления». Радость — только на
  /// последнем переходе: на промежуточных её 3 с не уместились бы до
  /// «Удивления» следующего перехода (оно оборвало бы её скачком).
  static const double joyAt = reactAt + surpriseLength;

  /// Два подскока девочки и малыша — через столько секунд после начала
  /// радости (обычно 2,3 и 2,66 с перехода).
  static const List<double> hopsAfterJoy = [0.05, 0.41];
  static const double hopTime = 0.3;

  /// Покачивание «первых шагов» (2 → 3) после «пружинки».
  static const double swayFrom = 1.85;
  static const double swayTime = 1.1;

  // --- Состояние ----------------------------------------------------------

  GrowthPhase get phase => _phase;
  GrowthPhase _phase = GrowthPhase.idle;

  /// Идёт сцена или открыта карточка: плитки эмоций и поглаживание ждут.
  bool get busy => _phase == GrowthPhase.playing || _phase == GrowthPhase.card;

  /// Что-то видно (вместе с уходом затемнения).
  bool get visible => _phase != GrowthPhase.idle;

  List<GrowthStep> get steps => _steps;
  List<GrowthStep> _steps = const [];
  int get index => _index;
  int _index = 0;

  /// Переход, который идёт сейчас (на карточке — последний).
  GrowthStep? get step => _steps.isEmpty ? null : _steps[_index];

  /// Время текущего перехода, с.
  double get t => _t;
  double _t = 0;
  double _outT = 0;

  /// Когда реакция первого перехода этого прогона ([reactAt] или
  /// [reactAfterSwap]).
  double _reactFirst = reactAt;

  /// Проверочный прогон (плитка «Подрос»): на сервер ничего не уходит.
  bool get test => _test;
  bool _test = false;

  /// «Уменьшить движение» в телефоне.
  bool get reduced => _reduced;
  bool _reduced = false;

  bool _skipped = false;
  double _skipT = 0;

  /// Номер прогона: сменился — кольца ухода сворачиваются.
  int get serial => _serial;
  int _serial = 0;

  /// Какую стадию показывать, пока идёт сцена: до вспышки — прежнюю, после
  /// — новую. `null` — сцены нет, вид как обычно.
  BearStage? get lookStage => _phase == GrowthPhase.idle ? null : _look;
  BearStage? _look;

  /// Радость с двумя подскоками (девочка и малыш); иначе — «Ура» лапками
  /// (пока сверх КП скрыто — без лапок, [kOverKpShown]).
  /// Задаёт экран перед стартом — по герою и виду после вспышки.
  bool Function(GrowthStep step) hops = (_) => true;

  bool _hopsNow = true;

  /// Когда (время перехода) началась радость; `null` — ещё не начиналась.
  /// От неё считаются подскоки.
  double? _joyT;

  /// Радость пора начинать, но мишка ещё доигрывает прежний клип сцены —
  /// начнётся, как только освободится ([faceLeft]).
  bool _joyOwed = false;

  /// Сколько секунд мишка на экране ещё играет клип, начатый сценой
  /// (сообщает экран — [faceStarted]). Пока клип идёт, новый клип сцены не
  /// начинается: новая эмоция поверх недоигранной вернула бы прежнюю в
  /// покой одним кадром (`_TrialPainter._interrupt`) — скачок мимики.
  /// Считается и между прогонами: плитка «Подрос», нажатая, пока доигрывает
  /// радость прошлой сцены, её не обрывает.
  double get faceLeft => _faceLeft;
  double _faceLeft = 0;

  /// Экран начал клип сцены длиной [seconds] (по кадрам рига).
  void faceStarted(double seconds) {
    _faceLeft = seconds;
    _startTicker();
  }

  /// Под вспышкой сменился вид: на экране новый экземпляр рига, у него
  /// никакой клип не идёт (прежний мишка с недоигранным клипом погас).
  void faceCleared() => _faceLeft = 0;

  /// Облачко «Смотри, я подрос!» уже сказано в этом прогоне.
  bool get phrased => _phrased;
  bool _phrased = false;

  /// Меняется, когда меняется устройство сцены (началась, сменился вид,
  /// карточка, конец) — не каждый кадр. По нему перестраивается комната;
  /// сами слои сцены слушают [GrowthDirector] каждый кадр.
  final ValueNotifier<int> revision = ValueNotifier(0);

  void _bump() => revision.value++;

  /// События для экрана: клипы, реплика, карточка, конец.
  void Function(GrowthEvent event, GrowthStep step)? onEvent;

  // --- Проверочная плитка «Подрос» ----------------------------------------

  int _testNext = 0;

  /// Какой переход сыграет плитка «Подрос» следующим.
  GrowthStep get nextTest => kGrowthTestCycle[_testNext];

  /// Плитка «Подрос»: следующий переход по кругу 1→2, 2→3, 3→4, 4→5. На
  /// сервер ничего не уходит. `false` — сцена уже идёт.
  ///
  /// [swapsLook] — на экране сейчас другой вид, чем «откуда» этого
  /// перехода (например, «ребёнок», а играем 1 → 2): в начале сцены виды
  /// сменяются затуханием 0,3 с, и реакция ждёт его конца
  /// ([reactAfterSwap]) — иначе её получил бы и гаснущий мишка (два
  /// наложенных лица).
  bool playTest({bool reduced = false, bool swapsLook = false}) {
    if (busy) return false;
    final next = nextTest;
    _testNext = (_testNext + 1) % kGrowthTestCycle.length;
    _play([next], test: true, reduced: reduced, swapsLook: swapsLook);
    return true;
  }

  // --- Настоящий рост с сервера -------------------------------------------

  final List<GrowthStep> _pending = [];

  /// До какой стадии настоящий рост уже показан (или идёт): тот же переход
  /// второй раз — от сервера и от проверки при входе — не повторяется.
  BearStage? _shownUpTo;

  /// Мишка подрос на сервере. Сцена выключена ([sceneShown], у настоящих
  /// игроков до «да» заказчика) — прежнее уведомление [toast], и всё. Иначе
  /// переходы встают в очередь: сыграют, когда экран позовёт
  /// [playPending] (мишка в игровой, не спит).
  void stageUp(BearStage from, BearStage to, {required VoidCallback toast}) {
    if (!sceneShown) {
      toast();
      return;
    }
    final shown = _shownUpTo?.riveValue ?? 0;
    for (final step in growthSteps(from, to)) {
      if (step.to.riveValue <= shown) continue;
      if (!_pending.contains(step)) _pending.add(step);
    }
    _pending.sort((a, b) => a.from.riveValue.compareTo(b.from.riveValue));
    notifyListeners();
  }

  /// Есть переходы, которые ещё не показаны.
  bool get hasPending => _pending.isNotEmpty;

  /// Сыграть очередь: пропущено 2–3 стадии — по очереди, одна общая
  /// карточка. `false` — нечего или сцена уже идёт.
  bool playPending({bool reduced = false}) {
    if (busy || _pending.isEmpty) return false;
    final steps = [..._pending];
    _pending.clear();
    _shownUpTo = steps.last.to;
    _play(steps, test: false, reduced: reduced);
    return true;
  }

  void _play(
    List<GrowthStep> steps, {
    required bool test,
    required bool reduced,
    bool swapsLook = false,
  }) {
    _reactFirst = swapsLook ? reactAfterSwap : reactAt;
    _steps = List.unmodifiable(steps);
    _index = 0;
    _t = 0;
    _outT = 0;
    _test = test;
    _reduced = reduced;
    _skipped = false;
    _skipT = 0;
    _phrased = false;
    _serial++;
    _phase = GrowthPhase.playing;
    // «Уменьшить движение» — сразу новый вид (смена затуханием 0,5 с).
    _look = reduced ? steps.last.to : steps.first.from;
    _prepareStep();
    _startTicker();
    _bump();
    _emit(GrowthEvent.begin);
    notifyListeners();
  }

  void _startTicker() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _emit(GrowthEvent event) {
    final current = step;
    if (current != null) onEvent?.call(event, current);
  }

  /// Новый переход: свои частицы и свой вид радости (радость и подскоки —
  /// только на последнем переходе).
  void _prepareStep() {
    _seed();
    _joyT = null;
    _joyOwed = false;
    final current = step;
    if (current != null) {
      _hopsNow = _index == _steps.length - 1 && hops(current);
    }
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = elapsed;
    // часы клипа сцены идут и на карточке, и после неё (см. [faceLeft])
    if (_faceLeft > 0) _faceLeft = math.max(0, _faceLeft - dt);
    switch (_phase) {
      case GrowthPhase.playing:
        _advance(dt);
      case GrowthPhase.card:
        _t += dt;
        if (_skipped) _skipT += dt;
        // радость ждала, пока мишка доиграет прежний клип
        _startOwedJoy();
        // конфетти и звёздочки договорили (после пропуска — свет погас),
        // клип сцены доигран — тикер отдыхает до закрытия
        final quiet = _skipped ? _skipT > 0.25 : _t > 4.2;
        if ((_reduced || quiet) && _faceLeft <= 0 && !_joyOwed) {
          _ticker.stop();
        }
      case GrowthPhase.closing:
        _outT += dt;
        if (_outT >= dimTime) {
          _phase = GrowthPhase.idle;
          _look = null;
          if (_faceLeft <= 0) _ticker.stop();
          _bump();
        }
      case GrowthPhase.idle:
        // рисовать нечего — только досчитать клип сцены
        if (_faceLeft <= 0) _ticker.stop();
        return;
    }
    notifyListeners();
  }

  void _advance(double dt) {
    final before = _t;
    _t += dt;
    bool crossed(double at) => before < at && _t >= at;
    if (_reduced) {
      if (_t >= reducedLength) _toCard();
      return;
    }
    final last = _index == _steps.length - 1;
    // Реакция — только если мишка свободен: доигрывает клип сцены (радость
    // прошлого прогона) — новую эмоцию поверх не начинаем, иначе скачок.
    final react = _index == 0 ? _reactFirst : reactAt;
    if (crossed(react) && _faceLeft <= 0) _emit(GrowthEvent.react);
    if (crossed(flashAt)) {
      _look = step!.to;
      _bump();
      _emit(GrowthEvent.look);
    }
    // Радость и облачко — один раз, на последнем переходе. На промежуточных
    // радости нет: её 3 с не уместились бы до «Удивления» следующего
    // перехода (0,05 с), и оно оборвало бы её скачком. Мишка там после
    // «Удивления» 0,8 с стоит в покое. Радость начинается, когда мишка
    // доиграл «Удивление» (по его часам — кадр-другой после 2,25 с).
    if (crossed(joyAt) && last) {
      _joyOwed = true;
      _phrased = true;
      _bump();
      _emit(GrowthEvent.phrase);
    }
    _startOwedJoy();
    if (_t >= stepLength) {
      if (_index == _steps.length - 1) {
        _toCard();
      } else {
        _index++;
        _t = 0;
        _prepareStep();
        _emit(GrowthEvent.begin);
      }
    }
  }

  /// Радость пора начинать — как только мишка свободен (обычно сразу: в
  /// 2,25 с «Удивление» как раз доиграно).
  void _startOwedJoy() {
    if (!_joyOwed || _faceLeft > 0 || _skipped) return;
    _joyOwed = false;
    _joyT = _t;
    _emit(GrowthEvent.joy);
  }

  void _toCard() {
    _phase = GrowthPhase.card;
    _look = _steps.last.to;
    _bump();
    _emit(GrowthEvent.card);
  }

  /// Касание во время сцены — пропустить; на карточке (мимо неё) — закрыть.
  void tap() {
    switch (_phase) {
      case GrowthPhase.playing:
        skip();
      case GrowthPhase.card:
        close();
      case GrowthPhase.idle || GrowthPhase.closing:
        break;
    }
  }

  /// Пропустить сцену: сразу новый вид и карточка; свет и частицы гаснут
  /// за 0,2 с, мишка — в покой.
  void skip() {
    if (_phase != GrowthPhase.playing) return;
    _index = _steps.length - 1;
    _skipped = true;
    _skipT = 0;
    _joyOwed = false;
    _emit(GrowthEvent.skipped);
    _toCard();
    _startTicker();
    notifyListeners();
  }

  /// Закрыть карточку: затемнение уходит за 0,3 с.
  void close() {
    if (_phase != GrowthPhase.card) return;
    _phase = GrowthPhase.closing;
    _outT = 0;
    _joyOwed = false;
    _bump();
    _emit(GrowthEvent.finished);
    _startTicker();
    notifyListeners();
  }

  /// Снять сцену сразу (ушли из игровой, уснул): без карточки.
  void abort() {
    if (_phase == GrowthPhase.idle) return;
    final finishing = busy;
    if (finishing) _emit(GrowthEvent.finished);
    _phase = GrowthPhase.idle;
    _look = null;
    // мишка игровой ушёл с экрана (или уснул) — его клип больше не в счёт
    _faceLeft = 0;
    _joyOwed = false;
    _ticker.stop();
    _bump();
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    revision.dispose();
    super.dispose();
  }

  // --- Числа для слоёв -----------------------------------------------------

  GrowthKind get _kind => step?.kind ?? GrowthKind.plain;

  /// Насколько гаснет всё, кроме затемнения, после пропуска.
  double get _fade => _skipped ? (1 - _skipT / 0.2).clamp(0.0, 1.0) : 1.0;

  bool get _animating =>
      !_reduced &&
      (_phase == GrowthPhase.playing ||
          (_phase == GrowthPhase.card && (!_skipped || _fade > 0)));

  /// Затемнение комнаты, 0…1 (1 — на треть темнее).
  double get dim => switch (_phase) {
    GrowthPhase.idle => 0,
    GrowthPhase.playing =>
      _index > 0 ? 1 : _ease(_t / (_reduced ? reducedLength : dimTime)),
    GrowthPhase.card => 1,
    GrowthPhase.closing => 1 - _ease(_outT / dimTime),
  };

  /// Сила тёплого света за мишкой.
  double get glow {
    if (!_animating) return 0;
    final strength = switch (_kind) {
      GrowthKind.wake => 0.65,
      GrowthKind.big => 1.25,
      _ => 1.0,
    };
    final t = _t;
    double v;
    if (t < glowFrom) {
      v = 0;
    } else if (t < glowFull) {
      v = _ease((t - glowFrom) / (glowFull - glowFrom));
    } else if (t < flashAt) {
      v = 1;
    } else {
      v = 1 - _ease((t - flashAt) / 0.7);
    }
    // мягко «дышит», без мигания
    v *= 0.92 + 0.08 * math.sin(2 * math.pi * 0.8 * t);
    return v * strength * _fade;
  }

  /// Заливка мишки светом, 0…1: растёт к вспышке, стекает после.
  double get wash {
    if (!_animating) return 0;
    final t = _t;
    double v;
    if (t < washFrom) {
      v = 0;
    } else if (t < flashAt) {
      v = _ease((t - washFrom) / (flashAt - washFrom));
    } else if (t < washTo) {
      v = 1 - _ease((t - flashAt) / (washTo - flashAt));
    } else {
      v = 0;
    }
    return v * (_kind == GrowthKind.wake ? 0.85 : 0.95) * _fade;
  }

  /// Вспышка, 0…1. Одна на переход: подъём 0,06 с, спад 0,35 с.
  double get flash {
    if (!_animating) return 0;
    final t = _t;
    double v;
    if (t < flashAt - flashRise || t > flashAt + flashFall) {
      v = 0;
    } else if (t <= flashAt) {
      v = (t - (flashAt - flashRise)) / flashRise;
    } else {
      v = 1 - _ease((t - flashAt) / flashFall);
    }
    final peak = switch (_kind) {
      GrowthKind.wake => 0.55,
      GrowthKind.big => 0.9,
      _ => 0.8,
    };
    return v.clamp(0.0, 1.0) * peak * _fade;
  }

  /// Кольцо от вспышки: 0…1 — сколько прошло, `null` — нет.
  double? get ring {
    if (!_animating) return null;
    final u = (_t - flashAt) / ringTime;
    return u < 0 || u > 1 ? null : u;
  }

  /// Масштаб мишки: чуть растёт к вспышке, потом «пружинка» к 1.
  /// ⚠ ждёт согласования: насовсем мишка не растёт ни на одном переходе,
  /// и на 4 → 5 тоже (ТЗ 4.2, вопрос 11 плана).
  double get scale {
    if (!_animating) return 1;
    final grow = switch (_kind) {
      GrowthKind.wake => 0.04,
      GrowthKind.big => 0.06,
      _ => 0.05,
    };
    final t = _t;
    double s;
    if (t < washFrom) {
      s = 1;
    } else if (t < flashAt) {
      s = 1 + grow * _ease((t - washFrom) / (flashAt - washFrom));
    } else {
      final u = t - flashAt;
      s = 1 + grow * math.exp(-5.5 * u) * math.cos(2 * math.pi * 2.0 * u);
    }
    return 1 + (s - 1) * _fade;
  }

  /// Рост на экране меняется с [sizeFrom] по [sizeTo] (с, время перехода):
  /// начинается под заливкой светом и кончается, когда свет стёк, —
  /// вспышка посередине, скачка нет (заказчик 08.12: мальчик растёт по
  /// стадиям, 3 → 4 и 4 → 5 — плавно вокруг стоп).
  static const double sizeFrom = washFrom;
  static const double sizeTo = washTo;

  /// Доля пути от роста стадии «откуда» к росту стадии «куда» текущего
  /// перехода, 0…1 (сам рост «ребёнка» по стадиям — `grownBearScale`;
  /// считает экран). Сцены нет, карточка, пропуск — 1 (уже новый рост);
  /// «уменьшить движение» — за [reducedLength], как смена вида.
  double get sizeProgress {
    if (_phase != GrowthPhase.playing) return 1;
    if (_reduced) return _ease(_t / reducedLength);
    return _ease((_t - sizeFrom) / (sizeTo - sizeFrom));
  }

  /// Сдвиг мишки в долях его роста: мелкая дрожь и подскоки.
  Offset get shift {
    if (!_animating) return Offset.zero;
    final t = _t;
    var dx = 0.0;
    if (t > trembleFrom && t < trembleTo) {
      final env =
          _smooth((t - trembleFrom) / 0.25) * (1 - _smooth((t - 1.3) / 0.1));
      dx = 0.0035 * math.sin(2 * math.pi * 10 * t) * env;
    }
    var dy = 0.0;
    final joyT = _joyT;
    if (_hopsNow && joyT != null) {
      final height = _kind == GrowthKind.wake ? 0.022 : 0.035;
      for (final at in hopsAfterJoy) {
        final u = (t - joyT - at) / hopTime;
        if (u > 0 && u < 1) dy -= height * math.sin(math.pi * u);
      }
    }
    return Offset(dx, dy) * _fade;
  }

  /// Наклон, рад: покачивание «первых шагов» (2 → 3).
  double get tilt {
    if (!_animating || _kind != GrowthKind.stand) return 0;
    final u = _t - swayFrom;
    if (u <= 0 || u >= swayTime) return 0;
    return 0.045 *
        math.sin(2 * math.pi * 1.3 * u) *
        math.exp(-1.8 * u) *
        (1 - _smooth((u - swayTime + 0.2) / 0.2)) *
        _fade;
  }

  /// Искорки, конфетти и звёздочки текущего перехода (зерно — номер
  /// прогона и перехода: один и тот же прогон повторяется точно).
  List<_Spark> _sparks = const [];
  List<_Bit> _confetti = const [];
  List<_Star> _stars = const [];

  void _seed() {
    final dice = math.Random(_serial * 31 + _index);
    final big = _kind == GrowthKind.big;
    final sparkCount = switch (_kind) {
      GrowthKind.wake => 20,
      GrowthKind.big => 40,
      _ => 28,
    };
    _sparks = [
      for (var i = 0; i < sparkCount; i++)
        _Spark(
          born: sparkFrom + (sparkTo - sparkFrom) * i / sparkCount,
          angle: dice.nextDouble() * 2 * math.pi,
          radius: 0.75 + dice.nextDouble() * 0.5,
          size: 0.6 + dice.nextDouble() * 0.7,
          gold: dice.nextBool(),
        ),
    ];
    _confetti = [
      for (var i = 0; i < (big ? 84 : 44); i++)
        _Bit(
          delay: big && i >= 42 ? 0.6 + dice.nextDouble() * 0.15 : 0,
          angle: -math.pi / 2 + (dice.nextDouble() - 0.5) * math.pi * 1.25,
          speed: 0.9 + dice.nextDouble() * 0.8,
          spin: (dice.nextDouble() - 0.5) * 14,
          wobble: dice.nextDouble() * 2 * math.pi,
          color: _confettiColors[dice.nextInt(_confettiColors.length)],
          long: 0.7 + dice.nextDouble() * 0.6,
        ),
    ];
    _stars = [
      for (var i = 0; i < (big ? 14 : 8); i++)
        _Star(
          x: (dice.nextDouble() - 0.5) * 1.7,
          y: 0.05 + dice.nextDouble() * 0.8,
          size: 0.6 + dice.nextDouble() * 0.6,
          delay: dice.nextDouble() * 0.5,
        ),
    ];
  }
}

const List<Color> _confettiColors = [
  Color(0xFFF6A5C0),
  Color(0xFFFFD166),
  Color(0xFF8EC5FF),
  Color(0xFFFF9F80),
  Color(0xFFC3A6FF),
  Color(0xFF9BE3C3),
];

/// Тёплый белый: свет, заливка и вспышка (чисто белого нет).
const Color _warmWhite = Color(0xFFFFF5DC);
const Color _gold = Color(0xFFFFD27A);
const Color _peach = Color(0xFFFFB98A);

class _Spark {
  const _Spark({
    required this.born,
    required this.angle,
    required this.radius,
    required this.size,
    required this.gold,
  });

  final double born;
  final double angle;
  final double radius;
  final double size;
  final bool gold;
}

class _Bit {
  const _Bit({
    required this.delay,
    required this.angle,
    required this.speed,
    required this.spin,
    required this.wobble,
    required this.color,
    required this.long,
  });

  final double delay;
  final double angle;
  final double speed;
  final double spin;
  final double wobble;
  final Color color;
  final double long;
}

class _Star {
  const _Star({
    required this.x,
    required this.y,
    required this.size,
    required this.delay,
  });

  final double x;
  final double y;
  final double size;
  final double delay;
}

double _ease(double u) => Curves.easeInOut.transform(u.clamp(0.0, 1.0));

double _smooth(double u) {
  final x = u.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

// --- Свет за мишкой -----------------------------------------------------------

/// Тёплый свет за мишкой — кладётся под слой мишки. [box] — где мишка на
/// сцене (видимая фигура, приблизительно).
class GrowthGlowLayer extends StatelessWidget {
  const GrowthGlowLayer({super.key, required this.director, required this.box});

  final GrowthDirector director;
  final Rect box;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _GlowPainter(director, box),
        size: Size.infinite,
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.d, this.box) : super(repaint: d);

  final GrowthDirector d;
  final Rect box;

  @override
  void paint(Canvas canvas, Size size) {
    final g = d.glow;
    if (g <= 0.001) return;
    final c = box.center.translate(0, -0.04 * box.height);
    final r = 0.66 * box.height;
    final a = g.clamp(0.0, 1.25);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          [
            _warmWhite.withValues(alpha: (0.75 * a).clamp(0.0, 1.0)),
            _gold.withValues(alpha: (0.5 * a).clamp(0.0, 1.0)),
            _peach.withValues(alpha: (0.18 * a).clamp(0.0, 1.0)),
            _peach.withValues(alpha: 0),
          ],
          const [0, 0.35, 0.7, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.box != box || old.d != d;
}

// --- Сам мишка ------------------------------------------------------------------

/// Слой мишки в сцене роста: дрожь, рост к вспышке, «пружинка», подскоки и
/// покачивание — преобразованием всего слоя вокруг стоп ([pivot]). Обёртка
/// стоит всегда (вне сцены — пустое преобразование): мишка не
/// пересоздаётся, когда сцена начинается и кончается.
class GrowthBearMotion extends StatelessWidget {
  const GrowthBearMotion({
    super.key,
    required this.director,
    required this.pivot,
    required this.height,
    this.resize,
    required this.child,
  });

  final GrowthDirector director;

  /// Стопы мишка на сцене.
  final Offset pivot;

  /// Рост мишка, пикселей: в его долях считаются дрожь и подскоки.
  final double height;

  /// Плавная смена роста «ребёнка» (заказчик 08.12, мальчик растёт по
  /// стадиям): [from] и [to] — доли роста стадий «откуда» и «куда»
  /// перехода, [box] — доля, по которой сейчас стоит коробка мишка (до
  /// вспышки — «откуда», после — «куда»). Слой дотягивается до
  /// `lerp(from, to, sizeProgress)` вокруг стоп — на вспышке, когда
  /// коробка меняется, произведение не прыгает. `null` — рост не меняется
  /// (малыш, девочка, вне сцены).
  final ({double from, double to, double box})? resize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: director,
      child: child,
      builder: (context, child) {
        var s = director.scale;
        final r = resize;
        if (r != null && r.box > 0) {
          s *= ui.lerpDouble(r.from, r.to, director.sizeProgress)! / r.box;
        }
        final shift = director.shift * height;
        final tilt = director.tilt;
        final m = Matrix4.identity()
          ..translateByDouble(pivot.dx + shift.dx, pivot.dy + shift.dy, 0, 1)
          ..rotateZ(tilt)
          ..scaleByDouble(s, s, 1, 1)
          ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1);
        return Transform(transform: m, child: child);
      },
    );
  }
}

// --- Всё поверх комнаты -------------------------------------------------------

/// Затемнение, искорки, заливка, вспышка, кольцо, конфетти, звёздочки и
/// карточка. Лежит над комнатой и мишкой, но под лентой эмоций и лапой (их
/// не закрывает ничто). Пока сцена идёт, ловит касания: пропустить; на
/// карточке касание мимо неё закрывает её.
class GrowthOverlay extends StatelessWidget {
  const GrowthOverlay({
    super.key,
    required this.director,
    required this.box,
    required this.cardBottom,
    required this.cardTop,
    this.card,
    this.bubble,
  });

  final GrowthDirector director;

  /// Где мишка на сцене (видимая фигура, приблизительно).
  final Rect box;

  /// Низ карточки над краем сцены — над лентой эмоций.
  final double cardBottom;

  /// Выше этой линии карточка не поднимается (шапка и кольца).
  final double cardTop;

  /// Карточка ([GrowthCard]); показывается с фазы [GrowthPhase.card].
  final Widget? card;

  /// Облачко «Смотри, я подрос!» (уже на своём месте, `Positioned`) — над
  /// затемнением; место то же, что у обычного облачка: слева от мишки на
  /// уровне головы, не над ней. Появляется с репликой
  /// ([GrowthDirector.phrased]).
  final Widget? bubble;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: director,
      builder: (context, _) {
        final phase = director.phase;
        if (phase == GrowthPhase.idle) return const SizedBox.shrink();
        final cardShown =
            phase == GrowthPhase.card || phase == GrowthPhase.closing;
        return Stack(
          key: const ValueKey('growth-overlay'),
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _DimPainter(director, box)),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _FxPainter(director, box)),
              ),
            ),
            if (director.busy)
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('growth-catcher'),
                  behavior: HitTestBehavior.opaque,
                  onTap: director.tap,
                ),
              ),
            if (director.phrased && bubble != null) bubble!,
            if (cardShown && card != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: cardBottom,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 340,
                      maxHeight: math.max(160, _available(context)),
                    ),
                    child: IgnorePointer(
                      ignoring: phase == GrowthPhase.closing,
                      child: AnimatedOpacity(
                        opacity: phase == GrowthPhase.closing ? 0 : 1,
                        duration: const Duration(milliseconds: 250),
                        child: _CardPop(
                          key: ValueKey('growth-card-${director.serial}'),
                          reduced: director.reduced,
                          child: card!,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  double _available(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return height - cardBottom - cardTop;
  }
}

/// Карточка появляется с пружинкой (с «уменьшить движение» — только
/// проявляется).
class _CardPop extends StatelessWidget {
  const _CardPop({super.key, required this.reduced, required this.child});

  final bool reduced;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: reduced ? 250 : 360),
      builder: (context, v, child) {
        final pop = reduced ? 1.0 : Curves.easeOutBack.transform(v);
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - pop)),
            child: Transform.scale(scale: 0.9 + 0.1 * pop, child: child),
          ),
        );
      },
      child: FittedBox(fit: BoxFit.scaleDown, child: child),
    );
  }
}

/// Комната темнеет на треть; мишка — в мягком окне света.
class _DimPainter extends CustomPainter {
  _DimPainter(this.d, this.box) : super(repaint: d);

  final GrowthDirector d;
  final Rect box;

  static const Color _shade = Color(0xFF1E140C);

  @override
  void paint(Canvas canvas, Size size) {
    final v = d.dim;
    if (v <= 0.001) return;
    final alpha = 0.36 * v;
    final c = box.center;
    final rx = math.max(box.width * 0.95, 1.0);
    final ry = math.max(box.height * 0.66, 1.0);
    // окно — эллипс: круговой градиент, сжатый по высоте вокруг мишки
    final m = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(1, ry / rx, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          rx,
          [
            _shade.withValues(alpha: 0),
            _shade.withValues(alpha: alpha * 0.25),
            _shade.withValues(alpha: alpha),
          ],
          const [0.45, 0.75, 1],
          TileMode.clamp,
          Float64List.fromList(m.storage),
        ),
    );
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.box != box || old.d != d;
}

/// Искорки по спирали, заливка мишки, вспышка, кольцо, конфетти, звёздочки.
class _FxPainter extends CustomPainter {
  _FxPainter(this.d, this.box) : super(repaint: d);

  final GrowthDirector d;
  final Rect box;

  @override
  void paint(Canvas canvas, Size size) {
    final h = box.height;
    final c = box.center;
    final fade = d._fade;
    if (d._animating) {
      _sparks(canvas, h, fade);
      _wash(canvas, c);
      _ring(canvas, c, h);
      _confetti(canvas, c, h, size, fade);
      _stars(canvas, c, h, fade);
    }
    _flash(canvas, c, size);
  }

  void _sparks(Canvas canvas, double h, double fade) {
    final t = d.t;
    final cx = box.center.dx;
    final bottom = box.bottom - 0.08 * h;
    for (final s in d._sparks) {
      final age = t - s.born;
      if (age < 0 || age > GrowthDirector.sparkLife) continue;
      final p = age / GrowthDirector.sparkLife;
      // спираль вокруг мишки, снизу вверх
      final a = s.angle + 2 * math.pi * 1.3 * p;
      final r = 0.36 * box.width * s.radius * (1 - 0.35 * p);
      final x = cx + math.cos(a) * r;
      final y = bottom - p * 0.95 * h;
      final front = 0.6 + 0.4 * math.sin(a);
      final alpha = math.sin(math.pi * p) * front * fade;
      final size = 0.012 * h * s.size * (0.7 + 0.5 * front);
      _sparkle(
        canvas,
        Offset(x, y),
        size,
        (s.gold ? _gold : _warmWhite).withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
    }
  }

  /// Четырёхлучевая искорка с ореолом.
  void _sparkle(Canvas canvas, Offset p, double size, Color color) {
    canvas.drawCircle(
      p,
      size * 1.8,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size),
    );
    final path = Path()
      ..moveTo(p.dx, p.dy - size * 1.6)
      ..quadraticBezierTo(p.dx, p.dy, p.dx + size * 1.6, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + size * 1.6)
      ..quadraticBezierTo(p.dx, p.dy, p.dx - size * 1.6, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - size * 1.6)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _wash(Canvas canvas, Offset c) {
    final w = d.wash;
    if (w <= 0.001) return;
    final rx = math.max(box.width * 0.62, 1.0);
    final ry = math.max(box.height * 0.58, 1.0);
    final m = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(1, ry / rx, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    canvas.drawRect(
      Rect.fromCenter(center: c, width: rx * 2, height: ry * 2),
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          rx,
          [
            _warmWhite.withValues(alpha: 0.96 * w),
            _warmWhite.withValues(alpha: 0.88 * w),
            _warmWhite.withValues(alpha: 0),
          ],
          const [0, 0.62, 1],
          TileMode.clamp,
          Float64List.fromList(m.storage),
        ),
    );
  }

  void _flash(Canvas canvas, Offset c, Size size) {
    final f = d.flash;
    if (f <= 0.001) return;
    final far = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((p) => (p - c).distance).reduce(math.max);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          math.max(far, 1),
          [
            _warmWhite.withValues(alpha: f),
            _warmWhite.withValues(alpha: 0.7 * f),
            _warmWhite.withValues(alpha: 0.4 * f),
          ],
          const [0, 0.35, 1],
        ),
    );
  }

  void _ring(Canvas canvas, Offset c, double h) {
    void one(double? u, Color color, double reach) {
      if (u == null || u < 0 || u > 1) return;
      final e = Curves.easeOutCubic.transform(u);
      final alpha = math.pow(1 - u, 1.5).toDouble() * 0.9 * d._fade;
      canvas.drawCircle(
        c,
        h * (0.16 + reach * e),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.03 * (1 - u) + 1.5
          ..color = color.withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
    }

    one(d.ring, _warmWhite, 0.85);
    // на 4 → 5 — второе кольцо, золотое, чуть позже (это не вспышка)
    if (d.step?.kind == GrowthKind.big) {
      final u = (d.t - GrowthDirector.flashAt - 0.14) / 0.9;
      one(u, _gold, 1.05);
    }
  }

  void _confetti(Canvas canvas, Offset c, double h, Size size, double fade) {
    final t = d.t - GrowthDirector.confettiFrom;
    if (t <= 0) return;
    final gravity = 1.7 * h;
    final from = c.translate(0, -0.12 * h);
    for (final b in d._confetti) {
      final a = t - b.delay;
      if (a <= 0 || a > 1.8) continue;
      final v = b.speed * h;
      final x =
          from.dx +
          math.cos(b.angle) * v * a * 0.9 +
          math.sin(a * 6 + b.wobble) * 0.02 * h;
      final y =
          (b.delay > 0 ? box.top - 0.1 * h : from.dy) +
          math.sin(b.angle) * v * a +
          0.5 * gravity * a * a;
      if (y > size.height + 20) continue;
      final alpha = (a < 1.2 ? 1.0 : 1 - (a - 1.2) / 0.6) * fade;
      final w = 0.02 * h * b.long;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(b.spin * a)
        // переворот листика — ширина «дышит»
        ..scale(math.cos(a * 7 + b.wobble).abs() * 0.7 + 0.3, 1);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.5),
          Radius.circular(w * 0.15),
        ),
        Paint()..color = b.color.withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
      canvas.restore();
    }
  }

  void _stars(Canvas canvas, Offset c, double h, double fade) {
    for (final s in d._stars) {
      final u = (d.t - GrowthDirector.starsFrom - s.delay) / 0.75;
      if (u <= 0 || u >= 1) continue;
      final k = math.sin(math.pi * u);
      final p = Offset(c.dx + s.x * box.width * 0.6, box.top + s.y * h);
      _sparkle(
        canvas,
        p,
        0.016 * h * s.size * (0.4 + 0.6 * k),
        _gold.withValues(alpha: (k * fade).clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(_FxPainter old) => old.box != box || old.d != d;
}

// --- Карточка -------------------------------------------------------------------

/// Карточка после роста: новая стадия, что открылось (таблица ТЗ, раздел 5),
/// рост в сантиметрах, монеты — только если их прислал сервер, «Поделиться»
/// и «Ура!». Пропущено несколько стадий — одна общая карточка: последняя
/// стадия и всё, что открылось по пути.
class GrowthCard extends StatelessWidget {
  const GrowthCard({
    super.key,
    required this.name,
    required this.girl,
    this.girlStage = false,
    required this.steps,
    this.heightCm,
    this.coins,
    this.onShare,
    required this.onHooray,
  });

  final String name;

  /// Глагол по имени: «Тедди подросла!» ([girlVerb]).
  final bool girl;

  /// Девочка — стадия в женском роде, «Подрастающая» (U-14), при любом
  /// имени.
  final bool girlStage;
  final List<GrowthStep> steps;

  /// Рост на новой стадии (с сервера, КП 2.2); `null` — строки нет.
  final double? heightCm;

  /// Монеты за переходы (`game_config.stage_rewards`); `null` — строки нет.
  final int? coins;
  final VoidCallback? onShare;
  final VoidCallback onHooray;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stage = steps.last.to;
    final opened = [for (final step in steps) ...stageUnlocks(l10n, step.to)];
    const ink = AppColors.textPrimary;
    return SizedBox(
      key: const ValueKey('growth-card'),
      width: 320,
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.growthCardKicker,
              textAlign: TextAlign.center,
              style: glassText(13, 800, color: AppColors.sageDark),
            ),
            const SizedBox(height: 2),
            Text(
              stageTitle(l10n, stage, girl: girlStage),
              textAlign: TextAlign.center,
              style: glassText(25, 900, color: ink),
            ),
            const SizedBox(height: 2),
            Text(
              girl
                  ? l10n.growthCardTitleGirl(name)
                  : l10n.growthCardTitleBoy(name),
              textAlign: TextAlign.center,
              style: glassText(15, 700, color: ink.withValues(alpha: 0.8)),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: glassTile(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.growthCardOpened,
                    style: glassText(
                      13,
                      800,
                      color: ink.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final line in opened)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2, right: 6),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 15,
                              color: Color(0xFFE0A93B),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              line,
                              style: glassText(15, 700, color: ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (heightCm != null || coins != null) const SizedBox(height: 10),
            if (heightCm case final cm?)
              _InfoLine(
                icon: Icons.straighten_rounded,
                text: l10n.growthCardHeight(formatCm(context, cm)),
              ),
            if (coins case final c?)
              _InfoLine(
                icon: Icons.monetization_on_rounded,
                iconColor: AppColors.coin,
                text: l10n.growthCardCoins(c),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (onShare != null) ...[
                  Expanded(
                    child: GlassButton(
                      key: const ValueKey('growth-share'),
                      label: l10n.shareAction,
                      icon: Icons.ios_share_rounded,
                      onPressed: onShare,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: GlassButton(
                    key: const ValueKey('growth-hooray'),
                    label: l10n.growthCardHooray,
                    primary: true,
                    onPressed: onHooray,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.iconColor});

  final IconData icon;
  final String text;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: iconColor ?? AppColors.textSecondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: glassText(15, 800, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
