import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/baby_idle.dart';
import 'package:teddy_tales/bear/bear_idle_schedule.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';

/// Свой покой малыша стадий 1–2 (КП 4.2; заказчик 12.12 — всё
/// рекомендованное по макету `babyidle`): `docs/baby-stage.md`, «Свой покой
/// малыша».
void main() {
  const nb = BabyIdle.newbornRoom;
  const s2 = BabyIdle.sittingRoom;
  const moods = [
    'mood_normal',
    'mood_happy',
    'mood_sad',
    'mood_hungry',
    'mood_sleepy',
    'mood_dirty',
  ];

  /// Вдох-выдох `idle_calm` при скорости 1 — 6 с.
  double breath(BabyIdle b, String pick) => 6 / b.idleSpeed(pick);

  group('дыхание по возрасту: 6 → 4,5 → 3 с', () {
    test('новорождённый 6 с, малыш 4,5 с — в игровой и на коврике', () {
      expect(breath(nb, 'mood_normal'), closeTo(6, 1e-9));
      expect(breath(s2, 'mood_normal'), closeTo(4.5, 1e-9));
    });

    test('за кухонным столом — 6 с у обоих (заказчик 11.10)', () {
      expect(breath(BabyIdle.newbornTable, 'mood_normal'), closeTo(6, 1e-9));
      expect(breath(BabyIdle.sittingTable, 'mood_normal'), closeTo(6, 1e-9));
    });

    test('настроение меняет темп, как у «ребёнка»; характер — нет', () {
      // новорождённый: дремлет и в радости — 6 с; грусть ×0,8, сонный ×0,75
      expect(breath(nb, 'mood_happy'), closeTo(6, 1e-9));
      expect(breath(nb, 'mood_sad'), closeTo(7.5, 1e-9));
      expect(breath(nb, 'mood_sleepy'), closeTo(8, 1e-9));
      // малыш: радость ×1,15
      expect(s2.idleSpeed('mood_happy'), closeTo(4 / 3 * 1.15, 1e-9));
      expect(breath(s2, 'mood_sleepy'), closeTo(6, 1e-9));
    });
  });

  group('какая петля', () {
    test('новорождённый: в обычном — дрёма (глаза круглые), в радостном — '
        'дремотная улыбка, сонный — сонная петля (п. 31)', () {
      expect(nb.loopFor('mood_normal'), BabyIdle.dozeLoop);
      expect(BabyIdle.isSleepy(BabyIdle.dozeLoop), isTrue);
      expect(nb.dozes('mood_normal'), isTrue);
      // радость — дремотная улыбка своей петлёй (п. 27, 16.12)
      expect(nb.loopFor('mood_happy'), 'mood_sleepy_smile');
      expect(BabyIdle.isSleepy(nb.loopFor('mood_happy')), isTrue);
      expect(nb.loopFor('mood_sad'), 'mood_sad');
      expect(nb.loopFor('mood_hungry'), 'mood_hungry');
      expect(nb.loopFor('mood_sleepy'), 'mood_sleepy');
      expect(nb.loopFor('mood_dirty'), 'mood_dirty');
    });

    test('малыш — петли настроения, в обычном чистый покой, без характера', () {
      for (final m in moods) {
        expect(s2.loopFor(m), m);
      }
    });

    test('дрёма — только в спокойном и радостном новорождённого', () {
      expect(
        [for (final m in moods) nb.dozes(m)],
        [true, true, false, false, false, false],
      );
      expect(moods.any(s2.dozes), isFalse);
    });

    test('дремотная улыбка — своя петля, у малыша её нет (п. 27, 16.12)', () {
      // радость вполсилы поверх сонной петли возвращала обычный глаз
      // наполовину (петля держит все каналы глаз) — купол без среза
      expect(nb.loopFor('mood_happy'), BabyIdle.sleepySmileLoop);
      expect(s2.loopFor('mood_happy'), 'mood_happy');
      expect(BabyIdle.isSleepy('mood_happy'), isFalse);
    });
  });

  group('тише на 40 %', () {
    test('покой новорождённого приглушён, кроме сонного', () {
      expect(
        [for (final m in moods) nb.hush(m)],
        [0.4, 0.4, 0.4, 0.4, 0.0, 0.4],
      );
      expect(moods.every((m) => s2.hush(m) == 0), isTrue);
    });

    test('грусть, голод, «грязнуля» новорождённого — петля 0,6', () {
      expect(nb.loopStrength('mood_sad'), 0.6);
      expect(nb.loopStrength('mood_hungry'), 0.6);
      expect(nb.loopStrength('mood_dirty'), 0.6);
      expect(nb.loopStrength('mood_normal'), 1.0);
      expect(nb.loopStrength('mood_sleepy'), 1.0);
      expect(moods.every((m) => s2.loopStrength(m) == 1), isTrue);
    });
  });

  group('дрёма: клевок раз в 24 с, зевок раз в 36 с', () {
    /// Есть ли в момент t круга round событие петли без тихой копии поверх.
    bool shown(double t, int round) {
      final skip = BabyIdle.dozeSkip(t, round);
      return skip == null || skip.$1 < 1;
    }

    test('клевок (3,83–6,17 с) — во втором круге из двух', () {
      for (final round in [0, 2, 4]) {
        for (var t = 3.83; t <= 6.17; t += 0.1) {
          expect(shown(t, round), isFalse, reason: 'круг $round, $t с');
        }
      }
      expect(BabyIdle.dozeSkip(5.0, 1), isNull);
      expect(BabyIdle.dozeSkip(5.0, 3), isNull);
    });

    test('зевок (8,1–10,2 с) — в третьем круге из трёх', () {
      for (final round in [0, 1, 3, 4]) {
        for (var t = 8.12; t <= 10.18; t += 0.1) {
          expect(shown(t, round), isFalse, reason: 'круг $round, $t с');
        }
      }
      expect(BabyIdle.dozeSkip(9.0, 2), isNull);
      expect(BabyIdle.dozeSkip(9.0, 5), isNull);
    });

    test('за 36 с — один зевок и полтора клевка: 1 и 1 в первых кругах', () {
      final yawns = [for (var r = 0; r < 3; r++) BabyIdle.yawnRound(r)];
      final nods = [for (var r = 0; r < 3; r++) BabyIdle.nodRound(r)];
      expect(yawns.where((y) => y).length, 1);
      expect(nods, [false, true, false]);
    });

    test('копия — с тихого отрезка 10,2–13,87 с (до медленного моргания)', () {
      for (var t = 0.0; t < 12; t += 0.05) {
        final skip = BabyIdle.dozeSkip(t, 0);
        if (skip == null) continue;
        final from = skip.$2;
        expect(from, inInclusiveRange(10.2, 13.8), reason: '$t с');
      }
    });

    test('медленные моргания не закрыты копией (кроме выхода второго)', () {
      // первое 1,87–3,13 — целиком; второе 6,6–8,07 — до 7,5 целиком
      for (var t = 1.87; t <= 3.13; t += 0.05) {
        expect(BabyIdle.dozeSkip(t, 0), isNull, reason: '$t с');
      }
      for (var t = 6.8; t <= 7.5; t += 0.05) {
        expect(BabyIdle.dozeSkip(t, 0)?.$1 ?? 0, 0, reason: '$t с');
      }
    });

    test('вход и выход копии — плавно, без скачка', () {
      var prev = 0.0;
      for (var t = 0.0; t < 12; t += 1 / 60) {
        final w = BabyIdle.dozeSkip(t, 0)?.$1 ?? 0.0;
        expect((w - prev).abs(), lessThan(0.05), reason: '$t с');
        prev = w;
      }
    });
  });

  group('свои движения', () {
    test('новорождённый — без разбивок и эмоций «сам по себе»', () {
      expect(nb.still, isTrue);
      expect(nb.spont, isFalse);
      expect(nb.bonusPool(BearFace.values.where((f) => f.bonus)), isEmpty);
    });

    test('малыш — только «Прислушался» и «Встряхнулся», по настроению', () {
      expect(s2.still, isFalse);
      expect(s2.spont, isTrue);
      expect(s2.bonusPool(BearFace.values.where((f) => f.bonus)), [
        BearFace.bonusListen,
        BearFace.bonusShake,
      ]);
      expect(s2.bonusPool(BearFace.bonusByMood['mood_sleepy']!), [
        BearFace.bonusShake,
      ]);
    });

    test('пауза разбивок малыша 20–40 с, не по характеру', () {
      for (final trait in BearTrait.values) {
        final s = BearIdleSchedule();
        var t = 0.0;
        BearIdlePick? pick;
        while (pick != BearIdlePick.bonus && t < 60) {
          pick = s.step(
            0.1,
            trait: trait,
            busy: false,
            babyRange: BabyIdle.bonusRange,
          );
          t += 0.1;
        }
        expect(t, inInclusiveRange(20, 40.2), reason: trait.name);
      }
    });
  });
}
