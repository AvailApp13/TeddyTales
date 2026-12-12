// Сгенерировано tool/nursery3d/split_toys.py — не править руками.
//
// Игрушки у ковра для «Поиграть» (заказчик 12.12): слой вещи разделён на
// саму игрушку (`…__toy.webp`) и её тень (`…__shadow.webp`), из того же
// слоя, без новых рисунков. Числа — доли слоя вещи: низ игрушки (точка, от
// которой она прыгает), её ширина и высота.

import 'play_toy.dart';

const Map<String, PlayToy> playToys = {
  'nursery.toy_left/bunny': PlayToy(0.53606, 0.64378, 0.71635, 0.63519),
  'nursery.toy_left/bunny_pink': PlayToy(0.53250, 0.65049, 0.74500, 0.64078),
  'nursery.toy_left/cubes': PlayToy(0.50000, 0.66321, 0.78049, 0.64767),
  'nursery.toy_left/pyramid': PlayToy(0.57754, 0.65357, 0.68449, 0.64643),
  'nursery.toy_left/teddy': PlayToy(0.55672, 0.64015, 0.62605, 0.63258),
  'nursery.toy_left/teddy_cream': PlayToy(0.56416, 0.66052, 0.65929, 0.64945),
  'nursery.toy_right/bunny': PlayToy(0.30591, 0.66359, 0.56962, 0.65438),
  'nursery.toy_right/bunny_pink': PlayToy(0.30128, 0.65990, 0.57692, 0.64975),
  'nursery.toy_right/cubes': PlayToy(0.28111, 0.69681, 0.53456, 0.68617),
  'nursery.toy_right/pyramid': PlayToy(0.31172, 0.71032, 0.48954, 0.70238),
  'nursery.toy_right/teddy': PlayToy(0.32857, 0.67078, 0.55918, 0.66255),
  'nursery.toy_right/teddy_cream': PlayToy(0.32582, 0.68293, 0.56148, 0.67480),
};
