import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/screens/home_screen.dart';
import 'package:teddy_tales/widgets/baby_body.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Взрослый мишка («ребёнок»: мальчик с 3-й стадии, девочка на всех) — на
/// 15 % мельче только в игровой и стоя в ванной (заказчик 07.12, макет
/// «−15 %»). Кухня, спальня и малыш стадий 1–2 — прежнего размера. Стопы —
/// на прежней линии пола.
///
/// Без рига: только геометрия. Место мишка в ванной на настоящей сцене —
/// `bath_scene_test.dart`.
void main() {
  // экраны проверки: 375×667, 430×932, 360×800 и планшет 820×1180
  const phones = [Size(375, 667), Size(430, 932), Size(360, 800)];
  const tablet = Size(820, 1180);

  List<(String, RoomFrame)> framesOf(RoomKind room) => [
    for (final s in phones) ('$s', RoomFrame.of(s, room)),
    ('$tablet планшет', RoomFrame.of(tablet, room, tablet: true)),
  ];

  double feetOf(RoomFrame f) => f.bearTop + grownBearFeet * f.bearHeight;

  test('коэффициент — 0,85; стопы «ребёнка» — 978 из 1024 артборда', () {
    expect(kGrownBearScale, 0.85);
    expect(grownBearFeet * 1024, BabyBody.childFeet);
    // общий рост не тронут — от него берут кухня, спальня и малыш
    expect(bearScreenHeight, 0.50);
  });

  for (final room in [RoomKind.nursery, RoomKind.bath]) {
    for (final (name, f) in framesOf(room)) {
      test('${room.name}, $name: ×0,85 вокруг стоп', () {
        expect(f.grownBearHeight, closeTo(f.bearHeight * 0.85, 1e-9));
        final box = f.grownBearBox;
        expect(box.height, closeTo(f.grownBearHeight, 1e-9));
        expect(box.width, closeTo(1.2 * box.height, 1e-9));
        expect(box.center.dx, closeTo(f.bearCenterX, 1e-9));
        expect(box.top, closeTo(f.grownBearTop, 1e-9));
        // подошвы на той же линии, что при прежнем росте: не поднялись
        expect(box.top + grownBearFeet * box.height, closeTo(feetOf(f), 1e-9));
        // и макушка ниже прежней на 15 % роста до стоп
        expect(
          box.top - f.bearTop,
          closeTo(0.15 * grownBearFeet * f.bearHeight, 1e-9),
        );
      });
    }
  }

  for (final room in [RoomKind.kitchen, RoomKind.bedroom]) {
    for (final (name, f) in framesOf(room)) {
      test('${room.name}, $name: рост и полосы мишка — прежние', () {
        // кухня и спальня берут [RoomFrame.bearHeight] / свои доли кадра —
        // взрослый коэффициент их не касается
        final screen = name.contains('планшет')
            ? f.bearHeight / bearScreenHeight
            : f.scene.height;
        expect(f.bearHeight, closeTo(screen * bearScreenHeight, 1e-9));
        expect(f.bearTop, closeTo(f.standY - f.bearHeight, 1e-9));
        for (final slice in f.bearSlices) {
          expect(slice.top, greaterThanOrEqualTo(f.bearTop - 1e-9));
        }
      });
    }
  }

  group('Игровая: облачко и сцена роста', () {
    for (final (name, f) in framesOf(RoomKind.nursery)) {
      test('$name: облачко «ребёнка» — у головы нового роста', () {
        final spot = speechBubbleSpot(f, BabyLook.child);
        final h = f.grownBearHeight;
        final top = f.grownBearTop;
        expect(spot.top, closeTo(top + 0.035 * h, 1e-9));
        expect(spot.right, closeTo(f.bearCenterX - 0.14 * h, 1e-9));
        // хвостик — к левому боку капюшона на уровне ушей
        expect(spot.tail.dx, closeTo(f.bearCenterX - 0.195 * h, 1e-9));
        expect(spot.tail.dy, closeTo(top + 0.24 * h, 1e-9));
        // облачко стоит ниже прежнего ровно на столько же, на сколько
        // опустилась макушка, и не заходит на мишка
        final old = f.bearTop + 0.035 * f.bearHeight;
        expect(spot.top, greaterThan(old));
        expect(spot.right, lessThan(f.bearCenterX - 0.11 * h));
      });

      test('$name: облачко малыша — на прежнем месте', () {
        for (final look in [BabyLook.newborn, BabyLook.sitting]) {
          final spot = speechBubbleSpot(f, look);
          expect(spot.top, f.bearTop + 0.035 * f.bearHeight);
          expect(spot.right, f.bearCenterX - 0.14 * f.bearHeight);
          expect(spot.tail, NurseryBaby.tailPoint(f));
        }
      });

      test('$name: коробка роста «ребёнка» — новый рост, низ на стопах', () {
        final box = growthBoxOf(f, BabyLook.child);
        final h = f.grownBearHeight;
        expect(box.bottom, closeTo(feetOf(f), 1e-9));
        expect(box.top, closeTo(f.grownBearTop + 0.02 * h, 1e-9));
        expect(box.width, closeTo(0.551 * h, 1e-9));
        // малыш — прежняя коробка по его телу и голове
        final baby = growthBoxOf(f, BabyLook.sitting);
        expect(
          baby.bottom,
          closeTo(
            NurseryBaby.toScene(f, Offset(0, BabyBody.sitBox.bottom)).dy,
            1e-6,
          ),
        );
      });
    }
  });
}
