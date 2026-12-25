import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../game/hit_mask.dart';

/// Касание ловится только там, где [contains] говорит «тело»; остальное
/// уходит к тому, что лежит под виджетом.
///
/// Проверка 06.12 (U-22): мишка в игровой ловил нажатие во всём своём
/// квадрате — комод, растение, подлокотник кресла и пустая стена рядом с
/// ним отвечали репликой мишка. Заказчик: мишка ловит нажатие только по
/// своей фигуре.
class FigureHit extends SingleChildRenderObjectWidget {
  const FigureHit({super.key, required this.contains, required super.child});

  /// Сетка [mask] по всему прямоугольнику виджета.
  FigureHit.mask({super.key, required HitMask mask, required super.child})
    : contains = ((p, size) =>
          mask.contains(p.dx / size.width, p.dy / size.height));

  /// Точка [Offset] в своих координатах при размере [Size] — тело или нет.
  final bool Function(Offset position, Size size) contains;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderFigureHit(contains);

  @override
  void updateRenderObject(BuildContext context, RenderFigureHit renderObject) {
    renderObject.contains = contains;
  }
}

/// Объект отрисовки [FigureHit].
class RenderFigureHit extends RenderProxyBox {
  RenderFigureHit(this.contains);

  bool Function(Offset position, Size size) contains;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (size.isEmpty || !contains(position, size)) return false;
    return super.hitTest(result, position: position);
  }
}
