import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_face_logic.dart';

void main() {
  group('EyeBlinkGate (О3; листы 12.12 — А1, А2)', () {
    // кадры моргания `idle_life` (опускание бусины px, прозрачность бусины)
    const single = [
      (0.0, 1.0),
      (1.1, 1.0),
      (3.2, 1.0),
      (4.4, 0.0),
      (4.4, 0.0),
      (3.7, 1.0),
      (2.2, 1.0),
      (0.7, 1.0),
      (0.0, 1.0),
    ];
    // двойное моргание: между двумя бусина видна, опускание не до нуля
    const twice = [
      (1.1, 1.0),
      (3.2, 1.0),
      (4.4, 0.0),
      (4.4, 0.0),
      (4.0, 0.5),
      (3.7, 1.0),
      (2.2, 1.0),
      (1.1, 1.0), // низшая точка между морганиями
      (2.2, 1.0), // второе начинается
      (3.2, 1.0),
      (4.4, 0.0),
      (4.0, 0.5),
      (2.2, 1.0),
      (0.7, 1.0),
      (0.0, 1.0),
    ];

    List<bool> run(
      EyeBlinkGate gate,
      List<(double, double)> frames,
      bool Function(int i) mute,
    ) => [
      for (var i = 0; i < frames.length; i++)
        gate.step(mute: mute(i), drop: frames[i].$1, bead: frames[i].$2),
    ];

    test('открытый глаз моргает как обычно', () {
      final out = run(EyeBlinkGate(), single, (_) => false);
      expect(out, everyElement(isFalse));
    });

    test('решение — в начале моргания и держится до его конца', () {
      // клип с лицом начался посреди моргания — моргание доигрывает
      final late = run(EyeBlinkGate(), single, (i) => i >= 3);
      expect(late, everyElement(isFalse));
      // клип с лицом играл в начале — моргание гаснет целиком, даже если
      // клип кончился раньше моргания
      final early = run(EyeBlinkGate(), single, (i) => i <= 1);
      expect(early.sublist(1, 8), everyElement(isTrue));
      expect(early.last, isFalse);
    });

    test('клип с лицом посреди моргания — моргание гаснет сразу (п. 2 '
        'списка 12.12)', () {
      // клип сплющивает обёртку, черта моргания в ней сплющилась бы в
      // ничто — глаз пропадал на 2–3 кадра
      final gate = EyeBlinkGate();
      final out = [
        for (var i = 0; i < single.length; i++)
          gate.step(
            mute: i >= 3,
            drop: single[i].$1,
            bead: single[i].$2,
            cut: i >= 3,
          ),
      ];
      expect(out.sublist(0, 3), everyElement(isFalse));
      expect(out.sublist(3, 8), everyElement(isTrue));
    });

    test('двойное моргание решается дважды', () {
      // клип начался между морганиями: первое доигрывает, второе гаснет
      final out = run(EyeBlinkGate(), twice, (i) => i >= 6);
      expect(out.sublist(0, 8), everyElement(isFalse));
      expect(out.sublist(8, 14), everyElement(isTrue));
      expect(out.last, isFalse);
      // и наоборот: под клипом первое гаснет, клип кончился — второе видно
      final back = run(EyeBlinkGate(), twice, (i) => i < 6);
      expect(back.sublist(0, 8), everyElement(isTrue));
      expect(back.sublist(8, 14), everyElement(isFalse));
    });

    test('когда гасить: клип с лицом, закрытый глаз, прищур', () {
      bool mute({
        bool face = false,
        double loop = 0,
        double now = 0,
        double height = 1,
      }) => EyeBlinkGate.muteFor(
        faceClip: face,
        closedLoop: loop,
        closedNow: now,
        height: height,
      );
      expect(mute(), isFalse);
      expect(mute(face: true), isTrue);
      // край клипа: датчик клипа 0,67 × сила края 0,56 = 0,38 < 0,4, а
      // глаз петли до клипа — щёлочка 0,6 (А2)
      expect(mute(loop: 0.6, now: 0.38), isTrue);
      expect(mute(now: 0.6), isTrue);
      expect(mute(loop: 0.3, now: 0.3), isFalse);
      // обёртка бусины сплющена прищуром — черта моргания стала бы волоском
      expect(mute(height: 0.2), isTrue);
      expect(mute(height: 0.8), isFalse);
    });
  });

  group('EyeMarkGate (список по TestFlight 12.12, п. 2)', () {
    test('черт нет — ничего не класть', () {
      final gate = EyeMarkGate();
      expect(gate.step(arc: 0, line: 0), isNull);
      expect(gate.step(arc: 0.0005, line: 0), isNull);
    });

    test('в смеси — один вид глаза: бледная черта — бусина, почти непрозрачная '
        '— черта', () {
      final gate = EyeMarkGate();
      expect(gate.step(arc: 0.5, line: 0), EyeKind.bead);
      expect(gate.step(arc: 0.89, line: 0), EyeKind.bead);
      expect(gate.step(arc: 0.9, line: 0), EyeKind.arc);
      expect(gate.step(arc: 1, line: 0), EyeKind.arc);
      final sleepy = EyeMarkGate();
      expect(sleepy.step(arc: 0, line: 0.95), EyeKind.line);
    });

    test('дужка и черта сна вместе — та, что заметнее', () {
      final gate = EyeMarkGate();
      expect(gate.step(arc: 0.95, line: 0.3), EyeKind.arc);
      // черта сна догоняет — дужка держится, пока та не заметнее на 0,1
      expect(gate.step(arc: 0.85, line: 0.9), EyeKind.arc);
      expect(gate.step(arc: 0.8, line: 0.95), EyeKind.line);
      expect(gate.step(arc: 0.95, line: 0.9), EyeKind.line);
    });

    test('бусина сплющилась почти в ничто — черта, даже бледная', () {
      final gate = EyeMarkGate();
      expect(gate.step(arc: 0, line: 0.3, bead: 0.5), EyeKind.bead);
      expect(gate.step(arc: 0, line: 0.3, bead: 0.03), EyeKind.line);
      // держится, пока бусина не подрастёт до нити закрытого глаза
      expect(gate.step(arc: 0, line: 0.3, bead: 0.06), EyeKind.line);
      expect(gate.step(arc: 0, line: 0.3, bead: 0.08), EyeKind.bead);
      // совсем бледная черта над нитью — всё ещё бусина
      final faint = EyeMarkGate();
      expect(faint.step(arc: 0.03, line: 0, bead: 0.01), EyeKind.bead);
    });

    test('у порога не дрожит (гистерезис)', () {
      final gate = EyeMarkGate();
      expect(gate.step(arc: 0.92, line: 0), EyeKind.arc);
      expect(gate.step(arc: 0.85, line: 0), EyeKind.arc, reason: 'ещё заметна');
      expect(gate.step(arc: 0.7, line: 0), EyeKind.bead);
      expect(gate.step(arc: 0.85, line: 0), EyeKind.bead);
      expect(gate.step(arc: 0, line: 0), isNull);
      expect(gate.step(arc: 0.85, line: 0), EyeKind.bead);
    });
  });

  group('Г: глаза клипа и ранний выход (листы 12.12)', () {
    test('разница глаз — закрытость, высота, сдвиг в высотах бусины', () {
      const a = EyeLook(closed: 0, height: 1, drop: 415.3);
      expect(a.differenceTo(a), 0);
      expect(
        a.differenceTo(const EyeLook(closed: 0.2, height: 1, drop: 415.3)),
        closeTo(0.2, 1e-9),
      );
      expect(
        a.differenceTo(const EyeLook(closed: 0, height: 0.4, drop: 415.3)),
        closeTo(0.6, 1e-9),
      );
      expect(
        a.differenceTo(const EyeLook(closed: 0, height: 1, drop: 423.8)),
        closeTo(0.5, 1e-9),
      );
    });

    test('где глаза начинают возвращаться к покою', () {
      // «Ушко о плечо», 2,4 с: дужки до 1,77 с, к 1,90 с глаза в покое
      const step = 1 / 30;
      final dev = <double>[];
      for (var t = 2.4; t >= -1e-9; t -= step) {
        final u = ((t - 1.77) / 0.13).clamp(0.0, 1.0);
        dev.add(1 - u);
      }
      final (from, to) = eyesReturn(dev, 2.4, step)!;
      expect(from, closeTo(1.77, step));
      expect(to, closeTo(1.90, step));
      // глаза клипа всё время как в покое
      expect(eyesReturn(List.filled(20, 0.0), 2.4, step), isNull);
    });

    test('окно раннего выхода — вокруг места, где глаза открываются', () {
      final win = earlyExitWindow(eyesBack: 1.77, duration: 2.4, normalOut: 0.4)!;
      expect(win.$1, closeTo(1.47, 1e-9));
      expect(win.$2, closeTo(1.87, 1e-9));
      // `pet_out`: глаза открываются с 0,2 с — гаснет с самого начала
      final out = earlyExitWindow(eyesBack: 0.2, duration: 1.0, normalOut: 0)!;
      expect(out.$1, 0);
      expect(out.$2, closeTo(0.3, 1e-9));
      // глаза открываются в самом конце — обычного выхода хватает
      expect(
        earlyExitWindow(eyesBack: 2.3, duration: 2.4, normalOut: 0.4),
        isNull,
      );
      // «Прислушался»: глаза покоя с 1,3 с из 2,8 — дальше клип по замыслу
      // смотрит распахнутыми, на середине не обрезается
      expect(
        earlyExitWindow(eyesBack: 1.3, duration: 2.8, normalOut: 0.4),
        isNull,
      );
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
