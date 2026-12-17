import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/widgets/bath_curtain.dart';

/// Шторка ванной из двух половинок (заказчик 03.12): кольца едут по штанге
/// к стенам, первыми трогаются у середины, не обгоняют друг друга и не
/// уходят за наконечники.
void main() {
  const spec = BathCurtainSpec(
    rodAsset: 'rod',
    leftAsset: 'l',
    rightAsset: 'r',
    rod: Rect.fromLTWH(0.15, 0.34, 0.74, 0.03),
    left: Rect.fromLTWH(0.155, 0.345, 0.36, 0.38),
    right: Rect.fromLTWH(0.495, 0.345, 0.38, 0.38),
    leftRings: [0.12, 0.24, 0.33, 0.45, 0.57, 0.70, 0.80, 0.92],
    rightRings: [0.07, 0.19, 0.31, 0.42, 0.53, 0.65, 0.75, 0.86],
    ringWidth: 0.0126,
    stopLeft: 0.171,
    stopRight: 0.875,
  );

  for (final left in [true, false]) {
    final side = left ? 'левая' : 'правая';
    test('$side: закрыта — кольца на своих местах', () {
      final rings = BathCurtain.ringsAt(spec, 0, leftPanel: left);
      final rect = left ? spec.left : spec.right;
      final us = left ? spec.leftRings : spec.rightRings;
      for (var i = 0; i < us.length; i++) {
        expect(rings[i], closeTo((rect.left + us[i] * rect.width) * 941, 0.6));
      }
    });

    test('$side: открыта — кольца пачкой у наконечника', () {
      final rings = BathCurtain.ringsAt(spec, 1, leftPanel: left);
      final w = spec.ringWidth * 941;
      if (left) {
        expect(rings.first, closeTo(spec.stopLeft * 941 + w / 2, 0.6));
      } else {
        expect(rings.last, closeTo(spec.stopRight * 941 - w / 2, 0.6));
      }
      for (var i = 1; i < rings.length; i++) {
        expect(
          rings[i] - rings[i - 1],
          closeTo(w * BathCurtain.bunchGap, 0.6),
        );
      }
    });

    test('$side: кольца не обгоняют друг друга и едут плавно', () {
      List<double>? prev;
      for (var p = 0.0; p <= 1.0001; p += 0.01) {
        final rings = BathCurtain.ringsAt(spec, p, leftPanel: left);
        for (var i = 1; i < rings.length; i++) {
          expect(rings[i] - rings[i - 1], greaterThan(spec.ringWidth * 941));
        }
        if (prev != null) {
          for (var i = 0; i < rings.length; i++) {
            final d = rings[i] - prev[i];
            // к своей стене и без скачков
            expect(left ? d : -d, lessThanOrEqualTo(0.01));
            expect(d.abs(), lessThan(12));
          }
        }
        prev = rings;
      }
    });

    test('$side: первыми трогаются кольца у середины', () {
      final closed = BathCurtain.ringsAt(spec, 0, leftPanel: left);
      final early = BathCurtain.ringsAt(spec, 0.25, leftPanel: left);
      final lead = left ? closed.length - 1 : 0;
      final wall = left ? 0 : closed.length - 1;
      expect((early[lead] - closed[lead]).abs(), greaterThan(20));
      expect((early[wall] - closed[wall]).abs(), lessThan(1));
    });
  }
}
