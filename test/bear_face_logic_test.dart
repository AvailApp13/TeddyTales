import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_face_logic.dart';

void main() {
  group('EyeBlinkGate (О3: моргание не поверх закрытого глаза)', () {
    test('открытый глаз моргает как обычно', () {
      final gate = EyeBlinkGate();
      expect(gate.step(closed: 0, drop: 0), isFalse);
      expect(gate.step(closed: 0, drop: 2), isFalse);
      expect(gate.step(closed: 0, drop: 4.4), isFalse);
      expect(gate.step(closed: 0, drop: 0), isFalse);
    });

    test('дужки и черта: моргание покоя гасится до своего конца', () {
      final gate = EyeBlinkGate();
      expect(gate.step(closed: 1, drop: 0), isFalse);
      expect(gate.step(closed: 1, drop: 1.1), isTrue);
      // выражение открыло глаз посреди моргания — решение держится
      expect(gate.step(closed: 0, drop: 3.2), isTrue);
      expect(gate.step(closed: 0, drop: 0.7), isTrue);
      // моргание кончилось — следующее решается заново
      expect(gate.step(closed: 0, drop: 0), isFalse);
      expect(gate.step(closed: 0, drop: 1.1), isFalse);
    });

    test('сонная щёлочка (открыт на 40 %) — без моргания покоя', () {
      final gate = EyeBlinkGate();
      expect(gate.step(closed: 0.6, drop: 1.1), isTrue);
    });

    test('прищур чуть-чуть — моргание остаётся', () {
      final gate = EyeBlinkGate();
      expect(gate.step(closed: 0.3, drop: 1.1), isFalse);
    });

    test('моргание, начатое на открытом глазе, не обрывается', () {
      final gate = EyeBlinkGate();
      expect(gate.step(closed: 0, drop: 1.1), isFalse);
      expect(gate.step(closed: 1, drop: 3.2), isFalse);
      expect(gate.step(closed: 1, drop: 0), isFalse);
      expect(gate.step(closed: 1, drop: 1.1), isTrue);
    });
  });

  group('petLeanStep (О7: наклон к пальцу без кувырка)', () {
    const maxLean = 0.05;

    (double, double) run(List<double> frames, {double aim = 1}) {
      var lean = 0.0;
      var v = 0.0;
      for (final dt in frames) {
        (lean, v) = petLeanStep(
          lean: lean,
          velocity: v,
          aim: aim,
          dt: dt,
          maxLean: maxLean,
        );
      }
      return (lean, v);
    }

    test('ровные кадры: доходит до цели без перелёта', () {
      final (lean, v) = run(List.filled(180, 1 / 60));
      expect(lean, closeTo(maxLean, 1e-3));
      expect(v.abs(), lessThan(1e-2));
    });

    test('подвисание: три кадра по 0,15 с и по 0,4 с — не раскачивается', () {
      for (final long in [0.15, 0.4, 2.0]) {
        var lean = 0.0;
        var v = 0.0;
        var worst = 0.0;
        for (final dt in [
          ...List.filled(60, 1 / 60),
          long,
          long,
          long,
          ...List.filled(120, 1 / 60),
        ]) {
          (lean, v) = petLeanStep(
            lean: lean,
            velocity: v,
            aim: 1,
            dt: dt,
            maxLean: maxLean,
          );
          if (lean.abs() > worst) worst = lean.abs();
        }
        expect(worst, lessThanOrEqualTo(1.5 * maxLean + 1e-9));
        expect(lean, closeTo(maxLean, 2e-3));
      }
    });

    test('отпустили: возвращается в покой', () {
      final (lean, _) = run(List.filled(240, 1 / 60), aim: 0);
      expect(lean.abs(), lessThan(1e-6));
    });
  });
}
