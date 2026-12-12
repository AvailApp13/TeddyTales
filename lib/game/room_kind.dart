/// Комнаты, между которыми переключается сцена.
///
/// По КП 10.1 комната одна — детская. Кухня и ванная появились решением
/// заказчика (17.09): фоны заказаны серией, в одном стиле и с одним светом,
/// потому что отдельный заказ через полгода означает другого художника и
/// переделку первой комнаты под новые две.
///
/// Механики у них теперь свои: на кухне мишка ест и готовит (КП 8), в ванной
/// купается (КП 6.4, ТЗ `act_wash`; заказчик 01.12 — `BathScene`), в
/// спальне его укладывают спать. Комната — следствие действия ухода
/// ([roomForAction]).
library;

import '../bear/bear_action.dart';

/// Куда уводит действие ухода.
///
/// Решение заказчика 20.09: «ванная это и есть гигиена, при нажатии на
/// гигиену он должен попадать в ванную… Зачем нам дублировать?» Комната стала
/// следствием действия, а не отдельным выбором, и три кнопки переключения
/// комнат после этого оказались дублями навигации.
///
/// `null` — действие комнату не меняет. Погладить можно где угодно, и
/// уносить мишку ради этого из ванной было бы странно.
RoomKind? roomForAction(BearAction action) => switch (action) {
  BearAction.feed => RoomKind.kitchen,
  BearAction.wash => RoomKind.bath,
  BearAction.sleep => RoomKind.bedroom,
  BearAction.play => RoomKind.nursery,
  BearAction.pet ||
  BearAction.wake ||
  BearAction.learn ||
  BearAction.dressUp ||
  BearAction.decorate => null,
};

/// Порядок комнат для свайпа (заказчик 12.12, список по TestFlight, п. 10:
/// «если скролить по экрану влево-вправо, то комнаты меняются»): как кольца
/// ухода слева направо — «Игра», «Еда», «Гигиена», «Сон» (порядок колец —
/// решение заказчика 21.09).
const List<RoomKind> kRoomSwipeOrder = [
  RoomKind.nursery,
  RoomKind.kitchen,
  RoomKind.bath,
  RoomKind.bedroom,
];

/// Свайп по кругу (со спальни снова в игровую) или с остановкой на крайних
/// комнатах. Заказчик 12.12 (вопрос В7): **с остановкой** — с игровой
/// вправо и со спальни влево свайп ничего не делает.
const bool kRoomSwipeWraps = false;

/// Куда ведёт свайп из комнаты [from]: [next] — свайп влево (палец идёт
/// справа налево), следующая комната; иначе — свайп вправо, предыдущая.
/// `null` — дальше комнат нет (край без [wraps]).
RoomKind? swipeRoom(
  RoomKind from, {
  required bool next,
  bool wraps = kRoomSwipeWraps,
}) {
  final at = kRoomSwipeOrder.indexOf(from);
  if (at < 0) return null;
  final to = at + (next ? 1 : -1);
  if (to >= 0 && to < kRoomSwipeOrder.length) return kRoomSwipeOrder[to];
  if (!wraps) return null;
  return kRoomSwipeOrder[to % kRoomSwipeOrder.length];
}

/// Игровая из 3D (заказчик 09.10, `docs/room-structure-plan.md`): комната
/// построена в Blender по меркам прежней картинки и собрана слоями — стена,
/// пол, отделка (потолок, карниз, плинтусы, окно), тюль. Потолок, плинтусы,
/// рама и тюль белые при любых стенах. ⚠ Пробная, ждёт решения заказчика:
/// `false` — прежняя картинка `nursery.jpg`.
const bool kNursery3d = true;

enum RoomKind {
  nursery(
    kNursery3d ? 'assets/rooms/nursery3d.jpg' : 'assets/rooms/nursery.jpg',
  ),
  bedroom('assets/rooms/bedroom.jpg'),
  kitchen('assets/rooms/kitchen.jpg'),
  // ванная из 3D (03.12): фон — вся комната слоями `bath_layers.dart`
  // ([bathBase]); прежняя 2D-картинка `bath.jpg` убрана из сборки 12.12 —
  // лежит меркой для скриптов в `assets_src/legacy/rooms/`
  bath('assets/rooms/bath3d/base.webp');

  const RoomKind(this.asset);

  /// Фон комнаты. Все три присланы заказчиком 20.09 — кадр 9:16, потолок
  /// нарисован, комнаты уже обставлены. Как снята каждая, записано в
  /// `room_camera.dart`: у них разные камеры, и общих долей кадра у них нет.
  final String asset;
}
