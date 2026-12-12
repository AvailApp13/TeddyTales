import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'bear_action.dart';
import 'bear_initiative.dart';
import 'bear_phrases.dart';
import 'bear_rig_sink.dart';
import 'bear_rig_spec.dart';
import 'bear_state.dart';
import 'bear_stats.dart';
import 'bear_trait_tracker.dart';

/// Контроллер мишки — единственная точка, через которую игровая логика
/// приложения общается с персонажем.
///
/// Держит состояние ([BearState]) и переводит действия пользователя в команды
/// рига по контракту раздела 8.1 ТЗ аниматора. Прямых ссылок на узлы рига не
/// хранит: State Machine сама решает, что двигать, — приложение только
/// выставляет входы.
///
/// Про Rive контроллер не знает: риг спрятан за [BearRigSink], поэтому логика
/// тестируется без нативных библиотек.
class BearController extends ChangeNotifier {
  BearController({
    BearState initialState = const BearState(),
    BearDecayConfig decay = const BearDecayConfig(),
    BearTraitTracker? traitTracker,
    this.initiativePolicy = const BearInitiativePolicy(),
    this.autoTrait = true,
    double? pinnedFood,
    Random? random,
  }) : _state = _pin(initialState, pinnedFood),
       _pinnedFood = pinnedFood,
       _pinnedFoodInitial = pinnedFood,
       _decay = decay,
       traitTracker = traitTracker ?? BearTraitTracker(),
       _random = random ?? Random();

  /// Накопитель действий, из которых формируется характер (КП 7.3).
  final BearTraitTracker traitTracker;

  /// Правило пузыря инициативы (КП 3.4).
  final BearInitiativePolicy initiativePolicy;

  /// Применять ли характер, посчитанный из действий, автоматически.
  ///
  /// Выключить, если характер приходит с сервера и клиент только показывает
  /// результат.
  final bool autoTrait;

  /// Кому сообщать о совершённом действии.
  ///
  /// Через него прогресс уезжает на сервер (КП 1.4). Точка выбрана не
  /// случайно: действия зовут из четырёх мест — с главного экрана, тапом по
  /// мишке, из панели отладки и из игровой логики, — а [recordAction]
  /// проходят все до единого. Подписка на контроллер ловит их разом, тогда
  /// как обвешивать вызовы по одному значит однажды забыть вызов.
  void Function(BearAction action)? onAction;

  BearState _state;
  BearDecayConfig _decay;
  BearRigSink? _rig;
  Timer? _decayTimer;

  /// Момент последнего тика. Время берётся из `package:clock`, а не из
  /// `DateTime.now()`/`Stopwatch`: так decay-таймер прокручивается в тестах
  /// через `fakeAsync`.
  ///
  /// Отдельно: по КП 1.5 игровое время серверное — перевод часов на телефоне
  /// не должен ускорять игру. Локальный таймер годится только для сессии;
  /// отыгрыш «сколько прошло, пока приложение было закрыто» обязан считаться
  /// на сервере.
  DateTime? _lastTickAt;

  final Random _random;

  BearState get state => _state;
  BearCareStats get stats => _state.stats;
  BearDecayConfig get decay => _decay;

  bool get isRigAttached => _rig != null;
  bool get isDecayRunning => _decayTimer != null;

  /// Что питомец хочет предложить прямо сейчас, или `null`, если поводов нет
  /// (КП 3.4). Как часто показывать пузырь — [initiativeCooldown].
  BearInitiative? get initiative => initiativePolicy.propose(_state);

  /// Пауза между пузырями инициативы — зависит от характера (КП 7.4).
  Duration get initiativeCooldown => initiativePolicy.cooldownFor(_state.trait);

  // --- Связь с ригом ------------------------------------------------------

  /// Подключает риг и сразу заливает в него текущее состояние, чтобы мишка не
  /// появился со значениями по умолчанию из редактора.
  void attachRig(BearRigSink rig) {
    _rig = rig;
    rig.applyState(_state);
  }

  /// Отключает риг. Владение приёмником остаётся за вызывающей стороной.
  void detachRig() => _rig = null;

  // --- Действия ухода (КП 6.4) --------------------------------------------

  /// Покормить. Раздел 7.2: `act_eat`, два варианта (7.6).
  void feedBear({double amount = 35}) {
    // закрепление опущено проверочной панелью — еда его поднимает обратно
    final pin = _pinnedFood;
    final initial = _pinnedFoodInitial;
    if (pin != null && initial != null && pin < initial) {
      _pinnedFood = min(initial, pin + amount);
    }
    _update(_state.copyWith(stats: stats.copyWith(food: stats.food + amount)));
    _fire(BearRigSpec.trgEat, varied: true);
    recordAction(BearAction.feed);
  }

