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
