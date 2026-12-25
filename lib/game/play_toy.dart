/// Игрушка у ковра в «Поиграть» (заказчик 12.12, `docs/rive-bear.md`,
/// раздел «Поиграть»): с какой игрушкой играет мишка и как её слой разделён
/// на саму игрушку и тень (`tool/nursery3d/split_toys.py`).
library;

import 'game_state.dart';
import 'play_toys.dart';
import 'room_render.dart';

/// Игрушка в своём слое — доли слоя вещи ([RoomRender]): низ игрушки
/// ([footX], [footY]) — точка, от которой она прыгает и вокруг которой
/// сплющивается; [width] и [height] — её ширина и высота без тени.
class PlayToy {
  const PlayToy(this.footX, this.footY, this.width, this.height);

  final double footX;
  final double footY;
  final double width;
  final double height;
}

/// Разделённый слой игрушки [itemId] в месте [slotId] или `null`.
PlayToy? playToyOf(String slotId, String itemId) =>
    roomRenderOf(slotId, itemId) == null ? null : playToys['$slotId/$itemId'];

String _base(String slotId, String itemId) =>
    'assets/rooms/nursery/items/play/${slotId.split('.').last}__$itemId';

/// Сама игрушка без тени.
String playToyAsset(String slotId, String itemId) =>
    '${_base(slotId, itemId)}__toy.webp';

/// Тень вокруг игрушки (у самой игрушки убрана).
String playShadowAsset(String slotId, String itemId) =>
    '${_base(slotId, itemId)}__shadow.webp';

/// Места игрушек у ковра в том порядке, в каком мишка их берёт: ближняя к
/// нему — справа (решение заказчика 12.12), её нет — слева.
const List<String> playToySlots = ['nursery.toy_right', 'nursery.toy_left'];

/// С какой игрушкой играть: место первой стоящей игрушки из
/// [playToySlots], у которой есть разделённый слой. `null` — обе убраны:
/// мишка играет без игрушки (решение заказчика 12.12).
String? playToySlot(GameState game) {
  for (final slot in playToySlots) {
    final item = game.itemInSlot(slot);
    if (item != null && playToyOf(slot, item) != null) return slot;
  }
  return null;
}