  /// Сервер не засчитал еду — мишка сыт (`TT409`, «Я сыт!»): «Еда» на
  /// телефоне — без того, что прибавило кормление ([amount] — сколько
  /// прибавилось на самом деле). Без анимаций и поводов для реплик.
  void takeBackFood(double amount) {
    if (amount <= 0) return;
    _update(
      _state.copyWith(
        stats: stats.copyWith(food: max(0.0, stats.food - amount)),
      ),
    );
  }

  /// Умыть. `act_wash`, стадии 2–5. У новорождённого этим же уходом
  /// засчитывается смена подгузника (`BathBaby`, главный экран): гигиена,
  /// монеты ухода и задание дня — по серверной механике
  /// `record_care('wash')`, отдельного ухода на сервере нет.
  void washBear({double amount = 40}) {
    _update(
      _state.copyWith(stats: stats.copyWith(hygiene: stats.hygiene + amount)),
    );
    _fire(BearRigSpec.trgWash);
    recordAction(BearAction.wash);
  }

  /// Уложить спать. `act_sleep` — укладывается и засыпает (фаза сна зациклена).
  void putToSleep({double amount = 50}) {
    _update(
      _state.copyWith(
        stats: stats.copyWith(sleep: stats.sleep + amount),
        isWalking: false,
      ),
    );
    _fire(BearRigSpec.trgSleep);
    recordAction(BearAction.sleep);
  }

  /// Разбудить. `act_wake`.
  void wakeBear() {
    _fire(BearRigSpec.trgWake);
    recordAction(BearAction.wake);
  }

  /// Поиграть. `act_play`, стадии 2–5.
  void playWithBear({double amount = 30}) {
    _update(_state.copyWith(stats: stats.copyWith(play: stats.play + amount)));
    _fire(BearRigSpec.trgPlay);
    recordAction(BearAction.play);
  }

  /// Погладить — касание экрана. `act_pet`, два варианта (7.6).
  void petBear({double amount = 20}) {
    _update(_state.copyWith(stats: stats.copyWith(love: stats.love + amount)));
    _fire(BearRigSpec.trgPet, varied: true);
    recordAction(BearAction.pet);
  }

  // --- Эмоциональные акценты (раздел 7.7, КП 4.8) -------------------------

  /// «Обрадуйся» — уровень обучения пройден (`GameState.completeLevel`, КП
  /// 9.3). На главном экране — №2 «Смех» видимого мишки (`BearAccentSink`,
  /// 12.12).
  void showHappy() => _fire(BearRigSpec.trgEmoHappy);

  /// «Огорчись» — игра не подаёт нигде; видимому мишке не передаётся.
  void showSad() => _fire(BearRigSpec.trgEmoSad);

  /// «Удивись» — на главном экране №3 «Удивление» видимого мишки
  /// (`BearAccentSink`, 12.12). ⚠ Игра пока не подаёт его ни по какому
  /// событию: «Удивление» сцены роста и кухни («приготовил сам») мишка
  /// играет сам.
  void showSurprise() => _fire(BearRigSpec.trgEmoSurprise);

  /// «Прояви любовь» — игра не подаёт нигде; видимому мишке не передаётся.
  void showLove() => _fire(BearRigSpec.trgEmoLove);

  // --- Стадии роста -------------------------------------------------------

  /// Переводит мишку на следующую стадию.
  ///
  /// По разделу 8.2 ТЗ аниматора смена стадии идёт только через
  /// `trg_stage_up`, никогда мгновенно: сначала триггер, и лишь потом новое
  /// значение `stage`, иначе State Machine перескочит переход взросления.
  ///
  /// Когда именно взрослеть — решает сервер (КП 5.6, 5.7: скорость роста
  /// зависит от общего ухода и настраивается с панели). Контроллер только
  /// исполняет.
  ///
  /// Возвращает `false`, если мишка уже взрослый.
  bool growUp() {
    final next = _state.stage.next;
    if (next == null) return false;

    _fire(BearRigSpec.trgStageUp);
    _update(_state.copyWith(stage: next));
    _cue(BearPhraseContext.stageUp);
    return true;
  }

  // --- Повод для реплики (КП 13.3) ----------------------------------------

  /// Последнее событие, о котором мишка может сказать в пузыре.
  BearPhraseCue? get phraseCue => _phraseCue;
  BearPhraseCue? _phraseCue;
  int _cueSerial = 0;

  void _cue(BearPhraseContext context) {
    _phraseCue = BearPhraseCue(context, ++_cueSerial, clock.now());
    notifyListeners();
  }

  /// Повод для облачка без действия и без сервера: сцена роста говорит
  /// «Смотри, я подрос!» в свою минуту (ТЗ 5.6, макет 05.12).
  void say(BearPhraseContext context) => _cue(context);

  // --- Прямая установка (загрузка сохранения, дев-панель, гардероб) --------

  void setStats(BearCareStats stats) => _update(_state.copyWith(stats: stats));

  void setStage(BearStage stage) => _update(_state.copyWith(stage: stage));

