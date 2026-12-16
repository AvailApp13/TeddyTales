import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/game/bath_layers.dart';
import 'package:teddy_tales/game/bath_toilet.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// «В туалет» «ребёнку» стадий 3–5: мальчик (п. 29, 32) и девочка (п. 34),
/// заказчик 16.12, вариант «облачко», макеты `29-4-toilet-cloud.jpg`,
/// `32-1-toilet-match-mock.jpg`, `34-1-girl-toilet-mock.jpg`.
void main() {
  const screens = [
    Size(402, 874),
    Size(375, 667),
    Size(430, 932),
    Size(360, 800),
  ];

  test('картинки обоих героев есть, замеры — внутри слоя', () {
    for (final sit in [BathToilet.boy, BathToilet.girl]) {
      for (final a in [sit.bodyAsset, sit.headAsset]) {
        expect(File(a).existsSync(), isTrue, reason: a);
      }
      final s = sit.size;
      expect(sit.seat.dx, inExclusiveRange(0, s.width));
      expect(sit.seat.dy, inExclusiveRange(s.height * 0.9, s.height));
      expect(sit.eyeY, lessThan(sit.hemY));
      expect(sit.hemY, lessThan(sit.seat.dy));
      expect(sit.neck.dx, inExclusiveRange(0, 1));
      expect(sit.neck.dy, inExclusiveRange(0, 1));
    }
    expect(BathToilet.of(BearSkin.boy), same(BathToilet.boy));
    expect(BathToilet.of(BearSkin.girl), same(BathToilet.girl));
  });

  test('размер — от стоящего ×0,92, растёт со стадией; сидит на крышке, '
      'целиком на экране', () {
    for (final size in screens) {
      final frame = RoomFrame.of(size, RoomKind.bath);
      final t = bathFrontToilet.rect;
      final lidTop = frame.rect.top + t.top * frame.rect.height;
      for (final sit in [BathToilet.boy, BathToilet.girl]) {
        double? prev;
        for (final k in kGrownBearScale.values) {
          final stand = frame.grownBearBox(k);
          final p = BathToilet.place(
            sit,
            stand: stand,
            frame: frame.rect,
            sceneWidth: size.width,
          );
          final s = p.rect.height / sit.size.height;
          // глаза → сиденье у сидящего не больше, чем у рига ×0,92
          final rig = stand.height / 1024;
          expect(
            (sit.seat.dy - sit.eyeY) * s,
            greaterThanOrEqualTo(BathToilet.rigEyeToSeat * rig * 0.92 - 0.01),
          );
          expect(s * BathToilet.perRig / rig, closeTo(0.92, 1e-9));
          // сиденье — не выше крышки, справа ничего не срезано
          final seatY = p.rect.top + sit.seat.dy * s;
          expect(seatY, greaterThanOrEqualTo(lidTop - 1), reason: '$size');
          expect(p.rect.right, lessThanOrEqualTo(size.width + 0.01));
          // облачко закрывает сидящего от пояса и низ целиком
          final f = frame.rect.width / 941;
          final waist = (p.rect.top + sit.hemY * s - frame.rect.top) / f;
          final bottom = (seatY - frame.rect.top) / f;
          final cloudTop = 1028 + p.cloudDy;
          final cloudCore = 1211 + p.cloudDy;
          expect(cloudTop, lessThan(waist + 1), reason: '$size $k');
          expect(cloudCore, greaterThanOrEqualTo(bottom + 19.9));
          if (prev != null) expect(p.rect.height, greaterThan(prev));
          prev = p.rect.height;
        }
      }
    }
  });

  test('ванная на длинном экране: «ребёнок» ростом как в игровой (п. 33)', () {
    const size = Size(402, 874);
    final nursery = RoomFrame.of(size, RoomKind.nursery);
    final bath = RoomFrame.of(size, RoomKind.bath);
    expect(bath.fitted, isTrue);
    for (final k in kGrownBearScale.values) {
      final n = nursery.grownBearBox(k);
      final b = bath.grownBearBox(k);
      expect(b.height, closeTo(n.height, 1e-9));
      // стопы на коврике: дальний край коврика — y 1279 из 1672
      final sole = b.top + grownBearFeet * b.height;
      final rugFar = bath.rect.top + 1279 / 1672 * bath.rect.height;
      expect(sole, greaterThan(rugFar));
      expect(sole, lessThan(bath.rect.bottom));
      // сдвиг верха при смене комнат — не больше 7 % экрана
      expect((b.top - n.top).abs() / size.height, lessThan(0.07));
    }
    // на 375 × 667 (16:9) ванная по-прежнему — по высоте, рост прежний
    final short = RoomFrame.of(const Size(375, 667), RoomKind.bath);
    expect(short.fitted, isFalse);
    expect(short.grownBearHeight(1), short.bearHeight);
  });

  test('облачко — от пояса до низа сиденья, поперёк крышки', () {
    final t = bathFrontToilet.rect;
    final lidLeft = t.left * 941;
    var top = double.infinity, left = double.infinity;
    for (final (x, y, r) in BathToilet.lobes) {
      top = top < y - r ? top : y - r;
      left = left < x - r ? left : x - r;
    }
    expect(top, greaterThan(1000), reason: 'выше пояса облачка нет');
    expect(left, lessThan(lidLeft), reason: 'крышка закрыта целиком');
  });

  test('сценка: тает → облачко → сидит → пых → снова стоит, 3,4 с', () {
    expect(BathToilet.standOpacity(0), 1);
    expect(BathToilet.standOpacity(BathToilet.vanishMs.toDouble()), 0);
    expect(BathToilet.standOpacity(2000), 0);
    expect(BathToilet.standOpacity(BathToilet.length.toDouble()), 1);
    // на унитазе он только внутри облачка
    for (var ms = 0.0; ms <= BathToilet.length; ms += 25) {
      final (level, _) = BathToilet.cloudAt(ms);
      if (BathToilet.sitOpacity(ms) > 0) {
        expect(level, greaterThan(0.4), reason: '$ms мс');
      }
      // одновременно двух мишек нет: стоящий проявляется, когда сидящий
      // растаял
      expect(
        BathToilet.sitOpacity(ms) > 0 && BathToilet.standOpacity(ms) > 0,
        isFalse,
        reason: '$ms мс',
      );
    }
    expect(BathToilet.sitOpacity(1000), 1);
    expect(BathToilet.cloudAt(1000), (1.0, 0.0));
    expect(BathToilet.cloudAt(BathToilet.length.toDouble()).$1, 0);
    // голова наклоняется и возвращается, гигиена — пока сидит
    expect(BathToilet.headTilt(0), 0);
    expect(BathToilet.headTilt(1700), BathToilet.tilt);
    expect(BathToilet.headTilt(BathToilet.tiltBackMs.toDouble()), 0);
    expect(BathToilet.sitOpacity(BathToilet.creditAt.toDouble()), 1);
    expect(BathToilet.creditAt, lessThan(BathToilet.puffAt));
  });
}
