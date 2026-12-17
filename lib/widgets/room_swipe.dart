import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Свайп по комнате — соседняя комната (заказчик 12.12, список по
/// TestFlight, п. 10: «если скролить по экрану влево-вправо, то комнаты
/// меняются! Так удобно будет»). Свайп влево (палец идёт справа налево) —
/// следующая комната, вправо — предыдущая ([onSwipe] получает `true` для
/// следующей). Порядок и края — `swipeRoom` в `room_kind.dart`, смена —
/// тем же мягким переходом 0,25 с, что у колец (U-46).
///
/// Свайп не отнимает жест у того, кто листает или тянет своё:
/// - лента эмоций и дуга блюд на кухне сами ловят горизонтальный сдвиг —
///   их порог не больше порога свайпа, и жест достаётся им;
/// - поглаживание мишка: палец ведут по нему медленно (ласка, щекотка).
///   Медленный сдвиг свайп берёт только после порога поглаживания, и такой
///   жест по мишку остаётся мишку. Быстрый бросок вбок ([flickWindow])
///   поглаживанием не бывает (ласка начинается через 0,12 с ведения) —
///   его свайп берёт и поверх мишка: комнаты листаются и по середине
///   кухни, где голова мишка закрывает пол-экрана;
/// - тап по мишку, вещам и кнопкам — как раньше: свайп принимает жест
///   только после сдвига пальца, касание без сдвига — не его.
///
/// Где свайп выключен целиком (сцены, обустройство, окна поверх), решает
/// главный экран: [enabled] = `false` — распознавателя нет вовсе, и он ни
/// с кем не спорит за жест.
class RoomSwipe extends StatefulWidget {
  const RoomSwipe({
    super.key,
    required this.enabled,
    required this.onSwipe,
    required this.child,
  });

  /// Можно ли сейчас листать комнаты.
  final bool enabled;

  /// Свайп засчитан: `true` — влево (следующая комната), `false` — вправо.
  final ValueChanged<bool> onSwipe;

  final Widget child;

  /// Сколько точек по горизонтали — уже свайп, даже медленный.
  static const double minDistance = 56;

  /// Короткий бросок пальцем тоже свайп — если быстрее этого (точек в
  /// секунду) и не короче [minFlingDistance].
  static const double flingVelocity = 650;
  static const double minFlingDistance = 28;

  /// Насколько порог медленного свайпа больше порога поглаживания мишка
  /// (`onPan*`): медленный жест, начатый на мишке, достаётся мишку.
  static const double extraSlop = 12;

  /// Быстрый бросок: палец прошёл обычный порог касания вбок (больше, чем
  /// вверх-вниз вдвое) не позже этого срока от касания. Такой жест свайп
  /// берёт сразу — раньше поглаживания мишка, но не раньше ленты эмоций и
  /// дуги блюд (у них тот же порог, и жест остаётся им).
  static const Duration flickWindow = Duration(milliseconds: 70);

  /// Свайп или нет и куда: [moved] — сдвиг пальца от касания до отрыва,
  /// [velocity] — скорость по горизонтали при отрыве (точек в секунду).
  /// `true` — влево (следующая комната), `false` — вправо, `null` — не
  /// свайп: слишком коротко или палец шёл больше вверх-вниз, чем вбок.
  static bool? direction(Offset moved, double velocity) {
    final dx = moved.dx;
    if (dx == 0 || dx.abs() < moved.dy.abs() * 1.2) return null;
    if (dx.abs() >= minDistance) return dx < 0;
    if (dx.abs() >= minFlingDistance &&
        velocity.abs() >= flingVelocity &&
        velocity.sign == dx.sign) {
      return dx < 0;
    }
    return null;
  }

  @override
  State<RoomSwipe> createState() => _RoomSwipeState();
}

class _RoomSwipeState extends State<RoomSwipe> {
  Offset? _from;
  Offset _to = Offset.zero;

  void _start(DragStartDetails details) {
    _from = details.globalPosition;
    _to = details.globalPosition;
  }

  void _update(DragUpdateDetails details) => _to = details.globalPosition;

  void _end(DragEndDetails details) {
    final from = _from;
    _from = null;
    if (from == null || !widget.enabled) return;
    final next = RoomSwipe.direction(
      _to - from,
      details.primaryVelocity ?? details.velocity.pixelsPerSecond.dx,
    );
    if (next != null) widget.onSwipe(next);
  }

  void _cancel() => _from = null;

  @override
  Widget build(BuildContext context) {
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return RawGestureDetector(
      // Пустое место комнаты (стена, пол) тоже листает: жест ловится, даже
      // если под пальцем нет ни одной вещи.
      behavior: HitTestBehavior.translucent,
      gestures: !widget.enabled
          ? const {}
          : {
              _RoomSwipeRecognizer:
                  GestureRecognizerFactoryWithHandlers<_RoomSwipeRecognizer>(
                    _RoomSwipeRecognizer.new,
                    (r) => r
                      ..gestureSettings = settings
                      // от точки касания, а не от места, где жест принят
                      ..dragStartBehavior = DragStartBehavior.down
                      ..onStart = _start
                      ..onUpdate = _update
                      ..onEnd = _end
                      ..onCancel = _cancel,
                  ),
            },
      child: widget.child,
    );
  }
}

/// Горизонтальный сдвиг для свайпа комнаты: быстрый бросок вбок — с
/// обычным порогом касания, медленный сдвиг — с порогом больше, чем у
/// поглаживания (`onPan*`). Ленты с тем же порогом лежат глубже и получают
/// жест первыми — он остаётся им.
class _RoomSwipeRecognizer extends HorizontalDragGestureRecognizer {
  _RoomSwipeRecognizer() : super(debugOwner: 'RoomSwipe');

  Duration _downAt = Duration.zero;
  Duration _now = Duration.zero;
  Offset _moved = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _downAt = event.timeStamp;
    _now = event.timeStamp;
    _moved = Offset.zero;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    _now = event.timeStamp;
    if (event is PointerMoveEvent) _moved += event.delta;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final dx = globalDistanceMoved.abs();
    final flick =
        _now - _downAt <= RoomSwipe.flickWindow &&
        _moved.dx.abs() > 2 * _moved.dy.abs() &&
        dx > computeHitSlop(pointerDeviceKind, gestureSettings);
    return flick ||
        dx >
            computePanSlop(pointerDeviceKind, gestureSettings) +
                RoomSwipe.extraSlop;
  }
}
