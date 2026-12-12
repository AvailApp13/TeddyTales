// Файл генерирует `python3 tool/bear_figure.py pack` — руками не править.
//
// Фигура мишки для касаний (U-22, заказчик 06.12): мишка ловит нажатие
// только по себе, а не во всём своём квадрате. Сетки 32 × 32: снимки
// «ребёнка» из приложения (12 кадров покоя вместе) и прозрачность
// картинок малыша (`tool/bear_figure.py`).
import 'hit_mask.dart';

/// «Ребёнок» (мальчик): артборд рига 1024 × 1024.
const HitMask childBoyFigure = HitMask(
  '0000000000038000000380000007c0000007e000000fe000001ff800003ffc00'
  '007ffc00007ffe00007ffc00007ffe00007ffe0000fffe0000fffe00007ffe00'
  '003ffe0000ffff0001ffff8001ffff8003ffffc001ffffc001ffff80003ffe00'
  '003ffe00003ffe00003ffe00003ffe00003ffc00003ffc00001e780000000000',
);

/// «Ребёнок» (девочка): артборд рига 1024 × 1024.
const HitMask childGirlFigure = HitMask(
  '00000000000000000000000000000000000000000003f000003ffc00007ffe00'
  '007fff00007fff00007fff00003fff00003fff00003ffe00003ffc00003ffc00'
  '007ffe0001ffff0001ffff8003ffffc003ffffc003ffffc001ffffc000ffff00'
  '01ffff8003ffffc001ffffc000ffff80003ffe00003ffc00001e780000000000',
);

/// Голова малыша (риг без тела): артборд головы 1024 × 1024.
const HitMask babyHeadFigure = HitMask(
  '00000000000000000000000000000000000fe000000ff000001ff800003ffc00'
  '007ffe00007ffe00007ffe00007ffe00007fff0000ffff0000ffff00007ffe00'
  '007ffc00000fe000000000000000000000000000000000000000000000000000'
  '0000000000000000000000000000000000000000000000000000000000000000',
);

/// Тело сидящего малыша: прямоугольник картинки `baby_sit.webp`.
const HitMask babySitFigure = HitMask(
  '000000000000000000000000000000000080200001c0700003fff80007fffc00'
  '0ffffe001fffff003fffff803fffff803fffff803fffffc03fffff803fffff80'
  '3fffff8007fffc0007fffe000ffffe000fffff000fffff000fffff000ffffe00'
  '0ffffe0007f1fe0007f1fc0003c0fc0000000000000000000000000000000000',
);

/// Голова малышки девочки (риг без тела): артборд головы 1024 × 1024
/// (`assets_src/rive/girl/baby/rig_union_girl.png`, `tool/cut_girl_baby.py`).
const HitMask babyHeadGirlFigure = HitMask(
  '00000000000000000000000000000000000000000003f000001ffc00007ffe00'
  '00ffff0000ffff0000ffff00007fff00007fff00007ffc00003ffc00003ffc00'
  '001ff8000001c000000000000000000000000000000000000000000000000000'
  '0000000000000000000000000000000000000000000000000000000000000000',
);

/// Тело сидящей малышки девочки: прямоугольник картинки `baby_sit_girl.webp`.
const HitMask babySitGirlFigure = HitMask(
  '0000000000000000000000000000000001c0600003fff00007fff8000ffffc00'
  '1ffffe003fffff003fffff003fffff803fffff807fffff807fffff803fffff80'
  '3fffff801fffff001fffff803fffffc03fffffc03fffffc07fffffc01fffff80'
  '0ffffe000ffffc000ff1fc0007e0fc0000000000000000000000000000000000',
);
