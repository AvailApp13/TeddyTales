import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';

/// Разбор 11.12, движения (пункты 13, 20–23, 25): свои края смеси у клипа
/// (О5), события петли не идут под клипом и сразу после него (О6),
/// стоячие клипы шага и наклона корпусом сидя не играют — с 12.12 сидя по
/// плитке играет сидячая замена (список по TestFlight, пункты 3.5, 3.8).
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
      // сидячая замена — края смеси той же плитки (разбивка: 0,3 / 0,4 с)
      expect(BearFace.ofClip('idle_bonus_2_seat'), BearFace.bonusEar);
      expect(BearFace.ofClip('idle_bonus_4_seat'), BearFace.bonusStep);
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

    test('сидя: стоячий шаг и стоячее ушко о плечо — никогда, вместо них '
        'сидячая замена; потягивание — только проснувшись', () {
      expect(
        {
          for (final f in BearFace.values)
            if (f.needsStanding) f,
        },
        {BearFace.bonusEar, BearFace.bonusStep},
      );
      // заказчик 12.12 («сидячая замена»): у каждого стоячего — свой
      // сидячий клип, у остальных плиток замены нет
      expect(
        {
          for (final f in BearFace.values)
            if (f.seatedClip != null) f: f.seatedClip,
        },
        {
          BearFace.bonusEar: 'idle_bonus_2_seat',
          BearFace.bonusStep: 'idle_bonus_4_seat',
        },
      );
      // сами по себе сидя не выпадают (только по плитке)
      expect(
        {
          for (final f in BearFace.values)
            if (f.standingPick) f,
        },
        {BearFace.bonusEar, BearFace.bonusStep, BearFace.bonusStretch},
      );
    });
  });

  group('сидя (кухня, кровать, ванна, малыш)', () {
    test(
      'шаг и ушко о плечо — сидячей заменой, потягивание — да (проснулся)',
      () {
        final probe = bearPainterProbe()..seated = true;
        addTearDown(probe.dispose);
        // файл ещё грузится: плитка ждёт его, как любая эмоция; с файлом
        // играет `BearFace.seatedClip` (в файле без него — ничего)
        probe.play(BearFace.bonusStep);
        expect(probe.pending, BearFace.bonusStep);
        expect(probe.owed, isTrue);
        probe.play(BearFace.bonusEar);
        expect(probe.pending, BearFace.bonusEar);
        probe.play(BearFace.bonusStretch);
        expect(probe.pending, BearFace.bonusStretch);
      },
    );

    test('стоя играет всё', () {
      final probe = bearPainterProbe();
      addTearDown(probe.dispose);
      probe.play(BearFace.bonusStep);
      expect(probe.pending, BearFace.bonusStep);
      expect(probe.owed, isTrue);
    });
  });

  // Плитки характера 25–30 (список по TestFlight 12.12, пункты 3.11, 3.13):
  // на счёте заказчика среднее ухода 81–95 % — настроение «радость», и
  // петля характера не играла («сидит, нет действия», «все одинаковые»).
  group('плитка характера и настроение', () {
    bool all(String _) => true;

    test('при особом настроении — настроение, пока характер не плиткой', () {
      expect(
        childLoopName(
          moodPick: 'mood_happy',
          trait: BearTrait.calm,
          traitOverMood: false,
          has: all,
        ),
        'mood_happy',
      );
      expect(
        childLoopName(
          moodPick: 'mood_normal',
          trait: BearTrait.calm,
          traitOverMood: false,
          has: all,
        ),
        'idle_trait_calm',
      );
    });

    test('плитка характера — его петля и при радости, голоде, грусти', () {
      for (final mood in ['mood_happy', 'mood_hungry', 'mood_sad']) {
        for (final trait in BearTrait.values) {
          expect(
            childLoopName(
              moodPick: mood,
              trait: trait,
              traitOverMood: true,
              has: all,
            ),
            'idle_trait_${trait.name}',
            reason: '$mood $trait',
          );
        }
      }
      // петли характера нет в файле — настроение, как было
      expect(
        childLoopName(
          moodPick: 'mood_happy',
          trait: BearTrait.active,
          traitOverMood: true,
          has: (name) => name.startsWith('mood_'),
        ),
        'mood_happy',
      );
    });

    test('решает последняя плитка: настроения снимает, сервер — нет', () {
      final probe = bearPainterProbe();
      addTearDown(probe.dispose);
      probe.setMood('mood_happy', real: true);
      expect(probe.traitOverMood, isFalse);
      probe.setTrait(BearTrait.independent, real: true);
      expect(probe.traitOverMood, isFalse);
      probe.setTrait(BearTrait.reserved); // плитка 30
      expect(probe.traitOverMood, isTrue);
      probe.setMood('mood_sad', real: true); // показатели — не плитка
      expect(probe.traitOverMood, isTrue);
      probe.setMood('mood_hungry'); // плитка 15
      expect(probe.traitOverMood, isFalse);
      probe.setTrait(BearTrait.curious); // плитка 26
      expect(probe.traitOverMood, isTrue);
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
