// GENERATED — tool/bath3d/assemble.py --assets (3D-ванная, заказчик 03.12).
// Не править руками: числа — из сцены Blender и вырезок предметов;
// паспорт размеров — docs/bath3d.md, assets_src/rooms/bath3d/measure.json.
// dart format off
import 'dart:ui';

import '../widgets/bath_curtain.dart';

/// Слой ванной: картинка и её место — доли кадра комнаты 941 × 1672.
class BathLayer {
  const BathLayer(this.asset, this.rect);
  final String asset;
  final Rect rect;
}

/// Слои ванной снизу вверх (заказчик 03.12: ванная из 3D, как игровая):
/// [bathBase] — вся комната по умолчанию без шторки → (выбранная стена
/// [bathWalls] и/или выбранный пол [bathFloors], затем [bathTrim] — то, что
/// стоит перед стенами и полом) → мишка в ванне → [bathTubFront] (борт с
/// пеной, всегда) → шторка [bathCurtain] → [bathFrontSink] и
/// [bathFrontToilet] (стоят ближе шторки) → коврик [bathRug] → мишка на
/// коврике.
const String bathBase = 'assets/rooms/bath3d/base.webp';

/// Стены и полы на выбор: id → слой. Каждый слой самостоятелен: тени
/// предметов запечены в него самого, стена прозрачна на полу, пол — только
/// пол; в [bathTrim] теней нет. Поэтому выбранное кладётся поверх фона
/// по одному или вместе: только стена — пол остаётся от фона, только пол —
/// стены от фона; [bathTrim] — после них, если выбрано хоть что-то.
/// Вид по умолчанию — стена `wall_tile_blue` и пол `floor_tile_sand`: [bathBase]
/// собран ровно из них (с [bathTrim] и предметами).
/// ⚠ ждёт согласования: цвета вариантов, кроме нынешних, заказчику ещё не
/// показаны (docs/bath3d.md, «Варианты»).
const Map<String, BathLayer> bathWalls = {
  'wall_tile_blue': BathLayer(
    'assets/rooms/bath3d/wall_tile_blue.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
  'wall_tile_mint': BathLayer(
    'assets/rooms/bath3d/wall_tile_mint.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
  'wall_tile_rose': BathLayer(
    'assets/rooms/bath3d/wall_tile_rose.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
  'wall_tile_lavender': BathLayer(
    'assets/rooms/bath3d/wall_tile_lavender.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
  'wall_tile_cream': BathLayer(
    'assets/rooms/bath3d/wall_tile_cream.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
  'wall_tile_cornflower': BathLayer(
    'assets/rooms/bath3d/wall_tile_cornflower.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
  'wall_tile_white': BathLayer(
    'assets/rooms/bath3d/wall_tile_white.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
  'wall_plain_white': BathLayer(
    'assets/rooms/bath3d/wall_plain_white.webp',
    Rect.fromLTWH(0.000000, 0.000000, 1.000000, 0.833732),
  ),
};
const Map<String, BathLayer> bathFloors = {
  'floor_tile_sand': BathLayer(
    'assets/rooms/bath3d/floor_tile_sand.webp',
    Rect.fromLTWH(0.000000, 0.675837, 1.000000, 0.324163),
  ),
  'floor_tile_cream': BathLayer(
    'assets/rooms/bath3d/floor_tile_cream.webp',
    Rect.fromLTWH(0.000000, 0.675837, 1.000000, 0.324163),
  ),
  'floor_tile_white': BathLayer(
    'assets/rooms/bath3d/floor_tile_white.webp',
    Rect.fromLTWH(0.000000, 0.675837, 1.000000, 0.324163),
  ),
  'floor_tile_checker': BathLayer(
    'assets/rooms/bath3d/floor_tile_checker.webp',
    Rect.fromLTWH(0.000000, 0.675837, 1.000000, 0.324163),
  ),
  'floor_tile_peach': BathLayer(
    'assets/rooms/bath3d/floor_tile_peach.webp',
    Rect.fromLTWH(0.000000, 0.675837, 1.000000, 0.324163),
  ),
  'floor_tile_grey': BathLayer(
    'assets/rooms/bath3d/floor_tile_grey.webp',
    Rect.fromLTWH(0.000000, 0.675837, 1.000000, 0.324163),
  ),
};
// ignore: unnecessary_nullable_for_final_variable_declarations
const BathLayer? bathTrim = BathLayer(
  'assets/rooms/bath3d/trim.webp',
  Rect.fromLTWH(0.000000, 0.000000, 0.960680, 0.726675),
);

const BathLayer bathTubFront = BathLayer(
  'assets/rooms/bath3d/tub_front.webp',
  Rect.fromLTWH(0.212540, 0.490431, 0.616366, 0.206938),
);
const BathLayer bathFrontSink = BathLayer(
  'assets/rooms/bath3d/sink.webp',
  Rect.fromLTWH(0.000000, 0.332536, 0.269926, 0.502392),
);
const BathLayer bathFrontToilet = BathLayer(
  'assets/rooms/bath3d/toilet.webp',
  Rect.fromLTWH(0.736451, 0.556220, 0.263549, 0.279904),
);
// ignore: unnecessary_nullable_for_final_variable_declarations
const BathLayer? bathRug = BathLayer(
  'assets/rooms/bath3d/rug.webp',
  Rect.fromLTWH(0.099894, 0.754785, 0.799150, 0.245215),
);

const BathCurtainSpec bathCurtain = BathCurtainSpec(
  rodAsset: 'assets/rooms/bath3d/curtain_rod.webp',
  leftAsset: 'assets/rooms/bath3d/curtain_left.webp',
  rightAsset: 'assets/rooms/bath3d/curtain_right.webp',
  rod: Rect.fromLTWH(0.117605, 0.337719, 0.822529, 0.015949),
  left: Rect.fromLTWH(0.153029, 0.340510, 0.383280, 0.379984),
  right: Rect.fromLTWH(0.521431, 0.340510, 0.381863, 0.378788),
  leftRings: [0.04861, 0.17803, 0.30744, 0.43686, 0.56628, 0.69569, 0.82511, 0.95452],
  rightRings: [0.04661, 0.17651, 0.30640, 0.43630, 0.56620, 0.69609, 0.82599, 0.95588],
  ringWidth: 0.014411,
  stopLeft: 0.150340,
  stopRight: 0.907769,
);
// dart format on
