import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/game/bath_potty.dart';

/// Горшок малышу стадии 2 (п. 26, заказчик 16.12).
void main() {
  test('слои горшка есть, место — внутри кадра, у героев одно', () {
    for (final layer in [BathPotty.boy, BathPotty.girl]) {
      expect(File(layer.asset).existsSync(), isTrue, reason: layer.asset);
      final r = layer.rect;
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.top, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(1));
      expect(r.bottom, lessThanOrEqualTo(1));
    }
    expect(BathPotty.boy.rect, BathPotty.girl.rect);
    expect(BathPotty.of(BearSkin.girl), BathPotty.girl);
    expect(BathPotty.of(BearSkin.boy), BathPotty.boy);
  });

  test('опора роста — низ дна внутри слоя: дно всё время на полу', () {
    final r = BathPotty.boy.rect;
    final x = BathPotty.base.dx / 941, y = BathPotty.base.dy / 1672;
    expect(x, inInclusiveRange(r.left, r.right));
    expect(y, inInclusiveRange(r.top, r.bottom));
  });

  test('малыш садится ровно на сиденье: мальчик 84, девочка 103 px кадра', () {
    expect(BathPotty.lift(1, BearSkin.boy), 84);
    expect(BathPotty.lift(1, BearSkin.girl), 103);
    // пока сиденье ниже шортиков — на коврике
    expect(BathPotty.lift(0, BearSkin.boy), 0);
    expect(BathPotty.lift(0.4, BearSkin.boy), 0);
    // не выше сиденья, растёт вместе с горшком
    var last = 0.0;
    for (var s = 0.0; s <= 1.06; s += 0.02) {
      final l = BathPotty.lift(s, BearSkin.girl);
      expect(l, greaterThanOrEqualTo(last));
      last = l;
    }
  });

  test('сценка: растёт с отскоком, стоит, уходит в пол, 4,4 с', () {
    expect(BathPotty.scaleAt(0), 0);
    expect(BathPotty.scaleAt(150), inExclusiveRange(0, 1.06));
    expect(BathPotty.scaleAt(BathPotty.growMs.toDouble()), closeTo(1.06, 1e-9));
    expect(BathPotty.scaleAt(BathPotty.settleMs.toDouble()), 1);
    expect(BathPotty.scaleAt(2000), 1);
    expect(BathPotty.scaleAt(4200), inExclusiveRange(0, 1));
    expect(BathPotty.scaleAt(BathPotty.length.toDouble()), 0);
    expect(BathPotty.listenAt, lessThan(BathPotty.laughAt));
    expect(BathPotty.laughAt, lessThan(BathPotty.awayAt));
  });
}
