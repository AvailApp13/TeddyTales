import 'package:flutter/material.dart';

import '../game/food.dart' show isNetworkImage;

/// Картинка блюда, рецепта или продукта кухни: встроенная в игру или
/// загруженная из админки (заказчик 17.12, хранилище `kitchen`).
///
/// Сетевая не загрузилась (нет связи, медленно из материкового Китая) —
/// на её месте значок блюда [emoji], а не пустое место.
class FoodImage extends StatelessWidget {
  const FoodImage(
    this.path, {
    super.key,
    this.emoji,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.bottomCenter,
    this.filterQuality = FilterQuality.medium,
    this.gaplessPlayback = false,
  });

  final String path;
  final String? emoji;
  final BoxFit fit;
  final Alignment alignment;
  final FilterQuality filterQuality;
  final bool gaplessPlayback;

  static ImageProvider provider(String path) =>
      isNetworkImage(path) ? NetworkImage(path) : AssetImage(path);

  @override
  Widget build(BuildContext context) => Image(
    image: provider(path),
    fit: fit,
    alignment: alignment,
    filterQuality: filterQuality,
    gaplessPlayback: gaplessPlayback,
    errorBuilder: (_, _, _) => emoji == null
        ? const SizedBox.shrink()
        : FittedBox(alignment: alignment, child: Text(emoji!)),
  );
}
