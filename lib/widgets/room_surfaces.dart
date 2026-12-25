import 'package:flutter/material.dart';

import '../game/game_state.dart';
import '../game/shop_items.dart';

/// Стены и пол игровой из 3D (заказчик 09.10, `docs/room-structure-plan.md`).
///
/// Комната собрана слоями (`tool/nursery3d/compose.py`), снизу вверх:
/// стена (цвет или обои, со светом комнаты) → пол → отделка (потолок,
/// карниз, плинтусы, рама; стекло прозрачное) → тюль. Отделка и тюль одни
/// на все варианты и всегда белые; меняются только стена и пол. Вид за
/// окном — свой живой слой над ними (`DayWindow`, заказчик 08.12).
///
/// Под слоями лежит картинка по умолчанию (`nursery3d.jpg` — пудровые стены
/// и светлое дерево), поэтому пока слои грузятся, комната уже на месте.
///
/// [preview] — вариант, который сейчас примеряют, ещё не купив: пока
/// открыто окно покупки, комната уже в нём.
class RoomSurfaces extends StatelessWidget {
  const RoomSurfaces({super.key, required this.game, this.preview});

  final GameState game;
  final ShopItem? preview;

  static const String _trim = 'assets/rooms/nursery/trim.webp';
  static const String _curtains = 'assets/rooms/nursery/curtains.webp';

  static ShopItem _current(
    GameState game,
    ShopItem? preview,
    ItemKind kind,
    String fallback,
  ) {
    final p = preview;
    if (p != null && p.kind == kind) return p;
    for (final id in game.placed) {
      final item = ItemCatalog.byIdOrNull(id);
      if (item != null && item.kind == kind) return item;
    }
    return ItemCatalog.byId(fallback);
  }

  /// Слои поверх картинки по умолчанию; пусто — стены и пол те, что на ней.
  /// По ним главный экран ждёт готовности комнаты при входе (U-07).
  static List<String> layersOf(GameState game, {ShopItem? preview}) {
    if (!kRoomSurfacesShown) return const [];
    final wall = _current(game, preview, ItemKind.wallpaper, 'wall_rose');
    final floor = _current(game, preview, ItemKind.floor, 'floor_wood');
    // По умолчанию картинка под слоями — ровно это, рисовать нечего.
    if (wall.id == 'wall_rose' && floor.id == 'floor_wood') return const [];
    return [wall.surfaceLayer!, floor.surfaceLayer!, _trim, _curtains];
  }

  @override
  Widget build(BuildContext context) {
    final layers = layersOf(game, preview: preview);
    if (layers.isEmpty) return const SizedBox.shrink();

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final path in layers)
            Image.asset(
              path,
              key: ValueKey(path),
              fit: BoxFit.fill,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, _, _) => const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}
