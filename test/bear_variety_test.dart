import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_life.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/bear/bear_variety.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
import 'package:teddy_tales/widgets/play_scene.dart';

/// Генератор с заданными значениями `nextDouble` (по кругу).
class _Seq implements math.Random {
  _Seq(this.values);
  final List<double> values;
  int _i = 0;
  @override
  double nextDouble() => values[_i++ % values.length];
  @override
  bool nextBool() => nextDouble() < 0.5;
  @override
  int nextInt(int max) => (nextDouble() * max).floor();
}

/// Сколько раз подряд выпадало одно и то же — наибольшая серия.
int _longestRun(List<bool> picks) {
  var best = 0, run = 0;
  bool? prev;
  for (final p in picks) {
    run = p == prev ? run + 1 : 1;
    prev = p;
    best = math.max(best, run);
  }
  return best;
}

/// Разные реакции (КП 4.7, заказчик 12.12 по макету `variety`).
void main() {
  group('выбор варианта', () {
    test('первый раз после запуска — основной (утверждённый)', () {
      final p = VariantPicker(_Seq([0.0]), secondChance: 0.5);
      expect(p.pickSecond(), isFalse);
      expect(p.pickSecond(), isTrue, reason: 'дальше — наугад');
    });

    test('тап и бутылочка: второй ≈ 40 %, дважды подряд не выпадает, '
        'одно и то же не больше двух раз подряд', () {
      final p = VariantPicker(
        math.Random(7),
        secondChance: 0.4,
        secondOnce: true,
      );
      final picks = [for (var i = 0; i < 20000; i++) p.pickSecond()];
      final share = picks.where((s) => s).length / picks.length;
      // с правилами «не дважды второй» и «не трижды основной» доля второго
      // ≈ 1 / (2·0,4 + 3·0,6) ≈ 0,385
      expect(share, inInclusiveRange(0.36, 0.41));
      expect(_longestRun(picks), lessThanOrEqualTo(2));
      for (var i = 1; i < picks.length; i++) {
        expect(picks[i] && picks[i - 1], isFalse, reason: 'шаг $i');
      }
    });

    test('сцены и способ поесть: поровну, не больше двух подряд', () {
      final v = BearVariety(random: math.Random(11));
      for (final p in [v.eat, v.play, v.bath, v.wake]) {
        final picks = [for (var i = 0; i < 20000; i++) p.pickSecond()];
        final share = picks.where((s) => s).length / picks.length;
        expect(share, inInclusiveRange(0.47, 0.53));
        expect(_longestRun(picks), lessThanOrEqualTo(2));
      }
      expect(v.tap.secondChance, 0.4);
      expect(v.bottle.secondChance, 0.4);
      expect(v.tap.secondOnce && v.bottle.secondOnce, isTrue);
    });

    test('серия: после двух одинаковых — другой, что бы ни выпало', () {
      // 0,9 — всегда «основной» при 0,5; правило ломает серию на третьем
      final p = VariantPicker(_Seq([0.9]), secondChance: 0.5);
      expect([for (var i = 0; i < 6; i++) p.pickSecond()], [
        false,
        false,
        true,
        false,
        false,
        true,
      ]);
    });
  });

  group('тап по мишку', () {
    // второй вариант выпадает всякий раз, когда правило разрешает
    BearVariety second() => BearVariety(random: _Seq([0.0]));

    BearFace tapAfterMain(
      BearVariety v, {
      BearTrait trait = BearTrait.active,
      String mood = 'mood_normal',
      bool newborn = false,
      bool seated = false,
    }) {
      // первый тап после запуска — всегда №31; второй — второй вариант
      return withClock(Clock.fixed(DateTime(2026, 12, 12, 12)), () {
        final first = v.tapFace(trait: trait, mood: mood, newborn: newborn);
        expect(first, BearFace.touch);
        return withClock(
          Clock.fixed(DateTime(2026, 12, 12, 12, 0, 10)),
          () => v.tapFace(
            trait: trait,
            mood: mood,
            newborn: newborn,
            seated: seated,
          ),
        );
      });
    }

    test('второй ответ — свой у каждого характера (таблица макета)', () {
      const want = {
        BearTrait.active: BearFace.tickle,
        BearTrait.curious: BearFace.surprised,
        BearTrait.affectionate: BearFace.tenderness,
        BearTrait.calm: BearFace.bonusSigh,
        BearTrait.independent: BearFace.bonusShake,
        BearTrait.reserved: BearFace.love,
      };
      for (final e in want.entries) {
        expect(tapAfterMain(second(), trait: e.key), e.value, reason: '${e.key}');
      }
    });

    test('подсказка нужды вместо второго ответа', () {
      const want = {
        'mood_hungry': BearFace.lick,
        'mood_sleepy': BearFace.yawn,
        'mood_dirty': BearFace.bonusShake,
        'mood_sad': BearFace.bonusSigh,
      };
      for (final e in want.entries) {
        for (final t in BearTrait.values) {
          expect(
            tapAfterMain(second(), trait: t, mood: e.key),
            e.value,
            reason: '${e.key} $t',
          );
        }
      }
      // радость и обычное — по характеру
      expect(
        tapAfterMain(second(), trait: BearTrait.curious, mood: 'mood_happy'),
        BearFace.surprised,
      );
    });

    test('нужда — по порогам «живого мишки»: ниже 30 %, грусть — ниже 40', () {
      const policy = BearLifePolicy();
      String moodAt(BearCareStats s) =>
          'mood_${policy.resolve(s, BearMood.normal, policy.minHold, stage: BearStage.growing).name}';
      const full = BearCareStats(food: 70, hygiene: 70, sleep: 70, play: 70, love: 70);
      // еда 29 — голоден, подсказка «Смакует»; 31 — нет нужды, по характеру
      expect(
        tapAfterMain(second(), mood: moodAt(full.copyWith(food: 29))),
        BearFace.lick,
      );
      expect(
        tapAfterMain(
          second(),
          trait: BearTrait.calm,
          mood: moodAt(full.copyWith(food: 31)),
        ),
        BearFace.bonusSigh,
      );
      // сон 25 — «Зевок»; гигиена 20 — «Встряхнулся»
      expect(
        tapAfterMain(second(), mood: moodAt(full.copyWith(sleep: 25))),
        BearFace.yawn,
      );
      expect(
        tapAfterMain(second(), mood: moodAt(full.copyWith(hygiene: 20))),
        BearFace.bonusShake,
      );
      // среднее 38 без нужды — грусть, «Вздохнул»
      const low = BearCareStats(food: 38, hygiene: 38, sleep: 38, play: 38, love: 38);
      expect(moodAt(low), 'mood_sad');
      expect(tapAfterMain(second(), mood: moodAt(low)), BearFace.bonusSigh);
    });

    test('новорождённый — только тихие ответы: №31 или №1 «Улыбка»', () {
      final v = BearVariety(random: math.Random(3));
      final seen = <BearFace>{};
      var t = DateTime(2026, 12, 12, 12);
      for (var i = 0; i < 400; i++) {
        // и частые тапы — без «пасхалки», и нужды — без подсказки
        t = t.add(Duration(milliseconds: i.isEven ? 200 : 900));
        for (final mood in const ['mood_normal', 'mood_hungry', 'mood_sleepy', 'mood_sad']) {
          seen.add(
            withClock(
              Clock.fixed(t),
              () => v.tapFace(
                trait: BearTrait.active,
                mood: mood,
                newborn: true,
              ),
            ),
          );
        }
      }
      expect(seen, {BearFace.touch, BearFace.love});
    });

    test('«пасхалка»: 5 тапов за 3 с — №12 «Щекотка», потом счёт заново', () {
      final v = BearVariety(random: _Seq([0.99])); // второй не выпадает сам
      final t0 = DateTime(2026, 12, 12, 12);
      BearFace at(int ms) => withClock(
        Clock.fixed(t0.add(Duration(milliseconds: ms))),
        () => v.tapFace(trait: BearTrait.calm, mood: 'mood_normal'),
      );
      final faces = [at(0), at(600), at(1200), at(1800), at(2400)];
      expect(faces.last, BearFace.tickle);
      expect(faces.take(4), isNot(contains(BearFace.tickle)));
      // счёт обнулён: следующие четыре — без «пасхалки»
      expect([at(2600), at(2800), at(3000), at(3200)], isNot(contains(BearFace.tickle)));
    });

    test('5 тапов за 3,5 с — «пасхалки» нет', () {
      final v = BearVariety(random: _Seq([0.99]));
      final t0 = DateTime(2026, 12, 12, 12);
      final faces = [
        for (final ms in const [0, 900, 1800, 2700, 3600])
          withClock(
            Clock.fixed(t0.add(Duration(milliseconds: ms))),
            () => v.tapFace(trait: BearTrait.calm, mood: 'mood_normal'),
          ),
      ];
      expect(faces, isNot(contains(BearFace.tickle)));
    });

    test('«Щекотка» сидя — по проверке кадров: мальчику играет, девочке — '
        '«Улыбка»; стоя — обоим', () {
      expect(BearVariety.tickleSeated(girl: false), isTrue);
      expect(BearVariety.tickleSeated(girl: true), isFalse);
      BearFace tap({required bool seated, required bool girl}) {
        final v = second();
        return withClock(Clock.fixed(DateTime(2026, 12, 12, 12)), () {
          v.tapFace(trait: BearTrait.active, mood: 'mood_normal');
          return withClock(
            Clock.fixed(DateTime(2026, 12, 12, 12, 0, 10)),
            () => v.tapFace(
              trait: BearTrait.active,
              mood: 'mood_normal',
              seated: seated,
              girl: girl,
            ),
          );
        });
      }

      expect(tap(seated: true, girl: false), BearFace.tickle);
      expect(tap(seated: true, girl: true), BearFace.love);
      expect(tap(seated: false, girl: true), BearFace.tickle);
      expect(tap(seated: false, girl: false), BearFace.tickle);
    });

    test('«пасхалка» у сидящей девочки — тоже «Улыбка»', () {
      final v = BearVariety(random: _Seq([0.99]));
      final t0 = DateTime(2026, 12, 12, 12);
      late BearFace last;
      for (var i = 0; i < 5; i++) {
        last = withClock(
          Clock.fixed(t0.add(Duration(milliseconds: 500 * i))),
          () => v.tapFace(
            trait: BearTrait.calm,
            mood: 'mood_normal',
            seated: true,
            girl: true,
          ),
        );
      }
      expect(last, BearFace.love);
    });

    test('один сигнал — один выбор на всех мишек экрана', () {
      final v = BearVariety(random: math.Random(5));
      final a = v.tapFace(trait: BearTrait.active, mood: 'mood_normal', key: 7);
      final b = v.tapFace(trait: BearTrait.active, mood: 'mood_normal', key: 7);
      expect(b, a);
      expect(v.tap.count, 1, reason: 'второй мишка того же сигнала счёт не двигает');
      v.tapFace(trait: BearTrait.active, mood: 'mood_normal', key: 8);
      expect(v.tap.count, 2);
    });

    test('сигнал cue: tap() — касание игрока, show() — ровно №31', () {
      final cue = BearFaceCue();
      cue.tap();
      expect((cue.face, cue.userTap), (BearFace.touch, true));
      cue.show(BearFace.touch);
      expect((cue.face, cue.userTap), (BearFace.touch, false));
      cue.dispose();
    });
  });

  group('только КП, сидя и стоя', () {
    test('ни одного клипа сверх КП, все — плитки ленты 1–32', () {
      final strip = BearFace.stripFaces(overKpShown: false);
      for (final f in BearVariety.allFaces) {
        expect(f.isOverKp, isFalse, reason: f.name);
        // «Смакует» с 13.12 не плитка (на её месте «Восторг», заказчик),
        // в игре облизывается, как было
        if (f == BearFace.lick) continue;
        expect(strip, contains(f), reason: f.name);
      }
      for (final f in [
        ...PlayDirector.facesFor(PlayLook.child, listen: true),
        ...PlayDirector.facesFor(PlayLook.baby, listen: true),
        ...BathScene.kpFaces2,
        BathScene.kpFinalFace2,
        ...BearLife.wakeSequence2,
      ]) {
        expect(f.isOverKp, isFalse, reason: f.name);
      }
    });

    test('ответы на тап играют и сидя: стоячих №20 и №22 нет', () {
      for (final f in BearVariety.allFaces) {
        expect(f.needsStanding, isFalse, reason: f.name);
      }
    });
  });

  group('сцены: второй вариант', () {
    test('«Поиграть»: первым шагом «Прислушался», дальше как было', () {
      expect(PlayDirector.facesFor(PlayLook.child, listen: true), [
        BearFace.bonusListen,
        BearFace.touch,
        BearFace.laugh,
      ]);
      expect(PlayDirector.facesFor(PlayLook.baby, listen: true), [
        BearFace.bonusListen,
        BearFace.laugh,
      ]);
      expect(PlayDirector.facesFor(PlayLook.child), PlayDirector.childFaces);
    });

    test('купание: те же две эмоции в другом порядке — длина та же', () {
      expect(BathScene.kpFaces2, [BearFace.tenderness, BearFace.laugh]);
      expect(BathScene.kpFinalFace2, BearFace.tenderness);
      // клипы: «Смех» 4,2 с (девочка 4,0), «Любовь» 3,6 с — первые две
      // эмоции идут подряд по концу клипа, их сумма одна и та же
      const len = {BearFace.laugh: 4.2, BearFace.tenderness: 3.6};
      double sum(List<BearFace> f) => f.map((x) => len[x]!).reduce((a, b) => a + b);
      expect(sum(BathScene.kpFaces2), closeTo(sum(BathScene.kpFaces), 1e-9));
    });

    test('пробуждение: «Потянулся» → «Любовь»', () {
      expect(BearLife.wakeSequence2, [BearFace.bonusStretch, BearFace.tenderness]);
    });
  });

  group('пробуждение по cue.variety', () {
    testWidgets('выспался — первый раз «Смех», второй раз «Любовь»', (
      tester,
    ) async {
      final cue = BearFaceCue(variety: BearVariety(random: _Seq([0.0])));
      final controller = BearController(initialState: const BearState());
      final life = BearLife(controller: controller, cue: cue);
      final shown = <BearFace?>[];
      cue.addListener(() => shown.add(cue.face));
      life.present = true;
      await tester.pump();
      Future<void> wake() async {
        life.asleep = true;
        life.asleep = false;
        await tester.pump();
        await tester.pump();
        life.bearDone();
      }

      await wake();
      expect(shown.sublist(shown.length - 2), BearLife.wakeSequence);
      await wake();
      expect(shown.sublist(shown.length - 2), BearLife.wakeSequence2);
      expect(cue.variety.wake.count, 2);
      life.dispose();
      controller.dispose();
      cue.dispose();
    });

    testWidgets('не выспался — только «Потянулся», выбор не тратится', (
      tester,
    ) async {
      final cue = BearFaceCue(variety: BearVariety(random: _Seq([0.0])));
      final controller = BearController(
        initialState: const BearState(
          stats: BearCareStats(food: 80, hygiene: 80, sleep: 20, play: 80, love: 80),
        ),
      );
      final life = BearLife(controller: controller, cue: cue);
      final shown = <BearFace?>[];
      life.asleep = true;
      life.present = true;
      await tester.pump();
      cue.addListener(() => shown.add(cue.face));
      life.asleep = false;
      await tester.pump();
      await tester.pump();
      life.bearDone();
      expect(shown, BearLife.sleepyWakeSequence);
      expect(cue.variety.wake.count, 0);
      life.dispose();
      controller.dispose();
      cue.dispose();
    });
  });
}
