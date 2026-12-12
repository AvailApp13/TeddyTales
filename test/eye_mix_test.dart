import 'dart:io' as io;
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/baby_idle.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';

import 'support/rig_sim.dart';

/// Список по TestFlight 12.12, п. 2: «под закрытым глазом — вторая, нижняя
/// черта… иногда появляется в рандомный момент у девочки и у мальчика».
///
/// Причина — не клип, а смеси приложения: замер клипов при загрузке рига
/// кончался первым кадром `pet_out`, и дужки ◠ «Гладим» оставались на
/// глазах — их не ключуют ни покой, ни петли настроения, — пока не сыграет
/// эмоция с лицом. Закрывался глаз (моргание покоя, медленное моргание
/// сонной петли новорождённого) — над дужкой черта: снимок заказчика. И в
/// конце «Смеха» дужка стояла поднятой, а под ней уже проявлялась
/// сплющенная бусина.
///
/// Здесь — настоящий художник мишка (`_TrialPainter`) на ключах рига
/// (`tool/rive/rig_keys.py` → `test/fixtures/rig_keys_<герой>.json`) со
/// всеми смесями: покой и петли настроения у «ребёнка», новорождённого и
/// малыша, эмоции и реакции поверх петель, «Гладим», сон и пробуждение, 60
/// и 120 кадров в секунду. В каждом кадре — видимые черты глаза
/// ([eyeMarks]); двух черт ([twoLines]), пустого глаза ([eyeShown]) и
/// бледной дужки или черты сна ([paleMark]) быть не должно.
///
/// П. 6 («часто он двигает ушами»): в покое — одно вздрагивание уха за
/// 12 с, уши по очереди; пружины кончиков ушей в покое не дают своих
/// движений.
void main() {
  for (final hero in const ['boy', 'girl']) {
    group(hero == 'boy' ? 'мальчик' : 'девочка', () {
      // ключи грузятся в первом тесте группы, не при объявлении
      RigKeys? loaded;
      RigKeys keys() =>
          loaded ??= RigKeys.load('test/fixtures/rig_keys_$hero.json');

      test('выгрузка ключей — от этого рига', () {
        final riv = io.File(
          'assets/rive/${keys().raw['riv']}',
        ).readAsBytesSync();
        expect(
          (riv.length, fnv1a(riv)),
          (keys().raw['riv_size'], keys().raw['riv_fnv']),
          reason:
              'риг пересобран без выгрузки ключей — python3 tool/rive/rig_keys.py',
        );
      });

      test('проверка видит две черты (дужка на глазах, снимок заказчика)', () {
        // до правки дужки ◠ оставались на глазах после замера клипов: в
        // каждом кадре — как тогда, поверх всего, что поставил художник
        final s = _Scene(
          keys(),
          baby: BabyIdle.newbornRoom,
          mood: 'mood_happy',
        );
        s.after = () {
          for (final side in const ['l', 'r']) {
            s.b.setValue('face_arc_$side', 'op', 1);
            s.b.setValue(
              'e_arc_$side',
              'x',
              s.b.restOf('e_arc_$side', 'x') + 4.5,
            );
          }
        };
        s.run(12);
        // медленное моргание сонной петли — черта сна над дужкой
        expect(
          s.hits.where((h) => h.contains('shut') && h.contains('arc')),
          isNotEmpty,
        );
        s.done();
      });

      test('после загрузки рига дужек на глазах нет', () {
        final s = _Scene(keys());
        for (final side in const ['l', 'r']) {
          expect(s.b.renderOpacity('face_arc_$side'), 0);
        }
        s.done();
      });

      test('покой и петли настроения — одна черта, 60 и 120 к/с', () {
        for (final dt in const [1 / 60, 1 / 120]) {
          for (final baby in const [
            null,
            BabyIdle.newbornRoom,
            BabyIdle.sittingRoom,
          ]) {
            for (final mood in _moods) {
              _Scene(keys(), baby: baby, mood: mood, dt: dt)
                ..run(24)
                ..expectClean('${baby?.newborn} $mood ${1 / dt} к/с');
            }
          }
        }
      });

      test('эмоции и реакции поверх петель — одна черта', () {
        final faces = [
          for (final f in BearFace.stripFaces())
            if (f.clip != null) f,
        ];
        for (final baby in const [null, BabyIdle.newbornRoom]) {
          for (final mood in const [
            'mood_normal',
            'mood_happy',
            'mood_sleepy',
          ]) {
            for (final face in faces) {
              final s = _Scene(keys(), baby: baby, mood: mood);
              for (var k = 0; k < 2; k++) {
                s.run(1.1 + k * 0.83);
                s.p.play(face);
                s.run(6.5);
              }
              s.expectClean('${baby?.newborn} $mood ${face.name}');
            }
            for (final treat in const [false, true]) {
              final s = _Scene(keys(), baby: baby, mood: mood);
              s.run(1.3);
              s.p.playReaction(treat: treat);
              s.run(6);
              s.expectClean('${baby?.newborn} $mood реакция $treat');
            }
          }
        }
      });

      test('«Гладим» пальцем и кнопкой — одна черта', () {
        for (final mood in const ['mood_normal', 'mood_sleepy', 'mood_sad']) {
          for (final speed in const [60.0, 400.0]) {
            final s = _Scene(keys(), mood: mood);
            s.run(1.37);
            s.p.petStart();
            var x = 0.0;
            s.run(
              3,
              at: (t) {
                x += 1 / 60;
                s.p.petMove((x * 2) % 2 - 1, speed / 60);
              },
            );
            s.p.petEnd();
            s.run(3);
            s.p.scriptedPet();
            s.run(6);
            s.expectClean('$mood $speed');
          }
        }
      });

      test('сон и пробуждение — одна черта, 60 и 120 к/с', () {
        for (final dt in const [1 / 60, 1 / 120]) {
          for (final baby in const [null, BabyIdle.newbornRoom]) {
            final s = _Scene(keys(), baby: baby, mood: 'mood_normal', dt: dt);
            s.run(2);
            s.p.setAsleep(true);
            s.run(14);
            s.p.setAsleep(false);
            s.run(1);
            s.p.play(BearFace.bonusStretch);
            s.run(3.2);
            s.p.play(BearFace.laugh);
            s.run(5);
            s.expectClean('${baby?.newborn} ${1 / dt} к/с');
          }
        }
      });

      test('уши в покое: одно вздрагивание за 12 с, по очереди', () {
        final s = _Scene(keys(), trait: BearTrait.calm);
        s.run(1);
        final l = <double>[], r = <double>[];
        for (var i = 0; i < 48 * 60; i++) {
          s.p.advance(1 / 60);
          // вздрагивание — звенья 1 и 2 в петле покоя (кости b_ear_*)
          l.add(
            s.b.valueOf('b_ear_l1', 'rot') + s.b.valueOf('b_ear_l2', 'rot'),
          );
          r.add(
            s.b.valueOf('b_ear_r1', 'rot') + s.b.valueOf('b_ear_r2', 'rot'),
          );
        }
        // скорость покоя (характер «Спокойный», ×0,85) — 48 с ≈ 40,8 с петли
        expect(earMoves(l), inInclusiveRange(1, 2), reason: 'левое за 48 с');
        expect(earMoves(r), inInclusiveRange(1, 2), reason: 'правое за 48 с');
        expect(earMoves(l) + earMoves(r), inInclusiveRange(3, 4));
        s.done();
      });

      test('пружины ушей в покое не дают своих движений', () {
        // «Активный»: голову качает подскок петли характера
        final s = _Scene(keys(), trait: BearTrait.active);
        s.run(2);
        // С 13.12 петля «Активного» новая (п. 3 списка): раз за 12 с прыжок —
        // кончик уха отвечает на него одним движением. Пружинка тела (раз в
        // 0,75 с) своих движений ушей давать не должна: за 24 с — не больше
        // двух движений кончика (по одному на прыжок), было 12–24.
        final tipL = <double>[], tipR = <double>[];
        for (var i = 0; i < 24 * 60; i++) {
          s.p.advance(1 / 60);
          tipL.add(s.b.valueOf('e_ear_l3', 'rot'));
          tipR.add(s.b.valueOf('e_ear_r3', 'rot'));
        }
        expect(
          earMoves(tipL),
          lessThanOrEqualTo(2),
          reason: 'движений кончика левого уха за 24 с',
        );
        expect(
          earMoves(tipR),
          lessThanOrEqualTo(2),
          reason: 'движений кончика правого уха за 24 с',
        );
        s.done();
      });
    });
  }
}

