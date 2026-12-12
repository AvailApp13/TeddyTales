import 'package:flutter/widgets.dart';

/// [LayoutBuilder] за своей границей перерисовки.
///
/// Слой сцены, который живёт перестройкой своих виджетов (дышат кофта и
/// одеяло, мерцает ночник, летят буквы z), каждый кадр заново раскладывает
/// свой [LayoutBuilder] — а раскладка перерисовывает его и всё вверх до
/// ближайшей границы. Без своей границы это была вся комната: фон, вещи,
/// кнопки (замер 60 к/с, 12.12). Граница прямо над [LayoutBuilder] держит
/// перерисовку в самом слое; на вид ничего не меняется.
class BoundedLayoutBuilder extends StatelessWidget {
  const BoundedLayoutBuilder({super.key, required this.builder});

  final LayoutWidgetBuilder builder;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: LayoutBuilder(builder: builder));
}
