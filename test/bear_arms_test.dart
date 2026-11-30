import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_arms.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';

/// Поднятые лапки, этап А2 (`docs/paws/plan.md`, п. 2.4, Р6): законы
/// [ArmResolver] — те же, что у сборки (таблица `test/fixtures/
/// arm_ladder.json` пишется `tool/paws/arm_clips.py --fixture`), для
/// утверждённых клипов ничего не пишется, плитки 46–49.
void main() {
  group('законы — как у сборки (test/fixtures/arm_ladder.json)', () {
    final fx =
        jsonDecode(File('test/fixtures/arm_ladder.json').readAsStringSync())
            as Map<String, dynamic>;

    test('постоянные', () {
      expect(kArmDeadDeg, closeTo(fx['dead_deg'] as num, 1e-9));
      expect(
        kArmPoses,
        (fx['poses'] as List).cast<num>().map((p) => p.toInt()),
      );
      expect(kArmFlapDeg, fx['flap_switch_deg']);
      final fill = (fx['fill_deg'] as List).cast<num>();
      expect([kArmFillOnDeg, kArmFillFullDeg], [fill[0], fill[1]]);
      expect(kArmSideCap, fx['side_cap']);
      expect(kArmSideBackDeg, closeTo(fx['side_back_deg'] as num, 1e-9));
    });

    test('лестница, угол кофты, отворот, бок — по углам таблицы', () {
      for (final c in (fx['cases'] as List).cast<Map<String, dynamic>>()) {
        final th = (c['theta'] as num).toDouble();
        final want = (c['ladder'] as List)
            .cast<List>()
            .map((e) => (e[0] as String, (e[1] as num).toDouble()))
            .toList();
        final got = armLadder(th);
        expect(got.length, want.length, reason: 'θ = $th');
        for (var i = 0; i < got.length; i++) {
          expect(got[i].$1, want[i].$1, reason: 'θ = $th');
          expect(got[i].$2, closeTo(want[i].$2, 1e-8), reason: 'θ = $th');
        }
        expect(armFill(th), closeTo((c['fill'] as num).toDouble(), 1e-8));
        expect(armFlapUp(th), c['flap_up']);
        final base = c['side_base'];
        if (base != null) {
          expect(
            armSideBase(th * math.pi / 180),
            closeTo((base as num).toDouble(), 1e-8),
            reason: 'θ = $th',
          );
        }
      }
    });
  });

  group('ArmResolver', () {
    ArmResolver arm([double sign = 1]) =>
        ArmResolver(sign: sign, sideRotation: -0.93, sideX: 102, sideY: -8);

    test('утверждённые клипы (θ до ±3,4°) — ничего не пишется', () {
      for (final sign in [1.0, -1.0]) {
        final a = arm(sign);
        // все утверждённые клипы: от −3,38° («Расстроился») до 2,86°
        // («Потянулся») плюс дыхание; ключица — как в клипах
        for (var i = 0; i <= 2000; i++) {
          final th = 3.4 * math.sin(i * 0.037) * math.cos(i * 0.011);
          final step = a.step(th, 0.05 * math.sin(i * 0.05));
          expect(step.isEmpty, isTrue, reason: 'θ = $th');
        }
        expect(a.active, isFalse);
      }
    });

    test('подъём и опускание: лестница и бок выше мёртвой зоны, один '
        'возврат в покой, переключатели по разу', () {
      final a = arm();
      final thetas = [
        for (var i = 0; i <= 200; i++) i * 0.5,
        for (var i = 200; i >= 0; i--) i * 0.5,
      ];
      var flaps = <bool>[];
      var restores = 0;
      var lastFill = 0.0;
      var wasActive = false;
      for (final th in thetas) {
        final step = a.step(th, 0);
        if (th >= kArmDeadDeg) {
          expect(step.ladder, isNotEmpty, reason: 'θ = $th');
          expect(step.side?.rotation, isNotNull, reason: 'θ = $th');
          expect(a.active, isTrue);
        } else if (wasActive) {
          expect(step.ladder, [('rest', 1.0)]);
          expect(step.side?.rotation, isNull);
          expect([step.side?.x, step.side?.y], [102, -8]);
          restores++;
        } else {
          expect(step.ladder, isEmpty, reason: 'θ = $th');
          expect(step.side, isNull, reason: 'θ = $th');
        }
        wasActive = a.active;
        final up = step.flapUp;
        if (up != null) flaps.add(up);
        final fill = step.fill;
        if (fill != null) {
          expect(th, inInclusiveRange(kArmFillOnDeg, kArmFillFullDeg + 0.5));
          lastFill = fill;
        }
      }
      expect(restores, 1);
      expect(flaps, [true, false]);
      expect(lastFill, 0);
      // в покое снова ничего не пишется
      expect(a.step(0, 0).isEmpty, isTrue);
    });

    test('прерванный клип (рука разом в покой) — всё назад за кадр', () {
      final a = arm();
      a.step(100, 0.12);
      final step = a.step(0, 0);
      expect(step.ladder, [('rest', 1.0)]);
      expect(step.side?.rotation, isNull);
      expect([step.side?.x, step.side?.y], [102, -8]);
      expect(step.flapUp, isFalse);
      expect(step.fill, 0);
      expect(a.step(0, 0).isEmpty, isTrue);
    });

    test('бок держится в мире: подъём ключицы вычитается, начало кости '
        'поворачивается обратно', () {
      for (final sign in [1.0, -1.0]) {
        final a = arm(sign);
        const clav = 0.1;
        final side = a.step(60, sign * clav).side!;
        expect(side.rotation, closeTo(-0.93 + 0 - sign * clav, 1e-12));
        final c = math.cos(-sign * clav);
        final s = math.sin(-sign * clav);
        expect(side.x, closeTo(c * 102 - s * -8, 1e-9));
        expect(side.y, closeTo(s * 102 + c * -8, 1e-9));
        // у края мёртвой зоны бок — как у утверждённых клипов (θ, предел 0,08)
        final edge = arm(sign).step(kArmDeadDeg + 1e-9, 0).side!;
        expect(edge.rotation, closeTo(-0.93 + sign * 0.08, 1e-9));
      }
    });

    test('лестница непрерывна: на границах поз смесь совпадает', () {
      Map<String, double> weights(double th) {
        final w = <String, double>{};
        for (final (k, t) in armLadder(th)) {
          w.updateAll((_, v) => v * (1 - t));
          w[k] = (w[k] ?? 0) + t;
        }
        return w;
      }

      for (final edge in kArmPoses) {
        final lo = weights(edge - 1e-9);
        final hi = weights(edge + 1e-9);
        for (final k in {...lo.keys, ...hi.keys}) {
          expect(lo[k] ?? 0, closeTo(hi[k] ?? 0, 1e-6), reason: '$edge° $k');
        }
      }
    });
  });

  group('плитки 46–49', () {
    test('номера, клипы, подписи по экрану', () {
      const paws = [
        (BearFace.pawUpLeft, 46, 'paw_up_l', 'Лапка слева'),
        (BearFace.pawUpRight, 47, 'paw_up_r', 'Лапка справа'),
        (BearFace.pawUpBoth, 48, 'paw_up_both', 'Обе лапки'),
        (BearFace.pawSweep, 49, 'arm_sweep_test', 'Развёртка лапок'),
      ];
      for (final (face, n, clip, label) in paws) {
        expect(face.index + 1, n);
        expect(face.clip, clip);
        expect(face.label, label);
        expect(face.labelFor(BearSkin.girl), label);
        expect(face.paw, isTrue);
        expect(face.approved, isFalse);
        expect(face.bonus, isFalse);
        expect(face.mood, isNull);
        expect(face.trait, isNull);
      }
      expect(BearFace.values.where((f) => f.paw).length, 4);
      expect(BearFace.confused.paw, isFalse);
    });

    testWidgets('в ленте — группа «Лапки 46–49», плитки нажимаются', (
      tester,
    ) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: EmotionTestStrip(cue: cue),
            ),
          ),
        ),
      );
      final tile = find.byKey(const ValueKey('emotion-test-pawUpLeft'));
      await tester.scrollUntilVisible(
        tile,
        300,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();
      expect(find.text('46'), findsOneWidget);
      expect(find.text('Лапка\nслева'), findsOneWidget);
      await tester.tap(tile);
      await tester.pump();
      expect(cue.face, BearFace.pawUpLeft);
      final sweep = find.byKey(const ValueKey('emotion-test-pawSweep'));
      await tester.scrollUntilVisible(
        sweep,
        300,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();
      expect(find.text('Развёртка\nлапок'), findsOneWidget);
      expect(find.text('Лапки 46–49'), findsOneWidget);
    });
  });
}
