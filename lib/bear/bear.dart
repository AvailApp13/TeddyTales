/// Модуль анимированного персонажа-медведя (Rive + Flutter).
///
/// Границы: состояние персонажа, показатели ухода, характер, реплики и
/// сигналы мишке. Магазина, мини-игр, обучения, каталога и платежей здесь
/// нет — они описаны в КП и живут вне этого модуля.
///
/// Точка входа для остального приложения — [BearController]; на экране —
/// Rive-мишка `RiveBearTrial` (`rive_bear_trial.dart`). Имена сигналов
/// контроллера — [BearRigSpec]; «обрадуйся» и «удивись» видимому мишке
/// передаёт `BearAccentSink` (`bear_accents.dart`, 12.12).
library;

export 'bear_action.dart';
export 'bear_controller.dart';
export 'bear_initiative.dart';
export 'bear_mood_policy.dart';
export 'bear_phrases.dart';
export 'bear_rig_sink.dart';
export 'bear_rig_spec.dart';
export 'bear_state.dart';
export 'bear_stats.dart';
export 'bear_trait_tracker.dart';
export 'bear_zodiac.dart';
export 'birth_scene_script.dart';
export 'birth_scene_view.dart';
