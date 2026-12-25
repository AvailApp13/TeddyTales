import 'package:flutter/material.dart';

/// Мишка «доезжает» до своего места при смене комнаты (п. 33, заказчик
/// 16.12: «одинаковый рост + плавно», макет `33-1-room-jump-mock.jpg`).
///
/// Ребёнок положен в коробку [to]; в первый кадр он стоит там, где стоял в
/// прошлой комнате ([from], та же сцена), и за [duration] плавно переходит
/// на своё место — сдвиг и рост, вокруг левого верхнего угла коробки. После
/// перехода — обычный ребёнок без преобразования. [from] `null` или
/// «уменьшить движение» — сразу на месте.
class RoomEnterGlide extends StatefulWidget {
  const RoomEnterGlide({
    super.key,
    required this.from,
    required this.to,
    required this.child,
    this.duration = const Duration(milliseconds: 300),
  });

  final Rect? from;
  final Rect to;
  final Widget child;
  final Duration duration;

  /// Где ребёнок в момент [t] (0 — [from], 1 — [to]) — для проверок.
  static Rect rectAt(Rect from, Rect to, double t) =>
      Rect.lerp(from, to, Curves.easeOutCubic.transform(t.clamp(0.0, 1.0)))!;

  @override
  State<RoomEnterGlide> createState() => _RoomEnterGlideState();
}

class _RoomEnterGlideState extends State<RoomEnterGlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  Rect? _from;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final from = widget.from;
    if (_from == null &&
        from != null &&
        from != widget.to &&
        !MediaQuery.disableAnimationsOf(context)) {
      _from = from;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      final from = _from;
      if (from == null || _c.value >= 1) return child!;
      final to = widget.to;
      final r = RoomEnterGlide.rectAt(from, to, _c.value);
      final s = r.height / to.height;
      return Transform(
        transform: Matrix4.translationValues(
          r.left - to.left,
          r.top - to.top,
          0,
        )..scaleByDouble(s, s, 1, 1),
        child: child,
      );
    },
  );
}
