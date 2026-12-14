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
/// утверждённых клипов ничего не пишется, плитки 46–50 (50 — «Ура» с
/// локтями, локоть-веер).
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
      // локоть (замечание 02.12): порог, предел, деталь и срез по сгибу,
      // веер — как у сборки
      expect(
        kArmElbowGateDeg,
        (fx['elbow_gate_deg'] as List).cast<num>().map((v) => v.toDouble()),
      );
      expect(
        kArmElbowLimitDeg,
        (fx['elbow_limit_deg'] as List).cast<num>().map((v) => v.toDouble()),
      );
      expect(
        kArmElbowShowDeg[0],
        closeTo(fx['elbow_show_deg'][0] as num, 1e-9),
      );
      expect(
        kArmElbowShowDeg[1],
        closeTo(fx['elbow_show_deg'][1] as num, 1e-9),
      );
      expect(kArmElbowCutDeg[0], closeTo(fx['elbow_cut_deg'][0] as num, 1e-9));
      expect(kArmElbowCutDeg[1], closeTo(fx['elbow_cut_deg'][1] as num, 1e-9));
      expect(kArmFanLevels, fx['elbow_fan']);
    });

    test('локоть: деталь и срез рукава — по сгибу, как у сборки', () {
      for (final c
          in (fx['elbow_bends'] as List).cast<Map<String, dynamic>>()) {
        final b = (c['bend'] as num).toDouble();
        expect(
          armElbowShow(b),
          closeTo((c['show'] as num).toDouble(), 1e-8),
          reason: 'сгиб $b°',
        );
        expect(
          armElbowCut(b),
          closeTo((c['cut'] as num).toDouble(), 1e-8),
          reason: 'сгиб $b°',
        );
      }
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
        // локоть: доля сгиба и предел при сгибе ±90°
        expect(
          armElbowGate(th),
          closeTo((c['elbow_gate'] as num).toDouble(), 1e-8),
          reason: 'θ = $th',
        );
        final lim = (c['elbow_limit'] as List).cast<num>();
        expect(armElbowLimit(90, th), closeTo(lim[0].toDouble(), 1e-8));
        expect(armElbowLimit(-90, th), closeTo(lim[1].toDouble(), 1e-8));
      }
    });

    test('локоть: ниже 9° не гнётся, выше 14° — до предела, '
        'сгиб в пределе не трогается', () {
      for (final th in [-5.0, 0.0, 4.0, 8.9, 9.0]) {
        expect(armElbowLimit(60, th), 0, reason: 'θ = $th');
        expect(armElbowLimit(-8, th), 0, reason: 'θ = $th');
      }
      for (final th in [14.0, 30.0, 62.0, 82.0, 100.0, 110.0]) {
        for (final bend in [-4.0, 0.0, 25.0, 62.0, 69.0, 75.0]) {
          expect(armElbowLimit(bend, th), bend, reason: 'θ = $th, φ = $bend');
        }
        expect(armElbowLimit(95, th), 80);
        expect(armElbowLimit(-20, th), -4);
      }
      // между порогами предел растёт плавно, без скачков: smoothstep 80° за
      // 5° — не круче 24° на градус (2,4° на шаг 0,1°)
      var last = 0.0;
      for (var i = 0; i <= 50; i++) {
        final v = armElbowLimit(90, 9 + i * 0.1);
        expect(v, greaterThanOrEqualTo(last));
        expect(v - last, lessThan(2.5));
        last = v;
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

    test('локоть: без сгиба деталь погашена (и в кадр возврата в покой), '
        'при сгибе видна и срез рукава у локтя', () {
      final a = arm();
      var step = a.step(60, 0);
      expect(step.elbowOff, 1);
      expect(step.elbowCut, 0);
      step = a.step(60, 0, bendDeg: 62);
      expect(step.elbowOff, 0);
      expect(step.elbowCut, 1);
      step = a.step(60, 0, bendDeg: 1.75);
      expect(step.elbowOff, 0);
      expect(step.elbowCut, closeTo(0.5, 1e-12));
      // рука разом в покой: `aop_<s>_rest` держит деталь видимой — тут же
      // гасится
      step = a.step(0, 0);
      expect(step.ladder, [('rest', 1.0)]);
      expect(step.elbowOff, 1);
      expect(step.elbowCut, 0);
      // в покое ничего не пишется
      expect(a.step(0, 0).isEmpty, isTrue);
      expect(a.step(0, 0).elbowOff, 0);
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

  group('перехват клипа лапок — гаснет за 0,3 с', () {
    test('сила 1 → 0, ease-out, без скачка за кадр', () {
      expect(pawFadeMix(0), 1);
      expect(pawFadeMix(kPawFadeSeconds), 0);
      expect(pawFadeMix(1), 0);
      var prev = 1.0;
      for (var f = 1; f <= 20; f++) {
        final w = pawFadeMix(f / 60);
        expect(w, lessThanOrEqualTo(prev));
        // за кадр 60 Гц сила падает не больше чем на 0,1 (лапка со 100° —
        // не больше 10°)
        expect(prev - w, lessThan(0.1), reason: 'кадр $f');
        prev = w;
      }
    });

    // Лапка на θf, клип перехвачен: θ = θb·(1 − w) + θf·w, ключица — ритм
    // клипа с силой w; основа бока — покой (петля характера его не ключует)
    // или угол утверждённого клипа. Бок не прыгает ни на краю мёртвой зоны,
    // ни когда клип погас, и после — снова не пишется.
    for (final (thetaF, thetaB, baseSide) in const [
      (100.0, 0.0, 0.0),
      (100.0, 1.43, 0.0),
      (60.0, 2.0, 0.035),
      (3.0, 0.5, 0.0),
    ]) {
      test('θf = $thetaF°, основа $thetaB° / бок +$baseSide', () {
        for (final sign in [1.0, -1.0]) {
          final a = ArmResolver(
            sign: sign,
            sideRotation: -0.93,
            sideX: 102,
            sideY: -8,
          );
          double rhythm(double deg) => math.min(
            0.12 * math.max(deg * math.pi / 180 - math.pi / 6, 0),
            0.12,
          );
          // до перехвата: клип на θf; бок у клипа — по закону или ключ клипа
          var side = -0.93 + sign * math.min(thetaF * math.pi / 180, 0.08);
          final first = a.step(thetaF, sign * rhythm(thetaF));
          side = first.side?.rotation ?? side;
          var maxJump = 0.0;
          for (var f = 1; f <= 30; f++) {
            final w = pawFadeMix(f / 60);
            final th = thetaB * (1 - w) + thetaF * w;
            final clav = sign * rhythm(thetaF) * w;
            final base = -0.93 + sign * baseSide;
            final step = a.step(
              th,
              clav,
              fade: w > 0 ? ArmBase(sideRotation: base, mix: w) : null,
            );
            final now = step.side?.rotation ?? base;
            // «горб» закона (4,58–8°) гаснущая лапка проходит за кадр-два —
            // смешанный с силой клипа, он не дёргает бок
            maxJump = math.max(maxJump, (now - side).abs());
            side = now;
            if (w == 0) {
              expect(now, closeTo(base, 1e-12));
            }
          }
          expect(maxJump, lessThan(0.03), reason: 'знак $sign');
          // после затухания бок снова не пишется
          expect(a.step(thetaB, 0).isEmpty, isTrue);
        }
      });
    }

    test('с основой бок без скачка на краю мёртвой зоны; сила 0 — основа', () {
      final a = ArmResolver(
        sign: 1,
        sideRotation: -0.93,
        sideX: 102,
        sideY: -8,
      );
      const base = ArmBase(sideRotation: -0.93, mix: 0.3);
      final above = a.step(kArmDeadDeg + 1e-9, 0.004, fade: base).side!;
      final below = a.step(kArmDeadDeg - 1e-9, 0.004, fade: base).side!;
      expect(below.rotation!, closeTo(above.rotation!, 1e-6));
      expect(below.x, closeTo(above.x, 1e-6));
      expect(below.y, closeTo(above.y, 1e-6));
      // сила 0 — ровно бок основы, начало кости в покое
      final atBase = a
          .step(1.2, 0, fade: const ArmBase(sideRotation: -0.91, mix: 0))
          .side!;
      expect(atBase.rotation, closeTo(-0.91, 1e-12));
      expect([atBase.x, atBase.y], [102, -8]);
      // клип погас — начало кости в покой один раз, дальше ничего
      final after = a.step(1.2, 0).side!;
      expect(after.rotation, isNull);
      expect([after.x, after.y], [102, -8]);
      expect(a.step(1.2, 0).isEmpty, isTrue);
    });
  });

  group('пока файл грузится', () {
    test('плитка лапок не трогает очередь эмоций', () {
      final p = bearPainterProbe();
      addTearDown(p.dispose);
      p.play(BearFace.pawUpLeft);
      expect(p.pending, isNull);
      expect(p.owed, isFalse);
      p.play(BearFace.joy);
      expect(p.pending, BearFace.joy);
      expect(p.owed, isTrue);
      for (final face in BearFace.values.where((f) => f.paw)) {
        p.play(face);
        expect(p.pending, BearFace.joy, reason: face.name);
      }
    });
  });

  group('плитки 46–50', () {
    test('номера, клипы, подписи по экрану', () {
      const paws = [
        (BearFace.pawUpLeft, 46, 'paw_up_l', 'Лапка слева'),
        (BearFace.pawUpRight, 47, 'paw_up_r', 'Лапка справа'),
        (BearFace.pawUpBoth, 48, 'paw_up_both', 'Обе лапки'),
        (BearFace.pawSweep, 49, 'arm_sweep_test', 'Развёртка лапок'),
        // замечание 02.12: локти сгибаются (локоть-веер)
        (BearFace.pawCheer, 50, 'paw_cheer_both', 'Ура (лапки с локтями)'),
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
      expect(BearFace.values.where((f) => f.paw).length, 5);
      expect(BearFace.confused.paw, isFalse);
    });

    test('лапки — сверх КП (заказчик 11.12): скрыты, жестом не играют', () {
      for (final face in BearFace.values.where((f) => f.paw)) {
        expect(face.isOverKp, isTrue, reason: face.name);
        expect(face.kpStandIn(overKpShown: false), isNull, reason: face.name);
        expect(face.kpStandIn(overKpShown: true), face, reason: face.name);
      }
      expect(
        BearFace.stripFaces(overKpShown: false).where((f) => f.paw),
        isEmpty,
      );
    });

    testWidgets('сверх КП скрыто — в ленте ни лапок, ни их группы', (
      tester,
    ) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: EmotionTestStrip(cue: cue, overKpShown: false),
            ),
          ),
        ),
      );
      // долистать до конца ленты
      final scrollable = find.byType(Scrollable);
      await tester.drag(scrollable, const Offset(-20000, 0));
      await tester.pumpAndSettle();
      for (final face in BearFace.values.where((f) => f.paw)) {
        expect(find.byKey(ValueKey('emotion-test-${face.name}')), findsNothing);
      }
      expect(find.byKey(const ValueKey('emotion-test-treat')), findsOneWidget);
      expect(find.text('Лапки 46–50'), findsNothing);
      // в конце ленты — «Злость» (плитка 33, заказчик 13.12)
      expect(find.text('Злость 33'), findsOneWidget);
    });

    testWidgets('со сверх КП: в ленте — группа «Лапки 46–50», плитки '
        'нажимаются', (tester) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: EmotionTestStrip(cue: cue, overKpShown: true),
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
      final cheer = find.byKey(const ValueKey('emotion-test-pawCheer'));
      await tester.scrollUntilVisible(
        cheer,
        300,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();
      expect(find.text('50'), findsOneWidget);
      expect(find.text('Ура\n(лапки с локтями)'), findsOneWidget);
      expect(find.text('Лапки 46–50'), findsOneWidget);
      await tester.tap(cheer);
      await tester.pump();
      expect(cue.face, BearFace.pawCheer);
    });
  });
}