  void setTrait(BearTrait trait) => _update(_state.copyWith(trait: trait));

  void setSkin(BearSkin skin) => _update(_state.copyWith(skin: skin));

  /// Смена образа из гардероба (КП 10.6) — слоты независимы.
  void setOutfit(BearOutfit outfit) => _update(_state.copyWith(outfit: outfit));

  /// Включает или выключает цикл ходьбы. Для новорождённого игнорируется.
  void setWalking(bool value) => _update(_state.copyWith(isWalking: value));

  /// Заменяет состояние целиком — например, при загрузке прогресса с сервера
  /// (КП 1.4).
  void restoreState(BearState state) => _update(state);

  // --- Формирование характера (КП 7.3) ------------------------------------

  /// Записывает действие в историю, из которой считается характер.
  ///
  /// Действия ухода контроллер записывает сам. Снаружи метод нужен модулям,
  /// которые тоже влияют на характер, но живут отдельно: обучение (КП 9),
  /// гардероб (10.6), редактор комнаты (10.7).
  ///
  /// При [autoTrait] характер применяется сразу, как только накопится
  /// достаточно данных.
  void recordAction(BearAction action, {DateTime? at}) {
    traitTracker.record(action, at: at);
    onAction?.call(action);

    final said = BearPhraseCue.afterAction(action);
    if (said != null) _cue(said);

    if (!autoTrait) return;

    final resolved = traitTracker.resolve();
    if (resolved != null) _update(_state.copyWith(trait: resolved));
  }

  // --- Затухание показателей ----------------------------------------------

  /// Запускает локальное затухание с шагом [interval].
  ///
  /// Ничего не делает при [BearDecayConfig.disabled].
  void startDecay({Duration interval = const Duration(seconds: 1)}) {
    if (!_decay.isEnabled || _decayTimer != null) return;
    _lastTickAt = clock.now();
    _decayTimer = Timer.periodic(interval, (_) {
      final now = clock.now();
      final last = _lastTickAt ?? now;
      _lastTickAt = now;
      tick(now.difference(last));
    });
  }

  void stopDecay() {
    _decayTimer?.cancel();
    _decayTimer = null;
    _lastTickAt = null;
  }

  /// Применяет затухание за [elapsed]. Отделено от таймера, чтобы decay можно
  /// было прогонять в тестах без ожидания реального времени.
  void tick(Duration elapsed) =>
      _update(_state.copyWith(stats: _decay.apply(stats, elapsed)));

  void setDecayConfig(BearDecayConfig config) {
    _decay = config;
    if (!config.isEnabled) stopDecay();
  }

  // --- Внутреннее ---------------------------------------------------------

  /// Дёргает триггер. При [varied] заранее выбирает случайный вариант
  /// анимации — раздел 7.6: повторное действие не должно выглядеть одинаково.
  void _fire(String trigger, {bool varied = false}) {
    _rig?.fireTrigger(trigger, variant: varied ? _random.nextInt(2) : null);
  }

  /// На чём закреплён показатель «Еда»; `null` — живой. Приложение
  /// передаёт сюда [kTestFood] на время испытаний: тогда ни кормление, ни
  /// время, ни сервер показатель не двигают. Проверочная панель
  /// показателей ([nudgeStats]) опускает закрепление, кормление поднимает
  /// его обратно — не выше исходного.
  double? _pinnedFood;
  final double? _pinnedFoodInitial;

  double? get pinnedFood => _pinnedFood;

  /// ⚠ Проверка живого мишки (заказчик 27.09): сдвинуть показатели на
  /// месте, минуя сервер и закрепление. Снять перед публикацией вместе с
  /// панелью `StatsTestPanel`.
  void nudgeStats({
    double food = 0,
    double sleep = 0,
    double hygiene = 0,
    double play = 0,
  }) {
    double clamp(double v) => v.clamp(0.0, 100.0);
    final pin = _pinnedFood;
    if (pin != null && food != 0) {
      final initial = _pinnedFoodInitial ?? 100;
      _pinnedFood = food > 0 ? initial : clamp(pin + food);
    }
    _update(
      _state.copyWith(
        stats: stats.copyWith(
          food: clamp(stats.food + food),
          sleep: clamp(stats.sleep + sleep),
          hygiene: clamp(stats.hygiene + hygiene),
          play: clamp(stats.play + play),
        ),
      ),
    );
  }

  static BearState _pin(BearState state, double? food) {
    if (food == null || state.stats.food == food) return state;
    return state.copyWith(stats: state.stats.copyWith(food: food));
  }

  void _update(BearState next) {
    next = _pin(next, _pinnedFood);
    if (next == _state) return;
    _state = next;
    _rig?.applyState(next);
    notifyListeners();
  }

  @override
  void dispose() {
    stopDecay();
    _rig = null;
    onAction = null;
    super.dispose();
  }
}
