import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';

/// Разбор 11.12, движения (пункты 13, 20–23, 25): свои края смеси у клипа
/// (О5), события петли не идут под клипом и сразу после него (О6),
/// разбивки во весь рост не играют сидя.
void main() {
  group('края клипа (О5)', () {
    test(
      '«Вздрогнул» входит почти сразу: рывок на 3–6 кадре виден целиком',
      () {
        const f = BearFace.startle;
        expect(f.blendIn, 0.03);
        expect(f.blendOut, 0.35);
        // первый кадр (1/60 с) — больше половины, со второго — полная сила
        expect(
          clipEdgeWeight(1 / 60, 1.1, f.blendIn, f.blendOut!),
          greaterThan(0.5),
        );
        expect(clipEdgeWeight(2 / 60, 1.1, f.blendIn, f.blendOut!), 1.0);
        // пик рывка (кадр 5) — в полную силу; было 0,12
        expect(clipEdgeWeight(5 / 60, 1.1, f.blendIn, f.blendOut!), 1.0);
      },
    );

    test('разбивки — 0,3 с на вход и 0,4 с на выход, остальные как были', () {
      for (final f in BearFace.values) {
        if (f.bonus) {
          expect(f.blendIn, 0.3, reason: f.name);
          expect(f.blendOut, 0.4, reason: f.name);
        } else if (f != BearFace.startle) {
          expect(f.blendIn, 0.35, reason: f.name);
          expect(f.blendOut, isNull, reason: f.name);
        }
      }
    });

    test('вход и выход перекрываются — без скачка силы', () {
      // короткий клип: вход 0,35, выход 0,52 (как у прежнего «Вздрогнул»)
      for (final (dur, a, b) in [
        (0.7, 0.35, 0.52),
        (1.1, 0.03, 0.35),
        (0.5, 0.35, 0.35),
        (3.0, 0.3, 0.4),
      ]) {
        var prev = clipEdgeWeight(0, dur, a, b);
        for (var t = 1 / 60; t <= dur; t += 1 / 60) {
          final w = clipEdgeWeight(t, dur, a, b);
          // за кадр сила меняется не больше, чем на самом крутом месте
          // своей кривой (у входа 0,03 с — один кадр до полной силы)
          // (наибольший наклон плавной кривой — меньше 1,8)
          final limit = a < 0.05 && t <= 2 / 60
              ? 1.0
              : 1.8 / 60 / (a < b ? (a < 0.05 ? b : a) : b);
          expect(
            (w - prev).abs(),
            lessThanOrEqualTo(limit),
            reason: 'dur $dur t $t',
          );
          prev = w;
        }
        expect(clipEdgeWeight(dur, dur, a, b), 0.0);
        expect(clipEdgeWeight(0, dur, a, b), 0.0);
      }
    });

    test('клип плитки находится по имени', () {
      expect(BearFace.ofClip('pet_startle'), BearFace.startle);
      expect(BearFace.ofClip('idle_bonus_1'), BearFace.bonusStretch);
      expect(BearFace.ofClip('idle_bonus_6'), BearFace.bonusSigh);
      expect(BearFace.ofClip('reaction_trait_active_touch'), isNull);
    });
  });

  group('дыхание покоя и посадка', () {
    test('дыхание покоя тише под «Потянулся», «Прислушался», «Вздохнул»', () {
      expect(
        {
          for (final f in BearFace.values)
            if (f.quietBreath) f,
        },
        {BearFace.bonusStretch, BearFace.bonusListen, BearFace.bonusSigh},
      );
    });

    test(
      'сидя: шаг и ушко о плечо — никогда, потягивание — только проснувшись',
      () {
        expect(
          {
            for (final f in BearFace.values)
              if (f.needsStanding) f,
          },
          {BearFace.bonusEar, BearFace.bonusStep},
        );
        expect(
          {
            for (final f in BearFace.values)
              if (f.standingPick) f,
          },
          {BearFace.bonusEar, BearFace.bonusStep, BearFace.bonusStretch},
        );
      },
    );
  });

  group('сидя (кухня, кровать, ванна)', () {
    test('шаг и ушко о плечо не начинаются, потягивание — да (проснулся)', () {
      final probe = bearPainterProbe()..seated = true;
      addTearDown(probe.dispose);
      probe.play(BearFace.bonusStep);
      expect(probe.pending, isNull);
      expect(probe.owed, isFalse);
      probe.play(BearFace.bonusEar);
      expect(probe.pending, isNull);
      probe.play(BearFace.bonusStretch);
      expect(probe.pending, BearFace.bonusStretch);
    });

    test('стоя играет всё', () {
      final probe = bearPainterProbe();
      addTearDown(probe.dispose);
      probe.play(BearFace.bonusStep);
      expect(probe.pending, BearFace.bonusStep);
      expect(probe.owed, isTrue);
    });
  });

  // Пробуждение (КП 4.3, 12.12): глаза открываются 0,8 с (было 0,3 с —
  // распахивались разом), первое движение ждёт, пока мишка проснётся.
  group('пробуждение в кровати', () {
    test('разбудили — просыпается 0,8 с, эмоция ждёт открытых глаз', () {
      final probe = bearPainterProbe()..seated = true;
      addTearDown(probe.dispose);
      probe.setAsleep(true, instant: true);
      expect(probe.waking, isFalse);
      probe.setAsleep(false);
      expect(probe.waking, isTrue);
      probe.play(BearFace.bonusStretch);
      expect(probe.pending, BearFace.bonusStretch);
      expect(probe.owed, isTrue);
      probe.advanceSleep(0.5);
      expect(probe.waking, isTrue);
      probe.advanceSleep(0.31);
      expect(probe.waking, isFalse);
    });

    test('уложили снова, пока просыпался, — ждавшая эмоция снята', () {
      final probe = bearPainterProbe()..seated = true;
      addTearDown(probe.dispose);
      probe
        ..setAsleep(true, instant: true)
        ..setAsleep(false)
        ..play(BearFace.bonusStretch)
        ..setAsleep(true);
      expect(probe.pending, isNull);
      expect(probe.waking, isFalse);
    });
  });

  group('события петли (О6)', () {
    test('сонная петля: зевок, клевок и медленное моргание — не тихо', () {
      expect(loopQuietAt('mood_sleepy', 8.5), isFalse); // зевок
      expect(loopQuietAt('mood_sleepy', 5.0), isFalse); // клевок
      expect(loopQuietAt('mood_sleepy', 2.5), isFalse); // моргание
      expect(loopQuietAt('mood_sleepy', 1.5), isFalse); // моргание через 0,3 с
      expect(loopQuietAt('mood_sleepy', 11.0), isTrue);
      expect(loopQuietAt('mood_sleepy', 23.0), isTrue); // следующий круг
      expect(loopQuietAt('mood_sleepy', 0.9), isTrue);
    });

    test('петля без событий тиха всегда', () {
      for (var t = 0.0; t < 12; t += 0.25) {
        expect(loopQuietAt('mood_normal', t), isTrue);
      }
      expect(loopQuietSpan('mood_normal'), isNull);
    });

    test('тихий отрезок — самый длинный промежуток между событиями', () {
      final (from, len) = loopQuietSpan('mood_sleepy')!;
      expect(from, closeTo(10.4, 1e-9));
      expect(len, closeTo(3.4, 1e-9));
      for (final loop in kLoopEvents.keys) {
        final (a, n) = loopQuietSpan(loop)!;
        expect(n, greaterThan(1.0), reason: loop);
        // внутри отрезка нет ни одного события
        for (var t = a + 0.01; t < a + n - 0.01; t += 0.05) {
          expect(loopQuietAt(loop, t, lead: 0), isTrue, reason: '$loop $t');
        }
      }
    });
  });
}
