import 'dart:async';

import 'package:flutter/foundation.dart';

import 'bear_rig_sink.dart';
import 'bear_rig_spec.dart';
import 'bear_state.dart';
import 'rive_bear_trial.dart';

/// Эмоциональный акцент КП 4.8, который игра подаёт сигналом контроллера:
/// «обрадуйся» ([BearRigSpec.trgEmoHappy], `BearController.showHappy`) и
/// «удивись» ([BearRigSpec.trgEmoSurprise], `BearController.showSurprise`).
///
/// До 12.12 оба сигнала уходили в риг старого файла `bear_main.riv`, а его
/// на экране не было ни в одной комнате (`docs/readiness.md`, строка 3).
/// Заказчик 12.12: «Начинай делать» — теперь их играет видимый мишка
/// эмоциями по КП (решение 11.12, `docs/over-kp.md`).
enum BearAccent {
  /// Радость — №2 «Смех» (`emo_laugh`, 4,2 с): радость по КП, как в
  /// обучении и в сцене роста («Радость» и «Восторг» — сверх КП).
  happy(BearFace.laugh),

  /// Удивление — №3 «Удивление» (`emo_surprised`), как в сцене роста.
  surprise(BearFace.surprised);

  const BearAccent(this.face);

  /// Что играет мишка.
  final BearFace face;

  /// Акцент сигнала контроллера. Остальные сигналы — `null`: уход (еда,
  /// мытьё, сон, пробуждение, игра, ласка) и рост мишка показывает своими
  /// сценами (кухня, ванная, спальня, касание, сцена роста), а «огорчение»
  /// и «любовь» (`showSad`, `showLove`) игра не подаёт нигде.
  static BearAccent? ofTrigger(String trigger) => switch (trigger) {
    BearRigSpec.trgEmoHappy => happy,
    BearRigSpec.trgEmoSurprise => surprise,
    _ => null,
  };
}

/// Приёмник сигналов контроллера на главном экране
/// (`BearController.attachRig`): «обрадуйся» и «удивись» — видимому мишке
/// ([onAccent]); состояние мишки экран берёт у контроллера сам, поэтому
/// [applyState] ничего не делает.
class BearAccentSink implements BearRigSink {
  BearAccentSink(this.onAccent);

  final ValueChanged<BearAccent> onAccent;

  @override
  void applyState(BearState state) {}

  @override
  void fireTrigger(String name, {int? variant}) {
    final accent = BearAccent.ofTrigger(name);
    if (accent != null) onAccent(accent);
  }
}

/// Акцент ждёт своей минуты — «очередь вместо потери», как радость урока
/// (`LessonJoy`, U-33), но для любого сигнала:
///
/// - мишка может показать — [ready]: он на экране и не спит, своей сцены
///   нет (купание, бутылочка, подгузник, готовка, рост, обустройство), окна
///   поверх комнаты нет, и **сам он свободен** — не играет ни эмоцию, ни
///   реакцию, ни своё движение (`BearFaceCue.bearBusy`). Новая эмоция
///   поверх идущей вернула бы её в покой скачком;
/// - начинается после ближайшего кадра ([nextFrame]), а не в самом сигнале,
///   и в этот миг [ready] спрашивается ещё раз — за кадр мишка мог начать
///   своё;
/// - мишка занят — акцент ждёт: экран зовёт [poke], когда мишка доиграл
///   (`RiveBearTrial.onDone`) и раз в секунду;
/// - в очереди один акцент, новый заменяет прежний;
/// - не дождался за [limit] (10 с) — снимается: радость, пришедшая много
///   позже события, уже не к месту;
/// - [drop] снимает ждущий (началась другая сцена).
///
/// Время — по таймерам (в тестах их двигает `fakeAsync`).
class BearAccentQueue {
  BearAccentQueue({
    required this.ready,
    required this.start,
    required this.nextFrame,
    this.limit = const Duration(seconds: 10),
  });

  /// Мишка на экране, свободен и своей сцены нет.
  final bool Function() ready;

  /// Сыграть акцент сейчас.
  final ValueChanged<BearAccent> start;

  /// Выполнить после ближайшего кадра (в приложении —
  /// `addPostFrameCallback`).
  final void Function(VoidCallback run) nextFrame;

  /// Сколько акцент ждёт, прежде чем сняться.
  final Duration limit;

  BearAccent? _pending;
  Timer? _expiry;

  /// Ждёт ли акцент ближайшего кадра.
  bool _starting = false;

  /// Номер ожидания кадра: [drop] его меняет — ждавший акцент не начнётся.
  int _wait = 0;

  /// Акцент, который ждёт; `null` — очередь пуста.
  BearAccent? get pending => _pending;

  /// Сигнал контроллера: акцент сейчас (после ближайшего кадра) или, если
  /// мишка занят, когда освободится.
  void signal(BearAccent accent) {
    _pending = accent;
    _expiry?.cancel();
    _expiry = Timer(limit, drop);
    poke();
  }

  /// Проверить, не пора ли: мишка доиграл, кончилась сцена, прошла секунда.
  void poke() {
    if (_pending == null || _starting || !ready()) return;
    _starting = true;
    final ticket = ++_wait;
    nextFrame(() {
      if (ticket != _wait) return;
      _starting = false;
      final accent = _pending;
      // за кадр мишка занялся своим или началась сцена — ждём дальше
      if (accent == null || !ready()) return;
      _clear();
      start(accent);
    });
  }

  /// Снять ждущий акцент.
  void drop() {
    _clear();
    if (_starting) {
      _starting = false;
      _wait++;
    }
  }

  void _clear() {
    _pending = null;
    _expiry?.cancel();
    _expiry = null;
  }

  void dispose() => drop();
}
