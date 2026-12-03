// GENERATED — ПОКА ВРЕМЕННЫЙ: числа и картинки нынешней ванной (bath.jpg и
// черновик tool/rooms/cut_bath_curtain.py). Файл перепишет сборка 3D-ванной
// (`tool/bath3d/`, заказчик 03.12) с тем же API.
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
/// [bathBase] — вся комната по умолчанию без шторки → (сменная стена
/// [bathWalls], сменный пол [bathFloors] поверх, если выбраны не по
/// умолчанию, и [bathTrim] — то, что стоит перед стенами и полом) → мишка в
/// ванне → [bathTubFront] (борт с пеной, всегда) → шторка [bathCurtain] →
/// [bathFrontSink] и [bathFrontToilet] (стоят ближе шторки) → коврик
/// [bathRug] → мишка на коврике.
const String bathBase = 'assets/rooms/bath.jpg';

/// Стены и полы на выбор: id → слой. Пусто — только вид по умолчанию.
const Map<String, BathLayer> bathWalls = {};
const Map<String, BathLayer> bathFloors = {};
const BathLayer? bathTrim = null;

const BathLayer bathTubFront = BathLayer(
  'assets/rooms/bath/tub_front.png',
  Rect.fromLTWH(0.212540, 0.490431, 0.616366, 0.206938),
);
const BathLayer bathFrontSink = BathLayer(
  'assets/rooms/bath/front_sink.png',
  Rect.fromLTWH(0.0, 0.490431, 0.272051, 0.350478),
);
const BathLayer bathFrontToilet = BathLayer(
  'assets/rooms/bath/front_toilet.png',
  Rect.fromLTWH(0.738576, 0.558612, 0.261424, 0.282297),
);
const BathLayer? bathRug = null;

const BathCurtainSpec bathCurtain = BathCurtainSpec(
  rodAsset: 'assets/rooms/bath/curtain_rod.png',
  leftAsset: 'assets/rooms/bath/curtain_left.png',
  rightAsset: 'assets/rooms/bath/curtain_right.png',
  rod: Rect.fromLTWH(0.148366, 0.330259, 0.750027, 0.027999),
  left: Rect.fromLTWH(0.154091, 0.337438, 0.354975, 0.382659),
  right: Rect.fromLTWH(0.497615, 0.337438, 0.395052, 0.382659),
  leftRings: [0.12258, 0.23548, 0.33387, 0.44839, 0.57258, 0.69677, 0.80161, 0.92097],
  rightRings: [0.07246, 0.1913, 0.30725, 0.42319, 0.53188, 0.64638, 0.74783, 0.86232],
  ringWidth: 0.012596,
  stopLeft: 0.171268,
  stopRight: 0.875491,
);
// dart format on
