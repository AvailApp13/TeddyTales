import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/bath_layers.dart';
import 'package:teddy_tales/game/bath_toilet.dart';

/// «В туалет» мальчику стадий 3–5 (п. 29, заказчик 16.12, вариант
/// «облачко», макет `docs/plan-2026-12-12/29-4-toilet-cloud.jpg`).
void main() {
  test('картинки мишка на унитазе есть, место — внутри кадра', () {
    for (final a in [BathToilet.bodyAsset, BathToilet.headAsset]) {
      expect(File(a).existsSync(), isTrue, reason: a);
    }
    final r = BathToilet.rect;
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.top, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(1));
    expect(r.bottom, lessThanOrEqualTo(1));
    // мишка сидит над прежним унитазом: низ картинки — на его крышке
    final t = bathFrontToilet.rect;
    expect(r.bottom, inExclusiveRange(t.top, t.top + t.height * 0.5));
    expect(BathToilet.neck.dx, inExclusiveRange(0, 1));
    expect(BathToilet.neck.dy, inExclusiveRange(0, 1));
  });

  test('облачко — от пояса до низа сиденья, поперёк крышки', () {
    final t = bathFrontToilet.rect;
    final lidLeft = t.left * 941;
    var top = double.infinity, bottom = 0.0, left = double.infinity;
    for (final (x, y, r) in BathToilet.lobes) {
      top = top < y - r ? top : y - r;
      bottom = bottom > y + r ? bottom : y + r;
      left = left < x - r ? left : x - r;
    }
    // плотная часть клуба — до 0,55 радиуса: пояс (≈1040) закрыт
    for (final (_, y, r) in BathToilet.lobes.take(6)) {
      expect(y - 0.55 * r, lessThan(1060));
    }
    expect(top, greaterThan(1000), reason: 'выше пояса облачка нет');
    // ниже — унитаз виден: край облачка выше нижней трети унитаза
    expect(bottom, lessThan((t.top + t.height * 0.7) * 1672));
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