const _moods = [
  'mood_normal',
  'mood_happy',
  'mood_sad',
  'mood_hungry',
  'mood_sleepy',
  'mood_dirty',
];

/// Сколько раз ухо шевельнулось быстрее 0,3 рад/с (движения ближе 0,25 с —
/// одно).
int earMoves(List<double> angle, {double fps = 60}) {
  var n = 0;
  var last = -100;
  for (var i = 1; i < angle.length; i++) {
    if ((angle[i] - angle[i - 1]).abs() * fps > 0.3) {
      if (i - last > 15) n++;
      last = i;
    }
  }
  return n;
}

class _Scene {
  _Scene(
    RigKeys keys, {
    BabyIdle? baby,
    String mood = 'mood_normal',
    BearTrait? trait,
    this.dt = 1 / 60,
  }) : b = SimArtboard(keys) {
    p = bearPainterProbe()..attach(b);
    p.holdStill = true;
    if (trait != null) p.setTrait(trait);
    if (baby != null) p.baby = baby;
    p.setMood(mood);
  }

  final SimArtboard b;
  late final BearPainterProbe p;
  final double dt;
  final List<String> hits = [];
  double t = 0;

  /// Что сделать после кадра художника, до проверки (проверка проверки).
  void Function()? after;

  void run(double seconds, {void Function(double t)? at}) {
    final n = (seconds / dt).round();
    for (var i = 0; i < n; i++) {
      at?.call(t);
      p.advance(dt);
      after?.call();
      t += dt;
      for (final side in const ['l', 'r']) {
        final marks = eyeMarks(b, side);
        final pair = twoLines(marks);
        if (pair != null) {
          hits.add('${t.toStringAsFixed(3)} с $side: ${pair.$1} ${pair.$2}');
        }
        if (!eyeShown(marks)) {
          hits.add('${t.toStringAsFixed(3)} с $side: глаз пропал $marks');
        }
        final pale = paleMark(marks);
        if (pale != null) {
          hits.add('${t.toStringAsFixed(3)} с $side: бледная метка $pale');
        }
      }
    }
  }

  void expectClean(String what) {
    done();
    expect(
      hits,
      isEmpty,
      reason:
          '$what: две черты, пустой глаз или бледная метка — ${hits.take(3)}',
    );
  }

  void done() => p.dispose();
}
