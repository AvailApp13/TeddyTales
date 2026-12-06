import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

/// «Восторг» мишки над листом обучения на каждый верный ответ (КП 9.3,
/// U-33, макет 06.12, вариант А) — без скачков лица.
///
/// Клип радости длится [length] (`emo_delight` — 3 с). Перезапуск клипа с
/// начала посреди радости возвращает лицо в покой скачком, поэтому:
///
/// - мишка свободен — радость начинается сразу ([start]);
/// - прежняя радость ещё идёт — новая встаёт в очередь и начинается, когда
///   прежняя доиграла: [length] с её начала и [spare] запаса на последний
///   кадр (проверка 06.12, третий круг: раньше такой ответ терялся, и на
///   10-м ответе уровня мишка переставал радоваться);
/// - сколько бы верных ответов ни пришло за одну радость, в очереди одна —
///   мишка не радуется ещё долго после урока;
/// - в очереди радость ждёт, только пока мишка наш: если за это время
///   лицо мишка взял кто-то другой ([stillOurs] — другая эмоция, сцена
///   роста), отложенная не начинается — она оборвала бы чужой клип;
/// - [drop] снимает очередь: урок закрыт, сменилась комната, началась
///   другая сцена. Идущую радость не трогаем — она доигрывает сама.
///
/// Время — по `clock` (в тестах его двигает `fakeAsync`).
class LessonJoy {
  LessonJoy({
    required this.length,
    required this.start,
    this.stillOurs = _always,
    this.spare = const Duration(milliseconds: 100),
  });

  /// Длина клипа радости.
  final Duration length;

  /// Запас после конца клипа: мишка успевает встать в покой, следующая
  /// радость не застаёт прежнюю на последнем кадре.
  final Duration spare;

  /// Начать радость сейчас (показать мишке «Восторг»).
  final VoidCallback start;

  /// Мишка всё ещё радуется нашей радостью — никто другой не показал ему
  /// эмоцию с её начала. Спрашиваем, когда подходит очередь.
  final bool Function() stillOurs;

  static bool _always() => true;

  DateTime? _startedAt;
  Timer? _queued;

  /// Радость ждёт в очереди.
  bool get queued => _queued != null;

  /// Верный ответ: радость сейчас или в очередь за идущей.
  void correct() {
    if (_queued != null) return;
    final last = _startedAt;
    final wait = last == null
        ? Duration.zero
        : last.add(length + spare).difference(clock.now());
    if (wait <= Duration.zero) {
      _begin();
      return;
    }
    _queued = Timer(wait, () {
      _queued = null;
      if (stillOurs()) _begin();
    });
  }

  void _begin() {
    _startedAt = clock.now();
    start();
  }

  /// Снять очередь (урок закрыт, сменилась комната, другая сцена).
  void drop() {
    _queued?.cancel();
    _queued = null;
  }

  void dispose() => drop();
}
